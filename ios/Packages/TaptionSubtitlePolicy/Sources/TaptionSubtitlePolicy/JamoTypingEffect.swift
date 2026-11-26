import Foundation

// JAM1125A01: the jamo typing effect.
//
// A presentation layer over one caption line. The caption text is never
// changed: this file only derives the intermediate states a person would see
// while typing the line on a Korean two-set (두벌식) keyboard, and the frame
// ranges in which each state is shown.
//
// Korean is typed one key at a time, so the states include the input-method
// transitions, for example 표현을:
// ㅍ → 표 → 푷 → 표혀 → 표현 → 표현ㅇ → 표현으 → 표현을.
// Other characters (Latin letters, digits, symbols, emoji) appear one grapheme
// at a time.

// MARK: - Keys

/// One key press of the typing model.
public enum JamoTypingKey: Equatable, Sendable {
    /// A Hangul consonant key (compatibility jamo, e.g. "ㄱ", "ㄲ").
    case consonant(Character)
    /// A Hangul vowel key (compatibility jamo, e.g. "ㅗ", "ㅐ").
    case vowel(Character)
    /// Any other grapheme, inserted as is.
    case literal(Character)
    /// Ends the current composition without inserting text, like moving the
    /// cursor. Needed when the target places a jamo next to a syllable it
    /// would otherwise join (가ㄱ, ㅋㅋ after a syllable).
    case commit

    var isWordBoundary: Bool {
        if case .literal(let character) = self { return character.isWhitespace }
        return false
    }

    var isPunctuation: Bool {
        if case .literal(let character) = self {
            return character.isPunctuation
        }
        return false
    }
}

// MARK: - Hangul tables

enum HangulJamo {
    static let syllableBase: UInt32 = 0xAC00
    static let syllableLast: UInt32 = 0xD7A3

    /// Initial consonants in Unicode order, as compatibility jamo.
    static let initials: [Character] = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    /// Medial vowels in Unicode order.
    static let medials: [Character] = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    /// Final consonants in Unicode order; index 0 is "no final".
    static let finals: [Character?] = [nil] + Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ").map { Optional($0) }

    /// Vowels typed with two keys.
    static let compoundVowels: [Character: (Character, Character)] = [
        "ㅘ": ("ㅗ", "ㅏ"), "ㅙ": ("ㅗ", "ㅐ"), "ㅚ": ("ㅗ", "ㅣ"),
        "ㅝ": ("ㅜ", "ㅓ"), "ㅞ": ("ㅜ", "ㅔ"), "ㅟ": ("ㅜ", "ㅣ"),
        "ㅢ": ("ㅡ", "ㅣ"),
    ]
    /// Finals typed with two keys. ㄲ and ㅆ are single (shifted) keys.
    static let compoundFinals: [Character: (Character, Character)] = [
        "ㄳ": ("ㄱ", "ㅅ"), "ㄵ": ("ㄴ", "ㅈ"), "ㄶ": ("ㄴ", "ㅎ"),
        "ㄺ": ("ㄹ", "ㄱ"), "ㄻ": ("ㄹ", "ㅁ"), "ㄼ": ("ㄹ", "ㅂ"),
        "ㄽ": ("ㄹ", "ㅅ"), "ㄾ": ("ㄹ", "ㅌ"), "ㄿ": ("ㄹ", "ㅍ"),
        "ㅀ": ("ㄹ", "ㅎ"), "ㅄ": ("ㅂ", "ㅅ"),
    ]

    static let vowelCombination: [String: Character] = Dictionary(
        uniqueKeysWithValues: compoundVowels.map { (String([$0.value.0, $0.value.1]), $0.key) }
    )
    static let finalCombination: [String: Character] = Dictionary(
        uniqueKeysWithValues: compoundFinals.map { (String([$0.value.0, $0.value.1]), $0.key) }
    )

    static let consonantKeys: Set<Character> = Set(initials).union(finals.compactMap { $0 })
    static let vowelKeys: Set<Character> = Set(medials)

