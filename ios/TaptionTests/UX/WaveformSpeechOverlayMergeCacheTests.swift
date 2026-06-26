import Testing
@testable import Taption

struct WaveformSpeechOverlayMergeCacheTests {
    @Test func snappedMergeCombinesOverlappingRangesOnFrameGrid() {
        let merged = WaveformSpeechOverlayMergePolicy.snappedMergedRanges(
            [
                WaveformSpeechRange(start: 1.00, end: 1.04),
                WaveformSpeechRange(start: 1.03, end: 1.10),
                WaveformSpeechRange(start: 2.00, end: 2.03)
            ],
            fps: 30
        )

        #expect(merged.count == 2)
        #expect(merged[0].start <= 1.0)
        #expect(merged[0].end >= 1.1)
        #expect(merged[1].end > merged[1].start)
    }

    @Test @MainActor func cacheReusesMergedRangesForUnchangedSpeechSignature() {
        let cache = WaveformSpeechOverlayMergeCache()
        let ranges = [
            WaveformSpeechRange(start: 0.2, end: 0.5),
            WaveformSpeechRange(start: 0.4, end: 0.8)
        ]

        let first = cache.mergedRanges(speechRanges: ranges, fps: 29.97)
        let second = cache.mergedRanges(speechRanges: ranges, fps: 29.97)

        #expect(first == second)
        #expect(cache.rebuildCount == 1)
    }

    @Test @MainActor func cacheRebuildsWhenFPSChanges() {
        let cache = WaveformSpeechOverlayMergeCache()
        let ranges = [WaveformSpeechRange(start: 0.2, end: 0.5)]

        _ = cache.mergedRanges(speechRanges: ranges, fps: 24)
        _ = cache.mergedRanges(speechRanges: ranges, fps: 30)

        #expect(cache.rebuildCount == 2)
    }
}
