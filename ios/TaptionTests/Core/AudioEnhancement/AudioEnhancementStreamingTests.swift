import AVFoundation
import XCTest
@testable import Taption

final class AudioEnhancementStreamingTests: XCTestCase {
    func testPhasePostprocessorKeepsSilenceAndBoundsStreamingIO() throws {
        let frameCount = 102_457
        let channelCount = 2
        let silence = [Int16](repeating: 0, count: frameCount * channelCount)
        var output = [Int16](repeating: 1, count: silence.count)
        var largestRead = 0
        var largestWrite = 0
        let progressUpdates = AudioEnhancementProgressCounter()

        try WebRTCPhasePreservingPostprocessor.processFrames(
            sampleRate: 48_000,
            channelCount: channelCount,
            frameCount: frameCount,
            wetMix: 0.7,
            speechGain: 1,
            run: AudioEnhancementRunCoordinator().begin(),
            readDryChannel: { range, channel in
                largestRead = max(largestRead, range.count)
                return range.map { silence[$0 * channelCount + channel] }
            },
            readWetChannel: { range, channel in
                largestRead = max(largestRead, range.count)
                return range.map { silence[$0 * channelCount + channel] }
            },
            writeChannel: { start, channel, samples in
                largestWrite = max(largestWrite, samples.count)
                for (offset, sample) in samples.enumerated() {
                    output[(start + offset) * channelCount + channel] = sample
                }
            },
            onProgress: { _ in progressUpdates.increment() }
        )

        XCTAssertEqual(output, silence)
        XCTAssertLessThanOrEqual(largestRead, WebRTCPhasePreservingPostprocessor.fftSize)
        XCTAssertLessThanOrEqual(largestWrite, WebRTCPhasePreservingPostprocessor.hopSize)
        XCTAssertLessThanOrEqual(progressUpdates.value, channelCount * 105 + 1)
    }

    func testNativeWebRTCLatencyProbe() throws {
        for rate in [16_000, 32_000, 48_000] {
            let count = rate / 2
            var samples = [Int16](repeating: 0, count: count)
            let impulse = rate / 10
            samples[impulse] = 20_000
            let output = try WebRTCAPMNoiseSuppressor.process(samples, sampleRate: rate, level: .moderate)
            let peak = try XCTUnwrap(output.indices.max { abs(Int(output[$0])) < abs(Int(output[$1])) })
            print("NSF922V001 native_latency rate=\(rate) impulse_delay=\(peak - impulse) peak=\(output[peak])")
            XCTAssertEqual(output.count, count)
            XCTAssertEqual(peak - impulse, WebRTCAudioEnhancementEngine.latencySamples(at: rate))
        }
    }

    func testWebRTCCompensatesLatencyAndFlushesLastImpulse() throws {
        for rate in [16_000, 32_000, 48_000] {
            let count = rate / 2 + 17
            for impulse in [rate / 10, count - 1] {
                var samples = [Int16](repeating: 0, count: count)
                samples[impulse] = 20_000
                let result = try WebRTCAudioEnhancementEngine().process(
                    .init(sampleRate: rate, channelCount: 1, interleavedSamples: samples),
                    settings: .init(engine: .webRTCAudioProcessing,
                                    noiseReductionLevel: 10, speechEnhancementLevel: 1),
                    run: AudioEnhancementRunCoordinator().begin())
                let peak = try XCTUnwrap(result.samples.indices.max {
                    abs(Int(result.samples[$0])) < abs(Int(result.samples[$1]))
                })
                XCTAssertEqual(peak, impulse, "rate=\(rate), impulse=\(impulse)")
                XCTAssertGreaterThan(abs(Int(result.samples[peak])), 100)
                XCTAssertEqual(result.samples.count, count)
                XCTAssertEqual(result.algorithmicDelayFrames, 0)
            }
        }
    }

