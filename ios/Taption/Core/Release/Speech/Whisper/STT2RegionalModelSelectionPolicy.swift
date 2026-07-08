import Foundation

/// App-language-aware STT2 regional model selection planning (fail-closed).
///
/// Mirrors `docs/speech_stt/STT2_REGIONAL_MODEL_CATALOG.json`: an app language
/// maps to a preferred regional slot plus a fallback model, and a slot may only
/// be selected once every required acceptance proof is present and its
/// download/commercial/release gates are open. Until then — the current catalog
/// state for every slot — planning resolves to the fallback model, so no
/// unproven regional artifact is ever chosen.
///
/// Pure device-free core. The catalog decode, download/enablement surface, and
/// connected-device performance/quality proof are the owner lane.
nonisolated enum STT2RegionalModelSelectionPolicy {
    /// One `app_language_selection` row: `appLanguageCode` may be a concrete
    /// code (`"ko"`, `"de"`) or the `"*"` wildcard default.
    nonisolated struct AppLanguageMapping: Equatable, Sendable {
        let appLanguageCode: String
        let preferredSlotID: String
        let fallbackModelID: String
    }

    /// One `candidate_slots` entry reduced to its selection-safety gates.
    /// `presentProofKeys` is the set of acceptance-proof keys the slot can
    /// currently evidence.
    nonisolated struct CandidateSlot: Equatable, Sendable {
        let id: String
        let downloadEnabled: Bool
        let releaseCandidate: Bool
        let commercialUseAccepted: Bool
        let presentProofKeys: Set<String>
    }

    nonisolated enum Selection: Equatable, Sendable {
        /// A fully proven regional slot was selected for this app language.
        case regionalSlot(id: String)
        /// No proven regional slot; use this fallback model id.
        case fallbackModel(id: String)
    }

    /// A slot is selectable only when its download/release/commercial gates are
    /// all open AND it evidences every required acceptance proof key.
    static func isSlotSelectable(
        _ slot: CandidateSlot,
        requiredProofKeys: Set<String>
    ) -> Bool {
        slot.downloadEnabled
            && slot.releaseCandidate
            && slot.commercialUseAccepted
            && requiredProofKeys.isSubset(of: slot.presentProofKeys)
    }

    /// Resolves the STT2 selection for an app language. Falls back to the
    /// wildcard mapping, then to `defaultFallbackModelID`, and to the fallback
    /// model whenever the preferred slot is missing or not yet fully proven.
    static func plan(
        appLanguageCode: String,
        mappings: [AppLanguageMapping],
        slots: [CandidateSlot],
        requiredProofKeys: Set<String>,
        defaultFallbackModelID: String
    ) -> Selection {
        let mapping = mappings.first { $0.appLanguageCode == appLanguageCode }
            ?? mappings.first { $0.appLanguageCode == "*" }
        guard let mapping else {
            return .fallbackModel(id: defaultFallbackModelID)
        }
        let fallbackModelID = mapping.fallbackModelID.isEmpty
            ? defaultFallbackModelID
            : mapping.fallbackModelID
        guard let slot = slots.first(where: { $0.id == mapping.preferredSlotID }),
              isSlotSelectable(slot, requiredProofKeys: requiredProofKeys) else {
            return .fallbackModel(id: fallbackModelID)
        }
        return .regionalSlot(id: slot.id)
    }
}
