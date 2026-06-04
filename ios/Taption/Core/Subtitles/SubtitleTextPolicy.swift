import Foundation

enum SubtitleTextPolicy {
    nonisolated static func normalizeImportedText(_ value: String) -> String {
        let cleaned = stripWhisperControlTokens(value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
        )

        let lines = cleaned
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { collapsedInlineWhitespace(String($0)) }
            .filter { !$0.isEmpty }

        return lines
            .flatMap(splitInlineSpeakerLines)
            .joined(separator: "\n")
    }

    private nonisolated static func stripWhisperControlTokens(_ value: String) -> String {
        let pattern = #"<\|[^|>\n\r]{1,80}\|>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return value }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        return regex.stringByReplacingMatches(in: value, options: [], range: range, withTemplate: " ")
    }

    private nonisolated static func collapsedInlineWhitespace(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: CharacterSet(charactersIn: " \t"))
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private nonisolated static func splitInlineSpeakerLines(_ line: String) -> [String] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("- ") else { return [trimmed] }

        let parts = trimmed
            .components(separatedBy: " - ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard parts.count >= 2 else { return [trimmed] }
        return parts.map { part in
            part.hasPrefix("-") ? part : "- \(part)"
        }
    }
}
