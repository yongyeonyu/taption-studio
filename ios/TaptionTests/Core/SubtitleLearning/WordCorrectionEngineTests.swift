import Testing
@testable import Taption

/// 단어교정노트 (word correction note) engine — P1 unit coverage. Pure text
/// transforms; timing is never touched.
struct WordCorrectionEngineTests {
    private func rule(
        _ from: String,
        _ to: String,
        _ match: WordCorrectionRule.Match = .word,
        caseSensitive: Bool = false,
        scope: String? = nil
    ) -> WordCorrectionRule {
        WordCorrectionRule(from: from, to: to, match: match, caseSensitive: caseSensitive, scopeLanguage: scope)
    }

    @Test func wordMatchReplacesWholeWordsOnly() {
        let note = WordCorrectionNote(rules: [rule("cat", "dog", .word)])
        let result = WordCorrectionEngine.apply(note, to: "a cat and a category", language: nil)
        #expect(result.text == "a dog and a category")
        #expect(result.corrections == [.init(from: "cat", to: "dog", match: .word, occurrences: 1)])
    }

    @Test func wordMatchHandlesHangulRuns() {
        // "고요" as a standalone word replaces; inside "고요한" it does not.
        let note = WordCorrectionNote(rules: [rule("고요", "조용", .word)])
        #expect(WordCorrectionEngine.apply(note, to: "밤이 고요 하다", language: nil).text == "밤이 조용 하다")
        #expect(WordCorrectionEngine.apply(note, to: "고요한 밤", language: nil).text == "고요한 밤")
    }

    @Test func containsMatchReplacesEverywhere() {
        let note = WordCorrectionNote(rules: [rule("AI", "A.I.", .contains, caseSensitive: true)])
        let result = WordCorrectionEngine.apply(note, to: "AI and AIML", language: nil)
        #expect(result.text == "A.I. and A.I.ML")
        #expect(result.corrections.first?.occurrences == 2)
    }

    @Test func exactMatchReplacesWholeCaptionPreservingPadding() {
        let note = WordCorrectionNote(rules: [rule("um", "", .exact)])
        #expect(WordCorrectionEngine.apply(note, to: "  um  ", language: nil).text == "    ")
        #expect(WordCorrectionEngine.apply(note, to: "um yeah", language: nil).text == "um yeah")
    }

    @Test func caseSensitivityIsRespected() {
        let ci = WordCorrectionNote(rules: [rule("iphone", "iPhone", .word, caseSensitive: false)])
        #expect(WordCorrectionEngine.apply(ci, to: "my IPHONE", language: nil).text == "my iPhone")
        let cs = WordCorrectionNote(rules: [rule("iphone", "iPhone", .word, caseSensitive: true)])
        #expect(WordCorrectionEngine.apply(cs, to: "my IPHONE", language: nil).text == "my IPHONE")
    }

    @Test func languageScopeFiltersRules() {
        let note = WordCorrectionNote(rules: [
            rule("teh", "the", .word, scope: "eng"),
            rule("dus", "does", .word, scope: "kor")
        ])
        let eng = WordCorrectionEngine.apply(note, to: "teh dus", language: "eng")
        #expect(eng.text == "the dus")
        let none = WordCorrectionEngine.apply(note, to: "teh dus", language: nil)
        // A scoped rule requires a matching language; nil text-language excludes both.
        #expect(none.text == "teh dus")
    }

    @Test func specificityOrderingPreventsShadowing() {
        // A broad `contains` and a longer `word` on overlapping text: the more
        // specific/longer rule runs first so it is not shadowed.
        let note = WordCorrectionNote(rules: [
            rule("New York", "NYC", .word),
            rule("New", "Nue", .contains)
        ])
        let result = WordCorrectionEngine.apply(note, to: "New York is New", language: nil)
        #expect(result.text == "NYC is Nue")
    }

    @Test func noMatchIsANoOp() {
        let note = WordCorrectionNote(rules: [rule("zzz", "!", .word)])
        let result = WordCorrectionEngine.apply(note, to: "nothing here", language: nil)
        #expect(result.text == "nothing here")
        #expect(!result.didChange)
    }

    @Test func disabledRuleDoesNotApply() {
        var r = rule("cat", "dog", .word)
        r.enabled = false
        let note = WordCorrectionNote(rules: [r])
        #expect(WordCorrectionEngine.apply(note, to: "cat", language: nil).text == "cat")
    }

    @Test func exportImportRoundTripsContent() throws {
        let note = WordCorrectionNote(
            noteVersion: "2.1.0",
            language: "kor",
            source: "owner",
            rules: [rule("teh", "the", .word), rule("AI", "A.I.", .contains, caseSensitive: true, scope: "eng")]
        )
        let data = try note.exportedJSON()
        let restored = try WordCorrectionNote.imported(from: data)
        #expect(restored.noteVersion == "2.1.0")
        #expect(restored.language == "kor")
        #expect(restored.rules.map(\.contentKey) == note.rules.map(\.contentKey))
    }

    @Test func importRejectsUnknownSchema() {
        let bad = Data(#"{"schemaVersion":"taption.word_correction_note.v9","noteVersion":"1","source":"x","rules":[]}"#.utf8)
        #expect(throws: WordCorrectionNoteError.self) {
            _ = try WordCorrectionNote.imported(from: bad)
        }
    }

    @Test func mergeKeepsLocalRuleOnContentCollision() {
        let local = WordCorrectionNote(source: "user", rules: [rule("teh", "the", .word)])
        let incoming = WordCorrectionNote(source: "owner", rules: [
            rule("teh", "THE", .word),          // same contentKey -> local kept
            rule("dus", "does", .word)          // new -> added
        ])
        let merged = local.merging(incoming)
        #expect(merged.rules.count == 2)
        #expect(merged.rules.first(where: { $0.from == "teh" })?.to == "the")
        #expect(merged.rules.contains(where: { $0.from == "dus" }))
    }
}
