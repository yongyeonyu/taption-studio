import AVFoundation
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
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(first.cacheSource, "extracted")
        XCTAssertTrue(first.cacheDiagnostics.memoryCacheMiss)
        XCTAssertTrue(first.cacheDiagnostics.diskCacheMiss)
        XCTAssertGreaterThan(first.cacheDiagnostics.diskWriteBytes, 0)
        XCTAssertTrue(first.cacheDiagnostics.completedResultStored)
        XCTAssertGreaterThanOrEqual(
            first.cacheDiagnostics.inFlightExtractionCount,
            1
        )
        XCTAssertFalse(first.cacheDiagnostics.cacheWorkMainThread)
        XCTAssertEqual(second.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertTrue(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "memory")
        XCTAssertTrue(second.cacheDiagnostics.memoryCacheHit)
        XCTAssertGreaterThan(second.cacheDiagnostics.memoryResidentBytes, 0)
        XCTAssertGreaterThan(second.cacheDiagnostics.memoryEntryCount, 0)
        XCTAssertFalse(second.cacheDiagnostics.cacheWorkMainThread)
        XCTAssertEqual(second.cache.descriptor.sourceID, tempURL.lastPathComponent)
        XCTAssertFalse(first.cacheDiagnostics.staleResultRejected)
        XCTAssertFalse(second.cacheDiagnostics.staleResultRejected)
    }

    func testDetachedLoaderReusesPersistedWaveformAfterMemoryCacheReset() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-disk-cache".utf8).write(to: tempURL)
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
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting(includeDisk: false)
        let second = await WaveformAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.3, 0.7, 0.4], duration: 4)
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(first.cacheSource, "extracted")
        XCTAssertEqual(second.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertTrue(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "disk")
        XCTAssertTrue(second.cacheDiagnostics.memoryCacheMiss)
        XCTAssertTrue(second.cacheDiagnostics.diskCacheHit)
        XCTAssertGreaterThan(second.cacheDiagnostics.diskReadBytes, 0)
        XCTAssertFalse(second.cacheDiagnostics.cacheWorkMainThread)

        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testDetachedLoaderSharesInflightWaveformExtractionForSameFile() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-inflight-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let pause = AsyncPause()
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

        let firstTask = WaveformAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(waveform: [0.2, 0.8, 0.4], duration: 4)
        }
        while true {
            let startedCount = await counter.currentValue()
            let waiterCount = await pause.waiterCount()
            if startedCount >= 1, waiterCount >= 1 {
                break
            }
            await Task.yield()
        }

        let secondTask = WaveformAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(waveform: [0.9, 0.1, 0.7], duration: 4)
        }

        await Task.yield()
        await pause.resume()

        let first = await firstTask.value
        let second = await secondTask.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.waveform.waveform, second.waveform.waveform)
        XCTAssertEqual(first.cache.descriptor.sourceID, tempURL.lastPathComponent)
        XCTAssertEqual(second.cache.descriptor.sourceID, tempURL.lastPathComponent)
        XCTAssertGreaterThanOrEqual(
            max(
                first.cacheDiagnostics.inFlightExtractionCount,
                second.cacheDiagnostics.inFlightExtractionCount
            ),
            1
        )
    }

    func testCancelledSharedInflightWaveformDoesNotPopulateCache() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-cancelled-inflight".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )

        let cancelledTask = WaveformAsyncLoader.load(request: request) { _ in
            await counter.increment()
            try? await Task.sleep(nanoseconds: 50_000_000)
            return WaveformPeakResult(waveform: [0.9, 0.9, 0.9], duration: 4)
        }
        while await counter.currentValue() < 1 {
            await Task.yield()
        }

        cancelledTask.cancel()
        let cancelled = await cancelledTask.value
        XCTAssertTrue(cancelled.isCancelled)

        let retry = await WaveformAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.1, 0.7, 0.3], duration: 4)
        }.value

        XCTAssertFalse(retry.isCancelled)
        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 2)
        XCTAssertEqual(retry.waveform.waveform, [0.1, 0.7, 0.3])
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

    /// PERF-001 requires one request-scoped record that can distinguish a
    /// memory hit, disk hit/miss, eviction, I/O cost and stale rejection while
    /// proving the cache work stayed off the input/main callback.
    func testPeakCacheTelemetryContractIsCarriedByLoadResult() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/Core/Release/Media/WaveformAsyncLoader.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        for requiredField in [
            "memory_resident_bytes",
            "memory_evicted_bytes",
            "memory_entry_count",
            "disk_read_bytes",
            "disk_read_elapsed_ms",
            "disk_write_bytes",
            "disk_write_elapsed_ms",
            "disk_pruned_file_count",
            "in_flight_extraction_count",
            "stale_result_rejected",
            "cache_work_main_thread"
        ] {
            XCTAssertTrue(
                source.contains(requiredField),
                "missing request-scoped PERF-001 field: \(requiredField)"
            )
        }
        XCTAssertTrue(source.contains("let cacheDiagnostics:"))
    }

    // MARK: - rev430 atomic D: shared peak codec + canonical media identity

    /// The project-bundled peak asset must carry the FULL canonical waveform. A
    /// 30-minute source at 96 points/second is ~172,800 peaks — far above the
    /// 96,000 display cache cap — so the codec must round-trip that scale exactly.
    func testProjectWaveformCodecRoundTripsCanonicalThirtyMinutePeakCount() throws {
        let count = 172_799
        let peaks = (0..<count).map { Float($0 % 100) / 100.0 }
        let key = "canonical-media-fingerprint"
        let schema = AISSProjectWaveformPeakAssetStore.schema
        let maximum = AISSProjectWaveformPeakAssetStore.maximumPeakCount
        XCTAssertGreaterThan(maximum, WaveformPeaks.maxDisplayPoints)

        let data = try XCTUnwrap(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: peaks, duration: 1800),
                key: key,
                schema: schema,
                maximumPeakCount: maximum
            )
        )
        let decoded = try XCTUnwrap(
            WaveformPeakBinaryCodec.decode(
                data,
                expectedKey: key,
                schema: schema,
                maximumPeakCount: maximum
            )
        )
        XCTAssertEqual(decoded.waveform.count, count)
        XCTAssertEqual(decoded.waveform, peaks)
        XCTAssertEqual(decoded.duration, 1800, accuracy: 0.0001)
    }

    /// Fail-closed: over-bound peak counts are refused on encode, and a valid
    /// payload decodes only under the exact key + schema — a wrong key (source
    /// mismatch), wrong schema (legacy/generation drift), truncation, or foreign
    /// bytes all return nil so the caller re-extracts from the canonical media.
    func testProjectWaveformCodecFailsClosedOnBoundKeySchemaAndCorruption() throws {
        let schema = AISSProjectWaveformPeakAssetStore.schema
        let key = "identity-key"

        // Over-bound peakCount is rejected at encode time.
        XCTAssertNil(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [Float](repeating: 0.5, count: 5), duration: 1),
                key: key,
                schema: schema,
                maximumPeakCount: 4
            )
        )
        // Empty peaks and non-positive duration are rejected too.
        XCTAssertNil(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [], duration: 1),
                key: key, schema: schema, maximumPeakCount: 96_000
            )
        )
        XCTAssertNil(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [0.5], duration: 0),
                key: key, schema: schema, maximumPeakCount: 96_000
            )
        )

        let data = try XCTUnwrap(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [0.1, 0.9, 0.4], duration: 2),
                key: key, schema: schema, maximumPeakCount: 96_000
            )
        )
        // Exact key + schema decodes.
        XCTAssertNotNil(
            WaveformPeakBinaryCodec.decode(data, expectedKey: key, schema: schema, maximumPeakCount: 96_000)
        )
        // Wrong key (media changed) fails closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(data, expectedKey: "other", schema: schema, maximumPeakCount: 96_000)
        )
        // Wrong schema (legacy asset) fails closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(data, expectedKey: key, schema: "taption.project.waveform_peaks.v0", maximumPeakCount: 96_000)
        )
        // Truncated payload fails closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(Data(data.prefix(data.count - 4)), expectedKey: key, schema: schema, maximumPeakCount: 96_000)
        )
        // Foreign (non-magic) bytes fail closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(Data("NOTPEAKS-payload".utf8), expectedKey: key, schema: schema, maximumPeakCount: 96_000)
        )
    }

    /// The waveform identity is the ORIGINAL media identity (file path + size +
    /// mtime) — never a cut list. It is therefore invariant across a pure
    /// split/reorder/trim of that one source ("split → same identity") and only
    /// changes when the underlying file bytes change.
    func testCanonicalMediaCacheKeyDependsOnlyOnFileIdentityNotEdits() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("canonical-identity-\(UUID().uuidString).mov")
        try Data("original-media-bytes".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let first = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        let second = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        // Stable for the same file (a split/reorder/trim does not touch the file).
        XCTAssertEqual(first, second)
        XCTAssertFalse(first.contains("cut"))
        XCTAssertFalse(first.contains("clip"))

        // A genuine media change (different bytes → different size) rekeys.
        try Data("original-media-bytes-plus-more".utf8).write(to: url)
        let afterMediaChange = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        XCTAssertNotEqual(first, afterMediaChange)
    }

    func testAssetLoadPostsThrottledProgressFractionNotifications() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-fraction-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: audioURL) }
        try Self.makeToneAudio(at: audioURL, duration: 30)

        let request = WaveformAsyncAssetLoadRequest(
            requestID: UUID(),
            asset: AVURLAsset(url: audioURL),
            sourceID: "fraction.m4a",
            cacheKey: "fraction-test-\(UUID().uuidString)",
            durationHint: 30,
            fps: 30,
            publishesProgress: false
        )
        let recorder = FractionNotificationRecorder(requestID: request.requestID)
        let observer = NotificationCenter.default.addObserver(
            forName: WaveformAsyncLoadProgressNotification.name,
            object: nil,
            queue: nil
        ) { notification in
            recorder.record(notification)
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        let result = await WaveformAsyncLoader.load(request: request).value

        XCTAssertFalse(result.isCancelled)
        XCTAssertFalse(result.waveform.waveform.isEmpty)
        let fractions = recorder.fractions
        XCTAssertFalse(
            fractions.isEmpty,
            "an uncached extraction must post progress_fraction notifications even with publishesProgress == false"
        )
        XCTAssertTrue(fractions.allSatisfy { $0 > 0 && $0 < 1 })
    }

    private static func makeToneAudio(
        at url: URL,
        duration: TimeInterval,
        sampleRate: Double = 44_100
    ) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = try XCTUnwrap(
            AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        )
        let frameCount = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        let buffer = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
        )
        buffer.frameLength = frameCount
        if let channel = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                channel[frame] = Float(
                    sin(2 * Double.pi * 440 * Double(frame) / sampleRate) * 0.2
                )
            }
        }
        try file.write(from: buffer)
    }
}

private final class FractionNotificationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let requestID: UUID
    private var storage: [Double] = []

    init(requestID: UUID) {
        self.requestID = requestID
    }

    func record(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              userInfo[WaveformAsyncLoadProgressNotification.kindKey] as? String
                == WaveformAsyncLoadProgressNotification.progressFractionKind,
              userInfo[WaveformAsyncLoadProgressNotification.requestIDKey] as? UUID == requestID,
              let fraction = userInfo[
                WaveformAsyncLoadProgressNotification.fractionKey
              ] as? Double else {
            return
        }
        lock.lock()
        storage.append(fraction)
        lock.unlock()
    }

    var fractions: [Double] {
        lock.lock()
        let value = storage
        lock.unlock()
        return value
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

private actor AsyncPause {
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private var isReleased = false

    func wait() async {
        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func resume() {
        guard !isReleased else { return }
        isReleased = true
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }

    func waiterCount() -> Int {
        continuations.count
    }
}
