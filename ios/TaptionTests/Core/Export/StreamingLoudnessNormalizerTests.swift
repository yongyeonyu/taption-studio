import AVFoundation
import Foundation
import Testing
@testable import Taption
import TaptionVideoOutputKit

struct StreamingLoudnessNormalizerTests {
    private func isNil<T>(_ value: T?) -> Bool {
        if case .none = value { return true }
        return false
    }

    private func sinePCM(frames: Int, channels: Int, sampleRate: Int = 48_000) -> Data {
        var data = Data(capacity: frames * channels * MemoryLayout<Int16>.size)
        for frame in 0..<frames {
            let value = Int16((sin(2 * Double.pi * 1_000 * Double(frame) / Double(sampleRate)) * 2_048).rounded())
            for _ in 0..<channels {
                var littleEndian = value.littleEndian
                withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
            }
        }
        return data
    }

    @Test func monoMeasurementMatchesFFmpegEBUR128Oracle() throws {
        // 1 kHz, 0.0625 peak, 48 kHz, 3 s. FFmpeg ebur128=peak=true reports
        // -27.1 LUFS integrated and -24.1 dBTP for this packed PCM fixture.
        let pcm = sinePCM(frames: 144_000, channels: 1)
        var analyzer = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 1))
        for start in stride(from: 0, to: pcm.count, by: 4_096) {
            let end = min(pcm.count, start + 4_096)
            let alignedEnd = end - ((end - start) % 2)
            try analyzer.append(interleavedS16LE: pcm.subdata(in: start..<alignedEnd))
        }
        let finished = analyzer.finish()
        let result = try #require(finished)
        #expect(abs(result.integratedLUFS - -27.1) <= 0.2)
        #expect(abs(result.truePeakDBTP - -24.1) <= 0.3)
        #expect(result.frameCount == 144_000)
    }

    @Test func stereoChannelEnergyMatchesFFmpegEBUR128Oracle() throws {
        // The same signal on two channels adds 3.01 LU under BS.1770 channel summation.
        let pcm = sinePCM(frames: 144_000, channels: 2)
        var analyzer = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 2))
        try analyzer.append(interleavedS16LE: pcm)
        let finished = analyzer.finish()
        let result = try #require(finished)
        #expect(abs(result.integratedLUFS - -24.1) <= 0.2)
        #expect(abs(result.truePeakDBTP - -24.1) <= 0.3)
        #expect(result.frameCount == 144_000)
    }

    @Test func analysisIsIndependentOfChunkBoundaries() throws {
        let pcm = sinePCM(frames: 48_000, channels: 2)
        var whole = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 2))
        var split = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 2))
        try whole.append(interleavedS16LE: pcm)
        let bytesPerFrame = 4
        let splitAt = 12_347 * bytesPerFrame
        try split.append(interleavedS16LE: pcm.subdata(in: 0..<splitAt))
        try split.append(interleavedS16LE: pcm.subdata(in: splitAt..<pcm.count))
        let wholeFinished = whole.finish()
        let splitFinished = split.finish()
        let expected = try #require(wholeFinished)
        let actual = try #require(splitFinished)
        #expect(abs(actual.integratedLUFS - expected.integratedLUFS) < 1e-9)
        #expect(abs(actual.truePeakDBTP - expected.truePeakDBTP) < 1e-9)
        #expect(actual.frameCount == expected.frameCount)
    }

    @Test func highFrequencyInterSamplePeaksMatchFFmpegWithSmoothEdges() throws {
        // 48 kHz, 0.4 peak, 3 s with a 100 ms edge fade. Independent FFmpeg
        // ebur128=peak=true readings are -8.0 dBTP at 8/15/19 kHz.
        for frequency in [8_000, 15_000, 19_000] {
            var pcm = Data(capacity: 144_000 * 2)
            for frame in 0..<144_000 {
                let envelope = min(1.0, min(Double(frame) / 4_800, Double(143_999 - frame) / 4_800))
                let wave = sin(2 * Double.pi * Double(frequency) * Double(frame) / 48_000 + 0.37)
                var sample = Int16((32_767 * 0.4 * envelope * wave).rounded()).littleEndian
                withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
            }
            var analyzer = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 1))
            try analyzer.append(interleavedS16LE: pcm)
            let finished = analyzer.finish()
            let result = try #require(finished)
            #expect(abs(result.truePeakDBTP - -8.0) <= 0.3)
        }
    }

    @Test func startAndPartialTailTransientsAreMetered() throws {
        var impulse = Int16(29_491).littleEndian // approximately 0.9 full scale
        let sample = withUnsafeBytes(of: &impulse) { Data($0) }
        var atStart = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 1))
        try atStart.append(interleavedS16LE: sample)
        let startMeasurement = atStart.finish()
        let startResult = try #require(startMeasurement)
        #expect(startResult.truePeakDBTP >= -1.1)

        var atTail = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 1))
        try atTail.append(interleavedS16LE: Data(repeating: 0, count: 96_000 * 2))
        try atTail.append(interleavedS16LE: sample)
        let tailMeasurement = atTail.finish()
        let tailResult = try #require(tailMeasurement)
        #expect(tailResult.truePeakDBTP >= -1.1)
    }

    @Test func silenceAndInvalidInputsDoNotProduceNormalization() throws {
        var silence = try #require(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 1))
        try silence.append(interleavedS16LE: Data(repeating: 0, count: 48_000 * 2))
        #expect(silence.finish() == nil)
        #expect(isNil(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 0)))
        #expect(isNil(StreamingLoudnessAnalyzer(sampleRate: 48_000, channelCount: 3)))
    }

    @Test func normalizationUsesOneGainAndClampsToTruePeakCeiling() {
        let measurement = StreamingLoudnessMeasurement(
            integratedLUFS: -20,
            truePeakDBTP: -4,
            frameCount: 48_000,
            sampleRate: 48_000,
            channelCount: 1
        )
        let plan = StreamingLoudnessNormalizationPlan.make(measurement: measurement, targetLUFS: -16)
        #expect(plan?.appliedGainDB == 2)
        #expect(plan?.targetWasLimitedByTruePeak == true)
        #expect(StreamingLoudnessNormalizationPlan.make(measurement: measurement, targetLUFS: -25) == nil)
    }

    @Test func pcmGainKeepsTheExactFrameByteCount() throws {
        var pcm = sinePCM(frames: 1_001, channels: 2)
        let originalCount = pcm.count
        try StreamingPCMUniformGain.apply(decibels: -6, toInterleavedS16LE: &pcm)
        #expect(pcm.count == originalCount)

        var peak = Data()
        var maximum = Int16.max.littleEndian
        withUnsafeBytes(of: &maximum) { peak.append(contentsOf: $0) }
        #expect(throws: StreamingLoudnessError.gainWouldClip) {
            try StreamingPCMUniformGain.apply(decibels: 6, toInterleavedS16LE: &peak)
        }
    }

    @Test func finalAudioIsMeasuredGainedEncodedAndReadBack() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("loudness-aac-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let inputURL = directory.appendingPathComponent("source.wav")
        let outputURL = directory.appendingPathComponent("output.m4a")
        let frameCount = 48_000 * 3
        let format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 48_000,
            channels: 1,
            interleaved: true
        ))
        let buffer = try #require(AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(frameCount)
        ))
        buffer.frameLength = AVAudioFrameCount(frameCount)
        let samples = try #require(buffer.int16ChannelData?[0])
        for frame in 0..<frameCount {
            samples[frame] = Int16((sin(2 * Double.pi * 1_000 * Double(frame) / 48_000) * 2_048).rounded())
        }
        do {
            let file = try AVAudioFile(
                forWriting: inputURL,
                settings: format.settings,
                commonFormat: .pcmFormatInt16,
                interleaved: true
            )
            try file.write(from: buffer)
        }

        let configuration = BackgroundBurnedExportOutputConfiguration(
            outputFormat: .mp4,
            renderWidth: 640,
            renderHeight: 360,
            frameRateNumerator: 30,
            frameRateDenominator: 1,
            videoCodecIdentifier: "h264",
            profileIdentifier: "test",
            bitDepth: 8,
            colorSpaceIdentifier: "bt709",
            videoAverageBitRate: 1_000_000,
            performanceModeIdentifier: "test",
            av1PresetIdentifier: nil,
            av1RateControlIdentifier: nil,
            av1ColorMetadata: nil,
            audioCodecIdentifier: "aac",
            audioSampleRate: 48_000,
            audioChannelCount: 1,
            audioBitRate: 128_000
        )
        let duration = CMTime(value: CMTimeValue(frameCount), timescale: 48_000)
        let source = BurnedSubtitleVideoExportSource.fileURL(inputURL)
        let measurement = try #require(await BurnedSubtitleVideoExportRenderer.measureContinuousAudio(
            source: source,
            duration: duration,
            outputConfiguration: configuration
        ))
        let plan = try #require(StreamingLoudnessNormalizationPlan.make(
            measurement: measurement,
            targetLUFS: -16
        ))
        #expect(abs(measurement.integratedLUFS - -27.1) <= 0.2)
        #expect(try await BurnedSubtitleVideoExportRenderer.renderContinuousAACAudio(
            source: source,
            duration: duration,
            outputURL: outputURL,
            outputConfiguration: configuration,
            gainDB: plan.appliedGainDB
        ))
        let readback = try #require(await BurnedSubtitleVideoExportRenderer.measureEncodedAACAudio(
            at: outputURL,
            outputConfiguration: configuration
        ))
        #expect(abs(readback.integratedLUFS - -16) <= 0.6)
        #expect(readback.truePeakDBTP <= -1)
        #expect(abs(Double(readback.frameCount - Int64(frameCount)) / 48_000) <= 0.05)
    }
}
