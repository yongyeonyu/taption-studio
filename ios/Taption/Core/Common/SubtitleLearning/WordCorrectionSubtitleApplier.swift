import Foundation

/// Applies a `WordCorrectionNote` across a subtitle document. Text-only: gap
/// rows and every timing/frame value are left exactly as they were, so the
/// frame-grid seams and D1 splice contracts are untouched. Pure and
/// deterministic.
public enum WordCorrectionSubtitleApplier {
    public struct Outcome: Equatable, Sendable {
        public let segments: [SubtitleSegment]
        /// IDs of segments whose text changed.
        public let changedSegmentIDs: [UUID]
        /// Total correction occurrences across the document.
        public let totalCorrections: Int
        public var didChange: Bool { !changedSegmentIDs.isEmpty }
    }

    /// Corrects the `text` of every non-gap segment using `note` for `language`.
    public static func apply(
        _ note: WordCorrectionNote,
        to segments: [SubtitleSegment],
        language: String?
    ) -> Outcome {
        let rules = note.applicableRules(forLanguage: language)
        guard !rules.isEmpty else {
            return Outcome(segments: segments, changedSegmentIDs: [], totalCorrections: 0)
        }
        var result = segments
        var changed: [UUID] = []
        var total = 0
        for index in result.indices where !result[index].isGap {
            let segment = result[index]
            let corrected = WordCorrectionEngine.apply(rules, to: segment.text)
            guard corrected.didChange, corrected.text != segment.text else { continue }
            result[index] = segment.updatingText(corrected.text)
            changed.append(segment.id)
            total += corrected.corrections.reduce(0) { $0 + $1.occurrences }
        }
        return Outcome(segments: result, changedSegmentIDs: changed, totalCorrections: total)
    }
}
