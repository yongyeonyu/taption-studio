import AVFoundation
import Foundation
import Testing
@testable import Taption

@Suite(.serialized)
struct LiveVoiceInputVADProcessorTests {
    @Test func serialProcessorPreservesBufferOrderGainAndRecordedDuration() async throws {
        let format = try #require(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                channels: 1,
                interleaved: false
            )
        )
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("live-vad-processor-\(UUID().uuidString)")
            .appendingPathExtension("caf")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let recordingFile = try AVAudioFile(
            forWriting: outputURL,
            settings: format.settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
        let converter = try VoiceInputPCMInt16MonoConverter(
            sourceFormat: format,
            targetSampleRate: 16_000
        )
        let detector = try VoiceInputWebRTCVADStream(sampleRate: 16_000)
        let frameCount: AVAudioFrameCount = 480
        let sourceLevels: [Float] = [0.01, 0.02, 0.03, 0.04, 0.05]
        let gainDecibels = 6.0
        var processor: LiveVoiceInputLiveVADProcessor? = LiveVoiceInputLiveVADProcessor(
            owner: nil,
            recordingFile: recordingFile,
            converter: converter,
            detector: detector,
            gainDecibels: gainDecibels,
            sampleRate: format.sampleRate
        )

        for level in sourceLevels {
            let buffer = try #require(
                AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
            )
            buffer.frameLength = frameCount
            let samples = try #require(buffer.floatChannelData?[0])
            for index in 0..<Int(frameCount) {
                samples[index] = level
            }
            processor?.process(buffer: buffer)
        }

        let finalized = try await processor?.finalizeSegments()
        let expectedFrameCount = Int64(frameCount) * Int64(sourceLevels.count)
        #expect(finalized?.duration == Double(expectedFrameCount) / format.sampleRate)
        processor = nil

        let recordedFile = try AVAudioFile(forReading: outputURL)
        #expect(recordedFile.length == expectedFrameCount)
        let recorded = try #require(
            AVAudioPCMBuffer(
                pcmFormat: recordedFile.processingFormat,
                frameCapacity: AVAudioFrameCount(recordedFile.length)
            )
        )
        try recordedFile.read(into: recorded)
        let recordedSamples = try #require(recorded.floatChannelData?[0])
        let gain = Float(pow(10, gainDecibels / 20))
        for (chunkIndex, sourceLevel) in sourceLevels.enumerated() {
            let sampleIndex = chunkIndex * Int(frameCount) + Int(frameCount / 2)
            #expect(abs(recordedSamples[sampleIndex] - sourceLevel * gain) < 0.0001)
        }
    }
}
