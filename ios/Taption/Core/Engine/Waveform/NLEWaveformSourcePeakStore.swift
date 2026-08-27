import Foundation

/// Source-domain waveform peaks (MLT "producer" model).
///
/// Every open-source NLE that stays responsive under cut editing separates the
/// *producer* (a media source, which owns its audio peaks for its whole
/// duration) from the *playlist entry* (an in/out range of that producer placed
/// on the timeline). Trimming a playlist entry changes only in/out — it can
/// never invalidate the producer's peaks. Taption previously fingerprinted the
/// waveform cache with the whole cut list, so a single trim produced a new key,
/// a cache miss and a full re-decode of the composition audio (measured 32.9 s /
/// 33.1 s / 35.7 s on a 27-minute source).
///
/// `NLEWaveformSourcePeakDomain` is the producer side: peaks for one source, on
/// a uniform `pointsPerSecond` grid spanning `duration` (the source's full
/// media duration), plus the set of peak indexes that have actually been
/// observed (`coveredRanges`). Coverage is explicit so a partially-known source
/// can never silently answer for a range it has not seen — that would paint a
/// wrong waveform. Anything not provably covered falls back to extraction.
///
/// Grid convention: peak index `k` covers source *media* time
/// `[k / pointsPerSecond, (k + 1) / pointsPerSecond)`. This is the same
/// convention `NLEMultisourceCompositionBuilder` uses to *request* source
/// ranges, so peaks promoted from a composition decode and peaks re-sliced for
/// a later composition cancel any audio/video clock-skew mapping exactly.
nonisolated struct NLEWaveformSourcePeakDomain: Equatable, Sendable {
    let pointsPerSecond: Int
    let duration: TimeInterval
    private(set) var peaks: [Float]
    /// Merged, sorted, half-open peak-index ranges whose values are real.
    private(set) var coveredRanges: [Range<Int>]

    init?(
        pointsPerSecond: Int,
        duration: TimeInterval,
        peaks: [Float],
        coveredRanges: [Range<Int>]
    ) {
        guard pointsPerSecond > 0,
              duration.isFinite,
              duration > 0,
              !peaks.isEmpty else {
            return nil
        }
        self.pointsPerSecond = pointsPerSecond
        self.duration = duration
        self.peaks = peaks
        self.coveredRanges = Self.merged(coveredRanges, limit: peaks.count)
        guard !self.coveredRanges.isEmpty else { return nil }
    }

    /// A full-coverage domain: every peak is real (a whole-source extraction).
    init?(pointsPerSecond: Int, duration: TimeInterval, peaks: [Float]) {
        self.init(
            pointsPerSecond: pointsPerSecond,
            duration: duration,
            peaks: peaks,
            coveredRanges: [0..<peaks.count]
        )
    }

    var coveredPeakCount: Int {
        coveredRanges.reduce(0) { $0 + $1.count }
    }

    var isFullyCovered: Bool {
        coveredRanges == [0..<peaks.count]
    }

    func covers(_ range: Range<Int>) -> Bool {
        guard !range.isEmpty else { return true }
        guard range.lowerBound >= 0, range.upperBound <= peaks.count else { return false }
        return coveredRanges.contains { $0.lowerBound <= range.lowerBound && $0.upperBound >= range.upperBound }
    }

    func slice(_ range: Range<Int>) -> ArraySlice<Float>? {
        guard covers(range) else { return nil }
        return peaks[range]
    }

    /// True when `other` describes the same grid, so their peak indexes are
    /// interchangeable.
    func sharesGrid(with other: NLEWaveformSourcePeakDomain) -> Bool {
        pointsPerSecond == other.pointsPerSecond
            && peaks.count == other.peaks.count
            && abs(duration - other.duration) <= (1.0 / Double(pointsPerSecond))
    }

    static func merged(_ ranges: [Range<Int>], limit: Int) -> [Range<Int>] {
        let clamped = ranges.compactMap { range -> Range<Int>? in
            let lower = max(0, range.lowerBound)
            let upper = min(limit, range.upperBound)
            return upper > lower ? lower..<upper : nil
        }
        .sorted { $0.lowerBound < $1.lowerBound }
        guard var current = clamped.first else { return [] }
        var result: [Range<Int>] = []
        for range in clamped.dropFirst() {
            if range.lowerBound <= current.upperBound {
                current = current.lowerBound..<max(current.upperBound, range.upperBound)
            } else {
                result.append(current)
                current = range
            }
        }
        result.append(current)
        return result
    }

    /// Indexes covered by `self` and by `other` (both must share a grid).
    private func overlappingRanges(with other: NLEWaveformSourcePeakDomain) -> [Range<Int>] {
        var result: [Range<Int>] = []
        for lhs in coveredRanges {
            for rhs in other.coveredRanges {
                let lower = max(lhs.lowerBound, rhs.lowerBound)
                let upper = min(lhs.upperBound, rhs.upperBound)
                if upper > lower {
                    result.append(lower..<upper)
                }
            }
        }
        return Self.merged(result, limit: peaks.count)
    }

    private func maximum(over ranges: [Range<Int>]) -> Float {
        var maximum: Float = 0
        for range in ranges {
            for index in range where peaks[index] > maximum {
                maximum = peaks[index]
            }
        }
        return maximum
    }

    nonisolated enum PromotionOutcome: Equatable, Sendable {
        case stored(coveredPeakCount: Int)
        case replaced(coveredPeakCount: Int)
        case extended(addedPeakCount: Int)
        case ignored(reason: String)

        var label: String {
            switch self {
            case .stored: return "stored"
            case .replaced: return "replaced"
            case .extended: return "extended"
            case .ignored(let reason): return "ignored_\(reason)"
            }
        }
    }

    /// Fail-closed merge of a newly observed domain into an existing one.
    ///
    /// Peaks are normalized per extraction, so two decodes of different
    /// timeline subsets carry different absolute scales. Merging is therefore
    /// only allowed when the two agree on enough shared, audible ground to
    /// calibrate the incoming scale; otherwise the existing domain is kept
    /// untouched and the caller re-extracts rather than painting a seam.
    static func merging(
        existing: NLEWaveformSourcePeakDomain?,
        incoming: NLEWaveformSourcePeakDomain,
        minimumCalibrationPeakCount: Int = 32,
        minimumCalibrationAmplitude: Float = 0.01
    ) -> (domain: NLEWaveformSourcePeakDomain, outcome: PromotionOutcome) {
        guard let existing else {
            return (incoming, .stored(coveredPeakCount: incoming.coveredPeakCount))
        }
        guard existing.sharesGrid(with: incoming) else {
            // A different extraction grid (device profile / media change).
            // The newest observation defines the grid; mixing is not sound.
            return (incoming, .replaced(coveredPeakCount: incoming.coveredPeakCount))
        }
        let existingCovered = existing.coveredRanges
        let addedRanges = subtracting(incoming.coveredRanges, existingCovered)
        guard !addedRanges.isEmpty else {
            return (existing, .ignored(reason: "no_new_coverage"))
        }
        if incoming.covers(allOf: existingCovered) {
            return (incoming, .replaced(coveredPeakCount: incoming.coveredPeakCount))
        }
        let overlap = existing.overlappingRanges(with: incoming)
        let overlapCount = overlap.reduce(0) { $0 + $1.count }
        guard overlapCount >= minimumCalibrationPeakCount else {
            return (existing, .ignored(reason: "no_calibration_overlap"))
        }
        let existingMaximum = existing.maximum(over: overlap)
        let incomingMaximum = incoming.maximum(over: overlap)
        guard existingMaximum >= minimumCalibrationAmplitude,
              incomingMaximum >= minimumCalibrationAmplitude else {
            return (existing, .ignored(reason: "silent_calibration_overlap"))
        }
        let scale = existingMaximum / incomingMaximum
        var merged = existing
        var addedPeakCount = 0
        for range in addedRanges {
            for index in range {
                merged.peaks[index] = max(0, min(1, incoming.peaks[index] * scale))
            }
            addedPeakCount += range.count
        }
        merged.coveredRanges = Self.merged(
            existingCovered + addedRanges,
            limit: merged.peaks.count
        )
        return (merged, .extended(addedPeakCount: addedPeakCount))
    }

    private func covers(allOf ranges: [Range<Int>]) -> Bool {
        ranges.allSatisfy { covers($0) }
    }

    private static func subtracting(
        _ ranges: [Range<Int>],
        _ subtrahend: [Range<Int>]
    ) -> [Range<Int>] {
        var remaining = ranges
        for cut in subtrahend {
            var next: [Range<Int>] = []
            for range in remaining {
                if cut.upperBound <= range.lowerBound || cut.lowerBound >= range.upperBound {
                    next.append(range)
                    continue
                }
                if cut.lowerBound > range.lowerBound {
                    next.append(range.lowerBound..<cut.lowerBound)
                }
                if cut.upperBound < range.upperBound {
                    next.append(cut.upperBound..<range.upperBound)
                }
            }
            remaining = next
        }
        return remaining.filter { !$0.isEmpty }
    }
}

