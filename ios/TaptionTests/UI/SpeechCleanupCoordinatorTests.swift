import Foundation
import Testing
import TaptionSpeechPolicy
@testable import Taption

@MainActor
struct SpeechCleanupCoordinatorTests {
    private final class Fake {
        var revision = SpeechCleanupRevision(subtitles: 1, speech: 1, timeline: 1)
        var snapshotResult: SpeechCleanupSnapshotResult
        var appliedPlans: [[SpeechCleanupFrameRange]] = []
        var undoCalls = 0
        var applyResult = SpeechCleanupApplyResult.applied(removedFrames: 0)

        init(_ result: SpeechCleanupSnapshotResult) { snapshotResult = result }
    }

    /// 30 fps, 20 s. A filler-only cue at 0..30, speech 30..120, a long
    /// silence until 300, speech 300..600.
    private func input(revision: SpeechCleanupRevision) -> SpeechCleanupInput {
        SpeechCleanupInput(
            cues: [
                SpeechCleanupCue(id: UUID(), range: SpeechCleanupFrameRange(start: 0, end: 30), text: "음..."),
                SpeechCleanupCue(id: UUID(), range: SpeechCleanupFrameRange(start: 30, end: 120), text: "오늘은 편집 얘기")
            ],
            speechRegions: [
                SpeechCleanupFrameRange(start: 30, end: 120),
                SpeechCleanupFrameRange(start: 300, end: 600)
            ],
            totalFrames: 600,
            fps: 30,
            revision: revision
        )
    }

    private func make(_ fake: Fake) -> SpeechCleanupCoordinator {
        let coordinator = SpeechCleanupCoordinator()
        coordinator.dependencies = SpeechCleanupCoordinator.Dependencies(
            snapshot: { fake.snapshotResult },
            currentRevision: { fake.revision },
            applyCutPlan: { plan in
                fake.appliedPlans.append(plan)
                return fake.applyResult
            },
            undo: {
                fake.undoCalls += 1
                return true
            }
        )
        return coordinator
    }

    @Test func detectionPreselectsOnlyCutCandidates() async throws {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        let coordinator = make(fake)
        coordinator.present()
        #expect(coordinator.state?.phase == .analyzing)
        await coordinator.waitForDetection()

        let state = try #require(coordinator.state)
        #expect(state.phase == .ready)
        let kinds = Set(state.candidates.map(\.kind))
        #expect(kinds.contains(.fillerCue))
        #expect(kinds.contains(.longSilence))
        #expect(state.selectedCandidates.allSatisfy { $0.kind.isCutSuggested })
        #expect(state.selectedCandidates.count == state.candidates.filter { $0.kind.isCutSuggested }.count)
    }

    @Test func scrubSelectsOnlyCandidatesItCoversByThirtyPercent() async throws {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        let coordinator = make(fake)
        coordinator.present()
        await coordinator.waitForDetection()
        coordinator.clearSelection()
        #expect(coordinator.state?.selectedIDs.isEmpty == true)

        let silence = try #require(coordinator.state?.candidates.first { $0.kind == .longSilence })
        let filler = try #require(coordinator.state?.candidates.first { $0.kind == .fillerCue })
        // Covers half of the silence and none of the filler cue.
        let middle = silence.range.start + silence.range.length / 4
        coordinator.scrub(SpeechCleanupFrameRange(start: middle, end: middle + silence.range.length / 2))
        #expect(coordinator.state?.selectedIDs == [silence.id])

        // A sliver (10 %) of the filler cue does not select it.
        coordinator.scrub(SpeechCleanupFrameRange(start: filler.range.end - 3, end: filler.range.end))
        #expect(coordinator.state?.selectedIDs == [silence.id])
    }

    @Test func applySendsTheMergedPlanOnce() async throws {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        fake.applyResult = .applied(removedFrames: 200)
        let coordinator = make(fake)
        coordinator.present()
        await coordinator.waitForDetection()
        let expected = try #require(coordinator.state?.selectedCutPlan)

        await coordinator.applySelected()
        #expect(fake.appliedPlans == [expected])
        #expect(coordinator.state?.phase == .applied(rangeCount: expected.count, removedFrames: 200))

        coordinator.undoLastApply()
        #expect(fake.undoCalls == 1)
    }

    @Test func changedDocumentMakesTheListStaleAndNothingIsCut() async throws {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        let coordinator = make(fake)
        coordinator.present()
        await coordinator.waitForDetection()

        // The user edited a subtitle after the search.
        fake.revision = SpeechCleanupRevision(subtitles: 2, speech: 1, timeline: 1)
        await coordinator.applySelected()
        #expect(fake.appliedPlans.isEmpty)
        #expect(coordinator.state?.phase == .stale)
    }

    @Test func refusedApplyReportsFailureAndDismissDropsLateDetection() async {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        fake.applyResult = .refused
        let coordinator = make(fake)
        coordinator.present()
        await coordinator.waitForDetection()
        await coordinator.applySelected()
        #expect(coordinator.state?.phase == .failed)

        coordinator.present()
        coordinator.dismiss()
        await coordinator.waitForDetection()
        #expect(coordinator.state == nil)
    }

    @Test func unavailableSnapshotShowsReasonWithoutDetection() {
        let fake = Fake(.unavailable(.speechDetectionMissing))
        let coordinator = make(fake)
        coordinator.present()
        #expect(coordinator.state?.unavailable == .speechDetectionMissing)
        #expect(coordinator.state?.isSelectable == false)
    }

    /// iPad run 5 showed "(2) of (2) 2 · (4.0) s to cut": the replacement
    /// keys lacked braces, so the placeholders' braces stayed on screen.
    @Test func summaryAndAppliedCopyFillEveryPlaceholder() {
        for language in [AppUILocalization(language: .english), AppUILocalization(language: .korean)] {
            let summary = SpeechCleanupView.summaryText(selected: 2, total: 3, seconds: 4, localization: language)
            let applied = SpeechCleanupView.appliedText(count: 2, seconds: 4, localization: language)
            for text in [summary, applied] {
                #expect(!text.contains("{") && !text.contains("}"), "\(text)")
                #expect(!text.contains("(2)") && !text.contains("(3)"), "\(text)")
            }
        }
        #expect(SpeechCleanupView.summaryText(selected: 2, total: 3, seconds: 4, localization: .english)
            == "2 of 3 selected · \(SpeechCleanupView.secondsText(4)) s to cut")
        #expect(SpeechCleanupView.appliedText(count: 2, seconds: 4, localization: .english)
            == "Cut 2 ranges (\(SpeechCleanupView.secondsText(4)) s).")
    }

    @Test func stripMapsADragSpanToCoveringFrames() {
        let frames = SpeechCleanupStrip.frames(100...200, total: 600, width: 400)
        #expect(frames == SpeechCleanupFrameRange(start: 150, end: 300))
    }
}
