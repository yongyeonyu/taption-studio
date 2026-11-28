import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// REVFIX1128: data-loss findings 1 and 5 of
/// `ios/Reports/REVIEW1128/result.md`.
extension ContentViewModelTests {
    private func makeAutosaveModel(
        recorder: AutomationEventRecorder,
        store: LocalAISSProjectStore,
        fixture: String
    ) -> (ContentViewModel, SubtitleSegment) {
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: store,
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = fixture
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "\(fixture).mov"
        )
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Initial line")
        model.subtitles = [subtitle]
        model.resetSubtitleSaveBaseline()
        return (model, subtitle)
    }

    private func savedReasons(_ recorder: AutomationEventRecorder) -> [AutomationLogValue?] {
        recorder.events.filter { $0.0 == "fcpxml_project_saved" }.map { $0.1["reason"] }
    }

    /// Finding 1: the owner made app-background the automatic save point, but
    /// the editing-session guard also stopped that save. Edits typed in
    /// editing mode were lost if iOS ended the app in the background.
    @Test func backgroundSavesWhileTheSubtitleEditingSessionIsActive() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let (model, subtitle) = makeAutosaveModel(
            recorder: recorder, store: localProject.store, fixture: "revfix-background-editing"
        )

        model.setSubtitleEditingSessionActive(true)
        model.updateSubtitleText(for: subtitle.id, to: "Typed in editing mode")
        await waitForViewModelTasks()
        #expect(savedReasons(recorder).isEmpty)

        // Any other trigger still waits for the editing session to end.
        await model.runInstantDurableAutosave(
            reason: ContentViewModel.SubtitleAutosaveTrigger.debounce.rawValue
        )
        #expect(savedReasons(recorder).isEmpty)

        await model.runInstantDurableAutosave(
            reason: ContentViewModel.SubtitleAutosaveTrigger.background.rawValue
        )
        await waitForViewModelTasks(until: { !savedReasons(recorder).isEmpty })

        #expect(savedReasons(recorder) == [.string("background")])
        #expect(!model.hasAutosaveEligibleEditChanges)
        #expect(model.isSubtitleEditingSessionActive)
    }

    @Test func onlyBackgroundBypassesTheEditingSessionHold() {
        let policy = SubtitleAutosaveDebouncePolicy.self
        #expect(policy.allowsDurableAutosave(reason: "background", isSubtitleEditingSessionActive: true))
        #expect(!policy.allowsDurableAutosave(reason: "debounce", isSubtitleEditingSessionActive: true))
        #expect(!policy.allowsDurableAutosave(reason: "edit_mode_exit", isSubtitleEditingSessionActive: true))
        #expect(policy.allowsDurableAutosave(reason: "debounce", isSubtitleEditingSessionActive: false))
    }

    /// Finding 5: a save request that arrives while another save is in flight
    /// is coalesced. With the mid-editing debounce off (the default) the
    /// re-run did nothing, so the edit stayed in memory only.
    @Test func aSaveRequestCoalescedBehindAnInFlightSaveRunsAfterIt() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let (model, subtitle) = makeAutosaveModel(
            recorder: recorder, store: localProject.store, fixture: "revfix-coalesced-rerun"
        )

        // A first save is in flight (its snapshot is already captured).
        let firstRequest = model.instantAutosaveCoalescing.requestSave()
        #expect(firstRequest == .run)
        model.updateSubtitleText(for: subtitle.id, to: "Edit made during the first save")
        // The background request coalesces behind it and returns at once.
        await model.runInstantDurableAutosave(
            reason: ContentViewModel.SubtitleAutosaveTrigger.background.rawValue
        )
        #expect(savedReasons(recorder).isEmpty)
        #expect(model.instantAutosavePendingRerunReason == "background")

        // The first save finishes: the pending request must run now.
        let hasPendingRerun = model.instantAutosaveCoalescing.finishSave()
        #expect(hasPendingRerun)
        let reason = try #require(model.instantAutosavePendingRerunReason)
        model.instantAutosavePendingRerunReason = nil
        await model.rerunCoalescedDurableAutosave(reason: reason)
        await waitForViewModelTasks(until: { !savedReasons(recorder).isEmpty })

        #expect(savedReasons(recorder) == [.string("background")])
        #expect(!model.hasAutosaveEligibleEditChanges)
    }

    /// Finding 7: a finished Noise Filter result is the only change. It was
    /// not autosave-eligible, so the background save did nothing.
    @Test func anInstalledAudioEnhancementResultAloneIsSavedInTheBackground() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let (model, _) = makeAutosaveModel(
            recorder: recorder, store: localProject.store, fixture: "revfix-enhancement-only"
        )
        #expect(!model.hasAutosaveEligibleEditChanges)

        // What a finished run sets after the working-set install.
        model.hasUnpublishedAudioEnhancementAsset = true
        #expect(model.hasAutosaveEligibleEditChanges)

        await model.runInstantDurableAutosave(
            reason: ContentViewModel.SubtitleAutosaveTrigger.background.rawValue
        )
        await waitForViewModelTasks(until: { !savedReasons(recorder).isEmpty })

        #expect(savedReasons(recorder) == [.string("background")])
        #expect(!model.hasUnpublishedAudioEnhancementAsset)
        #expect(!model.hasAutosaveEligibleEditChanges)
    }
}
