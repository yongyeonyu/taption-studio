import Foundation
import TaptionSubtitlePolicy

/// One decoder word with its alignment time, engine independent.
///
/// WhisperKit's `WordTiming` is mapped onto this at the runtime boundary so the
/// pipeline (and its tests) never need the WhisperKit module. An Apple
/// `SpeechTranscriber` word range maps onto the same shape if that engine ever
/// exposes one.
nonisolated struct SubtitleWordTiming: Equatable, Sendable {
    /// Exact decoder text, including any leading separator carried by the
    /// tokenizer. Keeping it verbatim lets the immutable recognition record be
    /// reconstructed without borrowing the editable subtitle text.
    let text: String
    /// Decoder token ids that produced `text`. These are evidence only; a token
    /// is not presented as a user-visible character boundary.
    let tokenIDs: [Int]
    /// Strategy that produced this boundary. Final STT fusion may retain
    /// multiple word-boundary provenances, so the word must carry its own
    /// attribution instead of relying on provenance-table ordering.
    let provenanceStrategyID: String?
    let start: TimeInterval
    let end: TimeInterval
    let probability: Double

    init(
        text: String = "",
        tokenIDs: [Int] = [],
        provenanceStrategyID: String? = nil,
        start: TimeInterval,
        end: TimeInterval,
        probability: Double
    ) {
        self.text = text
        self.tokenIDs = tokenIDs
        self.provenanceStrategyID = provenanceStrategyID
        let safeStart = start.isFinite ? max(0, start) : 0
        self.start = safeStart
        self.end = end.isFinite ? max(safeStart, end) : safeStart
        self.probability = probability.isFinite ? min(1, max(0, probability)) : 0
    }
}

/// Sorted snap targets derived from decoder word timings (S2 ①).
nonisolated struct SubtitleWordBoundaryTable: Equatable, Sendable {
    let starts: [TimeInterval]
    let ends: [TimeInterval]

    static let empty = SubtitleWordBoundaryTable(starts: [], ends: [])

    private init(starts: [TimeInterval], ends: [TimeInterval]) {
        self.starts = starts
        self.ends = ends
    }

    /// Words below `policy.wordBoundaryMinimumProbability` are dropped: a
    /// low-probability DTW alignment is exactly the one that would drag a
    /// caption edge to the wrong place.
    init(wordTimings: [SubtitleWordTiming], policy: SubtitleTimingPolicy) {
        let usable = wordTimings.filter {
            $0.probability >= policy.wordBoundaryMinimumProbability && $0.end > $0.start
        }
        starts = Set(usable.map(\.start)).sorted()
        ends = Set(usable.map(\.end)).sorted()
    }

    var isEmpty: Bool {
        starts.isEmpty && ends.isEmpty
    }

    var boundaryCount: Int {
        starts.count + ends.count
    }

    func nearestStart(to time: TimeInterval, within tolerance: TimeInterval) -> TimeInterval? {
        SubtitleTimingSnapSearch.nearest(to: time, in: starts, within: tolerance)
    }

    func nearestEnd(to time: TimeInterval, within tolerance: TimeInterval) -> TimeInterval? {
        SubtitleTimingSnapSearch.nearest(to: time, in: ends, within: tolerance)
    }
}

/// Sorted snap targets derived from the VAD speech ranges the recognition job
/// already computed (S2 ②). No new audio analysis is performed.
nonisolated struct SubtitleSpeechEdgeTable: Equatable, Sendable {
    let speechStarts: [TimeInterval]
    let speechEnds: [TimeInterval]

    static let empty = SubtitleSpeechEdgeTable(speechStarts: [], speechEnds: [])

    private init(speechStarts: [TimeInterval], speechEnds: [TimeInterval]) {
        self.speechStarts = speechStarts
        self.speechEnds = speechEnds
    }

    init(speechRanges: [RecognitionTimeRange]) {
        let usable = speechRanges.filter {
            $0.start.isFinite && $0.end.isFinite && $0.end > $0.start
        }
        speechStarts = Set(usable.map { max(0, $0.start) }).sorted()
        speechEnds = Set(usable.map { max(0, $0.end) }).sorted()
    }

    var isEmpty: Bool {
        speechStarts.isEmpty && speechEnds.isEmpty
    }

    var edgeCount: Int {
        speechStarts.count + speechEnds.count
    }

    func nearestSpeechStart(to time: TimeInterval, within tolerance: TimeInterval) -> TimeInterval? {
        SubtitleTimingSnapSearch.nearest(to: time, in: speechStarts, within: tolerance)
    }

    func nearestSpeechEnd(to time: TimeInterval, within tolerance: TimeInterval) -> TimeInterval? {
        SubtitleTimingSnapSearch.nearest(to: time, in: speechEnds, within: tolerance)
    }
}

nonisolated enum SubtitleTimingSnapSearch {
    /// Nearest value within tolerance. Ties resolve to the earlier candidate so
    /// the result is a pure function of the inputs.
    static func nearest(
        to time: TimeInterval,
        in sorted: [TimeInterval],
        within tolerance: TimeInterval
    ) -> TimeInterval? {
        guard !sorted.isEmpty, tolerance > 0, time.isFinite else { return nil }
        var low = 0
        var high = sorted.count
        while low < high {
            let mid = (low + high) / 2
            if sorted[mid] < time {
                low = mid + 1
            } else {
                high = mid
            }
        }
        var best: TimeInterval?
        var bestDistance = TimeInterval.greatestFiniteMagnitude
        for index in [low - 1, low] where sorted.indices.contains(index) {
            let distance = abs(sorted[index] - time)
            if distance < bestDistance - 1e-12 {
                best = sorted[index]
                bestDistance = distance
            }
        }
        guard let best, bestDistance <= tolerance + 1e-12 else { return nil }
        return best
    }
}

/// Everything the post-processing stage needs, assembled once per recognition
/// window by the engine runtime.
///
/// `.inactive` is the default everywhere, so a caller that has not opted in gets
/// byte-identical pre-S2 behaviour.
nonisolated struct SubtitleTimingRefinementContext: Equatable, Sendable {
    let policy: SubtitleTimingPolicy
    let languageTag: String?
    let dlTimingProfile: SubtitleDLTimingProfile?
    /// Cumulative decoder evidence. The boundary table below is a filtered
    /// projection used for snapping; this full list is retained for the
    /// immutable word/grapheme analysis asset.
    let wordTimings: [SubtitleWordTiming]
    let wordBoundaries: SubtitleWordBoundaryTable
    let speechEdges: SubtitleSpeechEdgeTable
    /// Timeline FPS. `nil` disables frame quantization instead of assuming a
    /// rate — the A-1 fail-closed rule forbids a 30 fps substitute.
    let framesPerSecond: Double?
    let jobID: UUID?
    let windowID: UUID?
    let windowRange: RecognitionTimeRange?
    /// DTW cost measured by the decoder for this window, carried straight into
    /// the probe so the word-timestamp price is visible per run.
    let wordTimestampElapsed: TimeInterval?
    let wordTimestampAlignmentRuns: Int?
    /// Whether the loaded decoder exposes alignment heads at all.
    let wordTimestampsSupported: Bool?
    /// Exact engine/model/hash/parameter identity for the boundary evidence in
    /// `wordBoundaries`. Kept independent from subtitle text and timing values.
    let wordBoundaryProvenance: SpeechAnalysisProvenance?

    static let inactive = SubtitleTimingRefinementContext(
        policy: .disabled,
        languageTag: nil,
        dlTimingProfile: nil,
        wordTimings: [],
        wordBoundaries: .empty,
        speechEdges: .empty,
        framesPerSecond: nil,
        jobID: nil,
        windowID: nil,
        windowRange: nil,
        wordTimestampElapsed: nil,
        wordTimestampAlignmentRuns: nil,
        wordTimestampsSupported: nil,
        wordBoundaryProvenance: nil
    )

    init(
        policy: SubtitleTimingPolicy,
        languageTag: String?,
        dlTimingProfile: SubtitleDLTimingProfile? = nil,
        wordTimings: [SubtitleWordTiming] = [],
        wordBoundaries: SubtitleWordBoundaryTable = .empty,
        speechEdges: SubtitleSpeechEdgeTable = .empty,
        framesPerSecond: Double? = nil,
        jobID: UUID? = nil,
        windowID: UUID? = nil,
        windowRange: RecognitionTimeRange? = nil,
        wordTimestampElapsed: TimeInterval? = nil,
        wordTimestampAlignmentRuns: Int? = nil,
        wordTimestampsSupported: Bool? = nil,
        wordBoundaryProvenance: SpeechAnalysisProvenance? = nil
    ) {
        self.policy = policy
        self.languageTag = languageTag
        self.dlTimingProfile = dlTimingProfile
        self.wordTimings = wordTimings
        self.wordBoundaries = wordBoundaries
        self.speechEdges = speechEdges
        self.framesPerSecond = framesPerSecond.flatMap {
            $0.isFinite && $0 > 0 ? $0 : nil
        }
        self.jobID = jobID
        self.windowID = windowID
        self.windowRange = windowRange
        self.wordTimestampElapsed = wordTimestampElapsed
        self.wordTimestampAlignmentRuns = wordTimestampAlignmentRuns
        self.wordTimestampsSupported = wordTimestampsSupported
        self.wordBoundaryProvenance = wordBoundaryProvenance
    }

    var isActive: Bool {
        policy.isActive
    }

    /// A copy scoped to one publish window, keeping the same policy and tables.
    func scoped(jobID: UUID?, windowID: UUID?, windowRange: RecognitionTimeRange?) -> Self {
        return SubtitleTimingRefinementContext(
            policy: policy,
            languageTag: languageTag,
            dlTimingProfile: dlTimingProfile,
            wordTimings: wordTimings,
            wordBoundaries: wordBoundaries,
            speechEdges: speechEdges,
            framesPerSecond: framesPerSecond,
            jobID: jobID,
            windowID: windowID,
            windowRange: windowRange,
            wordTimestampElapsed: wordTimestampElapsed,
            wordTimestampAlignmentRuns: wordTimestampAlignmentRuns,
            wordTimestampsSupported: wordTimestampsSupported,
            wordBoundaryProvenance: wordBoundaryProvenance
        )
    }

    /// A copy carrying freshly measured decoder word timings.
    func withWordTimings(
        _ timings: [SubtitleWordTiming],
        elapsed: TimeInterval?,
        alignmentRuns: Int?,
        supported: Bool?
    ) -> Self {
        let attributedTimings = timings.map { timing in
            SubtitleWordTiming(
                text: timing.text,
                tokenIDs: timing.tokenIDs,
                provenanceStrategyID: timing.provenanceStrategyID
                    ?? wordBoundaryProvenance?.strategyID,
                start: timing.start,
                end: timing.end,
                probability: timing.probability
            )
        }
        return SubtitleTimingRefinementContext(
            policy: policy,
            languageTag: languageTag,
            dlTimingProfile: dlTimingProfile,
            wordTimings: attributedTimings,
            wordBoundaries: SubtitleWordBoundaryTable(
                wordTimings: attributedTimings,
                policy: policy
            ),
            speechEdges: speechEdges,
            framesPerSecond: framesPerSecond,
            jobID: jobID,
            windowID: windowID,
            windowRange: windowRange,
            wordTimestampElapsed: elapsed,
            wordTimestampAlignmentRuns: alignmentRuns,
            wordTimestampsSupported: supported,
            wordBoundaryProvenance: wordBoundaryProvenance
        )
    }
}