/// Canonical source identity for the peak store.
///
/// A file-backed source is identified by `WaveformAsyncLoader.canonicalMediaCacheKey`
/// (standardized path + byte size + mtime). A Photos-backed source has no stable
/// file URL at all — its clips carry a `ph://` identifier URL — so the file
/// branch produced no identity and the whole producer store stayed empty on
/// Photos projects (device log 01.05.02/534: `source_identity_missing`, then a
/// 32.9 s re-extraction on every trim).
///
/// The Photos identity is deliberately at least as strict as the file one:
/// - the PHAsset local identifier is globally unique per asset in the library,
///   canonically normalized so `ph://X`, `ph:///X` and percent-encoded forms
///   collapse to one value (and never to a *different* asset's value);
/// - plus the media's own frame count, duration and rate, which play the role
///   file size + mtime play for a file. An asset edited in place, replaced, or
///   re-imported at a different length yields a different key and falls back to
///   extraction rather than reusing peaks for content that no longer matches.
///
/// Anything without one of these two identities (no source URL, an unknown
/// scheme, an empty identifier, a non-positive media duration) returns `nil`
/// and keeps the extraction path — a weak identity would silently paint one
/// source's waveform onto another.
nonisolated enum NLEWaveformSourceIdentity {
    static func photoLibrary(
        identifier: String?,
        sourceMediaFrameCount: Int,
        sourceMediaDuration: TimeInterval,
        fps: Double
    ) -> String? {
        guard let normalized = ProjectPhotoLibraryIdentifierPolicy
            .normalizedIdentifier(identifier),
            !normalized.isEmpty,
            sourceMediaFrameCount > 0,
            sourceMediaDuration.isFinite,
            sourceMediaDuration > 0
        else {
            return nil
        }
        return [
            "photos",
            normalized,
            "\(sourceMediaFrameCount)",
            "\(Int((sourceMediaDuration * 1_000).rounded()))",
            "\(Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded()))"
        ].joined(separator: "|")
    }

    /// The Photos identity for `clip`, or `nil` when the clip is not a
    /// Photos-backed source (the caller then tries the file identity).
    static func photoLibrary(for clip: AISSProjectMappedClip) -> String? {
        guard let sourceURL = clip.sourceURL,
              sourceURL.scheme?.lowercased() == "ph",
              let identifier = ProjectPhotoLibraryIdentifierPolicy.identifier(from: sourceURL)
        else {
            return nil
        }
        return photoLibrary(
            identifier: identifier,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps
        )
    }

    /// Memo key used to collapse repeated identity resolution across the clips
    /// of one source. It must carry the same media triple the identity does, so
    /// two clips that disagree about the media never share a resolved key.
    static func resolutionMemoKey(for clip: AISSProjectMappedClip) -> String {
        let sourceReference = clip.sourceURL
            .map(ProjectPhotoLibraryIdentifierPolicy.runtimeSourceIdentity(for:))
            ?? "nil"
        return [
            sourceReference,
            "\(clip.sourceMediaFrameCount)",
            "\(Int((clip.sourceMediaDuration * 1_000).rounded()))",
            "\(Int((FrameClockSync.normalizeFPS(clip.fps) * 1_000).rounded()))"
        ].joined(separator: "|")
    }
}

