import XCTest
@testable import Taption

final class AudioEnhancementEngineTests: XCTestCase {
    func testClearVoiceRetainsStationaryNoiseEstimateAcrossRandomSpectralTroughs() throws {
        var seed: UInt64 = 922_002
        let samples: [Int16] = (0..<(48_000 * 4)).map { _ in
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return Int16((Int32((seed >> 48) & 0xffff) - 32_768) / 16)
        }
        let result = try TaptionClearVoiceAudioEnhancementEngine().process(
            .init(sampleRate: 48_000, channelCount: 1, interleavedSamples: samples),
            settings: .init(engine: .taptionClearVoice, noiseReductionLevel: 5, speechEnhancementLevel: 1),
            run: AudioEnhancementRunCoordinator().begin())
        func energy(_ values: ArraySlice<Int16>) -> Double {
            values.reduce(0) { $0 + Double($1) * Double($1) }
        }
        XCTAssertEqual(result.samples.count, samples.count)
        let rmsRatio = sqrt(energy(result.samples.suffix(48_000)) / energy(samples.suffix(48_000)))
        XCTAssertLessThan(rmsRatio, 0.8, "Steady noise must remain suppressed after individual FFT bins fluctuate near zero")
    }

    func testMeasuredNoiseStepsCoverLegacyLevelsAndRetainDefault() throws {
        let expectations: [(AudioEnhancementEngineID, [Int], [Int32])] = [
            (.webRTCAudioProcessing, [0, 1, 2, 2, 3, 3, 3, 4, 4, 5, 5], [0, 1, 2, 5, 7, 10]),
            (.taptionClearVoice, [0, 1, 2, 2, 3, 3, 3, 4, 4, 4, 4], [0, 1, 2, 5, 10])
        ]
        for (engine, steps, representatives) in expectations {
            for raw: Int32 in 0...10 {
                XCTAssertEqual(engine.noiseReductionStep(for: raw), steps[Int(raw)])
                if raw > 0 {
                    let settings = AudioEnhancementSettings(engine: engine,
                        noiseReductionLevel: raw, speechEnhancementLevel: 7)
                    XCTAssertEqual(try JSONDecoder().decode(AudioEnhancementSettings.self,
                        from: JSONEncoder().encode(settings)), settings)
                }
            }
            for (step, raw) in representatives.enumerated() {
                XCTAssertEqual(engine.noiseReductionLevel(forStep: step), raw)
                XCTAssertEqual(engine.noiseReductionStep(for: raw), step)
            }
            XCTAssertEqual(engine.noiseReductionLevel(forStep: engine.noiseReductionStep(for: 5)), 5)
            XCTAssertEqual(engine.noiseReductionStep(for: -1), 0)
            XCTAssertEqual(engine.noiseReductionStep(for: 11), representatives.count - 1)
            XCTAssertEqual(engine.noiseReductionLevel(forStep: -1), 0)
            XCTAssertEqual(
                engine.noiseReductionLevel(forStep: 999),
                representatives[representatives.count - 1]
            )
        }
    }

    func testClearVoiceDoesNotLearnCleanSpeechAfterSilenceAsNoise() throws {
        let samples: [Int16] = (0..<(48_000 * 4)).map { frame in
            guard frame >= 48_000, frame < 48_000 * 3 else { return 0 }
            return Int16((sin(2 * .pi * 600 * Double(frame) / 48_000) * 4_000).rounded())
        }
        let result = try TaptionClearVoiceAudioEnhancementEngine().process(
            .init(sampleRate: 48_000, channelCount: 1, interleavedSamples: samples),
            settings: .init(engine: .taptionClearVoice, noiseReductionLevel: 5, speechEnhancementLevel: 1),
            run: AudioEnhancementRunCoordinator().begin())
        let signal = samples.reduce(0.0) { $0 + Double($1) * Double($1) }
        let error = zip(samples, result.samples).reduce(0.0) {
            let difference = Double($1.0) - Double($1.1)
            return $0 + difference * difference
        }
        // Independent FFT reproduction of the previous gate gives 0.000403105
        // at abrupt tone edges. Preserve that baseline, allowing PCM rounding.
        XCTAssertLessThan(error / signal, 0.00041, "Clean voiced energy after silence must not become the adaptive noise estimate")
    }

