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
