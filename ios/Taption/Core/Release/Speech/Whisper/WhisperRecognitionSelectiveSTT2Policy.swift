import Foundation
import UIKit

nonisolated enum WhisperRecognitionSTT2ExecutionMode: String, Codable, Sendable {
    case off
    case selective
    case fullComparison = "full_comparison"
}

nonisolated struct WhisperRecognitionSTT2ExecutionDecision: Equatable, Sendable {
    let mode: WhisperRecognitionSTT2ExecutionMode
    let reason: String

    var isAllowed: Bool { mode != .off }
}

/// Mobile lane-handoff contract: when a distinct installed Turbo lane was
/// requested, evict STT1 before sampling memory pressure for STT2. This keeps
/// the two Core ML graphs from overlapping and prevents STT1's own resident
/// footprint from falsely failing the STT2 gate.
nonisolated enum WhisperRecognitionSTT2LaneHandoffPolicy {
    static let recoveryPollCount = 4
    static let recoveryPollNanoseconds: UInt64 = 250_000_000

    static func shouldReleasePrimaryCacheBeforeResourceGate(
        stt2Enabled: Bool,
        primaryModelID: WhisperRecognitionModelID,
        candidateModelID: WhisperRecognitionModelID,
        candidateInstalled: Bool
    ) -> Bool {
        stt2Enabled
            && primaryModelID != candidateModelID
            && candidateInstalled
    }

    static func requiresBoundedRecoveryPoll(
        didReleasePrimaryLane: Bool,
        memoryPressureStage: String
    ) -> Bool {
        guard didReleasePrimaryLane else { return false }
        let normalized = memoryPressureStage
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return normalized == "warning" || normalized == "critical"
    }
}

/// Device gate for the internal STT2 lane. Public builds remain fail-closed.
/// iPhone may run only the bounded selective lane. Full-track comparison is an
/// explicit high-quality option for an iPad with a nominal thermal/memory
/// state. Battery state is observational only and never changes this decision.
nonisolated enum WhisperRecognitionSTT2ExecutionPolicy {
    static let minimumPhysicalMemoryBytes: UInt64 = 7_000_000_000

    static func decision(
        stt2Enabled: Bool,
        fullComparisonRequested: Bool,
        internalBuild: Bool,
        profile: DeviceResourceProfile,
        memoryPressureStage: String
    ) -> WhisperRecognitionSTT2ExecutionDecision {
        guard stt2Enabled else {
            return .init(mode: .off, reason: "user_disabled")
        }
        guard internalBuild else {
            return .init(mode: .off, reason: "internal_build_gate")
        }
        guard !profile.lowPowerModeEnabled else {
            return .init(mode: .off, reason: "low_power_mode")
        }
        // Heat: the THM018 ladder refuses the second model only at `.critical`.
        guard ThermalWorkloadPolicy.admitsNewOptionalWork(profile.thermalState) else {
            return .init(mode: .off, reason: "thermal_gate")
        }
        let normalizedMemoryPressure = memoryPressureStage
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard normalizedMemoryPressure != "warning", normalizedMemoryPressure != "critical" else {
            return .init(mode: .off, reason: "memory_pressure_gate")
        }

        if profile.idiom == .phone {
            return .init(
                mode: .selective,
                reason: fullComparisonRequested
                    ? "iphone_full_comparison_disabled_selective_only"
                    : "iphone_selective"
            )
        }

        guard profile.idiom == .pad else {
            return .init(mode: .off, reason: "unsupported_idiom")
        }
        guard profile.physicalMemoryBytes >= minimumPhysicalMemoryBytes else {
            return .init(mode: .off, reason: "ipad_memory_gate")
        }
        return .init(
            mode: fullComparisonRequested ? .fullComparison : .selective,
            reason: fullComparisonRequested
                ? "eligible_ipad_full_comparison"
                : "eligible_ipad_selective"
        )
    }
}

nonisolated enum WhisperRecognitionSTT2RecheckReason: String, Codable, Hashable, Sendable {
    case missingSpeech = "missing_speech"
    case longGap = "long_gap"
    case lowConfidence = "low_confidence"
}

nonisolated struct WhisperRecognitionSTT2RecheckRange: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let reasons: Set<WhisperRecognitionSTT2RecheckReason>
    let sourceRowIDs: Set<UUID>
    let primaryConfidence: Double?

    var duration: TimeInterval { max(0, end - start) }
}

