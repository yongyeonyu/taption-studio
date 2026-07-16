import Foundation

/// Applies a `Glossary` across a translated subtitle document as a translation-stage
/// post-processing pass (Q6): every governed term is normalized to its canonical
/// translation so terminology is consistent across all subtitles. Text-only — gap
/// rows and every timing/frame value are left exactly as they were, so the
/// frame-grid seams and D1 splice contracts are untouched. Pure and deterministic;
/// the replacement itself is delegated to the shared `WordCorrectionEngine`, so
/// glossary and pronunciation-dictionary normalization behave identically.
nonisolated enum GlossarySubtitleApplier {
    struct Outcome: Equatable, Sendable {
        let segments: [SubtitleSegment]
        /// IDs of segments whose text changed.
        let changedSegmentIDs: [UUID]
        /// Total normalized occurrences across the document.
        let totalReplacements: Int
        var didChange: Bool { !changedSegmentIDs.isEmpty }
    }

    /// Normalizes the `text` of every non-gap segment using `glossary` for the
    /// `language` of the (translated) track.
    static func apply(
        _ glossary: Glossary,
        to segments: [SubtitleSegment],
        language: String?
    ) -> Outcome {
        let rules = glossary.correctionRules(forLanguage: language)
        guard !rules.isEmpty else {
            return Outcome(segments: segments, changedSegmentIDs: [], totalReplacements: 0)
        }
        var result = segments
        var changed: [UUID] = []
        var total = 0
        for index in result.indices where !result[index].isGap {
            let segment = result[index]
            let normalized = WordCorrectionEngine.apply(rules, to: segment.text)
            guard normalized.didChange, normalized.text != segment.text else { continue }
            result[index] = segment.updatingText(normalized.text)
            changed.append(segment.id)
            total += normalized.corrections.reduce(0) { $0 + $1.occurrences }
        }
        return Outcome(segments: result, changedSegmentIDs: changed, totalReplacements: total)
    }
}
