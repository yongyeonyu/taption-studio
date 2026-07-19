import Testing
import CoreGraphics
@testable import Taption

struct TimelinePlaybackRenderClockPublishPolicyTests {
    @Test func swiftUIContentCadenceUsesStableSourceAwareRate() {
        #expect(
            TimelinePlaybackRenderClockPublishPolicy.swiftUIContentPublishFPS(
                displayFPS: 120,
                sourceFPS: 59.94
            ) == 60
        )
        #expect(
            TimelinePlaybackRenderClockPublishPolicy.swiftUIContentPublishFPS(
                displayFPS: 120,
                sourceFPS: 29.97
            ) == 60
        )
        #expect(
            TimelinePlaybackRenderClockPublishPolicy.swiftUIContentPublishFPS(
                displayFPS: 120,
                sourceFPS: 120
            ) == 120
        )
        #expect(
            TimelinePlaybackRenderClockPublishPolicy.swiftUIContentPublishFPS(
                displayFPS: 60,
                sourceFPS: 59.94
            ) == 60
        )
    }

    @Test @MainActor func fitScalePublishesOnlyWhenAPhysicalPixelCanChange() {
        let delta = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDeltaForPixelChange(
            viewportWidth: 1_200,
            zoomState: TimelineZoomState(scale: 1),
            totalFrames: 5_400,
            fps: 30,
            displayScale: 2,
            allowsDisplayRateScroll: false
        )

        #expect(delta > 0.03)
        #expect(delta < 0.04)
    }

    @Test @MainActor func highZoomBudgetsPublishDeltaBelowSourceFrameCadence() {
        let delta = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDeltaForPixelChange(
            viewportWidth: 1_200,
            zoomState: TimelineZoomState(scale: 4_800),
            totalFrames: 5_400,
            fps: 30,
            displayScale: 2,
            allowsDisplayRateScroll: false
        )

        #expect(abs(delta - (1.0 / TimelinePlaybackRenderClockPublishPolicy.maximumHighZoomPublishRate)) < 0.000_1)
        #expect(delta > (1.0 / 30.0))
        #expect(delta > TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta)
    }

    @Test @MainActor func longFitScaleCapsPixelCoalescingToThirtyHertz() {
        let delta = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDeltaForPixelChange(
            viewportWidth: 1_200,
            zoomState: TimelineZoomState(scale: 1),
            totalFrames: 9_000,
            fps: 30,
            displayScale: 2,
            allowsDisplayRateScroll: false
        )

        #expect(abs(delta - TimelinePlaybackRenderClockPublishPolicy.maximumPixelCoalescedTimeDelta) < 0.000_1)
    }

    @Test @MainActor func invalidInputsFallBackToMinimumPublishDelta() {
        let delta = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDeltaForPixelChange(
            viewportWidth: .nan,
            zoomState: TimelineZoomState(scale: 1),
            totalFrames: 0,
            fps: .nan,
            displayScale: 0,
            allowsDisplayRateScroll: false
        )

        #expect(delta == TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta)
    }

    @Test func playbackAnchorSyncSkipsOnlyWithinVisibleGeometryBucket() {
        #expect(
            TimelinePlaybackRenderClockPublishPolicy.shouldSkipPlaybackAnchorSync(
                previousAnchorTime: 10.0,
                nextAnchorTime: 10.02,
                duration: 180,
                minimumPublishTimeDelta: 0.035,
                isPlaying: true
            )
        )
        #expect(
            !TimelinePlaybackRenderClockPublishPolicy.shouldSkipPlaybackAnchorSync(
                previousAnchorTime: 10.0,
                nextAnchorTime: 10.04,
                duration: 180,
                minimumPublishTimeDelta: 0.035,
                isPlaying: true
            )
        )
        #expect(
            !TimelinePlaybackRenderClockPublishPolicy.shouldSkipPlaybackAnchorSync(
                previousAnchorTime: 179.98,
                nextAnchorTime: 180,
                duration: 180,
                minimumPublishTimeDelta: 0.035,
                isPlaying: true
            )
        )
    }

    @Test func c112ClassifiesPixelThresholdTickSkipsAsExpected() {
        let threshold = 1.0 / 30.0
        let expectedRatio = TimelinePlaybackRenderClockPublishPolicy.expectedDisplayTickSkipRatio(
            displayTickRateHz: 60,
            minimumPublishTimeDelta: threshold
        )

        #expect(expectedRatio > 0.45)
        #expect(expectedRatio < 0.55)
        #expect(
            TimelinePlaybackRenderClockPublishPolicy.isDisplayTickSkipExpected(
                observedSkipRatio: 0.50,
                displayTickRateHz: 60,
                minimumPublishTimeDelta: threshold
            )
        )
    }

    @Test func c112RejectsUnexpectedTickSkipsWhenPublishDeltaDoesNotRequireCoalescing() {
        #expect(
            !TimelinePlaybackRenderClockPublishPolicy.isDisplayTickSkipExpected(
                observedSkipRatio: 0.50,
                displayTickRateHz: 60,
                minimumPublishTimeDelta: TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta,
                tolerance: 0.05
            )
        )
    }
    @MainActor
    @Test func displayRateScrollBypassesBothFloors() {
        // Owner decision: ProMotion panels publish at pixel granularity. The
        // mode must ignore the source-frame floor and the 24Hz high-zoom floor.
        var zoomState = TimelineZoomState()
        zoomState.zoomToScale(40)
        let delta = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDeltaForPixelChange(
            viewportWidth: 1366,
            zoomState: zoomState,
            totalFrames: 54_000,
            fps: 30,
            displayScale: 2,
            allowsDisplayRateScroll: true
        )
        #expect(delta < TimelinePlaybackRenderClockPublishPolicy.sourceFramePublishDelta(fps: 30))
        #expect(delta < 1.0 / TimelinePlaybackRenderClockPublishPolicy.maximumHighZoomPublishRate)
        #expect(delta >= TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta)
    }

}
