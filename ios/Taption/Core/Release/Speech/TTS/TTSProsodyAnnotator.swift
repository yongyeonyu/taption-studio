import Foundation

/// N11 — punctuation-driven prosody. A plain AVSpeechUtterance applies one pitch
/// and rate to its whole string, so we split text into sentences and give each a
/// profile from its terminal punctuation: questions rise, exclamations punch,
/// ellipses trail off with a longer pause. Splitting also yields natural
/// inter-sentence pauses that a single utterance would run together.
public nonisolated struct TTSProsodyProfile: Equatable, Sendable {
    public var pitchMultiplier: Float
    public var rateMultiplier: Float
    public var postUtteranceDelay: TimeInterval

    public init(pitchMultiplier: Float = 1.0, rateMultiplier: Float = 1.0, postUtteranceDelay: TimeInterval = 0) {
        self.pitchMultiplier = pitchMultiplier
        self.rateMultiplier = rateMultiplier
        self.postUtteranceDelay = postUtteranceDelay
    }

    public static let neutral = TTSProsodyProfile()
}

public nonisolated enum TTSSentenceKind: Equatable, Sendable {
    case statement   // .  or none
    case question    // ?
    case exclamation // !
    case trailing    // …  or ...

    public var profile: TTSProsodyProfile {
        switch self {
        case .statement:
            return TTSProsodyProfile(pitchMultiplier: 1.0, rateMultiplier: 1.0, postUtteranceDelay: 0.12)
        case .question:
            return TTSProsodyProfile(pitchMultiplier: 1.12, rateMultiplier: 0.98, postUtteranceDelay: 0.18)
        case .exclamation:
            return TTSProsodyProfile(pitchMultiplier: 1.10, rateMultiplier: 1.04, postUtteranceDelay: 0.16)
        case .trailing:
            return TTSProsodyProfile(pitchMultiplier: 0.94, rateMultiplier: 0.94, postUtteranceDelay: 0.32)
        }
    }
}

public nonisolated struct TTSProsodySentence: Equatable, Sendable {
    public let text: String
    public let kind: TTSSentenceKind

    public init(text: String, kind: TTSSentenceKind) {
        self.text = text
        self.kind = kind
    }
}

public nonisolated enum TTSProsodyAnnotator {
    // Terminal punctuation, ASCII + full-width CJK variants.
    private static let questionMarks: Set<Character> = ["?", "\u{FF1F}"]              // ? ？
    private static let exclamationMarks: Set<Character> = ["!", "\u{FF01}"]           // ! ！
    private static let statementMarks: Set<Character> = [".", "\u{3002}", "\u{FF0E}"] // . 。 ．
    private static let ellipsis: Character = "\u{2026}"                                // …

    /// Split `text` into sentences, each tagged with its intonation kind.
    /// Consecutive terminal punctuation (e.g. "?!", "...") collapses into one
    /// boundary, classified by precedence: ellipsis → question → exclamation →
    /// statement.
    public static func sentences(in text: String) -> [TTSProsodySentence] {
        var result: [TTSProsodySentence] = []
        var buffer = ""
        var runMarks: [Character] = []

        func isTerminal(_ ch: Character) -> Bool {
            ch == ellipsis || questionMarks.contains(ch) || exclamationMarks.contains(ch) || statementMarks.contains(ch)
        }

        func flush() {
            let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            defer { buffer = ""; runMarks = [] }
            guard !trimmed.isEmpty else { return }
            result.append(TTSProsodySentence(text: trimmed, kind: classify(runMarks, raw: trimmed)))
        }

        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            buffer.append(ch)
            if isTerminal(ch) {
                runMarks.append(ch)
                // Consume any immediately following terminal punctuation into the run.
                var j = i + 1
                while j < chars.count, isTerminal(chars[j]) {
                    buffer.append(chars[j])
                    runMarks.append(chars[j])
                    j += 1
                }
                flush()
                i = j
            } else {
                i += 1
            }
        }
        flush() // trailing text with no terminal punctuation
        return result
    }

    private static func classify(_ marks: [Character], raw: String) -> TTSSentenceKind {
        // Detect an ASCII "..." run of ≥3 dots as an ellipsis.
        let dotRun = marks.filter { $0 == "." }.count
        if marks.contains(ellipsis) || dotRun >= 3 { return .trailing }
        if marks.contains(where: questionMarks.contains) { return .question }
        if marks.contains(where: exclamationMarks.contains) { return .exclamation }
        return .statement
    }

    /// Build per-sentence synthesis requests from `base`, applying each sentence's
    /// prosody profile. When `text` has a single (or no) sentence boundary this
    /// returns one request. Empty input returns an empty array.
    public static func annotatedRequests(text: String, base: TTSSynthesisRequest) -> [TTSSynthesisRequest] {
        let parsed = sentences(in: text)
        guard !parsed.isEmpty else { return [] }
        return parsed.map { sentence in
            let profile = sentence.kind.profile
            return TTSSynthesisRequest(
                text: sentence.text,
                voiceID: base.voiceID,
                languageBCP47: base.languageBCP47,
                rate: base.rate * profile.rateMultiplier,
                pitchMultiplier: base.pitchMultiplier * profile.pitchMultiplier,
                volume: base.volume,
                preUtteranceDelay: base.preUtteranceDelay,
                postUtteranceDelay: base.postUtteranceDelay + profile.postUtteranceDelay
            )
        }
    }
}
