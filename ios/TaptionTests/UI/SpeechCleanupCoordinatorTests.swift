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

    @Test func closingAFreshListKeepsTheSelectedCutsAsTimelineStripes() async throws {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        let coordinator = make(fake)
        coordinator.present()
        await coordinator.waitForDetection()
        let plan = try #require(coordinator.state?.selectedCutPlan)
        #expect(!plan.isEmpty)

        coordinator.dismiss()
        #expect(coordinator.state == nil)
        let marks = try #require(coordinator.timelineMarks)
        #expect(marks.ranges == plan)
        #expect(marks.visibleRanges(timelineRevision: 1, totalFrames: 600) == plan)
        // A changed timeline or length hides them: they would land on other frames.
        #expect(marks.visibleRanges(timelineRevision: 2, totalFrames: 600).isEmpty)
        #expect(marks.visibleRanges(timelineRevision: 1, totalFrames: 599).isEmpty)

        // Opening the popup again replaces them with the fresh search.
        coordinator.present()
        #expect(coordinator.timelineMarks == nil)
    }

    @Test func stripesAreNotKeptWithoutAFreshUnappliedSelection() async throws {
        let fake = Fake(.unavailable(.noMedia))
        fake.snapshotResult = .ready(input(revision: fake.revision))
        let coordinator = make(fake)

        // Nothing selected.
        coordinator.present()
        await coordinator.waitForDetection()
        coordinator.clearSelection()
        coordinator.dismiss()
        #expect(coordinator.timelineMarks == nil)

        // The document changed while the list was open.
        coordinator.present()
        await coordinator.waitForDetection()
        fake.revision = SpeechCleanupRevision(subtitles: 1, speech: 1, timeline: 2)
        coordinator.dismiss()
        #expect(coordinator.timelineMarks == nil)

        // Already cut.
        fake.snapshotResult = .ready(input(revision: fake.revision))
        coordinator.present()
        await coordinator.waitForDetection()
        await coordinator.applySelected()
        coordinator.dismiss()
        #expect(fake.appliedPlans.count == 1)
        #expect(coordinator.timelineMarks == nil)

        // Closed while still analyzing.
        coordinator.present()
        coordinator.dismiss()
        #expect(coordinator.timelineMarks == nil)
    }

    @Test func stripeRectsClampToTheViewportAndDropOffscreenRanges() throws {
        let layout = TimelineViewportLayout(
            viewportWidth: 200,
            contentWidth: 600,
            contentOffsetX: -100,
            playheadContentX: 200,
            playheadScreenX: 100,
            isPlayheadVisible: true
        )
        let transform = TimelineFrameXTransform(contentWidth: 600, totalFrames: 600)
        let rects = SpeechCleanupTimelineStripesView.viewportRects(
            ranges: [
                SpeechCleanupFrameRange(start: 0, end: 50),
                SpeechCleanupFrameRange(start: 120, end: 400),
                SpeechCleanupFrameRange(start: 450, end: 500)
            ],
            layout: layout,
            totalFrames: 600,
            height: 40
        )
        let rect = try #require(rects.first)
        #expect(rects.count == 1)
        #expect(abs(rect.minX - (transform.contentX(forFrame: 120) - 100)) < 0.001)
        #expect(rect.maxX == 200)
        #expect(rect.height == 40)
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
