import Testing
@testable import Taption

struct SubtitleSegmentSelectionActionStateTests {
    @Test func preparedContextIndexesTrackSortedRowsAndFrameLookup() {
        let first = SubtitleSegment(index: 1, start: 4.0, end: 5.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(
            from: [first, second, third],
            fps: 30
        )

        #expect(context.rows.map(\.id) == [second.id, third.id, first.id])
        #expect(context.rowIndexByID[second.id] == 0)
        #expect(context.rowIndexByID[first.id] == 2)
        #expect(context.lastIndex(startFrameLessThanOrEqualTo: -1) == nil)
        #expect(context.lastIndex(startFrameLessThanOrEqualTo: 30) == 0)
        #expect(context.lastIndex(startFrameLessThanOrEqualTo: 120) == 2)
    }

    /// BUG-015: a selection sweep that ends inside the next cue selects both
    /// cues, so release opens the Merge | Overwrite | Delete popup.
    @Test func sweepIntoNextCueSelectsBothCues() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(
            from: [first, second, third],
            fps: 30
        )
        let insideSecond = FrameClockSync.segmentFrameRange(for: second, fps: 30).lowerBound + 5

        let selection = SubtitleSegmentSelectionActionState.resolveSweep(
            using: context,
            anchorSegmentID: first.id,
            targetFrame: insideSecond
        )

        #expect(selection?.selectedSegmentIDs == [first.id, second.id])
        #expect(selection?.direction == .next)
        #expect(selection?.allowsOverwrite == true)
    }

    @Test func sweepTowardPreviousCueSelectsBothCues() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(
            from: [first, second],
            fps: 30
        )

        let selection = SubtitleSegmentSelectionActionState.resolveSweep(
            using: context,
            anchorSegmentID: second.id,
            targetFrame: 10
        )

