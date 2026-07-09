import Foundation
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
        proof: [String: String] = [:]
    ) -> WhisperRecognitionSTT2RegionalCatalog.CandidateSlot {
        .init(
            id: id, languageCode: lang, status: "test", selectedModelID: model,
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
        let proof = ["commercial_use_license": "ok", "model_artifact_checksum": "abc"]
        let plan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [
                slot(id: "ko_specialized", lang: "ko", release: true, download: true, model: "ko_stt2_v1", proof: proof)
            ])
        )
        #expect(plan.choice == .regional)
        #expect(plan.modelID == "ko_stt2_v1")
        #expect(plan.reason == "accepted")
    }

    @Test func releaseCandidateMissingOneProofKeyFallsBack() {
        let proof = ["commercial_use_license": "ok"] // checksum missing
        let plan = WhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog(slots: [
                slot(id: "ko_specialized", lang: "ko", release: true, download: true, model: "ko_stt2_v1", proof: proof)
            ])
        )
        #expect(plan.choice == .fallback)
        #expect(plan.reason == "missing_acceptance_proof")
    }

    @Test func decodesRealisticCatalogAndFailsClosedForEveryLanguage() throws {
        // Mirrors docs/speech_stt/STT2_REGIONAL_MODEL_CATALOG.json: all slots blocked.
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
            {"id": "ko_specialized", "language_code": "ko", "status": "blocked_pending_model_selection", "selected_model_id": "", "download_enabled": false, "release_candidate": false, "proof": {}},
            {"id": "de_specialized", "language_code": "de", "status": "blocked_pending_model_selection", "selected_model_id": "", "download_enabled": false, "release_candidate": false, "proof": {}},
            {"id": "multilingual_fallback", "language_code": "*", "status": "verified_internal_fallback", "selected_model_id": "large_multilingual", "download_enabled": false, "release_candidate": false, "proof": {}}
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
