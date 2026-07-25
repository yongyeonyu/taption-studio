import Foundation

/// Owner escalation ("모델명이 {값1} 이런 식으로 이상하게 나온다"): the automatic
/// app-UI translation path sends catalog English source text — including literal
/// `{value1}`-style template placeholders — to Apple on-device translation.
/// The translator localizes the placeholder token itself (`{value1}` → `{값1}`),
/// the runtime template replacement in `AppLanguageCatalog.localizedText` then
/// finds no `{value1}` to substitute, and the raw `{값1}` leaks to the UI (and
/// is cached per catalog signature, so it persists).
///
/// This guard protects placeholders across translation:
/// 1. `mask(_:)` swaps every `{token}` for an untranslatable indexed sentinel
///    before the text is sent to the translator.
/// 2. `restore(translated:source:)` swaps the sentinels back to the original
///    tokens and validates the result. Any mismatch (sentinel dropped or
///    duplicated by the translator, stray brace tokens that do not match the
///    source) returns `nil` so the caller falls back to the English source and
///    does NOT cache a polluted translation.
///
/// Pure string transforms only — no I/O, fully unit-testable.
nonisolated enum AppLanguageTranslationPlaceholderGuard {
    /// Same token grammar as `AppLanguageCatalog.containsTemplatePlaceholder`.
    private static let placeholderPattern = #"\{[A-Za-z][A-Za-z0-9_]*\}"#

    /// Mathematical white brackets: not letters, not translated, and never used
    /// by authored catalog text.
    static func sentinel(for index: Int) -> String {
        "\u{27E6}\(index)\u{27E7}"
    }

    /// `{token}` occurrences in order of appearance (duplicates preserved).
    static func placeholderTokens(in text: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: placeholderPattern) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return expression.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }

    /// Replaces the i-th placeholder occurrence with `sentinel(for: i)`.
    /// Text without placeholders passes through unchanged.
    static func maskedSourceText(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: placeholderPattern) else {
            return source
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        let matches = expression.matches(in: source, range: range)
        guard !matches.isEmpty else { return source }

        var masked = ""
        var cursor = source.startIndex
        for (index, match) in matches.enumerated() {
            guard let tokenRange = Range(match.range, in: source) else { continue }
            masked += source[cursor..<tokenRange.lowerBound]
            masked += sentinel(for: index)
            cursor = tokenRange.upperBound
        }
        masked += source[cursor...]
        return masked
    }

    /// Maps a translation of `maskedSourceText(source)` back to a safe catalog
    /// value, or `nil` when the translator damaged the protected tokens.
    static func restoredTranslation(
        _ translated: String,
        source: String
    ) -> String? {
        let tokens = placeholderTokens(in: source)

        var restored = translated
        for (index, token) in tokens.enumerated() {
            let sentinel = sentinel(for: index)
            guard restored.contains(sentinel) else {
                // Translator dropped or rewrote the sentinel — unsafe.
                return nil
            }
            restored = restored.replacingOccurrences(of: sentinel, with: token)
        }

        // Any surviving sentinel bracket means an index we did not expect
        // (duplicated / renumbered by the translator) — unsafe.
        guard !restored.contains("\u{27E6}"), !restored.contains("\u{27E7}") else {
            return nil
        }

        // The restored text must carry exactly the source's placeholder
        // multiset. A translated brace token (e.g. `{값1}`) or a duplicated
        // placeholder would break runtime template substitution.
        guard placeholderTokens(in: restored).sorted() == tokens.sorted() else {
            return nil
        }
        return restored
    }
}
