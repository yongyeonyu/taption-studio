import Foundation

public nonisolated enum SubtitleProofreadingPolicy {
    public static func wordRanges(in text: String) -> [NSRange] {
        var ranges: [NSRange] = []
        text.enumerateSubstrings(
            in: text.startIndex..<text.endIndex,
            options: [.byWords, .localized]
        ) { _, range, _, _ in
            ranges.append(NSRange(range, in: text))
        }
        return ranges
    }

    public static func wordRange(
        containingUTF16Offset offset: Int,
        in text: String
    ) -> NSRange? {
        let source = text as NSString
        guard offset >= 0, offset < source.length else { return nil }
        let composedRange = source.rangeOfComposedCharacterSequence(at: offset)
        let composed = source.substring(with: composedRange)
        guard composed.unicodeScalars.contains(where: {
            CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
        }) else {
            return nil
        }

        var result: NSRange?
        text.enumerateSubstrings(
            in: text.startIndex..<text.endIndex,
            options: [.byWords, .localized, .substringNotRequired]
        ) { _, range, _, stop in
            let candidate = NSRange(range, in: text)
            if NSLocationInRange(offset, candidate) {
                result = candidate
                stop = true
            } else if candidate.location > offset {
                stop = true
            }
        }
        return result
    }

    public static func wordRange(
        validating range: NSRange,
        in text: String
    ) -> NSRange? {
        let source = text as NSString
        guard range.location != NSNotFound,
              range.length > 0,
              range.location >= 0,
              range.location < source.length,
              range.length <= source.length - range.location,
              let resolved = wordRange(
                containingUTF16Offset: range.location,
                in: text
              ),
              resolved == range else {
            return nil
        }
        return resolved
    }

    public static func deterministicWordSuggestions(
        for word: String
    ) -> [String] {
        var suggestions: [String] = []
        var seen: Set<String> = []
        for correction in SubtitleLinguisticWarningPolicy.koreanConfusables
        where word.contains(correction.wrong) {
            let candidate = word.replacingOccurrences(
                of: correction.wrong,
                with: correction.right
            )
            if candidate != word, seen.insert(candidate).inserted {
                suggestions.append(candidate)
            }
        }
        return suggestions
    }

    public static func replacingWord(
        in text: String,
        range: NSRange,
        with replacement: String
    ) -> String? {
        guard wordRange(validating: range, in: text) != nil,
              !replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return (text as NSString).replacingCharacters(in: range, with: replacement)
    }

    public static func replacingSentence(
        _ text: String,
        with replacement: String
    ) -> String? {
        let candidate = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty, candidate != text else { return nil }
        return candidate
    }
}