nonisolated struct WhisperRecognitionSTT2RecheckPlan: Equatable, Sendable {
    let ranges: [WhisperRecognitionSTT2RecheckRange]
    let rawRangeCount: Int
    let totalAudioDuration: TimeInterval
}

/// Clean-room port of AI Subtitle Studio's selective-secondary-recheck shape:
/// low-score + missing-VAD speech + route/gap candidates, then overlap collapse
/// and a worst-first segment/audio budget. STT1 stays visible while this plan
/// runs and the caller publishes at most one final patch.
nonisolated enum WhisperRecognitionSelectiveSTT2Planner {
    static let lowConfidenceThreshold = 0.64
    static let minimumReplacementImprovement = 0.02
    static let recheckPadding: TimeInterval = 0.45
    static let minimumMissingSpeechDuration: TimeInterval = 0.55
    static let longGapThreshold: TimeInterval = 5.0
    static let maximumRangeCount = 8
    static let maximumAudioDuration: TimeInterval = 45.0

    static func plan(
        stt1Rows: [WhisperRecognitionDraftRow],
        vadRanges: [RecognitionTimeRange],
        mediaDuration: TimeInterval,
        cutBoundaryTimes: [TimeInterval] = []
    ) -> WhisperRecognitionSTT2RecheckPlan {
        let duration = max(0, mediaDuration)
        let interiorCuts = cutBoundaryTimes
            .filter { $0.isFinite && $0 > 0 && $0 < duration }
            .sorted()
        let orderedRows = stt1Rows
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.end > $0.start }
            .sorted(by: rowOrder)
        let speechRanges = normalizedRanges(vadRanges, mediaDuration: duration)
        var candidates: [WhisperRecognitionSTT2RecheckRange] = []

        for row in orderedRows {
            guard let confidence = row.confidence,
                  confidence <= lowConfidenceThreshold else {
                continue
            }
            candidates.append(
                makeRange(
                    start: row.start - recheckPadding,
                    end: row.end + recheckPadding,
                    coreStart: row.start,
                    coreEnd: row.end,
                    cutBoundaryTimes: interiorCuts,
                    reason: .lowConfidence,
                    sourceRowIDs: [row.id],
                    primaryConfidence: confidence,
                    mediaDuration: duration
                )
            )
        }

        for speechRange in speechRanges {
            for uncovered in uncoveredRanges(in: speechRange, rows: orderedRows)
            where uncovered.duration >= minimumMissingSpeechDuration {
                candidates.append(
                    makeRange(
                        start: uncovered.start - recheckPadding,
                        end: uncovered.end + recheckPadding,
                        coreStart: uncovered.start,
                        coreEnd: uncovered.end,
                        cutBoundaryTimes: interiorCuts,
                        reason: .missingSpeech,
                        sourceRowIDs: [],
                        primaryConfidence: nil,
                        mediaDuration: duration
                    )
                )
            }
        }

        for (left, right) in zip(orderedRows, orderedRows.dropFirst()) {
            let gapStart = left.end
            let gapEnd = right.start
            guard gapEnd - gapStart >= longGapThreshold else { continue }
            for speechRange in speechRanges {
                let start = max(gapStart, speechRange.start)
                let end = min(gapEnd, speechRange.end)
                guard end - start >= minimumMissingSpeechDuration else { continue }
                candidates.append(
                    makeRange(
                        start: start - recheckPadding,
                        end: end + recheckPadding,
                        coreStart: start,
                        coreEnd: end,
                        cutBoundaryTimes: interiorCuts,
                        reason: .longGap,
                        sourceRowIDs: [left.id, right.id],
                        primaryConfidence: nil,
                        mediaDuration: duration
                    )
                )
            }
        }

        let collapsed = collapse(candidates)
        let selected = budget(collapsed)
        return WhisperRecognitionSTT2RecheckPlan(
            ranges: selected,
            rawRangeCount: collapsed.count,
            totalAudioDuration: selected.reduce(0) { $0 + $1.duration }
        )
    }

    private static func makeRange(
        start: TimeInterval,
        end: TimeInterval,
        coreStart: TimeInterval,
        coreEnd: TimeInterval,
        cutBoundaryTimes: [TimeInterval],
        reason: WhisperRecognitionSTT2RecheckReason,
        sourceRowIDs: Set<UUID>,
        primaryConfidence: Double?,
        mediaDuration: TimeInterval
    ) -> WhisperRecognitionSTT2RecheckRange {
        var clampedStart = min(max(0, start), mediaDuration)
        var clampedEnd = min(max(clampedStart, end), mediaDuration)
        // Never allow recheck padding to spill across an adjacent cut boundary
        // and re-decode the neighbouring clip's speech.
        if !cutBoundaryTimes.isEmpty {
            if let precedingCut = cutBoundaryTimes.last(where: { $0 <= coreStart + 1e-6 }) {
                clampedStart = max(clampedStart, precedingCut)
            }
            if let followingCut = cutBoundaryTimes.first(where: { $0 >= coreEnd - 1e-6 }) {
                clampedEnd = min(clampedEnd, followingCut)
            }
        }
        let resolvedStart = min(max(0, clampedStart), mediaDuration)
        let resolvedEnd = min(max(resolvedStart, clampedEnd), mediaDuration)
        return WhisperRecognitionSTT2RecheckRange(
            start: resolvedStart,
            end: resolvedEnd,
            reasons: [reason],
            sourceRowIDs: sourceRowIDs,
            primaryConfidence: primaryConfidence
        )
    }

    private static func normalizedRanges(
        _ ranges: [RecognitionTimeRange],
        mediaDuration: TimeInterval
    ) -> [RecognitionTimeRange] {
        let ordered = ranges.compactMap { range -> RecognitionTimeRange? in
            let start = min(max(0, range.start), mediaDuration)
            let end = min(max(start, range.end), mediaDuration)
            return end > start ? RecognitionTimeRange(start: start, end: end) : nil
        }.sorted {
            $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start
        }
        var merged: [RecognitionTimeRange] = []
        for range in ordered {
            guard let previous = merged.last, range.start <= previous.end else {
                merged.append(range)
                continue
            }
            merged[merged.count - 1] = RecognitionTimeRange(
                start: previous.start,
                end: max(previous.end, range.end)
            )
        }
        return merged
    }

    private static func uncoveredRanges(
        in speechRange: RecognitionTimeRange,
        rows: [WhisperRecognitionDraftRow]
    ) -> [RecognitionTimeRange] {
        var cursor = speechRange.start
        var uncovered: [RecognitionTimeRange] = []
        for row in rows where row.end > speechRange.start && row.start < speechRange.end {
            let rowStart = max(speechRange.start, row.start)
            let rowEnd = min(speechRange.end, row.end)
            if rowStart > cursor {
                uncovered.append(RecognitionTimeRange(start: cursor, end: rowStart))
            }
            cursor = max(cursor, rowEnd)
        }
        if cursor < speechRange.end {
            uncovered.append(RecognitionTimeRange(start: cursor, end: speechRange.end))
        }
        return uncovered
    }

    private static func collapse(
        _ ranges: [WhisperRecognitionSTT2RecheckRange]
    ) -> [WhisperRecognitionSTT2RecheckRange] {
        let ordered = ranges.filter { $0.end > $0.start }.sorted {
            $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start
        }
        var collapsed: [WhisperRecognitionSTT2RecheckRange] = []
        for range in ordered {
            guard let previous = collapsed.last, range.start <= previous.end + 0.05 else {
                collapsed.append(range)
                continue
            }
            collapsed[collapsed.count - 1] = WhisperRecognitionSTT2RecheckRange(
                start: previous.start,
                end: max(previous.end, range.end),
                reasons: previous.reasons.union(range.reasons),
                sourceRowIDs: previous.sourceRowIDs.union(range.sourceRowIDs),
                primaryConfidence: [previous.primaryConfidence, range.primaryConfidence]
                    .compactMap { $0 }
                    .min()
            )
        }
        return collapsed
    }

    private static func budget(
        _ ranges: [WhisperRecognitionSTT2RecheckRange]
    ) -> [WhisperRecognitionSTT2RecheckRange] {
        let prioritized = ranges.sorted { lhs, rhs in
            let lhsPriority = priority(lhs)
            let rhsPriority = priority(rhs)
            if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
            if lhs.primaryConfidence != rhs.primaryConfidence {
                return (lhs.primaryConfidence ?? -1) < (rhs.primaryConfidence ?? -1)
            }
            return lhs.duration > rhs.duration
        }
        var selected: [WhisperRecognitionSTT2RecheckRange] = []
        var selectedDuration: TimeInterval = 0
        for range in prioritized {
            guard selected.count < maximumRangeCount else { break }
            if !selected.isEmpty, selectedDuration + range.duration > maximumAudioDuration {
                continue
            }
            selected.append(range)
            selectedDuration += range.duration
        }
        return selected.sorted {
            $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start
        }
    }

    private static func priority(_ range: WhisperRecognitionSTT2RecheckRange) -> Int {
        if range.reasons.contains(.missingSpeech) { return 0 }
        if range.reasons.contains(.longGap) { return 1 }
        return 2
    }

    private static func rowOrder(
        _ lhs: WhisperRecognitionDraftRow,
        _ rhs: WhisperRecognitionDraftRow
    ) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

