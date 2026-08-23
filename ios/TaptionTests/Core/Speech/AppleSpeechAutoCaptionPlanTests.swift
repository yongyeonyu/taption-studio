import Foundation
import Testing
@testable import Taption

struct AppleSpeechAutoCaptionPlanTests {
    @Test func speechTranscriberModelRequiresIOS26AndFrameworkAvailability() {
        #expect(
            AppleSpeechTranscriberModelAvailability.status(
                osMajorVersion: 25,
                frameworkAvailable: true
            ) == .requiresIOS26
        )
        #expect(
            AppleSpeechTranscriberModelAvailability.status(
                osMajorVersion: 26,
                frameworkAvailable: false
            ) == .frameworkUnavailable
        )
        #expect(
            AppleSpeechTranscriberModelAvailability.status(
                osMajorVersion: 26,
                frameworkAvailable: true
            ) == .available
        )
        #expect(
            AppleSpeechTranscriberModelAvailability.status(
                osMajorVersion: 27,
                frameworkAvailable: true
            ).isEnabled
        )
    }

    @Test func recognitionCatalogExposesAppleSpeechAsSystemManagedModel() {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: .appleSpeechTranscriber)

        #expect(descriptor?.displayName == "Apple SpeechTranscriber")
        #expect(descriptor?.family == "Apple Speech")
        #expect(descriptor?.gate == .systemManaged)
        #expect(descriptor?.isRuntimeDownloadSupported == false)
        #expect(
            WhisperRecognitionModelCatalog.primaryDescriptors.first?.id
                == .appleSpeechTranscriber
        )
    }

    @Test func plannerPrefersSpeechTranscriberOnIOS26WhenSupported() {
        let plan = AppleSpeechAutoCaptionPlanner.plan(
            for: AppleSpeechAutoCaptionCapabilitySnapshot(
                osMajorVersion: 26,
                speechTranscriberSupported: true,
                dictationTranscriberSupported: true,
                sfSpeechRecognizerAvailable: true,
                sfSpeechRecognizerSupportsOnDevice: true
            )
        )

        #expect(plan.backend == .speechTranscriber)
        #expect(plan.keepsAudioOnDevice == true)
        #expect(plan.requiresAssetInstallation == true)
        #expect(plan.mayUseNetwork == false)
        #expect(plan.fallbackReason == nil)
    }

    @Test func plannerFallsBackToDictationTranscriberOnIOS26WhenSpeechTranscriberIsUnavailable() {
        let plan = AppleSpeechAutoCaptionPlanner.plan(
            for: AppleSpeechAutoCaptionCapabilitySnapshot(
                osMajorVersion: 26,
                speechTranscriberSupported: false,
                dictationTranscriberSupported: true,
                sfSpeechRecognizerAvailable: true,
                sfSpeechRecognizerSupportsOnDevice: true
            )
        )

        #expect(plan.backend == .dictationTranscriber)
        #expect(plan.keepsAudioOnDevice == true)
        #expect(plan.requiresAssetInstallation == true)
        #expect(plan.fallbackReason == "SpeechTranscriber support unavailable.")
    }

    @Test func plannerUsesOnDeviceSFSpeechRecognizerOnOlderOS() {
        let plan = AppleSpeechAutoCaptionPlanner.plan(
            for: AppleSpeechAutoCaptionCapabilitySnapshot(
                osMajorVersion: 18,
                speechTranscriberSupported: false,
                dictationTranscriberSupported: false,
                sfSpeechRecognizerAvailable: true,
                sfSpeechRecognizerSupportsOnDevice: true
            )
        )

        #expect(plan.backend == .sfSpeechRecognizerOnDevice)
        #expect(plan.keepsAudioOnDevice == true)
        #expect(plan.requiresAssetInstallation == false)
        #expect(plan.mayUseNetwork == false)
    }

    @Test func plannerBlocksNetworkFallbackWithoutExplicitOptIn() {
        let plan = AppleSpeechAutoCaptionPlanner.plan(
            for: AppleSpeechAutoCaptionCapabilitySnapshot(
                osMajorVersion: 18,
                speechTranscriberSupported: false,
                dictationTranscriberSupported: false,
                sfSpeechRecognizerAvailable: true,
                sfSpeechRecognizerSupportsOnDevice: false,
                userAllowsNetworkRecognition: false
            )
        )

        #expect(plan.backend == .unsupported)
        #expect(plan.mayUseNetwork == false)
        #expect(plan.fallbackReason == "On-device speech recognition unavailable and network fallback not allowed.")
    }

    @Test func plannerAllowsServerFallbackOnlyWhenExplicitlyEnabled() {
        let plan = AppleSpeechAutoCaptionPlanner.plan(
            for: AppleSpeechAutoCaptionCapabilitySnapshot(
                osMajorVersion: 18,
                speechTranscriberSupported: false,
                dictationTranscriberSupported: false,
                sfSpeechRecognizerAvailable: true,
                sfSpeechRecognizerSupportsOnDevice: false,
                userAllowsNetworkRecognition: true
            )
        )

        #expect(plan.backend == .sfSpeechRecognizerServer)
        #expect(plan.keepsAudioOnDevice == false)
        #expect(plan.mayUseNetwork == true)
    }

    @Test func mapperBuildsSubtitleSegmentsFromFinalChunks() {
        let segments = SpeechAutoCaptionSegmentMapper.subtitleSegments(
            from: [
                AppleSpeechTranscriptionChunk(
                    startTime: 1.2,
                    endTime: 2.8,
                    text: "  First line  ",
                    backend: .speechTranscriber,
                    localeIdentifier: "ko-KR"
                ),
                AppleSpeechTranscriptionChunk(
                    startTime: 3.0,
                    endTime: 4.0,
                    text: "Second\n line",
                    backend: .dictationTranscriber,
                    localeIdentifier: "en-US"
                )
            ]
        )

        #expect(segments.count == 2)
        #expect(segments[0].index == 1)
        #expect(segments[0].text == "First line")
        #expect(segments[0].source == "Apple Speech (ko-KR)")
        #expect(segments[1].index == 2)
        #expect(segments[1].text == "Second\nline")
        #expect(segments[1].source == "Apple Dictation (en-US)")
    }

    @Test func mapperSkipsVolatileOrEmptyChunksAndNormalizesTiming() {
        let segments = SpeechAutoCaptionSegmentMapper.subtitleSegments(
            from: [
                AppleSpeechTranscriptionChunk(
                    startTime: 3.0,
                    endTime: 3.0,
                    text: "short",
                    backend: .speechTranscriber
                ),
                AppleSpeechTranscriptionChunk(
                    startTime: -1.0,
                    endTime: 0.0,
                    text: "   ",
                    backend: .speechTranscriber
                ),
                AppleSpeechTranscriptionChunk(
                    startTime: 1.0,
                    endTime: 2.0,
                    text: "volatile",
                    isFinal: false,
                    backend: .speechTranscriber
                )
            ]
        )

        #expect(segments.count == 1)
        #expect(segments[0].start == 3.0)
        #expect(abs(segments[0].end - 3.1) < 0.0001)
        #expect(segments[0].text == "short")
    }

    @Test func stt2MapperPreservesOverlappingAppleConfidenceAfterSharedTimingPackaging() {
        let rows = SpeechAutoCaptionSegmentMapper.stt2DraftRows(
            from: [
                AppleSpeechTranscriptionChunk(
                    startTime: 1,
                    endTime: 2,
                    text: "first",
                    confidence: 0.8,
                    backend: .speechTranscriber,
                    localeIdentifier: "en-US"
                ),
                AppleSpeechTranscriptionChunk(
                    startTime: 2,
                    endTime: 3,
                    text: "second",
                    confidence: 0.6,
                    backend: .speechTranscriber,
                    localeIdentifier: "en-US"
                )
            ],
            framesPerSecond: 30,
            jobID: UUID()
        )

        #expect(!rows.isEmpty)
        #expect(rows.allSatisfy { $0.state == .stableDraft })
        #expect(rows.allSatisfy { $0.sourceWindowID != nil })
        #expect(rows.compactMap(\.confidence).allSatisfy { $0 >= 0.6 && $0 <= 0.8 })
    }

    @Test func runtimeFinalizationSortsAndDeduplicatesFinalChunks() {
        let duplicate = AppleSpeechTranscriptionChunk(
            startTime: 2,
            endTime: 3,
            text: "Second",
            backend: .speechTranscriber,
            localeIdentifier: "en-US"
        )
        let chunks = AppleSpeechTranscriberRecognitionRuntime.finalizedChunks([
            duplicate,
            AppleSpeechTranscriptionChunk(
                startTime: 0,
                endTime: 1,
                text: "First",
                backend: .speechTranscriber,
                localeIdentifier: "en-US"
            ),
            duplicate,
            AppleSpeechTranscriptionChunk(
                startTime: 4,
                endTime: 5,
                text: "volatile",
                isFinal: false,
                backend: .speechTranscriber
            )
        ])

        #expect(chunks.map(\.text) == ["First", "Second"])
    }

    @Test func finalPacketCarriesAppleSegmentsIntoExistingSubtitlePublishPipeline() throws {
        let segments = SpeechAutoCaptionSegmentMapper.subtitleSegments(
            from: [
                AppleSpeechTranscriptionChunk(
                    startTime: 1,
                    endTime: 2,
                    text: "Apple row",
                    backend: .speechTranscriber,
                    localeIdentifier: "en-US"
                )
            ]
        )
        let packet = ContentViewModel.appleSpeechTranscriberFinalPacket(
            segments: segments,
            duration: 10,
            resolvedLocaleIdentifier: "en-US",
            audioPreprocessingMetrics: nil,
            timelineFramesPerSecond: 29.97,
            vadSpeechRanges: [RecognitionTimeRange(start: 2, end: 3)],
            vadAnalysisStatus: "complete"
        )

        #expect(packet.isFinal)
        #expect(packet.progress.isComplete)
        #expect(packet.progress.fraction == 1)
        #expect(packet.resolvedLocaleIdentifier == "en-US")
        #expect(packet.snapshot.rows.map(\.text) == ["Apple row"])
        #expect(packet.snapshot.rows.allSatisfy { $0.state == .stableDraft })
        #expect(packet.windowRange == RecognitionTimeRange(start: 0, end: 10))
        #expect(packet.vadWindowPolicy == .productionDefault)
        #expect(packet.vadSpeechRanges == [RecognitionTimeRange(start: 2, end: 3)])
        #expect(packet.vadAnalysisStatus == "complete")
        #expect(packet.dlTimingProfile == nil)
        let provenance = try #require(packet.speechAnalysisProvenances.first)
        #expect(provenance.purpose == "word_boundary")
        #expect(provenance.strategyID == "apple_speechtranscriber_system_segmentation")
        #expect(provenance.sourceFPS == 29.97)
        #expect(provenance.components.first?.artifactSHA256 == "unavailable_system_managed")
        #expect(
            provenance.parameters.contains {
                $0.key == "word_boundary_available" && $0.value == "false"
            }
        )
    }
}