    func testSpectralUnityReconstructsStereoIncludingEdgesWithoutGain() throws {
        let samples: [Int16] = (0..<4_817).flatMap { frame in
            [Int16((sin(Double(frame) * 0.13) * 8_000).rounded()),
             Int16(frame.isMultiple(of: 479) ? -12_000 : 0)]
        }
        let source = AudioEnhancementPCM(sampleRate: 48_000, channelCount: 2,
                                         interleavedSamples: samples)
        let progress = ProgressBox()
        let result = try XCTUnwrap(TaptionClearVoiceSpectralGate.process(
            source, noiseStrength: 0, speechGain: 1,
            run: AudioEnhancementRunCoordinator().begin(),
            onProgress: { progress.append($0) }))
        XCTAssertEqual(result.count, samples.count)
        XCTAssertLessThanOrEqual(zip(result, samples).map { abs(Int($0) - Int($1)) }.max()!, 1)
        XCTAssertTrue(zip(progress.all, progress.all.dropFirst()).allSatisfy {
            $0.fractionComplete <= $1.fractionComplete
        })
        XCTAssertEqual(progress.last?.fractionComplete, 1)
        XCTAssertTrue(progress.all.allSatisfy { $0.processedFrameCount <= $0.totalFrameCount })
        XCTAssertEqual(progress.last?.processedFrameCount, progress.last?.totalFrameCount)
    }

    func testWebRTCStageControlsOverrideLegacySuppressionMode() throws {
        let source = AudioEnhancementPCM(sampleRate: 16_000, channelCount: 1,
                                         interleavedSamples: Self.fixtureSamples(count: 8_017))
        for level: Int32 in [1, 5, 10] {
            let controls = AudioEnhancementStageControls(enabled: true,
                noiseReductionLevel: level, speechEnhancementLevel: 5)
            let actual = try WebRTCAudioEnhancementEngine().process(
                source, settings: .init(suppressionLevel: 3), controls: controls,
                run: AudioEnhancementRunCoordinator().begin())
            let expected = try WebRTCAudioEnhancementEngine().process(
                source, settings: .init(engine: .webRTCAudioProcessing,
                    noiseReductionLevel: level, speechEnhancementLevel: 5),
                run: AudioEnhancementRunCoordinator().begin())
            XCTAssertEqual(actual.samples, expected.samples)
        }
    }

