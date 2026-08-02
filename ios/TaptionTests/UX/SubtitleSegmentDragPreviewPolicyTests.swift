import Foundation
import Testing
@testable import Taption

struct SubtitleSegmentDragPreviewPolicyTests {
    @Test func bodyMovePreviewReordersNeighborBeforeCommit() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")

        let previewRanges = SubtitleSegmentDragPreviewPolicy.parentFrameRangesForBodyMovePreview(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 95,
            fps: 30,
            totalFrames: 180
        )

        #expect(previewRanges[current.id]?.startFrame == 60)
        #expect(previewRanges[current.id]?.endFrame == 90)
        #expect(previewRanges[next.id]?.startFrame == 30)
        #expect(previewRanges[next.id]?.endFrame == 60)
    }

    @Test func visualOffsetUsesIntegerFrameDeltaAndContentWidth() {
        let offset = SubtitleSegmentDragPreviewPolicy.visualOffsetX(
            originalStartFrame: 60,
            targetStartFrame: 90,
            totalFrames: 180,
            contentWidth: 900
        )

        #expect(offset == 150)
    }

    @Test func wholeSegmentMoveTracksTheFingerAtEveryZoomWidth() {
        let originalStartFrame = 12_000
        let totalFrames = 36_000
        let translationX: CGFloat = 47.3

        for contentWidth: CGFloat in [360, 1_080, 3_600, 36_000] {
            let targetFrame = SubtitleSegmentDragPreviewPolicy
                .wholeSegmentMoveTargetStartFrame(
                    originalStartFrame: originalStartFrame,
                    translationX: translationX,
                    totalFrames: totalFrames,
                    contentWidth: contentWidth
                )
            let visualOffset = SubtitleSegmentDragPreviewPolicy.visualOffsetX(
                originalStartFrame: originalStartFrame,
                targetStartFrame: targetFrame,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            )
            let halfFrameInPoints = contentWidth / CGFloat(totalFrames) / 2

            #expect(
                abs(visualOffset - translationX)
                    <= halfFrameInPoints + 0.001
            )
        }
    }

    @Test func targetStartFrameUsesTimelineContentLocationAndTouchOffset() {
        let frame = SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: 462,
            touchOffsetX: 62,
            durationFrames: 30,
            totalFrames: 180,
            contentWidth: 900
        )

        #expect(frame == 80)
    }

    @Test func targetStartFrameClampsToKeepSegmentInsideTimeline() {
        let frame = SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: 1_200,
            touchOffsetX: 10,
            durationFrames: 30,
            totalFrames: 180,
            contentWidth: 900
        )

        #expect(frame == 150)
    }

    @Test func wholeSegmentMoveTargetUsesDragTranslationWithoutDurationClamp() {
        let shortFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            contentLocationX: 360,
            touchOffsetX: 30,
            originalContentStartX: 180,
            durationFrames: 30,
            totalFrames: 300,
            contentWidth: 900
        )
        let longFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            contentLocationX: 360,
            touchOffsetX: 30,
            originalContentStartX: 180,
            durationFrames: 240,
            totalFrames: 300,
            contentWidth: 900
        )
        let directFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            originalStartFrame: 60,
            translationX: 150,
            totalFrames: 300,
            contentWidth: 900
        )

        #expect(shortFrame == longFrame)
        #expect(longFrame == directFrame)
        #expect(longFrame == 110)
    }

    @Test func wholeSegmentMoveCursorUsesDirectionalSegmentEdge() {
        let leftCursor = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: 60,
            durationFrames: 30,
            targetStartFrame: 40,
            totalFrames: 180
        )
        let rightCursor = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: 60,
            durationFrames: 30,
            targetStartFrame: 80,
            totalFrames: 180
        )
        let restingCursor = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: 60,
            durationFrames: 30,
            targetStartFrame: 60,
            totalFrames: 180
        )

        #expect(leftCursor == 40)
        #expect(rightCursor == 110)
        #expect(restingCursor == 60)
    }

    @Test func constrainedMoveCursorStaysOnSegmentBoundaries() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let moving = SubtitleSegment(index: 2, start: 2.0, end: 4.0, text: "Moving")
        let trailing = SubtitleSegment(index: 3, start: 6.0, end: 8.0, text: "Trailing")

        let insertionCursor = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: 60,
            durationFrames: 60,
            targetStartFrame: 110,
            totalFrames: 180
        )
        let constrainedCursor = SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
            cursorFrame: insertionCursor,
            direction: .right,
            source: [first, moving, trailing],
            fps: 30.0,
            totalFrames: 180,
            excluding: [moving.id]
        )

        #expect(constrainedCursor == 180)

        let leftInsertionCursor = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: 60,
            durationFrames: 60,
            targetStartFrame: 40,
            totalFrames: 180
        )
        let constrainedLeftCursor = SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
            cursorFrame: leftInsertionCursor,
            direction: .left,
            source: [first, moving, trailing],
            fps: 30.0,
            totalFrames: 180,
            excluding: [moving.id]
        )

        #expect(constrainedLeftCursor == 30)
    }

    @Test func constrainedMoveCursorUsesNearestBoundaryWhenDraggingLeft() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let moving = SubtitleSegment(index: 4, start: 3.0, end: 4.0, text: "Moving")

        let constrainedCursor = SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
            cursorFrame: 59,
            direction: .left,
            source: [first, second, third, moving],
            fps: 30.0,
            totalFrames: 180,
            excluding: [moving.id]
        )

        #expect(constrainedCursor == 60)
    }

    @Test func insertionCursorRangeMatchesSubtitleDuration() {
        let rangeLeft = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorRange(
            cursorFrame: 40,
            direction: .left,
            durationFrames: 30,
            totalFrames: 180
        )
        let rangeRight = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorRange(
            cursorFrame: 110,
            direction: .right,
            durationFrames: 30,
            totalFrames: 180
        )
        let rangeNone = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorRange(
            cursorFrame: 60,
            direction: .none,
            durationFrames: 30,
            totalFrames: 180
        )

        #expect(rangeLeft.startFrame == 40)
        #expect(rangeLeft.endFrame == 70)
        #expect(rangeRight.startFrame == 80)
        #expect(rangeRight.endFrame == 110)
        #expect(rangeNone.startFrame == 60)
        #expect(rangeNone.endFrame == 90)
    }
}
