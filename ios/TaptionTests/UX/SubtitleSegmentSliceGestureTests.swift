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
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 24, maxOffsetY: 40) == 24)
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 80, maxOffsetY: 40) == 40)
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
}
