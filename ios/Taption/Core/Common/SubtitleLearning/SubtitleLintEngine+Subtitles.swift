import Foundation

// Document-level lint adapter over the app subtitle model.
public extension SubtitleLintEngine {
    static func lint(_ segment: SubtitleSegment, policy: FittedPackagingPolicy) -> [SubtitleLintFinding] {
        guard !segment.isGap else { return [] }
        return lint(text: segment.text, duration: max(0, segment.end - segment.start), policy: policy)
    }

    /// Lints a whole document; returns only segments with at least one finding.
    static func lintDocument(
        _ segments: [SubtitleSegment],
        policy: FittedPackagingPolicy
    ) -> [UUID: [SubtitleLintFinding]] {
        var result: [UUID: [SubtitleLintFinding]] = [:]
        for segment in segments where !segment.isGap {
            let findings = lint(segment, policy: policy)
            if !findings.isEmpty { result[segment.id] = findings }
        }
        return result
    }
}
