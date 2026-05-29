import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SubtitleSplitDraftStateTests {
    @Test func initialCursorFollowsFrameRatioByCharacter() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: "Hello world again"
        )

        let draft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: 60,
            fps: 30,
            previewRightSegmentID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        )

        #expect(draft.textParts.left == "Hello wor")
        #expect(draft.textParts.right == "ld again")
        #expect(draft.preview.splitFrame == 60)
        #expect(draft.preview.leftText == "Hello wor")
        #expect(draft.preview.rightText == "ld again")
    }

    @Test func updatingCursorRefreshesPreviewTextWithoutMovingSplitFrame() {
        let rightID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: "Hello world again"
        )
        let draft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: 60,
            fps: 30,
            previewRightSegmentID: rightID
        )

        let updated = draft.updatingTextCursor(5)

        #expect(updated.id == rightID)
        #expect(updated.segmentID == segment.id)
        #expect(updated.splitFrame == 60)
        #expect(updated.textParts == SubtitleTextSliceParts(left: "Hello", right: "world again"))
        #expect(updated.preview.previewRightSegmentID == rightID)
        #expect(updated.preview.leftText == "Hello")
        #expect(updated.preview.rightText == "world again")
    }
}
