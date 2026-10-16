import Foundation

// MARK: - Key cap layout
//
// `KeyboardShortcutCatalog` declares each shortcut's keys as display strings
// such as "⌃+← / ⌘+←" or "Esc+← / Esc+→". The guide draws one cap per key,
// so this parser only SPLITS those catalog strings; it never invents or
// rewrites a key label.

nonisolated enum HelpGuideKeyCapParser {
    static let alternativeSeparator = " / "

    /// One catalog key string -> alternatives, each a left-to-right list of caps.
    /// "⌃+← / ⌘+←" -> [["⌃", "←"], ["⌘", "←"]]
    static func alternatives(from keyString: String) -> [[String]] {
        keyString
            .components(separatedBy: alternativeSeparator)
            .map(caps(fromChord:))
            .filter { !$0.isEmpty }
    }

    static func caps(fromChord chord: String) -> [String] {
        let trimmed = chord.trimmingCharacters(in: .whitespaces)
        guard trimmed != "+" else { return ["+"] }
        return trimmed
            .split(separator: "+", omittingEmptySubsequences: true)
            .map(String.init)
    }

    /// Spoken form used for VoiceOver: the catalog's own display string.
    static func spokenText(for keys: [String]) -> String {
        keys.joined(separator: ", ")
    }
}
