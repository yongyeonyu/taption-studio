import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SubtitleSegmentDragPreviewPolicyTests {
    @Test func bodyMovePreviewKeepsDraggedSegmentInOriginalParentRange() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")

        let previewRanges = SubtitleSegmentDragPreviewPolicy.parentFrameRangesForBodyMovePreview(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 75,
            fps: 30,
            totalFrames: 180
        )

        #expect(previewRanges[current.id]?.startFrame == 60)
        #expect(previewRanges[current.id]?.endFrame == 90)
        #expect(previewRanges[next.id]?.startFrame == 105)
        #expect(previewRanges[next.id]?.endFrame == 120)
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
}
