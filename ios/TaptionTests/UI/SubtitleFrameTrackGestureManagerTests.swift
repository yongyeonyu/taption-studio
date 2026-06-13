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

    @Test func finishBoundaryDragKeepsSingleGapAttachmentUntilNextSubtitleIsFullyCovered() {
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

    @Test func finishBoundaryDragSnapsOneFrameOvershootAcrossSingleGapWithoutPopup() {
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

    @Test func finishBoundaryDragKeepsSingleGapAttachmentWhileOnlyPartiallyOverlappingNextSubtitle() {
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

        #expect(finalTargetFrame == 60)
    }

    @Test func finishBoundaryDragKeepsSingleGapAttachmentWhileOnlyPartiallyOverlappingPreviousSubtitle() {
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

        #expect(finalTargetFrame == 30)
    }
}
