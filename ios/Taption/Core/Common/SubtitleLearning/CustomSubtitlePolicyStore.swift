import Foundation

/// Persists user-scoped custom policy sets (one JSON file per language under a
/// `custom/` directory) and builds the `LanguagePolicyAvailability` the resolver
/// consumes. Fail-open on read; import/export capable.
public nonisolated struct CustomSubtitlePolicyStore: Sendable {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory.appendingPathComponent("custom", isDirectory: true)
    }

    private func fileURL(language: String) -> URL {
        directory.appendingPathComponent("\(language.lowercased()).json", isDirectory: false)
    }

    public func load(language: String) -> CustomLanguagePolicySet {
        guard let data = try? Data(contentsOf: fileURL(language: language)),
              let set = try? JSONDecoder().decode(CustomLanguagePolicySet.self, from: data),
              set.isSchemaValid else {
            return CustomLanguagePolicySet(language: language.lowercased())
        }
        return set
    }

    public func save(_ set: CustomLanguagePolicySet) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(set).write(to: fileURL(language: set.language), options: [.atomic])
    }

    /// Store a freshly trained/imported bundle, preserving the other kind and
    /// the built-in toggles.
    @discardableResult
    public func store(_ bundle: CustomSubtitlePolicyBundle) throws -> CustomLanguagePolicySet {
        let updated = load(language: bundle.language).settingBundle(bundle)
        try save(updated)
        return updated
    }

    /// Enable/disable a trained custom without deleting it.
    @discardableResult
    public func setEnabled(_ enabled: Bool, language: String, kind: SubtitlePolicyKind) throws -> CustomLanguagePolicySet {
        var set = load(language: language)
        if var bundle = set.bundle(kind) {
            bundle.enabled = enabled
            set = set.settingBundle(bundle)
            try save(set)
        }
        return set
    }

    /// Toggle the per-kind built-in fallback (the "기본 KOR 사용 안 함" switch).
    @discardableResult
    public func setUseBuiltin(_ useBuiltin: Bool, language: String, kind: SubtitlePolicyKind) throws -> CustomLanguagePolicySet {
        var set = load(language: language)
        if kind == .lora { set.useBuiltinLora = useBuiltin } else { set.useBuiltinDL = useBuiltin }
        try save(set)
        return set
    }

    /// The availability the resolver consumes for a language, given which
    /// built-ins the shipped registry provides. A custom counts as present only
    /// when it is active (validated AND enabled) — fail-closed.
    public func availability(
        language: String,
        builtinLoraPresent: Bool,
        builtinDLPresent: Bool
    ) -> LanguagePolicyAvailability {
        let set = load(language: language)
        return LanguagePolicyAvailability(
            language: language.lowercased(),
            hasBuiltinLora: builtinLoraPresent,
            hasBuiltinDL: builtinDLPresent,
            hasCustomLora: set.lora?.isActive ?? false,
            hasCustomDL: set.dl?.isActive ?? false,
            useBuiltinLora: set.useBuiltinLora,
            useBuiltinDL: set.useBuiltinDL
        )
    }
}
