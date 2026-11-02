import Foundation

// MARK: - Help guide display tokens
//
// Tutorial copy (Language/screens/help_tutorial_core.json) never spells the product name or
// the support address. It carries `{appName}` / `{supportEmail}` and this file
// is the ONLY place the real values live, so a brand or contact change is one
// edit here (the values match the privacy policy copy in help.json).

nonisolated enum HelpGuideTokens {
    static let appNameToken = "{appName}"
    static let supportEmailToken = "{supportEmail}"

    static let appName = "FINALiER"
    static let supportEmail = "builday365@gmail.com"

    /// Token -> display value for the shipping build.
    static let defaults: [String: String] = [
        appNameToken: appName,
        supportEmailToken: supportEmail
    ]
}

nonisolated enum HelpGuideTokenResolver {
    /// Replaces every known token. Unknown `{...}` text is left untouched so a
    /// typo is visible in review instead of silently disappearing.
    static func resolve(
        _ text: String,
        tokens: [String: String] = HelpGuideTokens.defaults
    ) -> String {
        guard text.contains("{") else { return text }
        return tokens.reduce(text) { partial, token in
            partial.replacingOccurrences(of: token.key, with: token.value)
        }
    }

    /// Tokens still present after resolution (empty for a clean string).
    static func unresolvedTokens(
        in text: String,
        tokens: [String: String] = HelpGuideTokens.defaults
    ) -> [String] {
        var remaining = resolve(text, tokens: tokens)
        var found: [String] = []
        while let open = remaining.firstIndex(of: "{"),
              let close = remaining[open...].firstIndex(of: "}") {
            found.append(String(remaining[open...close]))
            remaining = String(remaining[remaining.index(after: close)...])
        }
        return found
    }
}
