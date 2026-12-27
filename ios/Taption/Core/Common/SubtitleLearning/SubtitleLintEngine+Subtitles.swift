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
        includeAdjacentDuplicates: Bool = true,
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
        if includeAdjacentDuplicates {
            for (id, finding) in adjacentDuplicates(in: inputs) {
                result[id, default: []].append(finding)
            }
        }
        return result
    }

    /// Score one contiguous run against each caption separately. Never add both neighbours.
    nonisolated static func adjacentDuplicates(
        in inputs: [SubtitleLintInput]
    ) -> [UUID: SubtitleLintFinding] {
        var result: [UUID: SubtitleLintFinding] = [:]
        var previous: (id: UUID, key: [Character])?
        for input in inputs where !input.isGap && !isTextArt(input.text) {
            let key = Array(SubtitleDocumentDeduplicationPolicy.normalizedComparisonKey(input.text))
            guard !key.isEmpty else { continue }
            if let previous {
                let matched = longestSharedRun(previous.key, key)
                for (id, count) in [(previous.id, previous.key.count), (input.id, key.count)]
                    where matched * 5 >= count * 4 {
                    let ratio = Double(matched) / Double(count)
                    if ratio > (result[id]?.observed ?? 0) {
                        result[id] = SubtitleLintFinding(
                            kind: .adjacentDuplicate, observed: ratio, limit: 0.8
                        )
                    }
                }
            }
            previous = (input.id, key)
        }
        return result
    }

    private nonisolated static func longestSharedRun(_ a: [Character], _ b: [Character]) -> Int {
        if a == b { return a.count }
        var lengths = Array(repeating: 0, count: b.count + 1)
        var best = 0
        for character in a {
            for j in b.indices.reversed() {
                lengths[j + 1] = character == b[j] ? lengths[j] + 1 : 0
                best = max(best, lengths[j + 1])
            }
        }
        return best
    }
}
