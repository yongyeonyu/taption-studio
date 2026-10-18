import Foundation

/// Owner (build 38): "자막 경고에 끝말 잘림 어색이나 맞춤법 틀림, 단어 이상 같은 것도 추가".
///
/// Deterministic, UI-free, network-free linguistic checks for the subtitle row
/// warning system. Everything here is pure text arithmetic over Unicode scalar
/// classes and closed lexical sets, so it can be truth-tabled and it costs the
/// same on every device.
///
/// Why this is not `NLTagger`/`NLTokenizer` work: the owner asked for
/// NaturalLanguage tokenization heuristics for Korean, and that route was
/// measured first (see
/// `ios/Reports/20260804-owner-batch/subtitle-warning-linguistic-capability-probe.txt`).
/// `NLTokenizer(unit: .word)` returns whole 어절 for Korean — `"나는 어제 학교에
/// 갔습니다."` tokenizes to `["나는", "어제", "학교에", "갔습니다"]`, i.e. exactly the
/// whitespace split — and `NLTagger.availableTagSchemes(for: .word, language:
/// .korean)` offers only `Language`/`Script`/`TokenType`, with every word tagged
/// `OtherWord`. There is no Korean lemma or lexical class to read, so a
/// NaturalLanguage dependency would add a framework and buy nothing that the
/// scalar-class analysis below does not already give exactly. Keeping this file
/// Foundation-only also keeps it inside the `Core/Engine` UI-free boundary and
/// leaves it promotable to `TaptionCoreEngine` unchanged.
///
/// Precision over recall is the standing rule: a natural sentence that gets a
/// warning triangle is a worse defect than a broken one that does not, so every
/// rule below is written around a signal that is essentially never valid text.
public nonisolated enum SubtitleLinguisticWarningPolicy {
    /// One user-visible rule family. The editor maps each to its own
    /// `SubtitleLintFinding.Kind`, so each gets its own reason line.
    public nonisolated enum Rule: String, Sendable, CaseIterable {
        /// 끝말 잘림/어색 — the caption ends mid-word or splits a word from the
        /// particle that belongs to it.
        case truncatedEnding
        /// 단어 이상 — a token that is not a plausible word in any script.
        case anomalousWord
        /// 맞춤법 틀림 — an orthography error.
        case spellingError

        /// The editor runs the whole family; the set exists so rule truth
        /// tables can isolate one rule at a time.
        public static let defaultEnabled: Set<Rule> = Set(Rule.allCases)
    }

    /// The specific signal that fired, so the popup can name it instead of
    /// showing one vague sentence for three different problems.
    public nonisolated enum Evidence: String, Sendable, Equatable, CaseIterable {
        // truncatedEnding
        case midWordCut
        case hangingParticle
        // anomalousWord
        case brokenSyllable
        case repeatedCharacters
        case mixedScript
        case nonwordRun
        // spellingError
        case koreanConfusable
        case dictionary

        public var rule: Rule {
            switch self {
            case .midWordCut, .hangingParticle: return .truncatedEnding
            case .brokenSyllable, .repeatedCharacters, .mixedScript, .nonwordRun:
                return .anomalousWord
            case .koreanConfusable, .dictionary: return .spellingError
            }
        }
    }

    public nonisolated struct Finding: Equatable, Sendable {
        public let evidence: Evidence
        /// The offending fragment, shown verbatim in the reason line.
        public let sample: String

        public init(evidence: Evidence, sample: String) {
            self.evidence = evidence
            self.sample = sample
        }

        public var rule: Rule { evidence.rule }
    }

    // MARK: - Entry point

    /// Every deterministic linguistic finding for one caption.
    ///
    /// `nextText` is the following non-gap caption; truncation is a property of
    /// a *pair* of rows, and the finding is reported on the row that ends badly.
    /// Dictionary spelling is not here — it needs `UITextChecker`, which is
    /// UIKit; the app adapter asks `UITextChecker.availableLanguages` at runtime
    /// (never a hard-coded language list) and supplies the raw misspelled-word
    /// list to `dictionarySpellingSuspects(_:in:)` for filtering. When the OS
    /// has no dictionary for the caption language the adapter produces nothing
    /// and the rules below are the whole 맞춤법 coverage.
    public static func findings(
        text: String,
        nextText: String?,
        rules: Set<Rule> = Rule.defaultEnabled
    ) -> [Finding] {
        // Canonical composition matters only for Hangul here, and it allocates
        // a fresh string, so it is paid only when a conjoining jamo is actually
        // present. Everything else is already in the form the rules expect.
        let normalized = text.unicodeScalars.contains(where: isConjoiningJamoScalar)
            ? text.precomposedStringWithCanonicalMapping
            : text
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        // Tokenized once and shared: the rules below all read the same 어절 /
        // word split, and on a 1000-row document that halves the cost.
        let ownTokens = tokens(in: trimmed)
        guard !ownTokens.isEmpty else { return [] }

        var results: [Finding] = []
        var truncation: Finding?
        if rules.contains(.truncatedEnding) {
            // The next caption is only read for its leading token and first
            // character, so it does not need canonical normalization here; it
            // gets normalized when it is linted as its own row.
            truncation = truncationFinding(
                trimmedText: trimmed,
                tokens: ownTokens,
                nextText: nextText?.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            if let truncation { results.append(truncation) }
        }
        if rules.contains(.anomalousWord) {
            results.append(
                contentsOf: anomalyFindings(
                    trimmedText: trimmed,
                    tokens: ownTokens,
                    suppressingTrailingJamo: truncation?.evidence == .midWordCut
                )
            )
        }
        if rules.contains(.spellingError), let korean = koreanConfusableFinding(in: trimmed) {
            results.append(korean)
        }
        return results
    }

    // MARK: - 끝말 잘림 / 어색

    /// Korean particles that cannot stand alone as a word.
    ///
    /// Deliberately narrow. `이`, `가`, `도`, `만`, `나`, `와`, `과`, `에`, `로`, `께`
    /// are all bound particles too, and all of them are excluded, because each
    /// also has a standalone reading (`나` = I, `와` = an exclamation, `도` = 度,
    /// `에` = a spoken filler …) and a caption may legitimately begin or end
    /// with one. What survives is the set where a bare token is broken text.
    static let boundKoreanParticles: Set<String> = [
        "은", "는", "을", "를", "의", "에서", "에게", "한테", "으로", "랑", "이랑",
        "부터", "까지", "처럼", "마다", "조차", "마저", "밖에", "라고", "이라고",
        "로서", "으로서", "로써", "으로써", "께서"
    ]

    private static let sentenceTerminators: Set<Character> = [
        ".", "!", "?", "…", "。", "！", "？", "‽"
    ]

    private static func truncationFinding(
        trimmedText: String,
        tokens ownTokens: [String],
        nextText: String?
    ) -> Finding? {
        guard let lastToken = ownTokens.last else { return nil }

        // Mid-word cut 1: the caption ends on a Hangul letter that never
        // completed its syllable ("갔습니" + a stray ㄷ). Only a real syllable
        // block can end a Korean word, so this is unambiguous.
        if let last = trimmedText.last,
           isHangulJamo(last),
           hasBrokenSyllable(lastToken, ignoringTrailingJamo: false) {
            return Finding(evidence: .midWordCut, sample: lastToken)
        }

        // Mid-word cut 2: the caption ends on a hyphen welded to a letter
        // ("impor-"). A standalone dash is the speaker-dash convention and is
        // left alone; an en/em dash is a stylistic trailing pause.
        if endsOnHyphenatedFragment(trimmedText),
           let next = nextText,
           let first = next.first,
           first.isLetter {
            return Finding(evidence: .midWordCut, sample: lastToken)
        }

        // Awkward split 1: the caption ends on a bare particle.
        if boundKoreanParticles.contains(lastToken) {
            return Finding(evidence: .hangingParticle, sample: lastToken)
        }

        // Awkward split 2: the next caption opens with a bare particle, so this
        // caption was cut between a word and its particle. Only when this
        // caption did not actually finish a sentence.
        if let next = nextText,
           let nextFirst = tokens(in: next).first,
           boundKoreanParticles.contains(nextFirst),
           let last = trimmedText.last,
           !sentenceTerminators.contains(last) {
            return Finding(evidence: .hangingParticle, sample: nextFirst)
        }
        return nil
    }

    /// True when the caption ends on a hyphen welded to a letter, which is a
    /// word that was cut rather than a speaker dash or a stylistic pause.
    private static func endsOnHyphenatedFragment(_ text: String) -> Bool {
        guard text.hasSuffix("-") || text.hasSuffix("\u{2010}") else { return false }
        guard let previous = text.dropLast().last else { return false }
        return previous.isLetter
    }

    // MARK: - 단어 이상

    private static func anomalyFindings(
        trimmedText: String,
        tokens ownTokens: [String],
        suppressingTrailingJamo: Bool
    ) -> [Finding] {
        var results: [Finding] = []
        var seen: Set<Evidence> = []
        let lastScalarIsJamo = trimmedText.last.map(isHangulJamo) ?? false

        // Damaged scalars — U+FFFD and friends — are stripped by token
        // trimming, so they are looked for in the raw whitespace split.
        for raw in trimmedText.split(whereSeparator: { $0.isWhitespace })
        where containsDamagedScalar(String(raw)) {
            seen.insert(.nonwordRun)
            results.append(Finding(evidence: .nonwordRun, sample: String(raw)))
            break
        }

        for token in ownTokens {
            for evidence in [
                Evidence.brokenSyllable,
                .repeatedCharacters,
                .mixedScript,
                .nonwordRun
            ] where !seen.contains(evidence) {
                let fires: Bool
                switch evidence {
                case .brokenSyllable:
                    fires = hasBrokenSyllable(
                        token,
                        ignoringTrailingJamo: suppressingTrailingJamo
                            && lastScalarIsJamo
                            && trimmedText.hasSuffix(token)
                    )
                case .repeatedCharacters:
                    fires = hasImplausibleCharacterRun(token)
                case .mixedScript:
                    fires = hasImplausibleScriptMix(token)
                case .nonwordRun:
                    fires = isVowellessLatinRun(token)
                default:
                    fires = false
                }
                if fires {
                    seen.insert(evidence)
                    results.append(Finding(evidence: evidence, sample: token))
                }
            }
        }
        return results
    }

    /// A Hangul letter (jamo) that never became a syllable. Text is already NFC
    /// normalized by the caller, so a surviving conjoining jamo is genuinely
    /// orphaned rather than a decomposed-but-valid string.
    ///
    /// A token made only of compatibility jamo (`ㅋㅋㅋ`, `ㅠㅠ`, `ㅎㅎ`) is
    /// intentional expressive spelling and is never flagged.
    private static func hasBrokenSyllable(_ token: String, ignoringTrailingJamo: Bool) -> Bool {
        var candidate = token
        if ignoringTrailingJamo, let last = candidate.last, isHangulJamo(last) {
            candidate.removeLast()
        }
        guard candidate.contains(where: isHangulJamo) else { return false }
        if candidate.contains(where: isConjoiningJamo) { return true }
        return candidate.contains(where: isHangulSyllable)
    }

    /// Four or more of the same letter in a row inside a token that also has
    /// other letters (`반가워워워워`, `hellooooo`). A token that is only one
    /// repeated character is expressive, not broken, so it is excluded.
    private static func hasImplausibleCharacterRun(_ token: String) -> Bool {
        let characters = Array(token)
        guard Set(characters).count >= 2 else { return false }
        var runCharacter: Character?
        var runLength = 0
        for character in characters {
            if character == runCharacter {
                runLength += 1
            } else {
                runCharacter = character
                runLength = 1
            }
            guard runLength >= 4 else { continue }
            if character.isLetter || isHangulSyllable(character) { return true }
        }
        return false
    }

    /// Writing systems that never co-occur inside one word.
    ///
    /// Hangul/Han/Kana/Latin mix freely in real captions — `iOS를`, `AI가`,
    /// `한자漢字` — so that group is always allowed. Anything that drags in
    /// Cyrillic, Greek, Arabic, Hebrew, Devanagari or Thai alongside another
    /// script is recognizer garbage or a homoglyph swap.
    private static func hasImplausibleScriptMix(_ token: String) -> Bool {
        var scripts: Set<Script> = []
        for scalar in token.unicodeScalars {
            if let script = letterScript(scalar) { scripts.insert(script) }
        }
        guard scripts.count >= 2 else { return false }
        return !scripts.isSubset(of: [.hangul, .han, .kana, .latin])
    }

    /// A scalar that no decoder should have produced: the replacement
    /// character, or a control/private-use/unassigned code point.
    private static func containsDamagedScalar(_ token: String) -> Bool {
        for scalar in token.unicodeScalars {
            if scalar == "\u{FFFD}" { return true }
            switch scalar.properties.generalCategory {
            case .control, .privateUse, .surrogate, .unassigned:
                return true
            default:
                continue
            }
        }
        return false
    }

    /// A long Latin run with no vowel at all (`sdfghk`). Repeated-letter
    /// interjections (`hmmm`, `pfft`, `brrr`) keep working because four or more
    /// *distinct* letters are required.
    private static func isVowellessLatinRun(_ token: String) -> Bool {
        let letters = token.filter { $0.isLetter }
        guard letters.count == token.count,
              letters.count >= 5,
              letters.allSatisfy({ character in
                  character.unicodeScalars.allSatisfy { letterScript($0) == .latin }
              }) else {
            return false
        }
        let lowercased = letters.lowercased()
        guard Set(lowercased).count >= 4 else { return false }
        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
        return !lowercased.contains { vowels.contains($0) }
    }

    // MARK: - 맞춤법

    /// Korean orthography errors that are wrong in every context.
    ///
    /// This is not a spell checker and does not pretend to be one: it is a
    /// closed list of forms that standard Korean never allows, and it runs on
    /// every OS. Up to iOS 26 `UITextChecker` shipped no Korean dictionary
    /// (probe: `has ko: false`, `학꾜`/`갔슴니다`/`됬어요` all returned no
    /// misspelling), so this list was the only Korean 맞춤법 coverage. iOS 27
    /// lists Korean in `UITextChecker.availableLanguages`; where that is true at
    /// runtime the dictionary half (`dictionarySpellingSuspects`) adds its own
    /// `.dictionary` findings, and a word already caught here is excluded there
    /// so a row never carries the same error under two reasons. Anything
    /// contested (`바램`, `구지`, `금새`, `찌게`) is left out on purpose.
    static let koreanConfusables: [(wrong: String, right: String)] = [
        ("됬", "됐"),
        ("되요", "돼요"),
        ("되서", "돼서"),
        ("왠일", "웬일"),
        ("왠만", "웬만"),
        ("어떻해", "어떡해"),
        ("역활", "역할"),
        ("몇일", "며칠"),
        ("오랫만", "오랜만"),
        ("깨끗히", "깨끗이"),
        ("일일히", "일일이"),
        ("읍니다", "습니다"),
        ("할께", "할게"),
        ("갈께", "갈게"),
        ("볼께", "볼게"),
        ("줄께", "줄게"),
        ("컨데", "컨대"),
        ("설겆이", "설거지"),
        ("제작년", "재작년"),
        ("어의없", "어이없")
    ]

    private static func koreanConfusableFinding(in text: String) -> Finding? {
        // Twenty substring searches per row is the single most expensive thing
        // in this file, so a caption with no Hangul syllable skips all of them.
        guard text.unicodeScalars.contains(where: { (0xAC00...0xD7A3).contains($0.value) }) else {
            return nil
        }
        for entry in koreanConfusables where text.contains(entry.wrong) {
            return Finding(
                evidence: .koreanConfusable,
                sample: "\(entry.wrong) → \(entry.right)"
            )
        }
        return nil
    }

    /// Filters the raw `UITextChecker` word list down to what is worth showing.
    ///
    /// The checker flags every proper noun, acronym and product name, and the
    /// warning triangle is only useful if it stays quiet on correct captions.
    /// A capitalized Latin word survives only where it opens a sentence, because
    /// there its capital carries no proper-noun information.
    ///
    /// Hangul words (iOS 27 Korean dictionary) pass a separate, stricter gate,
    /// `koreanDictionarySuspect(_:in:)`, because Korean has no capitalization to
    /// separate names from errors and because an 어절 the dictionary does not
    /// know is usually a valid stem + particle, not a misspelling. Any other
    /// script is dropped: this policy only admits words whose gate has been
    /// truth-tabled.
    public static func dictionarySpellingSuspects(
        _ words: [String],
        in text: String
    ) -> [String] {
        var results: [String] = []
        var seen: Set<String> = []
        // Tokenized lazily: only a Hangul candidate needs the whole-어절 check.
        var textTokens: Set<String>?
        for word in words {
            let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed.unicodeScalars.contains(where: { letterScript($0) == .hangul }) {
                let composed = trimmed.unicodeScalars.contains(where: isConjoiningJamoScalar)
                    ? trimmed.precomposedStringWithCanonicalMapping
                    : trimmed
                if textTokens == nil {
                    let normalized = text.unicodeScalars.contains(where: isConjoiningJamoScalar)
                        ? text.precomposedStringWithCanonicalMapping
                        : text
                    textTokens = Set(tokens(in: normalized))
                }
                guard koreanDictionarySuspect(composed, tokens: textTokens ?? []),
                      seen.insert(composed).inserted else {
                    continue
                }
                results.append(composed)
                continue
            }
            guard trimmed.count >= 4,
                  !trimmed.contains(where: { $0.isNumber }),
                  trimmed.contains(where: { $0.isLetter }),
                  trimmed.allSatisfy({ character in
                      character.unicodeScalars.allSatisfy { scalar in
                          letterScript(scalar) == .latin || !scalar.properties.isAlphabetic
                      }
                  }),
                  trimmed != trimmed.uppercased(),
                  seen.insert(trimmed.lowercased()).inserted else {
                continue
            }
            if let first = trimmed.first, first.isUppercase,
               !isSentenceInitial(trimmed, in: text) {
                continue
            }
            results.append(trimmed)
        }
        return results
    }

    /// Syllable-count window for a Hangul dictionary suspect. One syllable is
    /// too ambiguous to name as an error; eight or more is a compound, a name
    /// run or a transcription artifact, which the dictionary cannot judge.
    static let koreanDictionarySuspectSyllableRange: ClosedRange<Int> = 2...7

    /// The exact gate a Hangul word flagged by the OS dictionary must pass.
    /// Every clause is deterministic and bounded; none consults the checker
    /// again. The word is kept only when all of the following hold:
    ///
    /// 1. after canonical composition every character is a precomposed Hangul
    ///    syllable (U+AC00–U+D7A3) — a stray jamo, digit, Latin letter or symbol
    ///    belongs to `anomalousWord`, not to spelling;
    /// 2. the syllable count is within `koreanDictionarySuspectSyllableRange`;
    /// 3. the word is a whole 어절 of the caption (`tokens(in:)`), so a checker
    ///    range that covers only part of an 어절 is ignored;
    /// 4. the word neither is nor ends in a `boundKoreanParticles` entry — a
    ///    stem the dictionary does not know plus a valid particle is an inflected
    ///    form, not a spelling verdict, so `학꾜에서` is left to the
    ///    dictionary-free rules while `학꾜` alone stays flagged, and a bare
    ///    particle is `truncatedEnding` territory;
    /// 5. the word contains none of the `koreanConfusables` wrong forms, which
    ///    `.koreanConfusable` already reports on the same row.
    static func koreanDictionarySuspect(_ word: String, tokens: Set<String>) -> Bool {
        guard koreanDictionarySuspectSyllableRange.contains(word.count),
              word.allSatisfy(isHangulSyllable),
              tokens.contains(word) else {
            return false
        }
        if boundKoreanParticles.contains(where: { word.hasSuffix($0) }) {
            return false
        }
        if koreanConfusables.contains(where: { word.contains($0.wrong) }) {
            return false
        }
        return true
    }

    private static func isSentenceInitial(_ word: String, in text: String) -> Bool {
        var searchRange = text.startIndex..<text.endIndex
        while let found = text.range(of: word, range: searchRange) {
            var cursor = found.lowerBound
            var isInitial = true
            while cursor > text.startIndex {
                let previous = text.index(before: cursor)
                let character = text[previous]
                if character.isWhitespace || character == "\"" || character == "'" {
                    cursor = previous
                    continue
                }
                isInitial = sentenceTerminators.contains(character)
                break
            }
            if isInitial { return true }
            guard found.upperBound < text.endIndex else { return false }
            searchRange = found.upperBound..<text.endIndex
        }
        return false
    }

    // MARK: - Scalar classification

    enum Script: Sendable {
        case hangul
        case han
        case kana
        case latin
        case cyrillic
        case greek
        case arabic
        case hebrew
        case devanagari
        case thai
    }

    static func letterScript(_ scalar: Unicode.Scalar) -> Script? {
        switch scalar.value {
        case 0x1100...0x11FF, 0x3130...0x318F, 0xA960...0xA97F,
             0xAC00...0xD7A3, 0xD7B0...0xD7FF:
            return .hangul
        case 0x3040...0x30FF, 0x31F0...0x31FF:
            return .kana
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF:
            return .han
        case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F:
            return .latin
        case 0x0370...0x03FF, 0x1F00...0x1FFF:
            return .greek
        case 0x0400...0x04FF, 0x0500...0x052F:
            return .cyrillic
        case 0x0590...0x05FF:
            return .hebrew
        case 0x0600...0x06FF, 0x0750...0x077F:
            return .arabic
        case 0x0900...0x097F:
            return .devanagari
        case 0x0E00...0x0E7F:
            return .thai
        default:
            return nil
        }
    }

    static func isHangulSyllable(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first,
              character.unicodeScalars.count == 1 else {
            return false
        }
        return (0xAC00...0xD7A3).contains(scalar.value)
    }

    static func isHangulJamo(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            (0x1100...0x11FF).contains(scalar.value)
                || (0x3131...0x318E).contains(scalar.value)
                || (0xA960...0xA97F).contains(scalar.value)
                || (0xD7B0...0xD7FF).contains(scalar.value)
        }
    }

    private static func isConjoiningJamo(_ character: Character) -> Bool {
        character.unicodeScalars.contains(where: isConjoiningJamoScalar)
    }

    static func isConjoiningJamoScalar(_ scalar: Unicode.Scalar) -> Bool {
        (0x1100...0x11FF).contains(scalar.value)
            || (0xA960...0xA97F).contains(scalar.value)
            || (0xD7B0...0xD7FF).contains(scalar.value)
    }

    /// Whitespace-delimited tokens with surrounding punctuation removed. Korean
    /// splits on 어절 exactly the way `NLTokenizer(unit: .word)` does, which is
    /// why this needs no framework.
    static func tokens(in text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace })
            .map { token in
                var trimmed = Substring(token)
                while let first = trimmed.first, isTrimmablePunctuation(first) {
                    trimmed = trimmed.dropFirst()
                }
                while let last = trimmed.last, isTrimmablePunctuation(last) {
                    trimmed = trimmed.dropLast()
                }
                return String(trimmed)
            }
            .filter { !$0.isEmpty }
    }

    private static func isTrimmablePunctuation(_ character: Character) -> Bool {
        guard !character.isLetter, !character.isNumber else { return false }
        return character.isPunctuation || character.isSymbol
    }
}
