import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct SubtitleSegmentSliceGestureTests {
    @Test func downwardBodyDragIsIgnoredBecauseSplitStartsFromPlayheadHandle() {
        let translation = CGSize(width: 4, height: 48)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .none
        )
    }

    @Test func horizontalSegmentDragStaysMoveInsteadOfSlice() {
        let translation = CGSize(width: 80, height: 12)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .move
        )
    }

    @Test func shortVerticalTouchDoesNotTriggerSlice() {
        let translation = CGSize(width: 2, height: 12)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .none
        )
    }

    @Test func diagonalScrollLikeDragDoesNotTriggerSlice() {
        let translation = CGSize(width: 44, height: 50)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .none
        )
    }

    @Test func playheadSliceCommitsWhenRectHandleIsDraggedDownIntoSegment() {
        #expect(
            SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: CGSize(width: 2, height: 46),
                startY: 14,
                currentY: 60,
                segmentTopY: 24
            )
        )
        #expect(
            !SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: CGSize(width: 50, height: 40),
                startY: 14,
                currentY: 54,
                segmentTopY: 24
            )
        )
    }

    @Test func playheadSliceUsesCurrentFrameInsideSubtitleBounds() {
        #expect(
            SubtitleSegmentSliceGesture.playheadSplitFrame(
                currentFrame: 45,
                segmentStartFrame: 30,
                segmentEndFrame: 90,
                minimumSideFrames: 3
            ) == 45
        )
        #expect(
            SubtitleSegmentSliceGesture.playheadSplitFrame(
                currentFrame: 31,
                segmentStartFrame: 30,
                segmentEndFrame: 90,
                minimumSideFrames: 3
            ) == nil
        )
        #expect(
            SubtitleSegmentSliceGesture.playheadSplitFrame(
                currentFrame: 88,
                segmentStartFrame: 30,
                segmentEndFrame: 90,
                minimumSideFrames: 3
            ) == nil
        )
    }

    @Test func playheadSliceDragOffsetIsClampedToSegmentCenter() {
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: -8, maxOffsetY: 40) == -8)
        #expect(
            SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: -130, maxOffsetY: 40)
                == -SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
        )
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 24, maxOffsetY: 40) == 24)
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 80, maxOffsetY: 40) == 40)
    }

    @Test func playheadSliceCatchesAtSplitDetentBeforeDelete() {
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        // Downward drag into the detent band holds at the split point (~50%)...
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: split + 4, maxOffsetY: 200) == split)
        // ...until it is pushed clearly past the detent toward delete.
        #expect(
            SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: split + band + 6, maxOffsetY: 200)
                == split + band + 6
        )
        // Upward (clip) drag mirrors the same catch at the split point.
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: -(split + 4), maxOffsetY: 200) == -split)
        // Below the split threshold there is no catch — the handle follows the finger.
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: split - 5, maxOffsetY: 200) == split - 5)
    }

    @Test func deleteSliceCommitDetectsUpwardDrag() {
        #expect(SubtitleSegmentSliceGesture.isCommittedPlayheadDeleteSlice(translation: CGSize(width: 0, height: -35)))
        #expect(!SubtitleSegmentSliceGesture.isCommittedPlayheadDeleteSlice(translation: CGSize(width: 10, height: -20)))
    }

    @Test func playheadSliceCommitCanStartFromOvalHandleCenter() {
        #expect(
            SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: CGSize(width: 0, height: 42),
                startY: 52,
                currentY: 94,
                segmentTopY: 86
            )
        )
    }

    @Test func trackpadActionSeparatesSplitAndDeleteThresholdsByDirection() {
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -33) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -34) == .clipSplit)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -55) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -114) == .clipBoundaryDelete)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 33) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 34) == .subtitleSplit)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 55) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 114) == .subtitleDelete)
    }

    @Test func detentedActionOffsetHoldsAtSplitThenReleasesToDelete() {
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        // Within the band the action offset holds at the split — the committed
        // action stays split, not delete, even as the raw drag keeps growing.
        #expect(SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: split + 4) == split)
        #expect(SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: split + band - 1) == split)
        #expect(SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: -(split + 4)) == -split)
        // A pull well past the band reaches the delete threshold.
        #expect(
            SubtitleSegmentSliceGesture.trackpadAction(
                offsetY: SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: 120)
            ) == .subtitleDelete
        )
        // A pull that only reaches the split plateau commits split, never delete.
        #expect(
            SubtitleSegmentSliceGesture.trackpadAction(
                offsetY: SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: split + 10)
            ) == .subtitleSplit
        )
    }

    // Owner queue (b) 2026-07-11: the playhead-HANDLE downward drag must catch
    // at the 50% midpoint of the subtitle band like the two-finger detent.
    // Geometry mirrors the guideResolution tests: resting 100, clip band
    // 20...80, subtitle band 120...180 → subtitle catch at 50pt of travel,
    // delete edge at 80pt; clip catch at -50, delete edge at -80.
    @Test func handleDragDetentCatchesAtSubtitleBandMidpoint() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        // Before the midpoint the knob follows the finger.
        let approaching = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 40,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(approaching.detentedOffsetY == 40)
        #expect(approaching.travelPastMidpoint == -10)
        // At and past the midpoint the magnet holds for the whole detent band.
        let caught = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(caught.detentedOffsetY == 50)
        #expect(caught.travelPastMidpoint == 0)
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band - 1,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(held.detentedOffsetY == 50)
        #expect(held.travelPastMidpoint == band - 1)
    }

    @Test func handleDragDetentJumpsToDeleteEdgePastTheMagnetWindow() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let released = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(released.travelPastMidpoint == band)
        // The released offset reaches (or passes) the delete edge (80pt), so
        // the guide resolves subtitleDelete — "one more push deletes".
        #expect(released.detentedOffsetY >= 80)
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: released.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ).action == .subtitleDelete
        )
        // A tall band still jumps to the delete edge even when the finger has
        // not travelled that far yet: midpoint 260 → catch at 160, edge at 300.
        let tallBand = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 160 + band,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 400
        )
        #expect(tallBand.detentedOffsetY == 300)
    }

    @Test func handleDragDetentHoldResolvesSplitNotDelete() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band - 1,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: held.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleSplit, centerY: 150)
        )
    }

    @Test func handleDragDetentMirrorsUpwardIntoClipBand() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let approaching = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: -49,
            restingY: 100,
            bandTopY: 20,
            bandBottomY: 80
        )
        #expect(approaching.detentedOffsetY == -49)
        #expect(approaching.travelPastMidpoint == -1)
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: -55,
            restingY: 100,
            bandTopY: 20,
            bandBottomY: 80
        )
        #expect(held.detentedOffsetY == -50)
        #expect(held.travelPastMidpoint == 5)
        let released = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: -(50 + band),
            restingY: 100,
            bandTopY: 20,
            bandBottomY: 80
        )
        #expect(released.detentedOffsetY <= -80)
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: released.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ).action == .clipBoundaryDelete
        )
    }

    @Test func handleDragDetentPassesThroughDegenerateGeometry() {
        // Resting point already below the band midpoint: no usable catch.
        let inverted = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 30,
            restingY: 160,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(inverted.detentedOffsetY == 30)
        #expect(inverted.travelPastMidpoint == nil)
        // Zero offset passes through untouched.
        let idle = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 0,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(idle.detentedOffsetY == 0)
        #expect(idle.travelPastMidpoint == nil)
    }

    @Test func guideResolutionUsesFirstEightyPercentForSplitAndEdgeOnlyForDelete() {
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -25,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .clipSplit, centerY: 75)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -60,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .clipSplit, centerY: 40)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -70,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: nil, centerY: 30)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -90,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .clipBoundaryDelete, centerY: 20)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 25,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleSplit, centerY: 125)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 60,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleSplit, centerY: 160)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 70,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: nil, centerY: 170)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 90,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleDelete, centerY: 180)
        )
    }
}
