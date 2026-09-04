import Foundation
import TaptionSubtitleLearningKit

/// Pure display state for one language row in the 자막학습 menu — decoupled from
/// SwiftUI so the resolution/status logic is unit-testable. The view binds to
/// this; a builder derives it from the custom store + which built-ins the
/// shipped registry provides.
public struct SubtitleLearningLanguageStatus: Equatable, Sendable, Identifiable {
    public var id: String { language }
    public let language: String                 // ISO 639-3 lowercase
    public let builtinLoraPresent: Bool
    public let builtinDLPresent: Bool
    public let customLoraTrained: Bool          // a bundle exists (may be unvalidated)
    public let customLoraActive: Bool           // validated && enabled
    public let customLoraCoverage: Double
    public let customDLTrained: Bool
    public let customDLActive: Bool
    public let useBuiltinLora: Bool
    public let useBuiltinDL: Bool
    public let resolvedLora: ResolvedPolicySource
    public let resolvedDL: ResolvedPolicySource

    /// Once a built-in has been turned off, keep its switch visible even if the
    /// custom is later disabled so the user always has a recovery path.
    public var canDisableBuiltinLora: Bool {
        builtinLoraPresent && (customLoraActive || !useBuiltinLora)
    }
    public var canDisableBuiltinDL: Bool {
        builtinDLPresent && (customDLActive || !useBuiltinDL)
    }
}

public enum SubtitleLearningStatusBuilder {
    public static func status(
        language: String,
        store: CustomSubtitlePolicyStore,
        builtinLoraPresent: Bool,
        builtinDLPresent: Bool
    ) -> SubtitleLearningLanguageStatus {
        let key = language.lowercased()
        let set = store.load(language: key)
        let availability = store.availability(
            language: key,
            builtinLoraPresent: builtinLoraPresent,
            builtinDLPresent: builtinDLPresent
        )
        return SubtitleLearningLanguageStatus(
            language: key,
            builtinLoraPresent: builtinLoraPresent,
            builtinDLPresent: builtinDLPresent,
            customLoraTrained: set.lora != nil,
            customLoraActive: set.lora?.isActive ?? false,
            customLoraCoverage: set.lora?.coverage ?? 0,
            customDLTrained: set.dl != nil,
            customDLActive: set.dl?.isActive ?? false,
            useBuiltinLora: set.useBuiltinLora,
            useBuiltinDL: set.useBuiltinDL,
            resolvedLora: LanguagePolicyResolver.resolve(.lora, availability: availability),
            resolvedDL: LanguagePolicyResolver.resolve(.dl, availability: availability)
        )
    }
}
