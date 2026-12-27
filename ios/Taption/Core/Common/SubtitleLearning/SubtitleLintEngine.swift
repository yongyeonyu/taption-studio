import Foundation
import TaptionSubtitleLearningKit
import TaptionSubtitlePolicy

/// Live caption linter (idea C): checks a caption against the active packaging
/// policy (the user's own learned targets, or the built-in) and reports
/// readability violations the editor can highlight. Pure text/duration logic;
/// the highlighting UI is separate.
public nonisolated struct SubtitleLintFinding: Equatable, Sendable {
    public nonisolated enum Kind: String, Sendable {
        case tooLong          // compact chars over the hard maximum
        case tooFast          // characters-per-second over the maximum
        case tooShortDuration // below the minimum on-screen duration
        case tooManyLines     // more display lines than allowed
        case wrapsOnCanvas
        case repeatedPhrase
        case adjacentDuplicate
        case bracketUsage
        case speakerDashFormat
        case lowConfidence
        case possibleMisspelling
        case possibleRecognitionError
        // Owner (build 38) linguistic rules. `evidence` names which signal
        // inside the rule fired, so the popup can say *why* instead of showing
        // one sentence for four different defects.
        case truncatedEnding          // 끝말 잘림/어색
        case anomalousWord            // 단어 이상
        case spellingError            // 맞춤법 틀림
    }
    public let kind: Kind
    public let observed: Double
    public let limit: Double
    public let detail: String?
    public let evidence: TaptionSubtitlePolicy.SubtitleLinguisticWarningPolicy.Evidence?

    public init(
        kind: Kind,
        observed: Double,
        limit: Double,
        detail: String? = nil,
        evidence: TaptionSubtitlePolicy.SubtitleLinguisticWarningPolicy.Evidence? = nil
    ) {
        self.kind = kind
        self.observed = observed
        self.limit = limit
        self.detail = detail
        self.evidence = evidence
    }

    /// Maps a pure-policy finding onto the editor's warning model.
    init(_ finding: SubtitleLinguisticWarningPolicy.Finding) {
        let kind: Kind
        switch finding.rule {
        case .truncatedEnding: kind = .truncatedEnding
        case .anomalousWord: kind = .anomalousWord
        case .spellingError: kind = .spellingError
        }
        self.init(
            kind: kind,
            observed: 1,
            limit: 0,
            detail: finding.sample,
            evidence: finding.evidence
        )
    }

    /// Owner (07-29) 2: the localizable reason shown in the warning popup.
    /// The copy and the number formatting live in
    /// `SubtitleWarningDetailFactory` so the sentence stays a catalog source
    /// template and the measured value travels beside it.
    var warningDetail: SubtitleWarningDetail {
        SubtitleWarningDetailFactory.detail(for: self)
    }

}

