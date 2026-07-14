import Testing
@testable import Taption

private struct UppercaseStage: TextEnhancementStage {
    let label = "upper"
    func enhance(_ text: String, language: String?) async -> String { text.uppercased() }
}

struct TextEnhancementPipelineTests {
    @Test func correctionStageAppliesNote() async {
        let note = WordCorrectionNote(rules: [WordCorrectionRule(from: "teh", to: "the", match: .word)])
        let pipeline = TextEnhancementPipeline(stages: [WordCorrectionStage(note: note)])
        let result = await pipeline.run("teh cat", language: nil)
        #expect(result.finalText == "the cat")
        #expect(result.didChange)
        #expect(result.stageOutcomes.map(\.label) == ["correction_note"])
    }

    @Test func stagesRunInOrderAndFeedForward() async {
        let note = WordCorrectionNote(rules: [WordCorrectionRule(from: "teh", to: "the", match: .word)])
        let pipeline = TextEnhancementPipeline(stages: [WordCorrectionStage(note: note), UppercaseStage()])
        let result = await pipeline.run("teh cat", language: nil)
        #expect(result.finalText == "THE CAT")
        #expect(result.stageOutcomes.map(\.changed) == [true, true])
    }

    @Test func disabledFrameworkStagesAreIdentity() async {
        let pipeline = TextEnhancementPipeline(stages: [
            SpellCheckStage(isEnabled: false),
            GrammarRewriteStage(isEnabled: false),
            TranslateStage(targetLanguage: "en", isEnabled: false)
        ])
        let result = await pipeline.run("unchanged text", language: "eng")
        #expect(result.finalText == "unchanged text")
        #expect(!result.didChange)
        #expect(result.stageOutcomes.allSatisfy { !$0.changed })
    }

    @Test func captionHarnessIncludesOnlyEnabledStages() {
        let note = WordCorrectionNote()
        let full = TextEnhancementPipeline.captionHarness(note: note, spellCheck: true, grammarRewrite: true, translateTo: "ja")
        #expect(full.stages.map(\.label) == ["correction_note", "spell_check", "grammar_rewrite", "translate"])
        let minimal = TextEnhancementPipeline.captionHarness(note: note, spellCheck: false, grammarRewrite: false, translateTo: nil)
        #expect(minimal.stages.map(\.label) == ["correction_note"])
    }

    @Test func translationLanguageIdentifiersUseShippedLanguageKeys() {
        #expect(TranslateStage.translationLanguageID("kor") == "ko")
        #expect(TranslateStage.translationLanguageID("ja-JP") == "ja-jp")
        #expect(TranslateStage.translationLanguageID("eng") == "en")
    }
}
