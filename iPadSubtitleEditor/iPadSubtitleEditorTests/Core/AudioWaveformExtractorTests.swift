import AVFoundation
import XCTest
@testable import iPadSubtitleEditor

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
}
