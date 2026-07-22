import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct TimelineZoomStateTests {
    @Test func readOnlyTimelineDismissesOnlyAnActiveEditingContext() {
        #expect(!TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: false,
            hasEditingOrKeyboardContext: false,
            preservesSoftwareKeyboardEditingSession: false
        ))
        #expect(TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: false,
            hasEditingOrKeyboardContext: true,
            preservesSoftwareKeyboardEditingSession: false
        ))
        #expect(!TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: false,
            hasEditingOrKeyboardContext: true,
            preservesSoftwareKeyboardEditingSession: true
        ))
        #expect(!TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: true,
            hasEditingOrKeyboardContext: true,
            preservesSoftwareKeyboardEditingSession: false
        ))
    }

    @Test func timelineEditingStartsAtTrianglePresetAndContinuesToMaximumZoom() {
        let totalDuration: TimeInterval = 1_240
        let detailWindow: TimeInterval = 8
        let threshold = TimelineZoomState.timelineEditingScaleThreshold(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        )

        #expect(threshold == 155)
        #expect(!TimelineZoomState(scale: threshold - 0.01).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
        #expect(TimelineZoomState(scale: threshold).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
        #expect(TimelineZoomState(scale: TimelineZoomState.maximumScale).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
    }

    @Test func shortTimelineTrianglePresetAllowsEditingAtFitScale() {
        let state = TimelineZoomState()

        #expect(state.allowsTimelineEditing(totalDuration: 5, detailWindowDuration: 8))
    }

    @Test func displayedZoomPercentUsesSharedLogarithmicScale() {
        #expect(TimelineZoomState(scale: TimelineZoomState.fitScale).displayPercent == 0)
        #expect(TimelineZoomState(scale: pow(TimelineZoomState.maximumScale, 0.49)).displayPercent == 49)
        #expect(TimelineZoomState(scale: pow(TimelineZoomState.maximumScale, 0.50)).displayPercent == 50)
        #expect(TimelineZoomState(scale: pow(TimelineZoomState.maximumScale, 0.51)).displayPercent == 51)
        #expect(TimelineZoomState(scale: TimelineZoomState.maximumScale).displayPercent == 100)
    }

    @Test func pinchZoomClampsBetweenFitAndMaximumScale() {
        var state = TimelineZoomState()

        state.beginPinch()
        state.updatePinch(magnification: 8000)
        #expect(state.scale == TimelineZoomState.maximumScale)

        state = TimelineZoomState()
        state.beginPinch()
        state.updatePinch(magnification: 0.01)
        #expect(state.scale == TimelineZoomState.fitScale)
    }

    @Test func maximumZoomAllowsDeepFrameLevelInspection() {
        let state = TimelineZoomState(scale: 1_000)

        #expect(state.scale == 1_000)
        #expect(TimelineZoomState.maximumScale >= 4_800)
        #expect(TimelineZoomState.maximumContentWidth >= 960_000)
    }

    @Test func strongPinchInSnapsBackToFitView() {
        var state = TimelineZoomState(scale: 8)

        state.beginPinch()
        state.endPinch(magnification: CGFloat(TimelineZoomState.fitPinchThreshold - 0.01))

        #expect(state.isFitToView)
        #expect(state.contentWidth(fitting: 320) == 320)
    }

    @Test func moderatePinchInKeepsZoomedTimeline() {
        var state = TimelineZoomState(scale: 8)

        state.beginPinch()
        state.endPinch(magnification: 0.28)

        #expect(!state.isFitToView)
        #expect(state.scale > TimelineZoomState.fitScale)
    }

    @Test func fitPinchRequiresDeliberateTwoFingerCloseGesture() {
        var state = TimelineZoomState(scale: 6)

        state.beginPinch()
        state.endPinch(magnification: 0.24)

        #expect(!state.isFitToView)
        #expect(state.scale > TimelineZoomState.fitScale)

        state.beginPinch()
        state.endPinch(magnification: 0.18)

        #expect(state.isFitToView)
    }

    @Test func trackpadPinchCanUseLessSensitiveFitThreshold() {
        var state = TimelineZoomState(scale: 6)

        state.beginPinch()
        state.endPinch(magnification: 0.18, fitThreshold: 0.12)

        #expect(!state.isFitToView)
        #expect(state.scale > TimelineZoomState.fitScale)
    }

    @Test func detailedPinchMagnificationDampensRawFingerDistance() {
        let zoomIn = Double(TimelineZoomState.detailedPinchMagnification(1.5))
        let zoomOut = Double(TimelineZoomState.detailedPinchMagnification(0.5))

        #expect(zoomIn > 1)
        #expect(zoomIn < 1.25)
        #expect(zoomOut < 1)
        #expect(zoomOut > 0.70)
    }

    @Test func trackpadPinchSensitivityRespondsFasterThanDefaultDetailedPinch() {
        let defaultZoomIn = Double(TimelineZoomState.detailedPinchMagnification(1.5))
        let trackpadZoomIn = Double(
            TimelineZoomState.detailedPinchMagnification(
                1.5,
                sensitivity: TimelineTrackpadView.trackpadDetailedPinchSensitivity
            )
        )
        let defaultZoomOut = Double(TimelineZoomState.detailedPinchMagnification(0.5))
        let trackpadZoomOut = Double(
            TimelineZoomState.detailedPinchMagnification(
                0.5,
                sensitivity: TimelineTrackpadView.trackpadDetailedPinchSensitivity
            )
        )

        #expect(trackpadZoomIn > defaultZoomIn)
        #expect(trackpadZoomOut < defaultZoomOut)
    }

    @Test func detailedPinchUpdatesScaleMoreGraduallyThanRawMagnification() {
        var state = TimelineZoomState(scale: 4)

        state.beginPinch()
        state.updateDetailedPinch(magnification: 1.5)

        #expect(state.scale > 4)
        #expect(state.scale < 5)
    }

    @Test func detailedPinchUsesRawDistanceForDeliberateFitGesture() {
        var state = TimelineZoomState(scale: 6)

        state.beginPinch()
        state.endDetailedPinch(magnification: 0.18, fitThreshold: 0.12)
        #expect(!state.isFitToView)

        state.beginPinch()
        state.endDetailedPinch(magnification: 0.10, fitThreshold: 0.12)
        #expect(state.isFitToView)
    }

    @Test func contentWidthScalesFromViewportAndCapsForLowEndDevices() {
        let fit = TimelineZoomState(scale: 1)
        let zoomed = TimelineZoomState(scale: 4)
        let capped = TimelineZoomState(scale: TimelineZoomState.maximumScale)

        #expect(fit.contentWidth(fitting: 500) == 500)
        #expect(zoomed.contentWidth(fitting: 500) == 2_000)
        #expect(capped.contentWidth(fitting: 10_000) == TimelineZoomState.maximumContentWidth)
    }

    @Test func segmentToolZoomControlsSetExpectedScales() {
        var state = TimelineZoomState()

        state.zoomIn()
        #expect(state.scale == 1.5)

        state.zoomOut()
        #expect(state.isFitToView)

        state.setVisibleDuration(seconds: 10, totalDuration: 60)
        #expect(state.scale == 6)

        state.setVisibleDuration(seconds: 10, totalDuration: 8)
        #expect(state.isFitToView)
    }

    @Test func oneFrameRulerScaleFitsEveryFrameTickIntoViewportSpacing() {
        var state = TimelineZoomState()

        state.zoomToOneFrameRulerScale(totalFrames: 1_800, viewportWidth: 600)

        #expect(state.scale == 24)
        #expect(state.contentWidth(fitting: 600) == 14_400)
        let visibleRange = TimelineViewportLayout.make(
            viewportWidth: 600,
            currentFrame: 0,
            totalFrames: 1_800,
            zoomState: state
        )
            .visibleFrameRange(totalFrames: 1_800)
        let frameTicks = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: visibleRange,
            totalFrames: 1_800,
            fps: 30,
            width: 600
        )

        #expect(visibleRange.upperBound - visibleRange.lowerBound <= 75)
        #expect(frameTicks.count == visibleRange.upperBound - visibleRange.lowerBound)
    }

    @Test func oneFrameRulerScaleClampsToEffectiveContentWidthCap() {
        var state = TimelineZoomState()

        state.zoomToOneFrameRulerScale(totalFrames: 500_000, viewportWidth: 600)

        #expect(state.scale == 1_600)
        #expect(state.contentWidth(fitting: 600) == TimelineZoomState.maximumContentWidth)
    }

    @Test func pinchInteractionFlagTracksGestureLifecycleAndSettlesOnDiscreteZoom() {
        var state = TimelineZoomState()
        #expect(!state.isPinchInteractionActive)

        state.beginPinch()
        #expect(state.isPinchInteractionActive)
        state.updatePinch(magnification: 2)
        #expect(state.isPinchInteractionActive)
        state.endPinch(magnification: 2)
        #expect(!state.isPinchInteractionActive)

        // Fit-threshold pinch end settles through fitToView.
        state.beginPinch()
        state.endPinch(magnification: 0.1)
        #expect(!state.isPinchInteractionActive)

        state.beginPinch()
        state.endDetailedPinch(magnification: 2)
        #expect(!state.isPinchInteractionActive)

        // Every discrete zoom mutation settles a dangling flag.
        state.beginPinch()
        state.zoomToScale(3)
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.zoomIn()
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.zoomOut()
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.fitToView()
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.setVisibleDuration(seconds: 10, totalDuration: 100)
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.zoomToOneFrameRulerScale(totalFrames: 1_000, viewportWidth: 600)
        #expect(!state.isPinchInteractionActive)
    }

    @Test func zoomInButtonSequenceFromFitToMaximumProducesExactDisplayedPercents() {
        // PR20 D3 harness contract: driving the real zoomIn() button from fit to
        // maximum yields exactly 22 scales at these displayed percentages.
        var state = TimelineZoomState()
        var scales: [Double] = [state.scale]
        while state.scale < TimelineZoomState.maximumScale {
            let previous = state.scale
            state.zoomIn()
            #expect(state.scale > previous)
            scales.append(state.scale)
        }
        let percents = scales.map { TimelineZoomState.displayPercent(forScale: $0) }

        #expect(scales.count == 22)
        #expect(percents == [
            0, 5, 10, 14, 19, 24, 29, 33, 38, 43, 48,
            53, 57, 62, 67, 72, 77, 81, 86, 91, 96, 100
        ])
        #expect(scales.first == TimelineZoomState.fitScale)
        #expect(scales.last == TimelineZoomState.maximumScale)
    }

    @Test func zoomOutButtonSequenceFromMaximumToFitProducesExactDisplayedPercents() {
        // PR20 D3 harness contract: driving the real zoomOut() button from the
        // maximum anchor back to fit yields exactly 22 scales. This is NOT the
        // mirror of the zoomIn list — zoomOut divides from 4_800 while zoomIn
        // multiplies from 1.0, so the intermediate logarithmic percents differ.
        var state = TimelineZoomState(scale: TimelineZoomState.maximumScale)
        var scales: [Double] = [state.scale]
        while state.scale > TimelineZoomState.fitScale {
            let previous = state.scale
            state.zoomOut()
            #expect(state.scale < previous)
            scales.append(state.scale)
        }
        let percents = scales.map { TimelineZoomState.displayPercent(forScale: $0) }

        #expect(scales.count == 22)
        #expect(percents == [
            100, 95, 90, 86, 81, 76, 71, 67, 62, 57, 52,
            47, 43, 38, 33, 28, 23, 19, 14, 9, 4, 0
        ])
        #expect(scales.first == TimelineZoomState.maximumScale)
        #expect(scales.last == TimelineZoomState.fitScale)
    }

    @Test func retainedSpineRoutesIntermediateScrubToLeafWithoutStateCommit() {
        // Spine on + non-interpolating (scrub preview / paused): the retained
        // CALayer leaf moves the playhead, so no localPlayheadFrame @State write
        // and no full Canvas body evaluation per input.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: true,
            isInterpolatingPlayback: false
        ) == .retainedSpineLeaf)
        // Spine off (A/B lane): the legacy @State commit stays the only driver.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: false,
            isInterpolatingPlayback: false
        ) == .localStateCommit)
        // Interpolating playback: the interpolated render clock owns the frame,
        // so no per-publish @State commit regardless of the spine flag.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: true,
            isInterpolatingPlayback: true
        ) == .retainedSpineLeaf)
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: false,
            isInterpolatingPlayback: true
        ) == .retainedSpineLeaf)
    }

    @Test func spineEnabledPausedScrubSkipsLegacyRenderClockSync() {
        // Spine on + non-interpolating (paused overview scrub): the retained
        // spine clock already moves the CALayer leaf, so the legacy
        // @StateObject render clock must NOT sync — its @Published
        // interpolatedTime write would re-evaluate the whole Canvas body per
        // scrub input (the D3 fan-out leak).
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: true,
            isInterpolatingPlayback: false
        ) == false)
        // Spine off (A/B lane): the legacy @State clock is the only playhead
        // driver and must keep syncing.
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: false,
            isInterpolatingPlayback: false
        ) == true)
        // Actual / centered interpolating playback: the interpolating clock owns
        // the frame and must run regardless of the spine flag.
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: true,
            isInterpolatingPlayback: true
        ) == true)
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: false,
            isInterpolatingPlayback: true
        ) == true)
    }

    @Test func cancelPinchSettlesInteractionFlagWithoutChangingScale() {
        var state = TimelineZoomState()
        state.zoomToScale(3)

        // System cancellation: no onEnded, the cancel path must clear the
        // flag or the movement fast path freezes forever.
        state.beginPinch()
        state.updateDetailedPinch(magnification: 2)
        let midGestureScale = state.scale
        state.cancelPinch()
        #expect(!state.isPinchInteractionActive)
        #expect(state.scale == midGestureScale)

        // A subsequent pinch starts from the settled scale.
        state.beginPinch()
        #expect(state.isPinchInteractionActive)
        state.updatePinch(magnification: 1)
        #expect(state.scale == midGestureScale)
        state.endPinch(magnification: 1)
        #expect(!state.isPinchInteractionActive)
    }
}
