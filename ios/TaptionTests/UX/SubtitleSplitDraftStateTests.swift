import Foundation
import Testing
@testable import Taption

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

    @Test func popupPlayheadDragMovesAndClampsSplitFrameWithoutChangingTextPartition() {
        let segment = SubtitleSegment(index: 0, start: 2, end: 6, text: "Hello world")
        let draft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: 90,
            fps: 30,
            previewRightSegmentID: UUID()
        )

        let moved = draft.updatingSplitFrame(
            150,
            segmentFrameRange: 60...180
        )
        #expect(moved.splitFrame == 150)
        #expect(moved.segmentID == draft.segmentID)
        #expect(moved.textCursor == draft.textCursor)
        #expect(moved.id == draft.id)
        #expect(draft.updatingSplitFrame(20, segmentFrameRange: 60...180).splitFrame == 60)
        #expect(draft.updatingSplitFrame(300, segmentFrameRange: 60...180).splitFrame == 180)
    }

    @Test func latestEditingTextSeedsSplitPreviewImmediately() {
        let segment = SubtitleSegment(index: 0, start: 0, end: 4, text: "Stale text")
        let draft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: 60,
            fps: 30,
            originalText: "Latest edited subtitle",
            previewRightSegmentID: UUID()
        )

        #expect(draft.originalText == "Latest edited subtitle")
        #expect(!draft.textParts.left.isEmpty)
        #expect(!draft.textParts.right.isEmpty)
        #expect(draft.preview.leftText == draft.textParts.left)
        #expect(draft.preview.rightText == draft.textParts.right)
        #expect(draft.splitFrame == 60)
    }

    @Test func splitPreviewKeepsAvatarChoiceOnBothTemporaryHalves() throws {
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .talking,
                tile: 7
            ),
            animationSeed: 99
        )
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: "Left and right",
            speaker: "00",
            speakerAvatarLinePerformances: [performance]
        )
        let preview = SubtitleSegmentSplitPreview(
            segmentID: segment.id,
            previewRightSegmentID: UUID(),
            splitFrame: 60,
            leftText: "Left",
            rightText: "and right"
        )
        let rows = SubtitleSegmentSplitPreview.rows(
            from: [segment],
            preview: preview,
            fps: 30
        )

        #expect(rows.count == 2)
        #expect(rows[0].speakerAvatarPerformance(at: 0) == performance.normalized)
        #expect(rows[1].speakerAvatarPerformance(at: 0) == performance.normalized)
    }
}
