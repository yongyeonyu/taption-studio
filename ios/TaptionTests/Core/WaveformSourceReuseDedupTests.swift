import XCTest
@testable import Taption

/// C3 + cache-eviction bound: the shared peak memoizer extracts a given source
/// exactly once across repeated loads, and its in-memory store stays bounded.
final class WaveformSourceReuseDedupTests: XCTestCase {

    private actor CallCounter {
        private(set) var count = 0
        func bump() { count += 1 }
    }

    /// Async gate that lets a test hold an extraction "in flight" until it has
    /// arranged a second (concurrent / joining) waiter, then release it.
    private actor Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func open() {
            isOpen = true
            let pending = waiters
            waiters.removeAll()
            pending.forEach { $0.resume() }
        }
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    private func makeTempFile(_ tag: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf_reuse_\(tag)_\(UUID().uuidString).bin")
        try? Data([0x01, 0x02, 0x03, 0x04]).write(to: url)
        return url
    }

    private func request(_ url: URL) -> WaveformAsyncLoadRequest {
        WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: url,
            sourceID: url.lastPathComponent,
            fps: 60
        )
    }

    func testSameSourceExtractionRunsOnceAcrossTwoLoads() async {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("same")
        defer { try? FileManager.default.removeItem(at: url) }

        let counter = CallCounter()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.bump()
            return WaveformPeakResult(waveform: [0.1, 0.2, 0.3, 0.4], duration: 1)
        }

        _ = await WaveformAsyncLoader.load(request: request(url), extractor: extractor).value
        _ = await WaveformAsyncLoader.load(request: request(url), extractor: extractor).value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "Second load of the same source must reuse the cached peaks (A→B extraction count 1).")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testConcurrentInFlightSameSourceExtractsOnce() async {
        // C2: two concurrent loads of the same source share ONE extraction — the
        // second joins the in-flight decode rather than starting a second one.
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("concurrent")
        defer { try? FileManager.default.removeItem(at: url) }

        let counter = CallCounter()
        let gate = Gate()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.bump()
            await gate.wait()
            return WaveformPeakResult(waveform: [0.5, 0.5, 0.5, 0.5], duration: 1)
        }

        let taskA = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        let taskB = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        // Give both loads time to register as waiters on the shared extraction
        // while it is blocked, then release it.
        try? await Task.sleep(nanoseconds: 80_000_000)
        await gate.open()
        _ = await taskA.value
        _ = await taskB.value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "Concurrent same-source loads must share one extraction (C2).")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testResidentOrInFlightJoinsInFlightExtractionWithoutSecondDecode() async {
        // C2: while a raw source extraction is still in flight, the composition
        // source-reuse readiness check joins it and returns its peaks — it must
        // NOT trigger a second (composition) decode.
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("join")
        defer { try? FileManager.default.removeItem(at: url) }

        let counter = CallCounter()
        let gate = Gate()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.bump()
            await gate.wait()
            return WaveformPeakResult(waveform: [0.6, 0.6, 0.6, 0.6], duration: 1)
        }

        let loadTask = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        // Wait until the extraction has actually started (in flight).
        while await counter.count == 0 { await Task.yield() }

        let base = try! XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        async let joinedResult = WaveformAsyncLoader.residentOrInFlightSourcePeaks(forCacheKey: base)
        // Let the join register as a waiter before releasing the extraction.
        try? await Task.sleep(nanoseconds: 40_000_000)
        await gate.open()

        let joined = await joinedResult
        _ = await loadTask.value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "Joining an in-flight extraction must not start a second decode (C2).")
        XCTAssertNotNil(joined.peaks)
        XCTAssertTrue(joined.wasInFlight, "Peaks came from a joined in-flight extraction.")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testMemoizerStoredKeysStayBounded() async {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let maxEntries = WaveformAsyncLoader.memoizerMaxEntriesForTesting
        let total = maxEntries + 4
        var urls: [URL] = []
        for index in 0..<total {
            let url = makeTempFile("bound_\(index)")
            urls.append(url)
            let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
                WaveformPeakResult(waveform: [0.1, 0.2, 0.3, 0.4], duration: 1)
            }
            _ = await WaveformAsyncLoader.load(request: request(url), extractor: extractor).value
        }

        let stored = await WaveformAsyncLoader.memoizedStoredKeyCountForTesting()
        XCTAssertLessThanOrEqual(stored, maxEntries, "Memoizer memory store must be LRU-bounded.")

        urls.forEach { try? FileManager.default.removeItem(at: $0) }
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }
}
