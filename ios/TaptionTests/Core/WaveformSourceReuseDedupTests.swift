import XCTest
@testable import Taption

/// C3 + cache-eviction bound: the shared peak memoizer extracts a given source
/// exactly once across repeated loads, and its in-memory store stays bounded.
final class WaveformSourceReuseDedupTests: XCTestCase {

    private actor CallCounter {
        private(set) var count = 0
        func bump() { count += 1 }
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