/// Before/after accounting for one refinement run. This is the A/B evidence the
/// owner asked for: cue counts on both sides, how far edges moved, and how many
/// merges/splits the deterministic rules performed.
nonisolated struct SubtitleTimingRefinementMetrics: Equatable, Sendable {
    var policyEnabled = false
    var inputCueCount = 0
    var mergedAwayCueCount = 0
    /// Cues removed by the S3 ④ adjacent identical-text rule. Counted apart from
    /// `mergedAwayCueCount` (the L1 short-gap merge) so a device log can tell a
    /// decoder repeat from a normal short-fragment join.
    var identicalTextAdjacentMergeCount = 0
    var splitCueCount = 0
    var linguisticSplitCount = 0
    var outputCueCount = 0
    var wordBoundaryCount = 0
    var wordBoundarySnapCount = 0
    var speechEdgeCount = 0
    var speechEdgeSnapCount = 0
    var frameQuantizedEdgeCount = 0
    var minimumDurationRepairCount = 0
    var maximumDurationClampCount = 0
    var cpsRepairCount = 0
    var overlapRepairCount = 0
    var windowBoundaryClampCount = 0
    var shiftRejectedEdgeCount = 0
    var totalEdgeShiftSeconds: TimeInterval = 0
    var maximumEdgeShiftSeconds: TimeInterval = 0
    var movedEdgeCount = 0
    var framesPerSecond: Double?
    var wordTimestampElapsed: TimeInterval?
    var wordTimestampAlignmentRuns: Int?
    var wordTimestampsSupported: Bool?
    var wordBoundaryProvenance: SpeechAnalysisProvenance?
    var dlTimingProfileID: String?
    var dlTimingPolicyVersion: String?
    var dlTimingSourceSHA256: String?

    var meanMovedEdgeShiftSeconds: TimeInterval {
        movedEdgeCount > 0 ? totalEdgeShiftSeconds / Double(movedEdgeCount) : 0
    }

    func automationFields(
        policy: SubtitleTimingPolicy,
        jobID: UUID?,
        windowID: UUID?,
        windowRange: RecognitionTimeRange?
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "policy_enabled": .bool(policyEnabled),
            "input_cue_count": .int(inputCueCount),
            "merged_away_cue_count": .int(mergedAwayCueCount),
            "identical_text_adjacent_merge_count": .int(identicalTextAdjacentMergeCount),
            "split_cue_count": .int(splitCueCount),
            "linguistic_split_count": .int(linguisticSplitCount),
            "output_cue_count": .int(outputCueCount),
            "word_boundary_count": .int(wordBoundaryCount),
            "word_boundary_snap_count": .int(wordBoundarySnapCount),
            "speech_edge_count": .int(speechEdgeCount),
            "speech_edge_snap_count": .int(speechEdgeSnapCount),
            "frame_quantized_edge_count": .int(frameQuantizedEdgeCount),
            "min_duration_repair_count": .int(minimumDurationRepairCount),
            "max_duration_clamp_count": .int(maximumDurationClampCount),
            "cps_repair_count": .int(cpsRepairCount),
            "overlap_repair_count": .int(overlapRepairCount),
            "window_boundary_clamp_count": .int(windowBoundaryClampCount),
            "shift_rejected_edge_count": .int(shiftRejectedEdgeCount),
            "moved_edge_count": .int(movedEdgeCount),
            "total_edge_shift_sec": .double(totalEdgeShiftSeconds),
            "max_edge_shift_sec": .double(maximumEdgeShiftSeconds),
            "mean_moved_edge_shift_sec": .double(meanMovedEdgeShiftSeconds),
            "frame_quantization_available": .bool(framesPerSecond != nil),
            "status": .string("ok")
        ]
        if let framesPerSecond {
            fields["frame_rate"] = .double(framesPerSecond)
        }
        if let wordTimestampElapsed {
            fields["word_timestamp_elapsed_sec"] = .double(wordTimestampElapsed)
        }
        if let wordTimestampAlignmentRuns {
            fields["word_timestamp_alignment_runs"] = .int(wordTimestampAlignmentRuns)
        }
        if let wordTimestampsSupported {
            fields["word_timestamps_supported"] = .bool(wordTimestampsSupported)
        }
        if let wordBoundaryProvenance {
            fields.merge(
                wordBoundaryProvenance.automationFields(prefix: "word_boundary"),
                uniquingKeysWith: { _, new in new }
            )
        }
        fields["dl_timing_profile_applied"] = .bool(dlTimingProfileID != nil)
        if let dlTimingProfileID {
            fields["dl_timing_profile_id"] = .string(dlTimingProfileID)
        }
        if let dlTimingPolicyVersion {
            fields["dl_timing_policy_version"] = .string(dlTimingPolicyVersion)
        }
        if let dlTimingSourceSHA256 {
            fields["dl_timing_source_sha256"] = .string(dlTimingSourceSHA256)
        }
        if let jobID {
            fields["job_id"] = .string(jobID.uuidString)
        }
        if let windowID {
            fields["window_id"] = .string(windowID.uuidString)
        }
        if let windowRange {
            fields["window_start_sec"] = .double(windowRange.start)
            fields["window_end_sec"] = .double(windowRange.end)
        }
        for (key, value) in policy.automationFields {
            fields["policy_\(key)"] = value
        }
        return fields
    }
}

nonisolated struct SubtitleTimingRefinementResult: Equatable, Sendable {
    let packets: [RecognitionDraftSubtitlePacket]
    let metrics: SubtitleTimingRefinementMetrics
}

