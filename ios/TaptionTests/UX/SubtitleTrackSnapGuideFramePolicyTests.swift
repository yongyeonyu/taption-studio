import Testing
@testable import Taption

struct SubtitleTrackSnapGuideFramePolicyTests {
    @Test func singleSegmentMoveUsesPreviewStartFrameWhenMovingLeft() {
        let segmentID = UUID()
        let frame = SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
            isGapCandidateInSegmentMove: false,
            isSingleSegmentMoveActive: true,
            snapFeedback: SubtitleBoundarySnapFeedback(
                segmentID: segmentID,
                edge: .end,
                behavior: .pairedBoundary,
                snapFrame: 30,
                candidateKind: "subtitle"
            ),
            activeBoundaryDragFrame: nil,
            sourceFrameRanges: [
                segmentID: SubtitleBoundaryFrameRange(startFrame: 90, endFrame: 120)
            ],
            previewFrameRanges: [
                segmentID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30)
            ]
        )

        #expect(frame == 0)
    }

    @Test func singleSegmentMoveUsesPreviewEndFrameWhenMovingRight() {
        let segmentID = UUID()
        let frame = SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
            isGapCandidateInSegmentMove: false,
            isSingleSegmentMoveActive: true,
            snapFeedback: SubtitleBoundarySnapFeedback(
                segmentID: segmentID,
                edge: .start,
                behavior: .pairedBoundary,
                snapFrame: 60,
                candidateKind: "subtitle"
            ),
            activeBoundaryDragFrame: nil,
            sourceFrameRanges: [
                segmentID: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
            ],
            previewFrameRanges: [
                segmentID: SubtitleBoundaryFrameRange(startFrame: 60, endFrame: 90)
            ]
        )

        #expect(frame == 90)
    }

    @Test func boundaryWholeMoveGuideIgnoresJumpingInsertionCursorWhenPreviewBoundaryIsStable() {
        let segmentID = UUID()
        let frame = SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
            isGapCandidateInSegmentMove: false,
            isSingleSegmentMoveActive: true,
            snapFeedback: SubtitleBoundarySnapFeedback(
                segmentID: segmentID,
                edge: .end,
                behavior: .singleEdgeMove,
                snapFrame: 334,
                candidateKind: "subtitle"
            ),
            activeBoundaryDragFrame: 334,
            sourceFrameRanges: [
                segmentID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 141)
            ],
            previewFrameRanges: [
                segmentID: SubtitleBoundaryFrameRange(startFrame: 85, endFrame: 226)
            ]
        )

        #expect(frame == 226)
    }

    @Test func gapSuppressionStillHidesSingleSegmentMoveGuide() {
        let segmentID = UUID()
        let frame = SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
            isGapCandidateInSegmentMove: true,
            isSingleSegmentMoveActive: true,
            snapFeedback: SubtitleBoundarySnapFeedback(
                segmentID: segmentID,
                edge: .start,
                behavior: .pairedBoundary,
                snapFrame: 60,
                candidateKind: "gap"
            ),
            activeBoundaryDragFrame: nil,
            sourceFrameRanges: [:],
            previewFrameRanges: nil
        )

        #expect(frame == nil)
    }

    @Test func boundaryModeFallsBackToSnapFeedbackThenActiveDragFrame() {
        let segmentID = UUID()
        let snapFrame = SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
            isGapCandidateInSegmentMove: false,
            isSingleSegmentMoveActive: false,
            snapFeedback: SubtitleBoundarySnapFeedback(
                segmentID: segmentID,
                edge: .end,
                behavior: .singleEdge,
                snapFrame: 42,
                candidateKind: "subtitle"
            ),
            activeBoundaryDragFrame: 17,
            sourceFrameRanges: [:],
            previewFrameRanges: nil
        )
        let dragFrame = SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
            isGapCandidateInSegmentMove: false,
            isSingleSegmentMoveActive: false,
            snapFeedback: nil,
            activeBoundaryDragFrame: 17,
            sourceFrameRanges: [:],
            previewFrameRanges: nil
        )

        #expect(snapFrame == 42)
        #expect(dragFrame == 17)
    }

    @Test func singleSegmentMoveRendersInsertionCursorGuide() {
        let frame = SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame(
            isGapCandidateInSegmentMove: false,
            enableMagnetSnapping: true,
            insertionCursorFrame: 45
        )

        #expect(frame == 45)
    }

    @Test func singleSegmentMoveGuideUsesAdjacentSubtitleInsertionCursor() {
        let frame = SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame(
            isGapCandidateInSegmentMove: false,
            enableMagnetSnapping: true,
            insertionCursorFrame: 430
        )

        #expect(frame == 430)
    }

    @Test func singleSegmentMoveGuideStaysHiddenWhenMagnetSnappingIsOff() {
        let frame = SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame(
            isGapCandidateInSegmentMove: false,
            enableMagnetSnapping: false,
            insertionCursorFrame: 430
        )

        #expect(frame == nil)
    }

    @Test func singleSegmentMoveGuideStillHidesSuppressedGapCandidate() {
        let frame = SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame(
            isGapCandidateInSegmentMove: true,
            enableMagnetSnapping: true,
            insertionCursorFrame: 430
        )

        #expect(frame == nil)
    }
}