nonisolated struct WhisperRecognitionSelectiveSTT2AssemblyResult: Equatable, Sendable {
    let finalRows: [WhisperRecognitionDraftRow]
    let stt2SelectedRowIDs: Set<UUID>
    let replacedRowCount: Int
    let insertedRowCount: Int
    let candidateRowCount: Int
    let diagnostics: WhisperRecognitionSelectiveSTT2AssemblyDiagnostics
}

/// Stable, text-free evidence for the two-pass merge. Row identity and unioned
/// time coverage make this useful in device logs without leaking transcript
/// content or depending on decoder ordering.
nonisolated struct WhisperRecognitionSelectiveSTT2AssemblyDiagnostics: Equatable, Sendable {
    let stt1InputRowCount: Int
    let stt1RetainedRowCount: Int
    let stt1DroppedRowCount: Int
    let stt2CandidateRowCount: Int
    let stt2ValidCandidateRowCount: Int
    let stt2RejectedCandidateRowCount: Int
    let finalRowCount: Int
    let stt1InputCoverageSeconds: TimeInterval
    let stt1RetainedCoverageSeconds: TimeInterval
    let finalCoverageSeconds: TimeInterval

    var stt2AddedCoverageSeconds: TimeInterval {
        max(0, finalCoverageSeconds - stt1RetainedCoverageSeconds)
    }
}