/// The S2 stage: word-boundary snap, VAD speech-edge snap, L1 timing repair and
/// frame quantization, applied to already-packaged cues just before publish.
///
/// Ordering is fixed and documented because it is the contract:
///   1. word boundary (lexical, strongest evidence)
///   2. VAD speech edge (energy, only for edges no word boundary claimed)
///   3. neighbour/overlap repair, minimum and maximum duration, plus CPS when
///      a learned DL timing profile is present
///   4. frame quantization (contract 13/14 rounding, last so nothing can
///      re-introduce an off-grid value)
///
/// Text, cue identity, cue order and speaker are never touched here.
///
/// The S3 ④ adjacent identical-text merge is implemented in this file
/// (`mergedIdenticalAdjacentText`) but deliberately **not** run from `refined`:
/// it belongs on raw recognition cues, before the L1 splitter, because a long
/// caption whose own text repeats splits into neighbouring chunks that are
/// legitimately identical. `WhisperSubtitlePackagingPolicy.packagedDrafts` calls
/// it in the right place.
nonisolated enum SubtitleTimingRefinementPipeline {
    static func refined(
        _ packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile,
        context: SubtitleTimingRefinementContext,
        metrics seed: SubtitleTimingRefinementMetrics = SubtitleTimingRefinementMetrics()
    ) -> SubtitleTimingRefinementResult {
        var metrics = seed
        metrics.policyEnabled = context.isActive
        metrics.outputCueCount = packets.count
        metrics.wordBoundaryCount = context.wordBoundaries.boundaryCount
        metrics.speechEdgeCount = context.speechEdges.edgeCount
        metrics.framesPerSecond = context.framesPerSecond
        metrics.wordTimestampElapsed = context.wordTimestampElapsed
        metrics.wordTimestampAlignmentRuns = context.wordTimestampAlignmentRuns
        metrics.wordTimestampsSupported = context.wordTimestampsSupported
        metrics.wordBoundaryProvenance = context.wordBoundaryProvenance
        metrics.dlTimingProfileID = context.dlTimingProfile?.profileID
        metrics.dlTimingPolicyVersion = context.dlTimingProfile?.policyVersion
        metrics.dlTimingSourceSHA256 = context.dlTimingProfile?.sourceSHA256

        guard context.isActive, !packets.isEmpty else {
            return SubtitleTimingRefinementResult(packets: packets, metrics: metrics)
        }

        let policy = context.policy
        let minimumDuration = context.dlTimingProfile?.minDurationSec ?? profile.minDurationSec
        let hardMaximumDuration = context.dlTimingProfile?.hardMaxDurationSec
            ?? profile.hardMaxDurationSec
        let ordered = packets.sorted { lhs, rhs in
            if lhs.start == rhs.start { return lhs.sequence < rhs.sequence }
            return lhs.start < rhs.start
        }

        // Phase 1 — independent per-edge snapping.
        var edges: [(start: TimeInterval, end: TimeInterval)] = []
        edges.reserveCapacity(ordered.count)
        for packet in ordered {
            let originalStart = max(0, packet.start)
            let originalEnd = max(originalStart, packet.end)
            var start = originalStart
            var end = originalEnd

            if let wordStart = context.wordBoundaries.nearestStart(
                to: originalStart,
                within: policy.wordBoundarySnapMaximumSeconds
            ) {
                start = max(0, wordStart)
                metrics.wordBoundarySnapCount += 1
            } else if let speechStart = context.speechEdges.nearestSpeechStart(
                to: originalStart,
                within: policy.speechEdgeSnapMaximumSeconds
            ) {
                start = max(0, speechStart - policy.speechEdgeLeadInSeconds)
                metrics.speechEdgeSnapCount += 1
            }

            if let wordEnd = context.wordBoundaries.nearestEnd(
                to: originalEnd,
                within: policy.wordBoundarySnapMaximumSeconds
            ) {
                end = max(0, wordEnd)
                metrics.wordBoundarySnapCount += 1
            } else if let speechEnd = context.speechEdges.nearestSpeechEnd(
                to: originalEnd,
                within: policy.speechEdgeSnapMaximumSeconds
            ) {
                end = max(0, speechEnd + policy.speechEdgeLeadOutSeconds)
                metrics.speechEdgeSnapCount += 1
            }

            if abs(start - originalStart) > policy.maximumEdgeShiftSeconds {
                start = originalStart
                metrics.shiftRejectedEdgeCount += 1
            }
            if abs(end - originalEnd) > policy.maximumEdgeShiftSeconds {
                end = originalEnd
                metrics.shiftRejectedEdgeCount += 1
            }
            if end < start {
                // A snap must never invert a cue.
                start = originalStart
                end = originalEnd
                metrics.shiftRejectedEdgeCount += 1
            }
            edges.append((start: start, end: end))
        }

        // Phase 2 — sequential repair against the snapped neighbours.
        for index in edges.indices {
            let originalEnd = max(max(0, ordered[index].start), ordered[index].end)
            let originalDuration = originalEnd - max(0, ordered[index].start)
            var start = edges[index].start
            var end = edges[index].end

            if index > 0 {
                let floor = edges[index - 1].end + policy.minimumCueSeparationSeconds
                if start < floor - 1e-9 {
                    start = floor
                    metrics.overlapRepairCount += 1
                }
            }
            if end < start {
                end = start
            }
            let ceiling = index + 1 < edges.count ? edges[index + 1].start : TimeInterval.greatestFiniteMagnitude

            if policy.restoresMinimumDurationAfterSnap,
               end - start < minimumDuration - 1e-9 {
                let target = min(start + minimumDuration, max(start, ceiling))
                if target > end {
                    end = target
                    metrics.minimumDurationRepairCount += 1
                }
            }
            if policy.capsMaximumDurationAfterSnap,
               end - start > hardMaximumDuration + 1e-9,
               originalDuration <= hardMaximumDuration + 1e-9 {
                end = start + hardMaximumDuration
                metrics.maximumDurationClampCount += 1
            }
            // A generic packaging profile is not evidence that a learned DL
            // timing payload exists. Auto Caption carries that payload only at
            // final publication, so generic languages keep decoder coverage.
            if policy.repairsCPSAfterSnap,
               let maximumCharactersPerSecond = context.dlTimingProfile?.maxCPS {
                let characters = ordered[index].text.filter { !$0.isWhitespace }.count
                let requiredDuration = Double(characters) / max(0.1, maximumCharactersPerSecond)
                if end - start < requiredDuration - 1e-9 {
                    let allowed = min(
                        start + min(requiredDuration, hardMaximumDuration),
                        max(start, ceiling)
                    )
                    if allowed > end {
                        end = allowed
                        metrics.cpsRepairCount += 1
                    }
                }
            }
            edges[index] = (start: start, end: end)
        }

        // Phase 3 — frame quantization (contract 13/14 rounding).
        if policy.quantizesToFrameGrid, let fps = context.framesPerSecond {
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            let minimumDurationFrames = max(
                1,
                FrameClockSync.frame(for: minimumDuration, fps: normalizedFPS, mode: .ceil)
            )
            let separationFrames = FrameClockSync.frame(
                for: policy.minimumCueSeparationSeconds,
                fps: normalizedFPS,
                mode: .ceil
            )
            var previousEndFrame: Int?
            for index in edges.indices {
                var startFrame = FrameClockSync.frame(
                    for: edges[index].start,
                    fps: normalizedFPS,
                    mode: .nearest
                )
                if let previousEndFrame, startFrame < previousEndFrame + separationFrames {
                    startFrame = previousEndFrame + separationFrames
                }
                var endFrame = FrameClockSync.frame(
                    for: edges[index].end,
                    fps: normalizedFPS,
                    mode: .nearest
                )
                endFrame = max(startFrame + 1, endFrame)
                if policy.restoresMinimumDurationAfterSnap {
                    let nextStartFrame = index + 1 < edges.count
                        ? FrameClockSync.frame(
                            for: edges[index + 1].start,
                            fps: normalizedFPS,
                            mode: .nearest
                        )
                        : Int.max
                    let target = min(startFrame + minimumDurationFrames, max(startFrame + 1, nextStartFrame))
                    endFrame = max(endFrame, target)
                }
                let quantizedStart = FrameClockSync.time(for: startFrame, fps: normalizedFPS)
                let quantizedEnd = FrameClockSync.time(for: endFrame, fps: normalizedFPS)
                if quantizedStart != edges[index].start {
                    metrics.frameQuantizedEdgeCount += 1
                }
                if quantizedEnd != edges[index].end {
                    metrics.frameQuantizedEdgeCount += 1
                }
                edges[index] = (start: quantizedStart, end: quantizedEnd)
                previousEndFrame = endFrame
            }
        }

        // Phase 4 — emit, measuring the total movement per edge.
        var refined: [RecognitionDraftSubtitlePacket] = []
        refined.reserveCapacity(ordered.count)
        for (index, packet) in ordered.enumerated() {
            var start = edges[index].start
            var end = max(start, edges[index].end)
            if let windowRange = context.windowRange {
                var windowStart = max(0, windowRange.start)
                var windowEnd = max(windowStart, windowRange.end)
                if let fps = context.framesPerSecond {
                    let normalizedFPS = FrameClockSync.normalizeFPS(fps)
                    let startFrame = FrameClockSync.frame(
                        for: windowStart,
                        fps: normalizedFPS,
                        mode: .ceil
                    )
                    let endFrame = FrameClockSync.frame(
                        for: windowEnd,
                        fps: normalizedFPS,
                        mode: .floor
                    )
                    windowStart = FrameClockSync.time(for: startFrame, fps: normalizedFPS)
                    windowEnd = FrameClockSync.time(
                        for: max(startFrame, endFrame),
                        fps: normalizedFPS
                    )
                }
                let boundedStart = min(windowEnd, max(windowStart, start))
                let boundedEnd = min(windowEnd, max(boundedStart, end))
                if boundedStart != start || boundedEnd != end {
                    metrics.windowBoundaryClampCount += 1
                }
                start = boundedStart
                end = boundedEnd
                guard end > start else { continue }
            }
            for shift in [abs(start - max(0, packet.start)), abs(end - max(max(0, packet.start), packet.end))]
            where shift > 1e-9 {
                metrics.movedEdgeCount += 1
                metrics.totalEdgeShiftSeconds += shift
                metrics.maximumEdgeShiftSeconds = max(metrics.maximumEdgeShiftSeconds, shift)
            }
            refined.append(
                RecognitionDraftSubtitlePacket(
                    id: packet.id,
                    jobID: packet.jobID,
                    windowID: packet.windowID,
                    start: start,
                    end: end,
                    text: packet.text,
                    speakerID: packet.speakerID,
                    confidence: packet.confidence,
                    isStable: packet.isStable,
                    sequence: packet.sequence
                )
            )
        }
        metrics.outputCueCount = refined.count
        return SubtitleTimingRefinementResult(packets: refined, metrics: metrics)
    }

    // MARK: S3 ④ — adjacent identical-text merge

    /// Collapses start-ordered neighbouring cues whose normalized text is
    /// exactly equal. Called by `WhisperSubtitlePackagingPolicy.packagedDrafts`
    /// on raw recognition cues, before the L1 splitter and before `refined`.
    ///
    /// This is the decoder-repeat rule, not a similarity rule:
    ///   • identity is *exact* after whitespace normalization (and optional
    ///     locale-aware case folding). Different text never merges, and a
    ///     partial repeat — the tail of one cue equal to the head of the next —
    ///     is deliberately out of scope.
    ///   • the pair must overlap or sit within
    ///     `policy.identicalTextMergeMaximumGapSeconds`. A repeat farther apart
    ///     is treated as real repeated speech and is left alone.
    ///   • job, window and speaker must match, so the merge can never join two
    ///     recognition scopes, two Apple backends/locales (which the Apple path
    ///     encodes as the window ID) or two speakers.
    ///   • an exact clip cut between the two cues blocks the merge, the same
    ///     rail the L1 short-gap merge applies, so no caption spans a cut.
    ///
    /// The survivor keeps the earlier cue's identity, text, speaker and start;
    /// it takes the later cue's end and the lower of the two confidences, and
    /// the L1 `hardMaxDurationSec` clamp is re-applied to the merged span. A
    /// third identical cue chains onto the same survivor, and gap decisions use
    /// the un-clamped merged end so the clamp cannot change who merges.
    static func mergedIdenticalAdjacentText(
        _ ordered: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile,
        policy: SubtitleTimingPolicy,
        languageTag: String?,
        exactCutTimes: [TimeInterval] = [],
        metrics: inout SubtitleTimingRefinementMetrics
    ) -> [RecognitionDraftSubtitlePacket] {
        guard policy.mergesIdenticalAdjacentText, ordered.count > 1 else { return ordered }
        let locale = policy.identicalTextMergeFoldsCase
            ? languageTag.map { Locale(identifier: $0) }
            : nil
        let gapLimit = max(0, policy.identicalTextMergeMaximumGapSeconds)

        var merged: [RecognitionDraftSubtitlePacket] = []
        merged.reserveCapacity(ordered.count)
        var previousKey = ""
        var previousRawEnd: TimeInterval = 0

        for packet in ordered {
            let key = identicalTextKey(packet.text, policy: policy, locale: locale)
            let start = max(0, packet.start)
            let end = max(start, packet.end)
            guard let previous = merged.last,
                  !key.isEmpty,
                  key == previousKey,
                  previous.jobID == packet.jobID,
                  previous.windowID == packet.windowID,
                  previous.speakerID == packet.speakerID,
                  start - previousRawEnd <= gapLimit + 1e-9,
                  !exactCutTimes.contains(where: { $0 >= previousRawEnd && $0 <= start }) else {
                merged.append(packet)
                previousKey = key
                previousRawEnd = end
                continue
            }

            let mergedStart = max(0, previous.start)
            let rawEnd = max(previousRawEnd, end)
            var resolvedEnd = rawEnd
            if rawEnd - mergedStart > profile.hardMaxDurationSec + 1e-9 {
                // Never shortens what the surviving cue already held; only the
                // span the merge added is clamped.
                let clamped = max(previous.end, mergedStart + profile.hardMaxDurationSec)
                if clamped < resolvedEnd {
                    resolvedEnd = clamped
                    metrics.maximumDurationClampCount += 1
                }
            }
            merged[merged.count - 1] = RecognitionDraftSubtitlePacket(
                id: previous.id,
                jobID: previous.jobID,
                windowID: previous.windowID,
                start: previous.start,
                end: resolvedEnd,
                text: previous.text,
                speakerID: previous.speakerID,
                confidence: [previous.confidence, packet.confidence].compactMap { $0 }.min(),
                isStable: previous.isStable && packet.isStable,
                sequence: previous.sequence
            )
            metrics.identicalTextAdjacentMergeCount += 1
            previousRawEnd = rawEnd
            // `previousKey` is unchanged: the survivor still carries that text,
            // so a third identical cue chains onto it.
        }
        return merged
    }

    /// Identity key for the phase 0 comparison: leading/trailing whitespace
    /// removed, every internal whitespace or newline run collapsed to one space,
    /// and — when the policy asks for it — locale-aware case folding. Nothing
    /// else is normalized away, so this can only ever call two cues identical
    /// when they really carry the same sentence.
    static func identicalTextKey(
        _ text: String,
        policy: SubtitleTimingPolicy,
        locale: Locale?
    ) -> String {
        let collapsed = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard policy.identicalTextMergeFoldsCase else { return collapsed }
        return collapsed.folding(options: [.caseInsensitive], locale: locale)
    }
}

