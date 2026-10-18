import Foundation
import UIKit
import Translation
#if canImport(FoundationModels)
import FoundationModels
#endif

// Framework-backed enhancement stages. Each adapter is text-only, opt-in, and
// degrades to identity when its device framework or language capability is not
// available.

/// Spelling correction backed by `UITextChecker`
/// (`rangeOfMisspelledWord` + `guesses`), on-device, free. Language-aware via
/// the BCP-47 tag derived from the ISO-639 scope.
public nonisolated struct SpellCheckStage: TextEnhancementStage {
    public let label = "spell_check"
    public let isEnabled: Bool

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public func enhance(_ text: String, language: String?) async -> String {
        guard isEnabled,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return text
        }
        return await MainActor.run {
            guard let checkerLanguage = Self.checkerLanguage(for: language) else {
                return text
            }
            let checker = UITextChecker()
            let mutable = NSMutableString(string: text)
            var cursor = 0
            while cursor < mutable.length {
                let searchRange = NSRange(location: cursor, length: mutable.length - cursor)
                let misspelled = checker.rangeOfMisspelledWord(
                    in: mutable as String,
                    range: searchRange,
                    startingAt: cursor,
                    wrap: false,
                    language: checkerLanguage
                )
                guard misspelled.location != NSNotFound else { break }
                guard let replacement = checker.guesses(
                    forWordRange: misspelled,
                    in: mutable as String,
                    language: checkerLanguage
                )?.first,
                !replacement.isEmpty else {
                    cursor = NSMaxRange(misspelled)
                    continue
                }
                mutable.replaceCharacters(in: misspelled, with: replacement)
                cursor = misspelled.location + (replacement as NSString).length
            }
            return mutable as String
        }
    }

    /// Warning-only spell scan. Unlike `enhance`, this never replaces text.
    /// The editor combines it with Whisper low confidence before presenting a
    /// finding, which avoids warning on user-authored names and imported text.
    public static func suspectedWords(
        in text: String,
        language: String?
    ) async -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        return await MainActor.run {
            guard let checkerLanguage = checkerLanguage(for: language) else {
                return []
            }
            let checker = UITextChecker()
            let source = text as NSString
            var cursor = 0
            var words: [String] = []
            var seen: Set<String> = []
            while cursor < source.length {
                let range = checker.rangeOfMisspelledWord(
                    in: text,
                    range: NSRange(location: cursor, length: source.length - cursor),
                    startingAt: cursor,
                    wrap: false,
                    language: checkerLanguage
                )
                guard range.location != NSNotFound else { break }
                let word = source.substring(with: range)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !word.isEmpty, seen.insert(word.lowercased()).inserted {
                    words.append(word)
                }
                cursor = max(cursor + 1, NSMaxRange(range))
            }
            return words
        }
    }

    /// Owner (build 38) 맞춤법: the same warning-only scan for a whole batch of
    /// captions, on one hop to the main actor.
    ///
    /// `UITextChecker` is documented as main-thread only, and the previous
    /// per-row `MainActor.run` was affordable only because it ran on the
    /// handful of low-confidence rows. Spell-checking every row of a
    /// 1000-caption project through that shape would have been 1000 actor hops;
    /// batching keeps the measured cost (0.03 ms/row on the reference
    /// simulator) as one short slice per batch, and the caller yields between
    /// batches so a long document never blocks input.
    public static func suspectedWords(
        inBatch texts: [String],
        language: String?
    ) async -> [[String]] {
        guard !texts.isEmpty else { return [] }
        return await MainActor.run {
            guard let checkerLanguage = checkerLanguage(for: language) else {
                return Array(repeating: [], count: texts.count)
            }
            let checker = UITextChecker()
            return texts.map { text in
                misspelledWords(in: text, checker: checker, language: checkerLanguage)
            }
        }
    }

    /// True when the OS actually ships a spell-check dictionary for `language`,
    /// read from `UITextChecker.availableLanguages` on the current OS (Korean is
    /// absent up to iOS 26 and present from iOS 27; never hard-coded here).
    public static func hasDictionary(for language: String?) async -> Bool {
        await MainActor.run { checkerLanguage(for: language) != nil }
    }

    @MainActor
    static func guesses(
        forWordRange range: NSRange,
        in text: String,
        language: String?
    ) -> [String] {
        guard let checkerLanguage = checkerLanguage(for: language) else {
            return []
        }
        return UITextChecker().guesses(
            forWordRange: range,
            in: text,
            language: checkerLanguage
        ) ?? []
    }

    @MainActor
    private static func misspelledWords(
        in text: String,
        checker: UITextChecker,
        language: String
    ) -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let source = text as NSString
        var cursor = 0
        var words: [String] = []
        var seen: Set<String> = []
        while cursor < source.length {
            let range = checker.rangeOfMisspelledWord(
                in: text,
                range: NSRange(location: cursor, length: source.length - cursor),
                startingAt: cursor,
                wrap: false,
                language: language
            )
            guard range.location != NSNotFound else { break }
            let word = source.substring(with: range)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !word.isEmpty, seen.insert(word.lowercased()).inserted {
                words.append(word)
            }
            cursor = max(cursor + 1, NSMaxRange(range))
        }
        return words
    }

    static func availabilityDescription(for language: String?) async -> String {
        let resolvedLanguage = await MainActor.run {
            Self.checkerLanguage(for: language)
        }
        guard let resolvedLanguage else { return "unsupported_language" }
        return "available:\(resolvedLanguage)"
    }

    @MainActor
    private static func checkerLanguage(for language: String?) -> String? {
        let normalized = (language ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let base = normalized.split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        let candidate: String
        switch base {
        case "kor": candidate = "ko-KR"
        case "jpn": candidate = "ja-JP"
        case "eng": candidate = "en-US"
        case "zho", "chi": candidate = "zh-Hans"
        case "spa": candidate = "es-ES"
        case "fra", "fre": candidate = "fr-FR"
        case "deu", "ger": candidate = "de-DE"
        case "por": candidate = "pt-PT"
        case "hin": candidate = "hi-IN"
        default: candidate = normalized
        }
        guard !candidate.isEmpty else { return nil }
        let available = UITextChecker.availableLanguages
        if available.contains(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
            return candidate
        }
        let candidateBase = candidate.split(separator: "-", maxSplits: 1).first.map(String.init) ?? candidate
        return available.first(where: {
            $0.replacingOccurrences(of: "_", with: "-")
                .split(separator: "-", maxSplits: 1).first.map(String.init)?
                .caseInsensitiveCompare(candidateBase) == .orderedSame
        })
    }
}

