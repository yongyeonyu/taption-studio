import XCTest
@testable import Taption

final class WaveformColumnRenderCacheTests: XCTestCase {
    @MainActor
    func testCacheReusesColumnsForSameRenderSignature() {
        let renderCache = WaveformColumnRenderCache()
        let waveformCache = makeWaveformCache()

        let first = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        let second = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )

        XCTAssertEqual(first, second)
        XCTAssertEqual(renderCache.rebuildCount, 1)
    }

    @MainActor
    func testCacheRebuildsWhenVisibleWindowChanges() {
        let renderCache = WaveformColumnRenderCache()
        let waveformCache = makeWaveformCache()

        _ = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        _ = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 2,
            visibleEnd: 9,
            maxHeight: 14
        )

        XCTAssertEqual(renderCache.rebuildCount, 2)
    }

    private func makeWaveformCache() -> WaveformLowResolutionCache {
        WaveformLowResolutionCache.build(
            peaks: (0..<1_200).map { Float(($0 % 60) + 1) / 60 },
            duration: 40,
            fps: 30,
            sourceID: "column-cache.mov",
            maxLevels: 6
        )
    }
}