/// Bounded in-memory registry of source-domain peaks, keyed by the canonical
/// media identity (`NLEWaveformSourceIdentity`) — never by a cut list. A 30-minute source is ~180k peaks (~720 KB), so a small LRU bound
/// keeps the worst case near 3 MB while covering every source a single project
/// realistically references.
@MainActor
final class NLEWaveformSourcePeakStore {
    /// Everything needed to map a completed timeline waveform back into source
    /// domain. Captured when the composition that produced those peaks is
    /// applied, so promotion never has to guess which clip list the peaks
    /// describe.
    struct PromotionContext {
        let cacheKey: String
        let clips: [AISSProjectMappedClip]
        let timelineFPS: Double
        let sourceKeyByClipID: [String: String]
    }

    static let maximumDomainCount = 4

    private(set) var domains: [String: NLEWaveformSourcePeakDomain] = [:]
    private var accessOrder: [String] = []
    var promotionContext: PromotionContext?
    /// `projectPath|sourceKey` pairs whose full-coverage domain has already
    /// been persisted to (or restored from) that project bundle, so repeated
    /// promotions of the same coverage do not rewrite an identical asset.
    /// Purely an I/O dedupe — correctness never depends on it (the bundle save
    /// itself is idempotent), and the key includes the project so the same
    /// source opened in another project still persists there.
    private var persistedFullCoverageAssetPairs: Set<String> = []

