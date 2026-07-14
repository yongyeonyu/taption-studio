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
    }
    public let kind: Kind
    public let observed: Double
    public let limit: Double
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
        if duration > 0 {
            let cps = Double(chars) / duration
            if cps > policy.maxCPS + 1e-9 {
                findings.append(.init(kind: .tooFast, observed: (cps * 100).rounded() / 100, limit: policy.maxCPS))
            }
            if duration + 1e-9 < policy.minDurationSec {
                findings.append(.init(kind: .tooShortDuration, observed: duration, limit: policy.minDurationSec))
            }
        }
        let lines = LearnedSubtitleStatisticsAggregator.lineCount(text)
        if lines > policy.maxDisplayLines {
            findings.append(.init(kind: .tooManyLines, observed: Double(lines), limit: Double(policy.maxDisplayLines)))
        }
        return findings
    }
}
