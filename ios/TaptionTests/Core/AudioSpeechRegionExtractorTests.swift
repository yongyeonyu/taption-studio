import XCTest
@testable import Taption

final class AudioSpeechRegionExtractorTests: XCTestCase {
    func testDownmixInterleavedStereoSamplesToMonoAveragesChannels() {
        let stereoFrames: [Int16] = [
            10_000, -2_000,
            6_000, 2_000,
            -8_000, -4_000
        ]

        let mono = stereoFrames.withUnsafeBufferPointer { samples in
            AudioSpeechRegionExtractor.downmixInterleavedInt16ToMono(samples, channelCount: 2)
        }

        XCTAssertEqual(mono, [4_000, 4_000, -6_000])
    }

    func testResampleMonoInt16ChangesSampleCountWhilePreservingEndpoints() {
        let source: [Int16] = [0, 1_000, 2_000, 3_000, 4_000]

        let resampled = AudioSpeechRegionExtractor.resampleMonoInt16(
            source,
            fromSampleRate: 10,
            toSampleRate: 20
        )

        XCTAssertEqual(resampled.count, 10)
        XCTAssertEqual(resampled.first, source.first)
        XCTAssertEqual(resampled.last, source.last)
    }

    func testNormalizeSpeechRangesMergesOverlapAndClampsToDuration() {
        let segments = [
            VoiceInputVADSegment(startTime: 0.20, endTime: 0.80, detectorSource: "vad"),
            VoiceInputVADSegment(startTime: 0.75, endTime: 1.40, detectorSource: "vad"),
            VoiceInputVADSegment(startTime: 1.40, endTime: 1.90, detectorSource: "vad"),
            VoiceInputVADSegment(startTime: 2.10, endTime: 2.60, detectorSource: "vad")
        ]

        let ranges = AudioSpeechRegionExtractor.normalizeSpeechRanges(
            from: segments,
            durationLimit: 2.4
        )

        XCTAssertEqual(
            ranges,
            [
                WaveformSpeechRange(start: 0.20, end: 1.90),
                WaveformSpeechRange(start: 2.10, end: 2.40)
            ]
        )
    }

    func testDetectSpeechRangesReturnsNoSpeechForSilenceSamples() throws {
        let silence = Array(repeating: Int16(0), count: 16_000)

        let result = try AudioSpeechRegionExtractor.detectSpeechRanges(
            fromMonoPCMInt16: silence,
            sampleRate: 16_000
        )

        XCTAssertTrue(result.speechRanges.isEmpty)
        XCTAssertEqual(result.duration, 1.0, accuracy: 0.0001)
        XCTAssertEqual(result.detectorLabel, VoiceInputWebRTCVADBackend.defaultDetectorLabel)
        XCTAssertEqual(result.detectorSource, VoiceInputWebRTCVADBackend.detectorSource)
    }

    func testNormalizeSpeechRangesKeepsSmallGapSeparateWithoutTolerance() {
        let segments = [
            VoiceInputVADSegment(startTime: 0.20, endTime: 0.80, detectorSource: "vad"),
            VoiceInputVADSegment(startTime: 0.82, endTime: 1.10, detectorSource: "vad")
        ]

        let ranges = AudioSpeechRegionExtractor.normalizeSpeechRanges(from: segments)

        XCTAssertEqual(
            ranges,
            [
                WaveformSpeechRange(start: 0.20, end: 0.80),
                WaveformSpeechRange(start: 0.82, end: 1.10)
            ]
        )
    }

    func testNormalizeSpeechRangesMergesSmallGapWithTolerance() {
        let segments = [
            VoiceInputVADSegment(startTime: 0.20, endTime: 0.80, detectorSource: "vad"),
            VoiceInputVADSegment(startTime: 0.805, endTime: 1.10, detectorSource: "vad")
        ]

        let ranges = AudioSpeechRegionExtractor.normalizeSpeechRanges(
            from: segments,
            mergeGapTolerance: 0.01
        )

        XCTAssertEqual(
            ranges,
            [
                WaveformSpeechRange(start: 0.20, end: 1.10)
            ]
        )
    }

    func testEnergySpeechRangesReturnsNoSpeechForSilenceSamples() {
        let silence = Array(repeating: Int16(0), count: 16_000)

        let ranges = AudioSpeechRegionExtractor.detectEnergySpeechRanges(
            fromMonoPCMInt16: silence,
            sampleRate: 16_000
        )

        XCTAssertTrue(ranges.isEmpty)
    }

    func testIntersectSpeechRangesKeepsOnlyOverlappingSections() {
        let vadRanges = [
            WaveformSpeechRange(start: 0.10, end: 0.90),
            WaveformSpeechRange(start: 1.20, end: 1.70)
        ]
        let energyRanges = [
            WaveformSpeechRange(start: 0.30, end: 0.60),
            WaveformSpeechRange(start: 1.55, end: 1.90)
        ]

        let intersections = AudioSpeechRegionExtractor.intersectSpeechRanges(
            vadRanges,
            with: energyRanges,
            minimumIntersectionDuration: 0.05
        )

        XCTAssertEqual(
            intersections,
            [
                WaveformSpeechRange(start: 0.30, end: 0.60),
                WaveformSpeechRange(start: 1.55, end: 1.70)
            ]
        )
    }

    func testRefineSpeechRangesFallsBackToEnergyRangesInsteadOfLooseVADRanges() {
        let vadRanges = [
            WaveformSpeechRange(start: 0.00, end: 1.90)
        ]
        let energyRanges = [
            WaveformSpeechRange(start: 0.12, end: 0.36),
            WaveformSpeechRange(start: 0.88, end: 1.08)
        ]

        let refined = AudioSpeechRegionExtractor.refineSpeechRanges(
            vadRanges: vadRanges,
            energyRanges: energyRanges,
            durationLimit: 2.0
        )

        XCTAssertEqual(refined, energyRanges)
    }
}
