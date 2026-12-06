import Testing
@testable import Taption

struct SubtitleEditHistoryTests {
    @Test func navigationAnchorSurvivesEveryRegistrationShapeAndRepeatedRestore() throws {
        let before = [SubtitleSegment(index: 1, start: 1, end: 3, text: "A")]
        let after = [before[0].updatingText("B")]
        let anchor = SubtitleEditHistoryNavigationAnchor(frame: 45, fps: 30, selectedSubtitleID: before[0].id)
        for shape in 0..<3 {
            var history = SubtitleEditHistory()
            switch shape {
            case 0: history.registerChange(before: before, after: after, navigationAnchor: anchor)
            case 1: history.registerChange(before: before, after: after, beforeRange: 0..<1,
                                          afterRange: 0..<1, navigationAnchor: anchor)
            default: history.registerChange(before: before, beforeRange: 0..<1, inserted: after,
                                            navigationAnchor: anchor)
            }
            history = try JSONDecoder().decode(SubtitleEditHistory.self, from: JSONEncoder().encode(history))
            for _ in 0..<3 {
                #expect(history.undo(current: after, currentNLE: nil)?.navigationAnchor == anchor)
                #expect(history.redo(current: before, currentNLE: nil)?.navigationAnchor == anchor)
            }
            #expect(history.undoCount == 1 && history.redoCount == 0)
        }
    }

