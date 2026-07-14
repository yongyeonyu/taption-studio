import Testing
@testable import Taption

struct CorrectionSuggestionAccumulatorTests {
    @Test func repeatedSubstitutionBecomesSuggestion() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(before: "call John now", after: "call Jon now")
        acc.record(before: "hey John there", after: "hey Jon there")
        let suggestions = acc.suggestions(minOccurrences: 2, existingNote: WordCorrectionNote(), language: "eng")
        #expect(suggestions.count == 1)
        #expect(suggestions[0].from == "John")
        #expect(suggestions[0].to == "Jon")
        #expect(suggestions[0].scopeLanguage == "eng")
    }

    @Test func singleOccurrenceIsNotSuggestedYet() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(before: "the cat", after: "the dog")
        #expect(acc.suggestions(minOccurrences: 2, existingNote: WordCorrectionNote()).isEmpty)
    }

    @Test func alreadyInNoteIsNotResuggested() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(before: "John", after: "Jon")
        acc.record(before: "John", after: "Jon")
        let note = WordCorrectionNote(rules: [WordCorrectionRule(from: "John", to: "Jon", match: .word)])
        #expect(acc.suggestions(minOccurrences: 2, existingNote: note).isEmpty)
    }

    @Test func insertDeleteEditsAreIgnored() {
        var acc = CorrectionSuggestionAccumulator()
        // Length-changing edits (added a word) are too noisy to learn.
        acc.record(before: "hello world", after: "hello there world")
        acc.record(before: "hello world", after: "hello there world")
        #expect(acc.counts.isEmpty)
    }

    @Test func punctuationIsTrimmedFromLearnedTerms() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(before: "meet Kenobi,", after: "meet Kenobe,")
        acc.record(before: "hi Kenobi!", after: "hi Kenobe!")
        let s = acc.suggestions(minOccurrences: 2, existingNote: WordCorrectionNote())
        #expect(s.first?.from == "Kenobi")
        #expect(s.first?.to == "Kenobe")
    }

    @Test func dismissRemovesFromFutureSuggestions() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(before: "John", after: "Jon")
        acc.record(before: "John", after: "Jon")
        acc.dismiss(from: "John", to: "Jon")
        acc.record(before: "John", after: "Jon")
        acc.record(before: "John", after: "Jon")
        #expect(acc.suggestions(minOccurrences: 2, existingNote: WordCorrectionNote()).isEmpty)
    }

    @Test func legacyPayloadDecodesWithEmptyDismissalSet() throws {
        let data = Data(#"{"counts":{"John\u0001Jon":2}}"#.utf8)
        let acc = try JSONDecoder().decode(CorrectionSuggestionAccumulator.self, from: data)
        #expect(acc.dismissedKeys.isEmpty)
        #expect(acc.suggestions(minOccurrences: 2, existingNote: WordCorrectionNote()).count == 1)
    }

    @Test func observationKeysRemainBounded() {
        var acc = CorrectionSuggestionAccumulator()
        for index in 0..<(CorrectionSuggestionAccumulator.maximumObservationKeys + 32) {
            acc.record(before: "before\(index)", after: "after\(index)")
        }
        #expect(acc.counts.count == CorrectionSuggestionAccumulator.maximumObservationKeys)
    }

    @Test func suggestionsRankByFrequency() {
        var acc = CorrectionSuggestionAccumulator()
        for _ in 0..<3 { acc.record(before: "a teh b", after: "a the b") }
        for _ in 0..<2 { acc.record(before: "x dont y", after: "x don't y") }
        let s = acc.suggestions(minOccurrences: 2, existingNote: WordCorrectionNote())
        #expect(s.map(\.from) == ["teh", "dont"])
    }
}