/// Applies only demonstrably better selective candidates. Full comparison is
/// evidence-only: STT1 remains the final text/timing authority. For selective
/// replacements, STT1 identity and timing stay immutable so cut-aligned edges
/// cannot move; only missing speech may add a new STT2 row.
nonisolated enum WhisperRecognitionSelectiveSTT2AssemblyPolicy {
    static let minimumOverlapRatio = 0.60

    static func baselineDiagnostics(
        stt1Rows: [WhisperRecognitionDraftRow]
    ) -> WhisperRecognitionSelectiveSTT2AssemblyDiagnostics {
        diagnostics(
            stt1Rows: stt1Rows,
            finalRows: stt1Rows,
            stt2Rows: [],
            validCandidateCount: 0
        )
    }

    static func assemble(
        stt1Rows: [WhisperRecognitionDraftRow],
        stt2Rows: [WhisperRecognitionDraftRow],
        recheckPlan: WhisperRecognitionSTT2RecheckPlan,
        mode: WhisperRecognitionSTT2ExecutionMode
    ) -> WhisperRecognitionSelectiveSTT2AssemblyResult {
        guard mode == .selective else {
            let diagnostics = diagnostics(
                stt1Rows: stt1Rows,
                finalRows: stt1Rows,
                stt2Rows: stt2Rows,
                validCandidateCount: stt2Rows.filter(isValidCandidate).count
            )
            return .init(
                finalRows: stt1Rows,
                stt2SelectedRowIDs: [],
                replacedRowCount: 0,
                insertedRowCount: 0,
                candidateRowCount: stt2Rows.count,
                diagnostics: diagnostics
            )
        }
        let orderedCandidates = stt2Rows.filter(isValidCandidate).sorted(by: rowOrder)
        var maxEnds = [Double]()
        maxEnds.reserveCapacity(orderedCandidates.count)
        for candidate in orderedCandidates {
            maxEnds.append(max(maxEnds.last ?? -.infinity, candidate.end))
        }
        var consumedCandidateIDs: Set<UUID> = []
        var stt2SelectedRowIDs: Set<UUID> = []
        var replacedCount = 0
        var finalRows = stt1Rows.map { row -> WhisperRecognitionDraftRow in
            guard row.state != .userEdited,
                  let primaryConfidence = row.confidence,
                  primaryConfidence <= WhisperRecognitionSelectiveSTT2Planner.lowConfidenceThreshold,
                  let candidate = bestCandidate(for: row, candidates: orderedCandidates, maxEnds: maxEnds),
                  let candidateConfidence = candidate.confidence,
                  candidateConfidence >= primaryConfidence
                    + WhisperRecognitionSelectiveSTT2Planner.minimumReplacementImprovement else {
                return row
            }
            consumedCandidateIDs.insert(candidate.id)
            stt2SelectedRowIDs.insert(row.id)
            replacedCount += 1
            return WhisperRecognitionDraftRow(
                id: row.id,
                start: row.start,
                end: row.end,
                text: candidate.text,
                speakerID: row.speakerID ?? candidate.speakerID,
                confidence: candidate.confidence,
                state: .finalized,
                sourceWindowID: row.sourceWindowID
            )
        }

        let insertionRanges = recheckPlan.ranges.filter {
            $0.reasons.contains(.missingSpeech) || $0.reasons.contains(.longGap)
        }
        var insertedCount = 0
        for candidate in orderedCandidates where !consumedCandidateIDs.contains(candidate.id) {
            let text = candidate.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty,
                  (candidate.confidence ?? 0) >= WhisperRecognitionSelectiveSTT2Planner.lowConfidenceThreshold,
                  insertionRanges.contains(where: { overlaps(candidate, range: $0) }),
                  !finalRows.contains(where: { overlapRatio($0, candidate) >= minimumOverlapRatio }),
                  !SubtitleDocumentDeduplicationPolicy.isDuplicateOfExisting(candidate, in: finalRows) else {
                continue
            }
            finalRows.append(
                WhisperRecognitionDraftRow(
                    id: candidate.id,
                    start: candidate.start,
                    end: candidate.end,
                    text: candidate.text,
                    speakerID: candidate.speakerID,
                    confidence: candidate.confidence,
                    state: .finalized,
                    sourceWindowID: candidate.sourceWindowID
                )
            )
            stt2SelectedRowIDs.insert(candidate.id)
            insertedCount += 1
        }
        finalRows.sort(by: rowOrder)
        // This is a hard preservation guard. STT2 may replace the payload of
        // a stable STT1 identity or add a new cue, but it can never remove the
        // baseline identity silently (including if future merge logic changes).
        let finalIDs = Set(finalRows.map(\.id))
        let missingBaselineRows = stt1Rows.filter { !finalIDs.contains($0.id) }
        if !missingBaselineRows.isEmpty {
            finalRows.append(contentsOf: missingBaselineRows)
            finalRows.sort(by: rowOrder)
        }
        let diagnostics = diagnostics(
            stt1Rows: stt1Rows,
            finalRows: finalRows,
            stt2Rows: stt2Rows,
            validCandidateCount: orderedCandidates.count
        )
        return .init(
            finalRows: finalRows,
            stt2SelectedRowIDs: stt2SelectedRowIDs,
            replacedRowCount: replacedCount,
            insertedRowCount: insertedCount,
            candidateRowCount: stt2Rows.count,
            diagnostics: diagnostics
        )
    }

    static func assembledWordTimings(
        stt1WordTimings: [SubtitleWordTiming],
        stt2WordTimings: [SubtitleWordTiming],
        finalRows: [WhisperRecognitionDraftRow],
        stt2SelectedRowIDs: Set<UUID>
    ) -> [SubtitleWordTiming] {
        let stt2Rows = finalRows
            .filter { stt2SelectedRowIDs.contains($0.id) }
            .sorted(by: rowOrder)
        func isOwnedBySelectedSTT2Row(_ timing: SubtitleWordTiming) -> Bool {
            let midpoint = timing.start + ((timing.end - timing.start) / 2)
            return stt2Rows.contains { row in
                midpoint >= row.start && midpoint < row.end
            }
        }
        // Preserve raw STT1 decoder evidence outside replaced/inserted STT2
        // ownership. Midpoint ownership makes a word crossing the replacement
        // edge belong to exactly one lane instead of duplicating both sources.
        let selected = stt1WordTimings.filter { !isOwnedBySelectedSTT2Row($0) }
            + stt2WordTimings.filter(isOwnedBySelectedSTT2Row)
        var seen: Set<String> = []
        return selected
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                if lhs.provenanceStrategyID != rhs.provenanceStrategyID {
                    return (lhs.provenanceStrategyID ?? "") < (rhs.provenanceStrategyID ?? "")
                }
                return lhs.text < rhs.text
            }
            .filter { timing in
                seen.insert([
                    String(timing.start.bitPattern),
                    String(timing.end.bitPattern),
                    timing.provenanceStrategyID ?? "",
                    timing.text,
                    timing.tokenIDs.map(String.init).joined(separator: ",")
                ].joined(separator: "|" )).inserted
            }
    }

    private static func bestCandidate(
        for row: WhisperRecognitionDraftRow,
        candidates: [WhisperRecognitionDraftRow],
        maxEnds: [Double]
    ) -> WhisperRecognitionDraftRow? {
        // Prefix maxima retain long candidates spanning multiple shorter ones.
        var lower = 0
        var upper = candidates.count
        if row.start.isFinite && row.end.isFinite && row.start < row.end {
            while lower < upper {
                let mid = (lower + upper) / 2
                if maxEnds[mid] <= row.start { lower = mid + 1 } else { upper = mid }
            }
            upper = lower
            while upper < candidates.count && candidates[upper].start < row.end {
                upper += 1
            }
        }
        return candidates[lower..<upper]
            .filter { overlapRatio(row, $0) >= minimumOverlapRatio }
            .max { lhs, rhs in
                if lhs.confidence != rhs.confidence {
                    return (lhs.confidence ?? 0) < (rhs.confidence ?? 0)
                }
                return overlapRatio(row, lhs) < overlapRatio(row, rhs)
            }
    }

    private static func isValidCandidate(_ row: WhisperRecognitionDraftRow) -> Bool {
        row.state != .failedRange
            && row.state != .recognizing
            && row.start.isFinite
            && row.end.isFinite
            && row.end > row.start
            && !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (row.confidence?.isFinite ?? true)
    }

    private static func diagnostics(
        stt1Rows: [WhisperRecognitionDraftRow],
        finalRows: [WhisperRecognitionDraftRow],
        stt2Rows: [WhisperRecognitionDraftRow],
        validCandidateCount: Int
    ) -> WhisperRecognitionSelectiveSTT2AssemblyDiagnostics {
        let inputIDs = Set(stt1Rows.map(\.id))
        let retainedIDs = inputIDs.intersection(Set(finalRows.map(\.id)))
        return WhisperRecognitionSelectiveSTT2AssemblyDiagnostics(
            stt1InputRowCount: stt1Rows.count,
            stt1RetainedRowCount: retainedIDs.count,
            stt1DroppedRowCount: max(0, inputIDs.count - retainedIDs.count),
            stt2CandidateRowCount: stt2Rows.count,
            stt2ValidCandidateRowCount: validCandidateCount,
            stt2RejectedCandidateRowCount: max(0, stt2Rows.count - validCandidateCount),
            finalRowCount: finalRows.count,
            stt1InputCoverageSeconds: unionCoverage(stt1Rows),
            stt1RetainedCoverageSeconds: unionCoverage(finalRows.filter { inputIDs.contains($0.id) }),
            finalCoverageSeconds: unionCoverage(finalRows)
        )
    }

    private static func unionCoverage(_ rows: [WhisperRecognitionDraftRow]) -> TimeInterval {
        let intervals = rows.compactMap { row -> (TimeInterval, TimeInterval)? in
            guard row.start.isFinite, row.end.isFinite, row.end > row.start else { return nil }
            return (row.start, row.end)
        }.sorted { lhs, rhs in
            lhs.0 == rhs.0 ? lhs.1 < rhs.1 : lhs.0 < rhs.0
        }
        var coverage: TimeInterval = 0
        var current: (TimeInterval, TimeInterval)?
        for interval in intervals {
            guard let active = current else {
                current = interval
                continue
            }
            if interval.0 <= active.1 {
                current = (active.0, max(active.1, interval.1))
            } else {
                coverage += active.1 - active.0
                current = interval
            }
        }
        if let active = current {
            coverage += active.1 - active.0
        }
        return coverage
    }

    private static func overlaps(
        _ row: WhisperRecognitionDraftRow,
        range: WhisperRecognitionSTT2RecheckRange
    ) -> Bool {
        min(row.end, range.end) > max(row.start, range.start)
    }

    private static func overlapRatio(
        _ lhs: WhisperRecognitionDraftRow,
        _ rhs: WhisperRecognitionDraftRow
    ) -> Double {
        let overlap = max(0, min(lhs.end, rhs.end) - max(lhs.start, rhs.start))
        let span = max(0.001, min(lhs.end - lhs.start, rhs.end - rhs.start))
        return min(1, overlap / span)
    }

    private static func rowOrder(
        _ lhs: WhisperRecognitionDraftRow,
        _ rhs: WhisperRecognitionDraftRow
    ) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