    @Test func oldHistoryWithoutNavigationMetadataStillRestores() throws {
        var history = SubtitleEditHistory()
        let before = [SubtitleSegment(index: 1, start: 1, end: 2, text: "A")]
        let after = [before[0].updatingText("B")]
        history.registerChange(before: before, after: after,
                               navigationAnchor: .init(frame: 35, fps: 30, selectedSubtitleID: before[0].id))
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(history)) as? [String: Any])
        var entries = try #require(object["undoEntries"] as? [[String: Any]])
        entries[0].removeValue(forKey: "navigationAnchor")
        object["undoEntries"] = entries
        var decoded = try JSONDecoder().decode(SubtitleEditHistory.self, from: JSONSerialization.data(withJSONObject: object))
        let undoResult = decoded.undo(current: after, currentNLE: nil)
        let restored = try #require(undoResult)
        #expect(restored.subtitles == before && restored.navigationAnchor == nil)
    }

    @Test func compositionFoldingPreservesTheOriginalNavigationAnchor() {
        let original = SubtitleSegment(index: 1, start: 1, end: 2, text: "소")
        let composing = original.updatingText("소설ㄱ")
        let final = original.updatingText("소설가")
        let anchor = SubtitleEditHistoryNavigationAnchor(frame: 35, fps: 30, selectedSubtitleID: original.id)
        var history = SubtitleEditHistory()
        history.registerChange(before: [original], after: [composing], navigationAnchor: anchor)
        history.setCompositionEntrySegmentID(original.id)
        let folded = history.foldTextEditIntoNewest(previousRow: composing, updatedRow: final)
        #expect(folded)
        let restored = history.undo(current: [final], currentNLE: nil)
        #expect(restored?.subtitles == [original] && restored?.navigationAnchor == anchor)
    }

    @Test func registerChangeStoresUndoSnapshot() {
        var history = SubtitleEditHistory(limit: 3)
        let before = SubtitleSegment.examples
        var after = before
        after[0] = after[0].updatingText("Changed")

        history.registerChange(before: before, after: after)

        #expect(history.canUndo == true)
        #expect(history.undo(current: after) == before)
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

    /// OPT927P242: a restore reports its bounded splice so the owner can skip
    /// a whole-document diff. Rows outside the ranges must be identical.
    @Test func undoAndRedoReportTheirBoundedReplacement() throws {
        var history = SubtitleEditHistory(limit: 3)
        let before = (0..<10).map {
            SubtitleSegment(index: $0 + 1, start: Double($0), end: Double($0) + 1, text: "row \($0)")
        }
        var after = before
        after.remove(at: 4)
        after.insert(SubtitleSegment(index: 5, start: 4, end: 4.5, text: "a"), at: 4)
        after.insert(SubtitleSegment(index: 6, start: 4.5, end: 5, text: "b"), at: 5)
        history.registerChange(before: before, after: after)

        let undoRestore = history.undo(current: after, currentNLE: nil)
        let undo = try #require(undoRestore)
        #expect(undo.subtitles == before)
        #expect(undo.changesSubtitles)
        #expect(undo.subtitleReplacement == SubtitleEditHistoryReplacement(currentRange: 4..<6, restoredRange: 4..<5))
        let undoRange = try #require(undo.subtitleReplacement)
        #expect(Array(after[..<undoRange.currentRange.lowerBound]) == Array(before[..<undoRange.restoredRange.lowerBound]))
        #expect(Array(after[undoRange.currentRange.upperBound...]) == Array(before[undoRange.restoredRange.upperBound...]))

        let redoRestore = history.redo(current: before, currentNLE: nil)
        let redo = try #require(redoRestore)
        #expect(redo.subtitles == after)
        #expect(redo.subtitleReplacement == SubtitleEditHistoryReplacement(currentRange: 4..<5, restoredRange: 4..<6))
    }

    @Test func registerChangeIgnoresEquivalentSnapshots() {
        var history = SubtitleEditHistory(limit: 3)

        history.registerChange(before: SubtitleSegment.examples, after: SubtitleSegment.examples)

        #expect(history.canUndo == false)
        #expect(history.undo(current: SubtitleSegment.examples) == nil)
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

        #expect(history.undo(current: fourth) == third)
        #expect(history.undo(current: third) == second)
        #expect(history.undo(current: second) == first)
        #expect(history.undo(current: first) == nil)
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

        #expect(history.undo(current: fourth) == third)
        #expect(history.undo(current: third) == second)
        #expect(history.undo(current: second) == nil)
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
        #expect(history.undo(current: before) == nil)
    }

    @Test func thousandRowTextEditStoresOnlyChangedRows() {
        let before = (0..<1_000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        var after = before
        after[500] = after[500].updatingText("Changed")
        var history = SubtitleEditHistory()

        history.registerChange(
            before: before,
            after: after,
            beforeRange: 500..<501,
            afterRange: 500..<501
        )

        #expect(history.storedSubtitleCount == 2)
        #expect(history.undo(current: after) == before)
        #expect(history.redo(current: before) == after)
    }

    @Test func structuralInsertionDeltaRoundTripsWithoutFullSnapshots() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let inserted = SubtitleSegment(index: 2, start: 1, end: 2, text: "Inserted")
        let last = SubtitleSegment(index: 3, start: 2, end: 3, text: "Last")
        let before = [first, last]
        let after = [first, inserted, last]
        var history = SubtitleEditHistory()

        history.registerChange(
            before: before,
            after: after,
            beforeRange: 1..<1,
            afterRange: 1..<2
        )

        #expect(history.storedSubtitleCount == 1)
        #expect(history.undo(current: after) == before)
        #expect(history.redo(current: before) == after)
    }

    @Test func exactInsertedRowsRoundTripWithoutPostEditDocument() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let replacement = SubtitleSegment(
            id: first.id,
            index: first.index,
            start: 0,
            end: 0.5,
            text: first.text
        )
        let inserted = SubtitleSegment(index: 2, start: 0.5, end: 1, text: "Second")
        let before = [first]
        let after = [replacement, inserted]
        var history = SubtitleEditHistory()

        history.registerChange(
            before: before,
            beforeRange: 0..<1,
            inserted: [replacement, inserted]
        )

        #expect(history.storedSubtitleCount == 3)
        #expect(history.undo(current: after) == before)
        #expect(history.redo(current: before) == after)
    }
    @Test func markerOnlyChangeUndoesAndRedoesTheMarkerDocument() {
        var history = SubtitleEditHistory()
        let subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "A")]
        let before: [TimelineMarker] = []
        let after = [TimelineMarker(id: "marker-1", frame: 30)]

        // Owner: marker add/remove is undoable. The subtitle splice is empty;
        // only the marker snapshots differ.
        history.registerChange(
            before: subtitles,
            after: subtitles,
            beforeMarkers: before,
            afterMarkers: after
        )
        #expect(history.canUndo)
        #expect(history.storedSubtitleCount == 0)

        let undone = history.undo(current: subtitles, currentNLE: nil)
        #expect(undone?.subtitles == subtitles)
        #expect(undone?.markers == before)

        let redone = history.redo(current: subtitles, currentNLE: nil)
        #expect(redone?.subtitles == subtitles)
        #expect(redone?.markers == after)
    }

    @Test func plainSubtitleChangeCarriesNoMarkerRestore() {
        var history = SubtitleEditHistory()
        let before = [SubtitleSegment(index: 1, start: 0, end: 1, text: "A")]
        let after = [SubtitleSegment(index: 1, start: 0, end: 1, text: "B")]

        history.registerChange(before: before, after: after)

        let undone = history.undo(current: after, currentNLE: nil)
        #expect(undone?.subtitles == before)
        // nil = leave the live marker document alone.
        #expect(undone?.markers == nil)
    }

    @Test func canvasSettingsChangeRoundTripsAsOneHistoryEntry() {
        var history = SubtitleEditHistory()
        let subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "A")]
        let before = VideoCanvasDisplaySettings.default
        var after = before
        after.fitMethod = .fill
        after.linkedScale = 1.25
        after.positionX = 0.2

        history.registerChange(
            before: subtitles,
            after: subtitles,
            beforeVideoCanvasDisplaySettings: before,
            afterVideoCanvasDisplaySettings: after
        )

        let undone = history.undo(current: subtitles, currentNLE: nil)
        #expect(undone?.subtitles == subtitles)
        #expect(undone?.videoCanvasDisplaySettings == before)
        let redone = history.redo(current: subtitles, currentNLE: nil)
        #expect(redone?.videoCanvasDisplaySettings == after)
    }

    @Test func legacyHistoryDecodesWithoutCanvasSnapshots() throws {
        var history = SubtitleEditHistory()
        let before = [SubtitleSegment(index: 1, start: 0, end: 1, text: "A")]
        let after = [SubtitleSegment(index: 1, start: 0, end: 1, text: "B")]
        history.registerChange(before: before, after: after)

        let data = try JSONEncoder().encode(history)
        let decoded = try JSONDecoder().decode(SubtitleEditHistory.self, from: data)
        let restore = decoded // keep the decoded value available for the round-trip assertion below
        var mutable = restore
        let undone = mutable.undo(current: after, currentNLE: nil)
        #expect(undone?.videoCanvasDisplaySettings == nil)
    }

    @Test func avatarStyleAndCueChoiceUndoRedoTogether() {
        var history = SubtitleEditHistory()
        let beforeSubtitles = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 2,
                text: "A",
                speaker: "00"
            )
        ]
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 20
            ),
            animationSeed: 71
        )
        let afterSubtitles = [
            beforeSubtitles[0].updatingSpeakerAvatarPerformance(
                performance,
                at: 0,
                visibleLineCount: 1
            )
        ]
        let beforeStyle = SubtitleStyleSettings()
        var afterStyle = beforeStyle
        afterStyle.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        afterStyle.setSpeakerAvatarPlaybackMode(.automatic, for: 0)

        history.registerChange(
            before: beforeSubtitles,
            after: afterSubtitles,
            beforeSubtitleStyle: beforeStyle,
            afterSubtitleStyle: afterStyle
        )

        let undone = history.undo(current: afterSubtitles, currentNLE: nil)
        #expect(undone?.subtitles == beforeSubtitles)
        #expect(undone?.subtitleStyle == beforeStyle)

        let redone = history.redo(current: beforeSubtitles, currentNLE: nil)
        #expect(redone?.subtitles == afterSubtitles)
        #expect(redone?.subtitleStyle == afterStyle)
    }

    @Test func translationTextEditIsOneEntryThatReversesOnUndoAndSurvivesCoding() throws {
        let subtitles = [SubtitleSegment(index: 1, start: 1, end: 2, text: "원문")]
        let edit = SubtitleTranslationTextEdit(
            trackID: UUID(),
            changes: [.init(cueID: subtitles[0].id, before: "old", after: "new")]
        )
        var history = SubtitleEditHistory()
        history.registerChange(
            before: subtitles, after: subtitles,
            translationTextEdit: SubtitleTranslationTextEdit(trackID: edit.trackID, changes: [])
        )
        #expect(!history.canUndo)
        history.registerChange(before: subtitles, after: subtitles, translationTextEdit: edit)
        #expect(history.undoCount == 1)
        history = try JSONDecoder().decode(SubtitleEditHistory.self, from: JSONEncoder().encode(history))

        let undoResult = history.undo(current: subtitles, currentNLE: nil)
        let undone = try #require(undoResult)
        #expect(undone.translationTextEdit == edit.reversed)
        #expect(undone.translationTextEdit?.changes.first?.after == "old")
        #expect(!undone.changesSubtitles && undone.subtitles == subtitles)
        let redoResult = history.redo(current: subtitles, currentNLE: nil)
        let redone = try #require(redoResult)
        #expect(redone.translationTextEdit == edit)
        #expect(!redone.changesSubtitles && redone.subtitles == subtitles)
        #expect(history.undoCount == 1 && history.redoCount == 0)
    }
}
