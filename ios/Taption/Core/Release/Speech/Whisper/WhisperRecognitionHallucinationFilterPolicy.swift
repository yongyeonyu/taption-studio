import Foundation

nonisolated struct WhisperRecognitionHallucinationFilterResult: Equatable, Sendable {
    let keptRows: [WhisperRecognitionDraftRow]
    let droppedRows: [WhisperRecognitionDraftRow]

    var didDropAny: Bool { !droppedRows.isEmpty }
}

/// R2 — silence-hallucination filter. WhisperKit occasionally emits phantom
/// subtitles over silence (the classic "Thanks for watching." during a long
/// quiet stretch). The VAD speech ranges are the ground truth for where speech
/// actually is, so any recognized row that never overlaps a speech range is a
/// hallucination and is removed.
///
/// Pure and deterministic. Two safeguards keep it from eating real subtitles:
///   • Fail-open — with no VAD evidence at all, nothing is dropped.
///   • User-edited rows are never dropped (the user's word is final).
/// VAD boundaries are imprecise, so each speech range is padded by a small
/// tolerance before the overlap test.
nonisolated enum WhisperRecognitionHallucinationFilterPolicy {
    /// Padding applied to each speech range before testing overlap, absorbing
    /// VAD edge imprecision so a subtitle that starts a beat before detected
    /// speech is not mistaken for a hallucination.
    static let boundaryTolerance: TimeInterval = 0.25

    static func filter(
        rows: [WhisperRecognitionDraftRow],
        vadSpeechRanges: [RecognitionTimeRange],
        boundaryTolerance tolerance: TimeInterval = boundaryTolerance
    ) -> WhisperRecognitionHallucinationFilterResult {
        let ranges = normalizedRanges(vadSpeechRanges)
        // Fail-open: without VAD evidence we cannot distinguish silence from
        // speech, so we keep every row rather than risk deleting real subtitles.
        guard !ranges.isEmpty else {
            return WhisperRecognitionHallucinationFilterResult(keptRows: rows, droppedRows: [])
        }

        let tolerance = max(0, tolerance)
        var kept: [WhisperRecognitionDraftRow] = []
        var dropped: [WhisperRecognitionDraftRow] = []
        for row in rows {
            if row.state == .userEdited || overlapsSpeech(row, ranges: ranges, tolerance: tolerance) {
                kept.append(row)
            } else {
                dropped.append(row)
            }
        }
        return WhisperRecognitionHallucinationFilterResult(keptRows: kept, droppedRows: dropped)
    }

    private static func overlapsSpeech(
        _ row: WhisperRecognitionDraftRow,
        ranges: [RecognitionTimeRange],
        tolerance: TimeInterval
    ) -> Bool {
        for range in ranges {
            let start = range.start - tolerance
            let end = range.end + tolerance
            if row.start >= end { continue }   // row is entirely after this range
            if row.end <= start { break }      // ranges are sorted; no later range can overlap earlier
            if min(row.end, end) > max(row.start, start) { return true }
        }
        return false
    }

    private static func normalizedRanges(_ ranges: [RecognitionTimeRange]) -> [RecognitionTimeRange] {
        let ordered = ranges
            .filter { $0.end > $0.start }
            .sorted { $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start }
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
}
