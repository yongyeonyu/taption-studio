import Foundation

/// Synthesizes an NLE multisource composition waveform by remapping already
/// extracted *source* peaks into timeline order, instead of decoding the full
/// composition audio.
///
/// Motivation (owner project-open delay, 20260722 iPad log): opening a project
/// whose clips all derive from one Photos source re-decoded the entire
/// composition audio (~40–51 s for a ~28-min source) even though that source's
/// raw peaks were already resident in the shared peak cache from a prior open.
/// A cut / gap / trim / reorder never changes any source sample — it only
/// selects and rearranges source frame ranges onto the timeline — so the
/// composition peaks can be assembled from the source peaks with an exact
/// source→timeline mapping.
///
/// This type is pure and `nonisolated`: it takes the mapped clips plus a
/// per-clip source-peaks provider and returns the timeline peaks, or `nil` when
/// synthesis is not safe (any required source peaks missing / mismatched, or
/// overlapping video spans that a source resample cannot reproduce). A `nil`
/// result means the caller must fall back to the full composition decode — so a
/// wrong-source reuse can never reach the display.
///
/// Complexity is `O(points + clips)`: clips are pre-sorted once and a single
/// monotonic cursor advances through them as the output samples move forward in
/// timeline order, so no point re-scans the clip list. The caller is expected to
/// run `synthesize` off the main actor (it is `nonisolated` and allocates only
/// the output buffer) so a 30-minute / 300-clip project never stalls the main
/// actor.
nonisolated enum NLECompositionWaveformSynthesizer {

    /// Feature gate mirroring the 421 `AISS_WAVEFORM_PARALLEL_DECODE` idiom
    /// (getenv, `0/false/no/off` disables). Defaults to **off** so the shipped
    /// behavior is unchanged until the owner/Dex enable and device-measure it.
    /// The 421 parallel-decode flag and its serial fallback are untouched.
    nonisolated static let isSourceReuseEnabled: Bool = {
        guard let raw = getenv("AISS_NLE_WAVEFORM_SOURCE_REUSE") else { return false }
        switch String(cString: raw).lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }()

    /// Result of a synthesis attempt, carrying coverage diagnostics so the
    /// caller can log a bounded, non-hot-path record of what was reused.
    nonisolated struct Synthesis: Equatable, Sendable {
        let waveform: WaveformPeakResult
        let reusedClipCount: Int
        let gapPointCount: Int
        let lastAudiblePointIndex: Int
        /// Total cursor-advance + point-sample steps performed. Used by tests to
        /// prove the `O(points + clips)` bound: it must stay within a small
        /// constant multiple of `pointCount + clipCount`, never `points × clips`.
        let complexitySteps: Int
    }

    /// Why a synthesis attempt returned `nil`, so the caller can log a precise
    /// fallback reason instead of a generic "reuse did not apply".
    nonisolated enum Rejection: String, Equatable, Sendable, Error {
        case degenerateInput
        case noVideoClips
        case overlappingClips
        case missingSourcePeaks
        case emptyCoverage
    }

    /// Attempts to build composition peaks from source peaks, returning the
    /// synthesis or the precise reason it was rejected.
    ///
    /// - Parameters:
    ///   - clips: the mapped timeline clips (video clips are used).
    ///   - timelineFPS: the timeline frame rate.
    ///   - timelineTotalFrames: total timeline frames (composition length).
    ///   - pointsPerSecond: output resolution (defaults to the extractor's).
    ///   - maxPoints: hard cap on output points (defaults to the display cap).
    ///   - sourcePeaks: returns the resident source peaks for a clip, or `nil`
    ///     when that clip's source has not been extracted yet. Returning `nil`
    ///     for any covered video clip aborts synthesis, which guarantees a
    ///     different / missing source is never silently reused.
    /// - Returns: `.success(Synthesis)` or `.failure(Rejection)`.
    nonisolated static func synthesizeResult(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        timelineTotalFrames: Int,
        pointsPerSecond: Int = WaveformPeaks.pointsPerSecond,
        maxPoints: Int = WaveformPeaks.maxDisplayPoints,
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Result<Synthesis, Rejection> {
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        guard normalizedFPS > 0, timelineTotalFrames > 0, pointsPerSecond > 0, maxPoints > 0 else {
            return .failure(.degenerateInput)
        }

        // Only real, non-degenerate video spans contribute audio.
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        guard !videoClips.isEmpty else { return .failure(.noVideoClips) }

        // Overlapping video spans would require a real audio *mix* (summing two
        // simultaneous sources), which a single-source peak resample cannot
        // reproduce with parity. Detect any overlap and reject so the caller
        // decodes the composition — the safe, provably-correct fallback (C4).
        if videoClips.count >= 2 {
            for index in 1..<videoClips.count
            where videoClips[index].timelineStartFrame < videoClips[index - 1].timelineEndFrame {
                return .failure(.overlappingClips)
            }
        }

        // Resolve each clip's source peaks up front; any miss aborts synthesis so
        // the caller decodes rather than presenting an incomplete/wrong waveform.
        var resolvedSources: [ResolvedClip] = []
        resolvedSources.reserveCapacity(videoClips.count)
        for clip in videoClips {
            guard let source = sourcePeaks(clip) else { return .failure(.missingSourcePeaks) }
            let peaks = source.waveform
            let timelineSpanFrames = clip.timelineEndFrame - clip.timelineStartFrame
            let sourceSpanFrames = max(0, clip.sourceEndFrame - clip.sourceStartFrame)
            guard !peaks.isEmpty,
                  clip.sourceMediaFrameCount > 0,
                  timelineSpanFrames > 0,
                  sourceSpanFrames > 0 else {
                return .failure(.missingSourcePeaks)
            }
            resolvedSources.append(
                ResolvedClip(
                    id: clip.id,
                    timelineStartFrame: clip.timelineStartFrame,
                    timelineEndFrame: clip.timelineEndFrame,
                    timelineSpanFrames: timelineSpanFrames,
                    sourceStartFrame: clip.sourceStartFrame,
                    sourceSpanFrames: sourceSpanFrames,
                    sourceMediaFrameCount: clip.sourceMediaFrameCount,
                    peaks: peaks,
                    peakCount: peaks.count
                )
            )
        }

        let timelineDuration = FrameClockSync.time(for: timelineTotalFrames, fps: normalizedFPS)
        guard timelineDuration.isFinite, timelineDuration > 0 else {
            return .failure(.degenerateInput)
        }

        let rawPointCount = Int((timelineDuration * Double(pointsPerSecond)).rounded())
        let pointCount = max(1, min(maxPoints, rawPointCount))
        let lastTimelineFrame = timelineTotalFrames - 1

        var output = [Float](repeating: 0, count: pointCount)
        var gapPointCount = 0
        var lastAudiblePointIndex = -1
        var reusedClipCount = 0
        var contributedClipIDs = Set<String>()
        contributedClipIDs.reserveCapacity(resolvedSources.count)

        // Monotonic cursor: output points are sampled in strictly increasing
        // timeline order, and clips are start-sorted, so the covering clip only
        // ever moves forward. `cursor` never rewinds → total advance steps across
        // the whole loop are bounded by `resolvedSources.count`, giving
        // `O(points + clips)` overall rather than `O(points × clips)`.
        var cursor = 0
        var complexitySteps = 0

        for pointIndex in 0..<pointCount {
            complexitySteps += 1
            let centerFraction = (Double(pointIndex) + 0.5) / Double(pointCount)
            let timelineTime = centerFraction * timelineDuration
            var timelineFrame = FrameClockSync.frame(for: timelineTime, fps: normalizedFPS, mode: .nearest)
            // Endpoint clamp: the final sample instant can round up to the
            // exclusive composition end frame. Clamp it back into the last real
            // frame so a full-span clip covers its final point instead of
            // reporting an artificial trailing gap (C3: endpoint gap 0).
            if timelineFrame > lastTimelineFrame { timelineFrame = lastTimelineFrame }
            if timelineFrame < 0 { timelineFrame = 0 }

            // Advance the cursor past clips that end at/before this frame.
            while cursor < resolvedSources.count,
                  timelineFrame >= resolvedSources[cursor].timelineEndFrame {
                cursor += 1
                complexitySteps += 1
            }
            guard cursor < resolvedSources.count else {
                // Past the last clip → remaining points are gaps.
                gapPointCount += 1
                continue
            }
            let clip = resolvedSources[cursor]
            guard timelineFrame >= clip.timelineStartFrame else {
                // In a gap before the next clip starts.
                gapPointCount += 1
                continue
            }

            // Rational mapping (C3): map the timeline fraction *within this clip*
            // to the source fraction within the clip's source range, then to a
            // source peak index by media fraction. Using the ratio of spans —
            // not a raw 1:1 frame offset — keeps mapping exact when the source
            // fps differs from the timeline fps or the clip is speed/duration
            // scaled (timelineSpanFrames ≠ sourceSpanFrames).
            let offsetInClip = timelineFrame - clip.timelineStartFrame
            let fracInClip = min(1, max(0, Double(offsetInClip) / Double(clip.timelineSpanFrames)))
            let sourceFrame = Double(clip.sourceStartFrame) + fracInClip * Double(clip.sourceSpanFrames)
            let sourceFraction = min(1, max(0, sourceFrame / Double(clip.sourceMediaFrameCount)))
            var sourceIndex = Int((sourceFraction * Double(clip.peakCount)).rounded(.down))
            if sourceIndex >= clip.peakCount { sourceIndex = clip.peakCount - 1 }
            if sourceIndex < 0 { sourceIndex = 0 }
            let amplitude = clip.peaks[sourceIndex]
            let sanitized = amplitude.isFinite ? min(1, max(0, amplitude)) : 0
            output[pointIndex] = sanitized
            if sanitized > 0 { lastAudiblePointIndex = pointIndex }
            if contributedClipIDs.insert(clip.id).inserted { reusedClipCount += 1 }
        }

        guard reusedClipCount > 0 else { return .failure(.emptyCoverage) }

        return .success(
            Synthesis(
                waveform: WaveformPeakResult(waveform: output, duration: timelineDuration),
                reusedClipCount: reusedClipCount,
                gapPointCount: gapPointCount,
                lastAudiblePointIndex: lastAudiblePointIndex,
                complexitySteps: complexitySteps
            )
        )
    }

    /// Convenience returning `nil` on rejection, for call sites that only need
    /// the synthesized peaks or a decode fallback.
    nonisolated static func synthesize(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        timelineTotalFrames: Int,
        pointsPerSecond: Int = WaveformPeaks.pointsPerSecond,
        maxPoints: Int = WaveformPeaks.maxDisplayPoints,
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Synthesis? {
        switch synthesizeResult(
            clips: clips,
            timelineFPS: timelineFPS,
            timelineTotalFrames: timelineTotalFrames,
            pointsPerSecond: pointsPerSecond,
            maxPoints: maxPoints,
            sourcePeaks: sourcePeaks
        ) {
        case .success(let synthesis):
            return synthesis
        case .failure:
            return nil
        }
    }

    /// A resolved video clip with its source peaks, in integer-frame space, for
    /// the monotonic-cursor synthesis loop.
    private nonisolated struct ResolvedClip {
        let id: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let timelineSpanFrames: Int
        let sourceStartFrame: Int
        let sourceSpanFrames: Int
        let sourceMediaFrameCount: Int
        let peaks: [Float]
        let peakCount: Int
    }
}
