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

/// CMP-001 search options. The default (both off) is the original behavior:
/// case-insensitive substring search.
nonisolated struct SubtitleEditorSearchOptions: Equatable, Sendable {
    var isCaseSensitive = false
    /// A hit counts only when no Unicode letter or digit touches either side
    /// (an apostrophe or hyphen between letters also continues the word). This
    /// is the same rule Correction Notes use for whole-word rules, so a Hangul
    /// stem followed directly by a particle ("학교에서" for "학교") is not a
    /// whole-word hit, while "학교 에서" and "학교," are.
    var isWholeWord = false

    static let standard = SubtitleEditorSearchOptions()
}

/// One cue's text change, expressed against the exact text the plan was built
/// from. Applying it is rejected for that cue when the cue's text is no longer
/// `beforeText` (the cue was edited meanwhile), so a stale plan can never
/// overwrite a newer edit. Used by Find and Replace and by text clean-up.
nonisolated struct SubtitleBulkTextEdit: Identifiable, Equatable, Sendable {
    /// Subtitle segment id. Timing, speaker and ordering are never part of an
    /// edit.
    let id: UUID
    let beforeText: String
    let afterText: String
}

/// Immutable result of planning a replacement. Entries are in document order
/// and contain only cues whose text would actually change.
nonisolated struct SubtitleTextReplacementPlan: Equatable, Sendable {
    nonisolated struct Entry: Identifiable, Equatable, Sendable {
        let id: UUID
        let displayNumber: Int
        let beforeText: String
        let afterText: String
        let occurrenceCount: Int

        var edit: SubtitleBulkTextEdit {
            SubtitleBulkTextEdit(id: id, beforeText: beforeText, afterText: afterText)
        }
    }

    let entries: [Entry]

    var edits: [SubtitleBulkTextEdit] { entries.map(\.edit) }
    var occurrenceCount: Int { entries.reduce(0) { $0 + $1.occurrenceCount } }
}

nonisolated enum SubtitleTextReplacementRejection: Error, Equatable, Sendable {
    /// The query is empty or whitespace only.
    case emptyQuery
    /// No cue contains the query under the chosen options.
    case noMatches
    /// Cues match but replacing would leave every one of them unchanged.
    case noChange
}

