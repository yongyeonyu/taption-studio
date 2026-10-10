import Foundation
import Testing
@testable import Taption

struct SubtitleEditHistoryFocusResolverTests {
    @Test func movedSubtitleFocusLandsInTheRestoredRangeNotBetweenBothPositions() {
        let original = SubtitleSegment(index: 1, start: 2, end: 4, text: "Moved")
        let moved = original.updatingTiming(start: 20, end: 22)
        let redo = SubtitleEditHistoryFocusResolver.resolve(before: [original], after: [moved], fps: 30,
            totalFrames: 900, preferredSelectedSubtitleID: original.id, preferredFrame: 75)
        let undo = SubtitleEditHistoryFocusResolver.resolve(before: [moved], after: [original], fps: 30,
            totalFrames: 900, preferredSelectedSubtitleID: original.id, preferredFrame: 75)
        #expect(redo?.frame == 600 && redo?.selectedSubtitleID == original.id)
        #expect(undo?.frame == 75 && undo?.selectedSubtitleID == original.id)
    }

    @Test func silenceOnlyHistoryStillHasAnExactFocusTarget() {
        let gap = SubtitleSegment(index: 1, start: 2, end: 4, text: "", isGap: true)
        let moved = gap.updatingTiming(start: 10, end: 12)
        let target = SubtitleEditHistoryFocusResolver.resolve(before: [gap], after: [moved], fps: 30,
            totalFrames: 900, preferredSelectedSubtitleID: gap.id)
        #expect(target?.frame == 300 && target?.selectedSubtitleID == gap.id)
    }

    @Test func batchChangeKeepsFocusInsideThePreferredRestoredSubtitle() {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let last = SubtitleSegment(index: 2, start: 50, end: 52, text: "Last")
        let target = SubtitleEditHistoryFocusResolver.resolve(before: [first, last],
            after: [first.updatingText("A"), last.updatingText("B")], fps: 30, totalFrames: 1800,
            preferredSelectedSubtitleID: last.id)
        #expect(target?.frame == 1500 && target?.selectedSubtitleID == last.id)
        #expect(SubtitleEditHistoryFocusResolver.resolve(before: [first], after: [first.updatingIndex(9)],
            fps: 30, totalFrames: 1800) == nil)
    }

    @Test func resolveFocusForTextEditPrefersChangedSegmentOverCurrentSelection() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1.2, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.4, end: 2.4, text: "Second")
        let editedFirst = first.updatingText("Edited first")

        let target = SubtitleEditHistoryFocusResolver.resolve(
            before: [first, second],
            after: [editedFirst, second],
            fps: 30,
            totalFrames: 90,
            preferredSelectedSubtitleID: second.id
        )

        let expectedRange = FrameClockSync.segmentFrameRange(for: editedFirst, fps: 30)
        #expect(target?.selectedSubtitleID == first.id)
        #expect(target.map { expectedRange.contains($0.frame) } == true)
    }

    @Test func resolveFocusForDeletedSegmentIgnoresTrailingIndexShift() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1.0, text: "First")
        let deleted = SubtitleSegment(index: 2, start: 1.2, end: 2.0, text: "Deleted")
        let trailingBefore = SubtitleSegment(index: 3, start: 2.2, end: 3.0, text: "Trailing")
        let trailingAfter = trailingBefore.updatingIndex(2)

        let target = SubtitleEditHistoryFocusResolver.resolve(
            before: [first, deleted, trailingBefore],
            after: [first, trailingAfter],
            fps: 30,
            totalFrames: 120
        )

        let deletedRange = FrameClockSync.segmentFrameRange(for: deleted, fps: 30)
        #expect(target.map { deletedRange.contains($0.frame) } == true)
        // The removed position is empty; do not highlight an unrelated row
        // whose time is different from the playhead. The app may supply a
        // projected silence row covering this position after restoration.
        #expect(target?.selectedSubtitleID == nil)
    }
}
