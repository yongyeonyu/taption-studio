import Foundation

/// Applies a `WordCorrectionNote`'s rules to subtitle text. Pure and
/// deterministic (Foundation only) so it is fully unit-testable and safe to run
/// off the interaction path. Operates on `text` only — never on timing — so the
/// frame-grid seams are untouched.
public nonisolated enum WordCorrectionEngine {
    public nonisolated struct AppliedCorrection: Equatable, Sendable {
        public let from: String
        public let to: String
        public let match: WordCorrectionRule.Match
        public let occurrences: Int
    }

    public nonisolated struct Result: Equatable, Sendable {
        public let text: String
        public let corrections: [AppliedCorrection]
        public var didChange: Bool { !corrections.isEmpty }
    }

    /// Applies every enabled rule whose scope matches `language` to `text`, in
    /// specificity order. Each rule replaces its non-overlapping matches once,
    /// left to right; later rules see the already-corrected text.
    public static func apply(
        _ note: WordCorrectionNote,
        to text: String,
        language: String?
    ) -> Result {
        apply(note.applicableRules(forLanguage: language), to: text)
    }

    /// Applies pre-filtered, pre-ordered `rules` to `text`.
    public static func apply(_ rules: [WordCorrectionRule], to text: String) -> Result {
        var current = text
        var applied: [AppliedCorrection] = []
        for rule in rules {
            let (replaced, count) = applyRule(rule, to: current)
            if count > 0 {
                current = replaced
                applied.append(
                    AppliedCorrection(
                        from: rule.from,
                        to: rule.to,
                        match: rule.match,
                        occurrences: count
                    )
                )
            }
        }
        return Result(text: current, corrections: applied)
    }

    // MARK: - Per-rule application

    private static func applyRule(
        _ rule: WordCorrectionRule,
        to text: String
    ) -> (text: String, occurrences: Int) {
        guard !rule.from.isEmpty else { return (text, 0) }
        switch rule.match {
        case .exact:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if equal(trimmed, rule.from, caseSensitive: rule.caseSensitive) {
                return (text.replacingFirstAndPreservingOuterWhitespace(trimmed, with: rule.to), 1)
            }
            return (text, 0)
        case .contains:
            return replaceOccurrences(of: rule.from, with: rule.to, in: text,
                                      caseSensitive: rule.caseSensitive, wholeWord: false)
        case .word:
            return replaceOccurrences(of: rule.from, with: rule.to, in: text,
                                      caseSensitive: rule.caseSensitive, wholeWord: true)
        }
    }

    private static func equal(_ a: String, _ b: String, caseSensitive: Bool) -> Bool {
        caseSensitive ? a == b : a.caseInsensitiveCompare(b) == .orderedSame
    }

    /// Non-overlapping left-to-right replacement. When `wholeWord`, a match only
    /// counts when it is not flanked by a Unicode letter or digit on either side
    /// (works for space-delimited words and Hangul syllable runs alike).
    private static func replaceOccurrences(
        of needle: String,
        with replacement: String,
        in haystack: String,
        caseSensitive: Bool,
        wholeWord: Bool
    ) -> (text: String, occurrences: Int) {
        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var result = ""
        var occurrences = 0
        var searchStart = haystack.startIndex
        while searchStart < haystack.endIndex,
              let range = haystack.range(
                of: needle,
                options: options,
                range: searchStart..<haystack.endIndex
              ) {
            let flankedByWordChar = wholeWord && isFlankedByWordCharacter(range, in: haystack)
            if flankedByWordChar {
                // Not a whole-word match: keep one scalar and continue past it so
                // we do not loop forever on the same position.
                result += haystack[searchStart..<haystack.index(after: range.lowerBound)]
                searchStart = haystack.index(after: range.lowerBound)
            } else {
                result += haystack[searchStart..<range.lowerBound]
                result += replacement
                occurrences += 1
                searchStart = range.upperBound
            }
        }
        result += haystack[searchStart..<haystack.endIndex]
        return occurrences > 0 ? (result, occurrences) : (haystack, 0)
    }

    private static func isFlankedByWordCharacter(
        _ range: Range<String.Index>,
        in text: String
    ) -> Bool {
        if range.lowerBound > text.startIndex {
            let index = text.index(before: range.lowerBound)
            let before = text[index]
            if isWordCharacter(before) { return true }
            if isWordConnector(before), index > text.startIndex,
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
        character.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || CharacterSet.nonBaseCharacters.contains($0)
        }
            && !character.unicodeScalars.isEmpty
    }

    private static func isWordConnector(_ character: Character) -> Bool {
        character == "'" || character == "’" || character == "-"
    }
}

private extension String {
    /// Replaces the first occurrence of `inner` with `replacement` while keeping
    /// any leading/trailing whitespace of the receiver (the exact-match case
    /// operates on the trimmed core but preserves outer padding).
    nonisolated func replacingFirstAndPreservingOuterWhitespace(
        _ inner: String,
        with replacement: String
    ) -> String {
        guard let range = self.range(of: inner) else { return replacement }
        return self[startIndex..<range.lowerBound] + replacement + self[range.upperBound...]
    }
}
