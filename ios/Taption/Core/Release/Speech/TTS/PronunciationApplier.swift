import Foundation

/// One IPA annotation to attach to the spoken string. Offsets are UTF-16 units
/// (NSRange convention) into `PronunciationAnnotatedText.text`, so the AV adapter
/// can build an `NSAttributedString` with `.accessibilitySpeechIPANotation`.
public nonisolated struct PronunciationIPASpan: Equatable, Sendable {
    public let location: Int
    public let length: Int
    public let ipa: String

    public init(location: Int, length: Int, ipa: String) {
        self.location = location
        self.length = length
        self.ipa = ipa
    }
}

/// The result of applying a pronunciation dictionary to a piece of text for
/// synthesis. `text` may differ from the input only where a *respelling* rule
/// matched; IPA rules leave `text` unchanged and are reported as `ipaSpans`.
public nonisolated struct PronunciationAnnotatedText: Equatable, Sendable {
    public let text: String
    public let ipaSpans: [PronunciationIPASpan]
    public let appliedTermCount: Int

    public init(text: String, ipaSpans: [PronunciationIPASpan], appliedTermCount: Int) {
        self.text = text
        self.ipaSpans = ipaSpans
        self.appliedTermCount = appliedTermCount
    }

    public var didChange: Bool { appliedTermCount > 0 }
    /// True when the synth can use the plain string (no IPA spans to attach).
    public var isPlain: Bool { ipaSpans.isEmpty }
}

/// N10 — applies a `PronunciationDictionary` to text destined for TTS. Pure and
/// Foundation-only. Respelling rules substitute the spoken string; IPA rules
/// annotate the term's range. The *displayed* subtitle is never touched — this
/// operates only on the synthesis input.
public nonisolated enum PronunciationApplier {
    public static func apply(
        _ dictionary: PronunciationDictionary,
        to text: String,
        language: String?
    ) -> PronunciationAnnotatedText {
        apply(dictionary.applicableRules(forLanguage: language), to: text)
    }

    public static func apply(_ rules: [PronunciationRule], to text: String) -> PronunciationAnnotatedText {
        var current = text
        var applied = 0

        // Phase A: respelling rules change the spoken string, in specificity order.
        for rule in rules where !rule.usesIPA && !rule.respelling.isEmpty {
            let (replaced, count) = replaceWholeMatches(
                of: rule.term, with: rule.respelling, in: current,
                caseSensitive: rule.caseSensitive, match: rule.match
            )
            if count > 0 { current = replaced; applied += count }
        }

        // Phase B: IPA rules annotate ranges of the (possibly respelled) string,
        // skipping ranges already claimed by another IPA span.
        var spans: [PronunciationIPASpan] = []
        var claimed: [Range<String.Index>] = []
        for rule in rules where rule.usesIPA {
            let ranges = matchRanges(
                of: rule.term, in: current,
                caseSensitive: rule.caseSensitive, match: rule.match
            )
            for range in ranges where !claimed.contains(where: { $0.overlaps(range) }) {
                let nsRange = NSRange(range, in: current)
                spans.append(PronunciationIPASpan(location: nsRange.location, length: nsRange.length, ipa: rule.ipa))
                claimed.append(range)
                applied += 1
            }
        }
        // Deterministic order for tests: by location.
        spans.sort { $0.location < $1.location }
        return PronunciationAnnotatedText(text: current, ipaSpans: spans, appliedTermCount: applied)
    }

    // MARK: - Matching (mirrors WordCorrectionEngine's whole-word flank rule)

    private static func matchRanges(
        of needle: String,
        in haystack: String,
        caseSensitive: Bool,
        match: PronunciationRule.Match
    ) -> [Range<String.Index>] {
        guard !needle.isEmpty else { return [] }
        if match == .exact {
            let trimmed = haystack.trimmingCharacters(in: .whitespacesAndNewlines)
            let equal = caseSensitive ? trimmed == needle : trimmed.caseInsensitiveCompare(needle) == .orderedSame
            guard equal, let range = haystack.range(of: needle, options: caseSensitive ? [] : [.caseInsensitive]) else {
                return []
            }
            return [range]
        }
        let wholeWord = match == .word
        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var ranges: [Range<String.Index>] = []
        var searchStart = haystack.startIndex
        while searchStart < haystack.endIndex,
              let range = haystack.range(of: needle, options: options, range: searchStart..<haystack.endIndex) {
            if wholeWord && isFlankedByWordCharacter(range, in: haystack) {
                searchStart = haystack.index(after: range.lowerBound)
            } else {
                ranges.append(range)
                searchStart = range.upperBound
            }
        }
        return ranges
    }

    private static func replaceWholeMatches(
        of needle: String,
        with replacement: String,
        in haystack: String,
        caseSensitive: Bool,
        match: PronunciationRule.Match
    ) -> (text: String, occurrences: Int) {
        let ranges = matchRanges(of: needle, in: haystack, caseSensitive: caseSensitive, match: match)
        guard !ranges.isEmpty else { return (haystack, 0) }
        var result = ""
        var cursor = haystack.startIndex
        for range in ranges {
            result += haystack[cursor..<range.lowerBound]
            result += replacement
            cursor = range.upperBound
        }
        result += haystack[cursor..<haystack.endIndex]
        return (result, ranges.count)
    }

    private static func isFlankedByWordCharacter(_ range: Range<String.Index>, in text: String) -> Bool {
        if range.lowerBound > text.startIndex {
            let before = text[text.index(before: range.lowerBound)]
            if isWordCharacter(before) { return true }
        }
        if range.upperBound < text.endIndex {
            let after = text[range.upperBound]
            if isWordCharacter(after) { return true }
        }
        return false
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        !character.unicodeScalars.isEmpty
            && character.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
    }
}
