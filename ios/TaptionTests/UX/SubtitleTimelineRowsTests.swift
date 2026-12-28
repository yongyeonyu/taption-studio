import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct SubtitleTimelineRowsTests {
    @Test func keyboardSilenceSourceUsesPlayheadGapInsteadOfRetainedRealOrSilenceSelection() throws {
        let caption = SubtitleSegment(index: 2, start: 1, end: 2, text: "Keep")
        let rows = SubtitleTimelineRows.rows(for: [caption], duration: 3, fps: 30, includeTrailing: true)
        let leading = try #require(rows.first { $0.isGap && $0.start == 0 })
        let trailing = try #require(rows.first { $0.isGap && $0.start == 2 })
        for selected in [caption.id, leading.id] {
            let source = SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
                from: rows, editingSegmentID: nil, selectedSegmentID: selected,
                activeSegmentID: caption.id, currentFrame: 61, fps: 30
            )
            #expect(source == trailing.id)
            let sourceID = try #require(source)
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: rows, segmentID: sourceID, target: .previous, fps: 30, totalFrames: 90
            ))
            #expect(proposal.keepSegmentID == caption.id)
            #expect(proposal.proposedStartFrame == 30)
            #expect(proposal.proposedEndFrame == 90)
        }
    }

    @Test func keyboardSilenceSourceKeepsLiveEditingTargetAndRejectsAStaleSession() {
        let caption = SubtitleSegment(index: 1, start: 1, end: 2, text: "Editing")
        let rows = SubtitleTimelineRows.rows(for: [caption], duration: 3, fps: 30, includeTrailing: true)
        #expect(SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
            from: rows, editingSegmentID: caption.id, selectedSegmentID: rows.first?.id,
            activeSegmentID: nil, currentFrame: 0, fps: 30
        ) == caption.id)
        #expect(SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
            from: rows, editingSegmentID: UUID(), selectedSegmentID: caption.id,
            activeSegmentID: nil, currentFrame: 0, fps: 30
        ) == nil)
    }

    @Test func keyboardSilenceSourceKeepsRealSelectionAndUsesHalfOpenBoundaries() {
        let caption = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let next = SubtitleSegment(index: 2, start: 2, end: 3, text: "Next")
        let rows = SubtitleTimelineRows.rows(for: [caption, next], duration: 3, fps: 30)
        #expect(SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
            from: rows, editingSegmentID: nil, selectedSegmentID: caption.id,
            activeSegmentID: next.id, currentFrame: 75, fps: 30
        ) == caption.id)
        #expect(SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
            from: rows, editingSegmentID: nil, selectedSegmentID: nil,
            activeSegmentID: nil, currentFrame: 30, fps: 30
        ) == caption.id)
    }

    @Test func keyboardSilenceSourceFallsBackFromMissingSelectionWithoutInventingRows() {
        let caption = SubtitleSegment(index: 1, start: 1, end: 2, text: "Keep")
        #expect(SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
            from: [caption], editingSegmentID: nil, selectedSegmentID: UUID(),
            activeSegmentID: caption.id, currentFrame: 60, fps: 30
        ) == caption.id)
        #expect(SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
            from: [], editingSegmentID: nil, selectedSegmentID: nil,
            activeSegmentID: nil, currentFrame: 0, fps: 30
        ) == nil)
    }

    @Test func keyboardSilenceMergeChoosesTheRequestedNeighborWithoutChangingRows() throws {
        let previous = SubtitleSegment(index: 1, start: 0, end: 1, text: "Previous")
        let silence = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 90, fps: 30, index: 2)
        let next = SubtitleSegment(index: 3, start: 3, end: 4, text: "Next")
        let rows = [previous, silence, next]
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: rows, segmentID: silence.id, target: target, fps: 30, totalFrames: 120
            ))
            let neighbor = target == .previous ? previous : next
            #expect(proposal.presentation == .silenceNeighbor)
            #expect(proposal.keepSegmentID == neighbor.id)
            #expect(proposal.draggedSegmentID == silence.id)
            #expect(proposal.coveredSegmentIDs == [silence.id])
            #expect(proposal.selectedSegmentIDs == (target == .previous ? [previous.id, silence.id] : [silence.id, next.id]))
            #expect(proposal.proposedStartFrame == (target == .previous ? 0 : 30))
            #expect(proposal.proposedEndFrame == (target == .previous ? 90 : 120))
            #expect(proposal.isMergeOnly)
        }
        #expect(rows == [previous, silence, next])
    }

    @Test func keyboardSilenceMergeKeepsAdjacentSilenceAsSilence() throws {
        let left = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 1)
        let right = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 2)
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let current = target == .previous ? right : left
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: [right, left], segmentID: current.id, target: target, fps: 30, totalFrames: 120
            ))
            #expect(proposal.keepSegmentID == current.id)
            #expect(proposal.selectedSegmentIDs == [left.id, right.id])
            #expect(proposal.proposedStartFrame == 30)
            #expect(proposal.proposedEndFrame == 90)
        }
    }

    @Test func keyboardSilenceMergeDoesNothingBeyondFirstOrLastRow() {
        let leading = SubtitleTimelineRows.silenceSegment(startFrame: 0, endFrame: 30, fps: 30, index: 1)
        let caption = SubtitleSegment(index: 2, start: 1, end: 2, text: "Caption")
        let trailing = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 3)
        #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [leading, caption, trailing], segmentID: leading.id, target: .previous, fps: 30, totalFrames: 90
        ) == nil)
        #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [leading, caption, trailing], segmentID: trailing.id, target: .next, fps: 30, totalFrames: 90
        ) == nil)
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: [leading], segmentID: leading.id, target: target, fps: 30, totalFrames: 90
            ) == nil)
        }
    }

    @Test func keyboardSilenceMergeRejectsMissingOverlappingAndDetachedNeighbors() {
        let silence = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        for endFrame in [29, 31] {
            let caption = SubtitleSegment(index: 1, start: 0, end: Double(endFrame) / 30, text: "Caption")
            #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: [caption, silence], segmentID: silence.id, target: .previous, fps: 30, totalFrames: 90
            ) == nil)
        }
        #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [silence], segmentID: UUID(), target: .next, fps: 30, totalFrames: 90
        ) == nil)
    }

    @Test func keyboardSilenceMergePreservesNonintegerFPSAndOneFrameNeighbors() throws {
        let fps = 60_000.0 / 1001
        let silence = SubtitleTimelineRows.silenceSegment(startFrame: 12_000, endFrame: 12_001, fps: fps, index: 2)
        let caption = SubtitleSegment(index: 1, start: FrameClockSync.time(for: 11_999, fps: fps), end: silence.start, text: "Caption")
        let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [caption, silence], segmentID: silence.id, target: .previous, fps: fps, totalFrames: 12_001
        ))
        #expect(proposal.proposedStartFrame == 11_999)
        #expect(proposal.proposedEndFrame == 12_001)
        #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [caption, silence], segmentID: silence.id, target: .previous, fps: fps, totalFrames: 12_000
        ) == nil)
    }

    @Test func keyboardRealSubtitleMergeRetainsTheExistingLongPressProposal() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        let rows = SubtitleTimelineRows.rows(for: [first, second], duration: 4, fps: 30)
        #expect(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: rows, segmentID: second.id, target: .previous, fps: 30, totalFrames: 120
        ) == SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
            from: rows, segmentID: second.id, target: .previous, fps: 30, totalFrames: 120
        ))
    }

    @Test func silenceIDsMatchTheHistoricalFormattedUUIDContract() throws {
        let framePairs = [
            (0, 1),
            (30, 60),
            (123_456, 789_012),
            (Int.max - 1, Int.max)
        ]

        for (startFrame, endFrame) in framePairs {
            var hash: UInt64 = 0xcbf29ce484222325
            for value in [UInt64(startFrame), UInt64(endFrame)] {
                var remaining = value
                for _ in 0..<8 {
                    hash ^= remaining & 0xff
                    hash &*= 0x100000001b3
                    remaining >>= 8
                }
            }
            let historicalSuffix = String(format: "%012llX", hash & 0x0000ffffffffffff)
            let historicalID = try #require(
                UUID(uuidString: "00000000-0000-4000-8000-\(historicalSuffix)")
            )
            let silence = SubtitleTimelineRows.silenceSegment(
                startFrame: startFrame,
                endFrame: endFrame,
                fps: 30,
                index: 1
            )

            #expect(silence.id == historicalID)
        }
    }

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

    @Test func overlappingSegmentIDsMarksEverySubtitleAndSilenceRowInConflict() {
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

        #expect(overlapping == Set([long.id, nested.id, gap.id]))
        #expect(!overlapping.contains(adjacent.id))
    }

    @Test func overlappingSegmentIDsMarksOneCaptionAndOneSilenceRow() {
        let silence = SubtitleSegment(index: 1, start: 16.17, end: 20.97, text: "", isGap: true)
        let caption = SubtitleSegment(index: 2, start: 19.85, end: 22.96, text: "Hello")

        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(
            for: [silence, caption],
            fps: 59.94
        )

        #expect(overlapping == Set([silence.id, caption.id]))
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

    @Test func quantizationOverlapCorrectionPreservesSpeakerAndAvatarMetadata() throws {
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 8
            ),
            animationSeed: 991
        )
        let first = SubtitleSegment(
            index: 1,
            start: 0.0,
            end: 1.02,
            text: "First\nline",
            speaker: "00",
            speakerLineAssignments: ["00", "01"],
            speakerAvatarLinePerformances: [nil, performance]
        )
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")

        let corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: [first, second],
            fps: 30
        )
        let correctedFirst = try #require(corrected.first)

        #expect(correctedFirst.end == 1.0)
        #expect(correctedFirst.speakerLineAssignments == first.speakerLineAssignments)
        #expect(correctedFirst.speakerAvatarLinePerformances == first.speakerAvatarLinePerformances)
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

    @Test func subtitleSplitPreviewAllowsEmptyLeftPreviewText() {
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 3.0, text: "Original")
        let previewRightID = UUID()
        let rows = SubtitleSegmentSplitPreview.rows(
            from: [segment],
            preview: SubtitleSegmentSplitPreview(
                segmentID: segment.id,
                previewRightSegmentID: previewRightID,
                splitFrame: 60,
                leftText: "",
                rightText: "Right"
            ),
            fps: 30
        )

        #expect(rows.count == 2)
        #expect(rows[0].text == "")
        #expect(rows[1].text == "Right")
    }

    @Test func subtitleMergeProposalMatchesDesktopLeftArrowCoveringPreviousSegment() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")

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
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")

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
        let current = SubtitleSegment(index: 3, start: 2.0, end: 4.0, text: "Current")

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
        #expect(proposal?.previewSubtitles.isEmpty == true)
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 120)
    }

    @Test func contextBackedPreSnappedMergeProposalPreservesCoveredRowOrder() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 2.0, end: 4.0, text: "Current")
        let rows = [first, second, current]
        let context = SubtitleBoundaryAdjustment.dragContext(
            from: rows,
            fps: 30,
            totalFrames: 150
        )

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: rows,
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 0,
            fps: 30,
            totalFrames: 150,
            dragContext: context,
            realRowsContext: context,
            enableMagnetSnapping: true,
            targetFrameIsAlreadySnapped: true
        )

        #expect(proposal?.coveredSegmentIDs == [first.id, second.id])
        #expect(proposal?.selectedSegmentIDs == [first.id, second.id, current.id])
        #expect(proposal?.proposedStartFrame == 0)
        #expect(proposal?.proposedEndFrame == 120)
    }

    @Test func subtitleMergeProposalBecomesMergeOnlyForBlankManualAddRow() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let blankAddRow = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 2.0,
            text: "",
            source: SubtitleSegment.manualAddRowSource
        )

        #expect(blankAddRow.isGap)
        let proposal = SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: [previous, blankAddRow], segmentID: blankAddRow.id, target: .previous,
            fps: 30, totalFrames: 90
        )
        #expect(proposal?.keepSegmentID == previous.id)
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
            start: 1.0,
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
        let current = SubtitleSegment(index: 3, start: 2.0, end: 4.0, text: "Current")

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
        #expect(proposal?.previewSubtitles.isEmpty == true)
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

    @Test func subtitleMergeProposalDoesNotOpenWhenDetachedArrowMovesOneFramePastSingleGapBoundary() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Current")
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

        #expect(proposal == nil)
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

    @Test func subtitleMergeProposalDoesNotOpenWhenEndArrowCrossesSmallSilenceGap() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let gap = SubtitleSegment(index: 2, start: 1.0, end: 1.1, text: "", isGap: true)
        let next = SubtitleSegment(index: 3, start: 1.1, end: 2.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [current, gap, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal == nil)
    }

    @Test func subtitleMergeProposalDoesNotOpenWhenStartArrowCrossesSmallSilenceGap() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 0.9, text: "Previous")
        let gap = SubtitleSegment(index: 2, start: 0.9, end: 1.0, text: "", isGap: true)
        let current = SubtitleSegment(index: 3, start: 1.0, end: 2.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [previous, gap, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 15,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal == nil)
    }

    @Test func subtitleMergeProposalOpensWhenRealSubtitleIsFullyCoveredAcrossGap() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let gap = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "", isGap: true)
        let next = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Next")

        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: [current, gap, next],
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 90,
            fps: 30,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(proposal?.coveredSegmentIDs == [next.id])
        #expect(proposal?.allowsOverwrite == true)
        #expect(proposal?.allowsDelete == true)
    }

    @Test func subtitleMergeProposalAcrossGapCanGrowIntoMultipleCoveredNextSegments() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Current")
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
        #expect(proposal?.previewSubtitles.isEmpty == true)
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

    @Test func subtitleMergeProposalDoesNotOpenWhenDetachedArrowMovesOneFramePastPreviousGapBoundary() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")

        let proposal = SubtitleSegmentMergeProposal.resolve(
            from: [previous, current],
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 59,
            fps: 30,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(proposal == nil)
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

    @Test func attachedBoundaryHandleKeysMergeLocalizedPreviewOverlayWithSourceRanges() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let localizedOverlay = [
            current.id: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 60)
        ]

        let keys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
            from: [current, next],
            fps: 30,
            frameRanges: localizedOverlay
        )

        #expect(keys.contains(SubtitleBoundaryHandleKey(segmentID: current.id, edge: .end)))
        #expect(keys.contains(SubtitleBoundaryHandleKey(segmentID: next.id, edge: .start)))
    }

    @Test func dragPreviewOverlayContainsOnlyChangedRows() {
        let unchangedID = UUID()
        let movedID = UUID()
        let source = [
            unchangedID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30),
            movedID: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        ]
        let preview = [
            unchangedID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30),
            movedID: SubtitleBoundaryFrameRange(startFrame: 45, endFrame: 75)
        ]

        let overlay = SubtitleDragPreviewOverlay.changedFrameRanges(
            source: source,
            preview: preview
        )

        #expect(overlay.count == 1)
        #expect(overlay[movedID] == preview[movedID])
        #expect(overlay[unchangedID] == nil)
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

    @Test func wholeSegmentMoveEntryAllowsGapRows() {
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 1)

        #expect(
            SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                from: [gap],
                segmentID: gap.id,
                fps: 30
            )
        )
    }

    @Test func silenceSegmentReorderPreservesEveryIdentityAndDuration() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "A")
        let movingGap = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: 30,
            index: 2
        )
        let crossedGap = SubtitleSegment(
            id: UUID(),
            index: 3,
            start: 2,
            end: 3,
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let last = SubtitleSegment(index: 4, start: 3, end: 4, text: "B")
        let source = [first, movingGap, crossedGap, last]

        let adjusted = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: source,
            segmentID: movingGap.id,
            targetStartFrame: 90,
            fps: 30,
            totalFrames: 150,
            enableMagnetSnapping: false
        )

        #expect(adjusted.map(\.id) == [first.id, crossedGap.id, movingGap.id, last.id])
        let sourceDurations = Dictionary(uniqueKeysWithValues: source.map {
            ($0.id, FrameClockSync.segmentFrameRange(for: $0, fps: 30).count)
        })
        #expect(adjusted.allSatisfy {
            sourceDurations[$0.id]
                == FrameClockSync.segmentFrameRange(for: $0, fps: 30).count
        })
    }

    @Test func leadingAndTrailingSilenceCanEachReorderDirectly() {
        let leading = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 30,
            fps: 30,
            index: 1
        )
        let first = SubtitleSegment(index: 2, start: 1, end: 2, text: "A")
        let middle = SubtitleTimelineRows.silenceSegment(
            startFrame: 60,
            endFrame: 90,
            fps: 30,
            index: 3
        )
        let second = SubtitleSegment(index: 4, start: 3, end: 4, text: "B")
        let trailing = SubtitleTimelineRows.silenceSegment(
            startFrame: 120,
            endFrame: 150,
            fps: 30,
            index: 5
        )
        let source = [leading, first, middle, second, trailing]

        let movedLeading = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: source,
            segmentID: leading.id,
            targetStartFrame: 60,
            fps: 30,
            totalFrames: 150,
            enableMagnetSnapping: false
        )
        #expect(movedLeading.map(\.id) == [first.id, leading.id, middle.id, second.id, trailing.id])

        let movedTrailing = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: source,
            segmentID: trailing.id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 150,
            enableMagnetSnapping: false
        )
        #expect(movedTrailing.map(\.id) == [leading.id, trailing.id, first.id, middle.id, second.id])

        for rows in [movedLeading, movedTrailing] {
            #expect(rows.allSatisfy {
                FrameClockSync.segmentFrameRange(for: $0, fps: 30).count == 31
            })
        }
    }

    @Test func silenceLeftBoundaryRipplesEveryEarlierRowAndPreservesRealDurations() {
        let first = SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 45, endFrame: 75, fps: 30, index: 2)
        let last = SubtitleSegment(index: 3, start: 2.5, end: 3.5, text: "B")

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [first, gap, last],
            segmentID: gap.id,
            edge: .start,
            targetFrame: 30,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...30)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 30...75)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[2], fps: 30) == 75...105)
    }

    /// SILSHR1130 (owner 2026-11-30): a shrink trims the silence row only;
    /// the later rows keep their frames.
    @Test func silenceRightBoundaryShrinkTrimsOnlyTheSilenceRow() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let last = SubtitleSegment(index: 3, start: 2, end: 3, text: "B")

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [first, gap, last],
            segmentID: gap.id,
            edge: .end,
            targetFrame: 45,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...30)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 30...45)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[2], fps: 30) == 60...90)
    }

    @Test func leadingSilenceShrinkKeepsFollowingRowsAndExposesRemainingSilence() {
        let leading = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 150,
            fps: 30,
            index: 1
        )
        let first = SubtitleSegment(index: 2, start: 5, end: 6, text: "A")
        let second = SubtitleSegment(index: 3, start: 7, end: 8, text: "B")

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [leading, first, second],
            segmentID: leading.id,
            edge: .end,
            targetFrame: 90,
            fps: 30,
            totalFrames: 300,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...90)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 150...180)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[2], fps: 30) == 210...240)
        let projected = SubtitleTimelineRows.rows(
            for: adjusted,
            duration: 10,
            fps: 30,
            includeLeading: true,
            includeTrailing: false
        )
        #expect(
            projected.contains {
                $0.isGap && $0.start == 3.0 && $0.end == 5.0
            }
        )
    }

    @Test func leadingSilenceExpansionRipplesFollowingRowsWithoutOverlap() {
        let leading = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 150,
            fps: 30,
            index: 1
        )
        let first = SubtitleSegment(index: 2, start: 5, end: 6, text: "A")
        let second = SubtitleSegment(index: 3, start: 7, end: 8, text: "B")

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [leading, first, second],
            segmentID: leading.id,
            edge: .end,
            targetFrame: 210,
            fps: 30,
            totalFrames: 360,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...210)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 210...240)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[2], fps: 30) == 270...300)
    }

    @Test func silenceLeftRippleKeepsLeadingSilenceOuterEdgeAtZero() {
        let leading = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 30,
            fps: 30,
            index: 1
        )
        let first = SubtitleSegment(index: 2, start: 1, end: 2, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 60,
            endFrame: 90,
            fps: 30,
            index: 3
        )
        let last = SubtitleSegment(index: 4, start: 3, end: 4, text: "B")

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [leading, first, gap, last],
            segmentID: gap.id,
            edge: .start,
            targetFrame: 45,
            fps: 30,
            totalFrames: 150,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(adjusted.map(\.id) == [leading.id, first.id, gap.id, last.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...15)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 15...45)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[2], fps: 30) == 45...90)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[3], fps: 30) == 90...120)
    }

    @Test func silenceRightRippleKeepsTrailingSilenceOuterEdgeAtMediaEnd() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: 30,
            index: 2
        )
        let last = SubtitleSegment(index: 3, start: 2, end: 3, text: "B")
        let trailing = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 120,
            fps: 30,
            index: 4
        )

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [first, gap, last, trailing],
            segmentID: gap.id,
            edge: .end,
            targetFrame: 75,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(adjusted.map(\.id) == [first.id, gap.id, last.id, trailing.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...30)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 30...75)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[2], fps: 30) == 75...105)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[3], fps: 30) == 105...120)
    }

    @Test func adjacentSilenceSharedSeamKeepsCombinedSpanAndBothIDs() {
        let leading = SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1, text: "", isGap: true, source: SubtitleTimelineRows.silenceSource)
        let trailing = SubtitleSegment(id: UUID(), index: 2, start: 1, end: 2, text: "", isGap: true, source: SubtitleTimelineRows.silenceSource)

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [leading, trailing],
            segmentID: trailing.id,
            edge: .start,
            targetFrame: 20,
            fps: 30,
            totalFrames: 60,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(adjusted.map(\.id) == [leading.id, trailing.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30) == 0...20)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30) == 20...60)
    }

    @Test func zeroFrameSilenceBoundaryDeletesOnlyThatSilence() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let last = SubtitleSegment(index: 3, start: 2, end: 3, text: "B")

        let adjusted = SubtitleBoundaryAdjustment.adjustedRows(
            from: [first, gap, last],
            segmentID: gap.id,
            edge: .start,
            targetFrame: 60,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(adjusted.map(\.id) == [first.id, last.id])
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[0], fps: 30).count == 31)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted[1], fps: 30).count == 31)
    }

    @Test func zeroFrameAdjacentSilencePreviewCollapsesAtItsOwnSeam() {
        let previous = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 30,
            fps: 30,
            index: 1
        )
        let current = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: 30,
            index: 2
        )
        let context = SubtitleBoundaryAdjustment.dragContext(
            from: [previous, current],
            fps: 30,
            totalFrames: 60
        )

        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: context.rows,
            segmentID: current.id,
            edge: .start,
            targetFrame: 0,
            fps: 30,
            totalFrames: 60,
            behavior: .singleEdge,
            context: context,
            enableMagnetSnapping: false
        )

        #expect(adjustment.deletedIDs == [previous.id])
        #expect(adjustment.changedRanges[previous.id] == SubtitleBoundaryFrameRange(
            startFrame: 0,
            endFrame: 0,
            allowsZeroDuration: true
        ))
        #expect(adjustment.changedRanges[current.id] == SubtitleBoundaryFrameRange(
            startFrame: 0,
            endFrame: 60
        ))
    }

    @Test func zeroFrameSilenceReorderKeepsItsCollapsedDuration() {
        let leading = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Leading"
        )
        let collapsedSilence = SubtitleTimelineRows.silenceSegment(
            startFrame: 10,
            endFrame: 11,
            fps: 10,
            index: 2
        )
        let trailing = SubtitleSegment(
            index: 3,
            start: 1,
            end: 2,
            text: "Trailing"
        )
        let rows = [leading, collapsedSilence, trailing]
        let ranges = [
            leading.id: SubtitleBoundaryFrameRange(
                startFrame: 0,
                endFrame: 10
            ),
            collapsedSilence.id: SubtitleBoundaryFrameRange(
                startFrame: 10,
                endFrame: 10,
                allowsZeroDuration: true
            ),
            trailing.id: SubtitleBoundaryFrameRange(
                startFrame: 10,
                endFrame: 20
            )
        ]

        let adjustment = SubtitleBoundaryAdjustment.resolvedWholeSegmentReorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 1,
            destinationIndex: 2
        )

        #expect(adjustment.didAdjust)
        #expect(adjustment.rows.map(\.id) == [
            leading.id,
            trailing.id,
            collapsedSilence.id
        ])
        #expect(adjustment.changedRanges[collapsedSilence.id] == .init(
            startFrame: 20,
            endFrame: 20,
            allowsZeroDuration: true
        ))
    }

    @Test func outerSilenceEdgesStayPinnedToMediaBounds() {
        let leading = SubtitleTimelineRows.silenceSegment(startFrame: 0, endFrame: 30, fps: 30, index: 1)
        let middle = SubtitleSegment(index: 2, start: 1, end: 2, text: "A")
        let trailing = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 3)
        let source = [leading, middle, trailing]

        let movedLeading = SubtitleBoundaryAdjustment.adjustedRows(
            from: source,
            segmentID: leading.id,
            edge: .start,
            targetFrame: 10,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )
        let movedTrailing = SubtitleBoundaryAdjustment.adjustedRows(
            from: source,
            segmentID: trailing.id,
            edge: .end,
            targetFrame: 80,
            fps: 30,
            totalFrames: 90,
            behavior: .singleEdge,
            enableMagnetSnapping: false
        )

        #expect(movedLeading == source)
        #expect(movedTrailing == source)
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
}