    func markFullCoverageAssetPersisted(projectPath: String, sourceKey: String) {
        persistedFullCoverageAssetPairs.insert("\(projectPath)|\(sourceKey)")
    }

    func unmarkFullCoverageAssetPersisted(projectPath: String, sourceKey: String) {
        persistedFullCoverageAssetPairs.remove("\(projectPath)|\(sourceKey)")
    }

    func isFullCoverageAssetPersisted(projectPath: String, sourceKey: String) -> Bool {
        persistedFullCoverageAssetPairs.contains("\(projectPath)|\(sourceKey)")
    }

    func domain(for key: String) -> NLEWaveformSourcePeakDomain? {
        guard let domain = domains[key] else { return nil }
        touch(key)
        return domain
    }

    @discardableResult
    func promote(
        _ incoming: NLEWaveformSourcePeakDomain,
        for key: String
    ) -> NLEWaveformSourcePeakDomain.PromotionOutcome {
        guard !key.isEmpty else {
            return .ignored(reason: "empty_key")
        }
        let (merged, outcome) = NLEWaveformSourcePeakDomain.merging(
            existing: domains[key],
            incoming: incoming
        )
        if case .ignored = outcome {
            return outcome
        }
        domains[key] = merged
        touch(key)
        while accessOrder.count > Self.maximumDomainCount {
            let evicted = accessOrder.removeFirst()
            domains.removeValue(forKey: evicted)
        }
        return outcome
    }

