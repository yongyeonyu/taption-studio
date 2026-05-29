import Testing
@testable import iPadSubtitleEditor

struct SubtitleEditHistoryTests {
    @Test func registerChangeStoresUndoSnapshot() {
        var history = SubtitleEditHistory(limit: 3)
        let before = SubtitleSegment.examples
        var after = before
        after[0] = after[0].updatingText("Changed")

        history.registerChange(before: before, after: after)

        #expect(history.canUndo == true)
        #expect(history.undo() == before)
        #expect(history.canUndo == false)
    }

    @Test func undoAndRedoMoveSnapshotsBetweenStacks() {
        var history = SubtitleEditHistory(limit: 3)
        let first = [SubtitleSegment(index: 1, start: 0, end: 1, text: "First")]
        let second = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Second")]

        history.registerChange(before: first, after: second)

        #expect(history.undo(current: second) == first)
        #expect(history.canUndo == false)
        #expect(history.canRedo == true)
        #expect(history.redo(current: first) == second)
        #expect(history.canUndo == true)
        #expect(history.canRedo == false)
    }

    @Test func registerChangeIgnoresEquivalentSnapshots() {
        var history = SubtitleEditHistory(limit: 3)

        history.registerChange(before: SubtitleSegment.examples, after: SubtitleSegment.examples)

        #expect(history.canUndo == false)
        #expect(history.undo() == nil)
    }

    @Test func defaultHistoryKeepsFirstSnapshotAcrossManyEdits() {
        var history = SubtitleEditHistory()
        let first = [SubtitleSegment(index: 1, start: 0, end: 1, text: "First")]
        let second = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Second")]
        let third = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Third")]
        let fourth = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Fourth")]

        history.registerChange(before: first, after: second)
        history.registerChange(before: second, after: third)
        history.registerChange(before: third, after: fourth)

        #expect(history.undo() == third)
        #expect(history.undo() == second)
        #expect(history.undo() == first)
        #expect(history.undo() == nil)
    }

    @Test func historyRespectsLimitAndKeepsNewestSnapshots() {
        var history = SubtitleEditHistory(limit: 2)
        let first = [SubtitleSegment(index: 1, start: 0, end: 1, text: "First")]
        let second = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Second")]
        let third = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Third")]
        let fourth = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Fourth")]

        history.registerChange(before: first, after: second)
        history.registerChange(before: second, after: third)
        history.registerChange(before: third, after: fourth)

        #expect(history.undo() == third)
        #expect(history.undo() == second)
        #expect(history.undo() == nil)
    }

    @Test func resetClearsUndoSnapshots() {
        var history = SubtitleEditHistory()
        let before = SubtitleSegment.examples
        var after = before
        after[0] = after[0].updatingText("Changed")

        history.registerChange(before: before, after: after)
        _ = history.undo(current: after)
        history.reset()

        #expect(history.canUndo == false)
        #expect(history.canRedo == false)
        #expect(history.undo() == nil)
    }
}
