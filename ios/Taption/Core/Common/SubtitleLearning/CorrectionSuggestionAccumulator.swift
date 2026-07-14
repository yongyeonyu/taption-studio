import Foundation

/// Learns candidate correction rules from the user's repeated edits (idea A).
/// When the same single-word substitution recurs across edits (e.g. STT keeps
/// mis-hearing a name and the user keeps fixing it the same way), it becomes a
/// suggested `WordCorrectionRule`. Pure, deterministic, Codable so observation
/// counts persist across sessions. Learns from text-only edits.
public nonisolated struct CorrectionSuggestionAccumulator: Codable, Equatable, Sendable {
    static let maximumObservationKeys = 4_096

    /// key = "from\u{1}to" → observed count.
    public private(set) var counts: [String: Int]
    /// Explicit user rejections survive future edits and app launches.
    public private(set) var dismissedKeys: Set<String>

    public init() {
        counts = [:]
        dismissedKeys = []
    }

    private enum CodingKeys: String, CodingKey {
        case counts
        case dismissedKeys
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        counts = try container.decodeIfPresent([String: Int].self, forKey: .counts) ?? [:]
        dismissedKeys = try container.decodeIfPresent(Set<String>.self, forKey: .dismissedKeys) ?? []
        counts = counts.filter { $0.value > 0 && !dismissedKeys.contains($0.key) }
        trimObservationKeysIfNeeded()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(counts, forKey: .counts)
        try container.encode(dismissedKeys, forKey: .dismissedKeys)
    }

    /// Records one text edit. Word-diffs `before` vs `after`; only clean 1:1
    /// same-length substitutions are counted (insert/delete diffs are too noisy
    /// to learn from and are ignored).
    public mutating func record(before: String, after: String) {
        for (from, to) in Self.substitutions(before: before, after: after) {
            let key = Self.key(from: from, to: to)
            guard !dismissedKeys.contains(key) else { continue }
            counts[key, default: 0] += 1
            trimObservationKeysIfNeeded()
        }
    }

    /// Substitutions seen at least `minOccurrences` times that are NOT already
    /// covered by `existingNote`, as suggested rules scoped to `language`,
    /// most-frequent first.
    public func suggestions(
        minOccurrences: Int = 2,
        existingNote: WordCorrectionNote,
        language: String? = nil
    ) -> [WordCorrectionRule] {
        let existing = Set(existingNote.rules.map(\.contentKey))
        return counts
            .filter { $0.value >= minOccurrences }
            .compactMap { entry -> (rule: WordCorrectionRule, count: Int)? in
                let parts = entry.key.split(separator: "\u{1}", maxSplits: 1, omittingEmptySubsequences: false)
                guard parts.count == 2 else { return nil }
                let rule = WordCorrectionRule(
                    from: String(parts[0]),
                    to: String(parts[1]),
                    match: .word,
                    caseSensitive: false,
                    scopeLanguage: language?.lowercased()
                )
                guard !existing.contains(rule.contentKey) else { return nil }
                return (rule, entry.value)
            }
            .sorted { $0.count > $1.count || ($0.count == $1.count && $0.rule.from < $1.rule.from) }
            .map(\.rule)
    }

    /// Drops a substitution the user rejected, so it is not suggested again.
    public mutating func dismiss(from: String, to: String) {
        let key = Self.key(from: from, to: to)
        counts[key] = nil
        dismissedKeys.insert(key)
    }

    private mutating func trimObservationKeysIfNeeded() {
        while counts.count > Self.maximumObservationKeys {
            guard let victim = counts.min(by: { lhs, rhs in
                lhs.value < rhs.value || (lhs.value == rhs.value && lhs.key > rhs.key)
            })?.key else {
                return
            }
            counts[victim] = nil
        }
    }

    // MARK: - Word diff

    static func key(from: String, to: String) -> String { "\(from)\u{1}\(to)" }

    static func substitutions(before: String, after: String) -> [(from: String, to: String)] {
        let beforeWords = before.split(whereSeparator: \.isWhitespace).map(String.init)
        let afterWords = after.split(whereSeparator: \.isWhitespace).map(String.init)
        guard beforeWords.count == afterWords.count, !beforeWords.isEmpty else { return [] }
        var result: [(String, String)] = []
        for (b, a) in zip(beforeWords, afterWords) where b != a {
            let from = trimPunctuation(b)
            let to = trimPunctuation(a)
            guard !from.isEmpty, !to.isEmpty, from != to else { continue }
            result.append((from, to))
        }
        return result
    }

    private static func trimPunctuation(_ word: String) -> String {
        word.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols))
    }
}