/// Pure, `nonisolated` substring search over the editor's
/// subtitle list. O(n) over the rows — the plan's stated ceiling of ~1,000 rows
/// makes an immediate full scan on every keystroke ample. Kept view-free so the
/// matching/formatting is unit-testable without SwiftUI.
nonisolated enum SubtitleEditorSearchPolicy {
    /// Every non-gap, non-blank subtitle whose text contains `query` (by default
    /// case-insensitively; see `SubtitleEditorSearchOptions`), in document order, tagged with the same 1-based row
    /// number the editor renders and a `m:ss` start timestamp.
    static func matches(
        query: String,
        options: SubtitleEditorSearchOptions = .standard,
        in subtitles: [SubtitleSegment]
    ) -> [SubtitleEditorSearchMatch] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return [] }

        var results: [SubtitleEditorSearchMatch] = []
        for (offset, segment) in subtitles.enumerated() {
            guard !segment.isGap else { continue }
            let text = segment.text
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            guard containsMatch(of: trimmedQuery, in: text, options: options) else { continue }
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

    // MARK: - CMP-001 Find and Replace

    /// Builds the immutable replacement plan for `query` -> `replacement`.
    ///
    /// - The query is trimmed exactly like `matches`; the replacement is used
    ///   verbatim (it may be empty to delete, or contain spaces).
    /// - Gap rows and blank rows are never planned.
    /// - Matches are non-overlapping and left to right inside each cue; the
    ///   replacement is never searched again, so `a` -> `aa` is one pass.
    /// - `onlyCueIDs` limits the plan to those cues ("Replace" on one result
    ///   row); `nil` plans every matching cue ("Replace All").
    static func replacementPlan(
        query: String,
        replacement: String,
        options: SubtitleEditorSearchOptions = .standard,
        in subtitles: [SubtitleSegment],
        onlyCueIDs: Set<UUID>? = nil
    ) -> Result<SubtitleTextReplacementPlan, SubtitleTextReplacementRejection> {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return .failure(.emptyQuery) }

        var entries: [SubtitleTextReplacementPlan.Entry] = []
        var sawMatch = false
        for (offset, segment) in subtitles.enumerated() {
            guard !segment.isGap else { continue }
            if let onlyCueIDs, !onlyCueIDs.contains(segment.id) { continue }
            let text = segment.text
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let hits = ranges(of: trimmedQuery, in: text, options: options)
            guard !hits.isEmpty else { continue }
            sawMatch = true
            let replaced = replacing(hits, in: text, with: replacement)
            guard replaced != text else { continue }
            entries.append(
                SubtitleTextReplacementPlan.Entry(
                    id: segment.id,
                    displayNumber: offset + 1,
                    beforeText: text,
                    afterText: replaced,
                    occurrenceCount: hits.count
                )
            )
        }
        guard !entries.isEmpty else { return .failure(sawMatch ? .noChange : .noMatches) }
        return .success(SubtitleTextReplacementPlan(entries: entries))
    }

    /// Non-overlapping, left-to-right match ranges of `query` in `text`.
    /// Foundation's non-literal search is canonical-equivalence aware, so a
    /// precomposed Hangul syllable matches its decomposed jamo form (and the
    /// other way round) and a query never matches half of a composed character.
    static func ranges(
        of query: String,
        in text: String,
        options: SubtitleEditorSearchOptions
    ) -> [Range<String.Index>] {
        guard !query.isEmpty else { return [] }
        let compareOptions: String.CompareOptions = options.isCaseSensitive ? [] : [.caseInsensitive]
        var result: [Range<String.Index>] = []
        var searchStart = text.startIndex
        while searchStart < text.endIndex,
              let range = text.range(
                of: query,
                options: compareOptions,
                range: searchStart..<text.endIndex
              ) {
            if options.isWholeWord && isFlankedByWordCharacter(range, in: text) {
                searchStart = text.index(after: range.lowerBound)
            } else {
                result.append(range)
                searchStart = range.upperBound
            }
        }
        return result
    }

    static func containsMatch(
        of query: String,
        in text: String,
        options: SubtitleEditorSearchOptions
    ) -> Bool {
        if !options.isWholeWord {
            return text.range(
                of: query,
                options: options.isCaseSensitive ? [] : [.caseInsensitive]
            ) != nil
        }
        return !ranges(of: query, in: text, options: options).isEmpty
    }

    private static func replacing(
        _ hits: [Range<String.Index>],
        in text: String,
        with replacement: String
    ) -> String {
        var result = ""
        var cursor = text.startIndex
        for hit in hits {
            result += text[cursor..<hit.lowerBound]
            result += replacement
            cursor = hit.upperBound
        }
        result += text[cursor...]
        return result
    }

    private static func isFlankedByWordCharacter(
        _ range: Range<String.Index>,
        in text: String
    ) -> Bool {
        if range.lowerBound > text.startIndex {
            let index = text.index(before: range.lowerBound)
            if isWordCharacter(text[index]) { return true }
            if isWordConnector(text[index]), index > text.startIndex,
               isWordCharacter(text[text.index(before: index)]) { return true }
        }
        if range.upperBound < text.endIndex {
            let after = text[range.upperBound]
            if isWordCharacter(after) { return true }
            let next = text.index(after: range.upperBound)
            if isWordConnector(after), next < text.endIndex,
               isWordCharacter(text[next]) { return true }
        }
        return false
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        !character.unicodeScalars.isEmpty && character.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || CharacterSet.nonBaseCharacters.contains($0)
        }
    }

    private static func isWordConnector(_ character: Character) -> Bool {
        character == "'" || character == "’" || character == "-"
    }
}
