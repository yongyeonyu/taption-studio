import CoreGraphics
import Foundation
import Testing
@testable import Taption

extension SubtitleTimelineRowsTests {
    @Test func startArrowTrimsPreviousSegmentInsteadOfOverlapping() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 4.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 30,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowTrimsNextSegmentInsteadOfOverlapping() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 4.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 90,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 90)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 90)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowOverwriteDeletesFullyCoveredPreviousSegmentLikeDesktop() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.5, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.5, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 0,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge
        )

        #expect(adjustedRows.map(\.id) == [current.id])
        #expect(adjustedRows.map(\.index) == [1])
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRows[0], fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRows[0], fps: 30).upperBound == 75)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowOverwriteDeletesFullyCoveredNextSegmentLikeDesktop() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.5, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 75,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge
        )

        #expect(adjustedRows.map(\.id) == [current.id])
        #expect(adjustedRows.map(\.index) == [1])
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRows[0], fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRows[0], fps: 30).upperBound == 75)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowOverwriteTrimsPartiallyCoveredPreviousSegmentLikeDesktop() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 15,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 15)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 15)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowGapClosingMovesCurrentSegmentWithoutTrimmingPreviousSubtitle() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 31,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowGapClosingWithSingleFrameGapCurrentSegmentWithoutTrimmingPreviousSubtitle() {
        let frame = 1.0 / 30.0
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0 + frame, end: 2.0 + frame, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 30,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowGapClosingWithTwoFrameGapCurrentSegmentWithoutTrimmingPreviousSubtitle() {
        let frame = 1.0 / 30.0
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0 + (frame * 2), end: 2.0 + (frame * 2), text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 30,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func singleEdgeMoveGapClosingAttachesToPreviousBoundaryWhenMagnetSnappingIsDisabled() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 30,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove,
            enableMagnetSnapping: false
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(adjustedCurrent != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
    }

    @Test func endArrowGapClosingAttachesWithinFiveFramesWhenMagnetSnappingIsEnabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 55,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove,
            enableMagnetSnapping: true
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(adjustedCurrent != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
    }

    @Test func startBoundaryExactGapCloseAttachesToPreviousBoundaryWhenMagnetSnappingIsDisabled() {
        let frame = 1.0 / 30.0
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0 + (frame * 2), end: 2.0 + (frame * 2), text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 30,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(adjustedPrevious != nil)
        #expect(adjustedCurrent != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endBoundaryExactGapCloseAttachesToNextBoundaryWhenMagnetSnappingIsDisabled() {
        let frame = 1.0 / 30.0
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0 + (frame * 2), end: 2.0 + (frame * 2), text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 32,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(adjustedCurrent != nil)
        #expect(adjustedNext != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 32)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 32)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func pairedBoundaryPushesNeighborWhenOneFrameWouldBeLost() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 0,
            fps: 30,
            totalFrames: 180,
            behavior: .pairedBoundary
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 3)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 3)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func attachedEndArrowPushesNextSegmentInsteadOfOverwriting() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 45,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(adjustedRows.map(\.id) == [current.id, next.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 45)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 45)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).upperBound == 60)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func attachedStartArrowPushesPreviousSegmentInsteadOfOverwriting() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 15,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(adjustedRows.map(\.id) == [previous.id, current.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 15)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 15)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowGapClosingMovesCurrentSegmentWithoutTrimmingNextSubtitle() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 59,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 60)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).upperBound == 90)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowSingleFrameGapReordersWhenCursorReachesNextSubtitleStart() {
        let frame = 1.0 / 30.0
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0 + frame, end: 2.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 31,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 29)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 59)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).upperBound == 29)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowTwoFrameGapReordersWhenCursorReachesNextSubtitleStart() {
        let frame = 1.0 / 30.0
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0 + (frame * 2), end: 2.0 + frame, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 32,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 29)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 59)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).upperBound == 29)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowResizesWhenEndBoundaryIsAttached() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .start,
            targetFrame: 31,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)
        let adjustedNextRange = FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30)

        #expect(adjustedCurrentRange.upperBound == 90) // keep attached end fixed
        #expect(adjustedCurrentRange.lowerBound < 60) // resize length instead of moving block
        #expect(adjustedNextRange.lowerBound == 90)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowResizesWhenStartBoundaryIsAttached() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 89,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedPreviousRange = FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30)
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)

        #expect(adjustedPreviousRange.upperBound == 30)
        #expect(adjustedCurrentRange.lowerBound == 30) // keep attached start fixed
        #expect(adjustedCurrentRange.upperBound > 60) // resize length instead of moving block
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func singleEdgeMoveStartDetachesAttachedEndAndKeepsDuration() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .start,
            targetFrame: 45,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)
        let adjustedNextRange = FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30)

        #expect(adjustedCurrentRange.lowerBound == 45)
        #expect(adjustedCurrentRange.upperBound == 75)
        #expect(adjustedNextRange.lowerBound == 90)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func singleEdgeMoveEndDetachesAttachedStartAndKeepsDuration() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 75,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedPreviousRange = FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30)
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)

        #expect(adjustedPreviousRange.upperBound == 30)
        #expect(adjustedCurrentRange.lowerBound == 45)
        #expect(adjustedCurrentRange.upperBound == 75)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func singleEdgeMoveStartReordersBothAttachedSubtitleNeighborsAndKeepsDuration() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .start,
            targetFrame: 105,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)
        let adjustedPreviousRange = FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30)
        let adjustedNextRange = FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30)

        #expect(adjustedPreviousRange.upperBound == 30)
        #expect(adjustedNextRange.lowerBound == 30)
        #expect(adjustedNextRange.upperBound == 60)
        #expect(adjustedCurrentRange.lowerBound == 60)
        #expect(adjustedCurrentRange.upperBound == 90)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func startArrowClosesGapByMovingCurrentSegmentWhenEndBoundaryIsDetached() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 31,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 30)
        #expect(adjustedCurrentRange.lowerBound == 30)
        #expect(adjustedCurrentRange.upperBound == 60) // keep end fixed and stretch toward previous -> shift instead of stretch
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endArrowClosesGapByMovingCurrentSegmentWhenStartBoundaryIsDetached() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 59,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }
        let adjustedCurrentRange = FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30)

        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 60)
        #expect(adjustedCurrentRange.lowerBound == 30) // keep start fixed and stretch toward next -> shift instead of stretch
        #expect(adjustedCurrentRange.upperBound == 60)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func attachedEndArrowPullsAwayAndCreatesSilenceDisplayGap() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 15,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge
        )
        let displayRows = SubtitleTimelineRows.rows(
            for: adjustedRows,
            duration: 3.0,
            fps: 30,
            includeLeading: true,
            includeTrailing: false
        )
        let gap = displayRows.first { $0.isGap }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedRows[0], fps: 30).upperBound == 15)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRows[1], fps: 30).lowerBound == 30)
        #expect(gap != nil)
        #expect(gap.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound } == 15)
        #expect(gap.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 30)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func segmentBodyMoveKeepsDurationAndSnapsToNeighborEdge() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.movedRows(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 31,
            fps: 30,
            totalFrames: 180
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func segmentBodyMoveReordersWhenTargetReachesPreviousSubtitleBand() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.movedRows(
            from: [previous, current],
            segmentID: current.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 180
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 90)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 30)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func segmentBodyMoveWorksWhenSubtitleExtendsPastVideoDuration() {
        let current = SubtitleSegment(index: 1, start: 4.0, end: 5.0, text: "Past video")

        let adjustedRows = SubtitleBoundaryAdjustment.movedRows(
            from: [current],
            segmentID: current.id,
            targetStartFrame: 90,
            fps: 30,
            totalFrames: 90
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(adjustedCurrent != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 90)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 120)
    }

    @Test func pushLeftCanCompressGapRowsToZeroFrames() {
        let gap = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "", isGap: true)
        var ranges = [
            gap.id: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        ]

        SubtitleBoundaryAdjustment.pushLeft(
            ranges: &ranges,
            rows: [gap],
            from: 0,
            boundaryFrame: 20,
            minimumFrames: 3
        )

        #expect(ranges[gap.id]?.startFrame == 20)
        #expect(ranges[gap.id]?.endFrame == 20)
    }

    @Test func pushRightCanCompressGapRowsToZeroFrames() {
        let gap = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "", isGap: true)
        var ranges = [
            gap.id: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        ]

        SubtitleBoundaryAdjustment.pushRight(
            ranges: &ranges,
            rows: [gap],
            from: 0,
            boundaryFrame: 70,
            minimumFrames: 3
        )

        #expect(ranges[gap.id]?.startFrame == 70)
        #expect(ranges[gap.id]?.endFrame == 70)
    }

    @Test func selectionMovePreservesDurationsWhileReflowingNeighbors() {
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 120
        )

        let adjustedRows = SubtitleBoundaryAdjustment.movedSelectionRows(
            from: [previous, current],
            selection: selection,
            targetStartFrame: 40,
            fps: 30,
            totalFrames: 180
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 10)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 70)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func multiSelectionMoveKeepsInternalSpacingAndShiftsFollowingRows() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let selectedLeft = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Selected Left")
        let selectedRight = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Selected Right")
        let tail = SubtitleSegment(index: 4, start: 5.0, end: 6.0, text: "Tail")
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: selectedLeft.id,
            selectedSegmentIDs: [selectedLeft.id, selectedRight.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 60,
            endFrame: 150
        )

        let adjustedRows = SubtitleBoundaryAdjustment.movedSelectionRows(
            from: [first, selectedLeft, selectedRight, tail],
            selection: selection,
            targetStartFrame: 90,
            fps: 30,
            totalFrames: 240
        )
        let adjustedLeft = adjustedRows.first { $0.id == selectedLeft.id }
        let adjustedRight = adjustedRows.first { $0.id == selectedRight.id }
        let adjustedTail = adjustedRows.first { $0.id == tail.id }

        #expect(FrameClockSync.segmentFrameRange(for: adjustedLeft!, fps: 30).lowerBound == 90)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedLeft!, fps: 30).upperBound == 120)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRight!, fps: 30).lowerBound == 150)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRight!, fps: 30).upperBound == 180)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedTail!, fps: 30).lowerBound == 180)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedTail!, fps: 30).upperBound == 210)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func singleEdgeMoveStartReordersAheadOfPreviousWhenTouchingItsBand() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous") // [0, 30]
        let current = SubtitleSegment(index: 2, start: 50.0 / 30.0, end: 55.0 / 30.0, text: "Current") // [50, 55]

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 25,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(adjustedPrevious != nil)
        #expect(adjustedCurrent != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 5)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 35)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 5)
    }

    @Test func singleEdgeMoveEndReordersAfterNextWhenTouchingItsBand() {
        let current = SubtitleSegment(index: 1, start: 10.0 / 30.0, end: 15.0 / 30.0, text: "Current") // [10, 15]
        let next = SubtitleSegment(index: 2, start: 30.0 / 30.0, end: 60.0 / 30.0, text: "Next") // [30, 60]

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 35,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }

        #expect(adjustedCurrent != nil)
        #expect(adjustedNext != nil)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 45)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 10)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).upperBound == 40)
    }
}
