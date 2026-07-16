import Foundation
import Testing
@testable import Taption

struct PronunciationDictionaryStoreTests {
    private func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("pron-store-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func loadReturnsEmptyWhenMissing() {
        let store = PronunciationDictionaryStore(directory: tempDirectory())
        #expect(store.load().rules.isEmpty)
    }

    @Test func saveThenLoadRoundTrips() throws {
        let store = PronunciationDictionaryStore(directory: tempDirectory())
        let dict = PronunciationDictionary(rules: [
            PronunciationRule(term: "Taption", ipa: "ˈtæpʃən")
        ])
        try store.save(dict)
        #expect(store.load().rules.map(\.contentKey) == dict.rules.map(\.contentKey))
        #expect(store.load().rules.first?.ipa == "ˈtæpʃən")
    }

    @Test func importMergingKeepsLocalOnCollision() throws {
        let dir = tempDirectory()
        let store = PronunciationDictionaryStore(directory: dir)
        try store.save(PronunciationDictionary(rules: [PronunciationRule(term: "Nginx", respelling: "engine ex")]))
        let incoming = PronunciationDictionary(source: "owner", rules: [
            PronunciationRule(term: "Nginx", respelling: "en gin ex"),
            PronunciationRule(term: "SQL", respelling: "sequel")
        ])
        let merged = try store.importMerging(from: try incoming.exportedJSON())
        #expect(merged.rules.count == 2)
        #expect(merged.rules.first(where: { $0.term == "Nginx" })?.respelling == "engine ex")
    }

    @Test func loadFailsOpenOnCorruptFile() throws {
        let dir = tempDirectory()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: dir.appendingPathComponent(PronunciationDictionaryStore.fileName))
        #expect(PronunciationDictionaryStore(directory: dir).load().rules.isEmpty)
    }

    @Test func importRejectsUnsupportedSchema() throws {
        let json = #"{"schemaVersion":"taption.pronunciation_dictionary.v999","dictionaryVersion":"1.0.0","source":"x","rules":[]}"#
        #expect(throws: PronunciationDictionaryError.self) {
            try PronunciationDictionary.imported(from: Data(json.utf8))
        }
    }
}

struct PronunciationApplierTests {
    @Test func ipaRuleLeavesTextAndRecordsSpan() {
        let dict = PronunciationDictionary(rules: [PronunciationRule(term: "Taption", ipa: "ˈtæpʃən")])
        let result = PronunciationApplier.apply(dict, to: "Try Taption today", language: nil)
        #expect(result.text == "Try Taption today") // display text untouched
        #expect(result.ipaSpans.count == 1)
        #expect(result.ipaSpans[0].ipa == "ˈtæpʃən")
        // Span points at "Taption" (offset 4, length 7).
        let ns = NSString(string: result.text)
        #expect(ns.substring(with: NSRange(location: result.ipaSpans[0].location, length: result.ipaSpans[0].length)) == "Taption")
    }

    @Test func respellingRuleSubstitutesSpokenText() {
        let dict = PronunciationDictionary(rules: [PronunciationRule(term: "SQL", respelling: "sequel")])
        let result = PronunciationApplier.apply(dict, to: "Learn SQL now", language: nil)
        #expect(result.text == "Learn sequel now")
        #expect(result.ipaSpans.isEmpty)
        #expect(result.appliedTermCount == 1)
    }

    @Test func wholeWordMatchDoesNotFireInsideAnotherWord() {
        let dict = PronunciationDictionary(rules: [PronunciationRule(term: "cat", respelling: "kat", match: .word)])
        let result = PronunciationApplier.apply(dict, to: "the category cat", language: nil)
        #expect(result.text == "the category kat") // "category" untouched
        #expect(result.appliedTermCount == 1)
    }

    @Test func emptyDictionaryIsNoOp() {
        let result = PronunciationApplier.apply(PronunciationDictionary(), to: "hello", language: nil)
        #expect(!result.didChange)
        #expect(result.text == "hello")
    }

    @Test func languageScopeFiltersRules() {
        let dict = PronunciationDictionary(rules: [
            PronunciationRule(term: "Taption", ipa: "x", scopeLanguage: "kor")
        ])
        #expect(!PronunciationApplier.apply(dict, to: "Taption", language: "eng").didChange)
        #expect(PronunciationApplier.apply(dict, to: "Taption", language: "kor").didChange)
    }
}
