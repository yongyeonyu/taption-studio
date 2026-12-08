import Foundation
import TaptionSubtitlePolicy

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
        policy: FittedPackagingPolicy,
        linguisticRules: Set<SubtitleLinguisticWarningPolicy.Rule> =
            SubtitleLinguisticWarningPolicy.Rule.defaultEnabled
    ) -> [UUID: [SubtitleLintFinding]] {
        var result: [UUID: [SubtitleLintFinding]] = [:]
        // Owner (build 38): 끝말 잘림 is a property of a *pair* of captions, so
        // the linguistic pass runs here — where the neighbour is known — and
        // not in the single-caption packaging lint that learning guidance
        // shares. One forward scan keeps the whole pass linear.
        var nextNonGapText: [String?] = Array(repeating: nil, count: inputs.count)
        var following: String?
        for index in inputs.indices.reversed() {
            nextNonGapText[index] = following
            if !inputs[index].isGap { following = inputs[index].text }
        }
        for (index, input) in inputs.enumerated() {
            guard !input.isGap else { continue }
            var findings = lint(text: input.text, duration: input.duration, policy: policy)
            if !isTextArt(input.text) {
                findings.append(
                    contentsOf: SubtitleLinguisticWarningPolicy.findings(
                        text: input.text,
                        nextText: nextNonGapText[index],
                        rules: linguisticRules
                    ).map(SubtitleLintFinding.init)
                )
            }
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