    func testDiskStagesMatchPCMForShortOddAndStereoFrames() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for sampleRate in [16_000, 32_000, 48_000] {
            let hop = sampleRate / 100
            for count in [1, hop - 1, hop, hop * 2 - 1, hop * 2, 4_817, 32_769, 65_537] {
                let samples: [Int16] = (0..<count).flatMap { i in
                    [Int16((sin(Double(i) * 0.17) * 8_000).rounded()),
                     Int16(i.isMultiple(of: 479) ? -12_000 : (i % 127) * 31)]
                }
                let inputURL = root.appendingPathComponent("input-\(sampleRate)-\(count).caf")
                let writer = try AudioEnhancementPCMFileWriter(inputURL, sampleRate: sampleRate, channelCount: 2)
                try writer.append(samples)
                writer.close()
                for engine in [AudioEnhancementEngineID.webRTCAudioProcessing, .taptionClearVoice] {
                    let token = AudioEnhancementRunCoordinator().begin()
                    let input = try AudioEnhancementPCMFile(inputURL)
                    let controls = AudioEnhancementStageControls(enabled: true,
                        noiseReductionLevel: 7, speechEnhancementLevel: 5)
                    let settings = AudioEnhancementSettings(engine: engine,
                        noiseReductionLevel: 7, speechEnhancementLevel: 5)
                    let expected = try AudioEnhancementProcessingEngine.process(
                        .init(sampleRate: sampleRate, channelCount: 2, interleavedSamples: samples),
                        settings: settings, run: token)
                    let result = try input.processStage(engine: engine, controls: controls,
                        to: root.appendingPathComponent(UUID().uuidString + ".caf"),
                        scratch: root, run: token, onProgress: nil)
                    XCTAssertEqual(result.frameCount, count)
                    var actual: [Int16] = []
                    for start in stride(from: 0, to: count, by: 4_096) {
                        actual += try result.read(start..<min(count, start + 4_096))
                    }
                    XCTAssertEqual(actual, expected.samples,
                                   "\(engine) rate=\(sampleRate) frames=\(count)")
                }
            }
        }
    }

    func testStreamingRenderPreservesInputAndLosslessSampleCount() throws {
        try withSource { root, input, samples in
            let before = try Data(contentsOf: input)
            let controls = AudioEnhancementStageControls(enabled: true,
                noiseReductionLevel: 8, speechEnhancementLevel: 4)
            let settings = AudioEnhancementSettings(pipeline: .init(webRTC: controls, clearVoice: controls))
            let expected = try AudioEnhancementProcessingEngine.process(
                .init(sampleRate: 48_000, channelCount: 2, interleavedSamples: samples),
                settings: settings, run: AudioEnhancementRunCoordinator().begin())
            let result = try AudioEnhancementALACDerivativeStore().render(
                mediaURL: input, settings: settings, destinationURL: root.appendingPathComponent("result.m4a"),
                run: AudioEnhancementRunCoordinator().begin())
            let pcm = try AudioEnhancementPCMFile(result.url)
            XCTAssertEqual(try pcm.read(0..<pcm.frameCount), expected.samples)
            XCTAssertEqual(result.metadata.output, expected.outputMetrics)
            XCTAssertEqual(result.metadata.input, expected.inputMetrics)
            XCTAssertEqual(result.metadata.changedSampleCount, expected.changedSampleCount)
            XCTAssertEqual(try Data(contentsOf: input), before)
            XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path)
                .contains { $0.hasSuffix(".partial.stream") })
        }
    }

    func testStreamingCancellationRemovesOnlyItsWorkspace() throws {
        try withSource { root, input, _ in
            let before = try Data(contentsOf: input)
            let preserved = root.appendingPathComponent("existing.m4a")
            try Data("existing result".utf8).write(to: preserved)
            let token = AudioEnhancementRunCoordinator().begin()
            let output = root.appendingPathComponent("cancelled.m4a")
            XCTAssertThrowsError(try AudioEnhancementALACDerivativeStore().render(
                mediaURL: input, settings: .init(), destinationURL: output, run: token,
                onProgress: { _ in token.cancel() })) { error in
                    XCTAssertEqual(error as? AudioEnhancementError, .cancelled)
                }
            XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
            XCTAssertEqual(try Data(contentsOf: input), before)
            XCTAssertEqual(try Data(contentsOf: preserved), Data("existing result".utf8))
            XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path)
                .contains { $0.hasSuffix(".partial.stream") })
        }
    }

    func testStreamingNeverOverwritesAnExistingDestination() throws {
        try withSource { root, input, _ in
            let output = root.appendingPathComponent("existing.m4a")
            try Data("existing".utf8).write(to: output)
            XCTAssertThrowsError(try AudioEnhancementALACDerivativeStore().render(
                mediaURL: input, settings: .init(), destinationURL: output,
                run: AudioEnhancementRunCoordinator().begin())) { error in
                    XCTAssertEqual(error as? AudioEnhancementError, .destinationAlreadyExists)
                }
            XCTAssertEqual(try Data(contentsOf: output), Data("existing".utf8))
        }
    }

    private func withSource(_ body: (URL, URL, [Int16]) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("source.caf")
        let samples = (0..<9_634).map { Int16(($0 * 127) % 16_001 - 8_000) }
        let writer = try AudioEnhancementPCMFileWriter(input, sampleRate: 48_000, channelCount: 2)
        try writer.append(samples)
        writer.close()
        try body(root, input, samples)
    }
}

private final class AudioEnhancementProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}
