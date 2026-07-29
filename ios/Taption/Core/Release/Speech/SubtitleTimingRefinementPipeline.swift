import Foundation

/// One decoder word with its alignment time, engine independent.
///
/// WhisperKit's `WordTiming` is mapped onto this at the runtime boundary so the
/// pipeline (and its tests) never need the WhisperKit module. An Apple
/// `SpeechTranscriber` word range maps onto the same shape if that engine ever
/// exposes one.
nonisolated struct SubtitleWordTiming: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let probability: Double

    init(start: TimeInterval, end: TimeInterval, probability: Double) {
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

    static let inactive = SubtitleTimingRefinementContext(
        policy: .disabled,
        languageTag: nil,
        wordBoundaries: .empty,
        speechEdges: .empty,
        framesPerSecond: nil,
        jobID: nil,
        windowID: nil,
        windowRange: nil,
        wordTimestampElapsed: nil,
        wordTimestampAlignmentRuns: nil,
        wordTimestampsSupported: nil
    )

    init(
        policy: SubtitleTimingPolicy,
        languageTag: String?,
        wordBoundaries: SubtitleWordBoundaryTable = .empty,
        speechEdges: SubtitleSpeechEdgeTable = .empty,
        framesPerSecond: Double? = nil,
        jobID: UUID? = nil,
        windowID: UUID? = nil,
        windowRange: RecognitionTimeRange? = nil,
        wordTimestampElapsed: TimeInterval? = nil,
        wordTimestampAlignmentRuns: Int? = nil,
        wordTimestampsSupported: Bool? = nil
    ) {
        self.policy = policy
        self.languageTag = languageTag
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
    }

    var isActive: Bool {
        policy.isActive
    }

    /// A copy scoped to one publish window, keeping the same policy and tables.
    func scoped(jobID: UUID?, windowID: UUID?, windowRange: RecognitionTimeRange?) -> Self {
        SubtitleTimingRefinementContext(
            policy: policy,
            languageTag: languageTag,
            wordBoundaries: wordBoundaries,
            speechEdges: speechEdges,
            framesPerSecond: framesPerSecond,
            jobID: jobID,
            windowID: windowID,
            windowRange: windowRange,
            wordTimestampElapsed: wordTimestampElapsed,
            wordTimestampAlignmentRuns: wordTimestampAlignmentRuns,
            wordTimestampsSupported: wordTimestampsSupported
        )
    }

    /// A copy carrying freshly measured decoder word timings.
    func withWordTimings(
        _ timings: [SubtitleWordTiming],
        elapsed: TimeInterval?,
        alignmentRuns: Int?,
        supported: Bool?
    ) -> Self {
        SubtitleTimingRefinementContext(
            policy: policy,
            languageTag: languageTag,
            wordBoundaries: SubtitleWordBoundaryTable(wordTimings: timings, policy: policy),
            speechEdges: speechEdges,
            framesPerSecond: framesPerSecond,
            jobID: jobID,
            windowID: windowID,
            windowRange: windowRange,
            wordTimestampElapsed: elapsed,
            wordTimestampAlignmentRuns: alignmentRuns,
            wordTimestampsSupported: supported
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
    var shiftRejectedEdgeCount = 0
    var totalEdgeShiftSeconds: TimeInterval = 0
    var maximumEdgeShiftSeconds: TimeInterval = 0
    var movedEdgeCount = 0
    var framesPerSecond: Double?
    var wordTimestampElapsed: TimeInterval?
    var wordTimestampAlignmentRuns: Int?
    var wordTimestampsSupported: Bool?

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
///   3. neighbour/overlap repair, minimum and maximum duration, CPS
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

        guard context.isActive, !packets.isEmpty else {
            return SubtitleTimingRefinementResult(packets: packets, metrics: metrics)
        }

        let policy = context.policy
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
               end - start < profile.minDurationSec - 1e-9 {
                let target = min(start + profile.minDurationSec, max(start, ceiling))
                if target > end {
                    end = target
                    metrics.minimumDurationRepairCount += 1
                }
            }
            if policy.capsMaximumDurationAfterSnap,
               end - start > profile.hardMaxDurationSec + 1e-9,
               originalDuration <= profile.hardMaxDurationSec + 1e-9 {
                end = start + profile.hardMaxDurationSec
                metrics.maximumDurationClampCount += 1
            }
            if policy.repairsCPSAfterSnap {
                let characters = ordered[index].text.filter { !$0.isWhitespace }.count
                let requiredDuration = Double(characters) / max(0.1, profile.maxCPS)
                if end - start < requiredDuration - 1e-9 {
                    let allowed = min(
                        start + min(requiredDuration, profile.hardMaxDurationSec),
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
                FrameClockSync.frame(for: profile.minDurationSec, fps: normalizedFPS, mode: .ceil)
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
            let start = edges[index].start
            let end = max(start, edges[index].end)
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
