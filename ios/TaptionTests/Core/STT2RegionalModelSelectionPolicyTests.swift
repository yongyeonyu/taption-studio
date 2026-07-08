import Foundation
import Testing

@testable import Taption

struct STT2RegionalModelSelectionPolicyTests {
    typealias Policy = STT2RegionalModelSelectionPolicy

    private let requiredProof: Set<String> = ["commercial_use_license", "model_artifact_checksum", "runtime_compatibility"]

    private func provenSlot(id: String) -> Policy.CandidateSlot {
        Policy.CandidateSlot(
            id: id,
            downloadEnabled: true,
            releaseCandidate: true,
            commercialUseAccepted: true,
            presentProofKeys: requiredProof
        )
    }

    private func blockedSlot(id: String) -> Policy.CandidateSlot {
        // Matches the current catalog state: every gate closed, no proof.
        Policy.CandidateSlot(
            id: id,
            downloadEnabled: false,
            releaseCandidate: false,
            commercialUseAccepted: false,
            presentProofKeys: []
        )
    }

    private let mappings: [Policy.AppLanguageMapping] = [
        Policy.AppLanguageMapping(appLanguageCode: "ko", preferredSlotID: "ko_specialized", fallbackModelID: "large_multilingual"),
        Policy.AppLanguageMapping(appLanguageCode: "de", preferredSlotID: "de_specialized", fallbackModelID: "large_multilingual"),
        Policy.AppLanguageMapping(appLanguageCode: "*", preferredSlotID: "multilingual_fallback", fallbackModelID: "large_multilingual")
    ]

    @Test func slotIsSelectableOnlyWhenAllGatesAndProofsPass() {
        #expect(Policy.isSlotSelectable(provenSlot(id: "ko_specialized"), requiredProofKeys: requiredProof))

        // Any single closed gate blocks selection.
        let noDownload = Policy.CandidateSlot(
            id: "ko_specialized", downloadEnabled: false, releaseCandidate: true,
            commercialUseAccepted: true, presentProofKeys: requiredProof
        )
        #expect(!Policy.isSlotSelectable(noDownload, requiredProofKeys: requiredProof))

        // Missing a required proof key blocks selection.
        let missingProof = Policy.CandidateSlot(
            id: "ko_specialized", downloadEnabled: true, releaseCandidate: true,
            commercialUseAccepted: true, presentProofKeys: ["commercial_use_license"]
        )
        #expect(!Policy.isSlotSelectable(missingProof, requiredProofKeys: requiredProof))
    }

    @Test func planSelectsProvenRegionalSlotForAppLanguage() {
        let selection = Policy.plan(
            appLanguageCode: "ko",
            mappings: mappings,
            slots: [provenSlot(id: "ko_specialized"), blockedSlot(id: "de_specialized")],
            requiredProofKeys: requiredProof,
            defaultFallbackModelID: "large_multilingual"
        )
        #expect(selection == .regionalSlot(id: "ko_specialized"))
    }

    @Test func planFallsBackWhenPreferredSlotBlockedOrMissing() {
        // Current catalog state: slot present but every gate closed → fallback.
        let blocked = Policy.plan(
            appLanguageCode: "ko",
            mappings: mappings,
            slots: [blockedSlot(id: "ko_specialized")],
            requiredProofKeys: requiredProof,
            defaultFallbackModelID: "large_multilingual"
        )
        #expect(blocked == .fallbackModel(id: "large_multilingual"))

        // Preferred slot absent entirely → fallback.
        let missing = Policy.plan(
            appLanguageCode: "ko",
            mappings: mappings,
            slots: [],
            requiredProofKeys: requiredProof,
            defaultFallbackModelID: "large_multilingual"
        )
        #expect(missing == .fallbackModel(id: "large_multilingual"))
    }

    @Test func planUsesWildcardMappingForUnlistedLanguage() {
        let selection = Policy.plan(
            appLanguageCode: "fr",
            mappings: mappings,
            slots: [provenSlot(id: "multilingual_fallback")],
            requiredProofKeys: requiredProof,
            defaultFallbackModelID: "large_multilingual"
        )
        #expect(selection == .regionalSlot(id: "multilingual_fallback"))
    }

    @Test func planUsesDefaultFallbackWhenNoMappingOrEmptyFallback() {
        // No mapping at all (no wildcard) → default fallback.
        let noMapping = Policy.plan(
            appLanguageCode: "ko",
            mappings: [],
            slots: [],
            requiredProofKeys: requiredProof,
            defaultFallbackModelID: "large_multilingual"
        )
        #expect(noMapping == .fallbackModel(id: "large_multilingual"))

        // Mapping with an empty fallback id falls back to the catalog default.
        let emptyFallback = Policy.plan(
            appLanguageCode: "ko",
            mappings: [Policy.AppLanguageMapping(appLanguageCode: "ko", preferredSlotID: "ko_specialized", fallbackModelID: "")],
            slots: [blockedSlot(id: "ko_specialized")],
            requiredProofKeys: requiredProof,
            defaultFallbackModelID: "large_multilingual"
        )
        #expect(emptyFallback == .fallbackModel(id: "large_multilingual"))
    }

    @Test func planIsFullyFailClosedForCurrentCatalogState() {
        // Every regional slot blocked (the shipped catalog) → always fallback,
        // for every app language.
        let slots = [
            blockedSlot(id: "ko_specialized"),
            blockedSlot(id: "de_specialized"),
            blockedSlot(id: "multilingual_fallback")
        ]
        for language in ["ko", "de", "fr", "en"] {
            #expect(Policy.plan(
                appLanguageCode: language,
                mappings: mappings,
                slots: slots,
                requiredProofKeys: requiredProof,
                defaultFallbackModelID: "large_multilingual"
            ) == .fallbackModel(id: "large_multilingual"))
        }
    }
}
