import Foundation

/// N10 — one pronunciation entry from the 발음 교정 사전 (pronunciation dictionary):
/// how `term` should be *spoken* by TTS, without altering the displayed subtitle.
/// `ipa` (attached as IPA notation to the term's range) is preferred; `respelling`
/// (a phonetic substitution in the spoken string) is the fallback when a voice
/// ignores IPA. Same portable, id-not-serialized shape as `WordCorrectionRule`.
public nonisolated struct PronunciationRule: Codable, Equatable, Sendable, Identifiable {
    public enum Match: String, Codable, Sendable, CaseIterable {
        case exact
        case word
        case contains
    }

    public let id: UUID
    public var term: String
    /// IPA notation for `term` (preferred), e.g. "ˈtæpʃən". Empty = none.
    public var ipa: String
    /// Phonetic respelling used only when `ipa` is empty. Empty = none.
    public var respelling: String
    public var match: Match
    public var caseSensitive: Bool
    /// ISO 639-3 lowercase (e.g. "kor"); nil applies to every language.
    public var scopeLanguage: String?
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        term: String,
        ipa: String = "",
        respelling: String = "",
        match: Match = .word,
        caseSensitive: Bool = false,
        scopeLanguage: String? = nil,
        enabled: Bool = true
    ) {
        self.id = id
        self.term = term
        self.ipa = ipa
        self.respelling = respelling
        self.match = match
        self.caseSensitive = caseSensitive
        self.scopeLanguage = scopeLanguage
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case term, ipa, respelling, match, caseSensitive, scopeLanguage, enabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = UUID()
        term = try container.decode(String.self, forKey: .term)
        ipa = try container.decodeIfPresent(String.self, forKey: .ipa) ?? ""
        respelling = try container.decodeIfPresent(String.self, forKey: .respelling) ?? ""
        match = try container.decodeIfPresent(Match.self, forKey: .match) ?? .word
        caseSensitive = try container.decodeIfPresent(Bool.self, forKey: .caseSensitive) ?? false
        scopeLanguage = try container.decodeIfPresent(String.self, forKey: .scopeLanguage)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    /// Whether this rule attaches IPA (vs. respelling). IPA wins when present.
    public var usesIPA: Bool { !ipa.isEmpty }
    /// True when the rule carries a usable pronunciation.
    public var hasPronunciation: Bool { !ipa.isEmpty || !respelling.isEmpty }

    public var contentKey: String {
        "\(match.rawValue)|\(caseSensitive ? "cs" : "ci")|\(scopeLanguage ?? "*")|\(term)"
    }

    public func applies(toLanguage language: String?) -> Bool {
        guard enabled, hasPronunciation else { return false }
        guard let scope = scopeLanguage, !scope.isEmpty else { return true }
        guard let language, !language.isEmpty else { return false }
        return scope.caseInsensitiveCompare(language) == .orderedSame
    }
}

/// A versioned, importable/exportable pronunciation dictionary — same shape as
/// `WordCorrectionNote` so the editor can reuse the correction-note UI pattern.
public nonisolated struct PronunciationDictionary: Codable, Equatable, Sendable {
    public static let schema = "taption.pronunciation_dictionary.v1"

    public var schemaVersion: String
    public var dictionaryVersion: String
    public var language: String?
    public var source: String
    public var rules: [PronunciationRule]

    public init(
        schemaVersion: String = PronunciationDictionary.schema,
        dictionaryVersion: String = "1.0.0",
        language: String? = nil,
        source: String = "user",
        rules: [PronunciationRule] = []
    ) {
        self.schemaVersion = schemaVersion
        self.dictionaryVersion = dictionaryVersion
        self.language = language
        self.source = source
        self.rules = rules
    }

    public var isSchemaValid: Bool { schemaVersion == PronunciationDictionary.schema }

    /// Enabled rules applying to `language`, most-specific first (exact → word →
    /// contains), then longest term first so a short `contains` never shadows a
    /// longer word.
    public func applicableRules(forLanguage language: String?) -> [PronunciationRule] {
        rules
            .filter { $0.applies(toLanguage: language) }
            .sorted { lhs, rhs in
                if lhs.match != rhs.match {
                    return Self.matchRank(lhs.match) < Self.matchRank(rhs.match)
                }
                if lhs.term.count != rhs.term.count {
                    return lhs.term.count > rhs.term.count
                }
                return lhs.term < rhs.term
            }
    }

    private static func matchRank(_ match: PronunciationRule.Match) -> Int {
        switch match {
        case .exact: return 0
        case .word: return 1
        case .contains: return 2
        }
    }

    // MARK: - Import / export

    public func exportedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public static func imported(from data: Data) throws -> PronunciationDictionary {
        let dictionary = try JSONDecoder().decode(PronunciationDictionary.self, from: data)
        guard dictionary.isSchemaValid else {
            throw PronunciationDictionaryError.unsupportedSchema(dictionary.schemaVersion)
        }
        return dictionary
    }

    /// Fail-closed merge: a content-key collision keeps the local rule.
    public func merging(_ other: PronunciationDictionary) -> PronunciationDictionary {
        var merged = self
        var seen = Set(rules.map(\.contentKey))
        for rule in other.rules where !seen.contains(rule.contentKey) {
            merged.rules.append(rule)
            seen.insert(rule.contentKey)
        }
        return merged
    }
}

public nonisolated enum PronunciationDictionaryError: Error, Equatable, Sendable {
    case unsupportedSchema(String)
}

/// Directory-backed JSON store; fail-open on read, atomic write, fail-closed
/// import merge — identical contract to `WordCorrectionNoteStore`.
public nonisolated struct PronunciationDictionaryStore: Sendable {
    public static let fileName = "pronunciation_dictionary.v1.json"

    private let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent(Self.fileName, isDirectory: false)
    }

    public func load() -> PronunciationDictionary {
        guard let data = try? Data(contentsOf: fileURL),
              let dictionary = try? PronunciationDictionary.imported(from: data) else {
            return PronunciationDictionary()
        }
        return dictionary
    }

    public func save(_ dictionary: PronunciationDictionary) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try dictionary.exportedJSON().write(to: fileURL, options: [.atomic])
    }

    @discardableResult
    public func importMerging(from data: Data) throws -> PronunciationDictionary {
        let incoming = try PronunciationDictionary.imported(from: data)
        let merged = load().merging(incoming)
        try save(merged)
        return merged
    }

    public func exportedJSON() throws -> Data {
        try load().exportedJSON()
    }
}
