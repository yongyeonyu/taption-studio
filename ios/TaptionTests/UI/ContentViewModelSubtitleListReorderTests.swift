import Foundation
import Testing
@testable import Taption

struct ContentViewModelSubtitleListReorderTests {
    // Owner Phase 5 I6: dropping an editor-list row commits through the shared
    // whole-move retime+reorder path (one undo step, status message).
    @Test func listReorderMovesCaptionToDroppedSlotAndUndoRestores() {
        let model = ContentViewModel(previewMode: false)
        let a = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let b = SubtitleSegment(index: 2, start: 1.5, end: 2.5, text: "B")
        let c = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "C")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let before = [a, b, c]
        model.subtitles = before

        // Drop A past the last caption → it lands after C.
        #expect(model.reorderSubtitleRowToListSlot(segmentID: a.id, dropIndex: 2))

        #expect(model.subtitles.filter { !$0.isGap }.map(\.text) == ["B", "C", "A"])
        let movedA = model.subtitles.first { $0.id == a.id }
        #expect(movedA.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30) } == 120...150)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit)

        model.undoSubtitleEdit()
        #expect(model.subtitles == before)
    }

    @Test func listReorderRejectsUnknownSegment() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 6, currentFrame: 0, totalFrames: 180,
            fps: 30, resolution: .zero, sourceName: "sample.mp4"
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "only")]
        // Single caption → nothing to reorder against.
        #expect(model.reorderSubtitleRowToListSlot(segmentID: model.subtitles[0].id, dropIndex: 1) == false)
        #expect(model.reorderSubtitleRowToListSlot(segmentID: UUID(), dropIndex: 0) == false)
    }
}
