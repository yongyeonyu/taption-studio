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
/// Decoder parity (C2): the synthesized waveform matches what a real
/// `AudioWaveformExtractor` decode of the composition would produce, not a
/// convenient approximation:
///   * output density is the *source's own actual peak density* (which is the
///     current device peak policy the source was extracted under) — never a
///     hardcoded 100 pps or a 96 000-point display cap;
///   * each output bucket is the **max** peak over the *whole* source interval
///     that bucket maps to (half-open), so a sped-up clip that packs many
///     source samples into one timeline bucket keeps its transient peak instead
///     of point-sampling a single source index;
///   * the final composition waveform is normalized with the same global-max
///     `WaveformPeaks.normalize` the extractor applies, so trimming out the
///     global-max region rescales exactly like a real composition decode.
///
/// This type is pure and `nonisolated`: it takes the mapped clips plus a
/// per-clip source-peaks provider and returns the timeline peaks, or a precise
/// rejection when synthesis is not safe (any required source peaks missing /
/// mismatched, or overlapping video spans that a source resample cannot
/// reproduce). A rejection means the caller must fall back to the full
/// composition decode — so a wrong-source reuse can never reach the display.
///
/// Complexity is honestly `O(clips log clips + points + mapped source
/// samples)`: clips are sorted once (`sortedClipCount` steps), a single
/// monotonic cursor advances through them as output samples move forward in
/// timeline order (so no point re-scans the clip list), and each output bucket
/// reads exactly the source samples it aggregates (`sourceSampleReads`). The
/// caller runs `synthesize` off the main actor (it is `nonisolated`) so a
/// 30-minute / 300-clip project never stalls the main actor.
nonisolated enum NLECompositionWaveformSynthesizer {

    // MARK: - C5 feature-flag resolver

    /// Where the `AISS_NLE_WAVEFORM_SOURCE_REUSE` value came from.
    nonisolated enum FeatureFlagSource: String, Equatable, Sendable {
        /// No environment value present — the shipped default.
        case absentDefault
        /// An explicit environment value was parsed (valid or invalid).
        case environment
    }

    /// Full resolution of the reuse feature flag, distinguishing an absent
    /// default, an explicit `0`, an explicit `1`, and an unrecognized raw value.
    /// Every field is logged (raw / source / effective / invalid) so a device
    /// A/B run shows exactly how the flag was interpreted before any reuse
    /// decision.
    nonisolated struct FeatureFlagResolution: Equatable, Sendable {
        let rawValue: String?
        let source: FeatureFlagSource
        let effective: Bool
        /// `true` when a value was present but not one of the recognized
        /// on/off tokens — it falls back to the default-off effective value but
        /// is flagged so an operator sees the typo instead of a silent off.
        let isInvalidRaw: Bool

        var statusDescription: String {
            if isInvalidRaw { return "invalid_raw_default_off" }
            switch source {
            case .absentDefault:
                return "absent_default_off"
            case .environment:
                return effective ? "on" : "off"
            }
        }
    }

    /// Pure resolver over a raw flag value (injected in tests, `getenv` in
    /// production). Default is **off**: absent and unrecognized both resolve to
    /// `effective == false`, but they are reported distinctly.
    nonisolated static func resolveSourceReuseFlag(rawValue: String?) -> FeatureFlagResolution {
        guard let rawValue else {
            return FeatureFlagResolution(
                rawValue: nil,
                source: .absentDefault,
                effective: false,
                isInvalidRaw: false
            )
        }
        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return FeatureFlagResolution(
                rawValue: rawValue,
                source: .environment,
                effective: true,
                isInvalidRaw: false
            )
        case "0", "false", "no", "off":
            return FeatureFlagResolution(
                rawValue: rawValue,
                source: .environment,
                effective: false,
                isInvalidRaw: false
            )
        default:
            return FeatureFlagResolution(
                rawValue: rawValue,
                source: .environment,
                effective: false,
                isInvalidRaw: true
            )
        }
    }

    /// Resolved flag for the running process, from the environment. Mirrors the
    /// 421 `AISS_WAVEFORM_PARALLEL_DECODE` getenv idiom without touching it.
    nonisolated static let sourceReuseFlag: FeatureFlagResolution = {
        guard let raw = getenv("AISS_NLE_WAVEFORM_SOURCE_REUSE") else {
            return resolveSourceReuseFlag(rawValue: nil)
        }
        return resolveSourceReuseFlag(rawValue: String(cString: raw))
    }()

    /// Effective on/off for the reuse path. Defaults to **off** so the shipped
    /// behavior is unchanged until the owner/Dex enable and device-measure it.
    nonisolated static var isSourceReuseEnabled: Bool { sourceReuseFlag.effective }

    // MARK: - Synthesis

    /// Result of a synthesis attempt, carrying coverage + honest-complexity
    /// diagnostics so the caller can log a bounded, non-hot-path record of what
    /// was reused and how much work it cost.
    nonisolated struct Synthesis: Equatable, Sendable {
        let waveform: WaveformPeakResult
        /// Output density actually used (= the source's own peak density, i.e.
        /// the device peak policy the source was extracted under).
        let outputPointsPerSecond: Int
        let reusedClipCount: Int
        let gapPointCount: Int
        let lastAudiblePointIndex: Int
        /// Number of clips sorted once up front (the `O(clips log clips)` term).
        let sortedClipCount: Int
        /// Total source peak samples read across every bucket's max aggregation
        /// (the `mapped source samples` term). For a normal-speed timeline this
        /// is ≈ pointCount; for a sped-up clip it grows with the source interval
        /// each bucket spans.
        let sourceSampleReads: Int
        /// Total steps performed: `points + cursor advances + sourceSampleReads`.
        /// It stays within a small constant multiple of
        /// `pointCount + clipCount + sourceSampleReads`, never `points × clips`,
        /// so the honest complexity is provable rather than self-referential.
        let complexitySteps: Int
    }

    /// Why a synthesis attempt was rejected, so the caller can log a precise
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
    ///   - sourcePeaks: returns the resident source peaks for a clip, or `nil`
    ///     when that clip's source has not been extracted yet. Returning `nil`
    ///     for any covered video clip aborts synthesis, which guarantees a
    ///     different / missing source is never silently reused.
    /// - Returns: `.success(Synthesis)` or `.failure(Rejection)`.
    nonisolated static func synthesizeResult(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        timelineTotalFrames: Int,
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Result<Synthesis, Rejection> {
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        guard normalizedFPS > 0, timelineTotalFrames > 0 else {
            return .failure(.degenerateInput)
        }

        // Only real, non-degenerate video spans contribute audio. Sorting once
        // is the sole `O(clips log clips)` term (reported as sortedClipCount).
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        let sortedClipCount = videoClips.count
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
                  sourceSpanFrames > 0,
                  source.duration.isFinite,
                  source.duration > 0 else {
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
                    peakCount: peaks.count,
                    sourceDuration: source.duration
                )
            )
        }

        let timelineDuration = FrameClockSync.time(for: timelineTotalFrames, fps: normalizedFPS)
        guard timelineDuration.isFinite, timelineDuration > 0 else {
            return .failure(.degenerateInput)
        }

        // C2: output density = the source's actual peak density (which is the
        // current device peak policy it was extracted under). No hardcoded 100
        // pps and no 96 000-point display cap: the composition is decoded to the
        // same number of points a real extractor pass would produce.
        let outputPointsPerSecond = resolvedOutputPointsPerSecond(resolvedSources)
        guard outputPointsPerSecond > 0 else { return .failure(.degenerateInput) }
        let pointCount = AudioWaveformExtractor.waveformPointCount(
            duration: timelineDuration,
            pointsPerSecond: outputPointsPerSecond
        )
        // Defensive ceiling tied to real data (never the old fixed 96 000 cap):
        // reject only pathological inputs that would allocate hundreds of MB.
        guard pointCount <= 50_000_000 else { return .failure(.degenerateInput) }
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
        // the whole loop are bounded by `resolvedSources.count`.
        var cursor = 0
        var complexitySteps = 0
        var sourceSampleReads = 0

        for pointIndex in 0..<pointCount {
            complexitySteps += 1
            let bucketStartTime = Double(pointIndex) / Double(outputPointsPerSecond)
            var bucketEndTime = Double(pointIndex + 1) / Double(outputPointsPerSecond)
            if bucketEndTime > timelineDuration { bucketEndTime = timelineDuration }
            let bucketCenterTime = (bucketStartTime + bucketEndTime) / 2

            var centerFrame = FrameClockSync.frame(
                for: bucketCenterTime,
                fps: normalizedFPS,
                mode: .nearest
            )
            // Endpoint clamp (C3): the final sample instant can round up to the
            // exclusive composition end frame. Clamp it into the last real frame
            // so a full-span clip covers its final point instead of reporting an
            // artificial trailing gap.
            if centerFrame > lastTimelineFrame { centerFrame = lastTimelineFrame }
            if centerFrame < 0 { centerFrame = 0 }

            // Advance the cursor past clips that end at/before the center frame.
            while cursor < resolvedSources.count,
                  centerFrame >= resolvedSources[cursor].timelineEndFrame {
                cursor += 1
                complexitySteps += 1
            }
            guard cursor < resolvedSources.count else {
                gapPointCount += 1
                continue
            }
            let clip = resolvedSources[cursor]
            guard centerFrame >= clip.timelineStartFrame else {
                gapPointCount += 1
                continue
            }

            // Rational mapping (C3): map this output bucket's *continuous*
            // timeline-frame interval, clamped to the clip's timeline span, to a
            // continuous source-frame interval via the clip's span ratio (exact
            // when the source fps differs or the clip is speed/duration scaled),
            // then to a half-open source *peak-index* interval by media density.
            let ratio = Double(clip.sourceSpanFrames) / Double(clip.timelineSpanFrames)
            let clipStart = Double(clip.timelineStartFrame)
            let clipEnd = Double(clip.timelineEndFrame)
            var tlLo = bucketStartTime * normalizedFPS
            var tlHi = bucketEndTime * normalizedFPS
            if tlLo < clipStart { tlLo = clipStart }
            if tlHi > clipEnd { tlHi = clipEnd }
            if tlHi <= tlLo { tlHi = tlLo }

            let srcLoFrame = Double(clip.sourceStartFrame) + (tlLo - clipStart) * ratio
            let srcHiFrame = Double(clip.sourceStartFrame) + (tlHi - clipStart) * ratio
            let peakScale = Double(clip.peakCount) / Double(clip.sourceMediaFrameCount)
            var peakLo = Int((srcLoFrame * peakScale).rounded(.down))
            var peakHi = Int((srcHiFrame * peakScale).rounded(.up))
            if peakLo < 0 { peakLo = 0 }
            if peakHi > clip.peakCount { peakHi = clip.peakCount }
            if peakHi <= peakLo { peakHi = min(clip.peakCount, peakLo + 1) }
            if peakLo >= clip.peakCount { peakLo = clip.peakCount - 1; peakHi = clip.peakCount }

            // C2 max aggregation: the bucket value is the max source peak over
            // the whole mapped interval, preserving speed-up/down transients.
            var amplitude: Float = 0
            var readIndex = peakLo
            while readIndex < peakHi {
                let sample = clip.peaks[readIndex]
                if sample.isFinite, sample > amplitude { amplitude = sample }
                readIndex += 1
                sourceSampleReads += 1
                complexitySteps += 1
            }
            let sanitized = min(1, max(0, amplitude))
            output[pointIndex] = sanitized
            if sanitized > 0 { lastAudiblePointIndex = pointIndex }
            if contributedClipIDs.insert(clip.id).inserted { reusedClipCount += 1 }
        }

        guard reusedClipCount > 0 else { return .failure(.emptyCoverage) }

        // C2 normalization parity: apply the same global-max normalization the
        // real extractor applies to its decoded peaks, over the composition's
        // included samples only. Trimming the global-max region out of the
        // timeline therefore rescales exactly as a real composition decode would.
        let normalized = WaveformPeaks.normalize(output)

        return .success(
            Synthesis(
                waveform: WaveformPeakResult(waveform: normalized, duration: timelineDuration),
                outputPointsPerSecond: outputPointsPerSecond,
                reusedClipCount: reusedClipCount,
                gapPointCount: gapPointCount,
                lastAudiblePointIndex: lastAudiblePointIndex,
                sortedClipCount: sortedClipCount,
                sourceSampleReads: sourceSampleReads,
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
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Synthesis? {
        switch synthesizeResult(
            clips: clips,
            timelineFPS: timelineFPS,
            timelineTotalFrames: timelineTotalFrames,
            sourcePeaks: sourcePeaks
        ) {
        case .success(let synthesis):
            return synthesis
        case .failure:
            return nil
        }
    }

    /// Output density: the finest actual source peak density among the resolved
    /// clips (they share one source in the gated single-instance reuse path, so
    /// this is that source's density = the device peak policy it was extracted
    /// under). Rounded to the nearest integer, at least 1.
    private nonisolated static func resolvedOutputPointsPerSecond(
        _ resolvedSources: [ResolvedClip]
    ) -> Int {
        var best = 0.0
        for clip in resolvedSources {
            let density = Double(clip.peakCount) / clip.sourceDuration
            if density.isFinite, density > best { best = density }
        }
        guard best.isFinite, best > 0 else { return 0 }
        return max(1, Int(best.rounded()))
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
        let sourceDuration: TimeInterval
    }
}
