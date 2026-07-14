import Foundation
import TaptionSubtitlePolicy

/// Versioned receipt for the Python/Swift fitter contract. The value is the
/// SHA-256 of the canonical `compact_char_cases + fit_cases` payload reproduced
/// from `fit_parity_v1.json` by the AISS Python environment. Changing the
/// fixture or either fitter requires a new receipt before a custom can activate.
public nonisolated enum SubtitleLearningParityContract {
    public static let current = "taption.subtitle_learning_parity.v1:686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822"
}

/// A user-trained custom policy for one `(language, kind)`. The overlay the
/// resolver treats as `custom_<lang>_<kind>` — but ONLY when `validated` and
/// `enabled` (fail-closed). Import/export capable so the owner can also author
/// and ship these, and users can share them.
public nonisolated struct CustomSubtitlePolicyBundle: Codable, Equatable, Sendable {
    public var language: String            // ISO 639-3 lowercase
    public var kind: SubtitlePolicyKind
    public var version: String
    /// Packaging parameters (present for `.lora`; `.dl` fit is later).
    public var packaging: FittedPackagingPolicy?
    /// Passed held-out validation against the user's own captions.
    public var validated: Bool
    public var coverage: Double
    public var sampleCount: Int
    public var trainedOnDevice: Bool
    /// The user may keep a trained custom but temporarily disable it.
    public var enabled: Bool
    /// Missing or stale on imported/legacy bundles means inactive until the
    /// bundle is revalidated against the current Python/Swift contract.
    public var pythonSwiftParityContract: String?

    public init(
        language: String,
        kind: SubtitlePolicyKind,
        version: String = "1.0.0",
        packaging: FittedPackagingPolicy? = nil,
        validated: Bool = false,
        coverage: Double = 0,
        sampleCount: Int = 0,
        trainedOnDevice: Bool = true,
        enabled: Bool = true,
        pythonSwiftParityContract: String? = SubtitleLearningParityContract.current
    ) {
        self.language = language
        self.kind = kind
        self.version = version
        self.packaging = packaging
        self.validated = validated
        self.coverage = coverage
        self.sampleCount = sampleCount
        self.trainedOnDevice = trainedOnDevice
        self.enabled = enabled
        self.pythonSwiftParityContract = pythonSwiftParityContract
    }

    /// Active == usable by the resolver as a custom overlay (fail-closed).
    public var isActive: Bool {
        validated
            && enabled
            && (
                !SubtitleLearningPolicyCandidate.requiresPythonSwiftParity
                    || pythonSwiftParityContract == SubtitleLearningParityContract.current
            )
    }
}

/// The user-scoped custom policy set for one language (both kinds + the per-kind
/// built-in fallback toggles), persisted as one unit.
public nonisolated struct CustomLanguagePolicySet: Codable, Equatable, Sendable {
    public static let schema = "taption.custom_language_policy_set.v1"
    public var schemaVersion: String
    public var language: String
    public var lora: CustomSubtitlePolicyBundle?
    public var dl: CustomSubtitlePolicyBundle?
    /// "use built-in for this kind" — honored when no active custom exists
    /// (the per-lora/dl disable the owner specified).
    public var useBuiltinLora: Bool
    public var useBuiltinDL: Bool

    public init(
        schemaVersion: String = CustomLanguagePolicySet.schema,
        language: String,
        lora: CustomSubtitlePolicyBundle? = nil,
        dl: CustomSubtitlePolicyBundle? = nil,
        useBuiltinLora: Bool = true,
        useBuiltinDL: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.language = language
        self.lora = lora
        self.dl = dl
        self.useBuiltinLora = useBuiltinLora
        self.useBuiltinDL = useBuiltinDL
    }

    public var isSchemaValid: Bool { schemaVersion == CustomLanguagePolicySet.schema }

    public func bundle(_ kind: SubtitlePolicyKind) -> CustomSubtitlePolicyBundle? {
        kind == .lora ? lora : dl
    }

    public func settingBundle(_ bundle: CustomSubtitlePolicyBundle) -> CustomLanguagePolicySet {
        var copy = self
        if bundle.kind == .lora { copy.lora = bundle } else { copy.dl = bundle }
        return copy
    }
}
