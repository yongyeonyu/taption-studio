import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionVocabularyPromptPolicyTests {
    private func note(_ rules: [WordCorrectionRule]) -> WordCorrectionNote {
        WordCorrectionNote(rules: rules)
    }

    @Test func buildsGlossaryFromCorrectedSpellings() {
        let n = note([
            WordCorrectionRule(from: "kenobi", to: "Kenobi", match: .word),
            WordCorrectionRule(from: "taption", to: "Taption", match: .word),
        ])
        let prompt = WhisperRecognitionVocabularyPromptPolicy.prompt(from: n, language: "eng")
        #expect(prompt != nil)
        // The `to` (desired) spelling is what biases the decoder.
        #expect(prompt?.contains("Kenobi") == true)
        #expect(prompt?.contains("Taption") == true)
        #expect(prompt?.contains(", ") == true)
    }

    @Test func emptyNoteYieldsNilPrompt() {
        #expect(WhisperRecognitionVocabularyPromptPolicy.prompt(from: note([]), language: "eng") == nil)
    }

    @Test func respectsLanguageScope() {
        let n = note([
            WordCorrectionRule(from: "seoul", to: "서울", match: .word, scopeLanguage: "kor"),
            WordCorrectionRule(from: "paris", to: "Paris", match: .word, scopeLanguage: "eng"),
            WordCorrectionRule(from: "acme", to: "ACME", match: .word, scopeLanguage: nil),
        ])
        let korTerms = WhisperRecognitionVocabularyPromptPolicy.terms(from: n, language: "kor")
        #expect(korTerms.contains("서울"))
        #expect(!korTerms.contains("Paris"))
        // nil-scoped rules apply to every language.
        #expect(korTerms.contains("ACME"))

        let engTerms = WhisperRecognitionVocabularyPromptPolicy.terms(from: n, language: "eng")
        #expect(engTerms.contains("Paris"))
        #expect(!engTerms.contains("서울"))
        #expect(engTerms.contains("ACME"))
    }

    @Test func deduplicatesCaseInsensitively() {
        let n = note([
            WordCorrectionRule(from: "a", to: "Widget", match: .word),
            WordCorrectionRule(from: "b", to: "widget", match: .contains),
        ])
        let terms = WhisperRecognitionVocabularyPromptPolicy.terms(from: n, language: "eng")
        #expect(terms.count == 1)
    }

    @Test func dropsSingleCharacterTerms() {
        let n = note([
            WordCorrectionRule(from: "x", to: "Q", match: .word),
            WordCorrectionRule(from: "y", to: "Zeta", match: .word),
        ])
        let terms = WhisperRecognitionVocabularyPromptPolicy.terms(from: n, language: "eng")
        #expect(terms == ["Zeta"])
    }

    @Test func excludesDisabledRules() {
        let n = note([
            WordCorrectionRule(from: "a", to: "Enabled", match: .word, enabled: true),
            WordCorrectionRule(from: "b", to: "Disabled", match: .word, enabled: false),
        ])
        let terms = WhisperRecognitionVocabularyPromptPolicy.terms(from: n, language: "eng")
        #expect(terms == ["Enabled"])
    }

    @Test func honorsMaximumTermCount() {
        let rules = (0..<10).map {
            WordCorrectionRule(from: "from\($0)", to: "Term\($0)", match: .word)
        }
        let terms = WhisperRecognitionVocabularyPromptPolicy.terms(
            from: note(rules),
            language: "eng",
            maximumTermCount: 3
        )
        #expect(terms.count == 3)
    }

    @Test func cjkBudgetIsTighterThanLatin() {
        #expect(
            WhisperRecognitionVocabularyPromptPolicy.characterBudget(forLanguage: "kor")
                < WhisperRecognitionVocabularyPromptPolicy.characterBudget(forLanguage: "eng")
        )
    }

    @Test func characterBudgetTruncatesLongGlossary() {
        // Each term is 20 chars; a 200-char budget admits far fewer than 48.
        let rules = (0..<48).map {
            WordCorrectionRule(from: "f\($0)", to: String(repeating: "N", count: 20) + "\($0)", match: .word)
        }
        let terms = WhisperRecognitionVocabularyPromptPolicy.terms(from: note(rules), language: "eng")
        let joined = terms.joined(separator: ", ")
        #expect(joined.count <= WhisperRecognitionVocabularyPromptPolicy.characterBudget(forLanguage: "eng"))
        #expect(terms.count < 48)
    }
}
