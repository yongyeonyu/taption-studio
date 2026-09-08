import XCTest
@testable import Taption

final class AudioEnhancementEngineTests: XCTestCase {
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
                        webRTC: engine == .webRTCAudioProcessing ? controls : .init(),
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
            source, settings: .init(pipeline: .init()), run: AudioEnhancementRunCoordinator().begin()))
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
        XCTAssertEqual(result.engine.version, "v2.1@846fe90a289f58b7c9303a635142aa2c7caa93e5")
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
        XCTAssertEqual(result.engine.version, "v1")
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
