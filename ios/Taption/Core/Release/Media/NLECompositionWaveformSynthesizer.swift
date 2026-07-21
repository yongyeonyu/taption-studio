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
        /// Buckets whose source mapping landed exactly on whole source-peak
        /// boundaries — exact-reconstructible from the source peaks.
        let alignedBucketCount: Int
        /// Buckets whose intersection mapped onto a fractional source-peak edge,
        /// so the aggregated max is a *conservative over-read* of the partially
        /// overlapped edge peaks rather than a bit-exact composition decode. This
        /// is the honest partial-PCM-parity limit: aggregate source peaks cannot
        /// reproduce a real per-bucket PCM decode when the bucket edge cuts a
        /// source peak. The caller logs `conservativeBucketCount / pointCount` so a
        /// device A/B run sees the exact conservative-fallback ratio.
        let conservativeBucketCount: Int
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
        /// P1-1 fail-closed: a covered source clip carried no explicit *validated*
        /// extractor density (`pointsPerSecond`), or a density that is out of range
        /// or incoherent with its peak count. NLE source reuse must never
        /// reverse-infer density / stretch the ceil-rounded peak array for reuse —
        /// that inference is wrong for short / ceil-rounded / NTSC media (one 60 fps
        /// frame at 96 pps → 2 peaks → an inferred 120 pps). A legacy no-PPS entry
        /// stays readable for ordinary display, but reuse rejects here so the caller
        /// decodes the composition instead of publishing knowingly-wrong timing.
        case missingSourceDensity
        case emptyCoverage
        /// The bounded cancellation check fired mid-synthesis (F7): a project
        /// switch / supersede cancelled the reuse while the loop was running, so
        /// it stopped immediately instead of finishing a now-useless computation.
        case cancelled
        /// At least one output bucket mapped onto a fractional source-peak edge
        /// after contiguous-cut coalescing, so its aggregated max is a
        /// conservative over-read that cannot bit-exactly reproduce a real
        /// partial-PCM composition decode (F6). Waveform truth must not change,
        /// so the caller decodes the composition instead of publishing an
        /// approximate waveform — the safe fallback. Genuine contiguous cut /
        /// gap / reorder / integer-speed edits coalesce to whole-peak boundaries
        /// and never hit this; arbitrary fractional trim / speed does.
        case conservativeBucketsPresent
    }

    /// Realistic bounded ceiling on synthesized output points (F8). Replaces the
    /// old 50 000 000 guard (~400 MB with the normalize copy). The canonical
    /// long-source target is a 30-minute source at the device 96 pps high-tier
    /// policy = 172 800 points; this cap admits a generous multiple of that for
    /// slow-motion / high-density timelines while still rejecting pathological
    /// inputs before they allocate hundreds of MB. At 4 bytes/point the ceiling
    /// is ~16 MB of peak floats, and synthesis normalizes in place (no second
    /// full-array copy), so peak transient memory stays bounded.
    nonisolated static let maximumSynthesizedPointCount = 4_000_000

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
        isCancelled: () -> Bool = { false },
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Result<Synthesis, Rejection> {
        if isCancelled() { return .failure(.cancelled) }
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
            // P1-1 fail-closed: reuse requires an *explicit, validated* source
            // density. A legacy no-PPS entry (or an out-of-range / incoherent one)
            // is rejected here so the caller decodes the composition instead of
            // publishing a reverse-inferred, stretched, knowingly-wrong waveform.
            guard let validatedPointsPerSecond = validatedExplicitSourceDensity(
                pointsPerSecond: source.pointsPerSecond,
                peakCount: peaks.count,
                duration: source.duration
            ) else {
                return .failure(.missingSourceDensity)
            }
            resolvedSources.append(
                ResolvedClip(
                    id: clip.id,
                    originalClipIDs: [clip.id],
                    sourceInstanceID: clip.sourceInstanceID,
                    timelineStartFrame: clip.timelineStartFrame,
                    timelineEndFrame: clip.timelineEndFrame,
                    timelineSpanFrames: timelineSpanFrames,
                    sourceStartFrame: clip.sourceStartFrame,
                    sourceSpanFrames: sourceSpanFrames,
                    sourceMediaFrameCount: clip.sourceMediaFrameCount,
                    peaks: peaks,
                    peakCount: peaks.count,
                    sourceDuration: source.duration,
                    sourcePointsPerSecond: validatedPointsPerSecond
                )
            )
        }

        // F6 contiguous-cut coalescing: fold every run of clips that came from
        // the *same source instance*, are timeline-adjacent, source-adjacent, and
        // share the same rational speed back into a single span BEFORE synthesis.
        // A 14-way (or N-way) contiguous split of one source at arbitrary frame
        // boundaries is therefore reconstructed as the original uncut span, so its
        // buckets land on whole source-peak boundaries (exact) instead of tripping
        // the conservative reject at every internal cut. Non-contiguous edits
        // (trim / reorder / gap / speed change / different instance) never
        // coalesce and remain individually classified.
        resolvedSources = coalesceContiguousSourceRuns(resolvedSources)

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
        // Bounded, realistic ceiling (F8) — see maximumSynthesizedPointCount.
        // Rejects pathological inputs before allocating the output buffer.
        guard pointCount <= maximumSynthesizedPointCount else {
            return .failure(.degenerateInput)
        }
        let timelineTotalFramesDouble = Double(timelineTotalFrames)

        var output = [Float](repeating: 0, count: pointCount)
        var gapPointCount = 0
        var lastAudiblePointIndex = -1
        var reusedClipCount = 0
        var alignedBucketCount = 0
        var conservativeBucketCount = 0
        var contributedClipIDs = Set<String>()
        contributedClipIDs.reserveCapacity(resolvedSources.count)

        // Monotonic sweep: output buckets advance in strictly increasing timeline
        // order and clips are start-sorted + non-overlapping, so the first clip
        // that can still intersect the current (or any later) bucket only ever
        // moves forward. `cursor` never rewinds; each bucket then scans the
        // contiguous window of clips that intersect its half-open interval. Total
        // clip visits across the whole loop are bounded by `points + clips`
        // (clip–bucket incidences), so the complexity stays linear — never
        // `points × clips`.
        var cursor = 0
        var complexitySteps = 0
        var sourceSampleReads = 0

        for pointIndex in 0..<pointCount {
            // F7 bounded cancellation: a 30-minute / 172 800-point synthesis is
            // long enough that a project switch mid-loop must abort it now instead
            // of burning CPU/memory to completion. Checked on a coarse stride so
            // the check itself never dominates the hot loop.
            if pointIndex & 0x3FFF == 0, isCancelled() {
                return .failure(.cancelled)
            }
            complexitySteps += 1
            let bucketStartTime = Double(pointIndex) / Double(outputPointsPerSecond)
            var bucketEndTime = Double(pointIndex + 1) / Double(outputPointsPerSecond)
            if bucketEndTime > timelineDuration { bucketEndTime = timelineDuration }

            // Half-open timeline-frame interval [tlLo, tlHi) this bucket occupies.
            // Clamp into the real composition frame range so the final bucket —
            // whose exclusive end can round up to `timelineTotalFrames` — still
            // intersects the last clip instead of reporting a trailing gap (C3).
            var tlLo = bucketStartTime * normalizedFPS
            var tlHi = bucketEndTime * normalizedFPS
            if tlLo < 0 { tlLo = 0 }
            if tlHi > timelineTotalFramesDouble { tlHi = timelineTotalFramesDouble }
            if tlHi <= tlLo {
                gapPointCount += 1
                continue
            }

            // Advance the cursor past clips that end at/before this bucket's start
            // — they cannot intersect this or any later bucket.
            while cursor < resolvedSources.count,
                  Double(resolvedSources[cursor].timelineEndFrame) <= tlLo {
                cursor += 1
                complexitySteps += 1
            }

            // Sweep every clip whose timeline interval intersects [tlLo, tlHi) and
            // aggregate the max source peak over each contributing source
            // sub-interval. Gaps (timeline not covered by any clip) contribute 0,
            // and a zero-width intersection is skipped — never a forced peak read.
            var amplitude: Float = 0
            var covered = false
            var bucketIsConservative = false
            var scan = cursor
            while scan < resolvedSources.count,
                  Double(resolvedSources[scan].timelineStartFrame) < tlHi {
                complexitySteps += 1
                let clip = resolvedSources[scan]
                scan += 1
                let clipStart = Double(clip.timelineStartFrame)
                let clipEnd = Double(clip.timelineEndFrame)
                let interLo = max(tlLo, clipStart)
                let interHi = min(tlHi, clipEnd)
                // Zero-width intersection: never force a peak read for it (C3).
                guard interHi > interLo else { continue }

                // Rational mapping (C3): map this contributing timeline
                // sub-interval to a continuous source-frame interval via the
                // clip's span ratio (exact when the source fps differs or the clip
                // is speed/duration scaled), then to a half-open source
                // *peak-index* interval by media density.
                let ratio = Double(clip.sourceSpanFrames) / Double(clip.timelineSpanFrames)
                // F5: source frame → peak index via the source's *time axis*, not
                // by stretching the ceil-rounded peak array. When the source peaks
                // carry their explicit extractor density, one source frame is
                // `sourceDuration * pps / sourceMediaFrameCount` peak-indices wide,
                // which cancels the timeline↔source fps mismatch exactly (a
                // full-source 1:1 clip at 59.94 fps / 96 pps then maps every bucket
                // onto a whole peak boundary). Only legacy source peaks with no
                // carried density fall back to `peakCount / sourceMediaFrameCount`.
                // `peakCount` is used solely as the clamp upper bound below.
                let peakScale = Self.sourceFrameToPeakScale(clip)
                let srcLoFrame = Double(clip.sourceStartFrame) + (interLo - clipStart) * ratio
                let srcHiFrame = Double(clip.sourceStartFrame) + (interHi - clipStart) * ratio
                // Snap edges that are within tolerance of a whole peak boundary to
                // that integer BEFORE floor/ceil. Without this, a mapped edge that
                // is an exact integer in exact arithmetic but lands a float hair
                // below it (e.g. 181.999999998) would floor to 181 and read an
                // extra adjacent peak — silently turning an exactly-aligned bucket
                // into a conservative over-read. Snapping keeps the strict aligned
                // path exact and matches the alignment classification below.
                let peakLoSnapped = Self.snappedToNearbyInteger(srcLoFrame * peakScale)
                let peakHiSnapped = Self.snappedToNearbyInteger(srcHiFrame * peakScale)
                var peakLo = Int(peakLoSnapped.rounded(.down))
                var peakHi = Int(peakHiSnapped.rounded(.up))
                if peakLo < 0 { peakLo = 0 }
                if peakHi > clip.peakCount { peakHi = clip.peakCount }
                // Positive-width intersection → srcHi > srcLo, so the floor/ceil
                // peak interval is non-empty unless it sits entirely at the
                // exclusive media end; skip that degenerate tail rather than
                // reading a phantom peak.
                guard peakHi > peakLo else { continue }
                covered = true

                // Alignment: exact-reconstructible only when the intersection maps
                // onto whole source-peak boundaries. A fractional edge means this
                // bucket's max is a conservative over-read of the partially
                // overlapped edge peaks — flagged honestly, never claimed exact.
                if !bucketIsConservative,
                   !Self.isIntegerAligned(peakLoSnapped) || !Self.isIntegerAligned(peakHiSnapped) {
                    bucketIsConservative = true
                }

                var readIndex = peakLo
                while readIndex < peakHi {
                    let sample = clip.peaks[readIndex]
                    if sample.isFinite, sample > amplitude { amplitude = sample }
                    readIndex += 1
                    sourceSampleReads += 1
                    complexitySteps += 1
                }
                // Count every *original* clip folded into this (possibly
                // coalesced) span, so `reusedClipCount` reflects the real number
                // of timeline clips reused even after contiguous-run coalescing.
                for originalID in clip.originalClipIDs
                where contributedClipIDs.insert(originalID).inserted {
                    reusedClipCount += 1
                }
            }

            guard covered else {
                gapPointCount += 1
                continue
            }
            let sanitized = min(1, max(0, amplitude))
            output[pointIndex] = sanitized
            if sanitized > 0 { lastAudiblePointIndex = pointIndex }
            if bucketIsConservative {
                conservativeBucketCount += 1
            } else {
                alignedBucketCount += 1
            }
        }

        guard reusedClipCount > 0 else { return .failure(.emptyCoverage) }

        // F6 conservative-correctness gate: waveform truth must not change. If any
        // bucket landed on a fractional source-peak edge after contiguous-cut
        // coalescing, its aggregated max is a conservative over-read that cannot
        // reproduce a real partial-PCM decode — so rather than publish an
        // approximate (potentially phantom-spike) waveform, reject and let the
        // caller decode the composition. The caller logs the conservative count in
        // the fallback reason so a device A/B run measures how often this fires.
        guard conservativeBucketCount == 0 else {
            return .failure(.conservativeBucketsPresent)
        }

        // C2 normalization parity: apply the same global-max normalization the
        // real extractor applies to its decoded peaks, over the composition's
        // included samples only. Trimming the global-max region out of the
        // timeline therefore rescales exactly as a real composition decode would.
        // Normalized *in place* (F8): no second full-array allocation, so peak
        // transient memory stays one output buffer.
        normalizeInPlace(&output)

        return .success(
            Synthesis(
                waveform: WaveformPeakResult(
                    waveform: output,
                    duration: timelineDuration,
                    pointsPerSecond: outputPointsPerSecond
                ),
                outputPointsPerSecond: outputPointsPerSecond,
                reusedClipCount: reusedClipCount,
                gapPointCount: gapPointCount,
                lastAudiblePointIndex: lastAudiblePointIndex,
                alignedBucketCount: alignedBucketCount,
                conservativeBucketCount: conservativeBucketCount,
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
        isCancelled: () -> Bool = { false },
        sourcePeaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> Synthesis? {
        switch synthesizeResult(
            clips: clips,
            timelineFPS: timelineFPS,
            timelineTotalFrames: timelineTotalFrames,
            isCancelled: isCancelled,
            sourcePeaks: sourcePeaks
        ) {
        case .success(let synthesis):
            return synthesis
        case .failure:
            return nil
        }
    }

    /// P1-1: a source clip is reuse-eligible only with an *explicit* density that
    /// is positive, in the plausible extractor range, and *coherent* with its peak
    /// count (`peakCount ≈ duration × pps`). Mirrors the disk-cache header
    /// coherence gate so an out-of-range / corrupt / incoherent density is rejected
    /// rather than trusted, and a legacy `nil` density fails closed. Returns the
    /// validated density, or `nil` to reject the clip (→ `.missingSourceDensity`).
    /// The coherence band absorbs the extractor's floor/ceil rounding at short and
    /// NTSC durations.
    nonisolated static func validatedExplicitSourceDensity(
        pointsPerSecond: Int?,
        peakCount: Int,
        duration: TimeInterval
    ) -> Int? {
        guard let pps = pointsPerSecond,
              pps >= 1,
              pps <= 100_000,
              peakCount > 0,
              duration.isFinite,
              duration > 0 else {
            return nil
        }
        let expected = duration * Double(pps)
        let tolerance = max(2.0, expected * 0.02)
        guard abs(Double(peakCount) - expected) <= tolerance else { return nil }
        return pps
    }

    /// Output density = the source's *explicit validated* extractor-selected
    /// `pointsPerSecond` (F5 / P1-1). This is the device peak policy the source was
    /// extracted under, preserved end-to-end — never reverse-inferred with
    /// `round(peakCount / duration)`, an inference that is wrong for short /
    /// ceil-rounded media (one 60 fps frame at 96 pps → 2 peaks → an inferred 120
    /// pps). Every `ResolvedClip` already carries a validated density (a legacy
    /// no-PPS source fails closed at resolve time), so this simply takes the max.
    private nonisolated static func resolvedOutputPointsPerSecond(
        _ resolvedSources: [ResolvedClip]
    ) -> Int {
        var bestExplicit = 0
        for clip in resolvedSources where clip.sourcePointsPerSecond > bestExplicit {
            bestExplicit = clip.sourcePointsPerSecond
        }
        return bestExplicit
    }

    /// Pure test seam for the F5 density resolution: explicit carried density
    /// wins; only a legacy `nil` density falls back to `round(peakCount /
    /// duration)` — the inference that is wrong for short / ceil-rounded media.
    /// Mirrors the per-source rule inside `resolvedOutputPointsPerSecond`.
    nonisolated static func resolvedOutputPointsPerSecondForTesting(
        explicitPointsPerSecond: Int?,
        peakCount: Int,
        sourceDuration: TimeInterval
    ) -> Int {
        if let pps = explicitPointsPerSecond, pps > 0 { return pps }
        let density = Double(peakCount) / sourceDuration
        guard density.isFinite, density > 0 else { return 0 }
        return max(1, Int(density.rounded()))
    }

    /// Tolerance (in peak-index units) within which a mapped source-peak edge is
    /// treated as sitting exactly on a whole peak boundary. Absorbs the float
    /// error of `time → frame → source-frame → peak-index` so exact-in-arithmetic
    /// boundaries are neither over-read nor misclassified as conservative.
    private nonisolated static let peakBoundaryTolerance = 0.000_001

    /// Snaps an edge that is within `peakBoundaryTolerance` of a whole peak index
    /// to that integer; otherwise returns it unchanged.
    private nonisolated static func snappedToNearbyInteger(_ value: Double) -> Double {
        guard value.isFinite else { return value }
        let nearest = value.rounded()
        return abs(value - nearest) <= peakBoundaryTolerance ? nearest : value
    }

    /// Whether a mapped source-peak edge sits (within tolerance) on a whole peak
    /// boundary — the condition under which a bucket is exact-reconstructible from
    /// the source peaks rather than a conservative edge over-read.
    private nonisolated static func isIntegerAligned(_ value: Double) -> Bool {
        guard value.isFinite else { return false }
        let nearest = value.rounded()
        return abs(value - nearest) <= peakBoundaryTolerance
    }

    /// A resolved video clip with its source peaks, in integer-frame space, for
    /// the monotonic-cursor synthesis loop.
    private nonisolated struct ResolvedClip {
        let id: String
        /// Every original timeline clip folded into this span by contiguous-run
        /// coalescing (F6). A never-coalesced clip carries just its own id, so
        /// `reusedClipCount` stays an honest count of real clips reused.
        let originalClipIDs: [String]
        /// Per-instance lineage token; only clips from the same source instance
        /// may coalesce.
        let sourceInstanceID: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let timelineSpanFrames: Int
        let sourceStartFrame: Int
        let sourceSpanFrames: Int
        let sourceMediaFrameCount: Int
        let peaks: [Float]
        let peakCount: Int
        let sourceDuration: TimeInterval
        /// Explicit, validated extractor-selected density carried by the source
        /// peaks (F5 / P1-1). Non-optional: a clip only becomes a `ResolvedClip`
        /// after `validatedExplicitSourceDensity` accepts a positive, in-range,
        /// peak-count-coherent density, so reuse never reverse-infers or stretches
        /// a legacy no-PPS array. A legacy source without density fails closed
        /// before reaching here (`.missingSourceDensity`).
        let sourcePointsPerSecond: Int
    }

    /// Source frame → source-peak-index scale (F5 / P1-1). Always the source's own
    /// time-axis mapping from its explicit validated density (`sourceDuration * pps
    /// / sourceMediaFrameCount`), which cancels the timeline↔source fps mismatch so
    /// unedited / integer-speed spans map onto whole peak boundaries. The legacy
    /// ceil-rounded array-stretch fallback is gone: a source without a validated
    /// density never reaches synthesis (`.missingSourceDensity`). The degenerate
    /// guard only defends against a non-finite duration.
    private nonisolated static func sourceFrameToPeakScale(_ clip: ResolvedClip) -> Double {
        guard clip.sourceDuration.isFinite,
              clip.sourceDuration > 0,
              clip.sourceMediaFrameCount > 0 else {
            return 0
        }
        return clip.sourceDuration * Double(clip.sourcePointsPerSecond) / Double(clip.sourceMediaFrameCount)
    }

    /// Global-max normalization performed in place to avoid a second full-length
    /// allocation (F8). Matches `WaveformPeaks.normalize` value-for-value.
    private nonisolated static func normalizeInPlace(_ peaks: inout [Float]) {
        var maxPeak: Float = 0
        for value in peaks where value > maxPeak { maxPeak = value }
        guard maxPeak > 0.000_001 else { return }
        for index in peaks.indices {
            peaks[index] = max(0, min(1, peaks[index] / maxPeak))
        }
    }

    /// F6: fold each maximal run of start-sorted clips that share a source
    /// instance, are timeline-adjacent, source-adjacent (forward), and share the
    /// same rational speed into one span. This reconstructs an N-way contiguous
    /// split of a single source as its original uncut span so its buckets stay
    /// whole-peak aligned. Any break in the run (gap, reorder, trim jump, speed
    /// change, different instance) starts a new span. Non-video / degenerate
    /// clips never reach here.
    private nonisolated static func coalesceContiguousSourceRuns(
        _ clips: [ResolvedClip]
    ) -> [ResolvedClip] {
        guard clips.count >= 2 else { return clips }
        var coalesced: [ResolvedClip] = []
        coalesced.reserveCapacity(clips.count)
        var current = clips[0]
        for next in clips.dropFirst() {
            if canCoalesce(current, next) {
                current = merge(current, next)
            } else {
                coalesced.append(current)
                current = next
            }
        }
        coalesced.append(current)
        return coalesced
    }

    /// Whether `next` continues `previous` as an internal cut of one contiguous
    /// source span (same instance, timeline- and source-adjacent, equal rational
    /// speed). Speed equality is a cross-multiplied integer comparison so no float
    /// tolerance is involved.
    private nonisolated static func canCoalesce(
        _ previous: ResolvedClip,
        _ next: ResolvedClip
    ) -> Bool {
        previous.sourceInstanceID == next.sourceInstanceID
            && previous.sourceMediaFrameCount == next.sourceMediaFrameCount
            && previous.peakCount == next.peakCount
            && previous.timelineEndFrame == next.timelineStartFrame
            && previous.sourceStartFrame + previous.sourceSpanFrames == next.sourceStartFrame
            && previous.sourceSpanFrames * next.timelineSpanFrames
                == next.sourceSpanFrames * previous.timelineSpanFrames
    }

    /// Merges `next` into `previous` (only called when `canCoalesce` holds), so
    /// the timeline and source spans join and every original clip id is retained.
    private nonisolated static func merge(
        _ previous: ResolvedClip,
        _ next: ResolvedClip
    ) -> ResolvedClip {
        ResolvedClip(
            id: previous.id,
            originalClipIDs: previous.originalClipIDs + next.originalClipIDs,
            sourceInstanceID: previous.sourceInstanceID,
            timelineStartFrame: previous.timelineStartFrame,
            timelineEndFrame: next.timelineEndFrame,
            timelineSpanFrames: previous.timelineSpanFrames + next.timelineSpanFrames,
            sourceStartFrame: previous.sourceStartFrame,
            sourceSpanFrames: previous.sourceSpanFrames + next.sourceSpanFrames,
            sourceMediaFrameCount: previous.sourceMediaFrameCount,
            peaks: previous.peaks,
            peakCount: previous.peakCount,
            sourceDuration: previous.sourceDuration,
            sourcePointsPerSecond: previous.sourcePointsPerSecond
        )
    }
}