    static func syllable(initial: Character, medial: Character, final: Character?) -> Character? {
        guard let i = initials.firstIndex(of: initial),
              let m = medials.firstIndex(of: medial),
              let f = finals.firstIndex(of: final) else { return nil }
        let scalar = syllableBase + UInt32((i * 21 + m) * 28 + f)
        return Unicode.Scalar(scalar).map(Character.init)
    }

    /// (initial, medial, final) of a precomposed syllable.
    static func parts(of character: Character) -> (Character, Character, Character?)? {
        guard character.unicodeScalars.count == 1,
              let scalar = character.unicodeScalars.first?.value,
              scalar >= syllableBase, scalar <= syllableLast else { return nil }
        let index = Int(scalar - syllableBase)
        return (initials[index / (21 * 28)], medials[(index % (21 * 28)) / 28], finals[index % 28])
    }

    static func canBeFinal(_ consonant: Character) -> Bool {
        finals.contains(consonant)
    }
}

// MARK: - Key sequence

public enum JamoTypingKeySequence {
    /// The keys a person presses to type `character`, before any commit
    /// needed to keep it apart from the previous character.
    public static func keys(for character: Character) -> [JamoTypingKey] {
        if let (initial, medial, final) = HangulJamo.parts(of: character) {
            var keys: [JamoTypingKey] = [.consonant(initial)]
            if let (first, second) = HangulJamo.compoundVowels[medial] {
                keys += [.vowel(first), .vowel(second)]
            } else {
                keys.append(.vowel(medial))
            }
            if let final {
                if let (first, second) = HangulJamo.compoundFinals[final] {
                    keys += [.consonant(first), .consonant(second)]
                } else {
                    keys.append(.consonant(final))
                }
            }
            return keys
        }
        if character.unicodeScalars.count == 1 {
            if HangulJamo.vowelKeys.contains(character) {
                if let (first, second) = HangulJamo.compoundVowels[character] {
                    return [.vowel(first), .vowel(second)]
                }
                return [.vowel(character)]
            }
            if HangulJamo.consonantKeys.contains(character) {
                if let (first, second) = HangulJamo.compoundFinals[character] {
                    // A standalone compound final (ㄳ) is typed as its parts.
                    return [.consonant(first), .consonant(second)]
                }
                return [.consonant(character)]
            }
        }
        return [.literal(character)]
    }
}

// MARK: - Input-method automaton

/// A deterministic model of the two-set Korean input method: one syllable is
/// being composed at a time, and later keys can move its final consonant into
/// the next syllable.
struct HangulInputAutomaton {
    private(set) var committed = ""
    private var initial: Character?
    private var medial: Character?
    private var final: Character?

    var text: String { committed + composing }

    private var composing: String {
        switch (initial, medial) {
        case let (i?, m?):
            return HangulJamo.syllable(initial: i, medial: m, final: final).map(String.init) ?? ""
        case let (i?, nil):
            return String(i)
        case let (nil, m?):
            return String(m)
        case (nil, nil):
            return ""
        }
    }

    mutating func press(_ key: JamoTypingKey) {
        switch key {
        case .commit:
            commitComposition()
        case .literal(let character):
            commitComposition()
            committed.append(character)
        case .consonant(let consonant):
            pressConsonant(consonant)
        case .vowel(let vowel):
            pressVowel(vowel)
        }
    }

    private mutating func commitComposition() {
        committed += composing
        initial = nil
        medial = nil
        final = nil
    }

    private mutating func pressConsonant(_ consonant: Character) {
        switch (initial, medial, final) {
        case (_?, _?, nil) where HangulJamo.canBeFinal(consonant):
            final = consonant
        case (_?, _?, let existing?):
            if let combined = HangulJamo.finalCombination[String([existing, consonant])] {
                final = combined
            } else {
                commitComposition()
                initial = consonant
            }
        default:
            commitComposition()
            initial = consonant
        }
    }

