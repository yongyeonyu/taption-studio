import Foundation
import Testing
@testable import Taption

// CMP-001 Find and Replace and CMP-002 text clean-up share one mutation seam,
// `ContentViewModel.applySubtitleBulkTextEdits`.
extension ContentViewModelTests {
    private func bulkEditDocument(count: Int) -> [SubtitleSegment] {
        (0..<count).map { offset in
            SubtitleSegment(
                index: offset + 1,
                start: TimeInterval(offset) * 2,
                end: TimeInterval(offset) * 2 + 1.5,
                text: "Line \(offset) hello world",
                speaker: offset.isMultiple(of: 2) ? "S1" : "S2",
                speakerLineAssignments: [offset.isMultiple(of: 2) ? "S1" : "S2"],
                source: "bulk-fixture"
            )
        }
    }

    @Test func findReplaceAllAcrossAThousandCuesIsOneUndoWithIdenticalFramesIDsAndSpeakers() throws {
        let model = ContentViewModel(previewMode: true)
        let original = bulkEditDocument(count: 1000)
        model.subtitles = original
        let undoBefore = model.subtitleUndoCount

        let plan = try SubtitleEditorSearchPolicy.replacementPlan(
            query: "hello",
            replacement: "goodbye",
            in: model.subtitles
        ).get()
        #expect(plan.entries.count == 1000)
        let outcome = model.applySubtitleBulkTextEdits(plan.edits, kind: .findReplace)

        #expect(outcome == SubtitleBulkTextEditOutcome(appliedCount: 1000, skippedCount: 0))
        #expect(model.subtitles.count == 1000)
        for (before, after) in zip(original, model.subtitles) {
            #expect(after.id == before.id)
            #expect(after.index == before.index)
            #expect(after.start == before.start)
            #expect(after.end == before.end)
            #expect(after.speaker == before.speaker)
            #expect(after.speakerLineAssignments == before.speakerLineAssignments)
            #expect(after.source == before.source)
            #expect(after.text == before.text.replacingOccurrences(of: "hello", with: "goodbye"))
        }
        #expect(model.subtitleUndoCount == undoBefore + 1)
        #expect(!model.suppressCorrectionSuggestionRecording)

        // One Undo restores every cue; a second Undo has nothing left to touch.
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == original)
        #expect(model.subtitleUndoCount == undoBefore)
        let afterFirstUndo = model.subtitles
        #expect(!model.undoSubtitleEdit())
        #expect(model.subtitles == afterFirstUndo)

