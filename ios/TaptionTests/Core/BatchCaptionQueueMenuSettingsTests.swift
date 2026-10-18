import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// QSET019 owner report (iPad build 346): after opening one queue video the
/// Auto Caption, VAD, cut, speaker and translation menus were disabled, and a
/// menu Save only reached the open item. Opening a ready or completed card
/// must leave every menu enabled; the item being generated stays locked but
/// the queue still reports its running state. A Save becomes the queue's one
/// settings snapshot: unfinished cards use it, completed cards keep results.
@MainActor
@Suite(.serialized)
struct BatchCaptionQueueMenuSettingsTests {
    @Test func menusStayEnabledWithAReadyOrCompletedQueueItemOpen() async throws {
        let fixture = try await Fixture.make()
        let c = fixture.coordinator
        let completed = c.job.items[0]
        let ready = c.job.items[1]
        #expect(!c.isRunning && !c.isForegroundDocumentLocked)

        // Reproduction: a raw ready card without a project used to lock the
        // whole editor (the menu content's `.disabled` and its Save button).
        c.didOpenForegroundItem(ready, jobID: c.job.id)
        #expect(c.foregroundItemID == ready.id)
        #expect(!c.isForegroundDocumentLocked, "Menus must stay enabled for an opened ready card")

        c.didOpenForegroundItem(completed, jobID: c.job.id)
        #expect(!c.isForegroundDocumentLocked, "Menus must stay enabled for an opened completed card")

        for phase in [BatchCaptionQueueItemPhase.ready, .paused, .failed, .completed, .noSpeech] {
            var item = ready
            item.phase = phase
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(item, isActiveItem: false))
            #expect(BatchCaptionQueueEditLockPolicy.isEditable(item, isActiveItem: true) == phase.isSuccessful)
        }
        await fixture.cleanup()
    }

    @Test func generatingItemStaysLockedButTheMenuSeesTheRun() async throws {
        let fixture = try await Fixture.make()
        let c = fixture.coordinator
        let completed = c.job.items[0]
        let generating = c.job.items[1]
        var release = false
        var analyzing = false
        c.runner = { _, item, checkpoint in
            var current = item
            current.phase = .analyzing
            try await checkpoint(current)
            analyzing = true
            while !release { try await Task.sleep(nanoseconds: 2_000_000) }
            current.phase = .completed
            return current
        }
        c.start()
        try await Self.waitUntil { analyzing && c.activeItemID == generating.id }

        c.didOpenForegroundItem(c.job.items[1], jobID: c.job.id)
        #expect(c.isForegroundDocumentLocked, "The item being generated is fully locked")
        // The merged menu reads `batchCaptionQueueRunning` for its running
        // state and live Stop control, independent of the document lock.
        #expect(c.isRunning)

        c.didOpenForegroundItem(completed, jobID: c.job.id)
        #expect(!c.isForegroundDocumentLocked)
        let ready = c.job.items[2]
        c.didOpenForegroundItem(ready, jobID: c.job.id)
        #expect(!c.isForegroundDocumentLocked, "A card the worker has not reached stays editable")

        c.stop()
        release = true
        try await Self.waitUntil { !c.isStopping && !c.isRunning }
        await fixture.cleanup()
    }

    @Test func savedMenuSettingsBecomeTheQueueSnapshotAndPersist() async throws {
        let fixture = try await Fixture.make()
        let c = fixture.coordinator
        let before = c.job
        let saved = Fixture.settings(vadEnabled: false)
        let savedFingerprint = try saved.fingerprint()
        #expect(try before.settings?.fingerprint() != savedFingerprint, "The case must change the settings")

        #expect(c.adoptMenuSettings(saved))
        // Published synchronously, before the Save callback returns.
        #expect(try c.job.settings?.fingerprint() == savedFingerprint)
        #expect(c.job.items[1].settingsFingerprint == savedFingerprint)
        #expect(c.job.items[2].settingsFingerprint == savedFingerprint)
        // Completed card: results and provenance untouched.
        #expect(c.job.items[0] == before.items[0])

        var restored: BatchCaptionQueueJob?
        for _ in 0..<2_000 {
            restored = try await fixture.store.restore()
            if try restored?.settings?.fingerprint() == savedFingerprint { break }
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(try restored?.settings?.fingerprint() == savedFingerprint)
        #expect(restored?.items.first?.phase == .completed)
        await fixture.cleanup()
    }

    @Test func unstartedItemsUseTheNewSnapshotWhileTheQueueRuns() async throws {
        let fixture = try await Fixture.make()
        let c = fixture.coordinator
        let completedBefore = c.job.items[0]
        let first = c.job.items[1]
        let second = c.job.items[2]
        let original = try #require(try c.job.settings?.fingerprint())
        var seen: [UUID: String] = [:]
        var release = false
        c.runner = { job, item, checkpoint in
            seen[item.id] = try job.settings?.fingerprint()
            var current = item
            if item.id == first.id {
                current.phase = .analyzing
                try await checkpoint(current)
                while !release { try await Task.sleep(nanoseconds: 2_000_000) }
            }
            current.phase = .completed
            return current
        }
        c.start()
        try await Self.waitUntil { seen[first.id] != nil && c.activeItemID == first.id }

        let saved = Fixture.settings(vadEnabled: false)
        let savedFingerprint = try saved.fingerprint()
        #expect(c.adoptMenuSettings(saved))
        #expect(try c.job.settings?.fingerprint() == savedFingerprint)
        #expect(c.job.items[1].settingsFingerprint == original,
                "The item being generated keeps the snapshot it started with")
        #expect(c.job.items[2].settingsFingerprint == savedFingerprint)

        release = true
        try await Self.waitUntil { c.job.phase == .completed && !c.isRunning && !c.isStopping }
        #expect(seen[first.id] == original)
        #expect(seen[second.id] == savedFingerprint, "An unstarted card reads the saved snapshot")
        let completedAfter = try #require(c.job.allItems.first { $0.id == completedBefore.id })
        #expect(completedAfter.phase == .completed)
        #expect(completedAfter.settingsFingerprint == completedBefore.settingsFingerprint)
        #expect(completedAfter.artifactRevisionID == completedBefore.artifactRevisionID)
        await fixture.cleanup()
    }

    @Test func editorMenuSaveNotificationAdoptsIntoTheVisibleQueue() async throws {
        let fixture = try await Fixture.make()
        let c = fixture.coordinator
        let editor = ContentViewModel(previewMode: false)
        defer { editor.exitEditorSession() }
        let adapter = BatchCaptionQueueProcessingAdapter(model: editor, queue: c,
            translationRunner: { _ in .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:]) },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        let saved = Fixture.settings(vadEnabled: false)
        let savedFingerprint = try saved.fingerprint()
        c.latestSettings = { saved }
        let before = try c.job.settings?.fingerprint()

        // Another model's Save (for example the headless worker) is ignored.
        NotificationCenter.default.post(name: .taptionAutoCaptionMenuSettingsSaved, object: NSObject())
        #expect(try c.job.settings?.fingerprint() == before)

        NotificationCenter.default.post(name: .taptionAutoCaptionMenuSettingsSaved, object: editor)
        #expect(try c.job.settings?.fingerprint() == savedFingerprint)
        #expect(c.job.items[1].settingsFingerprint == savedFingerprint)
        withExtendedLifetime(adapter) {}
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

        static func settings(vadEnabled: Bool = true) -> BatchCaptionQueueSettings {
            let defaults = TaptionProjectUserSettingsAsset.default
            var editor = EditorInterfaceSettings.factoryDefault
            editor.autoCaptionEnabled = true
            editor.waveformVADEnabled = vadEnabled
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

        /// Item 0 completed (generated under the original snapshot), items 1-2 ready.
        static func make() async throws -> Fixture {
            let root = FileManager.default.temporaryDirectory
                .appendingPathComponent("batch-caption-menu-settings-\(UUID().uuidString)", isDirectory: true)
            let folder = root.appendingPathComponent("photos-output", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("store", isDirectory: true))
            var job = BatchCaptionQueueJob()
            let original = settings()
            job.settings = original
            job.photosOutputFolder = BatchCaptionQueueAccessReference(url: folder)
            job.items = (0..<3).map { index in
                BatchCaptionQueueItem(source: .photos("mock-photo-\(index)"), displayName: "Clip-\(index).mov",
                    media: BatchCaptionQueueMediaInfo(duration: 5, fps: 30, width: 1920, height: 1080))
            }
            job.items[0].phase = .completed
            job.items[0].settingsFingerprint = try original.fingerprint()
            try await store.save(job)
            let storeRoot = await store.rootURL
            let project = storeRoot.deletingLastPathComponent().appendingPathComponent("project", isDirectory: true)
            try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
            let coordinator = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
                subtitleProjectDirectoryURL: project)
            await coordinator.restoreIfNeeded()
            guard coordinator.hasItems else { throw FixtureError.restoreFailed }
            return Fixture(root: root, store: store, coordinator: coordinator)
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
