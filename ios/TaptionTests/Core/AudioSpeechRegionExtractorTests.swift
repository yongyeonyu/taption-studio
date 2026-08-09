import XCTest
@testable import Taption

final class AudioSpeechRegionExtractorTests: XCTestCase {
    func testWebRTCAPMNoiseSuppressorPreservesSamplesAcrossChunkBoundaries() throws {
        let samples = (0..<1_007).map { index in
            Int16((index * 7_919) % 20_000 - 10_000)
        }
        let whole = try WebRTCAPMNoiseSuppressor.process(samples, sampleRate: 16_000)

        let streaming = try WebRTCAPMNoiseSuppressor(sampleRate: 16_000)
        var chunked: [Int16] = []
        var offset = 0
        for chunkSize in [37, 211, 5, 400, 354] {
            let end = min(samples.count, offset + chunkSize)
            chunked.append(contentsOf: try streaming.append(Array(samples[offset..<end])))
            offset = end
        }
        chunked.append(contentsOf: try streaming.finalize())

        XCTAssertEqual(whole.count, samples.count)
        XCTAssertEqual(chunked, whole)
    }

    func testWebRTCAPMNoiseSuppressionMarksDetectorProvenance() throws {
        let silence = Array(repeating: Int16(0), count: 16_000)

        let result = try AudioSpeechRegionExtractor.detectSpeechRanges(
            fromMonoPCMInt16: silence,
            sampleRate: 16_000,
            noiseSuppressionEnabled: true
        )

        XCTAssertTrue(result.speechRanges.isEmpty)
        XCTAssertEqual(result.detectorLabel, "WebRTC VAD + APM Noise Suppression (BSD)")
        XCTAssertEqual(result.detectorSource, "webrtc_vad_bsd+webrtc_apm_ns_bsd")
    }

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

    func testEnergySpeechRangesDoesNotFloodFlatToneAtMaximumSensitivity() {
        let flatTone = Array(repeating: Int16(4_000), count: 16_000)

        let ranges = AudioSpeechRegionExtractor.detectEnergySpeechRanges(
            fromMonoPCMInt16: flatTone,
            sampleRate: 16_000,
            sensitivitySettings: .preset(level: WaveformVADSensitivitySettings.maximumPresetLevel)
        )

        XCTAssertTrue(ranges.isEmpty)
    }

    func testEnergySpeechRangesKeepsShortSpeechBurstInsideNoisyBedBounded() {
        let sampleRate = 16_000
        let leadingNoise = Array(repeating: Int16(1_200), count: sampleRate / 2)
        let speechBurst = Array(repeating: Int16(12_000), count: sampleRate / 5)
        let trailingNoise = Array(repeating: Int16(1_200), count: sampleRate / 2)
        let samples = leadingNoise + speechBurst + trailingNoise

        let ranges = AudioSpeechRegionExtractor.detectEnergySpeechRanges(
            fromMonoPCMInt16: samples,
            sampleRate: sampleRate,
            sensitivitySettings: .preset(level: WaveformVADSensitivitySettings.maximumPresetLevel)
        )

        XCTAssertEqual(ranges.count, 1)
        XCTAssertGreaterThanOrEqual(ranges[0].start, 0.35)
        XCTAssertLessThanOrEqual(ranges[0].start, 0.55)
        XCTAssertGreaterThanOrEqual(ranges[0].end, 0.65)
        XCTAssertLessThanOrEqual(ranges[0].end, 0.90)
        XCTAssertLessThan(ranges[0].end - ranges[0].start, 0.70)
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

    func testSpeechProgressPublishPolicyCapsDenseStandaloneVADUpdates() {
        var state = WaveformProgressPublishState(startUptime: 50)
        var publishedFractions: [Double] = []
        let duration = 120.0

        for step in 1...1_000 {
            let processedDuration = Double(step) * 0.12
            if AudioSpeechRegionExtractor.shouldPublishProgress(
                processedDuration: processedDuration,
                duration: duration,
                now: 50 + processedDuration,
                state: &state
            ) {
                publishedFractions.append(min(0.99, processedDuration / duration))
            }
        }

        XCTAssertLessThanOrEqual(
            publishedFractions.count,
            WaveformProgressPublishPolicy.maximumPublishCount
        )
        XCTAssertGreaterThan(publishedFractions.count, 0)
        XCTAssertTrue(publishedFractions.allSatisfy { $0 < WaveformProgressPublishPolicy.nearCompletionFraction })
    }

    func testSpeechProgressPublishPolicyLeavesNearCompleteUpdateForLoadedState() {
        var state = WaveformProgressPublishState(startUptime: 0)

        let shouldPublish = AudioSpeechRegionExtractor.shouldPublishProgress(
            processedDuration: 119.0,
            duration: 120.0,
            now: 10,
            state: &state
        )

        XCTAssertFalse(shouldPublish)
        XCTAssertEqual(state.publishCount, 0)
    }

    func testNoAudioFallbackFixtureReturnsNoSpeechRanges() {
        let fixtureURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/no_audio_fallback_8s.mp4")
        let expectation = expectation(description: "no-audio fixture extraction")
        var capturedResult: AudioSpeechRegionExtractionResult?

        Task {
            capturedResult = await AudioSpeechRegionExtractor.load(from: fixtureURL)
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 10)
        let result = try? XCTUnwrap(capturedResult)
        XCTAssertNotNil(result)
        XCTAssertTrue(result?.speechRanges.isEmpty ?? false)
        XCTAssertGreaterThan(result?.duration ?? 0, 0)
    }

    func testLocalBenchFixtureDoesNotFloodWholeLaneWhenAvailable() {
        guard let fixturePath = localFixtureValue(named: "LOCAL_TEST_VIDEO") else {
            return
        }

        let expectation = expectation(description: "local bench fixture extraction")
        var capturedResult: AudioSpeechRegionExtractionResult?

        Task {
            capturedResult = await AudioSpeechRegionExtractor.load(from: URL(fileURLWithPath: fixturePath))
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 30)
        guard let result = capturedResult else {
            return XCTFail("Missing local bench fixture extraction result")
        }
        XCTAssertGreaterThan(result.duration, 0)

        let coveredDuration = result.speechRanges.reduce(0.0) { partial, range in
            partial + max(0, range.end - range.start)
        }
        let coverageRatio = coveredDuration / max(result.duration, 0.0001)

        XCTAssertFalse(result.speechRanges.isEmpty)
        XCTAssertLessThan(coverageRatio, 0.95)
    }

    private func localFixtureValue(named key: String) -> String? {
        let configURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Config/local_test_fixtures.env")
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            return nil
        }

        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("\(key)=") else { continue }
            return String(
                trimmed
                    .dropFirst(key.count + 1)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            )
        }
        return nil
    }
}