        // Redo brings the whole replacement back in one step.
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.allSatisfy { $0.text.hasSuffix("goodbye world") })
    }

    @Test func replaceOneRewritesOnlyThatCueAndKeepsTheOtherMatches() throws {
        let model = ContentViewModel(previewMode: true)
        let original = bulkEditDocument(count: 5)
        model.subtitles = original
        let plan = try SubtitleEditorSearchPolicy.replacementPlan(
            query: "hello",
            replacement: "bye",
            in: model.subtitles,
            onlyCueIDs: [original[2].id]
        ).get()

        let outcome = model.applySubtitleBulkTextEdits(plan.edits, kind: .findReplace)

        #expect(outcome.appliedCount == 1)
        #expect(model.subtitles[2].text == "Line 2 bye world")
        for offset in [0, 1, 3, 4] {
            #expect(model.subtitles[offset] == original[offset])
        }
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "hello", in: model.subtitles)
                .map(\.displayNumber) == [1, 2, 4, 5]
        )
    }

    @Test func cueEditedAfterThePlanIsSkippedNotOverwritten() throws {
        let model = ContentViewModel(previewMode: true)
        let original = bulkEditDocument(count: 4)
        model.subtitles = original
        let plan = try SubtitleEditorSearchPolicy.replacementPlan(
            query: "hello",
            replacement: "bye",
            in: model.subtitles
        ).get()

        // The user (or a background merge) edits cue 2 after the plan was made.
        model.updateSubtitleText(for: original[1].id, to: "Typed meanwhile")
        let undoAfterManualEdit = model.subtitleUndoCount
        let outcome = model.applySubtitleBulkTextEdits(plan.edits, kind: .findReplace)

        #expect(outcome == SubtitleBulkTextEditOutcome(appliedCount: 3, skippedCount: 1))
        #expect(model.subtitles[1].text == "Typed meanwhile")
        #expect(model.subtitles[0].text == "Line 0 bye world")
        #expect(model.subtitles[2].text == "Line 2 bye world")
        #expect(model.subtitles[3].text == "Line 3 bye world")
        #expect(model.subtitleUndoCount == undoAfterManualEdit + 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == "Typed meanwhile")
        #expect(model.subtitles[0].text == original[0].text)
    }

    @Test func gapComposingUnknownAndRepeatedCuesAreSkippedAtApply() {
        let model = ContentViewModel(previewMode: true)
        let gap = SubtitleSegment(index: 1, start: 0, end: 1, text: "hello gap", isGap: true)
        let composing = SubtitleSegment(index: 2, start: 1, end: 2, text: "hello composing")
        let normal = SubtitleSegment(index: 3, start: 2, end: 3, text: "hello normal")
        model.subtitles = [gap, composing, normal]
        SubtitleTextCompositionState.update(segmentID: composing.id, isComposing: true)
        defer { SubtitleTextCompositionState.update(segmentID: composing.id, isComposing: false) }

        let outcome = model.applySubtitleBulkTextEdits(
            [
                SubtitleBulkTextEdit(id: gap.id, beforeText: gap.text, afterText: "bye gap"),
                SubtitleBulkTextEdit(id: composing.id, beforeText: composing.text, afterText: "bye composing"),
                SubtitleBulkTextEdit(id: UUID(), beforeText: "hello", afterText: "bye"),
                SubtitleBulkTextEdit(id: normal.id, beforeText: normal.text, afterText: "bye normal"),
                SubtitleBulkTextEdit(id: normal.id, beforeText: normal.text, afterText: "bye again")
            ],
            kind: .findReplace
        )

        #expect(outcome == SubtitleBulkTextEditOutcome(appliedCount: 1, skippedCount: 4))
        #expect(model.subtitles[0] == gap)
        #expect(model.subtitles[1] == composing)
        #expect(model.subtitles[2].text == "bye normal")
    }

    @Test func editsThatCannotApplyPublishNothingAndRegisterNoUndo() {
        let model = ContentViewModel(previewMode: true)
        let original = bulkEditDocument(count: 3)
        model.subtitles = original
        let undoBefore = model.subtitleUndoCount
        let revisionBefore = model.subtitleSourceRevision

        let outcome = model.applySubtitleBulkTextEdits(
            [
                SubtitleBulkTextEdit(id: original[0].id, beforeText: "stale", afterText: "x"),
                SubtitleBulkTextEdit(id: original[1].id, beforeText: original[1].text, afterText: original[1].text)
            ],
            kind: .textCleanup
        )

        #expect(outcome == SubtitleBulkTextEditOutcome(appliedCount: 0, skippedCount: 2))
        #expect(model.subtitles == original)
        #expect(model.subtitleUndoCount == undoBefore)
        #expect(model.subtitleSourceRevision == revisionBefore)
        #expect(model.applySubtitleBulkTextEdits([], kind: .findReplace) == .none)
    }

    @Test func bulkTextEditIsNotCorrectionLearningEvidence() throws {
        let model = ContentViewModel(previewMode: true)
        let original = bulkEditDocument(count: 3)
        model.subtitles = original
        let baseline = WordCorrectionRecognitionBaseline.capture(
            original,
            mediaIdentity: "bulk-edit-fixture",
            generationID: UUID(),
            language: "en",
            fps: 30
        )
        model.wordCorrectionLearning.restore(baseline)
        func pendingCount() -> Int {
            let pending = Mirror(reflecting: model.wordCorrectionLearning).children
                .first { $0.label == "pending" }?.value as? [UUID: String]
            return pending?.count ?? -1
        }

        // Positive control: an ordinary human text edit does stage evidence.
        model.updateSubtitleText(for: original[0].id, to: "Line 0 hello planet")
        #expect(pendingCount() == 1)
        model.wordCorrectionLearning.cancelPending()
        #expect(pendingCount() == 0)

        let plan = try SubtitleEditorSearchPolicy.replacementPlan(
            query: "world",
            replacement: "planet",
            in: model.subtitles
        ).get()
        #expect(model.applySubtitleBulkTextEdits(plan.edits, kind: .findReplace).appliedCount == 2)
        #expect(pendingCount() == 0)

        let hygiene = SubtitleSegment(index: 9, start: 40, end: 41, text: "spaced   out ")
        model.subtitles.append(hygiene)
        model.wordCorrectionLearning.restore(
            WordCorrectionRecognitionBaseline.capture(
                model.subtitles,
                mediaIdentity: "bulk-edit-fixture",
                generationID: UUID(),
                language: "en",
                fps: 30
            )
        )
        let proposals = SubtitleTextHygienePolicy.propose(
            in: model.subtitles,
            rules: SubtitleTextHygieneRule.defaultEnabled
        )
        #expect(model.applySubtitleBulkTextEdits(proposals.map(\.edit), kind: .textCleanup).appliedCount == 1)
        #expect(pendingCount() == 0)
    }

    @Test func textCleanupAppliesOnlyCheckedRowsAsOneUndoStep() {
        let model = ContentViewModel(previewMode: true)
        let rows = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "first  row ", speaker: "S1"),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "second   row", speaker: "S2"),
            SubtitleSegment(index: 3, start: 4, end: 5, text: "  third row", speaker: "S1"),
            SubtitleSegment(index: 4, start: 6, end: 7, text: "clean row", speaker: "S2")
        ]
        model.subtitles = rows
        let proposals = SubtitleTextHygienePolicy.propose(
            in: model.subtitles,
            rules: SubtitleTextHygieneRule.defaultEnabled
        )
        #expect(proposals.map(\.displayNumber) == [1, 2, 3])
        let undoBefore = model.subtitleUndoCount

        // The user unchecks row 2; only rows 1 and 3 are applied.
        let checked = proposals.filter { $0.id != rows[1].id }
        let outcome = model.applySubtitleBulkTextEdits(checked.map(\.edit), kind: .textCleanup)

        #expect(outcome == SubtitleBulkTextEditOutcome(appliedCount: 2, skippedCount: 0))
        #expect(model.subtitles.map(\.text) == ["first row", "second   row", "third row", "clean row"])
        #expect(model.subtitles.map(\.id) == rows.map(\.id))
        #expect(model.subtitles.map(\.start) == rows.map(\.start))
        #expect(model.subtitles.map(\.end) == rows.map(\.end))
        #expect(model.subtitles.map(\.speaker) == rows.map(\.speaker))
        #expect(model.subtitleUndoCount == undoBefore + 1)
        // The unchecked row is still proposed, so a second run offers only it.
        #expect(
            SubtitleTextHygienePolicy.propose(
                in: model.subtitles,
                rules: SubtitleTextHygieneRule.defaultEnabled
            ).map(\.displayNumber) == [2]
        )
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == rows)
        #expect(!model.undoSubtitleEdit())
    }
}
