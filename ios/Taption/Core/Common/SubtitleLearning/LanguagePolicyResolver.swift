import Foundation

/// The two policy kinds the language registry resolves independently
/// (mirrors `<lang>_lora` / `<lang>_dl` in `language_policy_registry_v1`).
public nonisolated enum SubtitlePolicyKind: String, Sendable, CaseIterable, Codable {
    case lora
    case dl
}

/// Which policy source resolved for one `(language, kind)` pair.
public nonisolated enum ResolvedPolicySource: Equatable, Sendable {
    /// User-trained `custom/<lang>_<kind>` overlay.
    case custom(language: String, kind: SubtitlePolicyKind)
    /// Bundled owner-trained `<lang>_<kind>`.
    case builtin(language: String, kind: SubtitlePolicyKind)
    /// The `generic_policy` fallback.
    case generic
}

/// Per-language availability + enable flags feeding the resolver. The app builds
/// this from the built-in `language_policy_registry_v1` plus the user-scoped
/// custom overlay; `hasCustom*` is true only when a custom overlay exists AND
/// passed local held-out validation (fail-closed — an unvalidated custom is not
/// "present").
public nonisolated struct LanguagePolicyAvailability: Equatable, Sendable {
    public let language: String           // ISO 639-3 lowercase
    public let hasBuiltinLora: Bool
    public let hasBuiltinDL: Bool
    public let hasCustomLora: Bool
    public let hasCustomDL: Bool
    /// Whether the bundled built-in is eligible as a fallback for this kind.
    /// Default true; the user may turn a built-in off independently per kind.
    public let useBuiltinLora: Bool
    public let useBuiltinDL: Bool

    public init(
        language: String,
        hasBuiltinLora: Bool = false,
        hasBuiltinDL: Bool = false,
        hasCustomLora: Bool = false,
        hasCustomDL: Bool = false,
        useBuiltinLora: Bool = true,
        useBuiltinDL: Bool = true
    ) {
        self.language = language
        self.hasBuiltinLora = hasBuiltinLora
        self.hasBuiltinDL = hasBuiltinDL
        self.hasCustomLora = hasCustomLora
        self.hasCustomDL = hasCustomDL
        self.useBuiltinLora = useBuiltinLora
        self.useBuiltinDL = useBuiltinDL
    }

    func hasCustom(_ kind: SubtitlePolicyKind) -> Bool {
        kind == .lora ? hasCustomLora : hasCustomDL
    }
    func hasBuiltin(_ kind: SubtitlePolicyKind) -> Bool {
        kind == .lora ? hasBuiltinLora : hasBuiltinDL
    }
    func useBuiltin(_ kind: SubtitlePolicyKind) -> Bool {
        kind == .lora ? useBuiltinLora : useBuiltinDL
    }
}

/// Resolves `(language, kind)` to a policy source, per lora/dl independently.
///
/// Rule:
///   1. a validated custom overlay for the kind wins;
///   2. else the built-in for the kind, IF it exists and is enabled;
///   3. else `generic_policy`.
///
/// So a validated custom always suppresses the built-in of the same kind (single
/// policy resolves — they never combine), and the per-kind built-in toggle is
/// honored when no valid custom exists (the user can keep custom lora but a
/// built-in dl, or drop a built-in they dislike down to generic).
public nonisolated enum LanguagePolicyResolver {
    public static func resolve(
        _ kind: SubtitlePolicyKind,
        availability: LanguagePolicyAvailability
    ) -> ResolvedPolicySource {
        if availability.hasCustom(kind) {
            return .custom(language: availability.language, kind: kind)
        }
        if availability.hasBuiltin(kind), availability.useBuiltin(kind) {
            return .builtin(language: availability.language, kind: kind)
        }
        return .generic
    }

    /// Convenience resolving both kinds for a language.
    public static func resolveAll(
        availability: LanguagePolicyAvailability
    ) -> [SubtitlePolicyKind: ResolvedPolicySource] {
        var result: [SubtitlePolicyKind: ResolvedPolicySource] = [:]
        for kind in SubtitlePolicyKind.allCases {
            result[kind] = resolve(kind, availability: availability)
        }
        return result
    }

    /// Resolved policy-id string matching the registry's `extension_contract`
    /// (`custom_<lang>_<kind>` / `<lang>_<kind>` / `generic_policy`).
    public static func resolvedPolicyID(
        _ kind: SubtitlePolicyKind,
        availability: LanguagePolicyAvailability
    ) -> String {
        switch resolve(kind, availability: availability) {
        case let .custom(language, kind):
            return "custom_\(language)_\(kind.rawValue)"
        case let .builtin(language, kind):
            return "\(language)_\(kind.rawValue)"
        case .generic:
            return "generic_policy"
        }
    }
}
