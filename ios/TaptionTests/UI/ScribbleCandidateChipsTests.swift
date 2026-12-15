import Foundation
import Testing
import UIKit
@testable import Taption
import TaptionSubtitlePolicy

@MainActor
struct ScribbleCandidateChipsTests {
    @Test func mergesCandidatesInPencilSourcePriorityOrderAndCapsAtThree() async throws {
        let segmentID = UUID()
        let text = "오늘은 피날리어 써요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "피날리어").location,
                in: text
            )
        )
        let coordinator = ScribbleCandidateChipsCoordinator(
            debounceNanoseconds: 0,
            wordSuggestionProvider: { _, _, _ in ["파이널리어", "FINALiER"] },
            pastCorrectionsProvider: { _, _ in ["파이널라이어"] }
        )

        coordinator.schedule(
            ScribbleCandidateChipsRequest(
                segmentID: segmentID,
                sourceText: text,
                sourceRevision: 5,
                wordRange: range,
                anchorScreenRect: CGRect(x: 40, y: 120, width: 64, height: 22),
                glossaryCandidates: ["FINALiER"],
                cloudCandidates: ["파이널리"],
                rawScribbleText: "피날리어"
            )
        )
        await coordinator.waitForScheduledTask()

        let session = try #require(coordinator.session)
        #expect(session.segmentID == segmentID)
        #expect(session.originalWord == "피날리어")
        // Priority: glossary ("FINALiER") → on-device ("파이널리어", duplicate dropped)
        // → user past correction ("파이널라이어"), capped at 3.
        #expect(session.chips == ["FINALiER", "파이널리어", "파이널라이어"])
    }

    @Test func publishesOnDeviceProofreadingChipAndReplacesWordWithOneEdit() async throws {
        let segmentID = UUID()
        let text = "이렇게 하면 되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "되요").location,
                in: text
            )
        )
        let coordinator = ScribbleCandidateChipsCoordinator(
            debounceNanoseconds: 0,
            pastCorrectionsProvider: { _, _ in [] }
        )

        coordinator.schedule(
            ScribbleCandidateChipsRequest(
                segmentID: segmentID,
                sourceText: text,
                sourceRevision: 3,
                wordRange: range,
                anchorScreenRect: CGRect(x: 20, y: 100, width: 44, height: 20)
            )
        )
        await coordinator.waitForScheduledTask()

        let session = try #require(coordinator.session)
        #expect(session.chips.contains("돼요"))

        let replacement = try #require(
            coordinator.wordReplacement("돼요", currentRevision: 3, currentText: text)
        )
        #expect(replacement.segmentID == segmentID)
        #expect(replacement.replacedText == "이렇게 하면 돼요")
    }

    @Test func staleRevisionOrChangedTextRefusesReplacement() async throws {
        let segmentID = UUID()
        let text = "이렇게 하면 되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "되요").location,
                in: text
            )
        )
        let coordinator = ScribbleCandidateChipsCoordinator(
            debounceNanoseconds: 0,
            wordSuggestionProvider: { _, _, _ in ["돼요"] },
            pastCorrectionsProvider: { _, _ in [] }
        )

        coordinator.schedule(
            ScribbleCandidateChipsRequest(
                segmentID: segmentID,
                sourceText: text,
                sourceRevision: 10,
                wordRange: range,
                anchorScreenRect: .zero
            )
        )
        await coordinator.waitForScheduledTask()
        #expect(coordinator.session != nil)

        // Stale revision is refused.
        #expect(coordinator.wordReplacement("돼요", currentRevision: 11, currentText: text) == nil)
        // Changed text is refused.
        #expect(coordinator.wordReplacement("돼요", currentRevision: 10, currentText: "다른 문장") == nil)
        // Unlisted chip is refused.
        #expect(coordinator.wordReplacement("임의단어", currentRevision: 10, currentText: text) == nil)
    }

    @Test func invalidateCancelsPendingDebounceAndClearsSession() async throws {
        let segmentID = UUID()
        let text = "이렇게 하면 되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "되요").location,
                in: text
            )
        )
        let coordinator = ScribbleCandidateChipsCoordinator(
            debounceNanoseconds: 250_000_000,
            wordSuggestionProvider: { _, _, _ in ["돼요"] },
            pastCorrectionsProvider: { _, _ in [] }
        )

        coordinator.schedule(
            ScribbleCandidateChipsRequest(
                segmentID: segmentID,
                sourceText: text,
                sourceRevision: 4,
                wordRange: range,
                anchorScreenRect: .zero
            )
        )
        // Cancel before debounce completes.
        coordinator.invalidate(segmentID: segmentID, sourceText: "이렇게 하면 돼요")
        await coordinator.waitForScheduledTask()
        #expect(coordinator.session == nil)
    }

    @Test func defaultPastCorrectionsMatchesEnabledRulesForLanguage() {
        let note = WordCorrectionNote(rules: [
            WordCorrectionRule(from: "유투브", to: "유튜브", scopeLanguage: "kor", enabled: true),
            WordCorrectionRule(from: "유투브", to: "비활성", scopeLanguage: "kor", enabled: false),
            WordCorrectionRule(from: "유투브", to: "영어용", scopeLanguage: "eng", enabled: true),
            WordCorrectionRule(from: "FINALIER", to: "FINALiER", caseSensitive: false, enabled: true)
        ])

        #expect(
            ScribbleCandidateChipsCoordinator.defaultPastCorrections(
                for: "유투브",
                language: "ko",
                note: note
            ) == ["유튜브"]
        )
        #expect(
            ScribbleCandidateChipsCoordinator.defaultPastCorrections(
                for: "finalier",
                language: "en",
                note: note
            ) == ["FINALiER"]
        )
    }

    @Test func placementKeepsBarInsidePanelAboveOrBelowWord() {
        let panel = CGRect(x: 0, y: 0, width: 380, height: 400)
        // Plenty of room above → placed above.
        let above = ScribbleCandidateChipsPlacement.resolve(
            panelFrame: panel,
            anchorScreenRect: CGRect(x: 150, y: 180, width: 60, height: 24)
        )
        #expect(above.y < 180)
        #expect(above.x >= ScribbleCandidateChipsPlacement.margin)
        #expect(above.x + above.maxWidth <= panel.width - ScribbleCandidateChipsPlacement.margin)

        // Near top edge → flips below protected text rect.
        let below = ScribbleCandidateChipsPlacement.resolve(
            panelFrame: panel,
            anchorScreenRect: CGRect(x: 10, y: 12, width: 60, height: 24)
        )
        #expect(below.y >= 36)
        #expect(below.x == ScribbleCandidateChipsPlacement.margin)
    }

    @Test func acceptingChipAppliesThroughContentViewModelWithOneUndoStep() async throws {
        let model = ContentViewModel()
        let segment = SubtitleSegment(index: 1, start: 0, end: 2, text: "이렇게 하면 되요")
        model.subtitles = [segment]
        let revision = 1

        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (segment.text as NSString).range(of: "되요").location,
                in: segment.text
            )
        )
        let coordinator = ScribbleCandidateChipsCoordinator(
            debounceNanoseconds: 0,
            pastCorrectionsProvider: { _, _ in [] }
        )
        coordinator.schedule(
            ScribbleCandidateChipsRequest(
                segmentID: segment.id,
                sourceText: segment.text,
                sourceRevision: revision,
                wordRange: range,
                anchorScreenRect: .zero
            )
        )
        await coordinator.waitForScheduledTask()

        let replacement = try #require(
            coordinator.wordReplacement("돼요", currentRevision: revision, currentText: segment.text)
        )
        model.updateSubtitleText(for: replacement.segmentID, to: replacement.replacedText)

        #expect(model.subtitles.first?.text == "이렇게 하면 돼요")
        #expect(model.canUndoSubtitleEdit)
        model.undoSubtitleEdit()
        #expect(model.subtitles.first?.text == "이렇게 하면 되요")
    }
}
