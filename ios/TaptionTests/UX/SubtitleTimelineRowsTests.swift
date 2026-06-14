import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct SubtitleTimelineRowsTests {
    @Test func insertsFrameBasedSilenceRowsBetweenSubtitles() {
        let rows = SubtitleTimelineRows.rows(
            for: [
                SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "One"),
                SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Two")
            ],
            duration: 6.0,
            fps: 30,
            includeLeading: true,
            includeTrailing: false
        )

        #expect(rows.count == 4)
        #expect(rows[0].isGap)
        #expect(rows[0].start == 0)
        #expect(rows[0].end == 1)
        #expect(rows[2].isGap)
        #expect(rows[2].start == 2)
        #expect(rows[2].end == 4)
        #expect(rows.filter { !$0.isGap }.map(\.index) == [1, 2])
        #expect(rows.filter(\.isGap).count == 2)
    }

    @Test func timelineRowsCanIncludeTrailingSilence() {
        let rows = SubtitleTimelineRows.rows(
            for: [
                SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "One")
            ],
            duration: 3.0,
            fps: 30,
            includeLeading: true,
            includeTrailing: true
        )

        #expect(rows.count == 3)
        #expect(rows.last?.isGap == true)
        #expect(rows.last?.start == 2)
        #expect(rows.last?.end == 3)
    }

    @Test func renumberSortsRowsWithoutDroppingSilence() {
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 99)
        let rows = SubtitleTimelineRows.renumber([
            SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Later"),
            gap
        ])

        #expect(rows.map(\.index) == [1, 2])
        #expect(rows[0].isGap)
        #expect(rows[1].text == "Later")
    }

    @Test func overlappingSegmentIDsMarksEveryRealSubtitleInConflict() {
        let long = SubtitleSegment(index: 1, start: 1.0, end: 10.0, text: "Long")
        let nested = SubtitleSegment(index: 2, start: 2.0, end: 5.0, text: "Nested")
        let adjacent = SubtitleSegment(index: 3, start: 10.0, end: 12.0, text: "Adjacent")
        let gap = SubtitleSegment(index: 4, start: 2.5, end: 3.0, text: "", isGap: true)

        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: [
            adjacent,
            nested,
            gap,
            long
        ])

        #expect(overlapping == Set([long.id, nested.id]))
        #expect(!overlapping.contains(adjacent.id))
        #expect(!overlapping.contains(gap.id))
    }

    @Test func overlappingSegmentIDsKeepsCoveredRowsCleanForSameStartLongError() {
        let shortError = SubtitleSegment(index: 1, start: 73.0, end: 75.0, text: "Ah")
        let longError = SubtitleSegment(index: 2, start: 73.0, end: 104.0, text: "Menu")
        let coveredClean = SubtitleSegment(index: 3, start: 75.0, end: 77.0, text: "Put it in the kickboard")
        let laterClean = SubtitleSegment(index: 4, start: 77.0, end: 79.0, text: "This is 100 won")

        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(
            for: [coveredClean, longError, laterClean, shortError],
            fps: 30
        )

        #expect(overlapping == Set([shortError.id, longError.id]))
        #expect(!overlapping.contains(coveredClean.id))
        #expect(!overlapping.contains(laterClean.id))
    }

    @Test func overlappingSegmentIDsStillFlagsRowsInsideSameStartShortError() {
        let shortError = SubtitleSegment(index: 1, start: 73.0, end: 75.0, text: "Ah")
        let longError = SubtitleSegment(index: 2, start: 73.0, end: 104.0, text: "Menu")
        let insideShortError = SubtitleSegment(index: 3, start: 74.0, end: 76.0, text: "Still overlapping")

        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(
            for: [insideShortError, longError, shortError],
            fps: 30
        )

        #expect(overlapping == Set([shortError.id, longError.id, insideShortError.id]))
    }

    @Test func overlappingSegmentIDsDoesNotFlagFrameAdjacentRows() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")

        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: [first, second])

        #expect(overlapping.isEmpty)
    }

    @Test func quantizationOverlapCorrectionTrimsSubFrameBoundaryOverlap() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.02, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")

        let corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(for: [first, second], fps: 30)
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: [first, second], fps: 30)

        #expect(corrected[0].id == first.id)
        #expect(corrected[0].end == 1.0)
        #expect(corrected[1] == second)
        #expect(overlapping.isEmpty)
    }

    @Test func quantizationOverlapCorrectionKeepsRealOverlapsRed() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.05, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")

        let corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(for: [first, second], fps: 30)
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: corrected, fps: 30)

        #expect(corrected[0] == first)
        #expect(overlapping == Set([first.id, second.id]))
    }

    @Test func quantizationOverlapCorrectionKeepsFrameAlignedOneFrameOverlapRed() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: FrameClockSync.time(for: 31, fps: 30), text: "First")
        let second = SubtitleSegment(index: 2, start: FrameClockSync.time(for: 30, fps: 30), end: 2.0, text: "Second")

        let corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(for: [first, second], fps: 30)
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: corrected, fps: 30)

        #expect(corrected[0] == first)
        #expect(overlapping == Set([first.id, second.id]))
    }

    @Test func subtitleSplitPreviewCutsSegmentBeforePopupCommit() {
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 3.0, text: "Hello there world")
        let previewRightID = UUID()
        let rows = SubtitleSegmentSplitPreview.rows(
            from: [segment],
            preview: SubtitleSegmentSplitPreview(
                segmentID: segment.id,
                previewRightSegmentID: previewRightID,
                splitFrame: 60,
                leftText: "Hello there",
                rightText: "world"
            ),
            fps: 30
        )

        #expect(rows.count == 2)
        #expect(rows.map(\.id) == [segment.id, previewRightID])
        #expect(rows.map(\.index) == [1, 2])
        #expect(FrameClockSync.segmentFrameRange(for: rows[0], fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: rows[0], fps: 30).upperBound == 60)
        #expect(FrameClockSync.segmentFrameRange(for: rows[1], fps: 30).lowerBound == 60)
        #expect(FrameClockSync.segmentFrameRange(for: rows[1], fps: 30).upperBound == 90)
        #expect(rows[0].text == "Hello there")
        #expect(rows[1].text == "world")
    }

    @Test func subtitleMergeProposalMatchesDesktopLeftArrowCoveringPreviousSegment() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 0,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal?.target == .previous)
        #expect(proposal?.mergeSegmentIDs.left == previous.id)
        #expect(proposal?.mergeSegmentIDs.right == current.id)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == previous.id)
        #expect(proposal?.coveredSegmentIDs == [previous.id])
        #expect(proposal?.selectedSegmentIDs == [previous.id, current.id])
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 60)
    }

    @Test func subtitleMergeProposalMatchesDesktopRightArrowCoveringNextSegment() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 60,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal?.target == .next)
        #expect(proposal?.mergeSegmentIDs.left == current.id)
        #expect(proposal?.mergeSegmentIDs.right == next.id)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == next.id)
        #expect(proposal?.coveredSegmentIDs == [next.id])
        #expect(proposal?.selectedSegmentIDs == [current.id, next.id])
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 60)
    }

    @Test func subtitleMergeProposalCanGrowAcrossMultipleCoveredPreviousSegments() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [first, second, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 0,
            fps: 30,
            totalFrames: 150
        )

        #expect(proposal?.target == .previous)
        #expect(proposal?.coveredSegmentIDs == [first.id, second.id])
        #expect(proposal?.selectedSegmentIDs == [first.id, second.id, current.id])
        #expect(proposal?.mergeSegmentIDs.left == first.id)
        #expect(proposal?.mergeSegmentIDs.right == current.id)
        #expect(proposal?.previewSubtitles.count == 1)
        #expect(proposal?.previewSubtitles.first?.id == current.id)
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 120)
    }

    @Test func subtitleMergeProposalBecomesMergeOnlyForBlankManualAddRow() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let blankAddRow = SubtitleSegment(
            index: 2,
            start: 1.5,
            end: 2.0,
            text: "",
            source: SubtitleSegment.manualAddRowSource
        )

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, blankAddRow],
            segmentID: blankAddRow.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 0,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal?.mergeSegmentIDs.left == previous.id)
        #expect(proposal?.mergeSegmentIDs.right == blankAddRow.id)
        #expect(proposal?.isMergeOnly == true)
        #expect(proposal?.allowsOverwrite == false)
        #expect(proposal?.allowsDelete == false)
    }

    @Test func subtitleMergeProposalKeepsFullActionsWhenManualAddRowHasRealText() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let filledAddRow = SubtitleSegment(
            index: 2,
            start: 1.5,
            end: 2.0,
            text: "Filled",
            source: SubtitleSegment.manualAddRowSource
        )

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, filledAddRow],
            segmentID: filledAddRow.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 0,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal?.isMergeOnly == false)
        #expect(proposal?.allowsOverwrite == true)
        #expect(proposal?.allowsDelete == true)
    }

    @Test func subtitleMergeProposalKeepsFirstCoveredSegmentWhileNextOuterBoundaryTrims() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [first, second, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 15,
            fps: 30,
            totalFrames: 150
        )

        #expect(proposal?.target == .previous)
        #expect(proposal?.coveredSegmentIDs == [second.id])
        #expect(proposal?.selectedSegmentIDs == [second.id, current.id])
        #expect(proposal?.previewSubtitles.count == 2)
        #expect(proposal?.previewSubtitles[0].id == first.id)
        #expect(FrameClockSync.segmentFrameRange(for: proposal!.previewSubtitles[0], fps: 30).upperBound == 15)
        #expect(FrameClockSync.segmentFrameRange(for: proposal!.previewSubtitles[1], fps: 30).lowerBound == 15)
        #expect(proposal?.proposedStartFrame == 15)
        #expect(proposal?.proposedEndFrame == 120)
    }

    @Test func subtitleMergeProposalDoesNotOpenForAttachedArrowPush() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal == nil)
    }

    @Test func subtitleMergeProposalDoesNotOpenWhenDetachedArrowOnlyClosesSingleGapExactlyAtNextBoundary() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 60,
            fps: 30,
            totalFrames: 180
        )

        #expect(proposal == nil)
    }

    @Test func subtitleMergeProposalOpensWhenDetachedArrowMovesOneFramePastSingleGapBoundary() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 61,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal?.target == .next)
        #expect(proposal?.coveredSegmentIDs == [next.id])
        #expect(proposal?.selectedSegmentIDs == [current.id, next.id])
        #expect(proposal?.proposedEndFrame == 61)
    }

    @Test func movingArrowDragDoesNotCreateOverwriteProposalPastGap() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 61,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal == nil)
    }

    @Test func subtitleMergeProposalAcrossGapCanGrowIntoMultipleCoveredNextSegments() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let outer = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Outer")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [current, next, outer],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 121,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal?.target == .next)
        #expect(proposal?.coveredSegmentIDs == [next.id, outer.id])
        #expect(proposal?.selectedSegmentIDs == [current.id, next.id, outer.id])
        #expect(proposal?.mergeSegmentIDs.left == current.id)
        #expect(proposal?.mergeSegmentIDs.right == outer.id)
        #expect(proposal?.previewSubtitles.count == 1)
        #expect(proposal?.previewSubtitles.first?.id == current.id)
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 121)
    }

    @Test func subtitleMergeProposalOpensForAttachedArrowOverwrite() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 90,
            fps: 30,
            totalFrames: 180
        )

        #expect(proposal?.target == .next)
        #expect(proposal?.mergeSegmentIDs.left == current.id)
        #expect(proposal?.mergeSegmentIDs.right == next.id)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == next.id)
        #expect(proposal?.coveredSegmentIDs == [next.id])
        #expect(proposal?.selectedSegmentIDs == [current.id, next.id])
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 90)
    }

    @Test func subtitleMergeProposalOpensForAttachedStartArrowOverwrite() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 0,
            fps: 30,
            totalFrames: 180
        )

        #expect(proposal?.target == .previous)
        #expect(proposal?.mergeSegmentIDs.left == previous.id)
        #expect(proposal?.mergeSegmentIDs.right == current.id)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == previous.id)
        #expect(proposal?.coveredSegmentIDs == [previous.id])
        #expect(proposal?.selectedSegmentIDs == [previous.id, current.id])
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 60)
    }

    @Test func subtitleMergeProposalDoesNotOpenWhenDetachedArrowOnlyClosesSingleGapExactlyAtPreviousBoundary() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 30,
            fps: 30,
            totalFrames: 180
        )

        #expect(proposal == nil)
    }

    @Test func subtitleMergeProposalOpensWhenDetachedArrowMovesOneFramePastPreviousGapBoundary() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 29,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal?.target == .previous)
        #expect(proposal?.coveredSegmentIDs == [previous.id])
        #expect(proposal?.selectedSegmentIDs == [previous.id, current.id])
        #expect(proposal?.proposedStartFrame == 29)
    }

    @Test func segmentLongPressMergeTargetsPreviousAndKeepsDraggedCurrent() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
            from: [previous, current],
            segmentID: current.id,
            target: .previous,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal?.presentation == .segmentLongPress)
        #expect(proposal?.target == .previous)
        #expect(proposal?.mergeSegmentIDs.left == previous.id)
        #expect(proposal?.mergeSegmentIDs.right == current.id)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == previous.id)
        #expect(proposal?.coveredSegmentIDs == [previous.id])
        #expect(proposal?.selectedSegmentIDs == [previous.id, current.id])
        #expect(proposal?.draggedSegmentID == current.id)
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 60)
    }

    @Test func segmentLongPressMergeTargetsNextAndKeepsDraggedCurrent() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
            from: [current, next],
            segmentID: current.id,
            target: .next,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal?.presentation == .segmentLongPress)
        #expect(proposal?.target == .next)
        #expect(proposal?.mergeSegmentIDs.left == current.id)
        #expect(proposal?.mergeSegmentIDs.right == next.id)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == next.id)
        #expect(proposal?.coveredSegmentIDs == [next.id])
        #expect(proposal?.selectedSegmentIDs == [current.id, next.id])
        #expect(proposal?.draggedSegmentID == current.id)
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 60)
    }

    @Test func segmentLongPressMergeDoesNotNeedArrowOverlapToOpen() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
            from: [current, next],
            segmentID: current.id,
            target: .next,
            fps: 30,
            totalFrames: 180
        )

        #expect(proposal?.presentation == .segmentLongPress)
        #expect(proposal?.keepSegmentID == current.id)
        #expect(proposal?.deleteSegmentID == next.id)
        #expect(proposal?.coveredSegmentIDs == [next.id])
        #expect(proposal?.selectedSegmentIDs == [current.id, next.id])
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 150)
    }

    @Test func diamondMergeProposalDoesNotOpenWhenDetachedBoundaryCrossesPreviousSegment() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            behavior: .pairedBoundary,
            targetFrame: 0,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal == nil)
    }

    @Test func detachedDiamondBoundaryDoesNotMovePreviousSegmentWhenGapExists() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Current")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 0,
            fps: 30,
            totalFrames: 90,
            behavior: .pairedBoundary
        )
        #expect(adjustedRows == [previous, current])
    }

    @Test func diamondMergeProposalDoesNotOpenWhenDetachedBoundaryCrossesNextSegment() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .pairedBoundary,
            targetFrame: 60,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal == nil)
    }

    @Test func detachedDiamondBoundaryDoesNotMoveNextSegmentWhenGapExists() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")

        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 60,
            fps: 30,
            totalFrames: 90,
            behavior: .pairedBoundary
        )
        #expect(adjustedRows == [current, next])
    }

    @Test func diamondMergeProposalDoesNotOpenForAttachedBoundaryPush() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            behavior: .pairedBoundary,
            targetFrame: 45,
            fps: 30,
            totalFrames: 90
        )

        #expect(proposal == nil)
    }

    @Test func attachedBoundaryHandleKeysShowDiamondsOnlyForTouchingSubtitles() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Third")

        let keys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
            from: [first, second, third],
            fps: 30
        )

        #expect(keys.contains(SubtitleBoundaryHandleKey(segmentID: first.id, edge: .end)))
        #expect(keys.contains(SubtitleBoundaryHandleKey(segmentID: second.id, edge: .start)))
        #expect(!keys.contains(SubtitleBoundaryHandleKey(segmentID: second.id, edge: .end)))
        #expect(!keys.contains(SubtitleBoundaryHandleKey(segmentID: third.id, edge: .start)))
    }

    @Test func attachedBoundaryHandleKeysRespectRenderedFrameRanges() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let attachedPreviewRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
            from: [current, next],
            segmentID: current.id,
            edge: .end,
            targetFrame: 59,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge
        )

        let keys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
            from: [current, next],
            fps: 30,
            frameRanges: attachedPreviewRanges
        )

        #expect(keys.contains(SubtitleBoundaryHandleKey(segmentID: current.id, edge: .end)))
        #expect(keys.contains(SubtitleBoundaryHandleKey(segmentID: next.id, edge: .start)))
    }

    @Test func attachedBoundaryPlayheadSnapPolicySharesSnapWithNeighborBoundaryAtSameFrame() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        let feedback = SubtitleBoundarySnapFeedback(
            segmentID: next.id,
            edge: .start,
            behavior: .singleEdge,
            snapFrame: 30,
            candidateKind: "playhead"
        )

        #expect(
            AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                feedback: feedback,
                segmentID: current.id,
                edge: .end,
                boundaryFrame: 30,
                subtitles: [current, next],
                fps: 30
            )
        )
        #expect(
            AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                feedback: feedback,
                segmentID: next.id,
                edge: .start,
                boundaryFrame: 30,
                subtitles: [current, next],
                fps: 30
            )
        )
    }

    @Test func attachedBoundaryPlayheadSnapPolicyDoesNotShareSnapAcrossDetachedBoundaries() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let feedback = SubtitleBoundarySnapFeedback(
            segmentID: next.id,
            edge: .start,
            behavior: .singleEdge,
            snapFrame: 30,
            candidateKind: "playhead"
        )

        #expect(
            !AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                feedback: feedback,
                segmentID: current.id,
                edge: .end,
                boundaryFrame: 30,
                subtitles: [current, next],
                fps: 30
            )
        )
    }

    @Test func attachedBoundaryHandleKeysDoNotShowDiamondsAcrossGapRows() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let second = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Second")

        let keys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
            from: [first, gap, second],
            fps: 30
        )

        #expect(keys.isEmpty)
    }

    @Test func wholeSegmentMoveEntryAllowsAnyRealSubtitleRow() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let detachedNext = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")
        let attachedNext = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Next")
        let detachedPrevious = SubtitleSegment(index: 1, start: 0.0, end: 0.5, text: "Detached Previous")
        let leadingGap = SubtitleTimelineRows.silenceSegment(startFrame: 0, endFrame: 30, fps: 30, index: 1)
        let trailingGap = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 3)

        #expect(
            SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                from: [previous, current, detachedNext],
                segmentID: current.id,
                fps: 30
            )
        )
        #expect(
            SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                from: [previous, current, attachedNext],
                segmentID: current.id,
                fps: 30
            )
        )
        #expect(
            SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                from: [detachedPrevious, current, detachedNext],
                segmentID: current.id,
                fps: 30
            )
        )
        #expect(
            SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                from: [leadingGap, current, trailingGap],
                segmentID: current.id,
                fps: 30
            )
        )
    }

    @Test func movingArrowKeepsDurationWhenPressedEdgeIsAttached() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")

        let previewRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .start,
            targetFrame: 45,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )

        #expect(previewRanges[current.id]?.startFrame == 45)
        #expect(previewRanges[current.id]?.endFrame == 75)
    }

    @Test func wholeSegmentMoveEntryRejectsGapRows() {
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 1)

        #expect(
            !SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                from: [gap],
                segmentID: gap.id,
                fps: 30
            )
        )
    }

    @Test func isAttachedBoundaryReturnsFalseWhenNeighborRowIsGap() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let second = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Second")

        #expect(
            !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: [first, gap, second],
                segmentID: first.id,
                edge: .end,
                fps: 30
            )
        )
        #expect(
            !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: [first, gap, second],
                segmentID: second.id,
                edge: .start,
                fps: 30
            )
        )
    }


    @Test func boundarySnappingUsesNeighborSubtitleEdges() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )

        let snapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 31,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(snapped == 30)
    }

    @Test func boundarySnappingUsesDesktopSixFrameMagnetFloor() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )

        let snapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 35,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(snapped == 30)
    }

    @Test func boundarySnappingUsesStrongerSixFrameMagnetFloor() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )

        let snapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 36,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(snapped == 30)
    }

    @Test func boundarySnapResultExposesCandidateForVisualFeedback() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )

        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 35,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(result.didSnap)
        #expect(result.snappedFrame == 30)
        #expect(result.candidate?.kind == "subtitle")
        #expect(result.candidate?.segmentID == previous.id)
    }

    @Test func boundarySnapResultUsesPlayheadCandidateWhenItIsNearest() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id,
            playheadFrame: 36
        )

        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 35,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(result.didSnap)
        #expect(result.snappedFrame == 36)
        #expect(result.candidate?.kind == "playhead")
    }

    @Test func boundarySnapResultPrioritizesPlayheadOverSubtitleWhenEquidistant() {
        let next = SubtitleSegment(index: 2, start: 42.0 / 30.0, end: 3.0, text: "Next")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [next],
            fps: 30,
            totalFrames: 180,
            excluding: UUID(),
            playheadFrame: 38
        )

        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 40,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 180
        )

        #expect(result.didSnap)
        #expect(result.snappedFrame == 38)
        #expect(result.candidate?.kind == "playhead")
    }

    @Test func boundarySnapResultDeduplicationPrioritizesPlayheadOverSubtitleAtSameFrame() {
        let next = SubtitleSegment(index: 2, start: 40.0 / 30.0, end: 3.0, text: "Next")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [next],
            fps: 30,
            totalFrames: 180,
            excluding: UUID(),
            playheadFrame: 40
        )

        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 40,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 180
        )

        #expect(result.didSnap)
        #expect(result.snappedFrame == 40)
        #expect(result.candidate?.kind == "playhead")
    }

    @Test func boundarySnapResultExcludesAttachedBoundariesFromCandidates() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [current, next],
            fps: 30,
            totalFrames: 180,
            excluding: current.id,
            playheadFrame: 36
        )
        
        let hasFrame30 = candidates.contains { $0.frame == 30 }
        #expect(!hasFrame30)
    }

    @Test func boundaryAdjustmentSnapCandidatesExcludesAttachedBoundaries() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        
        let ranges = SubtitleBoundaryAdjustment.frameRanges(from: [current, next], fps: 30)
        let candidates = SubtitleBoundaryAdjustment.snapCandidates(
            from: [current, next],
            ranges: ranges,
            totalFrames: 180,
            excluding: current.id,
            playheadFrame: 36
        )
        
        let hasFrame30 = candidates.contains { $0.frame == 30 }
        #expect(!hasFrame30)
    }

    @Test func boundaryPreviewRangesFollowPlayheadSnapFrameInsteadOfRequestedFrame() throws {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let subtitles = [current, next]
        let requestedFrame = 35
        let playheadFrame = 36
        let snapFeedback = try #require(
            SubtitleBoundarySnapFeedback.resolve(
                from: subtitles,
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                requestedFrame: requestedFrame,
                fps: 30,
                totalFrames: 180,
                playheadFrame: playheadFrame
            )
        )

        #expect(snapFeedback.candidateKind == "playhead")
        #expect(snapFeedback.snapFrame == 36)

        let previewRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
            from: subtitles,
            segmentID: current.id,
            edge: .end,
            targetFrame: snapFeedback.snapFrame,
            fps: 30,
            totalFrames: 180,
            playheadFrame: playheadFrame,
            behavior: .singleEdge
        )

        let adjustedCurrent = try #require(previewRanges[current.id])
        #expect(adjustedCurrent.endFrame == 36)
    }

    @Test func boundarySnapPrefersPlayheadBeforeFollowingSubtitleWhenCrossingTail() throws {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.3, end: 2.0, text: "Next")
        let subtitles = [current, next]

        let snapFeedback = try #require(
            SubtitleBoundarySnapFeedback.resolve(
                from: subtitles,
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                requestedFrame: 37,
                fps: 30,
                totalFrames: 180,
                playheadFrame: 36
            )
        )

        #expect(snapFeedback.candidateKind == "playhead")
        #expect(snapFeedback.snapFrame == 36)
    }

    @Test func boundarySnappingSkipsCurrentBoundaryAndNeighbors() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )
        let currentRange = FrameClockSync.segmentFrameRange(for: current, fps: 30)

        let resultFromCurrentStart = SubtitleBoundarySnapping.snapResult(
            requestedFrame: currentRange.lowerBound + 1,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 120,
            excludedOriginalFrames: Set([currentRange.lowerBound])
        )
        #expect(!resultFromCurrentStart.didSnap)
        #expect(resultFromCurrentStart.snappedFrame == currentRange.lowerBound + 1)

        let resultFromCurrentEnd = SubtitleBoundarySnapping.snapResult(
            requestedFrame: currentRange.upperBound - 1,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 120,
            excludedOriginalFrames: Set([currentRange.upperBound])
        )
        #expect(!resultFromCurrentEnd.didSnap)
        #expect(resultFromCurrentEnd.snappedFrame == currentRange.upperBound - 1)
    }

    @Test func shouldSuppressGapCandidateSnapWhenMovingTowardAdjacentGap() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let moving = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 3)
        let rows = SubtitleTimelineRows.renumber([previous, moving, gap])
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 30)

        #expect(
            SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
                from: rows,
                ranges: ranges,
                segmentID: moving.id,
                targetStartFrame: 75
            )
        )
        #expect(
            SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
                from: rows,
                ranges: ranges,
                segmentID: moving.id,
                targetStartFrame: 40
            )
        )
    }

    @Test func segmentMoveGapFeedbackUsesGapSuppressionFlag() {
        let moving = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 90, endFrame: 120, fps: 30, index: 2)
        let subtitles = [moving, gap]

        let previewFrameRanges: [UUID: SubtitleBoundaryFrameRange] = [
            moving.id: SubtitleBoundaryFrameRange(startFrame: 90, endFrame: 120),
            gap.id: SubtitleBoundaryFrameRange(startFrame: 90, endFrame: 120)
        ]

        let feedbackWithoutSuppression = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: subtitles,
            segmentID: moving.id,
            previewFrameRanges: previewFrameRanges,
            enableMagnetSnapping: true
        )
        let feedbackWithSuppression = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: subtitles,
            segmentID: moving.id,
            previewFrameRanges: previewFrameRanges,
            enableMagnetSnapping: true,
            suppressGapCandidateAttachment: true
        )

        #expect(feedbackWithoutSuppression?.candidateKind == "gap")
        #expect(feedbackWithSuppression == nil)
    }

    @Test func boundarySnappingStillIgnoresDistantSubtitleEdges() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )

        let snapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 40,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(snapped == 40)
    }

    @Test func boundarySnapResultFindsNearestCandidatesInUnsortedInput() {
        let candidates: [SubtitleBoundarySnapCandidate] = [
            SubtitleBoundarySnapCandidate(frame: 42, segmentID: nil, kind: "timeline"),
            SubtitleBoundarySnapCandidate(frame: 28, segmentID: nil, kind: "timeline"),
            SubtitleBoundarySnapCandidate(frame: 39, segmentID: UUID(), kind: "subtitle")
        ]
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 35,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 87
        )

        #expect(result.didSnap)
        #expect(result.snappedFrame == 39)
        #expect(result.candidate?.kind == "subtitle")
    }

    @Test func boundarySnappingUsesSilenceGapEdges() {
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 1)
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [gap, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )

        let snapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 62,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 120
        )

        #expect(snapped == 60)
    }

    @Test func boundarySnappingAllowsOneFrameGapCandidateWhileStillExcludingOriginalFrame() {
        let frame = 1.0 / 30.0
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0 + frame, end: 2.0 + frame, text: "Current")
        let candidates = SubtitleBoundarySnapping.candidates(
            from: [previous, current],
            fps: 30,
            totalFrames: 180,
            excluding: current.id
        )
        let currentRange = FrameClockSync.segmentFrameRange(for: current, fps: 30)

        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: currentRange.lowerBound,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 180,
            excludedOriginalFrames: Set([currentRange.lowerBound])
        )

        #expect(result.didSnap)
        #expect(result.snappedFrame == 30)
        #expect(result.candidate?.kind == "subtitle")
    }

    @Test func boundaryDragPreviewKeepsMovementAsIntegerFrameRanges() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let previewRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 45,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedRows = SubtitleBoundaryAdjustment.adjustedRows(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 45,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdgeMove
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(previewRanges[current.id]?.startFrame == 45)
        #expect(previewRanges[current.id]?.endFrame == 75)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 45)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 75)
    }

    @Test func boundaryDragPreviewSnapsToPlayheadFrame() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let previewRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            targetFrame: 46,
            fps: 30,
            totalFrames: 180,
            playheadFrame: 48,
            behavior: .singleEdgeMove
        )

        #expect(previewRanges[current.id]?.startFrame == 48)
        #expect(previewRanges[current.id]?.endFrame == 78)
    }

    @Test func segmentMovePreviewKeepsMovementAsIntegerFrameRanges() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")

        let previewRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 31,
            fps: 30,
            totalFrames: 180
        )
        let adjustedRows = SubtitleBoundaryAdjustment.movedRows(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 31,
            fps: 30,
            totalFrames: 180
        )
        let adjustedCurrent = adjustedRows.first { $0.id == current.id }

        #expect(previewRanges[current.id]?.startFrame == 30)
        #expect(previewRanges[current.id]?.endFrame == 60)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 60)
    }

    @Test func segmentMoveCommitDoesNotSkipOneSubtitleWhenMovingRight() {
        let moving = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        let tail = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Tail")

        let adjustedRows = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: [moving, next, tail],
            segmentID: moving.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 150
        )
        let adjustedMoving = adjustedRows.first { $0.id == moving.id }
        let adjustedNext = adjustedRows.first { $0.id == next.id }
        let adjustedTail = adjustedRows.first { $0.id == tail.id }

        #expect(adjustedRows.map(\.id) == [next.id, moving.id, tail.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjustedNext!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedMoving!, fps: 30).lowerBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedTail!, fps: 30).lowerBound == 60)
    }

    @Test func segmentMoveLeftInsertsAtDisplayedCursorWithoutGap() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "B")
        let moving = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Moving")

        let adjustedRows = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: [previous, next, moving],
            segmentID: moving.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 120
        )

        #expect(adjustedRows.map(\.id) == [previous.id, moving.id, next.id])
    }

    @Test func segmentMoveLeftTreatsGapAsDisplayedRow() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let moving = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Moving")

        let adjustedRows = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: [previous, gap, moving],
            segmentID: moving.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 120
        )

        #expect(adjustedRows.map(\.id) == [previous.id, moving.id, gap.id])
        #expect(adjustedRows[2].isGap)
    }

    @Test func segmentMoveRightInsertsAtDisplayedCursorWithoutGap() {
        let moving = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Moving")
        let previous = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "A")
        let next = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "B")

        let adjustedRows = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: [moving, previous, next],
            segmentID: moving.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 120
        )

        #expect(adjustedRows.map(\.id) == [previous.id, moving.id, next.id])
    }

    @Test func segmentMoveRightTreatsGapAsDisplayedRow() {
        let moving = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let next = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "A")

        let adjustedRows = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: [moving, gap, next],
            segmentID: moving.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 120
        )

        #expect(adjustedRows.map(\.id) == [gap.id, moving.id, next.id])
        #expect(adjustedRows[0].isGap)
    }

    @Test func segmentMoveRightCommitUsesStartFrameToLandBeforeCursorNextSubtitle() {
        let previous = SubtitleSegment(index: 1, start: 0.43, end: 2.00, text: "Here 78")
        let moving = SubtitleSegment(index: 2, start: 2.00, end: 3.64, text: "Moving")
        let intendedPrevious = SubtitleSegment(index: 3, start: 3.64, end: 4.30, text: "Okay")
        let shouldStayAfterMoving = SubtitleSegment(index: 4, start: 4.30, end: 5.91, text: "78")

        let adjustedRows = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: [previous, moving, intendedPrevious, shouldStayAfterMoving],
            segmentID: moving.id,
            targetStartFrame: 266,
            fps: 100,
            totalFrames: 900
        )

        #expect(adjustedRows.map(\.id) == [
            previous.id,
            intendedPrevious.id,
            moving.id,
            shouldStayAfterMoving.id
        ])
    }

    @Test func segmentMoveReorderUsesCursorFrameNotMovingSegmentDuration() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let longCurrent = SubtitleSegment(index: 2, start: 3.0, end: 10.0, text: "Long Current")

        let adjustedRows = SubtitleBoundaryAdjustment.movedRows(
            from: [previous, longCurrent],
            segmentID: longCurrent.id,
            targetStartFrame: 29,
            fps: 30,
            totalFrames: 300
        )
        let adjustedCurrent = adjustedRows.first { $0.id == longCurrent.id }
        let adjustedPrevious = adjustedRows.first { $0.id == previous.id }

        #expect(adjustedRows.first?.id == longCurrent.id)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 0)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 210)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).lowerBound == 210)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedPrevious!, fps: 30).upperBound == 270)
    }

    @Test func wholeSegmentMoveIgnoresMagnetSnappingSetting() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")

        let snappedRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 35,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: true
        )
        let unsnappedRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: [previous, current, next],
            segmentID: current.id,
            targetStartFrame: 35,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(snappedRanges[current.id]?.startFrame == 30)
        #expect(unsnappedRanges[current.id]?.startFrame == 35)
        #expect(unsnappedRanges[current.id]?.endFrame == 65)
    }

    @Test func wholeSegmentMoveGestureDampsDragTranslation() {
        let rawFrame = SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: 200,
            touchOffsetX: 20,
            durationFrames: 30,
            totalFrames: 300,
            contentWidth: 300
        )
        let dampedFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            contentLocationX: 200,
            touchOffsetX: 20,
            originalContentStartX: 60,
            durationFrames: 30,
            totalFrames: 300,
            contentWidth: 300
        )
        let rawTargetContentX: CGFloat = 180
        let expectedContentX = 60
            + (rawTargetContentX - 60) * SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTranslationDamping
        let expectedFrame = Int((expectedContentX / 300 * 300).rounded())

        #expect(rawFrame == 180)
        #expect(dampedFrame == expectedFrame)
        #expect(dampedFrame > 60)
        #expect(dampedFrame <= rawFrame)
    }

    @Test func startArrowTrimsPreviousSegmentInsteadOfOverlapping() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")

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
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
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
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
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
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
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
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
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

    @Test func startBoundaryExactGapCloseKeepsOneFrameGapWhenMagnetSnappingIsDisabled() {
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
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).lowerBound == 31)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: adjustedRows).isEmpty)
    }

    @Test func endBoundaryExactGapCloseKeepsOneFrameGapWhenMagnetSnappingIsDisabled() {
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
        #expect(FrameClockSync.segmentFrameRange(for: adjustedCurrent!, fps: 30).upperBound == 31)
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
