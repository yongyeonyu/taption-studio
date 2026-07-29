import Foundation

/// A single subtitle-search hit surfaced in the editor search list. Carries the
/// subtitle id (so a tap can select + seek + scroll to it), the 1-based row
/// number the editor shows, a single-line snippet, and a `m:ss` timestamp.
nonisolated struct SubtitleEditorSearchMatch: Identifiable, Equatable, Sendable {
    let id: UUID
    let displayNumber: Int
    let snippet: String
    let timeLabel: String
    let start: TimeInterval
}

/// Pure, `nonisolated` case-insensitive substring search over the editor's
/// subtitle list. O(n) over the rows — the plan's stated ceiling of ~1,000 rows
/// makes an immediate full scan on every keystroke ample. Kept view-free so the
/// matching/formatting is unit-testable without SwiftUI.
nonisolated enum SubtitleEditorSearchPolicy {
    /// Every non-gap, non-blank subtitle whose text contains `query`
    /// (case-insensitively), in document order, tagged with the same 1-based row
    /// number the editor renders and a `m:ss` start timestamp.
    static func matches(
        query: String,
        in subtitles: [SubtitleSegment]
    ) -> [SubtitleEditorSearchMatch] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return [] }

        var results: [SubtitleEditorSearchMatch] = []
        for (offset, segment) in subtitles.enumerated() {
            guard !segment.isGap else { continue }
            let text = segment.text
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            guard text.range(of: trimmedQuery, options: .caseInsensitive) != nil else { continue }
            results.append(
                SubtitleEditorSearchMatch(
                    id: segment.id,
                    displayNumber: offset + 1,
                    snippet: singleLineSnippet(from: text),
                    timeLabel: SubtitleTimeEditing.displayString(
                        for: segment.start,
                        includesCentiseconds: false
                    ),
                    start: segment.start
                )
            )
        }
        return results
    }

    /// Collapses newlines/runs of whitespace into single spaces so a multi-line
    /// subtitle renders as one search-list row.
    static func singleLineSnippet(from text: String) -> String {
        text
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
