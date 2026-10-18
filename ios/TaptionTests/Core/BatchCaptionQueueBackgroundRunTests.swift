import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// QUE018: the owner's iPad log showed the running queue paused for good when
/// UIKit sent a memory warning while another video was being edited
/// (`caption_queue_pause` at 04:39:16.498 next to `application_memory_warning`).
/// The queue must survive editing another item, hiding the panel and system
/// pressure: pause as a system pause and resume on its own once pressure clears.
@MainActor
@Suite(.serialized)
struct BatchCaptionQueueBackgroundRunTests {
    @Test func memoryWarningPausesAsSystemPauseAndResumesWhenPressureClears() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        c.systemResumeCooldownSeconds = 0
        var conditions = BatchCaptionQueueSystemPausePolicy.Conditions(cacheSheddingLevel: 2, memoryPressureStage: "critical")
        c.systemResumeConditions = { conditions }
        var attempts = 0
        var firstStarted = false
        c.runner = { _, item, _ in
            attempts += 1
            if attempts == 1 {
                firstStarted = true
                try await Task.sleep(nanoseconds: 10_000_000_000)
            }
            var completed = item; completed.phase = .completed; return completed
        }
        c.start()
        try await Self.waitUntil { firstStarted }
        #expect(c.isRunning && c.isForegroundDocumentLocked == false)

        c.handleMemoryWarning()
        #expect(c.job.phase == .paused)
        #expect(c.systemPauseReason == .memoryPressure)
        #expect(c.message == BatchCaptionQueueStrings.systemPauseMemory)
        try await Self.waitUntil { !c.isStopping && !c.isRunning }
        // Pressure is still present: the queue must stay paused.
        c.attemptSystemResume()
        #expect(c.job.phase == .paused && !c.isRunning)
        #expect(c.systemResumeAttempts == 0)

