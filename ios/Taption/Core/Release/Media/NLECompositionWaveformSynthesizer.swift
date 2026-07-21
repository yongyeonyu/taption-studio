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
/// source→timeline frame mapping.
///
/// This type is pure and `nonisolated`: it takes the mapped clips plus a
/// per-clip source-peaks provider and returns the timeline peaks, or `nil` when
/// synthesis is not safe (any required source peaks missing / mismatched). A
/// `nil` result means the caller must fall back to the full composition decode —
/// so a wrong-source reuse can never reach the display.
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
    }

    /// Attempts to build composition peaks from source peaks.
    ///
    /// - Parameters:
    ///   - clips: the mapped timeline clips (video clips are used).
    ///   - timelineFPS: the timeline frame rate.
    ///   - timelineTotalFrames: total timeline frames (composition length).
    ///   - pointsPerSecond: output resolution (defaults to the extractor's).
    ///   - maxPoints: hard cap on output points (defaults to the display cap).
    ///   - sourcePeaks: returns the resident source peaks for a clip, or `nil`
    ///     when that clip's source has not been extracted yet. Returning `nil`
    ///     for any covered video clip aborts synthesis (returns `nil`), which
    ///     guarantees a different / missing source is never silently reused.
    /// - Returns: the synthesized composition peaks, or `nil` when synthesis is
    ///   unsafe and the caller must decode the composition instead.
    nonisolated static func synthesize(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        timelineTotalFrames: Int,
        pointsPerSecond: Int = WaveformPeaks.pointsPerSecond,
        maxPoints: Int = WaveformPeaks.maxDisplayPoints,
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Synthesis? {
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        guard normalizedFPS > 0, timelineTotalFrames > 0, pointsPerSecond > 0, maxPoints > 0 else {
            return nil
        }

        // Only real, non-degenerate video spans contribute audio.
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        guard !videoClips.isEmpty else { return nil }

        // Resolve each clip's source peaks up front; any miss aborts synthesis so
        // the caller decodes rather than presenting an incomplete/wrong waveform.
        var resolvedSources: [(clip: AISSProjectMappedClip, peaks: [Float], count: Int)] = []
        resolvedSources.reserveCapacity(videoClips.count)
        for clip in videoClips {
            guard let source = sourcePeaks(clip) else { return nil }
            let peaks = source.waveform
            guard !peaks.isEmpty, clip.sourceMediaFrameCount > 0 else { return nil }
            resolvedSources.append((clip, peaks, peaks.count))
        }

        let timelineDuration = FrameClockSync.time(for: timelineTotalFrames, fps: normalizedFPS)
        guard timelineDuration.isFinite, timelineDuration > 0 else { return nil }

        let rawPointCount = Int((timelineDuration * Double(pointsPerSecond)).rounded())
        let pointCount = max(1, min(maxPoints, rawPointCount))

        var output = [Float](repeating: 0, count: pointCount)
        var reusedClipCount = 0
        var gapPointCount = 0
        var lastAudiblePointIndex = -1

        // For each output point sample the timeline center time, map it to the
        // covering clip's source frame, and read that source peak. Cut / gap /
        // reorder fall out of the per-frame mapping; a trim just shifts
        // sourceStartFrame. No source sample is resampled in amplitude — the
        // peak nearest the mapped source frame is used, matching what a full
        // composition decode would sample at the same instant.
        var contributedClipIDs = Set<String>()
        for pointIndex in 0..<pointCount {
            let centerFraction = (Double(pointIndex) + 0.5) / Double(pointCount)
            let timelineTime = centerFraction * timelineDuration
            let timelineFrame = FrameClockSync.frame(for: timelineTime, fps: normalizedFPS, mode: .nearest)
            guard let match = coveringClip(for: timelineFrame, in: resolvedSources) else {
                gapPointCount += 1
                continue
            }
            let clip = match.clip
            let offsetFrames = timelineFrame - clip.timelineStartFrame
            let sourceFrame = clip.sourceStartFrame + max(0, offsetFrames)
            let sourceFraction = Double(sourceFrame) / Double(clip.sourceMediaFrameCount)
            let clampedFraction = min(1, max(0, sourceFraction))
            var sourceIndex = Int((clampedFraction * Double(match.count)).rounded(.down))
            if sourceIndex >= match.count { sourceIndex = match.count - 1 }
            let amplitude = match.peaks[sourceIndex]
            let sanitized = amplitude.isFinite ? min(1, max(0, amplitude)) : 0
            output[pointIndex] = sanitized
            if sanitized > 0 {
                lastAudiblePointIndex = pointIndex
            }
            if contributedClipIDs.insert(clip.id).inserted {
                reusedClipCount += 1
            }
        }

        guard reusedClipCount > 0 else { return nil }

        return Synthesis(
            waveform: WaveformPeakResult(waveform: output, duration: timelineDuration),
            reusedClipCount: reusedClipCount,
            gapPointCount: gapPointCount,
            lastAudiblePointIndex: lastAudiblePointIndex
        )
    }

    /// Returns the clip whose timeline span covers `timelineFrame`, or `nil`
    /// when the frame lands in a gap. Clips are pre-sorted by start frame.
    private nonisolated static func coveringClip(
        for timelineFrame: Int,
        in sources: [(clip: AISSProjectMappedClip, peaks: [Float], count: Int)]
    ) -> (clip: AISSProjectMappedClip, peaks: [Float], count: Int)? {
        for entry in sources {
            if timelineFrame < entry.clip.timelineStartFrame { break }
            if timelineFrame >= entry.clip.timelineStartFrame,
               timelineFrame < entry.clip.timelineEndFrame {
                return entry
            }
        }
        return nil
    }
}
