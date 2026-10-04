import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct WordCorrectionLearningCoordinatorTests {
    private func makeModel() -> ContentViewModel {
        let model = ContentViewModel(previewMode: true)
        model.subtitles = (0..<4).map { SubtitleSegment(index: $0 + 1,
            start: Double($0), end: Double($0 + 1), text: "a teh word") }
        return model
    }

    @Test func aiUnavailableKeepsSuggestionWithoutRegistering() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel()
        let owner = WordCorrectionLearningCoordinator(model: model, directory: directory,
            reviewer: { _, _, _, _ in false })
        owner.restore(.capture(model.subtitles, mediaIdentity: "source", generationID: UUID(), language: "en"))
        for index in 0..<3 {
            model.updateSubtitleText(for: model.subtitles[index].id, to: "a the word")
            owner.stage(model.subtitles[index])
            owner.commit(segmentID: model.subtitles[index].id)
            await owner.awaitPendingReview()
        }
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty)
        #expect(CorrectionSuggestionStore(directory: directory).load()
            .candidates(existingNote: .init(), language: "en").count == 1)
        #expect(model.subtitles[3].text == "a teh word")
    }

    @Test func approvedRegistrationAppliesNewRuleWithSingleUndo() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel()
        let owner = WordCorrectionLearningCoordinator(model: model, directory: directory,
            reviewer: { _, _, _, _ in true })
        owner.restore(.capture(model.subtitles, mediaIdentity: "source", generationID: UUID(), language: "en"))
        for index in 0..<3 {
            model.updateSubtitleText(for: model.subtitles[index].id, to: "a the word")
            owner.stage(model.subtitles[index])
            owner.commit(segmentID: model.subtitles[index].id)
            await owner.awaitPendingReview()
        }
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.count == 1)
        #expect(model.subtitles.allSatisfy { $0.text == "a the word" })
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[3].text == "a teh word")
        #expect(model.subtitles.prefix(3).allSatisfy { $0.text == "a the word" })
    }

    @Test func compositionAndStructuralChangeDoNotBecomeEvidence() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel()
        let owner = WordCorrectionLearningCoordinator(model: model, directory: directory,
            reviewer: { _, _, _, _ in true })
        owner.restore(.capture(model.subtitles, mediaIdentity: "source", generationID: UUID(), language: "en"))
        let id = model.subtitles[0].id
        model.updateSubtitleText(for: id, to: "a the word")
        owner.stage(model.subtitles[0])
        SubtitleTextCompositionState.update(segmentID: id, isComposing: true)
        owner.commit(segmentID: id)
        await owner.awaitPendingReview()
        #expect(CorrectionSuggestionStore(directory: directory).load().suggestions(minOccurrences: 1, existingNote: .init()).isEmpty)
        SubtitleTextCompositionState.update(segmentID: id, isComposing: false)
        owner.cancelPending() // Undo/project switch discards the pending human draft
        owner.commit(segmentID: id)
        await owner.awaitPendingReview()
        #expect(CorrectionSuggestionStore(directory: directory).load().suggestions(minOccurrences: 1, existingNote: .init()).isEmpty)
    }
}
