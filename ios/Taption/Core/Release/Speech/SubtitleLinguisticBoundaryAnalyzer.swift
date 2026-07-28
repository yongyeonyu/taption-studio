import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

/// S3-L2 split-point evidence: where a caption *may* be broken because the
/// language says so, not because the character budget ran out.
///
/// Boundaries are expressed in **word index** space over the whitespace
/// normalized caption text (`words = text.split(separator: " ")`), because that
/// is exactly the space the L1 packaging splitter walks. Keeping one coordinate
/// system means L2 can only reorder where an existing L1 break lands; it can
/// never move a character, so the "preserve source text / preserve source
/// order" contract in the pinned policy bundle still holds.
nonisolated struct SubtitleLinguisticBoundarySet: Equatable, Sendable {
    /// Strength of a candidate break, ordered weakest to strongest.
    nonisolated enum Kind: Int, Comparable, Sendable {
        case clause = 1
        case sentence = 2

        static func < (lhs: Kind, rhs: Kind) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private let kindsByWordIndex: [Int: Kind]

    static let empty = SubtitleLinguisticBoundarySet(kindsByWordIndex: [:])

    init(kindsByWordIndex: [Int: Kind]) {
        self.kindsByWordIndex = kindsByWordIndex
    }

    var isEmpty: Bool {
        kindsByWordIndex.isEmpty
    }

    var boundaryCount: Int {
        kindsByWordIndex.count
    }

    var sentenceBoundaryCount: Int {
        kindsByWordIndex.values.filter { $0 == .sentence }.count
    }

    /// The break strength immediately after `wordIndex`, or nil when the
    /// language offers no reason to break there.
    func kind(afterWordIndex wordIndex: Int) -> Kind? {
        kindsByWordIndex[wordIndex]
    }
}

/// On-device sentence/clause segmentation through Apple's NaturalLanguage
/// framework.
///
/// Licensing: `NaturalLanguage` is an OS framework shipped with iOS. There is no
/// third-party library, no downloaded model weight and no attribution or
/// redistribution obligation, which is why the owner selected it over a bundled
/// segmentation model. Korean, English and every other locale Apple ships are
/// handled by the same code path.
///
/// Cost contract: this runs once per caption text during packaging (window
/// scoped, seconds apart), over strings bounded by the L1 hard character
/// maximum. It is never on a playback, drag or frame path.
nonisolated enum SubtitleLinguisticBoundaryAnalyzer {
    /// Word-index boundaries for one already-whitespace-normalized caption text.
    ///
    /// Returns `.empty` when the policy has L2 off, when NaturalLanguage cannot
    /// serve the requested language, or when the text is too short to split —
    /// in every one of those cases the L1 splitter behaves exactly as it did
    /// before S3.
    static func boundaries(
        inNormalizedText text: String,
        languageTag: String?,
        policy: SubtitleTimingPolicy
    ) -> SubtitleLinguisticBoundarySet {
        guard policy.usesLinguisticBoundaries else { return .empty }
        let wordRanges = Self.wordRanges(in: text)
        guard wordRanges.count > 1 else { return .empty }

        #if canImport(NaturalLanguage)
        let language = resolvedLanguage(languageTag: languageTag)
        let upperBounds = wordRanges.map(\.upperBound)
        var kinds: [Int: SubtitleLinguisticBoundarySet.Kind] = [:]

        let sentenceTokenizer = NLTokenizer(unit: .sentence)
        if let language {
            sentenceTokenizer.setLanguage(language)
        }
        sentenceTokenizer.string = text
        sentenceTokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let trimmedEnd = trimmingTrailingWhitespace(
                upTo: range.upperBound,
                notBefore: range.lowerBound,
                in: text
            )
            if let index = lastWordIndex(endingAtOrBefore: trimmedEnd, upperBounds: upperBounds),
               index < wordRanges.count - 1 {
                kinds[index] = .sentence
            }
            return true
        }

        if let language, supportsLexicalClass(language) {
            let tagger = NLTagger(tagSchemes: [.lexicalClass])
            tagger.string = text
            tagger.setLanguage(language, range: text.startIndex..<text.endIndex)
            tagger.enumerateTags(
                in: text.startIndex..<text.endIndex,
                unit: .word,
                scheme: .lexicalClass,
                options: [.omitWhitespace]
            ) { tag, range in
                guard let tag else { return true }
                let boundaryPosition: String.Index?
                switch tag {
                case .punctuation, .sentenceTerminator, .otherPunctuation:
                    // Break after the word the mark is attached to.
                    boundaryPosition = range.upperBound
                case .conjunction:
                    // Break before the conjunction, so it opens the next line.
                    boundaryPosition = range.lowerBound
                default:
                    boundaryPosition = nil
                }
                guard let boundaryPosition,
                      let index = lastWordIndex(
                          endingAtOrBefore: boundaryPosition,
                          upperBounds: upperBounds
                      ),
                      index < wordRanges.count - 1 else {
                    return true
                }
                if kinds[index] == nil {
                    kinds[index] = .clause
                }
                return true
            }
        }

        return SubtitleLinguisticBoundarySet(kindsByWordIndex: kinds)
        #else
        return .empty
        #endif
    }

    /// Whitespace-normalized text is separated by single spaces, so the word
    /// ranges are exact and need no tokenizer.
    private static func wordRanges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var cursor = text.startIndex
        while cursor < text.endIndex {
            guard let separator = text[cursor...].firstIndex(of: " ") else {
                ranges.append(cursor..<text.endIndex)
                break
            }
            if separator > cursor {
                ranges.append(cursor..<separator)
            }
            cursor = text.index(after: separator)
        }
        return ranges
    }

    /// Index of the last word that ends at or before `position`, or nil when no
    /// word has been consumed yet.
    private static func lastWordIndex(
        endingAtOrBefore position: String.Index,
        upperBounds: [String.Index]
    ) -> Int? {
        var low = 0
        var high = upperBounds.count
        while low < high {
            let mid = (low + high) / 2
            if upperBounds[mid] <= position {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low > 0 ? low - 1 : nil
    }

    private static func trimmingTrailingWhitespace(
        upTo upperBound: String.Index,
        notBefore lowerBound: String.Index,
        in text: String
    ) -> String.Index {
        var end = upperBound
        while end > lowerBound {
            let previous = text.index(before: end)
            guard text[previous].isWhitespace else { break }
            end = previous
        }
        return end
    }

    #if canImport(NaturalLanguage)
    /// Maps a BCP-47 tag onto an `NLLanguage`, but only when NaturalLanguage
    /// actually recognizes it. An unknown tag returns nil so the tokenizer
    /// auto-detects rather than being forced into a language it cannot serve.
    static func resolvedLanguage(languageTag: String?) -> NLLanguage? {
        guard let languageTag,
              !languageTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let normalized = languageTag
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
        let base = Locale(identifier: normalized).language.languageCode?.identifier
            ?? normalized.split(separator: "-").first.map(String.init)
            ?? normalized
        let candidate = NLLanguage(rawValue: base.lowercased())
        return NLTokenizer.knownLanguages.contains(candidate) ? candidate : nil
    }

    private static func supportsLexicalClass(_ language: NLLanguage) -> Bool {
        NLTagger.availableTagSchemes(for: .word, language: language)
            .contains(.lexicalClass)
    }
    #endif
}

#if canImport(NaturalLanguage)
private extension NLTokenizer {
    /// The language set NaturalLanguage is willing to tokenize. Kept small and
    /// explicit rather than force-setting an arbitrary tag.
    static let knownLanguages: Set<NLLanguage> = [
        .amharic, .arabic, .armenian, .bengali, .bulgarian, .burmese, .catalan,
        .cherokee, .croatian, .czech, .danish, .dutch, .english, .finnish,
        .french, .georgian, .german, .greek, .gujarati, .hebrew, .hindi,
        .hungarian, .icelandic, .indonesian, .italian, .japanese, .kannada,
        .khmer, .korean, .lao, .malay, .malayalam, .marathi, .mongolian,
        .norwegian, .oriya, .persian, .polish, .portuguese, .punjabi, .romanian,
        .russian, .simplifiedChinese, .sinhalese, .slovak, .spanish, .swedish,
        .tamil, .telugu, .thai, .tibetan, .traditionalChinese, .turkish,
        .ukrainian, .urdu, .vietnamese
    ]
}
#endif