/// Accounting for the last Timing (DL) pass at the editor publication seam.
/// This is separate from the per-window timing probe because progressive
/// aggregation and exact-cut snapping happen after those window probes.
nonisolated struct SubtitleDLFinalTimingMetrics: Equatable, Sendable {
    var profileApplied = false
    var profileID: String?
    var policyVersion: String?
    var sourceSHA256: String?
    var inputCueCount = 0
    var outputCueCount = 0
    var startAdjustmentCount = 0
    var endAdjustmentCount = 0
    var minimumDurationRepairCount = 0
    var maximumDurationClampCount = 0
    var cpsRepairCount = 0
    var exactCutProtectedStartCount = 0
    var exactCutProtectedEndCount = 0
    var blockedAdjustmentCount = 0
    var vadSpeechRangeCount = 0
    var vadSilenceGapCount = 0
    var vadSilenceGapAdjustmentCount = 0
    var vadSilenceGapAdjustedFrames = 0
    var vadSilenceGapMaximumSeconds: TimeInterval?
    var boundaryCandidateGapCount = 0
    var boundaryDLInputDecisionCount = 0
    var boundaryDLRuntimeStatus = SubtitleBoundaryDLDecisionStatus.notRun.rawValue
    var boundaryDLAlignedGapCount = 0
    var boundaryDLFallbackGapCount = 0
    var boundaryDLActualNeuralInferenceCount = 0
    var boundaryDLModelID: String?
    var boundaryDLModelVersion: String?
    var boundaryDLArtifactSHA256: String?
    /// Retained for diagnostics and project evidence written by the former
    /// 30:70 policy. New runs emit zero and increment the midpoint count below.
    var ratioFallbackGapCount = 0
    var midpointFallbackGapCount = 0
    var boundaryDecisionCount = 0
    var boundaryEvidence = ""
    var boundaryEvidenceTruncatedCount = 0
    var exactCutOverrideGapCount = 0
    var exactCutFinalizedEdgeCount = 0
    var totalEdgeShiftFrames = 0
    var maximumEdgeShiftFrames = 0
    var framesPerSecond: Double?

    var automationFields: [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "dl_final_timing_applied": .bool(profileApplied),
            "dl_final_input_cue_count": .int(inputCueCount),
            "dl_final_output_cue_count": .int(outputCueCount),
            "dl_final_start_adjustment_count": .int(startAdjustmentCount),
            "dl_final_end_adjustment_count": .int(endAdjustmentCount),
            "dl_final_min_duration_repair_count": .int(minimumDurationRepairCount),
            "dl_final_max_duration_clamp_count": .int(maximumDurationClampCount),
            "dl_final_cps_repair_count": .int(cpsRepairCount),
            "dl_final_exact_cut_protected_start_count": .int(exactCutProtectedStartCount),
            "dl_final_exact_cut_protected_end_count": .int(exactCutProtectedEndCount),
            "dl_final_blocked_adjustment_count": .int(blockedAdjustmentCount),
            "dl_final_vad_speech_range_count": .int(vadSpeechRangeCount),
            "dl_final_vad_silence_gap_count": .int(vadSilenceGapCount),
            "dl_final_vad_silence_gap_adjustment_count": .int(vadSilenceGapAdjustmentCount),
            "dl_final_vad_silence_gap_adjusted_frames": .int(vadSilenceGapAdjustedFrames),
            "dl_final_boundary_candidate_gap_count": .int(boundaryCandidateGapCount),
            "dl_final_boundary_model_input_decision_count": .int(boundaryDLInputDecisionCount),
            "dl_final_boundary_model_runtime_status": .string(boundaryDLRuntimeStatus),
            "dl_final_boundary_model_aligned_gap_count": .int(boundaryDLAlignedGapCount),
            "dl_final_boundary_model_fallback_gap_count": .int(boundaryDLFallbackGapCount),
            "dl_final_boundary_model_actual_neural_inference_count": .int(
                boundaryDLActualNeuralInferenceCount
            ),
            "dl_final_vad_ratio_30_70_fallback_gap_count": .int(ratioFallbackGapCount),
            "dl_final_midpoint_fallback_gap_count": .int(midpointFallbackGapCount),
            "dl_final_boundary_decision_count": .int(boundaryDecisionCount),
            "dl_final_boundary_evidence_truncated_count": .int(boundaryEvidenceTruncatedCount),
            "dl_final_exact_cut_override_gap_count": .int(exactCutOverrideGapCount),
            "dl_final_exact_cut_finalized_edge_count": .int(exactCutFinalizedEdgeCount),
            "dl_final_total_edge_shift_frames": .int(totalEdgeShiftFrames),
            "dl_final_max_edge_shift_frames": .int(maximumEdgeShiftFrames)
        ]
        if let profileID {
            fields["dl_final_profile_id"] = .string(profileID)
        }
        if let policyVersion {
            fields["dl_final_policy_version"] = .string(policyVersion)
        }
        if let sourceSHA256 {
            fields["dl_final_source_sha256"] = .string(sourceSHA256)
        }
        if let framesPerSecond {
            fields["dl_final_frame_rate"] = .double(framesPerSecond)
        }
        if let vadSilenceGapMaximumSeconds {
            fields["dl_final_vad_silence_gap_max_sec"] = .double(vadSilenceGapMaximumSeconds)
        }
        if let boundaryDLModelID {
            fields["dl_final_boundary_model_id"] = .string(boundaryDLModelID)
        }
        if let boundaryDLModelVersion {
            fields["dl_final_boundary_model_version"] = .string(boundaryDLModelVersion)
        }
        if let boundaryDLArtifactSHA256 {
            fields["dl_final_boundary_model_artifact_sha256"] = .string(
                boundaryDLArtifactSHA256
            )
        }
        if !boundaryEvidence.isEmpty {
            fields["dl_final_boundary_evidence_format"] = .string(
                "vad_left_end/vad_right_start/resolved_boundary/left_extension_frames/source/model_status"
            )
            fields["dl_final_boundary_evidence"] = .string(boundaryEvidence)
        }
        return fields
    }
}

nonisolated struct SubtitleDLFinalTimingResult: Equatable, Sendable {
    let segments: [SubtitleSegment]
    let metrics: SubtitleDLFinalTimingMetrics
}

