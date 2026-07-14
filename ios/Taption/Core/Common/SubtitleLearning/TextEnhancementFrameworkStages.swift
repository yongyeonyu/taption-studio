import Foundation

// Framework-backed enhancement stages. These are the on-device adapter seams
// for the harness; the bodies are Dex device work (each needs an iOS framework
// that cannot be exercised in the device-free analysis lane). Until implemented
// they are IDENTITY stages (pass text through unchanged), so the pipeline is
// safe to ship disabled and each stage lights up independently.

/// Spelling correction — Dex to implement with `UITextChecker`
/// (`rangeOfMisspelledWord` + `guesses`), on-device, free. Language-aware via
/// the BCP-47 tag derived from the ISO-639 scope.
public struct SpellCheckStage: TextEnhancementStage {
    public let label = "spell_check"
    public init() {}
    public func enhance(_ text: String, language: String?) async -> String {
        // TODO(Dex, device): UITextChecker-backed correction. Identity for now.
        text
    }
}

/// Grammar / smart rewrite — Dex to implement with Apple `FoundationModels`
/// (`SystemLanguageModel` / `LanguageModelSession`), iOS 26, capability-gated
/// (A17 Pro / M-series). Must degrade to identity where the model is
/// unavailable so lower-end devices keep working.
public struct GrammarRewriteStage: TextEnhancementStage {
    public let label = "grammar_rewrite"
    public init() {}
    public func enhance(_ text: String, language: String?) async -> String {
        // TODO(Dex, device): FoundationModels rewrite when available; identity otherwise.
        text
    }
}

/// Translation — Dex to wire the Apple `Translation` framework, which is ALREADY
/// integrated in `HelpScreenView` (`TranslationSession`/`translationTask`);
/// extend the same session to caption text. On-device, offline after the
/// language pack downloads, free.
public struct TranslateStage: TextEnhancementStage {
    public let label = "translate"
    /// Target BCP-47 language; nil disables the stage (identity).
    public let targetLanguage: String?
    public init(targetLanguage: String? = nil) {
        self.targetLanguage = targetLanguage
    }
    public func enhance(_ text: String, language: String?) async -> String {
        // TODO(Dex, device): TranslationSession request to targetLanguage. Identity for now.
        text
    }
}

public extension TextEnhancementPipeline {
    /// The default caption harness order: correction note → spell → grammar →
    /// translate. Stages after the note are opt-in; pass only the ones the user
    /// enabled. `translateTo == nil` omits translation.
    static func captionHarness(
        note: WordCorrectionNote,
        spellCheck: Bool,
        grammarRewrite: Bool,
        translateTo: String?
    ) -> TextEnhancementPipeline {
        var stages: [any TextEnhancementStage] = [WordCorrectionStage(note: note)]
        if spellCheck { stages.append(SpellCheckStage()) }
        if grammarRewrite { stages.append(GrammarRewriteStage()) }
        if let translateTo { stages.append(TranslateStage(targetLanguage: translateTo)) }
        return TextEnhancementPipeline(stages: stages)
    }
}
