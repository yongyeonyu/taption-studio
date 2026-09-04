import Foundation
import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Speech runtime audio preprocessing")
struct WhisperRecognitionAudioExtractorTests {
    @Test("Each mode preserves the fixed recognition-audio contract")
    func preprocessingPlans() {
        for mode in WhisperAudioPreprocessingMode.allCases {
            let plan = WhisperAudioPreprocessor.plan(mode: mode)

            #expect(plan.mode == mode)
            #expect(plan.outputSampleRate == 16_000)
            #expect(plan.channelCount == 1)
            #expect(!plan.modifiesSourceMedia)
            #expect(!plan.modifiesPlaybackAudio)
            #expect(plan.deletesTemporaryAudioOnClose)
            #expect(plan.settings == .conservative)
        }
    }

    @Test("Extraction requests clamp negative source time")
    func requestClampsStartTime() {
        let request = WhisperRecognitionAudioExtractionRequest(
            sourceMediaURL: URL(fileURLWithPath: "/tmp/source.mov"),
            outputDirectory: URL(fileURLWithPath: "/tmp/output", isDirectory: true),
            maximumDuration: 30,
            startTime: -3
        )

        #expect(request.startTime == 0)
        #expect(request.maximumDuration == 30)
    }
}