/// Applies the learned DL timing payload once after the final progressive
/// snapshot has been assembled and immediately before the one cut-magnet pass.
/// All arithmetic is frame native, existing exact-cut edges are immutable, and
/// text/speaker/identity are never changed.
nonisolated enum SubtitleDLFinalTimingPipeline {
    private struct Edge {
        var start: Int
        var end: Int
        let originalStart: Int
        let originalEnd: Int
        let startIsExactCut: Bool
        let endIsExactCut: Bool
    }

    fileprivate struct SpeechFrameRange {
        var start: Int
        var end: Int
    }

    fileprivate struct VADSilenceGap {
        let start: Int
        let end: Int

        var duration: Int { end - start }
    }

    static func finalized(
        _ segments: [SubtitleSegment],
        profile: SubtitleDLTimingProfile?,
        framesPerSecond: Double,
        exactCutFrames: Set<Int> = [],
        vadSpeechRanges: [RecognitionTimeRange] = [],
        totalFrames: Int = 0,
        appliesVADGapBridge: Bool = true
    ) -> SubtitleDLFinalTimingResult {
        var metrics = SubtitleDLFinalTimingMetrics()
        metrics.inputCueCount = segments.count
        metrics.outputCueCount = segments.count
        guard let profile, profile.isStructurallyValid, !segments.isEmpty,
              framesPerSecond.isFinite, framesPerSecond > 0 else {
            return SubtitleDLFinalTimingResult(segments: segments, metrics: metrics)
        }

        let fps = FrameClockSync.normalizeFPS(framesPerSecond)
        metrics.profileApplied = true
        metrics.profileID = profile.profileID
        metrics.policyVersion = profile.policyVersion
        metrics.sourceSHA256 = profile.sourceSHA256
        metrics.framesPerSecond = fps

        let validCuts = Set(exactCutFrames.filter { frame in
            frame >= 0 && (totalFrames <= 0 || frame <= totalFrames)
        })
        let sortedCuts = validCuts.sorted()
        let minimumDurationFrames = max(
            1,
            FrameClockSync.frame(for: profile.minDurationSec, fps: fps, mode: .ceil)
        )
        let hardMaximumDurationFrames = max(
            minimumDurationFrames,
            FrameClockSync.frame(for: profile.hardMaxDurationSec, fps: fps, mode: .floor)
        )
        let timelineCeiling = totalFrames > 0 ? totalFrames : Int.max
        let effectiveSilenceGapMaximumSeconds = min(
            profile.wordGapBreakSec,
            profile.maximumGapBridgeSec
        )
        let silenceGapMaximumFrames = effectiveSilenceGapMaximumSeconds > 0
            ? max(
                1,
                FrameClockSync.frame(
                    for: effectiveSilenceGapMaximumSeconds,
                    fps: fps,
                    mode: .ceil
                )
            )
            : 0
        let vadEvidence = vadSilenceGaps(
            speechRanges: vadSpeechRanges,
            fps: fps,
            totalFrames: totalFrames
        )
        metrics.vadSpeechRangeCount = vadEvidence.speechRangeCount
        metrics.vadSilenceGapCount = vadEvidence.gaps.count
        metrics.vadSilenceGapMaximumSeconds = effectiveSilenceGapMaximumSeconds

        var edges = segments.map { segment in
            let start = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let end = max(
                start + 1,
                FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
            )
            let startIsExactCut = profile.immutableCutAlignedEdges && validCuts.contains(start)
            let endIsExactCut = profile.immutableCutAlignedEdges && validCuts.contains(end)
            if startIsExactCut { metrics.exactCutProtectedStartCount += 1 }
            if endIsExactCut { metrics.exactCutProtectedEndCount += 1 }
            return Edge(
                start: start,
                end: end,
                originalStart: start,
                originalEnd: end,
                startIsExactCut: startIsExactCut,
                endIsExactCut: endIsExactCut
            )
        }

        for index in edges.indices where !segments[index].isGap {
            let previousEnd = index > 0 ? edges[index - 1].end : 0
            let nextStart = index + 1 < edges.count ? edges[index + 1].start : timelineCeiling
            let previousCut = sortedCuts.last(where: { $0 <= edges[index].originalStart }) ?? 0
            let nextCut = sortedCuts.first(where: { $0 >= edges[index].originalEnd })
                ?? timelineCeiling
            let startFloor = max(0, max(previousEnd, previousCut))
            let endCeiling = min(timelineCeiling, min(nextStart, nextCut))

            let durationBeforeMaximumClamp = edges[index].end - edges[index].start
            if durationBeforeMaximumClamp > hardMaximumDurationFrames {
                if profile.allowsSubtitleEndAdjustment, !edges[index].endIsExactCut {
                    edges[index].end = edges[index].start + hardMaximumDurationFrames
                    metrics.maximumDurationClampCount += 1
                } else if profile.allowsSubtitleStartAdjustment, !edges[index].startIsExactCut {
                    let targetStart = max(startFloor, edges[index].end - hardMaximumDurationFrames)
                    if targetStart > edges[index].start {
                        edges[index].start = targetStart
                        metrics.maximumDurationClampCount += 1
                    } else {
                        metrics.blockedAdjustmentCount += 1
                    }
                } else {
                    metrics.blockedAdjustmentCount += 1
                }
            }

            let compactCharacterCount = segments[index].text.filter { !$0.isWhitespace }.count
            let cpsDurationFrames = max(
                1,
                Int(ceil(Double(compactCharacterCount) / profile.maxCPS * fps))
            )
            let targetDurationFrames = min(
                hardMaximumDurationFrames,
                max(minimumDurationFrames, cpsDurationFrames)
            )
            let durationBeforeRepair = edges[index].end - edges[index].start
            let needsMinimumRepair = durationBeforeRepair < minimumDurationFrames
            let needsCPSRepair = durationBeforeRepair < cpsDurationFrames
            if durationBeforeRepair < targetDurationFrames {
                var missingFrames = targetDurationFrames - durationBeforeRepair
                if profile.allowsSubtitleEndAdjustment, !edges[index].endIsExactCut {
                    let available = max(0, endCeiling - edges[index].end)
                    let applied = min(missingFrames, available)
                    edges[index].end += applied
                    missingFrames -= applied
                }
                if missingFrames > 0,
                   profile.allowsSubtitleStartAdjustment,
                   !edges[index].startIsExactCut {
                    let available = max(0, edges[index].start - startFloor)
                    let applied = min(missingFrames, available)
                    edges[index].start -= applied
                    missingFrames -= applied
                }
                if missingFrames > 0 {
                    metrics.blockedAdjustmentCount += 1
                }
                if edges[index].end - edges[index].start > durationBeforeRepair {
                    if needsMinimumRepair { metrics.minimumDurationRepairCount += 1 }
                    if needsCPSRepair { metrics.cpsRepairCount += 1 }
                }
            }
        }

        // The learned spacing rule consumes the paired VAD interval only after
        // duration/CPS repair. A short subtitle gap must sit wholly inside one
        // real `previous speech end -> next speech start` silence interval.
        // Korean's shipped DL policy chooses `extend_previous_end`; long silence
        // remains visible and any exact cut inside the movement stays sovereign.
        if appliesVADGapBridge,
           profile.allowsSubtitleSpacingAdjustment,
           profile.allowsSubtitleEndAdjustment,
           profile.gapBridgeDirection == .extendPreviousEnd,
           silenceGapMaximumFrames > 0,
           !vadEvidence.gaps.isEmpty {
            let realIndices = edges.indices.filter { !segments[$0].isGap }
            var claimedVADGapIndices: Set<Int> = []
            for position in 0..<max(0, realIndices.count - 1) {
                let leftIndex = realIndices[position]
                let rightIndex = realIndices[position + 1]
                let left = edges[leftIndex]
                let right = edges[rightIndex]
                guard left.end < right.start,
                      !left.endIsExactCut,
                      let vadGapIndex = vadEvidence.gaps.firstIndex(where: { gap in
                          gap.start <= left.end
                              && right.start <= gap.end
                              && gap.duration <= silenceGapMaximumFrames
                      }),
                      !claimedVADGapIndices.contains(vadGapIndex) else {
                    continue
                }
                let crossesExactCut = sortedCuts.contains { cut in
                    cut >= left.end && cut < right.start
                }
                guard !crossesExactCut else { continue }

                let extendedDuration = right.start - left.start
                guard extendedDuration <= hardMaximumDurationFrames else {
                    metrics.blockedAdjustmentCount += 1
                    continue
                }
                let appliedFrames = right.start - left.end
                guard appliedFrames > 0 else { continue }
                edges[leftIndex].end = right.start
                claimedVADGapIndices.insert(vadGapIndex)
                metrics.vadSilenceGapAdjustmentCount += 1
                metrics.vadSilenceGapAdjustedFrames += appliedFrames
            }
        }

        var finalized = segments
        for index in finalized.indices {
            let startShift = abs(edges[index].start - edges[index].originalStart)
            let endShift = abs(edges[index].end - edges[index].originalEnd)
            if startShift > 0 {
                metrics.startAdjustmentCount += 1
                metrics.totalEdgeShiftFrames += startShift
                metrics.maximumEdgeShiftFrames = max(metrics.maximumEdgeShiftFrames, startShift)
            }
            if endShift > 0 {
                metrics.endAdjustmentCount += 1
                metrics.totalEdgeShiftFrames += endShift
                metrics.maximumEdgeShiftFrames = max(metrics.maximumEdgeShiftFrames, endShift)
            }
            finalized[index] = finalized[index].updatingTiming(
                startFrame: edges[index].start,
                endFrame: edges[index].end,
                fps: fps
            )
        }
        return SubtitleDLFinalTimingResult(segments: finalized, metrics: metrics)
    }

    fileprivate static func vadSilenceGaps(
        speechRanges: [RecognitionTimeRange],
        fps: Double,
        totalFrames: Int
    ) -> (speechRangeCount: Int, gaps: [VADSilenceGap]) {
        let ceiling = totalFrames > 0 ? totalFrames : Int.max
        let normalized = speechRanges.compactMap { range -> SpeechFrameRange? in
            guard range.start.isFinite, range.end.isFinite, range.end > range.start else {
                return nil
            }
            let start = min(
                ceiling,
                max(0, FrameClockSync.frame(for: range.start, fps: fps, mode: .nearest))
            )
            let end = min(
                ceiling,
                max(start, FrameClockSync.frame(for: range.end, fps: fps, mode: .nearest))
            )
            guard end > start else { return nil }
            return SpeechFrameRange(start: start, end: end)
        }
        .sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }
        guard !normalized.isEmpty else { return (0, []) }

        var merged: [SpeechFrameRange] = []
        merged.reserveCapacity(normalized.count)
        for range in normalized {
            guard var previous = merged.popLast() else {
                merged.append(range)
                continue
            }
            if range.start <= previous.end {
                previous.end = max(previous.end, range.end)
                merged.append(previous)
            } else {
                merged.append(previous)
                merged.append(range)
            }
        }
        var gaps: [VADSilenceGap] = []
        gaps.reserveCapacity(max(0, merged.count - 1))
        for index in 0..<max(0, merged.count - 1) {
            let start = merged[index].end
            let end = merged[index + 1].start
            if end > start {
                gaps.append(VADSilenceGap(start: start, end: end))
            }
        }
        return (merged.count, gaps)
    }
}

nonisolated enum SubtitleBoundaryDLDecisionStatus: String, Codable, Equatable, Sendable {
    case value
    case notRun = "not_run"
    case unavailable
    case cancelled
    case invalid

    var policyStatus: SubtitleBoundaryModelStatus {
        switch self {
        case .value: return .value
        case .notRun: return .notRun
        case .unavailable: return .unavailable
        case .cancelled: return .cancelled
        case .invalid: return .invalid
        }
    }

    init(policyStatus: SubtitleBoundaryModelStatus) {
        switch policyStatus {
        case .value: self = .value
        case .notRun: self = .notRun
        case .unavailable: self = .unavailable
        case .cancelled: self = .cancelled
        case .invalid: self = .invalid
        }
    }
}

