import Foundation

// CMP-002 — previewed, user-invoked text hygiene.
//
// A small, text-only rule set that proposes (never applies) cleaner caption
// text. It has no model, no network and no timing logic: it cannot change a
// cue's frames, id, speaker or line count. Timing and line-break fixes belong
// to a different item (CMP-016) and are deliberately out of scope here.

/// The text-hygiene rules. Raw values are stable diagnostic identifiers.
nonisolated enum SubtitleTextHygieneRule: String, CaseIterable, Identifiable, Sendable {
    /// Two or more spaces/tabs in a row inside a line become one space.
    case collapseRepeatedSpaces
    /// Spaces/tabs at the start and end of every line are removed. A caption
    /// that is only whitespace becomes empty. Lines are never removed.
    case trimLineEnds
    /// `…` and four or more periods become `...`.
    case ellipsisAsThreePeriods
    /// A single `.` or `,` at the end of a line is removed (Korean subtitle
    /// style). `...`/`…` endings, bare punctuation lines and abbreviations
    /// such as `U.S.` are left alone.
    case trailingPeriodOrComma

    var id: String { rawValue }

    /// Whitespace rules involve no copy or style judgement and ship ON.
    /// The two punctuation rules encode a house style (which ellipsis form,
    /// whether a closing period is wanted) that needs owner copy review, so
    /// they ship OFF until the owner decides.
    var isEnabledByDefault: Bool {
        switch self {
        case .collapseRepeatedSpaces, .trimLineEnds: return true
        case .ellipsisAsThreePeriods, .trailingPeriodOrComma: return false
        }
    }

    var requiresOwnerStyleReview: Bool { !isEnabledByDefault }

    static var defaultEnabled: Set<SubtitleTextHygieneRule> {
        Set(allCases.filter(\.isEnabledByDefault))
    }

    /// Order the rules run in. Punctuation first so that the whitespace it
    /// exposes (`hello .` -> `hello `) is cleaned by the whitespace rules.
    fileprivate static let applicationOrder: [SubtitleTextHygieneRule] = [
        .ellipsisAsThreePeriods,
        .trailingPeriodOrComma,
        .collapseRepeatedSpaces,
        .trimLineEnds
    ]
}

/// One proposed text fix for one cue, shown in the preview before anything
/// is applied.
nonisolated struct SubtitleTextHygieneProposal: Identifiable, Equatable, Sendable {
    /// Subtitle segment id.
    let id: UUID
    /// 1-based row number the editor shows.
    let displayNumber: Int
    /// `m:ss` start time, the same label the search list uses.
    let timeLabel: String
    let beforeText: String
    let afterText: String
    /// Rules that contributed to this change, in display order.
    let rules: [SubtitleTextHygieneRule]

    var edit: SubtitleBulkTextEdit {
        SubtitleBulkTextEdit(id: id, beforeText: beforeText, afterText: afterText)
    }
}

