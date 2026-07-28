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

    static func normalizedLanguageKey(_ language: String?) -> String {
        (language ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
    }
}

/// Previous-text conditioning for the aggregated decode path.
///
/// Whisper is trained to read a `<|startofprev|>` block as "the transcript so
/// far". WhisperKit exposes it through the same `DecodingOptions.promptTokens`
/// slot the R1 glossary already uses, so the two have to share one budget —
/// this policy owns that split and the safety rules around reusing recognized
/// text as model input.
///
/// Fail-closed by design. A prompt built from a hallucinated or low-confidence
/// tail actively teaches the next window to repeat it, so context is only taken
/// from rows that
///   • survived the R2 silence-hallucination filter (they overlap real VAD
///     speech),
///   • are not below the low-confidence highlight threshold, and
///   • are not a degenerate repetition loop.
/// When any of those fail the policy returns `nil` and the decoder simply runs
/// with the glossary alone, exactly as it does today.
nonisolated enum WhisperRecognitionPromptContextPolicy {
    /// WhisperKit trims `promptTokens` with
    /// `Array(promptTokens.suffix((Constants.maxTokenContext / 2) - 1))`
    /// (`TextDecoder.prefillDecoderInputs`, WhisperKit 1.0.0), and
    /// `Constants.maxTokenContext == 448 / 2`. Staying at or below that budget
    /// here means nothing we build is silently truncated by the framework.
    static let maximumPromptTokenCount = (448 / 2) / 2 - 1

    /// Share of the prompt budget the previous-text context may take. The R1
    /// glossary is an explicit user instruction and keeps priority, so context
    /// is fitted into what the glossary leaves, capped at this fraction.
    static let maximumContextTokenFraction = 0.6

    /// Per-language character budget for the carried tail, mirroring the
    /// glossary budget's reasoning: CJK packs far more tokens per character.
    ///
    /// Both ISO-639-1 and ISO-639-2 keys are recognized. The runtime derives the
    /// language from the resolved locale identifier (`ko-KR` → `ko`), while the
    /// correction-note side of R1 uses three-letter codes.
    static func contextCharacterBudget(forLanguage language: String?) -> Int {
        switch WhisperRecognitionVocabularyPromptPolicy.normalizedLanguageKey(language) {
        case "ko", "kor", "ja", "jpn", "zh", "zho", "chi", "yue":
            return 110
        default:
            return 240
        }
    }

    /// The trailing transcript to carry into the next decode window, or `nil`
    /// when nothing safe is available.
    ///
    /// - Parameters:
    ///   - rows: rows recognized so far (any order).
    ///   - through: only rows ending at or before this media time are eligible,
    ///     so the tail never contains text the next window will decode itself.
    ///   - vadSpeechRanges: R2 evidence. Empty means "no evidence", and the R2
    ///     filter is fail-open there, so this policy requires the rows to pass
    ///     the confidence gate alone rather than inventing speech evidence.
    static func contextText(
        rows: [WhisperRecognitionDraftRow],
        through: TimeInterval,
        language: String?,
        vadSpeechRanges: [RecognitionTimeRange],
        lowConfidenceThreshold: Double = SubtitleConfidenceHighlightPolicy.lowConfidenceThreshold
    ) -> String? {
        let eligible = rows
            .filter { $0.end <= through }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
            }
        guard !eligible.isEmpty else { return nil }

        // R2 — drop anything the silence-hallucination filter would remove.
        let speechBacked = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: eligible,
            vadSpeechRanges: vadSpeechRanges
        ).keptRows

        let confident = speechBacked.filter { row in
            guard let confidence = row.confidence else { return true }
            return confidence > lowConfidenceThreshold
        }
        guard !confident.isEmpty else { return nil }

        let budget = contextCharacterBudget(forLanguage: language)
        var pieces: [String] = []
        var used = 0
        for row in confident.reversed() {
            let text = row.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let projected = used + text.count + (pieces.isEmpty ? 0 : 1)
            guard projected <= budget else { break }
            pieces.append(text)
            used = projected
        }
        guard !pieces.isEmpty else { return nil }

        let tail = pieces.reversed().joined(separator: " ")
        guard !isDegenerateRepetition(tail) else { return nil }
        return tail
    }

    /// A tail that repeats itself is the classic Whisper loop. Feeding it back
    /// as a prompt is how a single loop becomes a permanent one, so it is
    /// rejected outright.
    static func isDegenerateRepetition(_ text: String) -> Bool {
        let tokens = text
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .map(String.init)
        guard tokens.count >= 4 else { return false }
        let distinct = Set(tokens.map { $0.lowercased() })
        return Double(distinct.count) / Double(tokens.count) <= 0.34
    }

    /// Merges the carried context with the R1 glossary inside one token budget.
    ///
    /// Ordering is load-bearing: WhisperKit keeps the *suffix* when it trims, so
    /// the glossary is placed last and survives any truncation. The context is
    /// then trimmed from its front (oldest words first), which is also the right
    /// end to lose.
    static func combinedPromptTokens(
        contextTokens: [Int],
        vocabularyTokens: [Int],
        maximumTokenCount: Int = maximumPromptTokenCount
    ) -> [Int] {
        let budget = max(0, maximumTokenCount)
        guard budget > 0 else { return [] }
        let vocabulary = Array(vocabularyTokens.suffix(budget))
        let remaining = budget - vocabulary.count
        guard remaining > 0, !contextTokens.isEmpty else { return vocabulary }
        let contextBudget = min(
            remaining,
            max(0, Int((Double(budget) * maximumContextTokenFraction).rounded(.down)))
        )
        guard contextBudget > 0 else { return vocabulary }
        return Array(contextTokens.suffix(contextBudget)) + vocabulary
    }
}
