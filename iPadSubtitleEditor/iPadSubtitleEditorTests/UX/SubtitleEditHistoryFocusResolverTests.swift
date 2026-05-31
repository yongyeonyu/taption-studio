import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SubtitleEditHistoryFocusResolverTests {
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
        #expect(target?.selectedSubtitleID == trailingBefore.id)
    }
}
