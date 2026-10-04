import Foundation
import TaptionFileSupportKit

/// One term-correction rule from the 단어교정노트 (word correction note):
/// replace `from` with `to` wherever it matches, within an optional language
/// scope. Rules are content-portable; `id` is a local runtime identity and is
/// intentionally NOT part of the serialized form (import/export dedupe uses
/// `contentKey`).
public nonisolated struct WordCorrectionRule: Codable, Equatable, Sendable, Identifiable {
    public nonisolated enum Match: String, Codable, Sendable, CaseIterable {
        /// The whole (trimmed) text equals `from`.
        case exact
        /// `from` occurs as a whole word (not flanked by Unicode letters/digits,
        /// so it works for both space-delimited and Hangul-run words).
        case word
        /// `from` occurs anywhere as a substring.
        case contains
    }

    public let id: UUID
    public var from: String
    public var to: String
    public var match: Match
    public var caseSensitive: Bool
    /// ISO 639-3 lowercase (e.g. "kor"); nil applies to every language.
    public var scopeLanguage: String?
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        from: String,
        to: String,
        match: Match = .word,
        caseSensitive: Bool = false,
        scopeLanguage: String? = nil,
        enabled: Bool = true
    ) {
        self.id = id
        self.from = from
        self.to = to
        self.match = match
        self.caseSensitive = caseSensitive
        self.scopeLanguage = scopeLanguage
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case from, to, match, caseSensitive, scopeLanguage, enabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = UUID()
        from = try container.decode(String.self, forKey: .from)
        to = try container.decode(String.self, forKey: .to)
        match = try container.decodeIfPresent(Match.self, forKey: .match) ?? .word
        caseSensitive = try container.decodeIfPresent(Bool.self, forKey: .caseSensitive) ?? false
        scopeLanguage = try container.decodeIfPresent(String.self, forKey: .scopeLanguage)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    /// Content identity for dedupe/merge — everything the serialized form carries
    /// (so two rules that differ only by runtime `id` collapse).
    public var contentKey: String {
        "\(match.rawValue)|\(caseSensitive ? "cs" : "ci")|\(scopeLanguage ?? "*")|\(from)"
    }

    /// Normalized `scopeLanguage` for matching against a text language.
    public func applies(toLanguage language: String?) -> Bool {
        guard enabled else { return false }
        guard let scope = scopeLanguage, !scope.isEmpty else { return true }
        guard let language, !language.isEmpty else { return false }
        return WordCorrectionLearningPolicy.languageKey(scope)
            == WordCorrectionLearningPolicy.languageKey(language)
    }
}

/// A versioned, importable/exportable collection of correction rules — the same
/// versioned + import/export + fail-closed shape as the policy bundles.
public nonisolated struct WordCorrectionNote: Codable, Equatable, Sendable {
    public static let schema = "taption.word_correction_note.v1"

    public var schemaVersion: String
    /// Semantic version of THIS note's content (owner/user bumps on change).
    public var noteVersion: String
    /// Primary language scope for the note as a whole; nil = mixed/all.
    public var language: String?
    /// Provenance: "user", "owner", or an imported source identifier.
    public var source: String
    public var rules: [WordCorrectionRule]

    public init(
        schemaVersion: String = WordCorrectionNote.schema,
        noteVersion: String = "1.0.0",
        language: String? = nil,
        source: String = "user",
        rules: [WordCorrectionRule] = []
    ) {
        self.schemaVersion = schemaVersion
        self.noteVersion = noteVersion
        self.language = language
        self.source = source
        self.rules = rules
    }

    public var isSchemaValid: Bool { schemaVersion == WordCorrectionNote.schema }

    /// Enabled rules that apply to `language`, ordered for deterministic
    /// application: most specific match first (exact → word → contains), then
    /// longest `from` first so a short `contains` never shadows a longer word.
    public func applicableRules(forLanguage language: String?) -> [WordCorrectionRule] {
        rules
            .filter { $0.applies(toLanguage: language) }
            .sorted { lhs, rhs in
                if lhs.match != rhs.match {
                    return Self.matchRank(lhs.match) < Self.matchRank(rhs.match)
                }
                if lhs.from.count != rhs.from.count {
                    return lhs.from.count > rhs.from.count
                }
                return lhs.from < rhs.from
            }
    }

    private static func matchRank(_ match: WordCorrectionRule.Match) -> Int {
        switch match {
        case .exact: return 0
        case .word: return 1
        case .contains: return 2
        }
    }

    // MARK: - Import / export

    public func exportedJSON() throws -> Data {
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySortedUnescaped)
        return try encoder.encode(self)
    }

    public static func imported(from data: Data) throws -> WordCorrectionNote {
        let note = try JSONDecoder().decode(WordCorrectionNote.self, from: data)
        guard note.isSchemaValid else {
            throw WordCorrectionNoteError.unsupportedSchema(note.schemaVersion)
        }
        return note
    }

    /// Merges `other`'s rules into this note, keeping the existing rule on a
    /// content-key collision (fail-closed: an import never silently overwrites a
    /// local rule). Returns the merged note.
    public func merging(_ other: WordCorrectionNote) -> WordCorrectionNote {
        var merged = self
        var seen = Set(rules.map(\.contentKey))
        for rule in other.rules where !seen.contains(rule.contentKey) {
            merged.rules.append(rule)
            seen.insert(rule.contentKey)
        }
        return merged
    }
}

public nonisolated enum WordCorrectionNoteError: Error, Equatable, Sendable {
    case unsupportedSchema(String)
}
