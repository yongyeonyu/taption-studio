import Foundation

nonisolated struct SubtitleLintInput: Sendable {
    let id: UUID
    let text: String
    let duration: TimeInterval
    let isGap: Bool
}

// Document-level lint adapter over the app subtitle model.
extension SubtitleLintEngine {
    static func inputs(for segments: ArraySlice<SubtitleSegment>) -> [SubtitleLintInput] {
        segments.map { segment in
            SubtitleLintInput(
                id: segment.id,
                text: segment.text,
                duration: max(0, segment.end - segment.start),
                isGap: segment.isGap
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
            guard !input.isGap else { continue }
            let findings = lint(text: input.text, duration: input.duration, policy: policy)
            if !findings.isEmpty { result[input.id] = findings }
        }
        guard inputs.count >= 2 else { return result }
        for index in 1..<inputs.count {
            let previous = inputs[index - 1]
            let current = inputs[index]
            guard !previous.isGap,
                  !current.isGap,
                  !previous.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  normalizedComparisonText(previous.text) == normalizedComparisonText(current.text) else {
                continue
            }
            let finding = SubtitleLintFinding(
                kind: .adjacentDuplicate,
                observed: 1,
                limit: 0
            )
            result[previous.id, default: []].append(finding)
            result[current.id, default: []].append(finding)
        }
        return result
    }
}