        #expect(selection?.selectedSegmentIDs == [first.id, second.id])
        #expect(selection?.direction == .previous)
    }

    @Test func sweepInsideAnchorSelectsAnchorOnly() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(
            from: [first, second],
            fps: 30
        )

        let selection = SubtitleSegmentSelectionActionState.resolveSweep(
            using: context,
            anchorSegmentID: first.id,
            targetFrame: 12
        )

        #expect(selection?.selectedSegmentIDs == [first.id])
        #expect(selection?.allowsOverwrite == false)
    }

    @Test func resolveReturnsAnchorOnlyBeforeThreshold() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.2, end: 2.0, text: "Second")

        let selection = SubtitleSegmentSelectionActionState.resolve(
            from: [first, second],
            anchorSegmentID: first.id,
            translationX: 8,
            targetFrame: nil,
            fps: 30
        )

        #expect(selection?.selectedSegmentIDs == [first.id])
        #expect(selection?.targetSegmentID == nil)
        #expect(selection?.direction == nil)
        #expect(selection?.allowsMerge == false)
        #expect(selection?.orderedDeleteSegmentIDs == [first.id])
    }

    @Test func resolveSelectsDraggedRangeTowardNextSubtitles() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let thirdStartFrame = FrameClockSync.segmentFrameRange(for: third, fps: 30).lowerBound

        let selection = SubtitleSegmentSelectionActionState.resolve(
            from: [first, second, third],
            anchorSegmentID: first.id,
            translationX: 48,
            targetFrame: thirdStartFrame,
            fps: 30
        )

        #expect(selection?.selectedSegmentIDs == [first.id, second.id, third.id])
        #expect(selection?.targetSegmentID == third.id)
        #expect(selection?.direction == .next)
        #expect(selection?.allowsMerge == true)
    }

    @Test func resolveSelectsDraggedRangeTowardPreviousSubtitles() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let firstStartFrame = FrameClockSync.segmentFrameRange(for: first, fps: 30).lowerBound

        let selection = SubtitleSegmentSelectionActionState.resolve(
            from: [first, second, third],
            anchorSegmentID: third.id,
            translationX: -48,
            targetFrame: firstStartFrame,
            fps: 30
        )

        #expect(selection?.selectedSegmentIDs == [first.id, second.id, third.id])
        #expect(selection?.targetSegmentID == first.id)
        #expect(selection?.direction == .previous)
        #expect(selection?.allowsOverwrite == true)
    }

    @Test func resolveStopsAtLastCrossedSubtitleWhenTargetFrameIsInGap() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.2, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Third")
        let gapFrame = 90

        let selection = SubtitleSegmentSelectionActionState.resolve(
            from: [first, second, third],
            anchorSegmentID: first.id,
            translationX: 56,
            targetFrame: gapFrame,
            fps: 30
        )

        #expect(selection?.selectedSegmentIDs == [first.id, second.id])
        #expect(selection?.targetSegmentID == second.id)
        #expect(selection?.direction == .next)
    }

    @Test func resolveWithPreparedContextMatchesDirectResolve() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let subtitles = [first, second, third]
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(from: subtitles, fps: 30)
        let thirdStartFrame = FrameClockSync.segmentFrameRange(for: third, fps: 30).lowerBound

        let direct = SubtitleSegmentSelectionActionState.resolve(
            from: subtitles,
            anchorSegmentID: first.id,
            translationX: 48,
            targetFrame: thirdStartFrame,
            fps: 30
        )
        let prepared = SubtitleSegmentSelectionActionState.resolve(
            using: context,
            anchorSegmentID: first.id,
            translationX: 48,
            targetFrame: thirdStartFrame
        )

        #expect(prepared?.anchorSegmentID == direct?.anchorSegmentID)
        #expect(prepared?.selectedSegmentIDs == direct?.selectedSegmentIDs)
        #expect(prepared?.targetSegmentID == direct?.targetSegmentID)
        #expect(prepared?.direction == direct?.direction)
        #expect(prepared?.startFrame == direct?.startFrame)
        #expect(prepared?.endFrame == direct?.endFrame)
    }

    // MARK: - Phase 3 (A4 #9 올가미) range stepping

    private static func lassoFixture(rowCount: Int) -> ([SubtitleSegment], SubtitleSegmentSelectionActionState.ResolutionContext) {
        let rows = (0..<rowCount).map { offset in
            SubtitleSegment(
                index: offset + 1,
                start: Double(offset),
                end: Double(offset) + 0.8,
                text: "Row \(offset + 1)"
            )
        }
        return (rows, SubtitleSegmentSelectionActionState.ResolutionContext(from: rows, fps: 30))
    }

    /// The lasso special button seeds anchor→next; stepping forward has to keep
    /// growing the range one row at a time instead of staying a fixed pair.
    @Test func steppingForwardGrowsSeededLassoPairOneRowAtATime() {
        let (rows, context) = Self.lassoFixture(rowCount: 5)
        let seed = SubtitleSegmentSelectionActionState.resolve(
            using: context,
            anchorSegmentID: rows[0].id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: FrameClockSync.segmentFrameRange(for: rows[1], fps: 30).lowerBound
        )
        #expect(seed?.selectionCount == 2)

        let threeRows = seed?.steppingTarget(using: context, step: 1)
        #expect(threeRows?.selectedSegmentIDs == [rows[0].id, rows[1].id, rows[2].id])
        #expect(threeRows?.targetSegmentID == rows[2].id)
        #expect(threeRows?.direction == .next)
        #expect(threeRows?.allowsMerge == true)

        let fourRows = threeRows?.steppingTarget(using: context, step: 1)
        #expect(fourRows?.selectionCount == 4)
        #expect(fourRows?.startFrame == threeRows?.startFrame)
        #expect(
            fourRows?.endFrame
                == context.frameRanges[rows[3].id]?.endFrame
        )
    }

    /// Stepping back toward the anchor shrinks the range, collapses to the
    /// anchor alone, then flips to the other side (shift+arrow semantics).
    @Test func steppingBackwardShrinksToAnchorThenFlipsDirection() {
        let (rows, context) = Self.lassoFixture(rowCount: 5)
        let seed = SubtitleSegmentSelectionActionState.resolve(
            using: context,
            anchorSegmentID: rows[2].id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: FrameClockSync.segmentFrameRange(for: rows[3], fps: 30).lowerBound
        )
        #expect(seed?.selectedSegmentIDs == [rows[2].id, rows[3].id])

        let collapsed = seed?.steppingTarget(using: context, step: -1)
        #expect(collapsed?.selectedSegmentIDs == [rows[2].id])
        #expect(collapsed?.targetSegmentID == nil)
        #expect(collapsed?.direction == nil)
        #expect(collapsed?.allowsMerge == false)

        let flipped = collapsed?.steppingTarget(using: context, step: -1)
        #expect(flipped?.selectedSegmentIDs == [rows[1].id, rows[2].id])
        #expect(flipped?.targetSegmentID == rows[1].id)
        #expect(flipped?.direction == .previous)
        #expect(flipped?.anchorSegmentID == rows[2].id)
    }

    /// The popup's ◀ / ▶ steppers are disabled at the timeline edges, so the
    /// availability flags and the step itself must agree on the clamp.
    @Test func rangeStepAvailabilityClampsAtFirstAndLastRow() {
        let (rows, context) = Self.lassoFixture(rowCount: 3)
        let wholeTimeline = SubtitleSegmentSelectionActionState.resolve(
            using: context,
            anchorSegmentID: rows[0].id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: FrameClockSync.segmentFrameRange(for: rows[2], fps: 30).lowerBound
        )
        #expect(wholeTimeline?.selectionCount == 3)

        let availability = wholeTimeline?.rangeStepAvailability(using: context)
        #expect(availability?.canStepForward == false)
        #expect(availability?.canStepBackward == true)
        #expect(wholeTimeline?.steppingTarget(using: context, step: 1) == nil)
        #expect(wholeTimeline?.steppingTarget(using: context, step: 0) == nil)

        let anchoredAtLast = SubtitleSegmentSelectionActionState(
            anchorSegmentID: rows[2].id,
            selectedSegmentIDs: [rows[2].id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 0,
            endFrame: 1
        )
        let lastAvailability = anchoredAtLast.rangeStepAvailability(using: context)
        #expect(lastAvailability.canStepForward == false)
        #expect(lastAvailability.canStepBackward == true)

        let unknownAnchor = SubtitleSegmentSelectionActionState(
            anchorSegmentID: UUID(),
            selectedSegmentIDs: [],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 0,
            endFrame: 1
        )
        #expect(unknownAnchor.rangeStepAvailability(using: context) == .none)
    }

    /// The popup is keyed off the pending selection, so stepping must update it
    /// in place rather than mint a new identity and re-present the popup.
    @Test func steppingPreservesSelectionIdentity() {
        let (rows, context) = Self.lassoFixture(rowCount: 4)
        let seed = SubtitleSegmentSelectionActionState(
            anchorSegmentID: rows[0].id,
            selectedSegmentIDs: [rows[0].id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 0,
            endFrame: 1
        )

        let stepped = seed.steppingTarget(using: context, step: 1)
        #expect(stepped?.id == seed.id)
        #expect(stepped?.selectionCount == 2)
    }
}
