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
    /// Legacy counts remain readable, but only provenance-backed cue IDs can
    /// meet the threshold for automatic registration.
    private var observedCueIDs: [String: Set<String>]
    private var contexts: [String: String]
    private var hiddenCurrentKeys: Set<String>
    private(set) var revision: Int

    public init() {
        counts = [:]
        dismissedKeys = []
        observedCueIDs = [:]
        contexts = [:]
        hiddenCurrentKeys = []
        revision = 0
    }

    private enum CodingKeys: String, CodingKey {
        case counts
        case dismissedKeys
        case observedCueIDs, contexts, hiddenCurrentKeys, revision
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        counts = try container.decodeIfPresent([String: Int].self, forKey: .counts) ?? [:]
        dismissedKeys = try container.decodeIfPresent(Set<String>.self, forKey: .dismissedKeys) ?? []
        observedCueIDs = try container.decodeIfPresent([String: Set<String>].self, forKey: .observedCueIDs) ?? [:]
        contexts = try container.decodeIfPresent([String: String].self, forKey: .contexts) ?? [:]
        hiddenCurrentKeys = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenCurrentKeys) ?? []
        revision = try container.decodeIfPresent(Int.self, forKey: .revision) ?? 0
        counts = counts.filter { $0.value > 0 && !dismissedKeys.contains($0.key) }
        trimObservationKeysIfNeeded()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(counts, forKey: .counts)
        try container.encode(dismissedKeys, forKey: .dismissedKeys)
        try container.encode(observedCueIDs, forKey: .observedCueIDs)
        try container.encode(contexts, forKey: .contexts)
        try container.encode(hiddenCurrentKeys, forKey: .hiddenCurrentKeys)
        try container.encode(revision, forKey: .revision)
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
        let legacy = counts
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
            .filter { !hiddenCurrentKeys.contains(Self.key(from: $0.from, to: $0.to)) }
        let proven = candidates(minOccurrences: minOccurrences, existingNote: existingNote, language: language).map(\.rule)
        var seen = Set<String>()
        return (proven + legacy).filter { seen.insert($0.contentKey).inserted }
    }

    mutating func record(_ observation: WordCorrectionLearningObservation) {
        for pair in WordCorrectionLearningPolicy.substitutions(before: observation.before, after: observation.after) {
            let key = Self.scopedKey(from: pair.from, to: pair.to, language: observation.language)
            if observedCueIDs[key, default: []].count < 64 {
                observedCueIDs[key, default: []].insert(observation.cueIdentity)
            }
            contexts[key] = String(observation.before.prefix(300))
            hiddenCurrentKeys.remove(key)
            hiddenCurrentKeys.remove(Self.key(from: pair.from, to: pair.to))
            revision = revision == Int.max ? 0 : revision + 1
        }
        while observedCueIDs.count > Self.maximumObservationKeys {
            guard let key = observedCueIDs.keys.sorted().first else { break }
            observedCueIDs[key] = nil
            contexts[key] = nil
            hiddenCurrentKeys.remove(key)
        }
    }

    func candidates(minOccurrences: Int = 3, existingNote: WordCorrectionNote,
                    language: String?) -> [WordCorrectionLearningCandidate] {
        let scope = WordCorrectionLearningPolicy.languageKey(language)
        return observedCueIDs.keys.sorted().compactMap { key in
            guard !hiddenCurrentKeys.contains(key),
                  (observedCueIDs[key]?.count ?? 0) >= minOccurrences else { return nil }
            let parts = key.components(separatedBy: "\u{1}")
            guard parts.count == 3, scope == nil || parts[0] == scope else { return nil }
            let rule = WordCorrectionRule(from: parts[1], to: parts[2], match: .word,
                                          scopeLanguage: parts[0].isEmpty ? nil : parts[0])
            guard WordCorrectionLearningPolicy.canAdd(rule, to: existingNote) else { return nil }
            return WordCorrectionLearningCandidate(rule: rule, context: contexts[key] ?? "", revision: revision)
        }
    }

    mutating func dismissCurrent(_ rules: [WordCorrectionRule]) {
        // Suggestions show one replacement per source word. Hide its current
        // alternatives too, so dismissing the row cannot immediately reveal
        // another replacement from the same stored history.
        let sources = Set(rules.map(\.from))
        let allLanguageSources = Set(rules.filter { $0.scopeLanguage == nil }.map(\.from))
        let scopedSources = Set(rules.map {
            "\(WordCorrectionLearningPolicy.languageKey($0.scopeLanguage) ?? "")\u{1}\($0.from)"
        })
        for key in counts.keys {
            let parts = key.components(separatedBy: "\u{1}")
            if parts.count == 2, sources.contains(parts[0]) {
                hiddenCurrentKeys.insert(key)
            }
        }
        for key in observedCueIDs.keys {
            let parts = key.components(separatedBy: "\u{1}")
            guard parts.count == 3 else { continue }
            if allLanguageSources.contains(parts[1])
                || scopedSources.contains("\(parts[0])\u{1}\(parts[1])") {
                hiddenCurrentKeys.insert(key)
            }
        }
        for rule in rules {
            hiddenCurrentKeys.insert(Self.scopedKey(from: rule.from, to: rule.to, language: rule.scopeLanguage))
            hiddenCurrentKeys.insert(Self.key(from: rule.from, to: rule.to))
        }
        revision = revision == Int.max ? 0 : revision + 1
    }

    private static func scopedKey(from: String, to: String, language: String?) -> String {
        "\(WordCorrectionLearningPolicy.languageKey(language) ?? "")\u{1}\(from)\u{1}\(to)"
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