/// Grammar / smart rewrite backed by Apple `FoundationModels`
/// (`SystemLanguageModel` / `LanguageModelSession`), iOS 26, capability-gated
/// (A17 Pro / M-series). Must degrade to identity where the model is
/// unavailable so lower-end devices keep working.
public nonisolated struct GrammarRewriteStage: TextEnhancementStage {
    public let label = "grammar_rewrite"
    public let isEnabled: Bool

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public func enhance(_ text: String, language: String?) async -> String {
        guard isEnabled, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return text
        }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.availability == .available else { return text }
            let session = LanguageModelSession(
                model: model,
                instructions: "Correct grammar in subtitle text. Preserve meaning, names, punctuation intent, and line breaks. Return only the corrected subtitle text."
            )
            do {
                let response = try await session.respond(
                    to: "Language: \(language ?? "unknown")\nSubtitle:\n\(text)"
                )
                let rewritten = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !rewritten.isEmpty,
                      rewritten.count <= max(text.count * 4, text.count + 80) else {
                    return text
                }
                return rewritten
            } catch {
                return text
            }
        }
        #endif
        return text
    }

    static func availabilityDescription() -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return String(describing: SystemLanguageModel.default.availability)
        }
        #endif
        return "unavailable_os_or_framework"
    }
}

