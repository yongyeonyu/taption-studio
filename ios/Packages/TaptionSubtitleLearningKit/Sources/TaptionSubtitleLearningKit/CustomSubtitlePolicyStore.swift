import Foundation

public nonisolated enum CustomSubtitlePolicyStoreError: Error, Equatable, Sendable {
    case invalidLanguage
    case invalidPolicySet
    case unusableBundle
}

/// Persists user-scoped custom policy sets (one JSON file per language under a
/// `custom/` directory) and builds the `LanguagePolicyAvailability` the resolver
/// consumes. Fail-open on read; import/export capable.
public nonisolated struct CustomSubtitlePolicyStore: Sendable {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory.appendingPathComponent("custom", isDirectory: true)
    }

    private func fileURL(language: String) -> URL? {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language) else { return nil }
        return directory.appendingPathComponent("\(key).json", isDirectory: false)
    }

    public func load(language: String) -> CustomLanguagePolicySet {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language) else {
            return CustomLanguagePolicySet(language: "und")
        }
        guard let fileURL = fileURL(language: key),
              let data = try? Data(contentsOf: fileURL),
              let set = try? JSONDecoder().decode(CustomLanguagePolicySet.self, from: data),
              set.isSchemaValid,
              set.language == key else {
            return CustomLanguagePolicySet(language: key)
        }
        return set
    }

    public func save(_ set: CustomLanguagePolicySet) throws {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(set.language) else {
            throw CustomSubtitlePolicyStoreError.invalidLanguage
        }
        guard set.language == key, set.isSchemaValid,
              let fileURL = fileURL(language: key) else {
            throw CustomSubtitlePolicyStoreError.invalidPolicySet
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(set).write(to: fileURL, options: [.atomic])
    }

    /// Store a freshly trained/imported bundle, preserving the other kind and
    /// the built-in toggles.
    @discardableResult
    public func store(_ bundle: CustomSubtitlePolicyBundle) throws -> CustomLanguagePolicySet {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(bundle.language) else {
            throw CustomSubtitlePolicyStoreError.invalidLanguage
        }
        var normalizedBundle = bundle
        normalizedBundle.language = key
        guard normalizedBundle.hasUsablePayload else {
            throw CustomSubtitlePolicyStoreError.unusableBundle
        }
        let updated = load(language: key).settingBundle(normalizedBundle)
        try save(updated)
        return updated
    }

    /// Enable/disable a trained custom without deleting it.
    @discardableResult
    public func setEnabled(_ enabled: Bool, language: String, kind: SubtitlePolicyKind) throws -> CustomLanguagePolicySet {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language) else {
            throw CustomSubtitlePolicyStoreError.invalidLanguage
        }
        var set = load(language: key)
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
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language) else {
            throw CustomSubtitlePolicyStoreError.invalidLanguage
        }
        var set = load(language: key)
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
        let key = CustomSubtitlePolicyLanguageKey.normalized(language) ?? "und"
        let set = load(language: key)
        return LanguagePolicyAvailability(
            language: key,
            hasBuiltinLora: builtinLoraPresent,
            hasBuiltinDL: builtinDLPresent,
            hasCustomLora: set.lora?.isActive ?? false,
            hasCustomDL: set.dl?.isActive ?? false,
            useBuiltinLora: set.useBuiltinLora,
            useBuiltinDL: set.useBuiltinDL
        )
    }
}
