import Foundation
import Testing
@testable import Taption

struct SubtitleListReorderPolicyTests {
    private let a = UUID()
    private let b = UUID()
    private let c = UUID()

    private var rows: [SubtitleListReorderPolicy.Row] {
        [
            SubtitleListReorderPolicy.Row(id: a, startFrame: 0, endFrame: 30),
            SubtitleListReorderPolicy.Row(id: b, startFrame: 40, endFrame: 70),
            SubtitleListReorderPolicy.Row(id: c, startFrame: 80, endFrame: 110)
        ]
    }

    @Test func targetFrameTakesTheStartOfTheDisplacedNeighbour() {
        // Dragging A: others are B (40) and C (80).
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: a, dropIndex: 0) == 40)
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: a, dropIndex: 1) == 80)
        // Dropping past the last caption appends after C.
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: a, dropIndex: 2) == 110)
    }

    @Test func targetFrameForLastCaptionDroppedAtFrontUsesFirstNeighbourStart() {
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: c, dropIndex: 0) == 0)
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: c, dropIndex: 1) == 40)
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: c, dropIndex: 2) == 70)
    }

    @Test func indexIsClampedAndUnknownRowsRejected() {
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: a, dropIndex: 99) == 110)
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: a, dropIndex: -5) == 40)
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: rows, draggedID: UUID(), dropIndex: 1) == nil)
        #expect(SubtitleListReorderPolicy.targetStartFrame(orderedRows: [rows[0]], draggedID: a, dropIndex: 1) == nil)
    }

    @Test func currentIndexReflectsStartFrameOrder() {
        #expect(SubtitleListReorderPolicy.currentIndex(orderedRows: rows, draggedID: a) == 0)
        #expect(SubtitleListReorderPolicy.currentIndex(orderedRows: rows, draggedID: c) == 2)
    }

    @Test func translationDropIndexStepsByRowHeightAndClamps() {
        // Dragging row 0 down ~1.5 rows rounds to +2, clamped to the last slot.
        #expect(SubtitleListReorderPolicy.dropIndex(currentIndex: 0, translationHeight: 90, estimatedRowHeight: 60, rowCount: 3) == 2)
        // A tiny nudge stays in place.
        #expect(SubtitleListReorderPolicy.dropIndex(currentIndex: 1, translationHeight: 10, estimatedRowHeight: 60, rowCount: 3) == 1)
        // Dragging up past the top clamps to 0.
        #expect(SubtitleListReorderPolicy.dropIndex(currentIndex: 1, translationHeight: -300, estimatedRowHeight: 60, rowCount: 3) == 0)
    }
}
