import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionPartialReRecognitionPolicyTests {
    private func row(
        _ start: TimeInterval,
        _ end: TimeInterval,
        text: String = "row",
        state: WhisperRecognitionDraftState = .stableDraft
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: UUID(),
            start: start,
            end: end,
            text: text,
            state: state,
            sourceWindowID: nil
        )
    }

    // MARK: - Scope resolution

    @Test func fromTimeResolvesToPlayheadThroughEnd() {
        let request = WhisperRecognitionPartialReRecognitionRequest(scope: .fromTime(5))
        #expect(request.resolvedRange(mediaDuration: 20) == 5...20)
    }

    @Test func fromTimeClampsNegativeToZero() {
        let request = WhisperRecognitionPartialReRecognitionRequest(scope: .fromTime(-3))
        #expect(request.resolvedRange(mediaDuration: 20) == 0...20)
    }

    @Test func fromTimeBeyondEndCollapsesToNil() {
        let request = WhisperRecognitionPartialReRecognitionRequest(scope: .fromTime(25))
        #expect(request.resolvedRange(mediaDuration: 20) == nil)
    }

    @Test func explicitRangeIsClamped() {
        let request = WhisperRecognitionPartialReRecognitionRequest(scope: .range(start: -1, end: 100))
        #expect(request.resolvedRange(mediaDuration: 20) == 0...20)
    }

    @Test func invertedRangeCollapsesToNil() {
        let request = WhisperRecognitionPartialReRecognitionRequest(scope: .range(start: 8, end: 3))
        #expect(request.resolvedRange(mediaDuration: 20) == nil)
    }

    // MARK: - Assembly

    @Test func replacesInRangeRowsAndKeepsOutsideRows() {
        let existing = [
            row(0, 2, text: "before"),
            row(5, 7, text: "stale"),
            row(18, 20, text: "after"),
        ]
        let fresh = [row(5, 7, text: "fresh")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: existing,
            freshRows: fresh,
            range: 4...8,
            preservesUserEdits: true
        )
        #expect(result.removedRowCount == 1)
        #expect(result.insertedRowCount == 1)
        #expect(result.finalRows.map(\.text) == ["before", "fresh", "after"])
    }

    @Test func preservesUserEditsInRangeAndDropsCollidingFresh() {
        let existing = [row(5, 7, text: "mine", state: .userEdited)]
        let fresh = [row(5, 7, text: "override")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: existing,
            freshRows: fresh,
            range: 4...8,
            preservesUserEdits: true
        )
        #expect(result.removedRowCount == 0)
        #expect(result.insertedRowCount == 0)
        #expect(result.finalRows.map(\.text) == ["mine"])
    }

    @Test func preservesUserEditWhenFreshRowOnlyPartiallyOverlaps() {
        let existing = [row(5, 7, text: "mine", state: .userEdited)]
        let fresh = [row(6.5, 8.5, text: "partial override")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: existing,
            freshRows: fresh,
            range: 4...9,
            preservesUserEdits: true
        )
        #expect(result.removedRowCount == 0)
        #expect(result.insertedRowCount == 0)
        #expect(result.finalRows.map(\.text) == ["mine"])
    }

    @Test func keepsOutsideRowUntouchedWhenFreshRowCrossesRangeBoundary() {
        let existing = [row(8, 10, text: "outside")]
        let fresh = [row(7, 9, text: "crosses boundary")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: existing,
            freshRows: fresh,
            range: 4...8,
            preservesUserEdits: true
        )
        #expect(result.removedRowCount == 0)
        #expect(result.insertedRowCount == 0)
        #expect(result.finalRows.map(\.text) == ["outside"])
    }

    @Test func overwritesUserEditsWhenNotPreserving() {
        let existing = [row(5, 7, text: "mine", state: .userEdited)]
        let fresh = [row(5, 7, text: "override")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: existing,
            freshRows: fresh,
            range: 4...8,
            preservesUserEdits: false
        )
        #expect(result.removedRowCount == 1)
        #expect(result.insertedRowCount == 1)
        #expect(result.finalRows.map(\.text) == ["override"])
    }

    @Test func dropsEmptyFreshRows() {
        let fresh = [row(5, 7, text: "   ")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: [row(5, 7, text: "stale")],
            freshRows: fresh,
            range: 4...8,
            preservesUserEdits: true
        )
        #expect(result.insertedRowCount == 0)
        #expect(result.finalRows.isEmpty)
    }

    @Test func finalRowsAreSortedByTime() {
        let existing = [row(0, 2, text: "a")]
        let fresh = [row(9, 10, text: "late"), row(5, 6, text: "early")]
        let result = WhisperRecognitionPartialReRecognitionAssemblyPolicy.assemble(
            existingRows: existing,
            freshRows: fresh,
            range: 4...12,
            preservesUserEdits: true
        )
        #expect(result.finalRows.map(\.text) == ["a", "early", "late"])
    }
}
