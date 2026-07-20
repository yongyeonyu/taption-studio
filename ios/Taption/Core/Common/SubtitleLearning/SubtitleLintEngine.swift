import Foundation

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
    }
    public let kind: Kind
    public let observed: Double
    public let limit: Double
    public let detail: String?

    public init(
        kind: Kind,
        observed: Double,
        limit: Double,
        detail: String? = nil
    ) {
        self.kind = kind
        self.observed = observed
        self.limit = limit
        self.detail = detail
    }

    var warningMessage: String {
        switch kind {
        case .tooLong:
            return "Caption is too long (\(Int(observed))/\(Int(limit)) characters)."
        case .tooFast:
            return "Reading speed is too fast (\(observed)/\(limit) characters per second)."
        case .tooShortDuration:
            return "Caption duration is too short (\(formatted(observed))/\(formatted(limit)) seconds)."
        case .tooManyLines:
            return "Caption contains too many explicit lines (\(Int(observed))/\(Int(limit)))."
        case .wrapsOnCanvas:
            return "Caption wraps to \(Int(observed)) lines on the Canvas."
        case .repeatedPhrase:
            return "A phrase is repeated inside this caption."
        case .adjacentDuplicate:
            return "This caption duplicates the adjacent caption."
        case .bracketUsage:
            return "Caption contains a bracket or parenthesis."
        case .speakerDashFormat:
            return "Speaker dash formatting may be incorrect."
        case .lowConfidence:
            return "Speech recognition confidence is low."
        case .possibleMisspelling:
            if let detail, !detail.isEmpty {
                return "Possible misspelling: \(detail)"
            }
            return "Possible misspelling in a low-confidence caption."
        case .possibleRecognitionError:
            if let detail, !detail.isEmpty {
                return "Possible recognition error: \(detail)"
            }
            return "The on-device language model found a possible recognition error."
        }
    }

    private func formatted(_ value: Double) -> String {
        String(format: "%.2f", value)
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

        if chars > policy.hardMaxCompactChars {
            findings.append(.init(kind: .tooLong, observed: Double(chars), limit: Double(policy.hardMaxCompactChars)))
        }
        if duration + 1e-9 < policy.minDurationSec {
            findings.append(.init(kind: .tooShortDuration, observed: duration, limit: policy.minDurationSec))
        }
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

    private static func containsBracket(_ text: String) -> Bool {
        text.contains { "()[]{}".contains($0) }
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