public nonisolated enum SubtitleLintEngine {
    public static func lint(
        text: String,
        duration: TimeInterval,
        policy: FittedPackagingPolicy
    ) -> [SubtitleLintFinding] {
        var findings: [SubtitleLintFinding] = []
        let chars = LearnedSubtitleStatisticsAggregator.compactCharCount(text)
        guard chars > 0 else { return findings }

        let isArt = isTextArt(text)
        if chars > policy.hardMaxCompactChars, !isArt {
            findings.append(.init(kind: .tooLong, observed: Double(chars), limit: Double(policy.hardMaxCompactChars)))
        }
        if duration <= 0.5 + 1e-9 || duration + 1e-9 < policy.minDurationSec {
            findings.append(.init(kind: .tooShortDuration, observed: duration, limit: max(0.5, policy.minDurationSec)))
        }
        // Text art is a picture: the rules for prose (length, reading speed,
        // line count, brackets, repeats, dashes) do not describe it. Only the
        // on-screen time still matters (`ART1125A01`).
        if isArt { return findings }
        if duration > 0 {
            let cps = Double(chars) / duration
            if cps > policy.maxCPS + 1e-9 {
                findings.append(.init(kind: .tooFast, observed: (cps * 100).rounded() / 100, limit: policy.maxCPS))
            }
        }
        let lines = LearnedSubtitleStatisticsAggregator.lineCount(text)
        if lines > policy.maxDisplayLines {
            findings.append(.init(kind: .tooManyLines, observed: Double(lines), limit: Double(policy.maxDisplayLines)))
        }
        if containsBracket(text) {
            findings.append(.init(kind: .bracketUsage, observed: 1, limit: 0))
        }
        if containsRepeatedPhrase(text) {
            findings.append(.init(kind: .repeatedPhrase, observed: 1, limit: 0))
        }
        if hasInvalidSpeakerDashFormat(text) {
            findings.append(.init(kind: .speakerDashFormat, observed: 1, limit: 0))
        }
        return findings
    }

    /// Whether `text` is a bundled text art, which the prose rules, the
    /// linguistic rules and the canvas-wrap warning all leave alone.
    static func isTextArt(_ text: String) -> Bool {
        FeaturePhoneArtPolicy.isArt(text)
    }

    /// A caption drawn on two or more rows is reported, except text art,
    /// which is several rows on purpose.
    static func reportsCanvasWrap(physicalLines: Int, text: String) -> Bool {
        physicalLines >= 2 && !isTextArt(text)
    }

    /// A bracket inside a bundled kaomoji such as `(＾▽＾)` is the picture
    /// itself, not a sound tag, so it is not reported (`KAO1125A01`).
    private static func containsBracket(_ text: String) -> Bool {
        func hasBracket(_ value: String) -> Bool {
            value.contains { "()[]{}".contains($0) }
        }
        guard hasBracket(text) else { return false }
        return hasBracket(KaomojiTextProtection.removingKaomoji(from: text))
    }

    /// Flags immediate phrase duplication. Space-delimited captions use three
    /// or more repeated words; compact CJK captions use eight or more repeated
    /// characters so short conversational echoes are not over-flagged.
    private static func containsRepeatedPhrase(_ text: String) -> Bool {
        let words = normalizedWords(text)
        if words.count >= 6 {
            for start in words.indices {
                let remaining = words.count - start
                guard remaining >= 6 else { break }
                for length in 3...(remaining / 2) {
                    if Array(words[start..<(start + length)])
                        == Array(words[(start + length)..<(start + length * 2)]) {
                        return true
                    }
                }
            }
        }

        let compact = normalizedComparisonText(text).replacingOccurrences(of: " ", with: "")
        guard compact.count >= 16 else { return false }
        let characters = Array(compact)
        for start in characters.indices {
            let remaining = characters.count - start
            guard remaining >= 16 else { break }
            for length in 8...(remaining / 2) {
                let phrase = Array(characters[start..<(start + length)])
                if Set(phrase).count >= 2,
                   phrase == Array(characters[(start + length)..<(start + length * 2)]) {
                    return true
                }
            }
        }
        return false
    }

    private static func hasInvalidSpeakerDashFormat(_ text: String) -> Bool {
        let dashTokens: Set<String> = ["-", "–", "—"]
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        if lines.contains(where: { line in
            line.components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty && dashTokens.contains($0) }
                .count >= 2
        }) {
            return true
        }

        guard lines.count >= 2 else { return false }
        let startsWithDash = lines.map { line in
            guard let first = line.components(separatedBy: .whitespaces).first(where: { !$0.isEmpty }) else {
                return false
            }
            return dashTokens.contains(first)
        }
        return startsWithDash.contains(true) && startsWithDash.contains(false)
    }

    static func normalizedComparisonText(_ text: String) -> String {
        normalizedWords(text).joined(separator: " ")
    }

    private static func normalizedWords(_ text: String) -> [String] {
        let scalars = text.lowercased().unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(String(scalar)) : " "
        }
        return String(scalars)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
    }
}
