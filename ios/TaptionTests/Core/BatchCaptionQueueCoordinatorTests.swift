import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import SwiftUI
import UIKit
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueCoordinatorTests {
    @Test func footerRendersCurrentFileRangeInPortraitAndLandscape() async throws {
        let fixture = try await Fixture.make(itemCount: 1, firstItemName: "DJI_20260619150746_0075_D.MP4")
        let c = fixture.coordinator
        var rendered = 0
        c.runner = { _, item, _ in
            let context = try #require(c.activityContext)
            c.reportActivity(.recognizing, context: context, range: .init(start: 30, end: 60))
            for portrait in [false, true] {
                let footer = BatchCaptionQueueStatusLogView(queue: c, isPortraitMode: portrait,
                    layout: BottomMenuStatusPresentation.standardLayout, fallback: { Text("Unexpected fallback") })
                    .environment(\.appUILocalization, AppUILocalization(language: .korean))
                    .frame(width: portrait ? 320 : 420, height: 90)
                let renderer = ImageRenderer(content: footer)
                let image = try #require(renderer.uiImage)
                #expect(image.size.width == (portrait ? 320 : 420))
                #expect(image.size.height == 90)
                if let png = image.pngData() {
                    let directory = ProcessInfo.processInfo.environment["QLG014N457_SNAPSHOT_ROOT"]
                        .map { URL(fileURLWithPath: $0, isDirectory: true) }
                        ?? FileManager.default.temporaryDirectory.appendingPathComponent("QLG014N457", isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    try png.write(to: directory.appendingPathComponent(portrait ? "footer-portrait.png" : "footer-landscape.png"))
                }
                rendered += 1
            }
            var complete = item; complete.phase = .completed; return complete
        }
        c.start()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(rendered == 2)
        await fixture.cleanup()
    }

    @Test func footerActivityRejectsPriorRetryAndPreviousFileContexts() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        var old: BatchCaptionQueueActivity.Context?
        var attempts = 0
        c.runner = { _, item, _ in
            attempts += 1
            let context = try #require(c.activityContext)
            c.reportActivity(.recognizing, context: context, range: .init(start: 30, end: 60))
            #expect(c.activity?.filename == item.displayName)
            #expect(c.activity?.position == (item.id == c.job.items[0].id ? 1 : 2))
            if let old {
                let before = c.activity
                c.reportActivity(.loadingModel, context: old)
                #expect(c.activity == before)
            } else { old = context }
            if attempts == 1 { throw QueueRunnerError.expectedFailure }
            var completed = item; completed.phase = .completed; return completed
        }
        c.start()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(attempts == 3)
        #expect(c.activity?.filename == "Clip-1.mov")
        #expect(c.activity?.operation == .completed)
        let before = c.activity
        c.reportActivity(.recognizing, context: try #require(old), range: .init(start: 400, end: 500))
        #expect(c.activity == before)
        await fixture.cleanup()
    }

    @Test func pausedOrDismissedQueueRejectsLateActivity() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        var context: BatchCaptionQueueActivity.Context?
        c.runner = { _, item, _ in
            context = c.activityContext
            c.reportActivity(.vad, context: try #require(context), fraction: 0.25)
            try await Task.sleep(nanoseconds: 5_000_000_000)
            return item
        }
        c.start()
        try await Self.waitUntil { context != nil }
        c.pause()
        #expect(c.activity?.operation == .paused)
        c.reportActivity(.recognizing, context: try #require(context), range: .init(start: 1, end: 2))
        #expect(c.activity?.operation == .paused)
        try await Self.waitUntil { !c.isStopping }
        c.stop()
        c.reportActivity(.vad, context: try #require(context), fraction: 0.9)
        #expect(c.activity == nil)
        await fixture.cleanup()
    }

    @Test func automaticRetryReusesCheckpointRejectsOldAttemptAndThenAdvances() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        let firstID = c.job.items[0].id
        let revision = c.job.items[0].artifactRevisionID
        var calls: [UUID] = []
        var oldCheckpoint: BatchCaptionQueueCoordinator.Checkpoint?
        c.runner = { _, item, checkpoint in
            calls.append(item.id)
            if calls.count == 1 {
                oldCheckpoint = checkpoint
                var partial = item
                partial.phase = .analyzing
                partial.completedStages = [.vad]
                try await checkpoint(partial)
                throw BatchCaptionQueueStageFailure(stage: .autoCaption, reason: "first_failure", detail: "First failure")
            }
            if item.id == firstID {
                #expect(item.automaticRetryCount == 1)
                #expect(item.automaticRetryFailure?.reason == "first_failure")
                #expect(item.completedStages == [.vad] && item.artifactRevisionID == revision)
                var stale = item
                stale.completedStages = [.translation]
                let old = try #require(oldCheckpoint)
                do {
                    try await old(stale)
                    Issue.record("The failed attempt's late checkpoint must be rejected.")
                } catch { #expect(error is CancellationError) }
                #expect(c.job.items[0].completedStages == [.vad])
                // A runner cannot clear the coordinator-owned retry ledger.
                var checkpointWithoutLedger = item
                checkpointWithoutLedger.automaticRetryCount = nil
                checkpointWithoutLedger.automaticRetryFailure = nil
                try await checkpoint(checkpointWithoutLedger)
            }
            var complete = item
            complete.phase = .completed
            complete.automaticRetryCount = nil
            complete.automaticRetryFailure = nil
            return complete
        }
        c.start()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == [firstID, firstID, c.job.items[1].id])
        #expect(c.successfulCount == 2 && c.failedCount == 0)
        #expect(c.job.items[0].automaticRetryCount == 1 && c.job.items[0].error == nil)
        let saved = try #require(try await fixture.store.restore())
        #expect(saved.items[0].automaticRetryCount == 1)
        #expect(saved.items[0].automaticRetryFailure?.reason == "first_failure")
        await fixture.cleanup()
    }

    @Test func automaticRetryBudgetSurvivesInterruptionAndColdRestore() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        let firstID = c.job.items[0].id
        var calls = 0
        c.runner = { _, _, _ in
            calls += 1
            if calls == 1 { throw QueueRunnerError.expectedFailure }
            throw BatchCaptionQueueError.interrupted
        }
        c.start()
        try await Self.waitUntil { c.job.phase == .paused && !c.isStopping }
        #expect(calls == 2 && c.job.items[0].automaticRetryCount == 1)
        let resumed = try await Fixture.restore(store: fixture.store)
        #expect(resumed.job.items[0].automaticRetryCount == 1)
        var resumedCalls: [UUID] = []
        resumed.runner = { _, item, _ in
            resumedCalls.append(item.id)
            if item.id == firstID { throw QueueRunnerError.expectedFailure }
            var completed = item
            completed.phase = .completed
            return completed
        }
        resumed.start()
        try await Self.waitUntil { resumed.job.phase == .completed && !resumed.isStopping }
        #expect(resumedCalls == [firstID, resumed.job.items[1].id])
        #expect(resumed.job.items.map(\.phase) == [.failed, .completed])
        resumed.runner = nil
        await fixture.cleanup()
    }

    @Test(arguments: [true, false])
    func cancellationOrInterruptionDoesNotRetryOrAdvance(_ cancellation: Bool) async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        var calls = 0
        c.runner = { _, _, _ in
            calls += 1
            if cancellation { throw CancellationError() }
            throw BatchCaptionQueueError.interrupted
        }
        c.start()
        try await Self.waitUntil { c.job.phase == .paused && !c.isStopping }
        #expect(calls == 1 && c.job.items[1].phase == .ready)
        #expect(c.job.items[0].automaticRetryCount == nil && c.failedCount == 0)
        await fixture.cleanup()
    }

    @Test func explicitFailedRetryReceivesOneFreshAutomaticRetry() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var job = fixture.coordinator.job
        job.items[0].phase = .failed
        job.items[0].automaticRetryCount = 1
        job.items[0].automaticRetryFailure = .init(error: QueueRunnerError.expectedFailure, phase: .analyzing)
        try await fixture.store.save(job)
        let c = try await Fixture.restore(store: fixture.store)
        var calls = 0
        c.runner = { _, item, _ in
            calls += 1
            if calls == 1 {
                #expect(item.automaticRetryCount == nil && item.automaticRetryFailure == nil)
                throw QueueRunnerError.expectedFailure
            }
            #expect(item.automaticRetryCount == 1)
            var completed = item
            completed.phase = .completed
            return completed
        }
        c.start(retryFailed: true)
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == 2 && c.successfulCount == 1)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func failurePersistsDetailedPhaseAndUnderlyingFilesystemCause() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let coordinator = fixture.coordinator
        coordinator.runner = { _, item, checkpoint in
            var running = item
            running.phase = .saving
            try await checkpoint(running)
            throw NSError(domain: NSCocoaErrorDomain, code: 640, userInfo: [
                NSFilePathErrorKey: "/tmp/queue-result.srt",
                NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: 28)
            ])
        }
        coordinator.start()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        let restored = try #require(try await fixture.store.restore())
        let failure = try #require(restored.items.first?.failureDetail)
        #expect(restored.items.first?.phase == .failed)
        #expect(failure.phase == .saving && failure.code == 640)
        #expect(failure.path == "/tmp/queue-result.srt" && failure.underlying.count == 1)
        #expect(restored.items.first?.automaticRetryCount == 1)
        #expect(restored.items.first?.automaticRetryFailure == failure)
        await fixture.cleanup()
    }
    @Test func addedItemsStartWithChangedSettingsWithoutASecondFolderPicker() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let originalItems = c.job.items
        let original = try #require(c.job.settings)
        let changed = BatchCaptionQueueSettings(project: original.project,
            audioPipeline: original.audioPipeline, applyAudioFilter: original.applyAudioFilter,
            translation: original.translation, recognitionModelIDs: [.largeMultilingual])
        var calls = 0
        c.runner = { job, item, _ in
            calls += 1
            #expect(job.settings == changed)
            var result = item
            result.phase = .completed
            return result
        }
        c.onStart = { retryFailed in c.start(settings: changed, retryFailed: retryFailed) }

        #expect(c.job.collectionFolder == nil && c.canStart)
        c.requestStart()
        c.requestStart()
        #expect(c.pickerPurpose == nil && !c.isSourceMenuPresented)
        let expectedFolder = fixture.root.appendingPathComponent("project/FINALiERCollection-" + c.job.id.uuidString,
            isDirectory: true)
        #expect(try c.job.collectionFolder?.resolve() == expectedFolder)
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == 1 && c.job.items.map(\.id) == originalItems.map(\.id))
        let saved = try #require(try await fixture.store.restore())
        #expect(saved.settings == changed && saved.items == c.job.items)
        #expect(try saved.collectionFolder?.resolve() == expectedFolder)
        #expect(FileManager.default.fileExists(atPath: expectedFolder.appendingPathComponent("collection.json").path))
        await fixture.cleanup()
    }

    @Test func importedFolderDoesNotRequestFolderAccessAgainAtStart() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        try Data([0]).write(to: fixture.folderURL.appendingPathComponent("NewClip.mov"))
        await c.addFolder(fixture.folderURL)
        #expect(c.job.items.count == 2 && c.folderNeedingAccess == nil)
        var calls = 0
        c.runner = { _, item, _ in
            calls += 1
            var result = item
            result.phase = .completed
            return result
        }

        c.start(settings: Self.settings(autoCaptionEnabled: true))
        #expect(c.pickerPurpose == nil && c.job.collectionFolder != nil)
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == 2 && c.job.items.allSatisfy { $0.phase == .completed })
        await fixture.cleanup()
    }

    @Test func defaultCollectionWriteFailureKeepsItemsForRetry() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let originalJob = c.job
        let collection = fixture.root.appendingPathComponent(
            "project/FINALiERCollection-" + c.job.id.uuidString, isDirectory: true)
        try Data([0]).write(to: collection)
        var calls = 0
        c.runner = { _, item, _ in
            calls += 1
            var result = item
            result.phase = .completed
            return result
        }

        c.start()
        #expect(!c.isRunning && !c.isStopping && calls == 0)
        #expect(c.job == originalJob && c.job.collectionFolder == nil && c.message != nil)
        let saved = try #require(try await fixture.store.restore())
        #expect(saved.items == originalJob.items)

        try FileManager.default.removeItem(at: collection)
        c.start()
        #expect(c.isRunning)
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == 1 && c.job.items[0].phase == .completed)
        #expect(FileManager.default.fileExists(atPath: collection.appendingPathComponent("collection.json").path))
        await fixture.cleanup()
    }

    @Test func automaticCollectionPublishesGroupBeforeQueueRunnerStarts() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        var publishedEntries: [RecentProjectEntry] = []
        c.onCollectionProjectsChanged = { publishedEntries.append(contentsOf: $0) }
        c.runner = { _, item, _ in
            #expect(publishedEntries.contains { $0.isGroupProject })
            var complete = item
            complete.phase = .completed
            return complete
        }

        c.start()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }

        let groups = publishedEntries.filter(\.isGroupProject)
        let manifest = try #require(c.job.collectionFolder).resolve()
        #expect(groups.count == 1)
        #expect(groups.first?.path == manifest.appendingPathComponent("collection.json").path)
        await fixture.cleanup()
    }

    @Test func cancelledAutomaticCollectionStartDoesNotPublishCatalog() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        var publications = 0
        c.onCollectionProjectsChanged = { _ in publications += 1 }
        c.runner = { _, item, _ in
            var complete = item
            complete.phase = .completed
            return complete
        }

        c.start()
        c.stop()
        try await Self.waitUntil { !c.isStopping }

        #expect(publications == 0)
        await fixture.cleanup()
    }

    @Test func failedAutomaticCollectionSaveDoesNotPublishCatalog() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        var publications = 0
        var runnerCalls = 0
        c.onCollectionProjectsChanged = { _ in publications += 1 }
        c.runner = { _, item, _ in
            runnerCalls += 1
            return item
        }

        c.start()
        let folder = try #require(c.job.collectionFolder).resolve()
        try Data("invalid collection manifest".utf8)
            .write(to: folder.appendingPathComponent("collection.json"))
        try await Self.waitUntil { c.job.phase == .stopped && !c.isStopping }

        #expect(publications == 0)
        #expect(runnerCalls == 0)
        #expect(c.message != nil)
        await fixture.cleanup()
    }

    @Test func missingProjectFolderRequiresConfirmationBeforeRunning() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var saved = fixture.coordinator.job
        saved.photosOutputFolder = nil
        try await fixture.store.save(saved)
        let missing = fixture.root.appendingPathComponent("missing-project", isDirectory: true)
        let c = try await Fixture.restore(store: fixture.store, projectDirectory: missing, createProjectDirectory: false)
        var calls = 0
        c.runner = { _, item, _ in calls += 1; return item }
        c.start()
        #expect(c.isProjectFolderCreationPresented && !c.isRunning && calls == 0)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
        c.cancelProjectFolderCreation()
        #expect(!c.isProjectFolderCreationPresented && calls == 0)
        #expect(c.job.items == saved.items && !FileManager.default.fileExists(atPath: missing.path))
        await fixture.cleanup()
    }

    @Test func defaultCollectionFolderWaitsForMissingManagedProjectDirectory() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let missing = fixture.root.appendingPathComponent("missing-project", isDirectory: true)
        let c = try await Fixture.restore(store: fixture.store, projectDirectory: missing, createProjectDirectory: false)
        let original = c.job
        var calls = 0
        c.runner = { _, item, _ in calls += 1; return item }

        c.start()
        #expect(c.isProjectFolderCreationPresented && c.pickerPurpose == nil)
        #expect(c.job == original && calls == 0 && !FileManager.default.fileExists(atPath: missing.path))
        c.cancelProjectFolderCreation()
        #expect(c.job == original && !c.isProjectFolderCreationPresented)
        await fixture.cleanup()
    }

    @Test func chosenCollectionFolderStartsWithoutCreatingManagedProjectDirectory() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        await c.setCollectionFolder(fixture.folderURL)
        let selected = try #require(c.job.collectionFolder).resolve()
        try FileManager.default.removeItem(at: fixture.root.appendingPathComponent("project"))
        var calls = 0
        c.runner = { _, item, _ in
            calls += 1
            var result = item
            result.phase = .completed
            return result
        }

        c.start()
        #expect(!c.isProjectFolderCreationPresented && c.pickerPurpose == nil)
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        let resultingFolder = try #require(c.job.collectionFolder).resolve()
        #expect(calls == 1 && resultingFolder == selected)
        #expect(FileManager.default.fileExists(atPath: selected.appendingPathComponent("collection.json").path))
        await fixture.cleanup()
    }

    @Test func unifiedFolderPersistsCollectionPhotosOutputAndSourceAccess() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let first = fixture.root.appendingPathComponent("unified-first", isDirectory: true)
        let second = fixture.root.appendingPathComponent("unified-second", isDirectory: true)
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)

        await c.setUnifiedFolder(first)
        let collection = try #require(c.job.collectionFolder).resolve()
        #expect(collection == first.appendingPathComponent("FINALiERCollection-" + c.job.id.uuidString))
        #expect(try c.job.photosOutputFolder?.resolve() == first)
        #expect(c.job.folderAccesses.contains { (try? $0.resolve()) == first })
        let saved = try #require(try await fixture.store.restore())
        #expect(try saved.collectionFolder?.resolve() == collection)
        #expect(try saved.photosOutputFolder?.resolve() == first)

        await c.setUnifiedFolder(second)
        #expect(try c.job.collectionFolder?.resolve() == collection)
        #expect(try c.job.photosOutputFolder?.resolve() == second)
        #expect(c.job.folderAccesses.contains { (try? $0.resolve()) == second })
        #expect(c.message == nil)
        await fixture.cleanup()
    }

    @Test(arguments: [false, true])
    func stoppedFolderSelectionRejectsLateEditorProtection(_ unified: Bool) async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let before = c.job
        let selected = fixture.root.appendingPathComponent("late-folder", isDirectory: true)
        try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: true)
        var resumeProtection: CheckedContinuation<Void, Never>?
        c.prepareCollectionTransition = {
            await withCheckedContinuation { resumeProtection = $0 }
        }

        let operation = Task { @MainActor in
            if unified { await c.setUnifiedFolder(selected) }
            else { await c.setCollectionFolder(selected) }
        }
        try await Self.waitUntil { resumeProtection != nil }
        c.stop()
        resumeProtection?.resume()
        await operation.value

        #expect(!c.isPanelVisible)
        #expect(c.job.collectionFolder == before.collectionFolder)
        #expect(c.job.photosOutputFolder == before.photosOutputFolder)
        #expect(c.job.folderAccesses == before.folderAccesses)
        #expect(!FileManager.default.fileExists(atPath: selected.appendingPathComponent(
            "FINALiERCollection-" + before.id.uuidString
        ).path))
        await fixture.cleanup()
    }

    @Test(arguments: [false, true])
    func failedFolderPublicationRestoresTheVisibleQueue(_ unified: Bool) async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let before = c.job
        let requestedBefore = c.requestedFolderURL
        let selected = fixture.root.appendingPathComponent("invalid-collection", isDirectory: true)
        let collection = selected.appendingPathComponent("FINALiERCollection-" + before.id.uuidString,
            isDirectory: true)
        try FileManager.default.createDirectory(at: collection, withIntermediateDirectories: true)
        try Data("invalid manifest".utf8).write(to: collection.appendingPathComponent("collection.json"))

        if unified { await c.setUnifiedFolder(selected) }
        else { await c.setCollectionFolder(selected) }

        #expect(c.job == before)
        #expect(c.requestedFolderURL == requestedBefore)
        #expect(c.message != nil)
        let persisted = try await fixture.store.restore()
        #expect(persisted?.id == before.id)
        await fixture.cleanup()
    }

    @Test func confirmedProjectFolderStartsOnlySelectedItem() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        var saved = fixture.coordinator.job
        saved.photosOutputFolder = nil
        try await fixture.store.save(saved)
        let missing = fixture.root.appendingPathComponent("approved-project", isDirectory: true)
        let c = try await Fixture.restore(store: fixture.store, projectDirectory: missing, createProjectDirectory: false)
        let selected = saved.items[1].id
        var calls: [UUID] = []
        c.runner = { _, item, _ in
            calls.append(item.id)
            var done = item
            done.phase = .completed
            return done
        }
        c.start(selectedItemIDs: [selected])
        #expect(c.isProjectFolderCreationPresented && calls.isEmpty)
        c.confirmProjectFolderCreation()
        try await Self.waitUntil { c.canEditQueue && c.successfulCount == 1 }
        #expect(calls == [selected] && !c.isProjectFolderCreationPresented)
        #expect(FileManager.default.fileExists(atPath: missing.path))
        #expect(c.job.items[0] == saved.items[0])
        await fixture.cleanup()
    }

    @Test func stopRejectsLateProjectFolderConfirmation() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var saved = fixture.coordinator.job
        saved.photosOutputFolder = nil
        try await fixture.store.save(saved)
        let missing = fixture.root.appendingPathComponent("cancelled-project", isDirectory: true)
        let c = try await Fixture.restore(store: fixture.store, projectDirectory: missing, createProjectDirectory: false)
        var calls = 0
        c.runner = { _, item, _ in calls += 1; return item }
        c.start()
        #expect(c.isProjectFolderCreationPresented)
        c.stop()
        c.confirmProjectFolderCreation()
        #expect(!c.isProjectFolderCreationPresented && !c.isPanelVisible && calls == 0)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
        #expect(c.job.items == saved.items)
        _ = try await Self.waitForSavedItems(c)
        await fixture.cleanup()
    }

    @Test func existingProjectFolderStartsWithoutPrompt() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var saved = fixture.coordinator.job
        saved.photosOutputFolder = nil
        try await fixture.store.save(saved)
        let project = fixture.root.appendingPathComponent("existing-project", isDirectory: true)
        let c = try await Fixture.restore(store: fixture.store, projectDirectory: project)
        var calls = 0
        c.runner = { _, item, _ in
            calls += 1
            var done = item
            done.phase = .completed
            return done
        }
        c.start()
        #expect(!c.isProjectFolderCreationPresented)
        try await Self.waitUntil { c.canEditQueue && c.successfulCount == 1 }
        #expect(calls == 1 && FileManager.default.fileExists(atPath: project.path))
        await fixture.cleanup()
    }

    @Test func stopDismissesPanelSynchronouslyForIdleStatesAndRetainsResults() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        for phase in [BatchCaptionQueuePhase.draft, .paused, .stopped, .completed] {
            var saved = fixture.coordinator.job
            saved.phase = phase
            if phase == .completed { saved.items[1].phase = .noSpeech }
            try await fixture.store.save(saved)
            // Each case explicitly reopens the retained job. Snapshot writes
            // alone must never undo the previous case's durable dismissal.
            try fixture.store.setPanelDismissed(false, for: saved.id)
            let c = try await Fixture.restore(store: fixture.store)
            #expect(c.isPanelVisible)
            c.stop()
            // No yield or run-loop pump: dismissal belongs to the input callback.
            #expect(!c.isPanelVisible && c.isPanelDismissed)
            #expect(c.hasItems && c.job.items == saved.items)
            #expect(c.job.settings == saved.settings)
            #expect(!c.job.resumeOnForeground)
            c.stop()
            #expect(!c.isPanelVisible && c.job.items == saved.items)
            let persisted = try await Self.waitForSavedItems(c)
            #expect(persisted.items == saved.items)
        }
        await fixture.cleanup()
    }

    @Test func stopImmediatelyRevokesRunningWorkAndRejectsLateResults() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let c = fixture.coordinator
        let completed = c.job.items[0]
        let barrier = MainActorBarrier()
        var checkpoint: BatchCaptionQueueCoordinator.Checkpoint?
        var cancellations = 0
        var runnerObservedCancellation = false
        c.cancelProcessing = { cancellations += 1 }
        c.runner = { _, item, save in
            checkpoint = save
            await barrier.wait()
            runnerObservedCancellation = Task.isCancelled
            var late = item
            late.phase = .completed
            return late
        }
        c.start()
        try await Self.waitUntil { checkpoint != nil }
        let save = try #require(checkpoint)
        #expect(c.isPanelVisible)
        c.stop()
        #expect(!c.isPanelVisible && c.executionID == nil && !c.isRunning)
        #expect(!c.isForegroundDocumentLocked)
        #expect(c.isDocumentLocked && !c.canEditQueue && !c.canStartOrResume)
        #expect(c.job.phase == .stopped && cancellations == 1)
        #expect(c.job.items[0] == completed)
        // Recreate before the cancelled runner returns or saves its terminal
        // state. This is the app-termination window that used to restore Pause.
        let recreated = try await Fixture.restore(store: fixture.store)
        #expect(recreated.job.phase == .stopped && !recreated.job.resumeOnForeground)
        #expect(!recreated.isPanelVisible && !recreated.isForegroundDocumentLocked)
        #expect(recreated.job.items[0] == completed)
        c.stop()
        #expect(cancellations == 1 && !c.isPanelVisible)
        do {
            var late = c.job.items[1]
            late.phase = .completed
            try await save(late)
            Issue.record("Cancelled execution accepted a late checkpoint")
        } catch { #expect(error is CancellationError) }
        barrier.release()
        try await Self.waitUntil { !c.isStopping }
        #expect(runnerObservedCancellation)
        #expect(!c.isPanelVisible && c.job.items[1].phase == .paused)
        #expect(c.job.items[0] == completed)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func stopRejectsLateImportAndForegroundOpenWithoutLockingMenus() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let original = c.job
        let openID = UUID()
        c.beginForegroundOpen(openID)
        #expect(c.isForegroundDocumentLocked && c.ownsForegroundOpen(openID))
        c.stop()
        #expect(!c.isForegroundDocumentLocked && !c.ownsForegroundOpen(openID))
        #expect(!c.canEditQueue)
        c.finishForegroundOpen(openID)
        let late = BatchCaptionQueueItem(source: .photos("late"), displayName: "Clip-0.mp4")
        await c.offerImportedItems([late], jobID: original.id)
        c.didOpenForegroundItem(original.items[0], jobID: original.id)
        #expect(c.job.items == original.items && c.foregroundItemID == nil)
        #expect(c.pendingExtensionSelection == nil && c.pendingDuplicateAddition == nil)
        #expect(!c.isPanelVisible && !c.isForegroundDocumentLocked)
        _ = try await Self.waitForSavedItems(c)
        await fixture.cleanup()
    }

    @Test func cancelledQueueCanImportFilesAgainWithoutStartingAndRetainsExistingItems() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let c = fixture.coordinator
        let previous = c.job
        let urls = try ["Fresh-A.mp4", "Fresh-B.LRF"].map {
            try Self.makeAdmissionFile(fixture: fixture, name: $0)
        }
        var processingCalls = 0
        c.runner = { _, item, _ in processingCalls += 1; return item }

        c.stop()
        #expect(!c.isPanelVisible && !c.isForegroundDocumentLocked)
        #expect(c.canEditQueue && c.job.items == previous.items)
        await c.addFiles(urls)

        #expect(c.isPanelVisible && !c.isPanelDismissed)
        #expect(c.job.id == previous.id && c.job.settings == previous.settings)
        #expect(Array(c.job.items.prefix(2)) == previous.items)
        #expect(c.job.items.count == 4)
        #expect(Array(c.job.items.suffix(2)).map(\.displayName) == urls.map(\.lastPathComponent))
        #expect(c.job.items.suffix(2).allSatisfy { $0.phase == .ready && $0.media.duration > 0 })
        #expect(!c.isRunning && c.executionID == nil && processingCalls == 0)
        let dismissedAfterImport = try c.store.isPanelDismissed(for: c.job.id)
        #expect(c.canEditQueue && !dismissedAfterImport)
        let saved = try await Self.waitForSavedItems(c)
        #expect(saved.items == c.job.items)

        c.stop()
        #expect(!c.isPanelVisible && !c.isForegroundDocumentLocked)
        let recreated = try await Fixture.restore(store: fixture.store)
        #expect(!recreated.isPanelVisible && recreated.canEditQueue)
        #expect(recreated.job.items == c.job.items && !recreated.job.resumeOnForeground)
        await fixture.cleanup()
    }

    @Test func cancelledQueueCanImportFilesAgainAfterStoreRecreation() async throws {
        let fixture = try await Fixture.make(itemCount: 1, firstItemCompleted: true)
        let previous = fixture.coordinator.job
        fixture.coordinator.stop()
        _ = try await Self.waitForSavedItems(fixture.coordinator)
        let newStore = BatchCaptionQueueStore(rootURL: fixture.root.appendingPathComponent("store"))
        let recreated = try await Fixture.restore(store: newStore)
        #expect(!recreated.isPanelVisible && !recreated.isForegroundDocumentLocked)
        #expect(recreated.canEditQueue && recreated.job.items == previous.items)
        let urls = try ["Cold-A.mp4", "Cold-B.LRF"].map {
            try Self.makeAdmissionFile(fixture: fixture, name: $0)
        }

        await recreated.addFiles(urls)

        #expect(recreated.isPanelVisible && !recreated.isRunning)
        #expect(recreated.job.id == previous.id && recreated.job.items.count == 3)
        #expect(recreated.job.items[0] == previous.items[0])
        #expect(Array(recreated.job.items.suffix(2)).map(\.displayName) == urls.map(\.lastPathComponent))
        #expect(recreated.job.items.suffix(2).allSatisfy { $0.phase == .ready && $0.media.duration > 0 })
        let dismissedAfterImport = try newStore.isPanelDismissed(for: previous.id)
        #expect(!recreated.job.resumeOnForeground && !dismissedAfterImport)
        let saved = try await Self.waitForSavedItems(recreated)
        #expect(saved.items == recreated.job.items)
        let reopened = try await Fixture.restore(store: newStore)
        #expect(reopened.isPanelVisible && !reopened.isRunning)
        #expect(reopened.job.items == recreated.job.items)
        await fixture.cleanup()
    }

    @Test func cancelledWorkerRejectsReaddUntilCleanupThenAcceptsSameFile() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let c = fixture.coordinator
        let completed = c.job.items[0]
        let url = try Self.makeAdmissionFile(fixture: fixture, name: "After-Cleanup.mp4")
        let barrier = MainActorBarrier()
        defer { barrier.release() }
        var processingCalls = 0
        c.runner = { _, item, _ in
            processingCalls += 1
            await barrier.wait()
            return item
        }
        c.start()
        try await Self.waitUntil { processingCalls == 1 }
        c.stop()
        #expect(!c.isPanelVisible && !c.isForegroundDocumentLocked)
        let retained = c.job.items
        // Discriminating control: the identical fresh file must be rejected
        // while the cancelled worker still owns its cleanup lease.
        await c.addFiles([url])
        #expect(c.isStopping && !c.canEditQueue)
        #expect(!c.isPanelVisible && c.job.items == retained)
        let dismissedDuringCleanup = try c.store.isPanelDismissed(for: c.job.id)
        #expect(dismissedDuringCleanup)

        barrier.release()
        try await Self.waitUntil { !c.isStopping }
        await c.addFiles([url])

        #expect(c.isPanelVisible && c.canEditQueue)
        #expect(c.job.items.count == 3 && c.job.items[0] == completed)
        #expect(c.job.items.last?.displayName == url.lastPathComponent)
        #expect(c.job.items.last?.phase == .ready)
        #expect(!c.isRunning && processingCalls == 1)
        _ = try await Self.waitForSavedItems(c)
        await fixture.cleanup()
    }

    @Test func emptyQueueShowsExtensionSelectionUntilChosenItemsAreAdmitted() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = Self.emptyAdmissionCoordinator(in: fixture)
        let incoming = (1...57).flatMap { index in
            ["LRF", "MP4"].map { fileExtension in
                BatchCaptionQueueItem(source: .photos("source-\(index)-\(fileExtension)"),
                    displayName: "Clip-\(index).\(fileExtension)")
            }
        }
        var processingCalls = 0
        c.runner = { _, item, _ in processingCalls += 1; return item }
        #expect(!c.hasItems && !c.isPanelVisible)
        await c.offerImportedItems(incoming, jobID: c.job.id)
        let request = try #require(c.pendingExtensionSelection)
        #expect(request.conflicts.count == 57 && c.job.items.isEmpty)
        #expect(c.isPanelVisible && c.isExtensionSelectionPresented && !c.canEditQueue)
        c.selectExtensions(request.id, choices: Dictionary(uniqueKeysWithValues:
            request.conflicts.map { ($0.id, "mp4") }))
        #expect(c.isPanelVisible && !c.isExtensionSelectionPresented && c.job.items.isEmpty)
        await c.finishExtensionSelection(request.id)
        #expect(c.isPanelVisible && c.canEditQueue && c.pendingExtensionSelection == nil)
        #expect(c.job.items.count == 57)
        #expect(c.job.items.map(\.displayName) == (1...57).map { "Clip-\($0).MP4" })
        #expect(!c.isRunning && c.executionID == nil && processingCalls == 0)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func cancelledEmptyExtensionSelectionHidesPanelAndAllowsNextImport() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = Self.emptyAdmissionCoordinator(in: fixture)
        await c.offerImportedItems([
            .init(source: .photos("proxy"), displayName: "Clip.LRF"),
            .init(source: .photos("original"), displayName: "Clip.MP4")
        ], jobID: c.job.id)
        let request = try #require(c.pendingExtensionSelection)
        #expect(c.isPanelVisible)
        c.cancelExtensionSelection(request.id)
        #expect(!c.isPanelVisible && !c.isExtensionSelectionPresented && c.canEditQueue)
        #expect(c.job.items.isEmpty && !c.isForegroundDocumentLocked)
        c.selectExtensions(request.id, choices: [request.conflicts[0].id: "mp4"])
        await c.finishExtensionSelection(request.id)
        #expect(c.job.items.isEmpty)
        let next = BatchCaptionQueueItem(source: .photos("next"), displayName: "Next.mp4")
        await c.offerImportedItems([next], jobID: c.job.id)
        #expect(c.isPanelVisible && c.job.items.map(\.source) == [next.source])
        #expect(!c.isRunning && c.executionID == nil)
        await fixture.cleanup()
    }

    @Test func stopDismissesEmptyExtensionSelectionAndRejectsLateChoice() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = Self.emptyAdmissionCoordinator(in: fixture)
        await c.offerImportedItems([
            .init(source: .photos("proxy"), displayName: "Clip.LRF"),
            .init(source: .photos("original"), displayName: "Clip.MP4")
        ], jobID: c.job.id)
        let request = try #require(c.pendingExtensionSelection)
        #expect(c.isPanelVisible)
        c.stop()
        #expect(c.isPanelDismissed && !c.isPanelVisible && c.canEditQueue)
        #expect(c.pendingExtensionSelection == nil && !c.isExtensionSelectionPresented)
        c.selectExtensions(request.id, choices: [request.conflicts[0].id: "mp4"])
        await c.finishExtensionSelection(request.id)
        #expect(c.job.items.isEmpty && !c.isPanelVisible && !c.isForegroundDocumentLocked)
        let dismissalRetained = try c.store.isPanelDismissed(for: c.job.id)
        #expect(dismissalRetained)
        await fixture.cleanup()
    }

    private static func emptyAdmissionCoordinator(in fixture: Fixture) -> BatchCaptionQueueCoordinator {
        BatchCaptionQueueCoordinator(
            store: BatchCaptionQueueStore(rootURL: fixture.root.appendingPathComponent("empty-admission-store")),
            usesContinuationLease: false,
            subtitleProjectDirectoryURL: fixture.root.appendingPathComponent("project", isDirectory: true)
        )
    }

    /// QUEPRJ1129: with another project in the editor the idle queue keeps its
    /// items but no longer presents its panel or takes the Auto Caption start.
    @Test func idleQueueIsNotPresentedWhileAnotherProjectIsInTheEditor() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let itemID = try #require(c.job.items.first?.id)
        #expect(c.isPanelVisible)
        #expect(c.isPanelPresentedInEditor, "No editor attached counts as the home screen")

        c.isEditorHomeScreenResolver = { false }
        c.foregroundPresentationResolver = { _ in .none }
        #expect(c.isPanelVisible)
        #expect(!c.isPanelPresentedInEditor)

        c.foregroundPresentationResolver = { _ in .item(itemID) }
        #expect(c.isPanelPresentedInEditor)

        c.foregroundPresentationResolver = { _ in .none }
        c.isEditorHomeScreenResolver = { true }
        #expect(c.isPanelPresentedInEditor)
        await fixture.cleanup()
    }

    @Test func choosingNewExtensionKeepsExistingCardAndRejectsQueuedOnlyChoice() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let original = c.job.items[0]
        let incoming = BatchCaptionQueueItem(source: .photos("incoming-proxy"), displayName: "Clip-0.LRF")
        await c.offerImportedItems([incoming], jobID: c.job.id)
        let request = try #require(c.pendingExtensionSelection)
        let conflict = try #require(request.conflicts.first)
        c.selectExtensions(request.id, choices: [conflict.id: "mov"])
        #expect(c.isExtensionSelectionPresented && c.job.items == [original])
        c.selectExtensions(request.id, choices: [conflict.id: "lrf"])
        #expect(!c.isExtensionSelectionPresented && c.job.items == [original])
        await c.finishExtensionSelection(request.id)
        #expect(c.job.items.count == 2 && c.job.items[0] == original)
        #expect(c.job.items[1].source == incoming.source)
        #expect(c.pendingExtensionSelection == nil && c.pendingDuplicateAddition == nil)
        await fixture.cleanup()
    }

    @Test func removeAllWaitsForCancelledWorkerThenPersistsEmptyQueue() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let c = fixture.coordinator
        let previous = c.job
        let barrier = MainActorBarrier()
        var entered = false
        c.runner = { _, item, _ in
            entered = true
            await barrier.wait()
            return item
        }
        c.start()
        try await Self.waitUntil { entered }
        c.removeAll()
        #expect(!c.isPanelVisible && !c.isForegroundDocumentLocked)
        #expect(c.isStopping && c.job.id == previous.id && !c.canStartOrResume)
        barrier.release()
        try await Self.waitUntil { !c.isStopping && c.job.id != previous.id }
        #expect(c.job.items.isEmpty && c.progress == 0 && c.estimatedRemainingSeconds == nil)
        let saved = try #require(try await fixture.store.restore())
        #expect(saved.id == c.job.id && saved.allItems.isEmpty)
        #expect(FileManager.default.fileExists(atPath: fixture.root
            .appendingPathComponent("store").appendingPathComponent(previous.id.uuidString)
            .appendingPathComponent("queue.json").path))
        await fixture.cleanup()
    }

    @Test func explicitCollectionReopenRedisplaysCancelledQueueWithoutStarting() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        await c.setCollectionFolder(fixture.folderURL)
        let folder = try #require(c.job.collectionFolder).resolve()
        let items = c.job.items
        c.stop()
        #expect(!c.isPanelVisible)
        _ = try await Self.waitForSavedItems(c)
        await c.openCollection(folder.appendingPathComponent("collection.json"))
        #expect(c.isPanelVisible && !c.isRunning, "Group reopen failed: \(c.message ?? "no error")")
        #expect(c.job.items == items)
        await fixture.cleanup()
    }

    @Test func cancelDuringGroupOpenDoesNotRedisplayPanelAfterLateCompletion() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        await c.setCollectionFolder(fixture.folderURL)
        let manifest = try #require(c.job.collectionFolder).resolve().appendingPathComponent("collection.json")
        let barrier = MainActorBarrier()
        var entered = false
        c.prepareCollectionTransition = { entered = true; await barrier.wait() }
        let opening = Task { await c.openCollection(manifest) }
        try await Self.waitUntil { entered }
        c.stop()
        #expect(!c.isPanelVisible)
        barrier.release()
        await opening.value
        #expect(!c.isPanelVisible && c.message == nil)
        #expect(c.hasItems && !c.isRunning)
        await fixture.cleanup()
    }

    @Test func legacyPausedQueueCanAttachCollectionWithoutStartingOrChangingItems() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        var old = fixture.coordinator.job
        old.phase = .paused
        try await fixture.store.save(old)
        let c = try await Fixture.restore(store: fixture.store)
        #expect(!c.canEditQueue && c.canChooseCollectionFolder)
        var calls = 0
        c.runner = { _, item, _ in calls += 1; return item }
        await c.setCollectionFolder(fixture.folderURL)
        #expect(c.job.collectionFolder != nil)
        #expect(c.job.items == old.items)
        #expect(c.job.phase == .paused && calls == 0)
        #expect(c.canResume && !c.canChooseCollectionFolder)
        c.runner = nil
        await fixture.cleanup()
    }
    @Test func selectedRunLeavesOtherPendingItemAndItsProvenanceUnchanged() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        let original = c.job.items[1]
        var called: [UUID] = []
        c.runner = { _, item, _ in
            called.append(item.id)
            var result = item
            result.phase = .completed
            return result
        }
        c.start(settings: Self.settings(autoCaptionEnabled: true), selectedItemIDs: [c.job.items[0].id])
        try await Self.waitUntil { c.job.phase == .stopped && !c.isStopping }
        #expect(called == [c.job.items[0].id])
        #expect(c.job.items[1] == original)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func rejectedSelectedRestartDoesNotInvalidateCompletedResults() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let c = fixture.coordinator
        c.canBeginProcessing = { false }
        let original = c.job
        c.restartItem(original.items[0].id, editedProject: URL(fileURLWithPath: "/missing/edit.fcpxml"))
        #expect(c.job == original)
        #expect(!c.isRunning)
        await fixture.cleanup()
    }

    /// `start` can refuse after `restartItem` demoted the card: the managed
    /// project directory is missing (confirmation, then cancelled) or is a file.
    @Test(arguments: [false, true])
    func restartRefusedByStartKeepsCompletedCardAndResults(promptsForFolder: Bool) async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        var saved = fixture.coordinator.job
        saved.items[0].hasProjectSnapshot = true
        saved.items[0].subtitleCount = 3
        try await fixture.store.save(saved)
        let blocked = fixture.root.appendingPathComponent("blocked-project")
        if !promptsForFolder { try Data().write(to: blocked) }
        let c = try await Fixture.restore(store: fixture.store, projectDirectory: blocked, createProjectDirectory: false)
        var calls = 0
        c.runner = { _, item, _ in calls += 1; return item }
        c.latestSettings = { Self.settings(autoCaptionEnabled: true) }
        let original = c.job
        #expect(original.items[0].canOpen)
        c.restartItem(original.items[0].id, editedProject: fixture.root.appendingPathComponent("edit/project.finalier"))
        if promptsForFolder {
            #expect(c.isProjectFolderCreationPresented && c.job.items[0].phase == .ready)
            c.cancelProjectFolderCreation()
        }
        #expect(c.job == original)
        #expect(!c.isRunning && calls == 0)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func systemResumeKeepsThePausedRunSelection() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        c.systemResumeCooldownSeconds = 0
        c.systemResumeConditions = { .init() }
        let selectedID = c.job.items[0].id
        let unselected = c.job.items[1]
        var called: [UUID] = []
        c.runner = { _, item, _ in
            called.append(item.id)
            if called.count == 1 { try await Task.sleep(nanoseconds: 10_000_000_000) }
            var result = item
            result.phase = .completed
            return result
        }
        c.start(settings: Self.settings(autoCaptionEnabled: true), selectedItemIDs: [selectedID])
        try await Self.waitUntil { called.count == 1 }
        c.handleMemoryWarning()
        #expect(c.systemPauseReason == .memoryPressure)
        // The automatic resume must rerun only the selected card.
        try await Self.waitUntil { c.job.phase == .stopped && !c.isStopping }
        #expect(called == [selectedID, selectedID])
        #expect(c.job.items[0].phase == .completed && c.job.items[1] == unselected)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func unresolvableCollectionFolderCanBeChosenAgain() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var saved = fixture.coordinator.job
        saved.collectionFolder = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: [
                "url": fixture.root.appendingPathComponent("lost-group").absoluteString,
                "bookmark": Data([1, 2, 3]).base64EncodedString()
            ]))
        #expect(throws: (any Error).self) { try saved.collectionFolder?.resolve() }
        try await fixture.store.save(saved, publishingCollection: false)
        let c = try await Fixture.restore(store: fixture.store)
        #expect(c.canChooseCollectionFolder)
        await c.setCollectionFolder(fixture.folderURL)
        let chosen = try #require(c.job.collectionFolder).resolve()
        #expect(chosen.deletingLastPathComponent().lastPathComponent == fixture.folderURL.lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: chosen.appendingPathComponent("collection.json").path))
        #expect(!c.canChooseCollectionFolder)
        await fixture.cleanup()
    }
    @Test func duplicateConfirmationDisablesResumeWithoutChangingQueue() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var job = fixture.coordinator.job
        job.phase = .stopped
        try await fixture.store.save(job)
        let c = try await Fixture.restore(store: fixture.store)
        #expect(c.canStart && c.canResume)
        #expect(c.canStartOrResume)
        await c.offerImportedItems([job.items[0]], jobID: job.id)
        #expect(c.pendingDuplicateAddition != nil)
        #expect(!c.canStart && !c.canResume)
        #expect(!c.canStartOrResume)
        #expect(c.job == job)
        c.cancelDuplicateAddition()
        #expect(c.canStart && c.canResume)
        #expect(c.canStartOrResume)
        await fixture.cleanup()
    }

    @Test(arguments: [BatchCaptionQueuePhase.paused, .stopped])
    func terminalOnlyQueuesCannotResumeOrMutateOnStart(phase: BatchCaptionQueuePhase) async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        for itemPhase in [BatchCaptionQueueItemPhase.completed, .noSpeech, .failed] {
            var job = fixture.coordinator.job
            job.phase = phase
            job.items[0].phase = itemPhase
            try await fixture.store.save(job)
            let c = try await Fixture.restore(store: fixture.store)
            let original = c.job
            var calls = 0
            c.runner = { _, item, _ in calls += 1; return item }
            #expect(c.remainingCount == 0)
            #expect(!c.canStart)
            #expect(!c.canResume)
            #expect(!c.canStartOrResume)
            c.start()
            #expect(calls == 0)
            #expect(c.job == original)
            c.runner = nil
        }
        await fixture.cleanup()
    }

    @Test func removingLastPendingCardDisablesResumeAndNewImportEnablesStart() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        var job = fixture.coordinator.job
        job.phase = .stopped
        try await fixture.store.save(job)
        let c = try await Fixture.restore(store: fixture.store)
        #expect(c.canStart && c.canResume)
        c.remove(job.items[1].id)
        #expect(c.remainingCount == 0)
        #expect(!c.canStart && !c.canResume)
        #expect(!c.canStartOrResume)
        #expect(c.job.items == [job.items[0]])
        _ = try await Self.waitForSavedItems(c)
        await c.offerImportedItems([.init(source: .photos("next-input"), displayName: "Next.mov")], jobID: job.id)
        #expect(c.remainingCount == 1)
        #expect(c.canStart && c.canResume)
        #expect(c.job.items.first == job.items[0])
        #expect(c.canStartOrResume)
        _ = try await Self.waitForSavedItems(c)
        await fixture.cleanup()
    }

    @Test func removedPendingCardStaysRemovedAfterStaleSaveAndRestore() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        let stale = c.job
        let removed = stale.items[1].id
        c.remove(removed)
        #expect(c.job.items.map(\.id) == [stale.items[0].id])
        #expect(try c.store.removedItemIDs(for: stale.id) == [removed])
        _ = try await Self.waitForSavedItems(c)
        // A snapshot captured before the removal must not bring the card back.
        try await fixture.store.save(stale)
        let restored = try #require(try await fixture.store.restore())
        #expect(restored.allItems.map(\.id) == [stale.items[0].id])
        await fixture.cleanup()
    }

    @Test func addingAfterAllCompletedCardsAreRemovedStartsAFreshBatchAndPreservesOldOutputs() async throws {
        let fixture = try await Fixture.make(itemCount: 1, firstItemCompleted: true)
        var previous = fixture.coordinator.job
        previous.phase = .completed
        let oldID = previous.items[0].id
        let proof = try await fixture.store.writeSRT("preserved result", jobID: previous.id, itemID: oldID)
        previous.items[0].srtProof = proof
        try await fixture.store.save(previous)
        let c = try await Fixture.restore(store: fixture.store)
        c.removeCompleted()
        #expect(c.job.items.isEmpty)
        #expect(c.overallProgress == 1)
        await c.offerImportedItems([.init(source: .photos("new-batch"), displayName: "New.mov")], jobID: previous.id)
        #expect(c.job.id != previous.id)
        #expect(c.job.phase == .draft)
        #expect(c.job.settings == nil)
        #expect(c.overallProgress == 0)
        #expect(c.job.successfulCount == 0)
        #expect(c.job.photosOutputFolder == previous.photosOutputFolder)
        let oldSnapshot = fixture.root.appendingPathComponent("store/\(previous.id.uuidString)/queue.json")
        let preserved = try JSONDecoder().decode(BatchCaptionQueueJob.self, from: Data(contentsOf: oldSnapshot))
        #expect(preserved.archivedItems?.first?.srtProof == proof)
        let srt = try await fixture.store.srtURL(jobID: previous.id, itemID: oldID)
        #expect(try BatchCaptionQueueStore.proof(at: srt) == proof)
        c.runner = { _, item, _ in item }
        c.start(settings: Self.settings(autoCaptionEnabled: false))
        #expect(!c.isRunning)
        #expect(c.message == BatchCaptionQueueStrings.requiresAutoCaption)
        _ = try await Self.waitForSavedItems(c)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test(arguments: [false, true])
    func completedCleanupDuringSuspendedRunnerKeepsIDsProgressAndResults(fails: Bool) async throws {
        let fixture = try await Fixture.make(itemCount: 3, firstItemCompleted: true)
        let c = fixture.coordinator
        let ids = c.job.items.map(\.id)
        let original = c.job.items[0]
        let barrier = MainActorBarrier()
        var entered = false
        c.runner = { _, item, _ in
            if item.id == ids[1] {
                entered = true
                await barrier.wait()
                if fails { throw QueueRunnerError.expectedFailure }
            }
            var result = item
            result.phase = .completed
            return result
        }
        c.start()
        try await Self.waitUntil { entered }
        c.updateProgress(0.5, force: true)
        let progress = c.overallProgress
        let eta = c.estimatedRemainingSeconds
        #expect(c.canRemoveCompleted)
        c.removeCompleted()
        #expect(c.isRunning)
        #expect(c.job.items.map(\.id) == [ids[1], ids[2]])
        #expect(c.job.archivedItems == [original])
        #expect(c.overallProgress == progress)
        #expect(c.successfulCount == 1)
        c.updateProgress(0.5, force: true)
        #expect(c.estimatedRemainingSeconds == eta)
        c.remove(ids[1])
        #expect(c.job.items.count == 2)
        barrier.release()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(c.job.items.map(\.id) == [ids[1], ids[2]])
        #expect(c.job.items[0].phase == (fails ? .failed : .completed))
        #expect(c.job.items[1].phase == .completed)
        #expect(c.overallProgress == 1)
        let restored = try #require(try await fixture.store.restore())
        #expect(restored.archivedItems == [original])
        #expect(restored.allItems.count == 3)
        await fixture.cleanup()
    }

    @Test func activeSuccessfulCheckpointCannotBeRemovedBeforeRunnerReturns() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let barrier = MainActorBarrier()
        var published = false
        c.runner = { _, item, checkpoint in
            var result = item
            result.phase = .completed
            try await checkpoint(result)
            published = true
            await barrier.wait()
            return result
        }
        c.start()
        try await Self.waitUntil { published }
        #expect(!c.canRemoveCompleted)
        c.removeCompleted()
        c.remove(c.job.items[0].id)
        #expect(c.job.items.count == 1)
        barrier.release()
        try await Self.waitUntil { !c.isStopping && c.job.phase == .completed }
        #expect(c.canRemoveCompleted)
        await fixture.cleanup()
    }

    @Test func archivedCompletedCardKeepsForegroundEditableAndAllowsNewImport() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        var job = fixture.coordinator.job
        job.items[0].hasProjectSnapshot = true
        job.items[0].outputNames = .init(srtFilename: "Clip.srt", movieFilename: "Clip_자막.mov")
        try await fixture.store.save(job)
        let c = try await Fixture.restore(store: fixture.store)
        let item = c.job.items[0]
        c.didOpenForegroundItem(item, jobID: c.job.id)
        c.remove(item.id)
        #expect(c.foregroundItemID == item.id)
        #expect(!c.isForegroundDocumentLocked)
        c.didOpenForegroundItem(item, jobID: c.job.id)
        #expect(c.foregroundItemID == item.id)
        await c.offerImportedItems([item], jobID: c.job.id)
        #expect(c.pendingDuplicateAddition == nil)
        #expect(c.job.items.last?.id != item.id)
        #expect(c.job.allItems.contains { $0.id == item.id && $0.outputNames == item.outputNames })
        _ = try await Self.waitForSavedItems(c)
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func restoringAndChangingLaunchSettingsAloneNeverRunsTheRunner() async throws {
        let fixture = try await Fixture.make(itemCount: 1, includeSettings: false)
        let coordinator = fixture.coordinator
        var calls = 0
        coordinator.runner = { _, item, _ in
            calls += 1
            return item
        }

        #expect(coordinator.job.items.count == 1)
        #expect(calls == 0)
        coordinator.start(settings: Self.settings(autoCaptionEnabled: false))
        #expect(calls == 0)
        #expect(coordinator.job.phase == .draft)
        #expect(coordinator.message == BatchCaptionQueueStrings.requiresAutoCaption)
        await fixture.cleanup()
    }

    @Test func runsItemsSequentiallyWithOneFrozenSettingsSnapshot() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let coordinator = fixture.coordinator
        let originalSettings = try #require(coordinator.job.settings)
        let barrier = MainActorBarrier()
        var entered: [UUID] = []
        var maxConcurrent = 0
        var active = 0
        coordinator.runner = { job, item, _ in
            active += 1
            maxConcurrent = max(maxConcurrent, active)
            entered.append(item.id)
            #expect(job.settings == originalSettings)
            if entered.count == 1 {
                coordinator.start(settings: Self.settings(autoCaptionEnabled: false))
                await barrier.wait()
            }
            active -= 1
            var completed = item
            completed.phase = .completed
            return completed
        }

        coordinator.start()
        try await Self.waitUntil { entered.count == 1 }
        #expect(entered.count == 1)
        barrier.release()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }

        #expect(entered == coordinator.job.items.map(\.id))
        #expect(maxConcurrent == 1)
        #expect(coordinator.job.settings == originalSettings)
        await fixture.cleanup()
    }

    @Test func itemFailureDoesNotPreventTheNextItemFromCompleting() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let coordinator = fixture.coordinator
        var attempted: [UUID] = []
        let firstID = coordinator.job.items[0].id
        coordinator.runner = { _, item, _ in
            attempted.append(item.id)
            if item.id == firstID {
                throw BatchCaptionQueueStageFailure(stage: .autoCaption,
                    reason: attempted.count == 1 ? "first_failure" : "retry_failure",
                    detail: attempted.count == 1 ? "First failure" : "Retry failure")
            }
            var completed = item
            completed.phase = .completed
            return completed
        }

        coordinator.start()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        #expect(attempted == [firstID, firstID, coordinator.job.items[1].id])
        #expect(coordinator.job.items[0].phase == .failed)
        #expect(coordinator.job.items[1].phase == .completed)
        #expect(coordinator.failedCount == 1)
        #expect(coordinator.successfulCount == 1)
        #expect(coordinator.job.items[0].automaticRetryFailure?.reason == "first_failure")
        #expect(coordinator.job.items[0].failureDetail?.reason == "retry_failure")
        await fixture.cleanup()
    }

    @Test func pauseRejectsStaleCheckpointAndResumeUsesANewGeneration() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let coordinator = fixture.coordinator
        let barrier = MainActorBarrier()
        var capturedCheckpoint: BatchCaptionQueueCoordinator.Checkpoint?
        var generations: [UUID] = []
        coordinator.runner = { _, item, checkpoint in
            generations.append(try #require(coordinator.executionID))
            capturedCheckpoint = checkpoint
            await barrier.wait()
            var completed = item
            completed.phase = .completed
            return completed
        }

        coordinator.start()
        try await Self.waitUntil { capturedCheckpoint != nil }
        let oldGeneration = try #require(coordinator.executionID)
        coordinator.pause()
        #expect(coordinator.executionID == nil)
        do {
            try await capturedCheckpoint?(fixture.coordinator.job.items[0])
            Issue.record("A checkpoint from a revoked generation should be rejected.")
        } catch {
            #expect(error is CancellationError)
        }
        barrier.release()
        try await Self.waitUntil { !coordinator.isStopping && coordinator.job.phase == .paused }

        let resumeBarrier = MainActorBarrier()
        var resumedInputPhase: BatchCaptionQueueItemPhase?
        coordinator.runner = { _, item, _ in
            generations.append(try #require(coordinator.executionID))
            resumedInputPhase = item.phase
            await resumeBarrier.wait()
            var completed = item
            completed.phase = .completed
            return completed
        }
        coordinator.start()
        try await Self.waitUntil { generations.count == 2 }
        let newGeneration = try #require(coordinator.executionID)
        #expect(newGeneration != oldGeneration)
        #expect(resumedInputPhase == .paused)
        resumeBarrier.release()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        await fixture.cleanup()
    }

    @Test func stopRetainsCompletedItemsAndManualResumeProcessesOnlyRemainingItems() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let coordinator = fixture.coordinator
        let barrier = MainActorBarrier()
        var calls: [UUID] = []
        coordinator.runner = { _, item, _ in
            calls.append(item.id)
            if calls.count == 2 { await barrier.wait() }
            var completed = item
            completed.phase = .completed
            return completed
        }

        coordinator.start()
        try await Self.waitUntil { calls.count == 2 }
        coordinator.stop()
        #expect(!coordinator.isPanelVisible)
        barrier.release()
        try await Self.waitUntil { coordinator.job.phase == .stopped && !coordinator.isStopping }
        #expect(coordinator.job.items.map(\.phase) == [.completed, .paused])

        let resumeBarrier = MainActorBarrier()
        coordinator.runner = { _, item, _ in
            calls.append(item.id)
            await resumeBarrier.wait()
            var completed = item
            completed.phase = .completed
            return completed
        }
        coordinator.start()
        #expect(coordinator.isPanelVisible)
        try await Self.waitUntil { calls.count == 3 }
        #expect(calls == [coordinator.job.items[0].id, coordinator.job.items[1].id,
                          coordinator.job.items[1].id])
        resumeBarrier.release()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        #expect(coordinator.successfulCount == 2)
        await fixture.cleanup()
    }

    @Test func changedMainSettingsResumeRebuildsPendingAndPreservesCompleted() async throws {
        let fixture = try await Fixture.make(itemCount: 3, firstItemCompleted: true)
        var job = fixture.coordinator.job
        let original = try #require(job.settings)
        let next = Self.changedSettings(original)
        job.items[1].phase = .paused
        job.items[1].completedStages = [.vad, .autoCaption]
        job.items[1].hasProjectSnapshot = true
        job.items[1].subtitleCount = 3
        job.items[1].srtProof = .init(byteCount: 9, sha256: "old-delivered")
        job.items[1].srtDelivered = true
        job.items[1].photosAssetIdentifier = "old-photo"
        job.items[1].photosDeliveryAttempted = true
        job.items[1].outputNames = .init(srtFilename: "Clip.srt", movieFilename: "Clip_자막.mov")
        job.items[2].phase = .failed
        job.items[2].completedStages = [.vad]
        let completed = job.items[0]
        let failedID = job.items[2].id
        try await fixture.store.save(job)
        let c = try await Fixture.restore(store: fixture.store)
        c.latestSettings = { next }
        var calls: [UUID] = []
        c.runner = { frozen, item, _ in
            calls.append(item.id)
            #expect(frozen.settings == next)
            #expect(item.completedStages.isEmpty && !item.hasProjectSnapshot)
            #expect(item.subtitleCount == nil && item.srtProof == nil)
            #expect(item.artifactRevisionID != nil)
            #expect(item.replaceableSRTProof == job.items[1].srtProof)
            #expect(item.photosAssetIdentifier == nil && !item.photosDeliveryAttempted)
            #expect(item.outputNames == job.items[1].outputNames)
            var result = item
            result.phase = .completed
            return result
        }
        c.start()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == [job.items[1].id])
        #expect(c.job.items[0] == completed)
        #expect(c.job.items[2].id == failedID && c.job.items[2].completedStages == [.vad])
        #expect(c.job.items[2].settingsFingerprint == (try original.fingerprint()))
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func changedRetrySettingsDoNotRelabelUnselectedLegacyStages() async throws {
        let fixture = try await Fixture.make(itemCount: 3, firstItemCompleted: true)
        var job = fixture.coordinator.job
        let original = try #require(job.settings)
        let next = Self.changedSettings(original)
        let nextFingerprint = try next.fingerprint()
        job.items[1].phase = .failed
        job.items[1].completedStages = [.vad, .autoCaption]
        job.items[2].completedStages = [.vad]
        try await fixture.store.save(job)
        let c = try await Fixture.restore(store: fixture.store)
        var settingsCalls = 0
        c.latestSettings = {
            settingsCalls += 1
            return next
        }
        var calls: [UUID] = []
        var admitted = false
        c.canBeginProcessing = { admitted }
        c.runner = { frozen, item, _ in
            calls.append(item.id)
            #expect(frozen.settings == next)
            #expect(item.completedStages.isEmpty && item.artifactRevisionID != nil)
            #expect(item.settingsFingerprint == nextFingerprint)
            var result = item
            result.phase = .completed
            return result
        }

        let blockedJob = c.job
        c.start(retryFailed: true)
        #expect(c.job == blockedJob)
        #expect(settingsCalls == 0)
        #expect(calls.isEmpty)

        admitted = true
        c.start(retryFailed: true)
        try await Self.waitUntil { c.job.phase == .stopped && !c.isStopping }
        #expect(settingsCalls == 1)
        #expect(calls == [job.items[1].id])
        #expect(c.job.items[0] == job.items[0])
        #expect(c.job.items[2].completedStages == [.vad])
        #expect(c.job.items[2].settingsFingerprint == (try original.fingerprint()))
        c.start()
        try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
        #expect(calls == [job.items[1].id, job.items[2].id])
        c.runner = nil
        await fixture.cleanup()
    }

    @Test func matchingSettingsKeepLegacyCheckpointAndUnknownSettingsInvalidateIt() async throws {
        for hasPreviousSettings in [true, false] {
            let fixture = try await Fixture.make(itemCount: 1, includeSettings: hasPreviousSettings)
            var job = fixture.coordinator.job
            job.items[0].completedStages = [.vad]
            job.items[0].hasProjectSnapshot = true
            job.items[0].subtitleCount = 7
            // The queue now publishes a native project into its managed collection
            // before resuming. A reusable checkpoint needs its actual proof files.
            let project = try await fixture.store.projectURL(jobID: job.id, itemID: job.items[0].id)
            try FileManager.default.createDirectory(
                at: project.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FinalierTestSupport.publishProject(at: project)
            job.items[0].projectProofs = try BatchCaptionQueueProjectProofs.capture(
                at: project, fileManager: .default
            )
            let expected = Self.settings(autoCaptionEnabled: true)
            try await fixture.store.save(job)
            let c = try await Fixture.restore(store: fixture.store)
            c.latestSettings = { expected }
            c.runner = { _, item, _ in
                #expect(item.completedStages == (hasPreviousSettings ? [.vad] : []))
                #expect(item.hasProjectSnapshot == hasPreviousSettings)
                #expect((item.artifactRevisionID == nil) == hasPreviousSettings)
                var result = item
                result.phase = .completed
                return result
            }
            c.start()
            try await Self.waitUntil { c.job.phase == .completed && !c.isStopping }
            c.runner = nil
            await fixture.cleanup()
        }
    }

    @Test func settingsFingerprintRoundTripsAndDistinguishesFilterChange() throws {
        let settings = Self.settings(autoCaptionEnabled: true)
        let decoded = try JSONDecoder().decode(BatchCaptionQueueSettings.self, from: JSONEncoder().encode(settings))
        #expect(try settings.fingerprint() == decoded.fingerprint())
        #expect(try settings.fingerprint() != Self.changedSettings(settings).fingerprint())
    }

    private static func changedSettings(_ settings: BatchCaptionQueueSettings) -> BatchCaptionQueueSettings {
        .init(project: settings.project, audioPipeline: settings.audioPipeline,
            applyAudioFilter: !settings.applyAudioFilter, translation: settings.translation,
            recognitionModelIDs: settings.recognitionModelIDs,
            usesFullSTT2Comparison: settings.usesFullSTT2Comparison,
            translationLocalModelID: settings.translationLocalModelID)
    }

    @Test func selectedFailedRetryPreservesOtherFailureAndBudgetExactly() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        var job = fixture.coordinator.job
        for index in job.items.indices {
            job.items[index].phase = .failed
            job.items[index].error = "prior failure \(index)"
            job.items[index].automaticRetryCount = 1
            job.items[index].failureDetail = .init(error: NSError(domain: "fixture", code: index), phase: .saving)
        }
        try await fixture.store.save(job)
        let coordinator = try await Fixture.restore(store: fixture.store)
        var calls: [UUID] = []
        coordinator.runner = { _, item, _ in
            calls.append(item.id)
            var completed = item
            completed.phase = .completed
            return completed
        }
        coordinator.start(retryFailed: true, selectedItemIDs: [job.items[0].id])
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        #expect(calls == [job.items[0].id])
        #expect(coordinator.job.items[1] == job.items[1])
        #expect(try await fixture.store.restore()?.items[1] == job.items[1])
        coordinator.runner = nil
        await fixture.cleanup()
    }

    @Test func runningCheckpointPersistsElapsedTimeWithoutDoubleCountingCompletion() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        var job = fixture.coordinator.job
        job.elapsedSeconds = 11
        job.items[0].processingSeconds = 3
        try await fixture.store.save(job)
        var uptime = 100.0
        let coordinator = BatchCaptionQueueCoordinator(store: fixture.store, usesContinuationLease: false,
            subtitleProjectDirectoryURL: fixture.root.appendingPathComponent("project"), monotonicNow: { uptime })
        await coordinator.restoreIfNeeded()
        let barrier = MainActorBarrier()
        var checkpointSaved = false
        coordinator.runner = { _, item, checkpoint in
            var result = item
            result.phase = .analyzing
            uptime = 112
            try await checkpoint(result)
            checkpointSaved = true
            await barrier.wait()
            result.phase = .completed
            return result
        }
        coordinator.start()
        try await Self.waitUntil { checkpointSaved }
        let recovered = try #require(try await fixture.store.restore())
        #expect(recovered.elapsedSeconds == 23)
        #expect(recovered.items[0].processingSeconds == 15)
        #expect(coordinator.elapsedSeconds == 23)
        uptime = 118
        barrier.release()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        #expect(coordinator.job.elapsedSeconds == 29)
        #expect(coordinator.job.items[0].processingSeconds == 21)
        #expect(try await fixture.store.restore()?.elapsedSeconds == 29)
        coordinator.runner = nil
        await fixture.cleanup()
    }

    @Test func retryFailedRunsOnlyFailedItems() async throws {
        let fixture = try await Fixture.make(itemCount: 3)
        var job = fixture.coordinator.job
        job.items[0].phase = .completed
        job.items[1].phase = .failed
        job.items[1].error = "prior failure"
        job.items[2].phase = .ready
        try await fixture.store.save(job)
        let coordinator = try await Fixture.restore(store: fixture.store)
        var calls: [UUID] = []
        coordinator.runner = { _, item, _ in
            calls.append(item.id)
            var completed = item
            completed.phase = .completed
            return completed
        }

        coordinator.start(retryFailed: true)
        try await Self.waitUntil { coordinator.job.phase == .stopped && !coordinator.isStopping }
        #expect(calls == [job.items[1].id])
        #expect(coordinator.job.items.map(\.phase) == [.completed, .completed, .ready])
        coordinator.runner = nil
        await fixture.cleanup()
    }

    @Test func blockedAdmissionKeepsDirectStartAndFailedRetryUnchanged() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let coordinator = fixture.coordinator
        var job = coordinator.job
        job.items[1].phase = .failed
        job.items[1].error = "prior failure"
        try await fixture.store.save(job)
        let restored = try await Fixture.restore(store: fixture.store)
        let original = restored.job
        var settingsCalls = 0
        var runnerCalls = 0
        restored.canBeginProcessing = { false }
        restored.latestSettings = {
            settingsCalls += 1
            return Self.settings(autoCaptionEnabled: true)
        }
        restored.runner = { _, item, _ in
            runnerCalls += 1
            return item
        }

        restored.start()
        restored.start(retryFailed: true)

        #expect(restored.job == original)
        #expect(settingsCalls == 0)
        #expect(runnerCalls == 0)
        await fixture.cleanup()
    }

    @Test func requestStartForwardsRetryIntentAndHonorsAdmission() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let coordinator = fixture.coordinator
        var forwarded: [Bool] = []
        var admitted = false
        coordinator.canBeginProcessing = { admitted }
        coordinator.onStart = { forwarded.append($0) }

        coordinator.requestStart()
        coordinator.requestStart(retryFailed: true)
        #expect(forwarded.isEmpty)

        admitted = true
        coordinator.requestStart()
        coordinator.requestStart(retryFailed: true)
        #expect(forwarded == [false, true])
        await fixture.cleanup()
    }

    @Test func checkpointPreservesStageNamesSRTAndReceiptAcrossPauseAndRetry() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let coordinator = fixture.coordinator
        let itemID = try #require(coordinator.job.items.first?.id)
        try await fixture.store.recordPhotosReceipt("receipt-123", jobID: coordinator.job.id, itemID: itemID)
        let names = BatchCaptionQueueOutputNames(srtFilename: "Interview.srt", movieFilename: "Interview_자막.mov")
        let partialSRTProof = BatchCaptionQueueFileProof(byteCount: 42, sha256: "partial-srt-proof")
        let barrier = MainActorBarrier()
        var checkpointStored = false
        coordinator.runner = { _, original, checkpoint in
            var midstage = original
            midstage.phase = .exporting
            midstage.completedStages = [.vad, .autoCaption]
            midstage.outputNames = names
            midstage.srtProof = partialSRTProof
            midstage.srtDelivered = true
            midstage.photosDeliveryAttempted = true
            try await checkpoint(midstage)
            checkpointStored = true
            await barrier.wait()
            return midstage
        }

        coordinator.start()
        try await Self.waitUntil { checkpointStored }
        coordinator.pause()
        barrier.release()
        try await Self.waitUntil { !coordinator.isStopping && coordinator.job.phase == .paused }

        let restored = try #require(try await fixture.store.restore())
        let savedItem = try #require(restored.items.first)
        #expect(savedItem.phase == .paused)
        #expect(savedItem.completedStages == [.vad, .autoCaption])
        #expect(savedItem.outputNames == names)
        #expect(savedItem.srtProof == partialSRTProof)
        #expect(savedItem.srtDelivered)
        #expect(savedItem.photosDeliveryAttempted)
        #expect(try await fixture.store.photosReceipt(jobID: restored.id, itemID: itemID) == "receipt-123")

        let retry = try await Fixture.restore(store: fixture.store)
        let retryBarrier = MainActorBarrier()
        var retrySawCheckpoint = false
        retry.runner = { _, item, _ in
            retrySawCheckpoint = item.completedStages == [.vad, .autoCaption]
                && item.outputNames == names && item.srtProof == partialSRTProof && item.srtDelivered
            let receipt = try await retry.store.photosReceipt(jobID: retry.job.id, itemID: itemID)
            #expect(receipt == "receipt-123")
            await retryBarrier.wait()
            var completed = item
            completed.phase = .completed
            return completed
        }
        retry.start()
        try await Self.waitUntil { retrySawCheckpoint }
        retryBarrier.release()
        try await Self.waitUntil { retry.job.phase == .completed && !retry.isStopping }
        #expect(retrySawCheckpoint)
        retry.runner = nil
        await fixture.cleanup()
    }

    @Test func ETAUsesFinishedSamplesAndRemainsUnknownForZeroDuration() async throws {
        let fixture = try await Fixture.make(itemCount: 2, firstItemCompleted: true)
        let coordinator = fixture.coordinator
        var sampledEstimate: Double?
        coordinator.runner = { _, item, _ in
            coordinator.updateProgress(0.25, force: true)
            sampledEstimate = coordinator.estimatedRemainingSeconds
            var completed = item
            completed.phase = .completed
            return completed
        }
        coordinator.start()
        try await Self.waitUntil { coordinator.job.phase == .completed && !coordinator.isStopping }
        #expect(sampledEstimate == 7.5)
        #expect(coordinator.estimatedRemainingSeconds == 0)
        await fixture.cleanup()

        let zeroDurationFixture = try await Fixture.make(itemCount: 1, zeroDuration: true)
        let zeroDurationCoordinator = zeroDurationFixture.coordinator
        var zeroDurationEstimate: Double = .infinity
        zeroDurationCoordinator.runner = { _, item, _ in
            zeroDurationCoordinator.updateProgress(0.25, force: true)
            zeroDurationEstimate = zeroDurationCoordinator.estimatedRemainingSeconds ?? .nan
            var completed = item
            completed.phase = .completed
            return completed
        }
        zeroDurationCoordinator.start()
        try await Self.waitUntil { zeroDurationCoordinator.job.phase == .completed && !zeroDurationCoordinator.isStopping }
        #expect(zeroDurationEstimate.isNaN)
        await zeroDurationFixture.cleanup()
    }

    @Test func cardsCanMoveAndBeRemovedWithoutChangingRemainingItems() async throws {
        let fixture = try await Fixture.make(itemCount: 3)
        let c = fixture.coordinator
        let original = c.job.items
        c.move(original[2].id, by: -2)
        #expect(c.job.items == [original[2], original[0], original[1]])
        c.move(original[2].id, by: -1)
        #expect(c.job.items.first == original[2])
        c.remove(original[0].id)
        #expect(c.job.items == [original[2], original[1]])
        let saved = try await Self.waitForSavedItems(c)
        #expect(saved.items == [original[2], original[1]])
        await fixture.cleanup()
    }

    @Test func uniqueImportsAreAddedInSelectionOrderWithoutPromptOrExecution() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let original = c.job.items[0]
        let first = BatchCaptionQueueItem(source: .photos("new-a"), displayName: "A.mov")
        let second = BatchCaptionQueueItem(source: .photos("new-b"), displayName: "B.mov")
        await c.offerImportedItems([first, second, first], jobID: c.job.id)
        #expect(c.pendingDuplicateAddition == nil)
        #expect(c.job.items.map(\.displayName) == [original.displayName, "A.mov", "B.mov"])
        #expect(c.job.items.first == original)
        #expect(!c.isRunning)
        #expect(Set(c.job.items.map(\.id)).count == 3)
        await fixture.cleanup()
    }

    @Test func cancellingDuplicateImportLeavesTheWholeBatchUnchanged() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let original = c.job
        await c.offerImportedItems([original.items[0],
            .init(source: .photos("new"), displayName: "New.mov")], jobID: c.job.id)
        #expect(c.job == original)
        #expect(c.isDuplicateConfirmationPresented)
        #expect(c.pendingDuplicateAddition?.duplicateNames == [original.items[0].displayName])
        c.cancelDuplicateAddition()
        #expect(c.job == original)
        #expect(c.pendingDuplicateAddition == nil)
        #expect(!c.isDuplicateConfirmationPresented)
        #expect(try await fixture.store.restore() == original)
        await fixture.cleanup()
    }

    @Test func excludingDuplicatesAddsOnlyNewItemsAndKeepsCompletedResults() async throws {
        let fixture = try await Fixture.make(itemCount: 1, firstItemCompleted: true)
        let c = fixture.coordinator
        let original = c.job.items[0]
        await c.offerImportedItems([original, .init(source: .photos("new"), displayName: "New.mov")], jobID: c.job.id)
        let request = try #require(c.pendingDuplicateAddition)
        c.resolveDuplicateAddition(request.id, includeDuplicates: false)
        #expect(c.job.items.count == 2)
        #expect(c.job.items[0] == original)
        #expect(c.job.items[1].displayName == "New.mov")
        #expect(c.pendingDuplicateAddition == nil)
        let saved = try await Self.waitForSavedItems(c)
        #expect(saved.items == c.job.items)
        await fixture.cleanup()
    }

    @Test func approvedDuplicatesReceiveIndependentCleanItemState() async throws {
        let fixture = try await Fixture.make(itemCount: 1, firstItemCompleted: true)
        let c = fixture.coordinator
        let original = c.job.items[0]
        await c.offerImportedItems([original], jobID: c.job.id)
        let request = try #require(c.pendingDuplicateAddition)
        c.resolveDuplicateAddition(request.id, includeDuplicates: true)
        #expect(c.job.items.count == 2)
        let duplicate = c.job.items[1]
        #expect(c.job.items[0] == original)
        #expect(duplicate.id != original.id)
        #expect(duplicate.source == original.source)
        #expect(duplicate.phase == .ready)
        #expect(duplicate.completedStages.isEmpty)
        #expect(duplicate.outputNames == nil)
        #expect(duplicate.processingSeconds == 0)
        #expect(!duplicate.srtDelivered && !duplicate.movieDelivered)
        _ = try await Self.waitForSavedItems(c)
        c.resolveDuplicateAddition(request.id, includeDuplicates: true)
        #expect(c.job.items.count == 2)
        await fixture.cleanup()
    }

    @Test func completedAndStoppedQueuesAllowEditingWithPreservedOutputs() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        for phase in [BatchCaptionQueuePhase.completed, .stopped] {
            var job = fixture.coordinator.job
            job.phase = phase
            job.items[0].phase = .completed
            job.items[0].outputNames = .init(srtFilename: "Clip.srt", movieFilename: "Clip_자막.mov")
            try await fixture.store.save(job)
            let c = try await Fixture.restore(store: fixture.store)
            #expect(c.canEditQueue)
            c.move(job.items[0].id, by: 1)
            c.remove(job.items[1].id)
            #expect(c.job.items == [job.items[0]])
            await c.offerImportedItems([.init(source: .photos("new"), displayName: "New.mov")], jobID: job.id)
            #expect(c.job.items[0] == job.items[0])
            #expect(c.job.items.count == 2)
            #expect(c.job.phase == .stopped)
            _ = try await Self.waitForSavedItems(c)
        }
        await fixture.cleanup()
    }

    @Test func runningAndPausedQueuesRejectCardEditsAndImports() async throws {
        let fixture = try await Fixture.make(itemCount: 2)
        let c = fixture.coordinator
        let barrier = MainActorBarrier()
        var entered = false
        c.runner = { _, item, _ in entered = true; await barrier.wait(); return item }
        c.start()
        try await Self.waitUntil { entered }
        let ids = c.job.items.map(\.id)
        for _ in 0..<2 {
            #expect(!c.canEditQueue)
            c.move(ids[0], by: 1)
            c.remove(ids[0])
            await c.offerImportedItems([.init(source: .photos("new"), displayName: "New.mov")], jobID: c.job.id)
            #expect(c.job.items.map(\.id) == ids)
            #expect(c.pendingDuplicateAddition == nil)
            c.pause()
        }
        barrier.release()
        try await Self.waitUntil { !c.isStopping }
        await fixture.cleanup()
    }

    @Test func clearedQueueRejectsOldImportsAndDuplicateConfirmation() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let old = c.job
        await c.offerImportedItems(old.items, jobID: old.id)
        let request = try #require(c.pendingDuplicateAddition)
        c.clear()
        let newID = c.job.id
        await c.offerImportedItems(old.items, jobID: old.id)
        c.resolveDuplicateAddition(request.id, includeDuplicates: true)
        #expect(c.job.id == newID)
        #expect(c.job.items.isEmpty)
        #expect(c.pendingDuplicateAddition == nil)
        _ = try await Self.waitForSavedItems(c)
        await fixture.cleanup()
    }

    @Test func sameFilenameWithDifferentSourcesIsNotADuplicate() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        let sameName = BatchCaptionQueueItem(source: .photos("different-source"), displayName: c.job.items[0].displayName)
        await c.offerImportedItems([sameName], jobID: c.job.id)
        #expect(c.job.items.count == 2)
        #expect(c.pendingDuplicateAddition == nil)
        await fixture.cleanup()
    }

    @Test func duplicateConfirmationBlocksStartingUntilTheUserDecides() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        var calls = 0
        c.runner = { _, item, _ in calls += 1; return item }
        await c.offerImportedItems(c.job.items, jobID: c.job.id)
        c.start()
        #expect(!c.isRunning)
        #expect(calls == 0)
        #expect(c.job.phase == .draft)
        c.cancelDuplicateAddition()
        await fixture.cleanup()
    }

    @Test func filePathAliasesPromptForTheExistingSource() async throws {
        let fixture = try await Fixture.make(itemCount: 1)
        let c = fixture.coordinator
        c.clear()
        let url = fixture.folderURL.appendingPathComponent("Source.mp4")
        await c.offerImportedItems([.init(source: .file(.init(url: url)), displayName: "Source.mp4")], jobID: c.job.id)
        let alias = fixture.folderURL.appendingPathComponent("child/../Source.mp4")
        await c.offerImportedItems([.init(source: .file(.init(url: alias)), displayName: "Source.mp4")], jobID: c.job.id)
        #expect(c.job.items.count == 1)
        #expect(c.pendingDuplicateAddition?.duplicateNames == ["Source.mp4"])
        c.cancelDuplicateAddition()
        await fixture.cleanup()
    }

    /// One-second, two-frame silent MP4 for real file admission/metadata only.
    /// This fixture is not SD-card, recognition, export or listening evidence.
    private static func makeAdmissionFile(fixture: Fixture, name: String) throws -> URL {
        let encoded = """
            AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDEAAAMxbW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAA+gAAQAAAQAAAAAAAAAAAAAAAAEAAAAA
            AAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAlx0cmFrAAAAXHRraGQAAAADAAAAAAAAAAAAAAAB
            AAAAAAAAA+gAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAACAAAAAgAAAAAAAkZWR0cwAAABxlbHN0AAAAAAAA
            AAEAAAPoAAAAAAABAAAAAAHUbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAABAAAAAQABVxAAAAAAALWhkbHIAAAAAAAAAAHZpZGUAAAAAAAAAAAAAAABWaWRl
            b0hhbmRsZXIAAAABf21pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAT9zdGJsAAAAv3N0c2QA
            AAAAAAAAAQAAAK9hdmMxAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAACAAIABIAAAASAAAAAAAAAABFExhdmM2My4xLjEwMiBsaWJ4MjY0AAAAAAAAAAAAAAAA
            GP//AAAANWF2Y0MBZAAK/+EAGGdkAAqs2UlsBEAAAAMAQAAAAwEDxIllgAEABmjr48siwP34+AAAAAAQcGFzcAAAAAEAAAABAAAAFGJ0cnQAAAAAAAAWuAAA
            AAAAAAAYc3R0cwAAAAAAAAABAAAAAgAAIAAAAAAUc3RzcwAAAAAAAAABAAAAAQAAABxzdHNjAAAAAAAAAAEAAAABAAAAAgAAAAEAAAAcc3RzegAAAAAAAAAA
            AAAAAgAAAsoAAAANAAAAFHN0Y28AAAAAAAAAAQAAA2EAAABhdWR0YQAAAFltZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAAAAAAAAAAAAAAACxp
            bHN0AAAAJKl0b28AAAAcZGF0YQAAAAEAAAAATGF2ZjYzLjEuMTAyAAAACGZyZWUAAALfbWRhdAAAAq0GBf//qdxF6b3m2Ui3lizYINkj7u94MjY0IC0gY29y
            ZSAxNjUgcjMyMjIgYjM1NjA1YSAtIEguMjY0L01QRUctNCBBVkMgY29kZWMgLSBDb3B5bGVmdCAyMDAzLTIwMjUgLSBodHRwOi8vd3d3LnZpZGVvbGFuLm9y
            Zy94MjY0Lmh0bWwgLSBvcHRpb25zOiBjYWJhYz0xIHJlZj0zIGRlYmxvY2s9MTowOjAgYW5hbHlzZT0weDM6MHgxMTMgbWU9aGV4IHN1Ym1lPTcgcHN5PTEg
            cHN5X3JkPTEuMDA6MC4wMCBtaXhlZF9yZWY9MSBtZV9yYW5nZT0xNiBjaHJvbWFfbWU9MSB0cmVsbGlzPTEgOHg4ZGN0PTEgY3FtPTAgZGVhZHpvbmU9MjEs
            MTEgZmFzdF9wc2tpcD0xIGNocm9tYV9xcF9vZmZzZXQ9LTIgdGhyZWFkcz0xIGxvb2thaGVhZF90aHJlYWRzPTEgc2xpY2VkX3RocmVhZHM9MCBucj0wIGRl
            Y2ltYXRlPTEgaW50ZXJsYWNlZD0wIGJsdXJheV9jb21wYXQ9MCBjb25zdHJhaW5lZF9pbnRyYT0wIGJmcmFtZXM9MyBiX3B5cmFtaWQ9MiBiX2FkYXB0PTEg
            Yl9iaWFzPTAgZGlyZWN0PTEgd2VpZ2h0Yj0xIG9wZW5fZ29wPTAgd2VpZ2h0cD0yIGtleWludD0yNTAga2V5aW50X21pbj0yIHNjZW5lY3V0PTQwIGludHJh
            X3JlZnJlc2g9MCByY19sb29rYWhlYWQ9NDAgcmM9Y3JmIG1idHJlZT0xIGNyZj0yMy4wIHFjb21wPTAuNjAgcXBtaW49MCBxcG1heD02OSBxcHN0ZXA9NCBp
            cF9yYXRpbz0xLjQwIGFxPTE6MS4wMACAAAAAFWWIhAAU//73x0/ApurcIsucSQB/4QAAAAlBmiFsQS/+tcA=
            """
        let data = try #require(Data(base64Encoded: encoded, options: .ignoreUnknownCharacters))
        let url = fixture.root.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func waitForSavedItems(_ c: BatchCaptionQueueCoordinator) async throws -> BatchCaptionQueueJob {
        let expected = c.job.items
        for _ in 0..<2_000 {
            if let saved = try await c.store.restore(), saved.id == c.job.id, saved.items == expected { return saved }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw QueueRunnerError.waitTimedOut
    }

    private static func settings(autoCaptionEnabled: Bool) -> BatchCaptionQueueSettings {
        let defaults = TaptionProjectUserSettingsAsset.default
        var editor = EditorInterfaceSettings.factoryDefault
        editor.autoCaptionEnabled = autoCaptionEnabled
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
        return BatchCaptionQueueSettings(
            project: project,
            audioPipeline: AudioEnhancementPipelineSettings(),
            applyAudioFilter: false,
            translation: .initial
        )
    }

    private static func waitUntil(
        attempts: Int = 2_000,
        condition: @MainActor () -> Bool
    ) async throws {
        for _ in 0..<attempts {
            if condition() { return }
            await Task.yield()
            try await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out waiting for coordinator state transition.")
        throw QueueRunnerError.waitTimedOut
    }

    @MainActor
    private final class Fixture {
        let root: URL
        let folderURL: URL
        let store: BatchCaptionQueueStore
        let coordinator: BatchCaptionQueueCoordinator

        private init(root: URL, folderURL: URL, store: BatchCaptionQueueStore,
                     coordinator: BatchCaptionQueueCoordinator) {
            self.root = root
            self.folderURL = folderURL
            self.store = store
            self.coordinator = coordinator
        }

        static func make(itemCount: Int, includeSettings: Bool = true,
                         firstItemCompleted: Bool = false, zeroDuration: Bool = false,
                         firstItemName: String? = nil) async throws -> Fixture {
            let root = FileManager.default.temporaryDirectory
                .appendingPathComponent("batch-caption-coordinator-\(UUID().uuidString)", isDirectory: true)
            let folder = root.appendingPathComponent("photos-output", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("store", isDirectory: true))
            var job = BatchCaptionQueueJob()
            if includeSettings { job.settings = BatchCaptionQueueCoordinatorTests.settings(autoCaptionEnabled: true) }
            job.photosOutputFolder = BatchCaptionQueueAccessReference(url: folder)
            job.items = (0..<itemCount).map { index in
                BatchCaptionQueueItem(source: .photos("mock-photo-\(index)"), displayName: index == 0 ? firstItemName ?? "Clip-\(index).mov" : "Clip-\(index).mov",
                    media: BatchCaptionQueueMediaInfo(duration: index == 0 && firstItemCompleted ? 10 :
                        (zeroDuration ? 0 : 5), fps: 30, width: 1920, height: 1080))
            }
            if firstItemCompleted, !job.items.isEmpty {
                job.items[0].phase = .completed
                job.items[0].processingSeconds = 20
            }
            try await store.save(job)
            let coordinator = try await restore(store: store)
            return Fixture(root: root, folderURL: folder, store: store, coordinator: coordinator)
        }

        static func restore(store: BatchCaptionQueueStore, projectDirectory: URL? = nil,
                            createProjectDirectory: Bool = true) async throws -> BatchCaptionQueueCoordinator {
            let storeRoot = await store.rootURL
            let project = projectDirectory ?? storeRoot.deletingLastPathComponent().appendingPathComponent("project", isDirectory: true)
            if createProjectDirectory { try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true) }
            let coordinator = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
                subtitleProjectDirectoryURL: project)
            await coordinator.restoreIfNeeded()
            guard coordinator.hasItems else { throw QueueRunnerError.restoreFailed }
            return coordinator
        }

        func cleanup() async {
            coordinator.runner = nil
            guard await Self.waitForCoordinator(coordinator) else {
                Issue.record("Coordinator did not stop before its temporary fixture was removed.")
                return
            }
            try? FileManager.default.removeItem(at: root)
        }

        private static func waitForCoordinator(_ coordinator: BatchCaptionQueueCoordinator) async -> Bool {
            for _ in 0..<2_000 {
                if !coordinator.isStopping && !coordinator.isRunning { return true }
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(1))
            }
            return false
        }
    }

    @MainActor
    private final class MainActorBarrier {
        private var continuation: CheckedContinuation<Void, Never>?
        private var isReleased = false

        func wait() async {
            guard !isReleased else { return }
            await withCheckedContinuation { continuation in
                self.continuation = continuation
            }
        }

        func release() {
            isReleased = true
            continuation?.resume()
            continuation = nil
        }
    }

    private enum QueueRunnerError: Error {
        case expectedFailure, waitTimedOut, restoreFailed
    }
}
