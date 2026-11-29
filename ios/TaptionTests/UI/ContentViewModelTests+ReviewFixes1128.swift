import CoreGraphics
import Foundation
import Testing
import UIKit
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

    /// Finding 12: the conversion-cache lookup is awaited without a cancel
    /// check. A task cancelled during it (another video picked, editor left)
    /// still raised the old video's conversion prompt.
    @Test func aCancelledCompatibilityOpenRaisesNoPromptAfterTheCacheLookup() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("REVFIX12-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        // Matroska signature plus a VP9 CodecID: routes to the conversion prompt.
        let url = directory.appendingPathComponent("stale.mkv")
        var bytes = Data([0x1A, 0x45, 0xDF, 0xA3])
        bytes.append(Data(repeating: 0, count: 64))
        bytes.append(Data("V_VP9".utf8))
        bytes.append(Data(repeating: 0, count: 64))
        try bytes.write(to: url)

        let recorder = AutomationEventRecorder()
        func open(cancelling: Bool) async -> ContentViewModel {
            let model = ContentViewModel(
                previewMode: false,
                automationLogger: { event, fields in recorder.append(event, fields: fields) }
            )
            MediaCompatibilityOpenTestSeams.bypassesAV1Prompt = false
            MediaCompatibilityOpenTestSeams.cacheLookupDidFinish = cancelling
                ? { $0.mediaOpenPreparationTask?.cancel() }
                : nil
            defer {
                MediaCompatibilityOpenTestSeams.bypassesAV1Prompt = nil
                MediaCompatibilityOpenTestSeams.cacheLookupDidFinish = nil
            }
            model.loadVideoDirectlyIfAllowed(from: url, displayName: "stale.mkv", skipAV1Prompt: false)
            await model.mediaOpenPreparationTask?.value
            return model
        }

        // Control: without a cancel the same file raises the prompt.
        let control = await open(cancelling: false)
        #expect(control.av1TranscodingPrompt != nil)

        let cancelled = await open(cancelling: true)
        #expect(cancelled.av1TranscodingPrompt == nil)
        #expect(recorder.events.filter { $0.0 == "av1_transcode_prompt_presented" }.count == 1)
    }

    /// REVFIX1128 #19: the background assertion began inside the new Task
    /// (after the scene-phase handler returned), had no expiration handler,
    /// and ended at once when the background request coalesced into a save
    /// already in flight, leaving that save unprotected.
    @Test func theBackgroundAssertionCoversTheInFlightSaveAndEndsOnce() async {
        var nextID = 9_000
        var began: [UIBackgroundTaskIdentifier] = []
        var ended: [UIBackgroundTaskIdentifier] = []
        var expirations: [UIBackgroundTaskIdentifier: @MainActor () -> Void] = [:]
        BackgroundAutosaveAssertion.testBegin = { _, expiration in
            nextID += 1
            let id = UIBackgroundTaskIdentifier(rawValue: nextID)
            began.append(id)
            expirations[id] = expiration
            return id
        }
        BackgroundAutosaveAssertion.testEnd = { ended.append($0) }
        defer {
            BackgroundAutosaveAssertion.testBegin = nil
            BackgroundAutosaveAssertion.testEnd = nil
        }

        let model = ContentViewModel(previewMode: true)
        // Another save is already writing when the app leaves the foreground.
        #expect(model.instantAutosaveCoalescing.requestSave() == .run)
        let beganBefore = began.count
        model.prepareForBackgroundEnergySaving()
        // Begun before the handler returned.
        #expect(began.count == beganBefore + 1)
        let mine = began[beganBefore]
        for _ in 0..<50 { await Task.yield() }
        #expect(!ended.contains(mine), "ended while the in-flight save was still writing")

        _ = model.instantAutosaveCoalescing.finishSave()
        model.instantAutosaveIdleSignal.signalIdle()
        await model.subtitleAutosaveTask?.value
        #expect(ended.filter { $0 == mine }.count == 1)

        // Expiration ends a second assertion once; the later finish adds nothing.
        #expect(model.instantAutosaveCoalescing.requestSave() == .run)
        model.prepareForBackgroundEnergySaving()
        let second = began[began.count - 1]
        expirations[second]?()
        #expect(ended.filter { $0 == second }.count == 1)
        _ = model.instantAutosaveCoalescing.finishSave()
        model.instantAutosaveIdleSignal.signalIdle()
        await model.subtitleAutosaveTask?.value
        #expect(ended.filter { $0 == second }.count == 1)
    }

    /// REVFIX1128 #6: the only cross-await guard of the durable save was the
    /// deletion generation. A save suspended in its video lookup while the
    /// editor session was torn down resumed and published the emptied
    /// session as a new generation of the old project.
    @Test func aSaveSuspendedAcrossEditorExitDoesNotPublishTheEmptiedSession() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer {
            FCPXMLSaveTestSeams.videoDidResolve = nil
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let (model, subtitle) = makeAutosaveModel(
            recorder: recorder, store: localProject.store, fixture: "revfix-save-across-exit"
        )
        model.updateSubtitleText(for: subtitle.id, to: "Saved before exit")
        let firstSaved = await model.saveProjectAsFCPXML(
            to: model.fcpxmlProjectSaveURL(), reason: "debounce", silent: true
        )
        #expect(firstSaved)
        let projectURL = try #require(model.loadedAISSProjectURL)
        let headBefore = try #require(FinalierProjectStore.lightHead(of: projectURL)?.generation)

        model.updateSubtitleText(for: subtitle.id, to: "Edited again")
        FCPXMLSaveTestSeams.videoDidResolve = { model in
            FCPXMLSaveTestSeams.videoDidResolve = nil
            model.exitEditorSession()
        }
        let saved = await model.saveProjectAsFCPXML(
            to: projectURL, reason: "debounce", silent: true
        )

        #expect(!saved)
        #expect(FinalierProjectStore.lightHead(of: projectURL)?.generation == headBefore)
    }
}