    func removeAll() {
        domains.removeAll()
        accessOrder.removeAll()
        promotionContext = nil
        persistedFullCoverageAssetPairs.removeAll()
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}

/// Pure timeline <-> source peak mapping.
///
/// The run model is taken verbatim from `NLEMultisourceCompositionBuilder`:
/// audio is inserted per *audio run* (consecutive same-source, timeline- and
/// source-contiguous clips coalesced into one insertion), so slicing by run
/// reproduces exactly the ranges the composition would have decoded.
nonisolated enum NLEWaveformDerivedAssembly {
    struct Run: Equatable, Sendable {
        let sourceKey: String
        let sourceMediaDuration: TimeInterval
        /// Timeline peak indexes this run occupies.
        let outputRange: Range<Int>
        /// First source peak index this run reads.
        let sourceStartIndex: Int
    }

    struct Plan: Equatable, Sendable {
        let runs: [Run]
        let pointsPerSecond: Int
        let outputPeakCount: Int
        let timelineDuration: TimeInterval
    }

    enum PlanOutcome: Equatable, Sendable {
        case planned(Plan)
        case unavailable(reason: String)
    }

    enum AssemblyOutcome: Equatable, Sendable {
        case assembled(
            waveform: WaveformPeakResult,
            sourceKeys: [String],
            runCount: Int
        )
        case unavailable(reason: String)
    }

    enum DecomposeOutcome: Equatable, Sendable {
        case decomposed([String: NLEWaveformSourcePeakDomain])
        case unavailable(reason: String)
    }

    /// A run's source and timeline durations must match to within half a peak
    /// bucket. Anything else is a speed/retime change the composition would
    /// resample; slicing would silently paint the wrong waveform.
    static func peakIndex(seconds: TimeInterval, pointsPerSecond: Int) -> Int {
        guard seconds.isFinite else { return 0 }
        return Int((seconds * Double(pointsPerSecond)).rounded())
    }

    /// Recovers the extractor's integer grid rate from a peak array and the
    /// duration it is presented at.
    ///
    /// `pointsPerSecond` is an integer by construction
    /// (`AudioWaveformExtractor.ExtractionPolicy`), so this is a search over
    /// integers, not a fit. The exact inverse is tried first. It can miss
    /// legitimately: the peak count comes from the decoded *composition*
    /// duration while the presented duration is the frame-exact timeline
    /// duration, and the two can disagree by a frame or two.
    ///
    /// The fallback therefore accepts the nearest integer only when the
    /// duration it implies (`peakCount / candidate`) agrees with the presented
    /// duration to within 0.2%. Adjacent candidates imply durations ~1% apart,
    /// so this stays unambiguous by a factor of five while absorbing the
    /// composition-vs-frame-time drift. A genuinely inconsistent pair still
    /// returns `nil` and keeps the extraction path.
    static func resolvedPointsPerSecond(
        peakCount: Int,
        duration: TimeInterval
    ) -> Int? {
        guard peakCount > 0, duration.isFinite, duration > 0 else { return nil }
        let estimated = Double(peakCount) / duration
        guard estimated.isFinite, estimated >= 1 else { return nil }
        let base = Int(estimated.rounded())
        for candidate in [base, base - 1, base + 1] where candidate >= 1 {
            if AudioWaveformExtractor.waveformPointCount(
                duration: duration,
                pointsPerSecond: candidate
            ) == peakCount {
                return candidate
            }
        }
        guard base >= 1 else { return nil }
        let impliedDuration = Double(peakCount) / Double(base)
        let tolerance = max(0.25, duration * 0.002)
        guard abs(impliedDuration - duration) <= tolerance else { return nil }
        return base
    }

    static func plan(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        pointsPerSecond: Int,
        sourceKeyByClipID: [String: String],
        minimumTimelineFrames: Int = 0,
        sourceRangeTolerancePeaks: Int = 2
    ) -> PlanOutcome {
        guard pointsPerSecond > 0 else {
            return .unavailable(reason: "invalid_points_per_second")
        }
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let videoClips = clips.filter {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }
        guard !videoClips.isEmpty else {
            return .unavailable(reason: "no_video_clips")
        }
        let trackKeys = Set(
            videoClips.map { "\($0.timelineTrackType)|\($0.timelineTrackOrder)|\($0.timelineTrackID)" }
        )
        guard trackKeys.count == 1 else {
            return .unavailable(reason: "multi_track_timeline")
        }
        guard videoClips.allSatisfy({ sourceKeyByClipID[$0.id]?.isEmpty == false }) else {
            return .unavailable(reason: "source_identity_missing")
        }
        let clipByID = Dictionary(videoClips.map { ($0.id, $0) }) { lhs, _ in lhs }
        let audioRuns = NLEMultisourceCompositionBuilder.audioRuns(for: videoClips)
        guard !audioRuns.isEmpty else {
            return .unavailable(reason: "no_audio_runs")
        }
        let timelineEndFrame = max(
            videoClips.map(\.timelineEndFrame).max() ?? 0,
            minimumTimelineFrames
        )
        let timelineDuration = FrameClockSync.time(
            for: timelineEndFrame,
            fps: normalizedTimelineFPS
        )
        guard timelineDuration > 0 else {
            return .unavailable(reason: "empty_timeline")
        }
        let outputPeakCount = AudioWaveformExtractor.waveformPointCount(
            duration: timelineDuration,
            pointsPerSecond: pointsPerSecond
        )
        let bucketSeconds = 1.0 / Double(pointsPerSecond)
        // A run whose source and timeline spans differ is retimed, and the
        // composition resamples its audio — slicing would paint the wrong
        // waveform. Allow one timeline frame of bookkeeping difference (the
        // composition's own scaleTimeRange rounding) and reject anything above
        // it: even a 1.001x speed change on a long clip is seconds off, three
        // orders of magnitude beyond this bound.
        let retimeToleranceSeconds = max(
            bucketSeconds / 2,
            normalizedTimelineFPS > 0 ? 1.0 / normalizedTimelineFPS : bucketSeconds / 2
        )

        var runs: [Run] = []
        var previousOutputEnd = 0
        for audioRun in audioRuns {
            guard let firstClip = clipByID[audioRun.firstClipID],
                  let sourceKey = sourceKeyByClipID[audioRun.firstClipID],
                  !sourceKey.isEmpty else {
                return .unavailable(reason: "source_identity_missing")
            }
            let sourceFPS = FrameClockSync.normalizeFPS(audioRun.sourceFPS)
            let sourceStartSeconds = FrameClockSync.time(
                for: audioRun.sourceStartFrame,
                fps: sourceFPS
            )
            let sourceEndSeconds = FrameClockSync.time(
                for: audioRun.sourceEndFrame,
                fps: sourceFPS
            )
            let timelineStartSeconds = FrameClockSync.time(
                for: audioRun.timelineStartFrame,
                fps: normalizedTimelineFPS
            )
            let timelineEndSeconds = FrameClockSync.time(
                for: audioRun.timelineEndFrame,
                fps: normalizedTimelineFPS
            )
            let sourceSpan = sourceEndSeconds - sourceStartSeconds
            let timelineSpan = timelineEndSeconds - timelineStartSeconds
            guard sourceSpan > 0, timelineSpan > 0 else {
                return .unavailable(reason: "empty_run")
            }
            guard abs(sourceSpan - timelineSpan) <= retimeToleranceSeconds else {
                return .unavailable(reason: "time_scaled_run")
            }
            let sourceMediaDuration = max(
                firstClip.sourceMediaDuration,
                FrameClockSync.time(
                    for: audioRun.sourceMediaFrameCount,
                    fps: sourceFPS
                )
            )
            guard sourceMediaDuration > 0 else {
                return .unavailable(reason: "unknown_source_duration")
            }
            guard sourceEndSeconds
                <= sourceMediaDuration + (Double(sourceRangeTolerancePeaks) * bucketSeconds) else {
                return .unavailable(reason: "source_range_out_of_bounds")
            }
            var outputStart = peakIndex(
                seconds: timelineStartSeconds,
                pointsPerSecond: pointsPerSecond
            )
            var outputEnd = peakIndex(
                seconds: timelineEndSeconds,
                pointsPerSecond: pointsPerSecond
            )
            outputStart = max(0, min(outputPeakCount, outputStart))
            outputEnd = max(outputStart, min(outputPeakCount, outputEnd))
            guard outputStart >= previousOutputEnd else {
                return .unavailable(reason: "overlapping_runs")
            }
            previousOutputEnd = outputEnd
            guard outputEnd > outputStart else { continue }
            let sourceStartIndex = peakIndex(
                seconds: sourceStartSeconds,
                pointsPerSecond: pointsPerSecond
            )
            guard sourceStartIndex >= 0 else {
                return .unavailable(reason: "source_range_out_of_bounds")
            }
            runs.append(
                Run(
                    sourceKey: sourceKey,
                    sourceMediaDuration: sourceMediaDuration,
                    outputRange: outputStart..<outputEnd,
                    sourceStartIndex: sourceStartIndex
                )
            )
        }
        guard !runs.isEmpty else {
            return .unavailable(reason: "no_audible_runs")
        }
        return .planned(
            Plan(
                runs: runs,
                pointsPerSecond: pointsPerSecond,
                outputPeakCount: outputPeakCount,
                timelineDuration: timelineDuration
            )
        )
    }

    /// Slices the timeline waveform out of the resident source peaks. Pure
    /// array work — no decode, no I/O.
    static func assemble(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        minimumTimelineFrames: Int = 0,
        sourceKeyByClipID: [String: String],
        domains: [String: NLEWaveformSourcePeakDomain],
        sourceRangeTolerancePeaks: Int = 2
    ) -> AssemblyOutcome {
        guard !domains.isEmpty else {
            return .unavailable(reason: "no_source_peaks")
        }
        let gridPointsPerSecond = domains.values.map(\.pointsPerSecond)
        guard let pointsPerSecond = gridPointsPerSecond.first,
              gridPointsPerSecond.allSatisfy({ $0 == pointsPerSecond }) else {
            return .unavailable(reason: "mixed_source_grids")
        }
        let planOutcome = plan(
            clips: clips,
            timelineFPS: timelineFPS,
            pointsPerSecond: pointsPerSecond,
            sourceKeyByClipID: sourceKeyByClipID,
            minimumTimelineFrames: minimumTimelineFrames,
            sourceRangeTolerancePeaks: sourceRangeTolerancePeaks
        )
        guard case .planned(let plan) = planOutcome else {
            if case .unavailable(let reason) = planOutcome {
                return .unavailable(reason: reason)
            }
            return .unavailable(reason: "plan_failed")
        }
        var output = [Float](repeating: 0, count: plan.outputPeakCount)
        var usedSourceKeys: [String] = []
        for run in plan.runs {
            guard let domain = domains[run.sourceKey] else {
                return .unavailable(reason: "source_peaks_missing")
            }
            guard domain.pointsPerSecond == plan.pointsPerSecond else {
                return .unavailable(reason: "mixed_source_grids")
            }
            var length = run.outputRange.count
            let overflow = (run.sourceStartIndex + length) - domain.peaks.count
            if overflow > 0 {
                guard overflow <= sourceRangeTolerancePeaks else {
                    return .unavailable(reason: "source_range_out_of_bounds")
                }
                length -= overflow
            }
            guard length > 0 else {
                return .unavailable(reason: "source_range_out_of_bounds")
            }
            let sourceRange = run.sourceStartIndex..<(run.sourceStartIndex + length)
            guard let slice = domain.slice(sourceRange) else {
                return .unavailable(reason: "source_peaks_missing")
            }
            let outputRange = run.outputRange.lowerBound..<(run.outputRange.lowerBound + length)
            output.replaceSubrange(outputRange, with: slice)
            if !usedSourceKeys.contains(run.sourceKey) {
                usedSourceKeys.append(run.sourceKey)
            }
        }
        return .assembled(
            waveform: WaveformPeakResult(
                waveform: WaveformPeaks.normalize(output),
                duration: plan.timelineDuration
            ),
            sourceKeys: usedSourceKeys,
            runCount: plan.runs.count
        )
    }

    /// Maps a completed *timeline* waveform back onto its sources so a later
    /// trim can be served without decoding. The inverse of `assemble`, using
    /// the identical run mapping.
    static func decompose(
        timelinePeaks: [Float],
        timelineDuration: TimeInterval,
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        sourceKeyByClipID: [String: String]
    ) -> DecomposeOutcome {
        guard !timelinePeaks.isEmpty else {
            return .unavailable(reason: "empty_peaks")
        }
        guard let pointsPerSecond = resolvedPointsPerSecond(
            peakCount: timelinePeaks.count,
            duration: timelineDuration
        ) else {
            return .unavailable(reason: "nonuniform_peak_grid")
        }
        let planOutcome = plan(
            clips: clips,
            timelineFPS: timelineFPS,
            pointsPerSecond: pointsPerSecond,
            sourceKeyByClipID: sourceKeyByClipID
        )
        guard case .planned(let plan) = planOutcome else {
            if case .unavailable(let reason) = planOutcome {
                return .unavailable(reason: reason)
            }
            return .unavailable(reason: "plan_failed")
        }
        // Sanity check only: the strong proof that these peaks describe these
        // clips is the caller's exact promotion-context match. The decoded
        // composition duration and the frame-exact timeline duration routinely
        // differ by a frame or two, so bound this at one second of peaks —
        // still ~1600x tighter than a 27-minute timeline, and every per-run
        // write below is independently clamped to the array.
        let peakCountTolerance = max(2, plan.pointsPerSecond)
        guard abs(plan.outputPeakCount - timelinePeaks.count) <= peakCountTolerance else {
            return .unavailable(reason: "timeline_peak_count_mismatch")
        }
        var buffers: [String: [Float]] = [:]
        var coverage: [String: [Range<Int>]] = [:]
        var durations: [String: TimeInterval] = [:]
        for run in plan.runs {
            let sourcePeakCount = AudioWaveformExtractor.waveformPointCount(
                duration: run.sourceMediaDuration,
                pointsPerSecond: pointsPerSecond
            )
            guard sourcePeakCount > 0 else { continue }
            if buffers[run.sourceKey] == nil {
                buffers[run.sourceKey] = [Float](repeating: 0, count: sourcePeakCount)
                coverage[run.sourceKey] = []
                durations[run.sourceKey] = run.sourceMediaDuration
            }
            guard var buffer = buffers[run.sourceKey],
                  buffer.count == sourcePeakCount else {
                return .unavailable(reason: "inconsistent_source_duration")
            }
            var length = min(run.outputRange.count, timelinePeaks.count - run.outputRange.lowerBound)
            length = min(length, buffer.count - run.sourceStartIndex)
            guard length > 0 else { continue }
            let outputRange = run.outputRange.lowerBound..<(run.outputRange.lowerBound + length)
            let sourceRange = run.sourceStartIndex..<(run.sourceStartIndex + length)
            buffer.replaceSubrange(sourceRange, with: timelinePeaks[outputRange])
            buffers[run.sourceKey] = buffer
            coverage[run.sourceKey, default: []].append(sourceRange)
        }
        var result: [String: NLEWaveformSourcePeakDomain] = [:]
        for (key, buffer) in buffers {
            guard let duration = durations[key],
                  let domain = NLEWaveformSourcePeakDomain(
                      pointsPerSecond: pointsPerSecond,
                      duration: duration,
                      peaks: buffer,
                      coveredRanges: coverage[key] ?? []
                  ) else {
                continue
            }
            result[key] = domain
        }
        guard !result.isEmpty else {
            return .unavailable(reason: "no_source_coverage")
        }
        return .decomposed(result)
    }
}
