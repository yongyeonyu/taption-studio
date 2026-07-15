import Foundation

/// R5 — low-confidence highlight. The recognizer attaches a confidence to each
/// recognized row (derived from WhisperKit's per-segment avgLogprob + no-speech
/// probability). Rows whose confidence is low are worth a second look, so the
/// editor greys/dots them for focused review.
///
/// The recognizer only produces per-*segment* confidence (word timestamps are
/// off), so the highlight is per row, not per word. This policy is the pure
/// decision layer; the editor consults it through a display-only set of ids and
/// never persists confidence onto the subtitle model (so undo/serialization are
/// untouched).
nonisolated enum SubtitleConfidenceHighlightPolicy {
    /// Confidence at or below this marks a recognized row for review. Matches the
    /// selective-STT2 recheck threshold so "flagged for review" and "eligible for
    /// a second pass" mean the same thing.
    static let lowConfidenceThreshold = 0.64

    /// nil confidence (manual, imported, or user-edited rows) never highlights —
    /// only genuinely low-confidence recognition does.
    static func isLowConfidence(_ confidence: Double?) -> Bool {
        guard let confidence else { return false }
        return confidence <= lowConfidenceThreshold
    }

    /// Ids of the rows that should carry the low-confidence highlight, for the
    /// editor's display-only side channel.
    static func lowConfidenceRowIDs(_ rows: [WhisperRecognitionDraftRow]) -> Set<UUID> {
        Set(rows.filter { isLowConfidence($0.confidence) }.map(\.id))
    }

    /// Folds one applied snapshot's rows into an existing id set: ids present in
    /// this snapshot are added when low-confidence and removed otherwise, so the
    /// set converges to the currently-shown low-confidence rows without dropping
    /// ids from rows outside this snapshot.
    static func updating(
        _ existing: Set<UUID>,
        withRows rows: [WhisperRecognitionDraftRow]
    ) -> Set<UUID> {
        var updated = existing
        for row in rows {
            if isLowConfidence(row.confidence) {
                updated.insert(row.id)
            } else {
                updated.remove(row.id)
            }
        }
        return updated
    }
}
