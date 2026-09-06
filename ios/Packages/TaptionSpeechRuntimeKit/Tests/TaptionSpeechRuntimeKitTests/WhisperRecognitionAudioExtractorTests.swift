@preconcurrency import AVFoundation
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

    @Test("Canonical recognition CAF windows use direct PCM frame slicing")
    func canonicalPCMWindowExtraction() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "WhisperRecognitionAudioExtractorTests-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("canonical.caf")
        try writeCanonicalCAF(to: sourceURL, frameCount: 32_000)

        let result = try await WhisperRecognitionMediaAudioExtractor().extractAudio(
            request: WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: sourceURL,
                outputDirectory: directory,
                maximumDuration: 0.5,
                startTime: 0.25,
                preprocessingMode: .filterOff
            )
        )

        #expect(result.extractionRoute == .canonicalPCMWindow)
        #expect(result.extractionAttemptCount == 1)
        #expect(result.recoveredFailure == nil)
        #expect(result.rawAudioURL != sourceURL)
        let extractedFile = try AVAudioFile(forReading: result.audioURL)
        #expect(abs(extractedFile.processingFormat.sampleRate - 16_000) < 0.5)
        #expect(extractedFile.processingFormat.channelCount == 1)
        #expect(extractedFile.length == 8_000)
        let firstFrame = try #require(
            AVAudioPCMBuffer(pcmFormat: extractedFile.processingFormat, frameCapacity: 1)
        )
        try extractedFile.read(into: firstFrame, frameCount: 1)
        let firstSample = try #require(firstFrame.floatChannelData?[0][0])
        #expect(firstSample > 0.2)
    }

    @Test("Only transient AVFoundation extraction failures are retryable")
    func extractionFailureRetryPolicy() {
        let interrupted = WhisperRecognitionAudioExtractionFailure(
            stage: .readerCompletion,
            route: .assetReaderWriter,
            sourceStartTime: 180.426,
            requestedDuration: 8,
            attemptCount: 1,
            readerStatusRawValue: AVAssetReader.Status.failed.rawValue,
            errorDomain: AVFoundationErrorDomain,
            errorCode: -11_847
        )
        let diskFailure = WhisperRecognitionAudioExtractionFailure(
            stage: .audioFileWrite,
            route: .canonicalPCMWindow,
            sourceStartTime: 180.426,
            requestedDuration: 8,
            attemptCount: 1,
            errorDomain: NSCocoaErrorDomain,
            errorCode: CocoaError.fileWriteOutOfSpace.rawValue
        )

        #expect(interrupted.isRetryable)
        #expect(!diskFailure.isRetryable)
        let description = String(
            describing: WhisperRecognitionAudioExtractionError.exportFailed(interrupted)
        )
        #expect(description.contains("stage=reader_completion"))
        #expect(description.contains("error_domain=AVFoundationErrorDomain"))
        #expect(description.contains("error_code=-11847"))
    }

    private func writeCanonicalCAF(to url: URL, frameCount: AVAudioFrameCount) throws {
        let format = try #require(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 16_000,
                channels: 1,
                interleaved: false
            )
        )
        let file = try AVAudioFile(
            forWriting: url,
            settings: format.settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount))
        buffer.frameLength = frameCount
        let samples = try #require(buffer.floatChannelData?[0])
        for frame in 0..<Int(frameCount) {
            samples[frame] = frame < 4_000 ? -0.25 : 0.25
        }
        try file.write(from: buffer)
    }
}
