import Foundation
import TaptionSpeechPolicy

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

        fileprivate var packaged: TaptionSpeechPolicy
            .PackagedWhisperRecognitionSTT2RegionalCatalog.LanguageSelection {
            .init(
                appLanguageCode: appLanguageCode,
                preferredSlotID: preferredSlotID,
                fallbackModelID: fallbackModelID
            )
        }
    }

    nonisolated struct CandidateSlot: Equatable, Codable, Sendable {
        let id: String
        let languageCode: String
        let status: String
        let commercialUseStatus: String
        let selectedModelID: String
        let downloadEnabled: Bool
        let releaseCandidate: Bool
        let proof: [String: Bool]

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

        init(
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

        init(from decoder: Decoder) throws {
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

        fileprivate var packaged: TaptionSpeechPolicy
            .PackagedWhisperRecognitionSTT2RegionalCatalog.CandidateSlot {
            .init(
                id: id,
                languageCode: languageCode,
                status: status,
                commercialUseStatus: commercialUseStatus,
                selectedModelID: selectedModelID,
                downloadEnabled: downloadEnabled,
                releaseCandidate: releaseCandidate,
                proof: proof
            )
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

    fileprivate var packaged: TaptionSpeechPolicy
        .PackagedWhisperRecognitionSTT2RegionalCatalog {
        .init(
            defaultFallbackModelID: defaultFallbackModelID,
            requiredAcceptanceProofKeys: requiredAcceptanceProofKeys,
            appLanguageSelection: appLanguageSelection.map(\.packaged),
            candidateSlots: candidateSlots.map(\.packaged)
        )
    }
}

nonisolated enum WhisperRecognitionSTT2SelectionPlanner {
    nonisolated struct Plan: Equatable, Sendable {
        nonisolated enum Choice: String, Sendable {
            case regional
            case fallback
        }

        let choice: Choice
        let modelID: String
        let slotID: String?
        let reason: String
    }

    static func plan(
        appLanguageCode: String,
        catalog: WhisperRecognitionSTT2RegionalCatalog
    ) -> Plan {
        let packaged = TaptionSpeechPolicy
            .PackagedWhisperRecognitionSTT2SelectionPlanner.plan(
                appLanguageCode: appLanguageCode,
                catalog: catalog.packaged
            )
        return Plan(
            choice: packaged.choice == .regional ? .regional : .fallback,
            modelID: packaged.modelID,
            slotID: packaged.slotID,
            reason: packaged.reason
        )
    }
}
