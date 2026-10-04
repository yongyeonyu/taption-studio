import Foundation
import Testing
@testable import Taption

struct WordCorrectionLearningPolicyTests {
    private func observation(_ id: String, language: String = "en", before: String = "the teh word", after: String = "the the word") -> WordCorrectionLearningObservation {
        .init(before: before, after: after, cueIdentity: id, language: language)
    }

    @Test func oneEditSuggestsButThreeDistinctCuesQualify() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(observation("cue-1"))
        #expect(acc.suggestions(minOccurrences: 1, existingNote: .init(), language: "eng").count == 1)
        #expect(acc.candidates(existingNote: .init(), language: "en").isEmpty)
        acc.record(observation("cue-1")) // re-edit/copy/Undo replay cannot add evidence
        acc.record(observation("cue-2"))
        #expect(acc.candidates(existingNote: .init(), language: "en").isEmpty)
        acc.record(observation("cue-3"))
        #expect(acc.candidates(existingNote: .init(), language: "en").count == 1)
        #expect(acc.candidates(existingNote: .init(), language: "ko").isEmpty)
    }

    @Test func legacyCountCannotRegisterAutomatically() throws {
        let data = Data(#"{"counts":{"teh\u0001the":100}}"#.utf8)
        let acc = try JSONDecoder().decode(CorrectionSuggestionAccumulator.self, from: data)
        #expect(acc.suggestions(existingNote: .init()).count == 1)
        #expect(acc.candidates(existingNote: .init(), language: nil).isEmpty)
    }

    @Test func dismissCurrentPreservesHistoryAndAllowsNextEdit() {
        var acc = CorrectionSuggestionAccumulator()
        for id in ["a", "b", "c"] { acc.record(observation(id)) }
        let candidates = acc.candidates(existingNote: .init(), language: nil)
        let revision = acc.revision
        acc.dismissCurrent(candidates.map(\.rule))
        #expect(acc.revision != revision)
        #expect(acc.suggestions(minOccurrences: 1, existingNote: .init()).isEmpty)
        acc.record(observation("c"))
        #expect(acc.candidates(existingNote: .init(), language: nil).count == 1)
    }

    @Test func dismissCurrentHidesStoredAlternativesWithoutLosingHistory() {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(before: "teh", after: "the")
        acc.record(before: "teh", after: "the")
        acc.record(before: "teh", after: "they")
        acc.record(before: "wrod", after: "word")
        let history = acc.counts
        let visible = acc.suggestions(minOccurrences: 1, existingNote: .init())
        #expect(visible.filter { $0.from == "teh" }.map(\.to) == ["the"])
        acc.dismissCurrent(visible.filter { $0.from == "teh" })
        #expect(acc.suggestions(minOccurrences: 1, existingNote: .init()).map(\.from) == ["wrod"])
        #expect(acc.counts == history)
        acc.record(observation("new-user-edit"))
        #expect(acc.suggestions(minOccurrences: 1, existingNote: .init()).contains { $0.from == "teh" && $0.to == "the" })
        #expect(!acc.suggestions(minOccurrences: 1, existingNote: .init()).contains { $0.to == "they" })
    }

    @Test func dismissAllHidesAlternativesWithinTheSelectedLanguage() throws {
        var acc = CorrectionSuggestionAccumulator()
        acc.record(observation("en-a"))
        acc.record(observation("en-b", after: "the they word"))
        acc.record(observation("fr-a", language: "fr", after: "the une word"))
        let visible = acc.suggestions(minOccurrences: 1, existingNote: .init(), language: "eng")
        #expect(visible.count == 1)
        acc.dismissCurrent(visible)
        #expect(acc.suggestions(minOccurrences: 1, existingNote: .init(), language: "en").isEmpty)
        #expect(acc.suggestions(minOccurrences: 1, existingNote: .init(), language: "fr").map(\.to) == ["une"])
        let restored = try JSONDecoder().decode(CorrectionSuggestionAccumulator.self, from: JSONEncoder().encode(acc))
        #expect(restored.suggestions(minOccurrences: 1, existingNote: .init(), language: "en").isEmpty)
    }

    @Test func wordAlignmentRejectsRewriteInsertDeleteAndKeepsPunctuation() {
        #expect(WordCorrectionLearningPolicy.substitutions(before: "hello world", after: "hello there world").isEmpty)
        #expect(WordCorrectionLearningPolicy.substitutions(before: "a wrong sentence", after: "a better phrase").isEmpty)
        #expect(WordCorrectionLearningPolicy.substitutions(before: "안녕하세오, 여러분!", after: "안녕하세요, 여러분!").first?.from == "안녕하세오")
        #expect(WordCorrectionLearningPolicy.substitutions(before: "we dont go", after: "we don't go").first?.to == "don't")
        #expect(WordCorrectionLearningPolicy.substitutions(before: "the cat", after: "the cat!").isEmpty)
    }

    @Test func onlyOneWordRulesWithoutConflictsOrChainsAreAdmitted() {
        #expect(!WordCorrectionLearningPolicy.isSingleWord("two words"))
        #expect(!WordCorrectionLearningPolicy.isSingleWord(""))
        let rule = WordCorrectionRule(from: "teh", to: "the", scopeLanguage: "eng")
        #expect(WordCorrectionLearningPolicy.canAdd(rule, to: .init()))
        #expect(!WordCorrectionLearningPolicy.canAdd(rule, to: .init(rules: [.init(from: "teh", to: "they", scopeLanguage: "en")])))
        #expect(!WordCorrectionLearningPolicy.canAdd(rule, to: .init(rules: [.init(from: "the", to: "teh")])))
        #expect(!WordCorrectionLearningPolicy.canAdd(.init(from: "the", to: "then"), to: .init(rules: [rule])))
        let legacy = WordCorrectionNote(rules: [.init(from: "foo", to: "bar", match: .contains), rule])
        #expect(WordCorrectionLearningPolicy.wordOnly(legacy).rules == [rule])
        #expect(legacy.rules.count == 2)
        let applied = WordCorrectionEngine.apply([.init(from: "안녕", to: "안녕하세요")], to: "안녕 안녕은 안녕!")
        #expect(applied.text == "안녕하세요 안녕은 안녕하세요!")
        #expect(WordCorrectionEngine.apply([.init(from: "don", to: "do")], to: "don't don").text == "don't do")
    }

    @Test func originalCueIdentitySurvivesProjectCopyAndRerecognition() {
        let a = SubtitleSegment(index: 1, start: 0, end: 1, text: "teh word")
        let b = SubtitleSegment(index: 1, start: 0, end: 1, text: "teh word")
        let first = WordCorrectionRecognitionBaseline.capture([a], mediaIdentity: "source", generationID: UUID(), language: "en")
        let next = WordCorrectionRecognitionBaseline.capture([b], mediaIdentity: "source", generationID: UUID(), language: "eng")
        #expect(first.cues[0].id != next.cues[0].id)
        #expect(first.cues[0].observationID == next.cues[0].observationID)
        #expect(first.cues[0].text == "teh word")
        let other = WordCorrectionRecognitionBaseline.capture([b], mediaIdentity: "different source", generationID: UUID(), language: "en")
        #expect(first.cues[0].observationID != other.cues[0].observationID)
        let shifted = SubtitleSegment(index: 1, start: 0.0333, end: 1.0333, text: "one teh word")
        let rerun = WordCorrectionRecognitionBaseline.capture([shifted], mediaIdentity: "source",
            generationID: UUID(), language: "en", previous: first)
        #expect(rerun.cues[0].observationID == first.cues[0].observationID)
        #expect(rerun.cues[0].text == "one teh word")
    }

    @Test func draftMergePreservesConcurrentRegistrationAndUserDeletion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WordCorrectionNoteStore(directory: root)
        let old = WordCorrectionNote(rules: [.init(from: "teh", to: "the")])
        try store.save(old)
        #expect(try store.register(.init(from: "recieve", to: "receive")))
        let saved = try store.saveChanges(from: old, to: .init(rules: [.init(from: "wrod", to: "word")]))
        #expect(Set(saved.rules.map(\.from)) == ["recieve", "wrod"])
        #expect(!saved.rules.contains { $0.from == "teh" })
    }
}
