import Testing
import TaptionSpeechPolicy

struct VoiceInputRecordingQualityPolicyTests {
    @Test func exposesTheFrozenPublicContractVersion() {
        #expect(TaptionSpeechPolicyVersion.current == "01.02.00")
    }

    @Test func classifiesClippingBeforeLowVolume() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.001, peak: 1.0) == .clipping)
    }

    @Test func classifiesLowVolumeAndHealthyInput() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.01, peak: 0.4) == .lowVolume)
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.12, peak: 0.5) == .ok)
    }

    @Test func monitorRequiresAndClearsASustainedWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        #expect(monitor.ingest(rms: 0.3, peak: 1.0) == .ok)

        for _ in 0..<23 { monitor.ingest(rms: 0.3, peak: 0.99) }
        #expect(monitor.warning == .clipping)

        for _ in 0..<24 { monitor.ingest(rms: 0.12, peak: 0.5) }
        #expect(monitor.warning == .ok)
    }

    @Test func resetClearsTheWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 1, warnRatio: 1)
        monitor.ingest(rms: 0.005, peak: 0.2)
        #expect(monitor.warning == .lowVolume)
        monitor.reset()
        #expect(monitor.warning == .ok)
    }

    @Test func regionalSTT2SelectionFailsClosedUntilEveryProofExists() {
        let catalog = PackagedWhisperRecognitionSTT2RegionalCatalog(
            defaultFallbackModelID: "large_multilingual",
            requiredAcceptanceProofKeys: ["license", "checksum"],
            appLanguageSelection: [
                .init(
                    appLanguageCode: "ko",
                    preferredSlotID: "ko-specialized",
                    fallbackModelID: "large_multilingual"
                )
            ],
            candidateSlots: [
                .init(
                    id: "ko-specialized",
                    languageCode: "ko",
                    status: "candidate",
                    commercialUseStatus: "accepted",
                    selectedModelID: "ko-v1",
                    downloadEnabled: true,
                    releaseCandidate: true,
                    proof: ["license": true]
                )
            ]
        )
        let blocked = PackagedWhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: "ko",
            catalog: catalog
        )
        #expect(blocked.choice == .fallback)
        #expect(blocked.reason == "missing_acceptance_proof")

        let acceptedCatalog = PackagedWhisperRecognitionSTT2RegionalCatalog(
            defaultFallbackModelID: catalog.defaultFallbackModelID,
            requiredAcceptanceProofKeys: catalog.requiredAcceptanceProofKeys,
            appLanguageSelection: catalog.appLanguageSelection,
            candidateSlots: [
                .init(
                    id: "ko-specialized",
                    languageCode: "ko",
                    status: "candidate",
                    commercialUseStatus: "accepted",
                    selectedModelID: "ko-v1",
                    downloadEnabled: true,
                    releaseCandidate: true,
                    proof: ["license": true, "checksum": true]
                )
            ]
        )
        #expect(
            PackagedWhisperRecognitionSTT2SelectionPlanner.plan(
                appLanguageCode: "ko",
                catalog: acceptedCatalog
            ).choice == .regional
        )
    }

    @Test func regionalSTT2SelectionRejectsFalseProofAndUnacceptedCommercialUse() {
        func plan(commercialUseStatus: String, checksumProof: Bool) -> PackagedWhisperRecognitionSTT2SelectionPlanner.Plan {
            PackagedWhisperRecognitionSTT2SelectionPlanner.plan(
                appLanguageCode: "ko",
                catalog: PackagedWhisperRecognitionSTT2RegionalCatalog(
                    defaultFallbackModelID: "large_multilingual",
                    requiredAcceptanceProofKeys: ["license", "checksum"],
                    appLanguageSelection: [
                        .init(
                            appLanguageCode: "ko",
                            preferredSlotID: "ko-specialized",
                            fallbackModelID: "large_multilingual"
                        )
                    ],
                    candidateSlots: [
                        .init(
                            id: "ko-specialized",
                            languageCode: "ko",
                            status: "candidate",
                            commercialUseStatus: commercialUseStatus,
                            selectedModelID: "ko-v1",
                            downloadEnabled: true,
                            releaseCandidate: true,
                            proof: ["license": true, "checksum": checksumProof]
                        )
                    ]
                )
            )
        }

        #expect(plan(commercialUseStatus: "accepted", checksumProof: false).reason == "missing_acceptance_proof")
        #expect(plan(commercialUseStatus: "pending", checksumProof: true).reason == "commercial_use_not_accepted")
    }
}
