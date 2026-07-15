import Foundation

/// R1 — word-list prompt injection. Turns the user's 단어교정노트
/// (`WordCorrectionNote`) into a WhisperKit initial prompt so the decoder is
/// biased toward the spellings the user keeps correcting (proper nouns, brand
/// names, jargon). The `to` side of each rule is the desired spelling, so that
/// is what we feed the model.
///
/// Pure and deterministic: it produces the prompt *string*; the runtime tokenizes
/// it into `DecodingOptions.promptTokens` (WhisperKit prepends `<|startofprev|>`
/// and trims to its own context budget). We still cap the term count and a
/// per-language character budget here so the prompt stays a focused glossary —
/// an over-long prompt dilutes the bias and wastes context the audio needs.
nonisolated enum WhisperRecognitionVocabularyPromptPolicy {
    /// Upper bound on how many distinct terms enter the prompt. Beyond this the
    /// glossary stops biasing usefully and starts crowding the context window.
    static let defaultMaximumTermCount = 48

    /// Terms shorter than this (after trimming) are dropped — single characters
    /// bias far too broadly to be useful vocabulary hints.
    static let minimumTermLength = 2

    /// Per-language character budget for the joined prompt. CJK scripts pack far
    /// more tokens per character, so they get a tighter character budget to land
    /// near the same token cost as the Latin languages.
    static func characterBudget(forLanguage language: String?) -> Int {
        switch normalizedLanguageKey(language) {
        case "kor", "jpn", "zho", "chi", "yue":
            return 96
        default:
            return 200
        }
    }

    /// The ordered, de-duplicated glossary terms that would enter the prompt.
    /// Ordering follows `applicableRules(forLanguage:)` (exact → word → contains,
    /// then longest first), which naturally front-loads proper-noun-like terms.
    static func terms(
        from note: WordCorrectionNote,
        language: String?,
        maximumTermCount: Int = defaultMaximumTermCount
    ) -> [String] {
        guard maximumTermCount > 0 else { return [] }
        let budget = characterBudget(forLanguage: language)
        var seenKeys: Set<String> = []
        var selected: [String] = []
        var usedCharacters = 0

        for rule in note.applicableRules(forLanguage: language) {
            let term = rule.to.trimmingCharacters(in: .whitespacesAndNewlines)
            guard term.count >= minimumTermLength else { continue }
            let key = term.lowercased()
            guard !seenKeys.contains(key) else { continue }

            // "+ 2" accounts for the ", " joiner between terms.
            let projected = usedCharacters + term.count + (selected.isEmpty ? 0 : 2)
            guard projected <= budget else { continue }

            seenKeys.insert(key)
            selected.append(term)
            usedCharacters = projected
            if selected.count >= maximumTermCount { break }
        }
        return selected
    }

    /// The initial-prompt string, or `nil` when the note contributes no usable
    /// terms (so the runtime can skip setting `promptTokens` entirely).
    static func prompt(
        from note: WordCorrectionNote,
        language: String?,
        maximumTermCount: Int = defaultMaximumTermCount
    ) -> String? {
        let selected = terms(
            from: note,
            language: language,
            maximumTermCount: maximumTermCount
        )
        guard !selected.isEmpty else { return nil }
        return selected.joined(separator: ", ")
    }

    private static func normalizedLanguageKey(_ language: String?) -> String {
        (language ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
    }
}
