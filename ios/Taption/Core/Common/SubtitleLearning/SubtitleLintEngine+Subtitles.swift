import Foundation

nonisolated struct SubtitleLintInput: Sendable {
    let id: UUID
    let text: String
    let duration: TimeInterval
}

// Document-level lint adapter over the app subtitle model.
extension SubtitleLintEngine {
    static func inputs(for segments: ArraySlice<SubtitleSegment>) -> [SubtitleLintInput] {
        segments.compactMap { segment in
            guard !segment.isGap else { return nil }
            return SubtitleLintInput(
                id: segment.id,
                text: segment.text,
                duration: max(0, segment.end - segment.start)
            )
        }
    }

    static func inputs(for segments: [SubtitleSegment]) -> [SubtitleLintInput] {
        inputs(for: segments[segments.indices])
    }

    static func lint(_ segment: SubtitleSegment, policy: FittedPackagingPolicy) -> [SubtitleLintFinding] {
        guard !segment.isGap else { return [] }
        return lint(text: segment.text, duration: max(0, segment.end - segment.start), policy: policy)
    }

    /// Lints a whole document; returns only segments with at least one finding.
    static func lintDocument(
        _ segments: [SubtitleSegment],
        policy: FittedPackagingPolicy
    ) -> [UUID: [SubtitleLintFinding]] {
        lintDocument(inputs(for: segments), policy: policy)
    }

    nonisolated static func lintDocument(
        _ inputs: [SubtitleLintInput],
        policy: FittedPackagingPolicy
    ) -> [UUID: [SubtitleLintFinding]] {
        var result: [UUID: [SubtitleLintFinding]] = [:]
        for input in inputs {
            let findings = lint(text: input.text, duration: input.duration, policy: policy)
            if !findings.isEmpty { result[input.id] = findings }
        }
        return result
    }
}