    private mutating func pressVowel(_ vowel: Character) {
        switch (initial, medial, final) {
        case (_?, _?, let existing?):
            // The final consonant (or the second half of a compound final)
            // moves to the next syllable: 푷 + ㅕ → 표혀.
            let moved: Character
            if let (first, second) = HangulJamo.compoundFinals[existing] {
                final = first
                moved = second
            } else {
                final = nil
                moved = existing
            }
            commitComposition()
            initial = moved
            medial = vowel
        case (_, let current?, nil):
            if let combined = HangulJamo.vowelCombination[String([current, vowel])] {
                medial = combined
            } else {
                commitComposition()
                medial = vowel
            }
        case (_?, nil, _):
            medial = vowel
        default:
            commitComposition()
            medial = vowel
        }
    }
}

// MARK: - Steps

/// One visible state of the typing animation.
public struct JamoTypingStep: Equatable, Sendable {
    /// The text shown after this key.
    public var text: String
    /// The key that produced it.
    public var key: JamoTypingKey
}

public enum JamoTypingDecomposer {
    /// Every visible state while typing `text`, ending with `text` itself.
    /// Commits (which do not change the text) are not reported as steps.
    public static func steps(for text: String) -> [JamoTypingStep] {
        var automaton = HangulInputAutomaton()
        var steps: [JamoTypingStep] = []
        var target = ""
        for character in text {
            target.append(character)
            let keys = JamoTypingKeySequence.keys(for: character)
            var trial = automaton
            var trialSteps: [JamoTypingStep] = []
            for key in keys {
                trial.press(key)
                trialSteps.append(JamoTypingStep(text: trial.text, key: key))
            }
            if trial.text != target {
                // The keys joined the previous syllable (가 + ㄱ → 각). Type
                // the character after ending the composition instead.
                trial = automaton
                trial.press(.commit)
                trialSteps = []
                for key in keys {
                    trial.press(key)
                    trialSteps.append(JamoTypingStep(text: trial.text, key: key))
                }
            }
            automaton = trial
            steps += trialSteps
        }
        if let last = steps.last, last.text != text {
            // Unreachable for well-formed input; never show a wrong final line.
            steps.append(JamoTypingStep(text: text, key: .commit))
        }
        return steps
    }
}

// MARK: - Rhythm

/// The built-in typing rhythm. Durations are in seconds before the speed
/// multiplier is applied.
public struct JamoTypingRhythm: Equatable, Sendable {
    /// Time per key.
    public var keyInterval: Double
    /// Extra time before the key after a space.
    public var wordBoundaryPause: Double
    /// Extra time after punctuation.
    public var punctuationPause: Double
    /// Factor for a key that repeats the previous key (ㅋㅋㅋ, !!!).
    public var repeatedKeyFactor: Double
    /// Larger is faster. 1 is the default speed.
    public var speed: Double
    /// Share of the cue that the typing may use; the finished line holds for
    /// the rest.
    public var maximumTypingShare: Double

    public init(
        keyInterval: Double = 0.11,
        wordBoundaryPause: Double = 0.22,
        punctuationPause: Double = 0.18,
        repeatedKeyFactor: Double = 0.55,
        speed: Double = 1,
        maximumTypingShare: Double = 0.8
    ) {
        self.keyInterval = keyInterval
        self.wordBoundaryPause = wordBoundaryPause
        self.punctuationPause = punctuationPause
        self.repeatedKeyFactor = repeatedKeyFactor
        self.speed = speed
        self.maximumTypingShare = maximumTypingShare
    }

    public static let standard = JamoTypingRhythm()

    /// Seconds from each step to the next, before fitting to a cue.
    func intervals(for steps: [JamoTypingStep]) -> [Double] {
        let speed = max(speed, 0.05)
        return steps.indices.map { index in
            var interval = keyInterval
            if index > 0 {
                let previous = steps[index - 1].key
                if previous == steps[index].key { interval *= repeatedKeyFactor }
                if previous.isWordBoundary { interval += wordBoundaryPause }
                if previous.isPunctuation { interval += punctuationPause }
            }
            return interval / speed
        }
    }
}

// MARK: - Cumulative cues

/// One cumulative cue of the typing effect: frames are half-open
/// `[startFrame, endFrame)` on the caption's own frame grid.
public struct JamoTypingCue: Equatable, Sendable {
    public var startFrame: Int
    public var endFrame: Int
    public var text: String