/// Immutable, frame-native input for a replaceable local boundary model. Audio
/// samples remain owned by the runtime; this request carries only the bounded
/// evidence needed to associate a returned frame with the final LoRA rows.
nonisolated struct SubtitleBoundaryDLRequest: Equatable, Sendable {
    let leftSegmentID: UUID
    let rightSegmentID: UUID
    let leftEndFrame: Int
    let rightStartFrame: Int
    let leftDurationFrames: Int
    let rightDurationFrames: Int
    let leftText: String
    let rightText: String
    let wordBoundaryFrames: [Int]
    let speechEdgeFrames: [Int]
    let sourceFPS: Double
}

/// Strategy boundary for a verified local boundary model. Implementations must
/// remain local, cancellation-aware, and return pinned code/model provenance
/// with every result.
nonisolated protocol SubtitleBoundaryDLStrategy: Sendable {
    func decisions(
        for requests: [SubtitleBoundaryDLRequest]
    ) async throws -> [SubtitleBoundaryDLDecision]
}

/// First-party dense-network runtime. The model artifact is trained offline and
/// evaluated directly in Swift; no text, media, or feature vector leaves the
/// device.
nonisolated struct BundledSubtitleBoundaryDLStrategy: SubtitleBoundaryDLStrategy {
    private static let bundledModel = try? SubtitleBoundaryMLPModel.bundled()

    func decisions(
        for requests: [SubtitleBoundaryDLRequest]
    ) async throws -> [SubtitleBoundaryDLDecision] {
        var values: [SubtitleBoundaryDLDecision] = []
        values.reserveCapacity(requests.count)
        for request in requests {
            try Task.checkCancellation()
            values.append(decision(for: request))
        }
        try Task.checkCancellation()
        return values
    }

    func decision(for request: SubtitleBoundaryDLRequest) -> SubtitleBoundaryDLDecision {
        guard let model = Self.bundledModel else {
            return unavailableDecision(for: request, status: .unavailable)
        }
        do {
            let output = try model.prediction(
                for: SubtitleBoundaryMLPInput(
                    leftEndFrame: request.leftEndFrame,
                    rightStartFrame: request.rightStartFrame,
                    sourceFPS: request.sourceFPS,
                    leftDurationFrames: request.leftDurationFrames,
                    rightDurationFrames: request.rightDurationFrames,
                    leftText: request.leftText,
                    rightText: request.rightText
                )
            )
            return SubtitleBoundaryDLDecision(
                leftSegmentID: request.leftSegmentID,
                rightSegmentID: request.rightSegmentID,
                status: .value,
                boundaryFrame: output.boundaryFrame,
                confidence: output.confidence,
                provenance: SpeechAnalysisKnownArtifacts.subtitleBoundaryMLP(
                    sourceFPS: request.sourceFPS,
                    modelID: SubtitleBoundaryMLPModel.modelID,
                    modelVersion: model.modelVersion,
                    artifactSHA256: model.artifactSHA256,
                    codeLicense: model.codeLicense,
                    modelLicense: model.modelLicense,
                    sourceRevision: model.sourceRevision,
                    architecture: SubtitleBoundaryMLPModel.architecture,
                    predictedRatio: output.predictedRatio,
                    confidence: output.confidence,
                    trainingExampleCount: model.trainingExampleCount,
                    testMediaCount: model.testMediaCount,
                    testExampleCount: model.testExampleCount,
                    testMAERatio: model.testMAERatio,
                    testMAEFrames: model.testMAEFrames,
                    ratioBaselineMAE: model.ratioBaselineMAE,
                    ratioBaselineMAEFrames: model.ratioBaselineMAEFrames,
                    medianBaselineMAE: model.medianBaselineMAE,
                    medianBaselineMAEFrames: model.medianBaselineMAEFrames
                )
            )
        } catch {
            return unavailableDecision(for: request, status: .invalid)
        }
    }

    private func unavailableDecision(
        for request: SubtitleBoundaryDLRequest,
        status: SubtitleBoundaryDLDecisionStatus
    ) -> SubtitleBoundaryDLDecision {
        SubtitleBoundaryDLDecision(
            leftSegmentID: request.leftSegmentID,
            rightSegmentID: request.rightSegmentID,
            status: status,
            boundaryFrame: nil,
            confidence: nil,
            provenance: SpeechAnalysisKnownArtifacts.subtitleBoundaryMLPUnavailable(
                sourceFPS: request.sourceFPS,
                status: status.rawValue
            )
        )
    }
}

/// One model attempt for one adjacent subtitle pair. A declared value is still
/// fail-closed until its frame, confidence, artifact hash and licenses validate.
nonisolated struct SubtitleBoundaryDLDecision: Codable, Equatable, Sendable {
    let leftSegmentID: UUID
    let rightSegmentID: UUID
    let status: SubtitleBoundaryDLDecisionStatus
    let boundaryFrame: Int?
    let confidence: Double?
    let provenance: SpeechAnalysisProvenance

    func policyCandidate(id: String) -> SubtitleBoundaryModelCandidate {
        SubtitleBoundaryModelCandidate(
            id: id,
            status: status.policyStatus,
            boundaryFrame: boundaryFrame,
            confidence: confidence,
            strategyID: provenance.strategyID,
            strategyVersion: provenance.strategyVersion,
            purpose: provenance.purpose,
            sourceFPS: provenance.sourceFPS,
            timingDomain: provenance.timingDomain,
            offline: provenance.parameters.contains(where: {
                $0.key == "offline"
                    && $0.value.trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased() == "true"
            }),
            components: provenance.components.map { component in
                SubtitleBoundaryModelComponent(
                    engineID: component.engineID,
                    engineVersion: component.engineVersion,
                    modelID: component.modelID,
                    modelVersion: component.modelVersion,
                    artifactSHA256: component.artifactSHA256,
                    codeLicense: component.codeLicense,
                    modelLicense: component.modelLicense
                )
            }
        )
    }
}

nonisolated enum SubtitleFinalBoundarySource: String, Codable, Equatable, Sendable {
    case boundaryDL = "boundary_dl"
    case vadRatioFallback = "vad_ratio_30_70"
    /// Reopen compatibility for evidence produced before the midpoint rule.
    case midpointFallback = "midpoint_50_50"
    case exactCut = "cut_exact"
}

/// Reopen-safe explanation of the one final boundary selected for an adjacent
/// cue pair. The final cue timing remains canonical; this record preserves why
/// that frame won and which model attempt, if any, preceded the cut finalizer.
nonisolated struct SubtitleFinalBoundaryDecision: Codable, Equatable, Sendable {
    let leftSegmentID: UUID
    let rightSegmentID: UUID
    let leftEndFrameBeforeResolution: Int
    let rightStartFrameBeforeResolution: Int
    let resolvedBoundaryFrame: Int
    let source: SubtitleFinalBoundarySource
    let boundaryDLStatus: SubtitleBoundaryDLDecisionStatus
    let boundaryDLStrategyID: String?
    let confidence: Double?
    let provenanceStrategyID: String
    let flags: [String]

    func replacingWithExactCut(
        frame: Int,
        provenanceStrategyID: String
    ) -> SubtitleFinalBoundaryDecision {
        SubtitleFinalBoundaryDecision(
            leftSegmentID: leftSegmentID,
            rightSegmentID: rightSegmentID,
            leftEndFrameBeforeResolution: leftEndFrameBeforeResolution,
            rightStartFrameBeforeResolution: rightStartFrameBeforeResolution,
            resolvedBoundaryFrame: frame,
            source: .exactCut,
            boundaryDLStatus: boundaryDLStatus,
            boundaryDLStrategyID: boundaryDLStrategyID,
            confidence: confidence,
            provenanceStrategyID: provenanceStrategyID,
            flags: Array(Set(flags + ["exact_cut_final_override"])).sorted()
        )
    }
}

nonisolated struct SubtitleAutoCaptionFinalTimingResult: Equatable, Sendable {
    let segments: [SubtitleSegment]
    let metrics: SubtitleDLFinalTimingMetrics
    let cutSnappedEdgeCountsByID: [UUID: Int]
    let boundaryDecisions: [SubtitleFinalBoundaryDecision]
    let boundaryProvenances: [SpeechAnalysisProvenance]
}

