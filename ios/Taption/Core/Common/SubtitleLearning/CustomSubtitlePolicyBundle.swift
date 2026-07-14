import Foundation
import TaptionSubtitlePolicy

/// Versioned receipt for the Python/Swift fitter contract. The value is the
/// SHA-256 of the canonical `compact_char_cases + fit_cases` payload reproduced
/// from `fit_parity_v1.json` by the AISS Python environment. Changing the
/// fixture or either fitter requires a new receipt before a custom can activate.
public nonisolated enum SubtitleLearningParityContract {
    public static let current = "taption.subtitle_learning_parity.v1:686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822"
}

public nonisolated enum CustomSubtitlePolicyLanguageKey {
    /// Custom policy files are keyed by the shipped registry's ISO 639-3
    /// contract. Reject path components and arbitrary BCP-47 input at this
    /// persistence boundary; callers must resolve those to ISO 639-3 first.
    public static func normalized(_ language: String) -> String? {
        let key = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard key.unicodeScalars.count == 3,
              key.unicodeScalars.allSatisfy({ scalar in
                  scalar.value >= 97 && scalar.value <= 122
              }) else {
            return nil
        }
        return key
    }
}

extension FittedPackagingPolicy {
    /// Imported policies must not be able to activate with missing, inverted,
    /// non-finite, or otherwise degenerate packaging limits.
    nonisolated var isStructurallyValid: Bool {
        targetCompactCharsMin >= 1
            && targetCompactCharsMax >= targetCompactCharsMin
            && hardMaxCompactChars >= targetCompactCharsMax
            && minDurationSec.isFinite
            && minDurationSec > 0
            && hardMaxDurationSec.isFinite
            && hardMaxDurationSec >= minDurationSec
            && maxCPS.isFinite
            && maxCPS > 0
            && maxDisplayLines >= 1
            && orphanLineMaxChars >= 0
            && wordGapBreakSec.isFinite
            && wordGapBreakSec >= 0
            && sampleCount > 0
    }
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
        hasUsablePayload
            && validated
            && enabled
            && coverage.isFinite
            && (0...1).contains(coverage)
            && sampleCount > 0
            && (
                !SubtitleLearningPolicyCandidate.requiresPythonSwiftParity
                    || pythonSwiftParityContract == SubtitleLearningParityContract.current
            )
    }

    var hasValidIdentity: Bool {
        CustomSubtitlePolicyLanguageKey.normalized(language) == language
            && !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Only LoRA packaging has a shipped runtime payload today. A decoded DL
    /// placeholder remains persisted-data-compatible but cannot activate until
    /// its real payload contract is implemented.
    var hasUsablePayload: Bool {
        guard hasValidIdentity else { return false }
        switch kind {
        case .lora:
            guard let packaging else { return false }
            return packaging.isStructurallyValid && packaging.sampleCount == sampleCount
        case .dl:
            return false
        }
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

    public var isSchemaValid: Bool {
        guard schemaVersion == CustomLanguagePolicySet.schema,
              CustomSubtitlePolicyLanguageKey.normalized(language) == language else {
            return false
        }
        if let lora {
            guard lora.language == language, lora.kind == .lora, lora.hasValidIdentity else { return false }
        }
        if let dl {
            guard dl.language == language, dl.kind == .dl, dl.hasValidIdentity else { return false }
        }
        return true
    }

    public func bundle(_ kind: SubtitlePolicyKind) -> CustomSubtitlePolicyBundle? {
        kind == .lora ? lora : dl
    }

    public func settingBundle(_ bundle: CustomSubtitlePolicyBundle) -> CustomLanguagePolicySet {
        var copy = self
        if bundle.kind == .lora { copy.lora = bundle } else { copy.dl = bundle }
        return copy
    }
}
