import Foundation
import TaptionSpeechPolicy
import Testing
@testable import Taption

/// item#14 — app-language-aware, fail-closed STT2 selection. A regional slot is
/// chosen only when fully proven; every unproven slot (which is all of them
/// today) falls back to the verified multilingual model, so no unproven artifact
/// leaks into selection.
struct WhisperRecognitionSTT2SelectionPlannerTests {
    private func slot(
        id: String,
        lang: String,
        release: Bool = false,
        download: Bool = false,
        model: String = "",
        commercialUseStatus: String = "not_selected",
        proof: [String: Bool] = [:]
    ) -> WhisperRecognitionSTT2RegionalCatalog.CandidateSlot {
        .init(
            id: id, languageCode: lang, status: "test",
            commercialUseStatus: commercialUseStatus,
            selectedModelID: model,
            downloadEnabled: download, releaseCandidate: release, proof: proof
        )
    }

    private func catalog(
        slots: [WhisperRecognitionSTT2RegionalCatalog.CandidateSlot],
        requiredProof: [String] = ["commercial_use_license", "model_artifact_checksum"]
    ) -> WhisperRecognitionSTT2RegionalCatalog {
        WhisperRecognitionSTT2RegionalCatalog(
            defaultFallbackModelID: "large_multilingual",
            requiredAcceptanceProofKeys: requiredProof,
            appLanguageSelection: [
                .init(appLanguageCode: "ko", preferredSlotID: "ko_specialized", fallbackModelID: "large_multilingual"),
                .init(appLanguageCode: "de", preferredSlotID: "de_specialized", fallbackModelID: "large_multilingual"),
                .init(appLanguageCode: "*", preferredSlotID: "multilingual_fallback", fallbackModelID: "large_multilingual")
            ],
            candidateSlots: slots
        )
    }

    @Test func blockedRegionalSlotFallsBack() {
        let plan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [slot(id: "ko_specialized", lang: "ko")])
        )
        #expect(plan.choice == .fallback)
        #expect(plan.modelID == "large_multilingual")
        #expect(plan.slotID == "ko_specialized")
        #expect(plan.reason == "not_release_candidate")
    }

    @Test func unknownLanguageUsesWildcardThenFallsBack() {
        let plan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "fr",
            catalog: catalog(slots: [slot(id: "multilingual_fallback", lang: "*")])
        )
        #expect(plan.choice == .fallback)
        #expect(plan.modelID == "large_multilingual")
        #expect(plan.slotID == "multilingual_fallback")
    }

    @Test func fullyProvenSlotSelectsRegional() {
        let proof = ["commercial_use_license": true, "model_artifact_checksum": true]
        let plan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [
                slot(
                    id: "ko_specialized",
                    lang: "ko",
                    release: true,
                    download: true,
                    model: "ko_stt2_v1",
                    commercialUseStatus: "accepted",
                    proof: proof
                )
            ])
        )
        #expect(plan.choice == .regional)
        #expect(plan.modelID == "ko_stt2_v1")
        #expect(plan.reason == "accepted")
    }

    @Test func releaseCandidateMissingOneProofKeyFallsBack() {
        let proof = ["commercial_use_license": true] // checksum missing
        let plan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [
                slot(
                    id: "ko_specialized",
                    lang: "ko",
                    release: true,
                    download: true,
                    model: "ko_stt2_v1",
                    commercialUseStatus: "accepted",
                    proof: proof
                )
            ])
        )
        #expect(plan.choice == .fallback)
        #expect(plan.reason == "missing_acceptance_proof")
    }

    @Test func falseProofAndUnacceptedCommercialUseFailClosed() {
        let falseProof = slot(
            id: "ko_specialized",
            lang: "ko",
            release: true,
            download: true,
            model: "ko_stt2_v1",
            commercialUseStatus: "accepted",
            proof: [
                "commercial_use_license": true,
                "model_artifact_checksum": false
            ]
        )
        let falseProofPlan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [falseProof])
        )
        #expect(falseProofPlan.choice == .fallback)
        #expect(falseProofPlan.reason == "missing_acceptance_proof")

        let unacceptedCommercialUse = slot(
            id: "ko_specialized",
            lang: "ko",
            release: true,
            download: true,
            model: "ko_stt2_v1",
            commercialUseStatus: "pending",
            proof: [
                "commercial_use_license": true,
                "model_artifact_checksum": true
            ]
        )
        let commercialUsePlan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [unacceptedCommercialUse])
        )
        #expect(commercialUsePlan.choice == .fallback)
        #expect(commercialUsePlan.reason == "commercial_use_not_accepted")
    }

    @Test func decodesRealisticCatalogAndFailsClosedForEveryLanguage() throws {
        // Mirrors the speech skill catalog: all regional slots are blocked.
        let json = """
        {
          "default_fallback_model_id": "large_multilingual",
          "required_acceptance_proof_keys": ["commercial_use_license", "model_artifact_checksum"],
          "app_language_selection": [
            {"app_language_code": "ko", "preferred_slot_id": "ko_specialized", "fallback_model_id": "large_multilingual"},
            {"app_language_code": "de", "preferred_slot_id": "de_specialized", "fallback_model_id": "large_multilingual"},
            {"app_language_code": "*", "preferred_slot_id": "multilingual_fallback", "fallback_model_id": "large_multilingual"}
          ],
          "candidate_slots": [
            {"id": "ko_specialized", "language_code": "ko", "status": "blocked_pending_model_selection", "commercial_use_status": "not_selected", "selected_model_id": "", "download_enabled": false, "release_candidate": false, "proof": {}},
            {"id": "de_specialized", "language_code": "de", "status": "blocked_pending_model_selection", "commercial_use_status": "not_selected", "selected_model_id": "", "download_enabled": false, "release_candidate": false, "proof": {}},
            {"id": "multilingual_fallback", "language_code": "*", "status": "verified_internal_fallback", "commercial_use_status": "accepted", "selected_model_id": "large_multilingual", "download_enabled": false, "release_candidate": false, "proof": {}}
          ]
        }
        """
        let catalog = try JSONDecoder().decode(
            WhisperRecognitionSTT2RegionalCatalog.self,
            from: Data(json.utf8)
        )
        for language in ["ko", "de", "fr", "en"] {
            let plan = WhisperRecognitionSTT2SelectionPlanner.plan(appLanguageCode: language, catalog: catalog)
            #expect(plan.choice == .fallback)
            #expect(plan.modelID == "large_multilingual")
        }
    }
}
