import Foundation

/// R6 — user-driven partial re-recognition. Unlike the automatic selective-STT2
/// recheck (which only re-passes low-confidence segments and keeps STT1 unless a
/// candidate is strictly better), this is an explicit user request to redo a
/// span: "re-recognize this segment" (a row long-press) or "re-recognize from
/// here" (the P5' playhead-knob popup in phase2). Phase2 owns those UI triggers;
/// this file is the shared engine both call.
///
/// The scope resolves to a single time range; the range's audio is re-run through
/// `WhisperKitRecognitionRuntime.reRecognizeRange`, and the fresh rows replace the
/// in-range rows via `WhisperRecognitionPartialReRecognitionAssemblyPolicy`.
nonisolated struct WhisperRecognitionPartialReRecognitionRequest: Equatable, Sendable {
    enum Scope: Equatable, Sendable {
        /// A specific span (e.g. one subtitle segment's [start, end]).
        case range(start: TimeInterval, end: TimeInterval)
        /// "From here" — the current playhead to the end of the media.
        case fromTime(TimeInterval)
    }

    let scope: Scope
    /// When true, user-edited rows inside the span are preserved rather than
    /// overwritten by fresh recognition. Defaults to true so a broad "from here"
    /// re-run never silently discards manual edits.
    let preservesUserEdits: Bool

    init(scope: Scope, preservesUserEdits: Bool = true) {
        self.scope = scope
        self.preservesUserEdits = preservesUserEdits
    }

    /// The clamped [start, end] to re-recognize, or nil if it collapses to an
    /// empty span.
    func resolvedRange(mediaDuration: TimeInterval) -> ClosedRange<TimeInterval>? {
        let duration = max(0, mediaDuration)
        let start: TimeInterval
        let end: TimeInterval
        switch scope {
        case let .range(rangeStart, rangeEnd):
            start = min(max(0, rangeStart), duration)
            end = min(max(start, rangeEnd), duration)
        case let .fromTime(time):
            start = min(max(0, time), duration)
            end = duration
        }
        guard end > start else { return nil }
        return start...end
    }
}

nonisolated struct WhisperRecognitionPartialReRecognitionResult: Equatable, Sendable {
    let finalRows: [WhisperRecognitionDraftRow]
    let removedRowCount: Int
    let insertedRowCount: Int
}

/// Splices freshly-recognized rows into an existing row set for a re-recognized
/// span: rows outside the span are untouched; non-preserved rows overlapping the
/// span are removed and replaced by the fresh rows; preserved (user-edited) rows
/// survive and fresh rows that would collide with them are dropped.
nonisolated enum WhisperRecognitionPartialReRecognitionAssemblyPolicy {
    /// A fresh row overlapping a preserved row by at least this fraction is
    /// treated as a duplicate and dropped, so a preserved edit is not shadowed.
    static let preservedCollisionOverlapRatio = 0.5

    static func assemble(
        existingRows: [WhisperRecognitionDraftRow],
        freshRows: [WhisperRecognitionDraftRow],
        range: ClosedRange<TimeInterval>,
        preservesUserEdits: Bool
    ) -> WhisperRecognitionPartialReRecognitionResult {
        var kept: [WhisperRecognitionDraftRow] = []
        var preservedInRange: [WhisperRecognitionDraftRow] = []
        var removedCount = 0

        for row in existingRows {
            if !overlapsRange(row, range: range) {
                kept.append(row)
                continue
            }
            if preservesUserEdits, row.state == .userEdited {
                kept.append(row)
                preservedInRange.append(row)
            } else {
                removedCount += 1
            }
        }

        var insertedCount = 0
        for candidate in freshRows {
            let text = candidate.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, overlapsRange(candidate, range: range) else { continue }
            let collidesWithPreserved = preservedInRange.contains {
                overlapRatio($0, candidate) >= preservedCollisionOverlapRatio
            }
            guard !collidesWithPreserved else { continue }
            kept.append(candidate)
            insertedCount += 1
        }

        kept.sort(by: rowOrder)
        return WhisperRecognitionPartialReRecognitionResult(
            finalRows: kept,
            removedRowCount: removedCount,
            insertedRowCount: insertedCount
        )
    }

    private static func overlapsRange(
        _ row: WhisperRecognitionDraftRow,
        range: ClosedRange<TimeInterval>
    ) -> Bool {
        min(row.end, range.upperBound) > max(row.start, range.lowerBound)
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