        conditions = .init()
        c.attemptSystemResume()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(c.systemResumeAttempts == 0, "A completed run resets the automatic resume budget")
        #expect(c.systemPauseReason == nil)
        #expect(attempts == 3)
        #expect(c.job.items.allSatisfy { $0.phase == .completed })
        #expect(c.message == nil)
        await fixture.cleanup()
    }

    @Test func userPauseAndBackgroundPauseAreNotResumedAutomatically() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        c.systemResumeCooldownSeconds = 0
        c.systemResumeConditions = { .init() }
        var started = 0
        c.runner = { _, item, _ in
            started += 1
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return item
        }
        c.start()
        try await Self.waitUntil { started == 1 }
        c.pause()
        #expect(c.systemPauseReason == nil)
        try await Self.waitUntil { !c.isStopping }
        c.attemptSystemResume()
        #expect(c.job.phase == .paused && !c.isRunning && started == 1)

        c.start()
        try await Self.waitUntil { started == 2 }
        c.pause(systemInitiated: true, reason: .backgroundWithoutGPU)
        #expect(c.systemPauseReason == .backgroundWithoutGPU)
        #expect(c.message != BatchCaptionQueueStrings.systemPauseMemory)
        try await Self.waitUntil { !c.isStopping }
        c.attemptSystemResume()
        #expect(c.job.phase == .paused && !c.isRunning && started == 2)
        c.stop()
        try await Self.waitUntil { !c.isStopping }
        #expect(c.systemPauseReason == nil)
        await fixture.cleanup()
    }

    @Test func automaticResumeStopsAfterItsAttemptBudget() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        c.systemResumeCooldownSeconds = 0
        c.systemResumeConditions = { .init() }
        var started = 0
        c.runner = { _, item, _ in
            started += 1
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return item
        }
        c.start()
        try await Self.waitUntil { started == 1 }
        for attempt in 1...BatchCaptionQueueSystemPausePolicy.automaticResumeLimit {
            c.handleMemoryWarning()
            #expect(c.systemPauseReason == .memoryPressure)
            // The automatic resume starts in the same main-actor hop that
            // clears `isStopping`; observe the restarted runner instead.
            try await Self.waitUntil { started == attempt + 1 }
            #expect(c.systemResumeAttempts == attempt)
        }
        c.handleMemoryWarning()
        try await Self.waitUntil { !c.isStopping }
        c.attemptSystemResume()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(c.job.phase == .paused && started == BatchCaptionQueueSystemPausePolicy.automaticResumeLimit + 1)
        #expect(c.systemPauseReason == nil, "Exhausted budget leaves an ordinary pause for the user")
        c.stop()
        try await Self.waitUntil { !c.isStopping }
        await fixture.cleanup()
    }

    @Test func completedItemStaysEditableWhileAnotherItemIsGenerated() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let c = fixture.coordinator
        let completed = c.job.items[0]
        let pending = c.job.items[1]
        var running = false
        c.runner = { _, item, _ in
            running = true
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return item
        }
        c.start()
        try await Self.waitUntil { running && c.activeItemID == pending.id }
        #expect(c.isDocumentLocked && !c.canEditQueue)

        // Worker preview in front: everything is locked.
        c.followProcessingItem(pending.id, jobID: c.job.id)
        #expect(c.foregroundPresentation == .processingPreview(pending.id))
        #expect(c.isForegroundDocumentLocked)

        // The user opens the finished card: fully editable although the queue runs.
        c.didOpenForegroundItem(completed, jobID: c.job.id)
        #expect(c.foregroundItemID == completed.id)
        #expect(!c.isForegroundDocumentLocked)

        // The worker advances behind that document: it must not take the lock back.
        c.followProcessingItem(pending.id, jobID: c.job.id, presentsInEditor: false)
        #expect(c.foregroundPresentation == .item(completed.id))
        #expect(!c.isForegroundDocumentLocked)

        // Opening the item being generated locks completely; a raw ready card
        // stays editable (QSET019) so its menus remain enabled.
        c.didOpenForegroundItem(pending, jobID: c.job.id)
        #expect(c.isForegroundDocumentLocked)
        var ready = BatchCaptionQueueItem(source: .photos("ready"), displayName: "Ready.mov")
        ready.phase = .ready
        #expect(BatchCaptionQueueEditLockPolicy.isEditable(ready, isActiveItem: false))

        // The adapter's resolver outranks stale stored state.
        c.foregroundPresentationResolver = { _ in .none }
        #expect(!c.isForegroundDocumentLocked)
        c.foregroundPresentationResolver = { _ in .processingPreview(pending.id) }
        #expect(c.isForegroundDocumentLocked)
        c.foregroundPresentationResolver = nil
        c.didLeaveForegroundItem()
        #expect(c.foregroundPresentation == .none && !c.isForegroundDocumentLocked)
        c.stop()
        try await Self.waitUntil { !c.isStopping }
        await fixture.cleanup()
    }

    @Test func adapterResolverNeverLocksTheHomeScreenOrAnUnrelatedDocument() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let editor = ContentViewModel(previewMode: false)
        defer { editor.exitEditorSession() }
        let adapter = BatchCaptionQueueProcessingAdapter(model: editor, queue: c,
            translationRunner: { _ in .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:]) },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        let id = c.job.items[0].id
        #expect(editor.isHomeScreen)
        #expect(adapter.resolveForegroundPresentation(.processingPreview(id)) == .none)
        #expect(adapter.resolveForegroundPresentation(.item(id)) == .none)
        editor.selectedVideoURL = URL(fileURLWithPath: "/tmp/unrelated.mov")
        #expect(!editor.isHomeScreen)
        #expect(adapter.resolveForegroundPresentation(.processingPreview(id)) == .none,
                "No live preview owns this editor, so the worker's item is not in front")
        #expect(adapter.resolveForegroundPresentation(.item(id)) == .item(id),
                "Without an adapter-recorded open the coordinator's knowledge stands")
        #expect(adapter.resolveForegroundPresentation(.none) == .none)
        await fixture.cleanup()
    }

    private static func waitUntil(attempts: Int = 4_000, condition: @MainActor () -> Bool) async throws {
        for _ in 0..<attempts {
            if condition() { return }
            await Task.yield()
            try await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out waiting for coordinator state transition.")
        throw FixtureError.waitTimedOut
    }

    private enum FixtureError: Error { case waitTimedOut, restoreFailed }

    @MainActor
    private final class Fixture {
        let root: URL
        let store: BatchCaptionQueueStore
        let coordinator: BatchCaptionQueueCoordinator

        private init(root: URL, store: BatchCaptionQueueStore, coordinator: BatchCaptionQueueCoordinator) {
            self.root = root
            self.store = store
            self.coordinator = coordinator
        }

        static func settings() -> BatchCaptionQueueSettings {
            let defaults = TaptionProjectUserSettingsAsset.default
            var editor = EditorInterfaceSettings.factoryDefault
            editor.autoCaptionEnabled = true
            let project = TaptionProjectUserSettingsAsset(
                subtitleStyle: defaults.subtitleStyle,
                editorInterfaceSettings: editor,
                videoCanvasDisplaySettings: defaults.videoCanvasDisplaySettings,
                clipAnalysisPrecisionStep: defaults.clipAnalysisPrecisionStep,
                autoCutBoundaryDuringVADEnabled: defaults.autoCutBoundaryDuringVADEnabled,
                subtitleAutoSnapToCutEnabled: defaults.subtitleAutoSnapToCutEnabled,
                autoCaptionAlignsCutsAndGapsOnStart: defaults.autoCaptionAlignsCutsAndGapsOnStart,
                trackpadDetailSearchRate: defaults.trackpadDetailSearchRate,
                speakerDiarizationEngineID: defaults.speakerDiarizationEngineID
            )
            return BatchCaptionQueueSettings(project: project, audioPipeline: AudioEnhancementPipelineSettings(),
                applyAudioFilter: false, translation: .initial)
        }

        static func make(itemCount: Int, firstItemCompleted: Bool = false) async throws -> Fixture {
            let root = FileManager.default.temporaryDirectory
                .appendingPathComponent("batch-caption-background-run-\(UUID().uuidString)", isDirectory: true)
            let folder = root.appendingPathComponent("photos-output", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("store", isDirectory: true))
            var job = BatchCaptionQueueJob()
            job.settings = settings()
            job.photosOutputFolder = BatchCaptionQueueAccessReference(url: folder)
            job.items = (0..<itemCount).map { index in
                BatchCaptionQueueItem(source: .photos("mock-photo-\(index)"), displayName: "Clip-\(index).mov",
                    media: BatchCaptionQueueMediaInfo(duration: 5, fps: 30, width: 1920, height: 1080))
            }
            if firstItemCompleted, !job.items.isEmpty { job.items[0].phase = .completed }
            try await store.save(job)
            return Fixture(root: root, store: store, coordinator: try await restore(store: store))
        }

        static func restore(store: BatchCaptionQueueStore) async throws -> BatchCaptionQueueCoordinator {
            let storeRoot = await store.rootURL
            let project = storeRoot.deletingLastPathComponent().appendingPathComponent("project", isDirectory: true)
            try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
            let coordinator = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
                subtitleProjectDirectoryURL: project)
            await coordinator.restoreIfNeeded()
            guard coordinator.hasItems else { throw FixtureError.restoreFailed }
            return coordinator
        }

        func cleanup() async {
            coordinator.runner = nil
            for _ in 0..<4_000 {
                if !coordinator.isStopping && !coordinator.isRunning { break }
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(1))
            }
            try? FileManager.default.removeItem(at: root)
        }
    }
}