/// The one Auto Caption publication owner. Language packaging and word/speech
/// alignment have already finished when this runs. A verified boundary-model
/// value wins; otherwise the owner-specified 50:50 VAD-gap midpoint is used. Both
/// adjacent cue edges meet at that one canonical frame. The exact-cut mutation
/// runs last and returns immutable output.
nonisolated enum SubtitleAutoCaptionFinalTimingPipeline {
    static let defaultMaximumVADGapDistanceSeconds: TimeInterval = 0.65

    private struct CutFinalizationResult {
        let segments: [SubtitleSegment]
        let snappedEdgeCountsByID: [UUID: Int]
        let boundaryDecisions: [SubtitleFinalBoundaryDecision]
        let exactCutOverrideGapCount: Int
    }

    static func finalized(
        _ segments: [SubtitleSegment],
        profile: SubtitleDLTimingProfile?,
        boundaryDLDecisions: [SubtitleBoundaryDLDecision],
        runsBundledBoundaryModel: Bool = false,
        framesPerSecond: Double,
        exactCutFrames: Set<Int>,
        cutSnapThresholdFrames: Int,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unavailable",
        totalFrames: Int = 0
    ) -> SubtitleAutoCaptionFinalTimingResult {
        let learnedTiming = SubtitleDLFinalTimingPipeline.finalized(
            segments,
            profile: profile,
            framesPerSecond: framesPerSecond,
            exactCutFrames: exactCutFrames,
            vadSpeechRanges: vadSpeechRanges,
            totalFrames: totalFrames,
            appliesVADGapBridge: false
        )
        var metrics = learnedTiming.metrics
        metrics.boundaryDLInputDecisionCount = boundaryDLDecisions.count
        var boundaryDLStatuses = Set(boundaryDLDecisions.map(\.status.rawValue))
        metrics.boundaryDLRuntimeStatus = boundaryDLStatuses.isEmpty
            ? SubtitleBoundaryDLDecisionStatus.notRun.rawValue
            : boundaryDLStatuses.sorted().joined(separator: ",")
        guard framesPerSecond.isFinite, framesPerSecond > 0 else {
            return SubtitleAutoCaptionFinalTimingResult(
                segments: learnedTiming.segments,
                metrics: metrics,
                cutSnappedEdgeCountsByID: [:],
                boundaryDecisions: [],
                boundaryProvenances: []
            )
        }

        let fps = FrameClockSync.normalizeFPS(framesPerSecond)
        // Boundary DL and its deterministic midpoint fallback must use the
        // same eligible silence window as explicit cut/gap alignment.
        let maximumShortGapSeconds = SubtitleCutGapAlignmentPolicy.maximumShortGapSeconds
        let maximumVADGapDistanceSeconds: TimeInterval
        if let profile, profile.isStructurallyValid {
            maximumVADGapDistanceSeconds = min(
                profile.wordGapBreakSec,
                profile.maximumGapBridgeSec
            )
        } else {
            maximumVADGapDistanceSeconds = defaultMaximumVADGapDistanceSeconds
        }
        let maximumShortGapFrames = maximumShortGapSeconds > 0
            ? max(
                1,
                FrameClockSync.frame(
                    for: maximumShortGapSeconds,
                    fps: fps,
                    mode: .ceil
                )
            )
            : 0
        let maximumVADGapDistanceFrames = maximumVADGapDistanceSeconds > 0
            ? max(
                1,
                FrameClockSync.frame(
                    for: maximumVADGapDistanceSeconds,
                    fps: fps,
                    mode: .ceil
                )
            )
            : 0
        let realOffsets = learnedTiming.segments.indices
            .filter { !learnedTiming.segments[$0].isGap }
            .sorted { lhs, rhs in
                let left = learnedTiming.segments[lhs]
                let right = learnedTiming.segments[rhs]
                if left.start != right.start { return left.start < right.start }
                if left.end != right.end { return left.end < right.end }
                return left.id.uuidString < right.id.uuidString
            }

        var gapResolvedSegments = learnedTiming.segments
        var finalBoundaryDecisions: [SubtitleFinalBoundaryDecision] = []
        var boundaryProvenances: [SpeechAnalysisProvenance] = []
        var protectedAuthoritativeVADLeftEndIDs: Set<UUID> = []
        var protectedAuthoritativeVADRightStartIDs: Set<UUID> = []
        let vadEvidence = vadAnalysisStatus == "complete"
            ? SubtitleDLFinalTimingPipeline.vadSilenceGaps(
                speechRanges: vadSpeechRanges,
                fps: fps,
                totalFrames: totalFrames
            )
            : (speechRangeCount: 0, gaps: [])
        // These counts describe the authoritative VAD evidence consumed by the
        // final boundary owner. They must remain truthful when no learned
        // timing profile is installed and the deterministic midpoint fallback is
        // the active path.
        metrics.vadSpeechRangeCount = vadEvidence.speechRangeCount
        metrics.vadSilenceGapCount = vadEvidence.gaps.count
        if maximumShortGapFrames > 0,
           realOffsets.count > 1,
           !vadEvidence.gaps.isEmpty {
            var claimedVADGapIndices: Set<Int> = []
            for position in 0..<(realOffsets.count - 1) {
                let leftOffset = realOffsets[position]
                let rightOffset = realOffsets[position + 1]
                let left = gapResolvedSegments[leftOffset]
                let right = gapResolvedSegments[rightOffset]
                let leftRange = FrameClockSync.segmentFrameRange(for: left, fps: fps)
                let rightRange = FrameClockSync.segmentFrameRange(for: right, fps: fps)
                let cueBoundaryFrame = leftRange.upperBound
                    + ((rightRange.lowerBound - leftRange.upperBound) / 2)
                let vadGapIndex = vadEvidence.gaps.indices
                    .filter { !claimedVADGapIndices.contains($0) }
                    .compactMap { index -> (index: Int, distance: Int)? in
                        let gap = vadEvidence.gaps[index]
                        guard gap.duration <= maximumShortGapFrames,
                              gap.start > leftRange.lowerBound,
                              gap.end < rightRange.upperBound else {
                            return nil
                        }
                        let distance: Int
                        if cueBoundaryFrame < gap.start {
                            distance = gap.start - cueBoundaryFrame
                        } else if cueBoundaryFrame > gap.end {
                            distance = cueBoundaryFrame - gap.end
                        } else {
                            distance = 0
                        }
                        guard distance <= maximumVADGapDistanceFrames else { return nil }
                        return (index, distance)
                    }
                    .min { lhs, rhs in
                        if lhs.distance != rhs.distance {
                            return lhs.distance < rhs.distance
                        }
                        return lhs.index < rhs.index
                    }?.index
                guard leftRange.upperBound <= rightRange.lowerBound,
                      let vadGapIndex else {
                    continue
                }
                let vadGap = vadEvidence.gaps[vadGapIndex]
                protectedAuthoritativeVADLeftEndIDs.insert(left.id)
                protectedAuthoritativeVADRightStartIDs.insert(right.id)

                var pairDecisions = boundaryDLDecisions.filter {
                    $0.leftSegmentID == left.id && $0.rightSegmentID == right.id
                }
                let alreadyHasBundledValue = pairDecisions.contains {
                    $0.status == .value
                        && $0.provenance.strategyID == "taption.subtitle_boundary.mlp_v1"
                }
                if runsBundledBoundaryModel, !alreadyHasBundledValue {
                    pairDecisions.append(BundledSubtitleBoundaryDLStrategy().decision(
                        for: SubtitleBoundaryDLRequest(
                            leftSegmentID: left.id,
                            rightSegmentID: right.id,
                            leftEndFrame: vadGap.start,
                            rightStartFrame: vadGap.end,
                            leftDurationFrames: max(1, leftRange.upperBound - leftRange.lowerBound),
                            rightDurationFrames: max(1, rightRange.upperBound - rightRange.lowerBound),
                            leftText: left.text,
                            rightText: right.text,
                            wordBoundaryFrames: [],
                            speechEdgeFrames: [vadGap.start, vadGap.end],
                            sourceFPS: fps
                        )
                    ))
                    metrics.boundaryDLInputDecisionCount += 1
                    boundaryDLStatuses.insert(pairDecisions.last?.status.rawValue ?? "invalid")
                    metrics.boundaryDLRuntimeStatus = boundaryDLStatuses
                        .sorted()
                        .joined(separator: ",")
                }
                let indexedDecisions = pairDecisions.enumerated().map { index, decision in
                    (
                        id: String(index),
                        decision: decision,
                        candidate: decision.policyCandidate(id: String(index))
                    )
                }
                guard let resolution = SubtitleFinalBoundaryPolicy.provisionalResolution(
                    leftEndFrame: vadGap.start,
                    rightStartFrame: vadGap.end,
                    sourceFPS: fps,
                    candidates: indexedDecisions.map { $0.candidate }
                ) else {
                    continue
                }

                let selectedFrame: Int
                let source: SubtitleFinalBoundarySource
                let effectiveDLStatus: SubtitleBoundaryDLDecisionStatus
                let selectedDLStrategyID: String?
                let selectedConfidence: Double?
                let selectedProvenance: SpeechAnalysisProvenance
                let flags: [String]
                if resolution.source == .boundaryModel,
                   let selectedID = resolution.selectedCandidateID,
                   let selected = indexedDecisions.first(where: { $0.id == selectedID }) {
                    selectedFrame = resolution.boundaryFrame
                    source = .boundaryDL
                    effectiveDLStatus = .value
                    selectedDLStrategyID = resolution.modelStrategyID
                    selectedConfidence = resolution.confidence
                    selectedProvenance = selected.decision.provenance.withSourceFPS(fps)
                    flags = ["verified_local_boundary_model_value"]
                    metrics.boundaryDLAlignedGapCount += 1
                    if selectedProvenance.parameters.contains(where: {
                        $0.key == "actual_neural_inference" && $0.value == "true"
                    }), let component = selectedProvenance.components.first(where: {
                        $0.role == "subtitle_boundary_model"
                    }) {
                        metrics.boundaryDLActualNeuralInferenceCount += 1
                        metrics.boundaryDLModelID = component.modelID
                        metrics.boundaryDLModelVersion = component.modelVersion
                        metrics.boundaryDLArtifactSHA256 = component.artifactSHA256
                    }
                } else {
                    selectedFrame = resolution.boundaryFrame
                    source = .midpointFallback
                    effectiveDLStatus = SubtitleBoundaryDLDecisionStatus(
                        policyStatus: resolution.modelStatus
                    )
                    selectedDLStrategyID = resolution.modelStrategyID
                    selectedConfidence = nil
                    selectedProvenance = SpeechAnalysisKnownArtifacts.subtitleBoundaryMidpointFallback(
                        sourceFPS: fps,
                        boundaryDLStatus: effectiveDLStatus.rawValue
                    )
                    flags = [
                        "boundary_dl_\(effectiveDLStatus.rawValue)",
                        "deterministic_integer_frame_midpoint"
                    ]
                    metrics.boundaryDLFallbackGapCount += 1
                    metrics.midpointFallbackGapCount += 1
                }
                guard vadGap.start > leftRange.lowerBound,
                      selectedFrame > vadGap.start,
                      selectedFrame <= vadGap.end,
                      selectedFrame < rightRange.upperBound else {
                    continue
                }

                gapResolvedSegments[leftOffset] = left.updatingTiming(
                    startFrame: leftRange.lowerBound,
                    endFrame: selectedFrame,
                    fps: fps
                )
                gapResolvedSegments[rightOffset] = right.updatingTiming(
                    startFrame: selectedFrame,
                    endFrame: rightRange.upperBound,
                    fps: fps
                )
                metrics.boundaryCandidateGapCount += 1
                claimedVADGapIndices.insert(vadGapIndex)
                boundaryProvenances.append(selectedProvenance)
                finalBoundaryDecisions.append(
                    SubtitleFinalBoundaryDecision(
                        leftSegmentID: left.id,
                        rightSegmentID: right.id,
                        leftEndFrameBeforeResolution: vadGap.start,
                        rightStartFrameBeforeResolution: vadGap.end,
                        resolvedBoundaryFrame: selectedFrame,
                        source: source,
                        boundaryDLStatus: effectiveDLStatus,
                        boundaryDLStrategyID: selectedDLStrategyID,
                        confidence: selectedConfidence,
                        provenanceStrategyID: selectedProvenance.strategyID,
                        flags: Array(Set(flags + [
                            "authoritative_vad_silence_gap",
                            "previous_cue_end_extended_to_resolved_boundary",
                            "incoming_cue_start_pulled_to_resolved_boundary"
                        ])).sorted()
                    )
                )
            }
        }

        let cutProvenance = SpeechAnalysisKnownArtifacts.subtitleBoundaryExactCutFinalizer(
            sourceFPS: fps,
            snapThresholdFrames: max(0, cutSnapThresholdFrames)
        )
        let cutFinalization = finalizeExactCuts(
            gapResolvedSegments,
            boundaryDecisions: finalBoundaryDecisions,
            fps: fps,
            exactCutFrames: exactCutFrames,
            cutSnapThresholdFrames: cutSnapThresholdFrames,
            totalFrames: totalFrames,
            provenanceStrategyID: cutProvenance.strategyID,
            protectedAuthoritativeVADLeftEndIDs: protectedAuthoritativeVADLeftEndIDs,
            protectedAuthoritativeVADRightStartIDs: protectedAuthoritativeVADRightStartIDs
        )
        metrics.exactCutOverrideGapCount = cutFinalization.exactCutOverrideGapCount
        metrics.exactCutFinalizedEdgeCount = cutFinalization.snappedEdgeCountsByID.values.reduce(0, +)
        if metrics.exactCutOverrideGapCount > 0 || metrics.exactCutFinalizedEdgeCount > 0 {
            boundaryProvenances.append(cutProvenance)
        }
        let boundaryEvidenceLimit = 32
        metrics.boundaryDecisionCount = cutFinalization.boundaryDecisions.count
        metrics.boundaryEvidenceTruncatedCount = max(
            0,
            cutFinalization.boundaryDecisions.count - boundaryEvidenceLimit
        )
        metrics.boundaryEvidence = cutFinalization.boundaryDecisions
            .prefix(boundaryEvidenceLimit)
            .map { decision in
                let preservedFrames = max(
                    0,
                    decision.resolvedBoundaryFrame - decision.leftEndFrameBeforeResolution
                )
                return [
                    String(decision.leftEndFrameBeforeResolution),
                    String(decision.rightStartFrameBeforeResolution),
                    String(decision.resolvedBoundaryFrame),
                    String(preservedFrames),
                    decision.source.rawValue,
                    decision.boundaryDLStatus.rawValue
                ].joined(separator: "/")
            }
            .joined(separator: ";")
        if let profile, profile.isStructurallyValid {
            boundaryProvenances.append(
                SpeechAnalysisKnownArtifacts.subtitleLearnedTimingPolicy(
                    profile: profile,
                    sourceFPS: fps
                )
            )
        }

        return SubtitleAutoCaptionFinalTimingResult(
            segments: cutFinalization.segments,
            metrics: metrics,
            cutSnappedEdgeCountsByID: cutFinalization.snappedEdgeCountsByID,
            boundaryDecisions: cutFinalization.boundaryDecisions,
            boundaryProvenances: SpeechAnalysisProvenance.normalized(boundaryProvenances)
        )
    }

    /// This function is intentionally the final timing mutation in the owner.
    /// A cut within an eligible short gap overrides both adjacent cue edges at
    /// the same canonical frame. All edges outside a boundary decision retain
    /// the existing bounded magnet behavior.
    private static func finalizeExactCuts(
        _ input: [SubtitleSegment],
        boundaryDecisions: [SubtitleFinalBoundaryDecision],
        fps: Double,
        exactCutFrames: Set<Int>,
        cutSnapThresholdFrames: Int,
        totalFrames: Int,
        provenanceStrategyID: String,
        protectedAuthoritativeVADLeftEndIDs: Set<UUID>,
        protectedAuthoritativeVADRightStartIDs: Set<UUID>
    ) -> CutFinalizationResult {
        let inferredTotalFrames = input
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: fps).upperBound }
            .max() ?? 0
        let resolvedTotalFrames = max(0, max(totalFrames, inferredTotalFrames))
        let cuts = Set(exactCutFrames.filter {
            $0 >= 0 && (resolvedTotalFrames == 0 || $0 <= resolvedTotalFrames)
        })
        guard !cuts.isEmpty else {
            return CutFinalizationResult(
                segments: input,
                snappedEdgeCountsByID: [:],
                boundaryDecisions: boundaryDecisions,
                exactCutOverrideGapCount: 0
            )
        }
        let sortedCuts = cuts.sorted()
        var segments = input
        var snappedEdgeCountsByID: [UUID: Int] = [:]
        var finalizedDecisions = boundaryDecisions
        var exactCutOverrideGapCount = 0

        func offset(for id: UUID) -> Int? {
            segments.firstIndex { $0.id == id }
        }
        func recordChangedEdge(for id: UUID) {
            snappedEdgeCountsByID[id, default: 0] += 1
        }

        // Any exact cut inside the original eligible short gap is authoritative,
        // even when its distance from the provisional midpoint exceeds the
        // ordinary edge magnet threshold.
        for index in finalizedDecisions.indices {
            let decision = finalizedDecisions[index]
            guard let leftOffset = offset(for: decision.leftSegmentID),
                  let rightOffset = offset(for: decision.rightSegmentID) else {
                continue
            }
            guard let cut = SubtitleFinalBoundaryPolicy.exactCutOverride(
                provisionalBoundaryFrame: decision.resolvedBoundaryFrame,
                leftEndFrame: decision.leftEndFrameBeforeResolution,
                rightStartFrame: decision.rightStartFrameBeforeResolution,
                exactCutFrames: cuts
            ) else {
                continue
            }
            let left = segments[leftOffset]
            let right = segments[rightOffset]
            let leftRange = FrameClockSync.segmentFrameRange(for: left, fps: fps)
            let rightRange = FrameClockSync.segmentFrameRange(for: right, fps: fps)
            guard cut > leftRange.lowerBound, cut < rightRange.upperBound else {
                continue
            }
            if leftRange.upperBound != cut { recordChangedEdge(for: left.id) }
            if rightRange.lowerBound != cut { recordChangedEdge(for: right.id) }
            segments[leftOffset] = left.updatingTiming(
                startFrame: leftRange.lowerBound,
                endFrame: cut,
                fps: fps
            )
            segments[rightOffset] = right.updatingTiming(
                startFrame: cut,
                endFrame: rightRange.upperBound,
                fps: fps
            )
            finalizedDecisions[index] = decision.replacingWithExactCut(
                frame: cut,
                provenanceStrategyID: provenanceStrategyID
            )
            exactCutOverrideGapCount += 1
        }

        let protectedLeftEndIDs = protectedAuthoritativeVADLeftEndIDs.union(
            boundaryDecisions.map(\.leftSegmentID)
        )
        let protectedRightStartIDs = protectedAuthoritativeVADRightStartIDs.union(
            boundaryDecisions.map(\.rightSegmentID)
        )
        let threshold = max(0, cutSnapThresholdFrames)
        for offset in segments.indices where !segments[offset].isGap {
            let segment = segments[offset]
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            var start = range.lowerBound
            var end = range.upperBound
            if !protectedRightStartIDs.contains(segment.id),
               let cut = nearestFrame(to: start, candidates: sortedCuts),
               abs(cut - start) <= threshold,
               cut < end {
                start = cut
            }
            if !protectedLeftEndIDs.contains(segment.id),
               let cut = nearestFrame(to: end, candidates: sortedCuts),
               abs(cut - end) <= threshold,
               cut > start {
                end = cut
            }
            guard start != range.lowerBound || end != range.upperBound else {
                continue
            }
            if start != range.lowerBound { recordChangedEdge(for: segment.id) }
            if end != range.upperBound { recordChangedEdge(for: segment.id) }
            segments[offset] = segment.updatingTiming(
                startFrame: start,
                endFrame: end,
                fps: fps
            )
        }

        return CutFinalizationResult(
            segments: segments,
            snappedEdgeCountsByID: snappedEdgeCountsByID,
            boundaryDecisions: finalizedDecisions,
            exactCutOverrideGapCount: exactCutOverrideGapCount
        )
    }

    private static func nearestFrame(to frame: Int, candidates: [Int]) -> Int? {
        candidates.min { lhs, rhs in
            let leftDistance = abs(lhs - frame)
            let rightDistance = abs(rhs - frame)
            if leftDistance != rightDistance { return leftDistance < rightDistance }
            return lhs < rhs
        }
    }
}

/// `subtitle_timing_policy_probe` — one record per refinement run.
///
/// A separate action rather than an extra column on `stt_window_accuracy_probe`,
/// because the Whisper path emits that probe from the view-model layer while
/// this stage runs inside the speech core. `job_id`, `window_id` and the window
/// time range are carried so the two records join on a device log.
///
/// Cost contract: window scoped, once per packaged window. Field assembly is
/// linear in the constant table and `AutomationLogger` already moves encoding
/// and file I/O off the calling thread.
nonisolated enum SubtitleTimingPolicyProbe {
    static let event = "subtitle_timing_policy_probe"

    static func record(
        metrics: SubtitleTimingRefinementMetrics,
        context: SubtitleTimingRefinementContext,
        emit: (String, [String: AutomationLogValue]) -> Void = { event, fields in
            AutomationLogger.shared.log(event, fields: fields)
        }
    ) {
        emit(
            event,
            metrics.automationFields(
                policy: context.policy,
                jobID: context.jobID,
                windowID: context.windowID,
                windowRange: context.windowRange
            )
        )
    }
}
