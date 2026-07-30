import Foundation

/// Fail-closed, app-language-aware STT2 model selection
/// (`high-tier-stt1-stt2-vad-ensemble`, item #14, next-impl item 2).
///
/// Mirrors the speech skill's `references/stt2-regional-model-catalog.json`. A regional STT2
/// slot (e.g. Korean / German specialized) is only ever chosen when it is fully
/// proven — release candidate, download-enabled, a selected artifact, and every
/// required acceptance proof key present. Until then — which is the case for
/// every slot today — planning falls back to the verified multilingual model, so
/// no unproven artifact can leak into selection. Pure/Codable so it is testable
/// without any download or device.
nonisolated struct WhisperRecognitionSTT2RegionalCatalog: Equatable, Codable, Sendable {
    nonisolated struct LanguageSelection: Equatable, Codable, Sendable {
        let appLanguageCode: String
        let preferredSlotID: String
        let fallbackModelID: String

        enum CodingKeys: String, CodingKey {
            case appLanguageCode = "app_language_code"
            case preferredSlotID = "preferred_slot_id"
            case fallbackModelID = "fallback_model_id"
        }
    }

    nonisolated struct CandidateSlot: Equatable, Codable, Sendable {
        let id: String
        let languageCode: String
        let status: String
        let selectedModelID: String
        let downloadEnabled: Bool
        let releaseCandidate: Bool
        let proof: [String: String]

        enum CodingKeys: String, CodingKey {
            case id
            case languageCode = "language_code"
            case status
            case selectedModelID = "selected_model_id"
            case downloadEnabled = "download_enabled"
            case releaseCandidate = "release_candidate"
            case proof
        }

        init(
            id: String,
            languageCode: String,
            status: String,
            selectedModelID: String,
            downloadEnabled: Bool,
            releaseCandidate: Bool,
            proof: [String: String]
        ) {
            self.id = id
            self.languageCode = languageCode
            self.status = status
            self.selectedModelID = selectedModelID
            self.downloadEnabled = downloadEnabled
            self.releaseCandidate = releaseCandidate
            self.proof = proof
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            languageCode = try container.decode(String.self, forKey: .languageCode)
            status = try container.decode(String.self, forKey: .status)
            selectedModelID = try container.decodeIfPresent(String.self, forKey: .selectedModelID) ?? ""
            downloadEnabled = try container.decodeIfPresent(Bool.self, forKey: .downloadEnabled) ?? false
            releaseCandidate = try container.decodeIfPresent(Bool.self, forKey: .releaseCandidate) ?? false
            // Proof values vary; only the presence of the required keys matters,
            // so tolerate any scalar/absent value by capturing keys as strings.
            proof = (try? container.decode([String: String].self, forKey: .proof)) ?? [:]
        }
    }

    let defaultFallbackModelID: String
    let requiredAcceptanceProofKeys: [String]
    let appLanguageSelection: [LanguageSelection]
    let candidateSlots: [CandidateSlot]

    enum CodingKeys: String, CodingKey {
        case defaultFallbackModelID = "default_fallback_model_id"
        case requiredAcceptanceProofKeys = "required_acceptance_proof_keys"
        case appLanguageSelection = "app_language_selection"
        case candidateSlots = "candidate_slots"
    }
}

nonisolated enum WhisperRecognitionSTT2SelectionPlanner {
    nonisolated struct Plan: Equatable, Sendable {
        nonisolated enum Choice: String, Sendable {
            /// A proven regional STT2 slot was selected.
            case regional
            /// Fell back to the verified multilingual model (fail-closed).
            case fallback
        }

        let choice: Choice
        let modelID: String
        /// The slot id chosen (regional) or evaluated then rejected (fallback).
        let slotID: String?
        let reason: String
    }

    /// Choose an STT2 model for `appLanguageCode`. Returns the regional slot's
    /// model only when that slot passes every fail-closed gate; otherwise the
    /// per-language (or catalog default) fallback model.
    nonisolated static func plan(
        appLanguageCode: String,
        catalog: WhisperRecognitionSTT2RegionalCatalog
    ) -> Plan {
        let selection = languageSelection(for: appLanguageCode, in: catalog)
        let fallbackModelID = selection?.fallbackModelID ?? catalog.defaultFallbackModelID

        guard let selection,
              let slot = catalog.candidateSlots.first(where: { $0.id == selection.preferredSlotID }) else {
            return Plan(
                choice: .fallback,
                modelID: fallbackModelID,
                slotID: selection?.preferredSlotID,
                reason: "no_matching_slot"
            )
        }

        if let rejection = failClosedRejection(slot: slot, catalog: catalog) {
            return Plan(choice: .fallback, modelID: fallbackModelID, slotID: slot.id, reason: rejection)
        }
        return Plan(choice: .regional, modelID: slot.selectedModelID, slotID: slot.id, reason: "accepted")
    }

    /// The language-selection entry for a code, falling back to the wildcard `*`.
    private nonisolated static func languageSelection(
        for appLanguageCode: String,
        in catalog: WhisperRecognitionSTT2RegionalCatalog
    ) -> WhisperRecognitionSTT2RegionalCatalog.LanguageSelection? {
        catalog.appLanguageSelection.first { $0.appLanguageCode == appLanguageCode }
            ?? catalog.appLanguageSelection.first { $0.appLanguageCode == "*" }
    }

    /// `nil` when the slot passes every gate; otherwise the failing reason.
    private nonisolated static func failClosedRejection(
        slot: WhisperRecognitionSTT2RegionalCatalog.CandidateSlot,
        catalog: WhisperRecognitionSTT2RegionalCatalog
    ) -> String? {
        if !slot.releaseCandidate { return "not_release_candidate" }
        if !slot.downloadEnabled { return "download_disabled" }
        if slot.selectedModelID.isEmpty { return "no_selected_model" }
        let present = Set(slot.proof.keys)
        if !present.isSuperset(of: catalog.requiredAcceptanceProofKeys) {
            return "missing_acceptance_proof"
        }
        return nil
    }
}