/// Advisory recognition review backed by Foundation Models. It runs only from
/// explicit full-review seams (Auto Caption completion, Save, or manual scan)
/// and only for Whisper low-confidence rows. Unavailable devices and errors
/// return nil, leaving the deterministic warnings untouched.
public nonisolated enum SemanticSubtitleReviewStage {
    public static func review(
        text: String,
        language: String?
    ) async -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.availability == .available else { return nil }
            let session = LanguageModelSession(
                model: model,
                instructions: """
                Review one subtitle only for a likely speech-recognition error, such as an impossible word, broken phrase, or obvious context-free transcription artifact. Do not rewrite style. Return exactly OK when no strong issue exists. Otherwise return one concise reason without quoting the full subtitle.
                """
            )
            do {
                let response = try await session.respond(
                    to: "Language: \(language ?? "unknown")\nSubtitle:\n\(trimmed)"
                )
                let result = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !result.isEmpty,
                      result.caseInsensitiveCompare("OK") != .orderedSame,
                      result.count <= 160 else {
                    return nil
                }
                return result
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}

/// Translation backed by the same Apple `Translation` framework used by Help.
/// Direct installed-language sessions are used off the interaction path;
/// unavailable packs fail open to the original text.
public nonisolated struct TranslateStage: TextEnhancementStage, @unchecked Sendable {
    public let label = "translate"
    /// Target BCP-47 language; nil disables the stage (identity).
    public let targetLanguage: String?
    public let isEnabled: Bool
    private let sessionTranslator: ((String) async -> String?)?

    public init(targetLanguage: String? = nil, isEnabled: Bool = true) {
        self.targetLanguage = targetLanguage
        self.isEnabled = isEnabled
        self.sessionTranslator = nil
    }

    /// iOS 18+ view-owned translation session supplied by `.translationTask`.
    /// The session stays scoped to the task that Apple creates for the view.
    @available(iOS 18.0, *)
    init(targetLanguage: String, session: TranslationSession) {
        self.targetLanguage = targetLanguage
        self.isEnabled = true
        self.sessionTranslator = { text in
            try? await session.translate(text).targetText
        }
    }

    public func enhance(_ text: String, language: String?) async -> String {
        guard isEnabled,
              let targetLanguage,
              !targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return text
        }
        if let sessionTranslator {
            let translated = await sessionTranslator(text)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let translated, !translated.isEmpty else { return text }
            return translated
        }
        if #available(iOS 26.0, *) {
            let source = Locale.Language(identifier: Self.translationLanguageID(language))
            let target = Locale.Language(identifier: Self.translationLanguageID(targetLanguage))
            guard source != target else { return text }
            let session = TranslationSession(installedSource: source, target: target)
            guard await session.isReady else { return text }
            do {
                let response = try await session.translate(text)
                let translated = response.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
                return translated.isEmpty ? text : translated
            } catch {
                return text
            }
        }
        return text
    }

    static func availabilityDescription(
        sourceLanguage: String?,
        targetLanguage: String?
    ) async -> String {
        guard let targetLanguage,
              !targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "target_language_missing"
        }
        if #available(iOS 26.0, *) {
            let sourceID = translationLanguageID(sourceLanguage)
            let targetID = translationLanguageID(targetLanguage)
            guard !sourceID.isEmpty else { return "source_language_missing" }
            guard sourceID != targetID else { return "source_matches_target" }
            let session = TranslationSession(
                installedSource: Locale.Language(identifier: sourceID),
                target: Locale.Language(identifier: targetID)
            )
            return await session.isReady ? "installed_ready" : "language_pack_unavailable"
        }
        if #available(iOS 18.0, *) {
            return "requires_view_translation_session"
        }
        return "unavailable_os"
    }

    static func translationLanguageID(_ language: String?) -> String {
        let normalized = (language ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let base = normalized.split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        switch base {
        case "kor": return "ko"
        case "jpn": return "ja"
        case "eng": return "en"
        case "zho", "chi": return "zh-Hans"
        case "spa": return "es"
        case "fra", "fre": return "fr"
        case "deu", "ger": return "de"
        case "por": return "pt"
        case "hin": return "hi"
        default: return normalized
        }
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
