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
        XCTAssertEqual(result.provenance.purpose, "vad_silence_boundaries")
        XCTAssertEqual(result.provenance.strategyID, "webrtc_energy_intersection_fallback")
        XCTAssertTrue(
            result.provenance.components.contains {
                $0.engineID == "webrtc-audio-processing"
                    && $0.artifactSHA256 == SpeechAnalysisKnownArtifacts.webRTCAPMBinarySHA256
            }
        )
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
        let libfvad = try XCTUnwrap(
            result.provenance.components.first { $0.engineID == "dpirch/libfvad" }
        )
        XCTAssertEqual(libfvad.engineVersion, SpeechAnalysisKnownArtifacts.libfvadCommit)
        XCTAssertEqual(libfvad.artifactSHA256, SpeechAnalysisKnownArtifacts.libfvadPayloadSHA256)
        XCTAssertEqual(libfvad.codeLicense, "BSD-3-Clause")
    }

    func testWhisperWordBoundaryProvenanceSeparatesPackageAndModelIdentity() throws {
        let descriptor = try XCTUnwrap(
            WhisperRecognitionModelCatalog.descriptor(for: .smallMultilingual)
        )
        let checksum = String(repeating: "b", count: 64)
        let installInfo = WhisperRecognitionModelInstallInfo(
            modelID: descriptor.id,
            runtimeVariant: descriptor.runtimeVariant,
            modelRepository: descriptor.modelRepository,
            installedVersion: "fixture-installed-version",
            availableVersion: descriptor.availableVersion,
            checksum: checksum,
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            checksumSource: WhisperRecognitionModelChecksumSource.artifactDigest,
            installedAtISO8601: "2026-08-10T00:00:00Z",
            localPathTail: "fixture-model"
        )

        let provenance = SpeechAnalysisKnownArtifacts.whisperWordBoundaries(
            descriptor: descriptor,
            installInfo: installInfo,
            languageTag: "ko-KR",
            sourceFPS: 23.976,
            wordTimestampsEnabled: true,
            alignmentHeadsAvailable: true
        )

        XCTAssertEqual(provenance.purpose, "word_boundary")
        XCTAssertEqual(provenance.sourceFPS, 23.976)
        XCTAssertEqual(
            provenance.components.first?.engineVersion,
            "1.0.0@25c62997041c134b03ca82731ce2f6fd2cae1eb9"
        )
        XCTAssertEqual(provenance.components.first?.modelVersion, "fixture-installed-version")
        XCTAssertEqual(provenance.components.first?.artifactSHA256, checksum)
        XCTAssertEqual(provenance.components.first?.codeLicense, "MIT+Apache-2.0-notices")
        XCTAssertEqual(provenance.components.first?.modelLicense, "MIT")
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

    func testAdaptiveFusionDoesNotPublishUnrelatedEnergyOnlyRange() {
        let vadRanges = [WaveformSpeechRange(start: 0.10, end: 0.42)]
        let unrelatedEnergyRanges = [WaveformSpeechRange(start: 1.10, end: 1.42)]

        let baseline = AudioSpeechRegionExtractor.refineSpeechRanges(
            vadRanges: vadRanges,
            energyRanges: unrelatedEnergyRanges,
            durationLimit: 2,
            fusionStrategy: .legacyBaselineV1
        )
        let adaptive = AudioSpeechRegionExtractor.refineSpeechRanges(
            vadRanges: vadRanges,
            energyRanges: unrelatedEnergyRanges,
            durationLimit: 2,
            fusionStrategy: .adaptiveHysteresisZCRV1
        )

        XCTAssertEqual(baseline, unrelatedEnergyRanges)
        XCTAssertEqual(adaptive, vadRanges)
    }

    func testDeterministicFusionAblationReportsFrameMetricsAcrossSourceFPS() {
        let reference = [WaveformSpeechRange(start: 0.10, end: 0.50)]
        let semanticVAD = reference
        let unrelatedEnergy = [WaveformSpeechRange(start: 0.80, end: 1.20)]
        let duration = 1.50
        let baseline = AudioSpeechRegionExtractor.refineSpeechRanges(
            vadRanges: semanticVAD,
            energyRanges: unrelatedEnergy,
            durationLimit: duration,
            fusionStrategy: .legacyBaselineV1
        )
        let adaptive = AudioSpeechRegionExtractor.refineSpeechRanges(
            vadRanges: semanticVAD,
            energyRanges: unrelatedEnergy,
            durationLimit: duration,
            fusionStrategy: .adaptiveHysteresisZCRV1
        )

        for fps in [23.976, 24, 25, 29.97, 30, 50, 59.94, 60] {
            let baselineMetrics = VADDeterministicFixtureMetrics.measure(
                reference: reference,
                predicted: baseline,
                duration: duration,
                fps: fps
            )
            let adaptiveMetrics = VADDeterministicFixtureMetrics.measure(
                reference: reference,
                predicted: adaptive,
                duration: duration,
                fps: fps
            )

            XCTAssertGreaterThan(adaptiveMetrics.f1, baselineMetrics.f1)
            XCTAssertLessThan(adaptiveMetrics.silenceFalsePositiveFrames,
                              baselineMetrics.silenceFalsePositiveFrames)
            XCTAssertLessThan(adaptiveMetrics.speechFalseNegativeFrames,
                              baselineMetrics.speechFalseNegativeFrames)
            XCTAssertLessThan(adaptiveMetrics.onsetMAEFrames,
                              baselineMetrics.onsetMAEFrames)
            XCTAssertLessThan(adaptiveMetrics.offsetMAEFrames,
                              baselineMetrics.offsetMAEFrames)
            print(
                "BENCHMARK vad_fusion_synthetic fps=\(fps) "
                    + "baseline_precision=\(baselineMetrics.precision) "
                    + "adaptive_precision=\(adaptiveMetrics.precision) "
                    + "baseline_recall=\(baselineMetrics.recall) "
                    + "adaptive_recall=\(adaptiveMetrics.recall) "
                    + "baseline_f1=\(baselineMetrics.f1) adaptive_f1=\(adaptiveMetrics.f1) "
                    + "baseline_silence_fp_frames=\(baselineMetrics.silenceFalsePositiveFrames) "
                    + "adaptive_silence_fp_frames=\(adaptiveMetrics.silenceFalsePositiveFrames) "
                    + "baseline_speech_fn_frames=\(baselineMetrics.speechFalseNegativeFrames) "
                    + "adaptive_speech_fn_frames=\(adaptiveMetrics.speechFalseNegativeFrames) "
                    + "baseline_onset_mae_frames=\(baselineMetrics.onsetMAEFrames) "
                    + "adaptive_onset_mae_frames=\(adaptiveMetrics.onsetMAEFrames) "
                    + "baseline_offset_mae_frames=\(baselineMetrics.offsetMAEFrames) "
                    + "adaptive_offset_mae_frames=\(adaptiveMetrics.offsetMAEFrames)"
            )
        }
    }

    func testAdaptiveEnergyGateUsesReleaseHysteresisWithoutExtendingIntoSilence() {
        var gate = VoiceInputEnergyVADGate(
            threshold: 0.5,
            releaseThreshold: 0.2,
            minimumSpeechDuration: 0.1,
            silenceHoldDuration: 0.12,
            leadingPadding: 0,
            trailingPadding: 0
        )

        XCTAssertNil(gate.consume(
            amplitude: 0.8,
            bufferStartTime: 0,
            bufferEndTime: 0.10,
            detectorSource: "adaptive"
        ))
        XCTAssertNil(gate.consume(
            amplitude: 0.3,
            bufferStartTime: 0.10,
            bufferEndTime: 0.20,
            detectorSource: "adaptive"
        ))
        XCTAssertNil(gate.consume(
            amplitude: 0,
            bufferStartTime: 0.20,
            bufferEndTime: 0.34,
            detectorSource: "adaptive"
        ))
        let segment = gate.consume(
            amplitude: 0,
            bufferStartTime: 0.34,
            bufferEndTime: 0.45,
            detectorSource: "adaptive"
        )

        XCTAssertEqual(segment?.startTime ?? -1, 0, accuracy: 0.000_001)
        XCTAssertEqual(segment?.endTime ?? -1, 0.20, accuracy: 0.000_001)
    }

    func testZCRSupportCanRecoverLeadingBoundaryButCannotCreateSpeechAlone() {
        var supportedGate = VoiceInputEnergyVADGate(
            threshold: 0.5,
            releaseThreshold: 0.2,
            minimumSpeechDuration: 0.1,
            silenceHoldDuration: 0.12,
            leadingPadding: 0,
            trailingPadding: 0,
            leadingSupportMaximumDuration: 0.06
        )
        XCTAssertNil(supportedGate.consume(
            amplitude: 0.3,
            supportDetected: true,
            bufferStartTime: 0,
            bufferEndTime: 0.06,
            detectorSource: "adaptive"
        ))
        XCTAssertNil(supportedGate.consume(
            amplitude: 0.8,
            bufferStartTime: 0.06,
            bufferEndTime: 0.16,
            detectorSource: "adaptive"
        ))
        let supportedSegment = supportedGate.finalize(at: 0.16, detectorSource: "adaptive")
        XCTAssertEqual(supportedSegment?.startTime ?? -1, 0, accuracy: 0.000_001)

        var supportOnlyGate = VoiceInputEnergyVADGate(
            threshold: 0.5,
            releaseThreshold: 0.2,
            minimumSpeechDuration: 0.1,
            silenceHoldDuration: 0.12,
            leadingPadding: 0,
            trailingPadding: 0,
            leadingSupportMaximumDuration: 0.06
        )
        for index in 0..<4 {
            XCTAssertNil(supportOnlyGate.consume(
                amplitude: 0.3,
                supportDetected: true,
                bufferStartTime: Double(index) * 0.06,
                bufferEndTime: Double(index + 1) * 0.06,
                detectorSource: "adaptive"
            ))
        }
        XCTAssertNil(supportOnlyGate.finalize(at: 0.24, detectorSource: "adaptive"))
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

    func testLocalBenchFixtureDoesNotFloodWholeLaneWhenAvailable() throws {
        guard let fixturePath = localFixtureValue(named: "LOCAL_TEST_VIDEO") else {
            throw XCTSkip("Config/local_test_fixtures.env has no LOCAL_TEST_VIDEO")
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

private struct VADDeterministicFixtureMetrics {
    let precision: Double
    let recall: Double
    let f1: Double
    let silenceFalsePositiveFrames: Int
    let speechFalseNegativeFrames: Int
    let onsetMAEFrames: Double
    let offsetMAEFrames: Double

    static func measure(
        reference: [WaveformSpeechRange],
        predicted: [WaveformSpeechRange],
        duration: TimeInterval,
        fps: Double
    ) -> Self {
        let frameCount = max(1, Int(ceil(duration * fps)))
        var truePositive = 0
        var falsePositive = 0
        var falseNegative = 0
        for frame in 0..<frameCount {
            let center = (Double(frame) + 0.5) / fps
            let expectedSpeech = reference.contains { $0.start <= center && center < $0.end }
            let predictedSpeech = predicted.contains { $0.start <= center && center < $0.end }
            switch (expectedSpeech, predictedSpeech) {
            case (true, true): truePositive += 1
            case (false, true): falsePositive += 1
            case (true, false): falseNegative += 1
            case (false, false): break
            }
        }
        let precision = truePositive + falsePositive > 0
            ? Double(truePositive) / Double(truePositive + falsePositive)
            : 0
        let recall = truePositive + falseNegative > 0
            ? Double(truePositive) / Double(truePositive + falseNegative)
            : 0
        let f1 = precision + recall > 0
            ? (2 * precision * recall) / (precision + recall)
            : 0
        let pairCount = min(reference.count, predicted.count)
        let onsetMAEFrames = pairCount > 0
            ? zip(reference.prefix(pairCount), predicted.prefix(pairCount))
                .map { abs($0.start - $1.start) * fps }
                .reduce(0, +) / Double(pairCount)
            : .infinity
        let offsetMAEFrames = pairCount > 0
            ? zip(reference.prefix(pairCount), predicted.prefix(pairCount))
                .map { abs($0.end - $1.end) * fps }
                .reduce(0, +) / Double(pairCount)
            : .infinity
        return VADDeterministicFixtureMetrics(
            precision: precision,
            recall: recall,
            f1: f1,
            silenceFalsePositiveFrames: falsePositive,
            speechFalseNegativeFrames: falseNegative,
            onsetMAEFrames: onsetMAEFrames,
            offsetMAEFrames: offsetMAEFrames
        )
    }
}
