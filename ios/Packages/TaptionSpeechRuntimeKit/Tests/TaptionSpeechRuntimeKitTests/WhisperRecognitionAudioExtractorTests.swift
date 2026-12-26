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

    @Test("Decoded measurements match the actual PCM, without a separate measurement pass")
    func decodedMeasurementsPreservePCMAndProcessing() async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("levels.wav")
        try writeLevels(to: source)
        let sourceBytes = try Data(contentsOf: source)
        let progress = ProgressEvents()
        let result = try await WhisperRecognitionMediaAudioExtractor().extractAudio(
            request: .init(sourceMediaURL: source, outputDirectory: directory, maximumDuration: 4),
            progress: { progress.append($0) })
        #expect(result.preparationMetrics?.reusedDecodedMeasurements == true)
        #expect(result.preparationMetrics?.measurementSeconds == 0)
        #expect(!progress.values.contains { $0.stage == .measuring })
        #expect(progress.values.contains { $0.stage == .extracting && $0.fraction == 1 })
        #expect(progress.values.contains { $0.stage == .processing && $0.fraction == 1 })
        let raw = try readSamples(result.rawAudioURL)
        let processed = try readSamples(result.audioURL)
        #expect(raw.count == 64_000 && processed.count == raw.count)
        let rms = sqrt(raw.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(raw.count))
        #expect(abs(result.preprocessingMetrics.inputRMSDBFS - 20 * log10(rms)) < 1e-9)
        #expect(abs(result.preprocessingMetrics.inputPeakDBFS - 20 * log10(0.25)) < 1e-9)
        // These fixture levels are above the target RMS and below the limiter.
        // Only the two quiet levels should be attenuated; they discriminate the
        // filtered path from a pass-through implementation.
        let expected = raw.map { abs($0) < 0.01 ? $0 * 0.55 : $0 }
        #expect(zip(processed, expected).allSatisfy { abs($0 - $1) <= 1.0 / 32_768 })
        #expect(zip(processed, raw).contains { abs($0 - $1) > 0.001 })
        #expect(try Data(contentsOf: source) == sourceBytes)
        for stage in [WhisperRecognitionAudioPreparationProgress.Stage.extracting, .processing] {
            let fractions = progress.values.filter { $0.stage == stage }.compactMap(\.fraction)
            #expect(fractions == fractions.sorted())
            #expect(fractions.allSatisfy { (0...1).contains($0) })
            #expect(fractions.count <= 101)
        }
    }

    @Test("Offset asset ranges fall back to measuring the written audio")
    func offsetAssetFallsBackToFileMeasurements() async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("levels.wav")
        try writeLevels(to: source)
        let asset = AVURLAsset(url: source)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let composition = AVMutableComposition()
        let outputTrack = try #require(composition.addMutableTrack(withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid))
        try outputTrack.insertTimeRange(.init(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 16_000)),
            of: track, at: CMTime(seconds: 0.5, preferredTimescale: 16_000))
        let progress = ProgressEvents()
        let result = try await WhisperRecognitionMediaAudioExtractor().extractAudio(
            request: WhisperRecognitionAudioAssetExtractionRequest(sourceAsset: composition,
                sourceMediaURL: source, outputDirectory: directory, maximumDuration: 0.5, startTime: 0.75), progress: { progress.append($0) })
        #expect(result.preparationMetrics?.reusedDecodedMeasurements == false)
        #expect(progress.values.contains { $0.stage == .measuring })
        let raw = try readSamples(result.rawAudioURL)
        let rms = sqrt(raw.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(raw.count))
        #expect(abs(result.preprocessingMetrics.inputRMSDBFS - 20 * log10(rms)) < 1e-9)
    }

    @Test("Cancellation during measurement or processing removes partial derivatives",
          arguments: [WhisperRecognitionAudioPreparationProgress.Stage.measuring, .processing])
    func preparationCancellationRemovesPartialFiles(stage: WhisperRecognitionAudioPreparationProgress.Stage) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("canonical.caf")
        try writeCanonicalCAF(to: source, frameCount: 64_000)
        let task = Task {
            try await WhisperRecognitionMediaAudioExtractor().extractAudio(
                request: .init(sourceMediaURL: source, outputDirectory: directory, maximumDuration: 4),
                progress: { value in
                    if value.stage == stage && value.fraction == nil {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                })
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled preparation returned an audio file")
        } catch is CancellationError { }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["canonical.caf"])
    }

    private final class ProgressEvents: @unchecked Sendable {
        private let lock = NSLock()
        private var events: [WhisperRecognitionAudioPreparationProgress] = []
        func append(_ event: WhisperRecognitionAudioPreparationProgress) { lock.withLock { events.append(event) } }
        var values: [WhisperRecognitionAudioPreparationProgress] { lock.withLock { events } }
    }

    private func fixtureDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("QUE014A472-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func writeLevels(to url: URL) throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000,
                                               channels: 1, interleaved: false))
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false], commonFormat: .pcmFormatFloat32,
            interleaved: false)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 64_000))
        buffer.frameLength = 64_000
        let levels: [Float] = [-0.25, -0.005, 0.005, 0.25]
        for index in 0..<64_000 { buffer.floatChannelData![0][index] = levels[index % levels.count] }
        try file.write(from: buffer)
    }

    private func readSamples(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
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

    @Test("PTS offset and mid-stream gap are padded with exact silence samples")
    func ptsOffsetAndMidStreamGapArePaddedWithExactSilenceSamples() async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("tone.wav")
        try writeConstantTone(to: source, frameCount: 8_000, amplitude: 0.25)
        let asset = AVURLAsset(url: source)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let composition = AVMutableComposition()
        let outTrack = try #require(composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ))
        let halfSecond = CMTime(value: 8_000, timescale: 16_000)
        // Clip 1 at 0.25s..0.75s (4000..12000), Clip 2 at 1.25s..1.75s (20000..28000)
        try outTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: halfSecond),
            of: track,
            at: CMTime(value: 4_000, timescale: 16_000)
        )
        try outTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: halfSecond),
            of: track,
            at: CMTime(value: 20_000, timescale: 16_000)
        )

        let result = try await WhisperRecognitionMediaAudioExtractor().extractAudio(
            request: WhisperRecognitionAudioAssetExtractionRequest(
                sourceAsset: composition,
                sourceMediaURL: source,
                outputDirectory: directory,
                maximumDuration: 1.75,
                startTime: 0,
                preprocessingMode: .filterOff
            )
        )
        #expect(result.sourceStartTime == 0)
        let samples = try readSamples(result.rawAudioURL)
        #expect(samples.count == 28_000)
        #expect(samples[0..<3_950].allSatisfy { abs($0) < 0.001 })
        #expect(samples[4_100..<11_900].contains { abs($0) > 0.1 })
        #expect(samples[12_100..<19_900].allSatisfy { abs($0) < 0.001 })
        #expect(samples[20_100..<27_900].contains { abs($0) > 0.1 })
    }

    @Test("Canonical PCM window returns sample-aligned source start time")
    func canonicalPCMWindowReturnsSampleAlignedSourceStartTime() async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("canonical.caf")
        try writeCanonicalCAF(to: sourceURL, frameCount: 32_000)

        let result = try await WhisperRecognitionMediaAudioExtractor().extractAudio(
            request: WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: sourceURL,
                outputDirectory: directory,
                maximumDuration: 0.5,
                startTime: 0.25003,
                preprocessingMode: .filterOff
            )
        )
        #expect(result.sourceStartTime == 4_000.0 / 16_000.0)
    }

    private func writeConstantTone(to url: URL, frameCount: AVAudioFrameCount, amplitude: Float) throws {
        let format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ))
        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount))
        buffer.frameLength = frameCount
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<Int(frameCount) {
            samples[index] = index.isMultiple(of: 2) ? amplitude : -amplitude
        }
        try file.write(from: buffer)
    }
}
