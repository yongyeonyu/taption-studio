import Foundation

enum SubtitleLineDisplayPolicy {
    nonisolated static func normalizedText(for segment: SubtitleSegment) -> String {
        segment.text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    nonisolated static func normalizedText(for text: String) -> String {
        text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    nonisolated static func displayLines(for segment: SubtitleSegment, maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount) -> [String] {
        let normalized = normalizedText(for: segment)
        return SubtitleMultilineTextPolicy.displayLines(for: normalized, maxLines: maxLines)
    }

    nonisolated static func displayLines(for text: String, maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount) -> [String] {
        let normalized = normalizedText(for: text)
        return SubtitleMultilineTextPolicy.displayLines(for: normalized, maxLines: maxLines)
    }

    nonisolated static func activeSubtitleText(for segment: SubtitleSegment) -> String {
        return normalizedText(for: segment)
    }
}
