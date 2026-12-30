import CoreGraphics
import Testing
import TaptionCoreEngine
@testable import Taption

struct TimelineRulerRenderDataCacheTests {
    @Test @MainActor func cacheReusesRenderDataForSameSignature() {
        let cache = TimelineRulerRenderDataCache()
        let state = videoState()
        let layout = layout(currentFrame: 300)

        let first = cache.renderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout,
            width: 1_200,
            displayScale: 2
        )
        let second = cache.renderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout,
            width: 1_200,
            displayScale: 2
        )

        #expect(first == second)
        #expect(cache.rebuildCount == 1)
    }

    @Test @MainActor func cacheRebuildsWhenViewportOffsetMovesToNewPixel() {
        let cache = TimelineRulerRenderDataCache()
        let state = videoState()

        _ = cache.renderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout(currentFrame: 300),
            width: 1_200,
            displayScale: 2
        )
        _ = cache.renderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout(currentFrame: 360),
            width: 1_200,
            displayScale: 2
        )

        #expect(cache.rebuildCount == 2)
    }

    @Test @MainActor func retainedRenderDataReusesResultWhileScrollingInsideWindow() {
        let cache = TimelineRulerRenderDataCache()
        let state = videoState()

        let first = cache.retainedRenderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout(currentFrame: 300),
            windowStartX: 1_200,
            windowWidth: 3_600,
            windowFrameRange: 900...3_600,
            displayScale: 2
        )
        // A different live scroll offset (simulated via a different playhead
        // frame/layout) with the same window must reuse the cached result.
        let second = cache.retainedRenderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout(currentFrame: 340),
            windowStartX: 1_200,
            windowWidth: 3_600,
            windowFrameRange: 900...3_600,
            displayScale: 2
        )

        #expect(first == second)
        #expect(cache.retainedRebuildCount == 1)
    }

    @Test @MainActor func retainedRenderDataRebuildsWhenWindowSlides() {
        let cache = TimelineRulerRenderDataCache()
        let state = videoState()

        _ = cache.retainedRenderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout(currentFrame: 300),
            windowStartX: 1_200,
            windowWidth: 3_600,
            windowFrameRange: 900...3_600,
            displayScale: 2
        )
        _ = cache.retainedRenderData(
            videoState: state,
            totalFrames: state.totalFrames,
            layout: layout(currentFrame: 300),
            windowStartX: 2_400,
            windowWidth: 3_600,
            windowFrameRange: 1_800...4_500,
            displayScale: 2
        )

        #expect(cache.retainedRebuildCount == 2)
    }

    @Test @MainActor func trimmedTimeResumesAtTheFirstKeptFrameInBothRulerPaths() throws {
        let cache = TimelineRulerRenderDataCache()
        let clock = NLETrimClock(ordered: [("trim", 210, 60)])
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_200, currentFrame: 240, totalFrames: 360,
            zoomState: TimelineZoomState(scale: 2), displayScale: 2)
        let scale = layout.contentWidth / 360
        for retained in [false, true] {
            let start = retained ? 200 * scale : -layout.contentOffsetX
            let data = cache.trimmedRenderData(
                clock: clock, totalFrames: 360, fps: 30, layout: layout, width: 1_200,
                window: retained ? (start, 200...300) : nil)
            let mark = try #require(data.secondMarks.first { $0.second == 7 })
            #expect(mark.frame == 210)
            #expect(data.resolvedSecondLabels.contains(7))
            #expect(abs(mark.x - (270 * scale - start)) < 0.001)
            let omitted = (210 * scale - start)..<(270 * scale - start)
            #expect(!data.frameTickPixelPositions.contains { omitted.contains($0) })
            #expect(!data.secondTickPixelPositions.contains { omitted.contains($0) })
        }
        let blank = cache.trimmedRenderData(
            clock: clock, totalFrames: 360, fps: 30, layout: layout, width: 40 * scale,
            window: (220 * scale, 220...260))
        #expect(blank.frameTickPixelPositions.isEmpty)
        #expect(blank.secondMarks.isEmpty)
    }

    private func videoState() -> VideoPresentationState {
        VideoPresentationState(
            currentTime: 10,
            duration: 180,
            currentFrame: 300,
            totalFrames: 5_400,
            fps: 30,
            resolution: .zero,
            sourceName: "ruler-cache.mp4"
        )
    }

    private func layout(currentFrame: Int) -> TimelineViewportLayout {
        TimelineViewportLayout.make(
            viewportWidth: 1_200,
            currentFrame: currentFrame,
            totalFrames: 5_400,
            zoomState: TimelineZoomState(scale: 12),
            displayScale: 2
        )
    }
}
