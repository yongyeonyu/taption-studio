import Foundation

public struct PackagedWhisperRecognitionSTT2RegionalCatalog: Equatable, Codable, Sendable {
    public struct LanguageSelection: Equatable, Codable, Sendable {
        public let appLanguageCode: String
        public let preferredSlotID: String
        public let fallbackModelID: String

        public init(
            appLanguageCode: String,
            preferredSlotID: String,
            fallbackModelID: String
        ) {
            self.appLanguageCode = appLanguageCode
            self.preferredSlotID = preferredSlotID
            self.fallbackModelID = fallbackModelID
        }

        enum CodingKeys: String, CodingKey {
            case appLanguageCode = "app_language_code"
            case preferredSlotID = "preferred_slot_id"
            case fallbackModelID = "fallback_model_id"
        }
    }

    public struct CandidateSlot: Equatable, Codable, Sendable {
        public let id: String
        public let languageCode: String
        public let status: String
        public let commercialUseStatus: String
        public let selectedModelID: String
        public let downloadEnabled: Bool
        public let releaseCandidate: Bool
        public let proof: [String: Bool]

        public init(
            id: String,
            languageCode: String,
            status: String,
            commercialUseStatus: String,
            selectedModelID: String,
            downloadEnabled: Bool,
            releaseCandidate: Bool,
            proof: [String: Bool]
        ) {
            self.id = id
            self.languageCode = languageCode
            self.status = status
            self.commercialUseStatus = commercialUseStatus
            self.selectedModelID = selectedModelID
            self.downloadEnabled = downloadEnabled
            self.releaseCandidate = releaseCandidate
            self.proof = proof
        }

        enum CodingKeys: String, CodingKey {
            case id
            case languageCode = "language_code"
            case status
            case commercialUseStatus = "commercial_use_status"
            case selectedModelID = "selected_model_id"
            case downloadEnabled = "download_enabled"
            case releaseCandidate = "release_candidate"
            case proof
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            languageCode = try container.decode(String.self, forKey: .languageCode)
            status = try container.decode(String.self, forKey: .status)
            commercialUseStatus = try container.decodeIfPresent(
                String.self,
                forKey: .commercialUseStatus
            ) ?? ""
            selectedModelID = try container.decodeIfPresent(
                String.self,
                forKey: .selectedModelID
            ) ?? ""
            downloadEnabled = try container.decodeIfPresent(
                Bool.self,
                forKey: .downloadEnabled
            ) ?? false
            releaseCandidate = try container.decodeIfPresent(
                Bool.self,
                forKey: .releaseCandidate
            ) ?? false
            proof = (try? container.decode(
                [String: Bool].self,
                forKey: .proof
            )) ?? [:]
        }
    }

    public let defaultFallbackModelID: String
    public let requiredAcceptanceProofKeys: [String]
    public let appLanguageSelection: [LanguageSelection]
    public let candidateSlots: [CandidateSlot]

    public init(
        defaultFallbackModelID: String,
        requiredAcceptanceProofKeys: [String],
        appLanguageSelection: [LanguageSelection],
        candidateSlots: [CandidateSlot]
    ) {
        self.defaultFallbackModelID = defaultFallbackModelID
        self.requiredAcceptanceProofKeys = requiredAcceptanceProofKeys
        self.appLanguageSelection = appLanguageSelection
        self.candidateSlots = candidateSlots
    }

    enum CodingKeys: String, CodingKey {
        case defaultFallbackModelID = "default_fallback_model_id"
        case requiredAcceptanceProofKeys = "required_acceptance_proof_keys"
        case appLanguageSelection = "app_language_selection"
        case candidateSlots = "candidate_slots"
    }
}

public enum PackagedWhisperRecognitionSTT2SelectionPlanner {
    public struct Plan: Equatable, Sendable {
        public enum Choice: String, Sendable {
            case regional
            case fallback
        }

        public let choice: Choice
        public let modelID: String
        public let slotID: String?
        public let reason: String

        public init(
            choice: Choice,
            modelID: String,
            slotID: String?,
            reason: String
        ) {
            self.choice = choice
            self.modelID = modelID
            self.slotID = slotID
            self.reason = reason
        }
    }

    public static func plan(
        appLanguageCode: String,
        catalog: PackagedWhisperRecognitionSTT2RegionalCatalog
    ) -> Plan {
        let selection = catalog.appLanguageSelection.first {
            $0.appLanguageCode == appLanguageCode
        } ?? catalog.appLanguageSelection.first { $0.appLanguageCode == "*" }
        let fallbackModelID = selection?.fallbackModelID
            ?? catalog.defaultFallbackModelID

        guard let selection,
              let slot = catalog.candidateSlots.first(where: {
                  $0.id == selection.preferredSlotID
              }) else {
            return Plan(
                choice: .fallback,
                modelID: fallbackModelID,
                slotID: selection?.preferredSlotID,
                reason: "no_matching_slot"
            )
        }
        if !slot.releaseCandidate {
            return fallback(slot: slot, modelID: fallbackModelID, reason: "not_release_candidate")
        }
        if !slot.downloadEnabled {
            return fallback(slot: slot, modelID: fallbackModelID, reason: "download_disabled")
        }
        if slot.selectedModelID.isEmpty {
            return fallback(slot: slot, modelID: fallbackModelID, reason: "no_selected_model")
        }
        if slot.commercialUseStatus != "accepted" {
            return fallback(
                slot: slot,
                modelID: fallbackModelID,
                reason: "commercial_use_not_accepted"
            )
        }
        if !catalog.requiredAcceptanceProofKeys.allSatisfy({
            slot.proof[$0] == true
        }) {
            return fallback(slot: slot, modelID: fallbackModelID, reason: "missing_acceptance_proof")
        }
        return Plan(
            choice: .regional,
            modelID: slot.selectedModelID,
            slotID: slot.id,
            reason: "accepted"
        )
    }

    private static func fallback(
        slot: PackagedWhisperRecognitionSTT2RegionalCatalog.CandidateSlot,
        modelID: String,
        reason: String
    ) -> Plan {
        Plan(
            choice: .fallback,
            modelID: modelID,
            slotID: slot.id,
            reason: reason
        )
    }
}
