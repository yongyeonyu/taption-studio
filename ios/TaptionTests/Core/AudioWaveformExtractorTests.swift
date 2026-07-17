import AVFoundation
import XCTest
@testable import Taption

final class AudioWaveformExtractorTests: XCTestCase {
    func testPCMOutputSettingsAvoidTrackConversionKeys() {
        let settings = AudioWaveformExtractor.pcmOutputSettings()

        XCTAssertEqual(settings[AVFormatIDKey] as? UInt32, kAudioFormatLinearPCM)
        XCTAssertEqual(settings[AVLinearPCMBitDepthKey] as? Int, 16)
        XCTAssertEqual(settings[AVLinearPCMIsFloatKey] as? Bool, false)
        XCTAssertNil(settings[AVSampleRateKey], "sample-rate conversion can trigger unsupported reader output paths")
        XCTAssertNil(settings[AVNumberOfChannelsKey], "forced mono downmix should not happen inside the fragile reader output init path")
    }

    func testSamplesPerPointUsesDesktopPointsPerSecondAtActualReaderSampleRate() {
        XCTAssertEqual(AudioWaveformExtractor.samplesPerPoint(sampleRate: 2_000), 20)
        XCTAssertEqual(AudioWaveformExtractor.samplesPerPoint(sampleRate: 48_000), 480)
        XCTAssertEqual(AudioWaveformExtractor.samplesPerPoint(sampleRate: 48_000, pointsPerSecond: 48), 1_000)
    }

    func testAppendLinearPCMSamplesUsesFramePeaksAcrossChannels() {
        var peaks = Array(repeating: Float(0), count: 4)
        var sampleIndex = 0
        let stereoFrames: [Int16] = [
            1_000, -12_000,
            8_000, 2_000,
            500, -500,
            16_000, -3_000
        ]

        stereoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 2,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 1
            )
        }

        XCTAssertEqual(sampleIndex, 4)
        XCTAssertEqual(peaks.count, 4)
        XCTAssertEqual(peaks[0], abs(Float(-12_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(8_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[2], abs(Float(500) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[3], abs(Float(16_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesUsesVectorizedBucketPeakAcrossStereoFrames() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let stereoFrames: [Int16] = [
            1_000, -2_000,
            -9_000, 300,
            4_000, -5_000,
            -1_000, 16_000
        ]

        stereoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 2,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 2
            )
        }

        XCTAssertEqual(sampleIndex, 4)
        XCTAssertEqual(peaks[0], abs(Float(-9_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(16_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesSkipsFramesWhenStrideIsRaised() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let monoFrames: [Int16] = [
            2_000,
            12_000,
            4_000,
            16_000
        ]

        monoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 2,
                frameStride: 2
            )
        }

        XCTAssertEqual(sampleIndex, 4)
        XCTAssertEqual(peaks[0], abs(Float(2_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(4_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesKeepsStridedStereoFramesOutOfSkippedBuckets() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let stereoFrames: [Int16] = [
            2_000, -1_000,
            30_000, -30_000,
            -12_000, 4_000,
            22_000, -22_000,
            -6_000, 1_000,
            25_000, -25_000,
            8_000, -18_000,
            27_000, -27_000
        ]

        stereoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 2,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 4,
                frameStride: 2
            )
        }

        XCTAssertEqual(sampleIndex, 8)
        XCTAssertEqual(peaks[0], abs(Float(-12_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(-18_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesContinuesPartialBucketAcrossBuffers() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let firstBuffer: [Int16] = [1_000, -2_000]
        let secondBuffer: [Int16] = [8_000, -4_000, 3_000, -12_000]

        firstBuffer.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 3
            )
        }
        secondBuffer.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 3
            )
        }

        XCTAssertEqual(sampleIndex, 6)
        XCTAssertEqual(peaks[0], abs(Float(8_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(-12_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testCurrentExtractionPolicyUsesDeviceProfileTuning() {
        let profile = DeviceResourceProfile(
            idiom: .phone,
            systemVersion: "18.0",
            physicalMemoryBytes: 3_000_000_000,
            processorCount: 6,
            activeProcessorCount: 3,
            lowPowerModeEnabled: false,
            thermalState: .nominal,
            performanceTier: .low,
            preferredPreviewMaximumResolution: .zero,
            preferredWaveformResolution: .low,
            preferredForwardBufferDuration: 0.45,
            deferredMetadataLoadDelayNanoseconds: 180_000_000,
            deferredWaveformLoadDelayNanoseconds: 650_000_000,
            waveformExtractionPointsPerSecond: 48,
            waveformExtractionFrameStride: 4
        )

        let policy = AudioWaveformExtractor.currentExtractionPolicy(profile: profile)

        XCTAssertEqual(policy.pointsPerSecond, 48)
        XCTAssertEqual(policy.frameStride, 4)
    }

    func testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots() {
        var state = WaveformProgressPublishState(startUptime: 100)
        var publishedFractions: [Double] = []

        for step in 1...1_000 {
            let now = 100 + (Double(step) * 0.12)
            if WaveformProgressPublishPolicy.shouldPublish(
                totalPeakCount: 1_000,
                completedPeakCount: step,
                now: now,
                state: &state
            ) {
                publishedFractions.append(Double(step) / 1_000)
            }
        }

        XCTAssertLessThanOrEqual(
            publishedFractions.count,
            WaveformProgressPublishPolicy.maximumPublishCount
        )
        // Owner: the cap is intentionally 24 now — the old 0.75s/2s throttles
        // made waveform loading FEEL slow, so partials publish early and
        // often. The policy constant above is the contract; no second
        // literal ceiling.
        XCTAssertGreaterThan(publishedFractions.count, 0)
        XCTAssertTrue(publishedFractions.allSatisfy { $0 < WaveformProgressPublishPolicy.nearCompletionFraction })
        XCTAssertGreaterThanOrEqual(
            publishedFractions.last ?? 0,
            WaveformProgressPublishPolicy.minimumFractionDelta
        )
    }

    func testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult() {
        var state = WaveformProgressPublishState(startUptime: 0)

        let shouldPublish = WaveformProgressPublishPolicy.shouldPublish(
            totalPeakCount: 1_000,
            completedPeakCount: 990,
            now: 10,
            state: &state
        )

        XCTAssertFalse(shouldPublish)
        XCTAssertEqual(state.publishCount, 0)
    }

    func testCombinedWaveformKeepsEmptySpeechWhenVADDetectorFails() {
        let result = AudioWaveformSpeechExtractor.speechResultForCombinedWaveform(
            fromMonoPCMInt16: [1, 2, 3],
            sampleRate: 16_000,
            durationLimit: 3.25,
            sensitivitySettings: .default,
            detectSpeechRanges: { _, _, _, _ in
                throw VoiceInputWebRTCVADStreamError.invalidFrame
            }
        )

        XCTAssertTrue(result.speechRanges.isEmpty)
        XCTAssertEqual(result.duration, 3.25, accuracy: 0.0001)
        XCTAssertEqual(result.detectorLabel, VoiceInputWebRTCVADBackend.defaultDetectorLabel)
        XCTAssertEqual(result.detectorSource, VoiceInputWebRTCVADBackend.detectorSource)
    }
}
