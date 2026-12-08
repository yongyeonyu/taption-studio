import Foundation

/// `KAOSRC1208`: typed search in the kaomoji picker without a second text
/// field. The picker opens while a subtitle is being typed, and another field
/// taking first responder would end that edit session. So the subtitle's own
/// text view keeps the keyboard: whatever is typed after the picker opened is
/// the search word, and a pick replaces it with the picked item.
///
/// The anchor remembers the text on both sides of the caret when the picker
/// opened; the typed word is what now sits between those two halves.
nonisolated struct KaomojiPickerSearchAnchor: Equatable, Sendable {
    let before: String
    let after: String

    init(text: String, selection: NSRange) {
        let source = text as NSString
        let start = min(max(0, selection.location), source.length)
        let end = min(max(start, selection.location + selection.length), source.length)
        before = source.substring(to: start)
        after = source.substring(from: end)
    }
}

nonisolated enum KaomojiPickerSearchPolicy {
    /// A longer run is a sentence being typed, not a search word.
    static let maxQueryLength = 24

    struct Typed: Equatable, Sendable {
        /// The search word, without surrounding spaces.
        let query: String
        /// Where the typed text sits in the subtitle (UTF-16), for the pick
        /// to replace.
        let range: NSRange
    }

    /// What was typed since `anchor`, or nil when the text no longer has the
    /// anchor's two halves around the caret (the caret moved, text before the
    /// anchor was deleted, a line break or a long run was typed). The caller
    /// then starts a new anchor at the current caret.
    static func typed(
        since anchor: KaomojiPickerSearchAnchor,
        text: String,
        selection: NSRange
    ) -> Typed? {
        let source = text as NSString
        let beforeLength = (anchor.before as NSString).length
        let afterLength = (anchor.after as NSString).length
        guard selection.length == 0,
              source.length >= beforeLength + afterLength,
              selection.location == source.length - afterLength,
              source.substring(to: beforeLength) == anchor.before,
              source.substring(from: source.length - afterLength) == anchor.after else {
            return nil
        }
        let range = NSRange(location: beforeLength, length: source.length - beforeLength - afterLength)
        let typed = source.substring(with: range)
        guard range.length <= maxQueryLength,
              typed.rangeOfCharacter(from: .newlines) == nil else { return nil }
        return Typed(query: typed.trimmingCharacters(in: .whitespaces), range: range)
    }

    /// `KAOCLR1208`: what to take out of the subtitle when the picker closes
    /// without a pick: everything typed since it opened, spaces included, so
    /// the text and the caret are back where they were. Nil when nothing was
    /// typed, or when the text no longer fits the anchor (the caret moved, a
    /// line break or a long run was typed): that is the subtitle, not a search
    /// word, and it stays.
    static func rangeToRemoveOnClose(
        since anchor: KaomojiPickerSearchAnchor,
        text: String,
        selection: NSRange
    ) -> NSRange? {
        guard let found = typed(since: anchor, text: text, selection: selection),
              found.range.length > 0 else { return nil }
        return found.range
    }
}

/// How picker search compares text. Hangul is compared by its jamo, so a
/// syllable still being composed ("고야" on the way to "고양이") already
/// matches, and a consonant typed ahead of its vowel ("고양ㅇ", or a lone
/// "ㄱ") is ignored until its syllable forms.
nonisolated enum PickerSearchText {
    static func normalized(_ value: String) -> String {
        value.decomposedStringWithCanonicalMapping.lowercased()
    }

    /// The query's whitespace-separated terms, ready to compare.
    static func terms(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).compactMap { part in
            var scalars = Array(String(part).unicodeScalars)
            // Hangul compatibility jamo: a lone consonant or vowel.
            while let last = scalars.last, (0x3131...0x318E).contains(last.value) {
                scalars.removeLast()
            }
            let term = normalized(String(String.UnicodeScalarView(scalars)))
            return term.isEmpty ? nil : term
        }
    }

    /// Every term is found in at least one of `fields`.
    static func matches(terms: [String], fields: [String]) -> Bool {
        let haystack = fields.map { Array(normalized($0).unicodeScalars) }
        return terms.allSatisfy { term in
            let forms = [term, carryingFinalConsonant(term)].compactMap { $0 }.map { Array($0.unicodeScalars) }
            return haystack.contains { field in forms.contains { contains($0, in: field) } }
        }
    }

    /// Scalar by scalar: `String.contains` compares whole characters, and a
    /// syllable still being composed is only part of one.
    private static func contains(_ needle: [Unicode.Scalar], in field: [Unicode.Scalar]) -> Bool {
        guard !needle.isEmpty, needle.count <= field.count else { return false }
        return (0...(field.count - needle.count)).contains { start in
            field[start..<(start + needle.count)].elementsEqual(needle)
        }
    }

    /// A two-set keyboard first attaches a consonant to the syllable before
    /// it ("공", "톢") and moves it to the next syllable when the vowel comes
    /// ("고야", "토끼"). So a term ending in a final consonant is also tried
    /// with that consonant as the start of the next syllable.
    private static func carryingFinalConsonant(_ term: String) -> String? {
        var scalars = Array(term.unicodeScalars)
        guard let last = scalars.last, let carried = carriedFinal[last.value] else { return nil }
        scalars.removeLast()
        scalars.append(contentsOf: carried.compactMap(Unicode.Scalar.init))
        return String(String.UnicodeScalarView(scalars))
    }

    /// Final consonant (jongseong) to what it becomes when the next vowel
    /// arrives: the same consonant as an initial, or for a double final, the
    /// first half kept and the second half as the initial.
    private static let carriedFinal: [UInt32: [UInt32]] = [
        0x11A8: [0x1100], 0x11A9: [0x1101], 0x11AB: [0x1102], 0x11AE: [0x1103],
        0x11AF: [0x1105], 0x11B7: [0x1106], 0x11B8: [0x1107], 0x11BA: [0x1109],
        0x11BB: [0x110A], 0x11BC: [0x110B], 0x11BD: [0x110C], 0x11BE: [0x110E],
        0x11BF: [0x110F], 0x11C0: [0x1110], 0x11C1: [0x1111], 0x11C2: [0x1112],
        0x11AA: [0x11A8, 0x1109], 0x11AC: [0x11AB, 0x110C], 0x11AD: [0x11AB, 0x1112],
        0x11B0: [0x11AF, 0x1100], 0x11B1: [0x11AF, 0x1106], 0x11B2: [0x11AF, 0x1107],
        0x11B3: [0x11AF, 0x1109], 0x11B4: [0x11AF, 0x1110], 0x11B5: [0x11AF, 0x1111],
        0x11B6: [0x11AF, 0x1112], 0x11B9: [0x11B8, 0x1109]
    ]
}
