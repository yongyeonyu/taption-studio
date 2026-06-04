import XCTest
@testable import Taption

@MainActor
final class WaveformAsyncLoaderTests: XCTestCase {
    func testDetachedLoaderBuildsCacheWithInjectedExtractor() async {
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/large.mov"),
            sourceID: "large.mov",
            durationHint: 4,
            fps: 29.97
        )

        let task = WaveformAsyncLoader.load(request: request) { _ in
            try? await Task.sleep(nanoseconds: 5_000_000)
            return WaveformPeakResult(waveform: [0, 0.5, 1, 0.25], duration: 4)
        }
        let result = await task.value

        XCTAssertFalse(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertEqual(result.waveform.waveform, [0, 0.5, 1, 0.25])
        XCTAssertEqual(result.cache.descriptor.sourceID, "large.mov")
        XCTAssertEqual(result.cache.descriptor.duration, 4, accuracy: 0.0001)
        XCTAssertEqual(result.cache.descriptor.fps, FrameClockSync.normalizeFPS(29.97), accuracy: 0.0001)
        XCTAssertFalse(result.cache.isEmpty)
    }

    func testCancelledLoaderReturnsCancelledResultWithoutCache() async {
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/cancel.mov"),
            sourceID: "cancel.mov",
            durationHint: 10,
            fps: 30
        )

        let task = WaveformAsyncLoader.load(request: request) { _ in
            try? await Task.sleep(nanoseconds: 50_000_000)
            return WaveformPeakResult(waveform: [1, 1, 1], duration: 10)
        }
        task.cancel()
        let result = await task.value

        XCTAssertTrue(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertTrue(result.cache.isEmpty)
        XCTAssertEqual(result.waveform.waveform, [])
    }

    func testDetachedLoaderReusesMemoizedWaveformForSameFile() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let firstRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let secondRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )

        let first = await WaveformAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.1, 0.9, 0.2], duration: 4)
        }.value
        let second = await WaveformAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.3, 0.7, 0.4], duration: 4)
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertEqual(second.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertEqual(second.cache.descriptor.sourceID, tempURL.lastPathComponent)
    }

    func testCacheDescriptorCanUpdateMetadataWithoutRebuildingLevels() {
        let cache = WaveformLowResolutionCache.build(
            peaks: [0, 0.5, 1, 0.25],
            duration: 4,
            fps: 30,
            sourceID: "before.mov"
        )

        let updated = cache.updatingDescriptor(duration: 8, fps: 60, sourceID: "after.mov")

        XCTAssertEqual(updated.descriptor.sourceID, "after.mov")
        XCTAssertEqual(updated.descriptor.duration, 8, accuracy: 0.0001)
        XCTAssertEqual(updated.descriptor.fps, 60, accuracy: 0.0001)
        XCTAssertEqual(updated.levels, cache.levels)
    }

    func testEmptyWaveformKeepsDescriptorForFallbackTimeline() {
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/no_audio.mp4"),
            sourceID: "no_audio.mp4",
            durationHint: 12,
            fps: 24
        )

        let result = WaveformAsyncLoader.makeResult(
            for: request,
            waveform: WaveformPeakResult(waveform: [], duration: 12),
            elapsedMilliseconds: 3
        )

        XCTAssertFalse(result.isCancelled)
        XCTAssertTrue(result.cache.isEmpty)
        XCTAssertEqual(result.cache.descriptor.sourceID, "no_audio.mp4")
        XCTAssertEqual(result.cache.descriptor.duration, 12, accuracy: 0.0001)
        XCTAssertEqual(result.cache.descriptor.fps, 24, accuracy: 0.0001)
    }
}

private actor InvocationCounter {
    private var value = 0

    func increment() {
        value += 1
    }

    func currentValue() -> Int {
        value
    }
}