nonisolated enum SubtitleTextHygienePolicy {
    /// Proposals for every non-gap cue the enabled `rules` would change, in
    /// document order. Running the policy on already-fixed text proposes
    /// nothing.
    static func propose(
        in subtitles: [SubtitleSegment],
        rules: Set<SubtitleTextHygieneRule>
    ) -> [SubtitleTextHygieneProposal] {
        guard !rules.isEmpty else { return [] }
        var proposals: [SubtitleTextHygieneProposal] = []
        for (offset, segment) in subtitles.enumerated() where !segment.isGap {
            let fix = fixed(segment.text, rules: rules)
            guard fix.text != segment.text else { continue }
            proposals.append(
                SubtitleTextHygieneProposal(
                    id: segment.id,
                    displayNumber: offset + 1,
                    timeLabel: SubtitleTimeEditing.displayString(
                        for: segment.start,
                        includesCentiseconds: false
                    ),
                    beforeText: segment.text,
                    afterText: fix.text,
                    rules: SubtitleTextHygieneRule.allCases.filter { fix.rules.contains($0) }
                )
            )
        }
        return proposals
    }

    /// The fixed text and the rules that changed it. The pipeline repeats until
    /// stable (a removed trailing period can expose a trailing comma), which
    /// makes the result idempotent by construction.
    static func fixed(
        _ text: String,
        rules: Set<SubtitleTextHygieneRule>
    ) -> (text: String, rules: Set<SubtitleTextHygieneRule>) {
        guard !rules.isEmpty else { return (text, []) }
        var current = text
        var applied: Set<SubtitleTextHygieneRule> = []
        for _ in 0..<6 {
            let pass = singlePass(current, rules: rules)
            guard pass.text != current else { break }
            current = pass.text
            applied.formUnion(pass.rules)
        }
        return (current, applied)
    }

    /// Preview helper: makes otherwise invisible whitespace differences
    /// visible. Spaces/tabs that start or end a line, or sit in a run of two or
    /// more, are shown as `·`. Display only; never written back.
    static func visibleWhitespace(_ text: String) -> String {
        let (lines, separators) = splitLines(text)
        var out = ""
        for (index, line) in lines.enumerated() {
            let characters = Array(line)
            var position = 0
            while position < characters.count {
                let character = characters[position]
                guard isBlank(character) else {
                    out.append(character)
                    position += 1
                    continue
                }
                var end = position
                while end < characters.count, isBlank(characters[end]) { end += 1 }
                let isVisible = end - position >= 2 || position == 0 || end == characters.count
                let glyph: Character = isVisible ? "·" : " "
                for _ in position..<end { out.append(glyph) }
                position = end
            }
            if index < separators.count { out.append(separators[index]) }
        }
        return out
    }

    // MARK: - Pipeline

    private static func singlePass(
        _ text: String,
        rules: Set<SubtitleTextHygieneRule>
    ) -> (text: String, rules: Set<SubtitleTextHygieneRule>) {
        // Text art is spaced on purpose; no hygiene rule applies to it.
        if FeaturePhoneArtPolicy.isArt(text) { return (text, []) }
        let split = splitLines(text)
        var lines = split.lines
        let separators = split.separators
        var applied: Set<SubtitleTextHygieneRule> = []
        for rule in SubtitleTextHygieneRule.applicationOrder where rules.contains(rule) {
            let next: [String]
            switch rule {
            case .collapseRepeatedSpaces: next = lines.map(collapseRepeatedSpaces)
            case .trimLineEnds: next = lines.map(trimLineEnds)
            case .ellipsisAsThreePeriods:
                // A bundled kaomoji keeps its own `…` (`KAO1125A01`).
                next = lines.map {
                    KaomojiTextProtection.mapOutsideKaomoji($0, transform: ellipsisAsThreePeriods)
                }
            case .trailingPeriodOrComma: next = lines.map(removeTrailingPeriodOrComma)
            }
            if next != lines {
                applied.insert(rule)
                lines = next
            }
        }
        var joined = ""
        for (index, line) in lines.enumerated() {
            joined += line
            if index < separators.count { joined.append(separators[index]) }
        }
        return (joined, applied)
    }

    /// Splits on `\n`, `\r\n` and `\r`, remembering each separator so the cue
    /// is rejoined with its original line breaks and the same line count.
    private static func splitLines(_ text: String) -> (lines: [String], separators: [Character]) {
        var lines: [String] = []
        var separators: [Character] = []
        var current = ""
        for character in text {
            if character == "\n" || character == "\r\n" || character == "\r" {
                lines.append(current)
                separators.append(character)
                current = ""
            } else {
                current.append(character)
            }
        }
        lines.append(current)
        return (lines, separators)
    }

    private static func isBlank(_ character: Character) -> Bool {
        character == " " || character == "\t"
    }

    // MARK: - Rules (one line in, one line out)

    private static func collapseRepeatedSpaces(_ line: String) -> String {
        var out = ""
        var run: [Character] = []
        func flush() {
            if run.count > 1 {
                out.append(" ")
            } else {
                out.append(contentsOf: run)
            }
            run.removeAll()
        }
        for character in line {
            if isBlank(character) {
                run.append(character)
            } else {
                flush()
                out.append(character)
            }
        }
        flush()
        return out
    }

    private static func trimLineEnds(_ line: String) -> String {
        var slice = Substring(line)
        while let first = slice.first, isBlank(first) { slice.removeFirst() }
        while let last = slice.last, isBlank(last) { slice.removeLast() }
        return String(slice)
    }

    private static func ellipsisAsThreePeriods(_ line: String) -> String {
        let expanded = line.replacingOccurrences(of: "…", with: "...")
        var out = ""
        var periods = 0
        func flush() {
            out.append(String(repeating: ".", count: periods >= 4 ? 3 : periods))
            periods = 0
        }
        for character in expanded {
            if character == "." {
                periods += 1
            } else {
                flush()
                out.append(character)
            }
        }
        flush()
        return out
    }

    private static func removeTrailingPeriodOrComma(_ line: String) -> String {
        var end = line.endIndex
        while end > line.startIndex, isBlank(line[line.index(before: end)]) {
            end = line.index(before: end)
        }
        guard end > line.startIndex else { return line }
        let lastIndex = line.index(before: end)
        let last = line[lastIndex]
        guard last == "." || last == "," else { return line }
        let head = line[..<lastIndex]
        // Never leave a line empty, and never touch an ellipsis ("..").
        guard !head.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
        if last == "." {
            if head.last == "." { return line }
            // Abbreviations with inner periods ("U.S.", "a.m.").
            if let lastWord = head.split(whereSeparator: { $0 == " " || $0 == "\t" }).last,
               lastWord.contains(".") {
                return line
            }
        }
        return String(head) + String(line[end...])
    }
}
