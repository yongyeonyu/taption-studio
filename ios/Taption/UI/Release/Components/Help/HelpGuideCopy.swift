import SwiftUI

/// Resolves guide copy (`Language/screens/help_guide.json`) for the viewer.
///
/// Missing keys return `nil` instead of the key text, so a page for a step whose
/// copy is not authored yet simply omits that block. `{appName}` and
/// `{supportEmail}` are resolved here, at display time.
struct HelpGuideCopy {
    let localization: AppUILocalization

    func text(_ key: String) -> String? {
        let value = localization.text(key: key, source: "")
        guard !value.isEmpty, value != key else { return nil }
        return HelpGuideTokenResolver.resolve(value)
    }

    /// Text for a key, replacing `{name}` placeholders; `nil` when the key has no copy.
    func text(_ key: String, replacements: [String: String]) -> String? {
        guard let template = text(key) else { return nil }
        return HelpGuideTokenResolver.resolve(template, tokens: replacements)
    }

    var localize: HelpGuideLocalize {
        { key in text(key) }
    }

    /// Paragraphs of a multi-paragraph body (authored with "\n" between them).
    func paragraphs(_ key: String) -> [String] {
        (text(key) ?? "")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
