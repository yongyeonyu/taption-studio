import Testing
@testable import iPadSubtitleEditor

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
}