    func testPipelineRunsInDeclaredOrderAndPreservesStereoFrames() throws {
        let source = AudioEnhancementPCM(sampleRate: 16_000, channelCount: 2,
                                        interleavedSamples: Self.fixtureSamples(count: 3_214))
        let pipeline = AudioEnhancementPipelineSettings(
            webRTC: .init(enabled: true, noiseReductionLevel: 3, speechEnhancementLevel: 8),
            clearVoice: .init(enabled: true, noiseReductionLevel: 7, speechEnhancementLevel: 2)
        )
        let settings = AudioEnhancementSettings(pipeline: pipeline)
        let token = AudioEnhancementRunCoordinator().begin()
        let progress = ProgressBox()
        let actual = try AudioEnhancementProcessingEngine.process(source, settings: settings, run: token,
                                                                 onProgress: { progress.append($0) })
        let first = try WebRTCAudioEnhancementEngine().process(
            source, settings: .init(suppressionLevel: 3), controls: pipeline.webRTC, run: token
        )
        let second = try TaptionClearVoiceAudioEnhancementEngine().process(
            .init(sampleRate: source.sampleRate, channelCount: source.channelCount, interleavedSamples: first.samples),
            settings: .init(engine: .taptionClearVoice, suppressionLevel: 3), controls: pipeline.clearVoice, run: token
        )
        XCTAssertEqual(actual.samples, second.samples)
        XCTAssertEqual(actual.inputSamples, source.interleavedSamples)
        XCTAssertEqual(actual.samples.count, source.interleavedSamples.count)
        XCTAssertEqual(actual.processedFrameCount, 22)
        XCTAssertEqual(actual.engine, .taptionClearVoice)
        XCTAssertEqual(progress.last?.fractionComplete, 1)
        XCTAssertTrue(zip(progress.all, progress.all.dropFirst()).allSatisfy { $0.fractionComplete <= $1.fractionComplete })
        XCTAssertTrue(settings.processingVersion.contains("webrtc-audio-processing"))
        XCTAssertTrue(settings.processingVersion.contains("taption-clear-voice"))
        XCTAssertEqual(try JSONDecoder().decode(AudioEnhancementSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testDisabledStageIsSkippedAndEveryLevelChangesProcessing() throws {
        let source = AudioEnhancementPCM(sampleRate: 16_000, channelCount: 1,
                                        interleavedSamples: (0..<3_200).map { Int16(($0 % 31) * 23 - 350) })
        for engine in [AudioEnhancementEngineID.webRTCAudioProcessing, .taptionClearVoice] {
            for noiseControl in [true, false] {
                var outputs = Set<[Int16]>()
                for level: Int32 in 1...10 {
                    let controls = AudioEnhancementStageControls(enabled: true,
                        noiseReductionLevel: noiseControl ? level : 5,
                        speechEnhancementLevel: noiseControl ? 5 : level)
                    let pipeline = AudioEnhancementPipelineSettings(
                        webRTC: engine == .webRTCAudioProcessing
                            ? controls
                            : .init(noiseReductionLevel: 0),
                        clearVoice: engine == .taptionClearVoice ? controls : .init())
                    let result = try AudioEnhancementProcessingEngine.process(
                        source, settings: .init(pipeline: pipeline), run: AudioEnhancementRunCoordinator().begin())
                    XCTAssertEqual(result.engine, engine)
                    XCTAssertEqual(result.processedFrameCount, 20)
                    outputs.insert(result.samples)
                }
                XCTAssertEqual(outputs.count, 10, "\(engine) noiseControl=\(noiseControl)")
            }
        }
    }

    func testPipelineRejectsInvalidLevelsAndCancellationBetweenStages() throws {
        let invalid = Data(#"{"enabled":true,"noiseReductionLevel":11,"speechEnhancementLevel":5}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(AudioEnhancementStageControls.self, from: invalid))
        let source = AudioEnhancementPCM(sampleRate: 16_000, channelCount: 1,
                                        interleavedSamples: Self.fixtureSamples(count: 1_600))
        XCTAssertThrowsError(try AudioEnhancementProcessingEngine.process(
            source,
            settings: .init(pipeline: .init(webRTC: .init(noiseReductionLevel: 0))),
            run: AudioEnhancementRunCoordinator().begin()
        ))
        let token = AudioEnhancementRunCoordinator().begin()
        let settings = AudioEnhancementSettings(pipeline: .init(webRTC: .init(enabled: true), clearVoice: .init(enabled: true)))
        XCTAssertThrowsError(try AudioEnhancementProcessingEngine.process(source, settings: settings, run: token) {
            if $0.fractionComplete >= 0.5 { token.cancel() }
        }) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .cancelled)
        }
    }

    func testAdmissionAcceptsSupportedChannelsAndRejectsUnsupportedInput() throws {
        XCTAssertNoThrow(
            try AudioEnhancementInputAdmission.validate(
                AudioEnhancementPCM(
                    sampleRate: 48_000,
                    channelCount: 2,
                    interleavedSamples: Array(repeating: 0, count: 20)
                )
            )
        )

        XCTAssertThrowsError(
            try AudioEnhancementInputAdmission.validate(
                AudioEnhancementPCM(
                    sampleRate: 48_000,
                    channelCount: 9,
                    interleavedSamples: Array(repeating: 0, count: 18)
                )
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .unsupportedChannelCount(9))
        }

        XCTAssertThrowsError(
            try AudioEnhancementInputAdmission.validate(
                AudioEnhancementPCM(
                    sampleRate: 44_100,
                    channelCount: 1,
                    interleavedSamples: [0, 1]
                )
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .unsupportedSampleRate(44_100))
        }
    }

    func testWebRTCEngineKeepsMonoSampleCountAndReportsSignalMetrics() throws {
        let source = AudioEnhancementPCM(
            sampleRate: 16_000,
            channelCount: 1,
            interleavedSamples: Self.fixtureSamples(count: 1_607)
        )
        let coordinator = AudioEnhancementRunCoordinator()
        let token = coordinator.begin()
        let progress = ProgressBox()

        let result = try WebRTCAudioEnhancementEngine().process(
            source,
            run: token,
            onProgress: { progress.append($0) }
        )

        XCTAssertEqual(result.engine, .webRTCAudioProcessing)
        XCTAssertEqual(result.engine.version, "v2.1@846fe90a289f58b7c9303a635142aa2c7caa93e5-phase-v2")
        XCTAssertEqual(result.inputSamples, source.interleavedSamples)
        XCTAssertEqual(result.samples.count, source.interleavedSamples.count)
        XCTAssertEqual(result.inputMetrics.sampleCount, source.interleavedSamples.count)
        XCTAssertEqual(result.outputMetrics.sampleCount, source.interleavedSamples.count)
        XCTAssertEqual(result.processedFrameCount, 11)
        XCTAssertEqual(result.changedSampleCount, zip(source.interleavedSamples, result.samples)
            .reduce(into: 0) { count, pair in
                if pair.0 != pair.1 { count += 1 }
            })
        XCTAssertEqual(progress.last?.fractionComplete, 1)
        XCTAssertLessThanOrEqual(result.outputMetrics.peak, 1)
        XCTAssertGreaterThanOrEqual(result.outputMetrics.rms, 0)
    }

    func testWebRTCEnginePreservesStereoFramesAndInterleavedSampleCount() throws {
        let source = AudioEnhancementPCM(
            sampleRate: 16_000,
            channelCount: 2,
            interleavedSamples: (0..<1_607).flatMap { frame in
                [
                    Int16(frame.isMultiple(of: 3) ? 8_500 : -6_000),
                    Int16(frame.isMultiple(of: 5) ? -4_500 : 3_000)
                ]
            }
        )
        let token = AudioEnhancementRunCoordinator().begin()

        let result = try WebRTCAudioEnhancementEngine().process(source, run: token)

        XCTAssertEqual(source.frameCount, 1_607)
        XCTAssertEqual(result.inputSamples.count, 3_214)
        XCTAssertEqual(result.samples.count, 3_214)
        XCTAssertEqual(result.inputMetrics.sampleCount, 3_214)
        XCTAssertEqual(result.outputMetrics.sampleCount, 3_214)
        XCTAssertEqual(result.inputMetrics.durationSeconds, 1_607.0 / 16_000.0, accuracy: 0.000_001)
        XCTAssertEqual(result.outputMetrics.durationSeconds, 1_607.0 / 16_000.0, accuracy: 0.000_001)
        XCTAssertEqual(result.processedFrameCount, 11)
    }

    func testCancellationStopsTheEngineBeforeReturningAResult() {
        let coordinator = AudioEnhancementRunCoordinator()
        let token = coordinator.begin()
        let source = AudioEnhancementPCM(
            sampleRate: 48_000,
            channelCount: 1,
            interleavedSamples: Self.fixtureSamples(count: 48_000)
        )

        XCTAssertThrowsError(
            try WebRTCAudioEnhancementEngine().process(
                source,
                run: token,
                onProgress: { _ in token.cancel() }
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .cancelled)
        }
    }

    func testNewerRunMakesAnOlderEngineGenerationStale() {
        let coordinator = AudioEnhancementRunCoordinator()
        let oldToken = coordinator.begin()
        _ = coordinator.begin()
        let source = AudioEnhancementPCM(
            sampleRate: 16_000,
            channelCount: 1,
            interleavedSamples: Self.fixtureSamples(count: 160)
        )

        XCTAssertThrowsError(
            try WebRTCAudioEnhancementEngine().process(source, run: oldToken)
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .staleGeneration)
        }
    }

    func testClearVoicePreservesInterleavedFramesAndReportsItsEngine() throws {
        let source = AudioEnhancementPCM(
            sampleRate: 16_000,
            channelCount: 2,
            interleavedSamples: (0..<1_607).flatMap { frame in
                [
                    Int16(frame.isMultiple(of: 11) ? 900 : 5_000),
                    Int16(frame.isMultiple(of: 7) ? -700 : -3_000)
                ]
            }
        )
        let token = AudioEnhancementRunCoordinator().begin()

        let result = try TaptionClearVoiceAudioEnhancementEngine().process(
            source,
            settings: AudioEnhancementSettings(
                engine: .taptionClearVoice,
                suppressionLevel: 2
            ),
            run: token
        )

        XCTAssertEqual(result.engine, .taptionClearVoice)
        XCTAssertEqual(result.engine.version, "v4-spectral-smoothed-floor")
        XCTAssertEqual(result.samples.count, source.interleavedSamples.count)
        XCTAssertEqual(result.inputMetrics.durationSeconds, result.outputMetrics.durationSeconds, accuracy: 0.000_001)
        XCTAssertEqual(result.processedFrameCount, 11)
        XCTAssertGreaterThan(result.changedSampleCount, 0)
    }

    func testProcessingEngineDispatchesToClearVoiceWithoutFallingBackToWebRTC() throws {
        let source = AudioEnhancementPCM(
            sampleRate: 16_000,
            channelCount: 1,
            interleavedSamples: Self.fixtureSamples(count: 320)
        )
        let result = try AudioEnhancementProcessingEngine.process(
            source,
            settings: AudioEnhancementSettings(engine: .taptionClearVoice),
            run: AudioEnhancementRunCoordinator().begin()
        )

        XCTAssertEqual(result.engine, .taptionClearVoice)
    }

    func testIndependentLevelsRoundTripAndLegacySuppressionDecodes() throws {
        let settings = AudioEnhancementSettings(
            engine: .taptionClearVoice,
            noiseReductionLevel: 1,
            speechEnhancementLevel: 3
        )
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AudioEnhancementSettings.self, from: encoded)
        XCTAssertEqual(decoded, settings)
        XCTAssertEqual(decoded.suppressionLevel, 1)

        let legacy = Data(#"{"engine":"webrtc-audio-processing","suppressionLevel":2}"#.utf8)
        let legacyDecoded = try JSONDecoder().decode(AudioEnhancementSettings.self, from: legacy)
        XCTAssertEqual(legacyDecoded.noiseReductionLevel, 2)
        XCTAssertEqual(legacyDecoded.speechEnhancementLevel, 2)

        let legacyPipeline = Data(#"{"webRTC":{"enabled":false,"noiseReductionLevel":5,"speechEnhancementLevel":5},"clearVoice":{"enabled":false,"noiseReductionLevel":5,"speechEnhancementLevel":5}}"#.utf8)
        let migrated = try JSONDecoder().decode(
            AudioEnhancementPipelineSettings.self,
            from: legacyPipeline
        )
        XCTAssertEqual(migrated.webRTC.noiseReductionLevel, 0)
        XCTAssertFalse(migrated.webRTC.enabled)
        XCTAssertFalse(migrated.isRunnable)
    }

    private static func fixtureSamples(count: Int) -> [Int16] {
        (0..<count).map { index in
            let carrier = index.isMultiple(of: 3) ? 8_500 : -6_000
            let background = index.isMultiple(of: 17) ? 700 : 0
            return Int16(carrier + background)
        }
    }
}

private final class ProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [AudioEnhancementProgress] = []

    var all: [AudioEnhancementProgress] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }

    var last: AudioEnhancementProgress? {
        lock.lock()
        defer { lock.unlock() }
        return values.last
    }

    func append(_ value: AudioEnhancementProgress) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }
}
