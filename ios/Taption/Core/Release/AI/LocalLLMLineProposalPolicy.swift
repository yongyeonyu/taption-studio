import Foundation
import TaptionSubtitlePolicy

/// Deterministic gate for a whole-line proposal from the local model
/// (`QWNOPN1208` unit 3). A proposal may change spacing and a few punctuation
/// marks and nothing else: letters, digits, their order and the line breaks
/// must be the same. Text-art lines and lines with a kaomoji-like run are
/// never offered.
nonisolated enum LocalLLMLineProposalPolicy {
    static let maximumPunctuationChanges = 3

    static func accepts(original: String, proposed: String) -> Bool {
        guard original != proposed,
              !proposed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isExcluded(original),
              lineBreakCount(original) == lineBreakCount(proposed),
              !proposed.unicodeScalars.contains(where: { $0.value < 32 && $0 != "\n" }) else {
            return false
        }
        let before = content(of: original)
        guard !before.isEmpty, before == content(of: proposed) else { return false }
        return punctuationChangeCount(original, proposed) <= maximumPunctuationChanges
    }

    /// Text art, or a run of three or more symbols that is not plain sentence
    /// punctuation (for example a kaomoji).
    static func isExcluded(_ text: String) -> Bool {
        if SubtitleLintEngine.isTextArt(text) { return true }
        var run: [Character] = []
        for character in text + " " {
            if isContent(character) || character.isWhitespace {
                if run.count >= 3, !run.allSatisfy({ ".!?~…,".contains($0) }) { return true }
                run = []
            } else {
                run.append(character)
            }
        }
        return false
    }

    /// Word ranges of the original, nearest to the first changed spot first.
    /// The scan coordinator takes the first one no spelling finding uses.
    static func anchorWordRanges(original: String, proposed: String) -> [NSRange] {
        let ranges = SubtitleProofreadingPolicy.wordRanges(in: original)
        guard !ranges.isEmpty else { return [] }
        let prefix = original.commonPrefix(with: proposed)
        let offset = (prefix as NSString).length
        func distance(_ range: NSRange) -> Int {
            if offset < range.location { return range.location - offset }
            if offset > NSMaxRange(range) { return offset - NSMaxRange(range) }
            return 0
        }
        return ranges.enumerated()
            .sorted { (distance($0.element), $0.offset) < (distance($1.element), $1.offset) }
            .map(\.element)
    }

    private static func isContent(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    private static func content(of text: String) -> String {
        String(text.filter(isContent))
    }

    private static func lineBreakCount(_ text: String) -> Int {
        text.reduce(0) { $1 == "\n" ? $0 + 1 : $0 }
    }

    private static func punctuationChangeCount(_ original: String, _ proposed: String) -> Int {
        func marks(_ text: String) -> [Character: Int] {
            var counts: [Character: Int] = [:]
            for character in text where !isContent(character) && !character.isWhitespace {
                counts[character, default: 0] += 1
            }
            return counts
        }
        let before = marks(original)
        let after = marks(proposed)
        return Set(before.keys).union(after.keys).reduce(0) {
            $0 + abs((before[$1] ?? 0) - (after[$1] ?? 0))
        }
    }
}
