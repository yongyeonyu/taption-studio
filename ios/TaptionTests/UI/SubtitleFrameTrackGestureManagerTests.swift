import CoreGraphics
import Testing
@testable import Taption

@MainActor
struct SubtitleFrameTrackGestureManagerTests {
    @Test func finishBoundaryDragPrefersRawSingleGapCloseOverSmoothedOverwriteProposal() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 60,
            candidateTargetFrame: 61,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 60)
        #expect(
            SubtitleSegmentMergeProposal.resolveForDrag(
                from: timelineRows,
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: finalTargetFrame,
                fps: 30,
                totalFrames: 90,
                enableMagnetSnapping: false,
                magnetSnappingStrengthStep: 0
            ) == nil
        )
    }

    @Test func finishBoundaryDragDoesNotForceSingleGapAttachmentWhenMagnetSnappingIsDisabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 66,
            candidateTargetFrame: 67,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 67)
    }

    @Test func finishBoundaryDragKeepsSingleGapAttachmentWhenMagnetSnappingIsEnabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 66,
            candidateTargetFrame: 67,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: true,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 60)
        #expect(
            SubtitleSegmentMergeProposal.resolveForDrag(
                from: timelineRows,
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: finalTargetFrame,
                fps: 30,
                totalFrames: 90,
                enableMagnetSnapping: false,
                magnetSnappingStrengthStep: 0
            ) == nil
        )
    }

    @Test func finishBoundaryDragDoesNotSnapOneFrameOvershootWhenMagnetSnappingIsDisabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 61,
            candidateTargetFrame: 62,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 62)
    }

    @Test func finishBoundaryDragDoesNotAttachPartialNextOverlapWhenMagnetSnappingIsDisabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 75,
            candidateTargetFrame: 76,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 76)
    }

    @Test func finishBoundaryDragDoesNotAttachPartialPreviousOverlapWhenMagnetSnappingIsDisabled() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [previous, current],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            rawTargetFrame: 15,
            candidateTargetFrame: 14,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 14)
    }

    @Test func segmentMoveUsesInsertionCursorAndAttachesToPreviousBoundary() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: current.id, subtitles: [previous, current], videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: current.id,
            targetStartFrame: 30,
            subtitles: [previous, current],
            videoState: videoState,
            totalFrames: 90,
            enableMagnetSnapping: false
        )

        #expect(previewStart == 60)
        #expect(manager.segmentMoveInsertionCursorFrame == 30)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 30)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 60)

        manager.cancelSegmentMove()

        #expect(manager.segmentMoveInsertionCursorFrame == nil)
        #expect(manager.segmentMoveInsertionCursorRange == nil)
    }

    @Test func segmentMoveUsesTrailingInsertionCursorWhenDraggingRight() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: current.id, subtitles: [current], videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: current.id,
            targetStartFrame: 60,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(previewStart == 60)
        #expect(manager.segmentMoveInsertionCursorFrame == 90)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
    }

    @Test func boundaryMoveUsesTrailingInsertionCursorWhenEndHandleDragsRight() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 90,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 90)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
    }
}
