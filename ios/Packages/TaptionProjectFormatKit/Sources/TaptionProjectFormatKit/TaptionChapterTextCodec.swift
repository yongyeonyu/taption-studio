import Foundation

/// Shared chapter text formatting for navigation and exported descriptions.
/// Marker selection, ordering and the export's zero origin belong to callers.
public nonisolated enum TaptionChapterTextCodec {
    public static let defaultTitlePrefix = "Chapter"
    public static let maximumTitleLength = 100

    /// Whole seconds as `m:ss` or `h:mm:ss`; invalid times resolve to zero.
    public static func timestamp(forSeconds seconds: TimeInterval) -> String {
        let totalSeconds = seconds.isFinite && seconds > 0
            ? (Int(exactly: seconds.rounded(.towardZero)) ?? Int.max)
            : 0
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let secondsWithinMinute = totalSeconds % 60
        let tail = String(format: "%02d", secondsWithinMinute)
        if hours > 0 {
            return "\(hours):\(String(format: "%02d", minutes)):\(tail)"
        }
        return "\(minutes):\(tail)"
    }

    /// Flatten lines without truncating the memo remainder used by navigation.
    public static func singleLineText(_ label: String) -> String {
        label
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public static func chapterTitle(
        _ label: String,
        index: Int,
        titlePrefix: String = defaultTitlePrefix
    ) -> String {
        let singleLine = singleLineText(label)
        guard !singleLine.isEmpty else {
            let prefix = titlePrefix.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedPrefix = prefix.isEmpty ? defaultTitlePrefix : prefix
            return "\(resolvedPrefix) \(index + 1)"
        }
        return String(singleLine.prefix(maximumTitleLength))
    }
}
