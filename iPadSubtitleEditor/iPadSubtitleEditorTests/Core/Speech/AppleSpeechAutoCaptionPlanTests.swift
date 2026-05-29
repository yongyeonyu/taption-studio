import Foundation
import Testing
@testable import iPadSubtitleEditor

struct AppleSpeechAutoCaptionPlanTests {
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
}