    public init(startFrame: Int, endFrame: Int, text: String) {
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.text = text
    }
}

public enum JamoTypingCuePlanner {
    /// Splits one caption `[startFrame, endFrame)` into contiguous cumulative
    /// cues. The cues cover the caption exactly, and the last one shows the
    /// full line. When there are more states than frames, intermediate
    /// states are dropped evenly; the full line is never dropped.
    public static func cues(
        text: String,
        startFrame: Int,
        endFrame: Int,
        fps: Double,
        rhythm: JamoTypingRhythm = .standard
    ) -> [JamoTypingCue] {
        guard endFrame > startFrame else { return [] }
        let steps = visibleSteps(for: text)
        guard steps.count > 1, fps > 0 else {
            return [JamoTypingCue(startFrame: startFrame, endFrame: endFrame, text: text)]
        }
        let frameCount = endFrame - startFrame
        // The final state needs at least one frame of its own.
        let typingFrameBudget = max(0, Int((Double(frameCount) * rhythm.maximumTypingShare).rounded(.down)))
        let kept = thinned(steps, toAtMost: max(1, min(typingFrameBudget, frameCount - 1) + 1))
        guard kept.count > 1 else {
            return [JamoTypingCue(startFrame: startFrame, endFrame: endFrame, text: text)]
        }

        // Onset of each kept state in seconds from the caption start.
        let intervals = rhythm.intervals(for: kept)
        var onsets: [Double] = [0]
        for index in 1..<kept.count {
            onsets.append(onsets[index - 1] + intervals[index])
        }
        let typingSeconds = onsets.last ?? 0
        let availableSeconds = Double(typingFrameBudget) / fps
        let scale = typingSeconds > availableSeconds && typingSeconds > 0 ? availableSeconds / typingSeconds : 1

        // Quantize onsets to frames, strictly increasing, inside the budget.
        // `kept.count - 1 <= lastOnsetOffset` by construction, so the bounds
        // always leave one frame per remaining state.
        let lastOnsetOffset = min(typingFrameBudget, frameCount - 1)
        var onsetFrames: [Int] = []
        for (index, onset) in onsets.enumerated() {
            var frame = startFrame + Int((onset * scale * fps).rounded())
            if let previous = onsetFrames.last { frame = max(frame, previous + 1) }
            let remainingStates = kept.count - 1 - index
            frame = min(frame, startFrame + lastOnsetOffset - remainingStates)
            onsetFrames.append(frame)
        }
        onsetFrames[0] = startFrame

        return kept.indices.map { index in
            JamoTypingCue(
                startFrame: onsetFrames[index],
                endFrame: index + 1 < kept.count ? onsetFrames[index + 1] : endFrame,
                text: kept[index].text
            )
        }
    }

    /// Steps with a visibly different text. A space shows nothing new, so it
    /// is folded into the next state; its pause stays in the rhythm.
    static func visibleSteps(for text: String) -> [JamoTypingStep] {
        var result: [JamoTypingStep] = []
        var pendingBoundary: JamoTypingKey?
        for step in JamoTypingDecomposer.steps(for: text) {
            if step.key.isWordBoundary {
                pendingBoundary = step.key
                continue
            }
            if let last = result.last, last.text == step.text { continue }
            if pendingBoundary != nil, !result.isEmpty {
                // Keep the boundary pause: mark the previous key as a space.
                result[result.count - 1].key = .literal(" ")
                pendingBoundary = nil
            }
            result.append(step)
        }
        if result.last?.text != text {
            result.append(JamoTypingStep(text: text, key: .commit))
        }
        return result
    }

    static func thinned(_ steps: [JamoTypingStep], toAtMost limit: Int) -> [JamoTypingStep] {
        guard steps.count > limit, limit >= 2 else {
            return limit < 2 ? Array(steps.suffix(1)) : steps
        }
        let last = steps.count - 1
        return (0..<limit).map { index in
            steps[Int((Double(index) * Double(last) / Double(limit - 1)).rounded())]
        }
    }
}
