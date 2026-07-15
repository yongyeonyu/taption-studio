import Foundation

/// Q6 — one glossary term governing translation consistency: whenever the target
/// text contains any `aliases` variant (or the canonical `translation` itself), it
/// is normalized to `translation`, so a term reads the same across every subtitle.
/// The same versioned + import/export + fail-closed shape as the word-correction
/// note (N10), with which it is paired; `id` is a runtime identity kept out of the
/// serialized form (dedupe uses `contentKey`).
public nonisolated struct GlossaryTerm: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    /// The source-language term this entry governs (reference / UI grouping).
    public var source: String
    /// The enforced canonical rendering in the target language.
    public var translation: String
    /// Target-language variants normalized to `translation` (differing wordings a
    /// translator may produce). `translation` is always enforced and need not be
    /// listed here.
    public var aliases: [String]
    /// ISO 639-3 lowercase target language (e.g. "kor"); nil applies to every
    /// target language.
    public var targetLanguage: String?
    public var caseSensitive: Bool
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        source: String,
        translation: String,
        aliases: [String] = [],
        targetLanguage: String? = nil,
        caseSensitive: Bool = false,
        enabled: Bool = true
    ) {
        self.id = id
        self.source = source
        self.translation = translation
        self.aliases = aliases
        self.targetLanguage = targetLanguage
        self.caseSensitive = caseSensitive
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case source, translation, aliases, targetLanguage, caseSensitive, enabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = UUID()
        source = try container.decode(String.self, forKey: .source)
        translation = try container.decode(String.self, forKey: .translation)
        aliases = try container.decodeIfPresent([String].self, forKey: .aliases) ?? []
        targetLanguage = try container.decodeIfPresent(String.self, forKey: .targetLanguage)
        caseSensitive = try container.decodeIfPresent(Bool.self, forKey: .caseSensitive) ?? false
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    /// Content identity for dedupe/merge — the target scope + source + canonical
    /// translation (two terms differing only by runtime `id`/aliases collapse to
    /// the same governed mapping).
    public var contentKey: String {
        "\(targetLanguage ?? "*")|\(source)|\(translation)"
    }

    public func applies(toLanguage language: String?) -> Bool {
        guard enabled else { return false }
        guard let scope = targetLanguage, !scope.isEmpty else { return true }
        guard let language, !language.isEmpty else { return false }
        return scope.caseInsensitiveCompare(language) == .orderedSame
    }

    /// Lowered word-replacement rules: every alias that differs from the canonical
    /// translation becomes `alias → translation`, reusing the proven
    /// `WordCorrectionEngine` for the actual normalization (whole-word match).
    public func correctionRules() -> [WordCorrectionRule] {
        let normalizedTranslation = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTranslation.isEmpty else { return [] }
        var seen = Set<String>()
        return aliases.compactMap { alias -> WordCorrectionRule? in
            let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != normalizedTranslation else { return nil }
            let key = caseSensitive ? trimmed : trimmed.lowercased()
            guard seen.insert(key).inserted else { return nil }
            return WordCorrectionRule(
                from: trimmed,
                to: normalizedTranslation,
                match: .word,
                caseSensitive: caseSensitive,
                scopeLanguage: targetLanguage,
                enabled: enabled
            )
        }
    }
}

/// A versioned, importable/exportable collection of glossary terms — the
/// translation-consistency store paired with the pronunciation dictionary (N10).
public nonisolated struct Glossary: Codable, Equatable, Sendable {
    public static let schema = "taption.glossary.v1"

    public var schemaVersion: String
    /// Semantic version of THIS glossary's content (owner/user bumps on change).
    public var glossaryVersion: String
    /// Primary target language for the glossary as a whole; nil = mixed/all.
    public var targetLanguage: String?
    /// Provenance: "user", "owner", or an imported source identifier.
    public var source: String
    public var terms: [GlossaryTerm]

    public init(
        schemaVersion: String = Glossary.schema,
        glossaryVersion: String = "1.0.0",
        targetLanguage: String? = nil,
        source: String = "user",
        terms: [GlossaryTerm] = []
    ) {
        self.schemaVersion = schemaVersion
        self.glossaryVersion = glossaryVersion
        self.targetLanguage = targetLanguage
        self.source = source
        self.terms = terms
    }

    public var isSchemaValid: Bool { schemaVersion == Glossary.schema }

    public func applicableTerms(forLanguage language: String?) -> [GlossaryTerm] {
        terms.filter { $0.applies(toLanguage: language) }
    }

    /// All enabled terms' lowered replacement rules for `language`, ordered
    /// longest-`from`-first so a short alias never shadows a longer one when the
    /// engine applies them in sequence.
    public func correctionRules(forLanguage language: String?) -> [WordCorrectionRule] {
        applicableTerms(forLanguage: language)
            .flatMap { $0.correctionRules() }
            .sorted { lhs, rhs in
                if lhs.from.count != rhs.from.count { return lhs.from.count > rhs.from.count }
                return lhs.from < rhs.from
            }
    }

    // MARK: - Import / export

    public func exportedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public static func imported(from data: Data) throws -> Glossary {
        let glossary = try JSONDecoder().decode(Glossary.self, from: data)
        guard glossary.isSchemaValid else {
            throw GlossaryError.unsupportedSchema(glossary.schemaVersion)
        }
        return glossary
    }

    /// Merges `other`'s terms into this glossary, keeping the existing term on a
    /// content-key collision (fail-closed: an import never silently overwrites a
    /// local term).
    public func merging(_ other: Glossary) -> Glossary {
        var merged = self
        var seen = Set(terms.map(\.contentKey))
        for term in other.terms where !seen.contains(term.contentKey) {
            merged.terms.append(term)
            seen.insert(term.contentKey)
        }
        return merged
    }
}

public nonisolated enum GlossaryError: Error, Equatable, Sendable {
    case unsupportedSchema(String)
}
