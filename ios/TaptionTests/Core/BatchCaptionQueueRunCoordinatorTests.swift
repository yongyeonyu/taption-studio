import AVFoundation
import TaptionCoreEngine
import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueRunCoordinatorTests {
    @Test(.tags(.timingSensitive)) func allOffSavesSeparateSRTFilesIncludingSilenceWithoutRecognition() async throws {
        let f = try await Fixture.make(phases: [.completed, .completed])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        let exporter = CollectionQueueOutputCoordinator()
        var starts = 0, outputs = 0
        let original = q.job
        run.export = { delivery, completion in
            outputs += 1
            #expect(delivery.output == .srt && delivery.destination == .files)
            exporter.pendingRequest = .init(scope: .individual, kind: .srt, destination: .files)
            return exporter.start(queue: q, directory: delivery.directory, prepare: { _, item in
                Self.child(item, silent: item.id == original.items[1].id)
            }, protectEditor: {}, style: .init(), canvas: .default, completion: { result in
                #expect(!exporter.isRunning && !q.isForegroundOpening && q.canEditQueue)
                completion(result)
            })
        }
        #expect(run.selectedVideos.isEmpty && q.canStartWithOutput && !q.canStart)
        run.requestStart(queue: q) { _ in starts += 1 }
        let preparationSession = try #require(run.preparationSession)
        #expect(preparationSession.isActive)
        #expect(outputs == 0 && starts == 0 && !q.canRemoveCompleted)
        run.choose(.photos)
        #expect(run.phase == .destination(.srt))
        run.choose(.files)
        run.chooseFolder(f.output)
        try await Self.wait { !run.isActive }
        #expect(starts == 0 && outputs == 1 && q.job == original)
        #expect(run.preparationSession == nil && !preparationSession.isActive)
        let first = try String(contentsOf: f.output.appendingPathComponent("Clip-0.srt"), encoding: .utf8)
        #expect(first.contains("00:00:00,000 --> 00:00:01,000") && first.contains("caption"))
        #expect(try Data(contentsOf: f.output.appendingPathComponent("Clip-1.srt")).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: f.output.appendingPathComponent("TaptionCollection.srt").path))
    }

    @Test func threeOutputsWaitForEveryDestinationAndRunSeriallyAfterSRT() async throws {
        let f = try await Fixture.make(phases: [.completed])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        for video in BatchCaptionQueueRunCoordinator.Video.allCases { run.toggle(video) }
        run.toggle(.burnedVideo); run.toggle(.burnedVideo)
        var deliveries: [BatchCaptionQueueRunCoordinator.Delivery] = []
        var completions: [BatchCaptionQueueRunCoordinator.Completion] = []
        var authorizations = 0
        run.authorizePhotos = { authorizations += 1 }
        run.export = { delivery, completion in deliveries.append(delivery); completions.append(completion); return true }
        run.requestStart(queue: q) { _ in Issue.record("Completed queue must not recognize again") }
        #expect(run.phase == .captionChoice)
        run.chooseCaptions(.reuse)
        run.toggle(.cutVideo)
        #expect(run.selectedVideos.count == 3)
        run.choose(.files); run.chooseFolder(f.output)
        #expect(run.phase == .destination(.video(.subtitleVideo)))
        run.choose(.photos)
        // The second Files output reuses the folder chosen for the first: no second picker.
        q.pickerPurpose = nil
        run.choose(.files)
        #expect(q.pickerPurpose == nil)
        #expect(run.phase == .destination(.video(.cutVideo)) && deliveries.isEmpty)
        run.choose(.photos)
        try await Self.wait { deliveries.count == 1 }
        #expect(deliveries.map(\.output) == [.srt] && authorizations == 1)
        for index in 0..<3 {
            completions[index](.success(()))
            #expect(deliveries.count == index + 2)
        }
        #expect(deliveries.map(\.output) == [.srt, .video(.subtitleVideo), .video(.burnedVideo), .video(.cutVideo)])
        #expect(deliveries.map(\.destination) == [.files, .photos, .files, .photos])
        completions[3](.success(()))
        #expect(!run.isActive && q.canEditQueue)
    }

    @Test func cancelledFolderAndLatePhotosPermissionCannotStartOrExport() async throws {
        let f = try await Fixture.make(phases: [.ready])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        var starts = 0, exports = 0
        run.export = { _, _ in exports += 1; return true }
        run.requestStart(queue: q) { _ in starts += 1 }
        run.choose(.files)
        run.cancel()
        run.chooseFolder(f.output)
        #expect(!run.isActive && q.canEditQueue && starts == 0 && exports == 0)
        run.toggle(.cutVideo)
        var permission: CheckedContinuation<Void, Never>?
        run.authorizePhotos = { await withCheckedContinuation { permission = $0 } }
        run.requestStart(queue: q) { _ in starts += 1 }
        run.choose(.files); run.chooseFolder(f.output); run.choose(.photos)
        try await Self.wait { permission != nil }
        run.cancel()
        permission?.resume()
        await Task.yield()
        #expect(!run.isActive && !q.isForegroundOpening && starts == 0 && exports == 0)
    }

    @Test func outputFailureAndCancellationNeverAdvanceToAnotherVideo() async throws {
        let f = try await Fixture.make(phases: [.completed])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        run.toggle(.subtitleVideo)
        var completions: [BatchCaptionQueueRunCoordinator.Completion] = []
        var cancelled = 0
        run.cancelExport = { cancelled += 1 }
        run.export = { _, completion in completions.append(completion); return true }
        func start() { run.requestStart(queue: q) { _ in }; run.chooseCaptions(.reuse); run.choose(.files); run.chooseFolder(f.output); run.choose(.files) }
        start()
        try await Self.wait { completions.count == 1 }
        q.message = "fixture failure"
        completions[0](.failure(Failure.expected))
        #expect(!run.isActive && completions.count == 1 && q.message == "fixture failure")
        start()
        try await Self.wait { completions.count == 2 }
        run.cancel()
        completions[1](.success(()))
        #expect(cancelled == 1 && completions.count == 2 && !run.isActive)
    }

    @Test func pendingCaptionsRetryOnceThenExportAllSuccessfulCardsAfterCleanup() async throws {
        let f = try await Fixture.make(phases: [.completed, .ready, .ready])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        let completed = q.job.items[0]
        let failureID = q.job.items[2].id
        var calls: [UUID] = [], exports = 0
        q.runner = { job, item, _ in
            calls.append(item.id)
            if item.id == failureID { throw Failure.expected }
            return try await f.completed(item, job: job)
        }
        run.export = { _, completion in
            #expect(!q.isStopping && !q.isRunning && q.canEditQueue)
            #expect(q.job.items.filter(\.canOpen).count == 2)
            exports += 1; completion(.success(())); return true
        }
        run.requestStart(queue: q) { retry in q.start(retryFailed: retry) }
        run.choose(.files); run.chooseFolder(f.output)
        try await Self.wait { !run.isActive }
        #expect(calls == [q.job.items[1].id, failureID, failureID])
        #expect(q.job.items[0] == completed && q.failedCount == 1 && exports == 1)
        #expect(q.message == BatchCaptionQueueStrings.finishedWithFailures)
    }

    @Test func pauseResumesWithSameDestinationsAndExportsOnlyAfterCompletion() async throws {
        let f = try await Fixture.make(phases: [.ready])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        var calls = 0, exports = 0
        q.runner = { job, item, _ in
            calls += 1
            if calls == 1 { try await Task.sleep(for: .seconds(10)) }
            return try await f.completed(item, job: job)
        }
        run.export = { _, completion in exports += 1; completion(.success(())); return true }
        run.requestStart(queue: q) { retry in q.start(retryFailed: retry) }
        run.choose(.files); run.chooseFolder(f.output)
        try await Self.wait { calls == 1 }
        q.pause()
        try await Self.wait { run.phase == .paused }
        #expect(exports == 0 && !q.isOutputMenuPresented)
        run.requestStart(queue: q) { _ in Issue.record("Resume must retain the pending run") }
        try await Self.wait { !run.isActive }
        #expect(calls == 2 && exports == 1)
    }

    @Test func projectFolderCancellationReleasesOutputIntent() async throws {
        let f = try await Fixture.make(phases: [.ready], createProjectFolder: false)
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        var calls = 0
        q.runner = { _, item, _ in calls += 1; return item }
        run.requestStart(queue: q) { retry in q.start(retryFailed: retry) }
        run.choose(.files); run.chooseFolder(f.output)
        try await Self.wait { q.isProjectFolderCreationPresented }
        #expect(q.isDocumentLocked && !q.canEditQueue)
        q.cancelProjectFolderCreation()
        #expect(!run.isActive && !q.isForegroundOpening && calls == 0 && q.canStartWithOutput)
    }

    private enum Failure: Error { case expected, timeout }

    @Test func captionChoiceCancelPreservesQueueAndReuseOnlyRecognizesMissingItems() async throws {
        let f = try await Fixture.make(phases: [.completed, .ready])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        let original = q.job
        var calls: [UUID] = [], outputs: [BatchCaptionQueueRunCoordinator.Output] = []
        q.runner = { job, item, _ in calls.append(item.id); return try await f.completed(item, job: job) }
        run.export = { delivery, done in outputs.append(delivery.output); done(.success(())); return true }
        run.toggle(.subtitleVideo); run.toggle(.burnedVideo)
        func start() { run.requestStart(queue: q) { q.start(retryFailed: $0) } }
        start()
        #expect(run.phase == .captionChoice && q.isOutputMenuPresented)
        run.cancel()
        run.chooseCaptions(.regenerate)
        #expect(q.job == original && calls.isEmpty && outputs.isEmpty && q.canEditQueue)
        start(); run.chooseCaptions(.reuse)
        run.choose(.files); run.chooseFolder(f.output); for _ in 1..<3 { run.choose(.files) }
        try await Self.wait { !run.isActive }
        #expect(calls == [original.items[1].id])
        #expect(q.job.items[0] == original.items[0])
        #expect(outputs == [.srt, .video(.subtitleVideo), .video(.burnedVideo)])
    }

    @Test func regenerateCreatesIndependentInputsAndRecognizesOnceBeforeTwoVideos() async throws {
        let f = try await Fixture.make(phases: [.completed, .completed])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun
        let old = q.job.items[0]
        let oldURL = try await q.store.projectURL(jobID: q.job.id, itemID: old.id, revisionID: old.artifactRevisionID)
        // A `.finalier` checkpoint is a package: its head ledger binds every file.
        let oldProof = try BatchCaptionQueueProjectProofs.packageProof(at: oldURL)
        var calls: [UUID] = [], outputs: [BatchCaptionQueueRunCoordinator.Output] = []
        var capturedInput: URL?
        q.runner = { job, item, _ in
            calls.append(item.id)
            if item.id == old.id {
                let input = try #require(item.reanalysisProject?.url)
                capturedInput = input
                #expect(input != oldURL && item.artifactRevisionID != old.artifactRevisionID)
                #expect(try BatchCaptionQueueProjectProofs.packageProof(at: input) == oldProof)
                #expect(item.completedStages.isEmpty)
            }
            return try await f.completed(item, job: job)
        }
        run.export = { delivery, done in
            #expect(calls == [old.id, q.job.items[1].id])
            outputs.append(delivery.output); done(.success(())); return true
        }
        run.toggle(.subtitleVideo); run.toggle(.burnedVideo)
        run.requestStart(queue: q) { retry in
            q.start(settings: q.job.settings?.enablingCaptionGeneration, retryFailed: retry,
                regenerationInputs: run.regenerationInputs)
        }
        run.chooseCaptions(.regenerate)
        #expect(q.job.items[0] == old && calls.isEmpty)
        run.choose(.files); run.chooseFolder(f.output); for _ in 1..<3 { run.choose(.files) }
        try await Self.wait { !run.isActive }
        #expect(calls == [old.id, q.job.items[1].id])
        #expect(outputs == [.srt, .video(.subtitleVideo), .video(.burnedVideo)])
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: oldURL) == oldProof)
        #expect(capturedInput != nil && run.regenerationInputs.isEmpty)
    }

    @Test func regenerateDestinationCancellationAndLatePreparationDoNotResetCaptions() async throws {
        let f = try await Fixture.make(phases: [.completed])
        defer { f.remove() }
        let q = f.queue, run = q.outputRun, original = q.job
        run.toggle(.burnedVideo)
        var starts = 0
        func start() { run.requestStart(queue: q) { _ in starts += 1 }; run.chooseCaptions(.regenerate) }
        start(); run.cancel()
        #expect(q.job == original && starts == 0)
        var blocked: CheckedContinuation<Void, Never>?
        run.protectEditorBeforeRegeneration = { await withCheckedContinuation { blocked = $0 } }
        start()
        run.choose(.files); run.chooseFolder(f.output); run.choose(.files)
        try await Self.wait { blocked != nil }
        run.cancel(); blocked?.resume()
        await Task.yield()
        #expect(q.job == original && starts == 0 && !run.isActive && run.regenerationInputs.isEmpty)
    }
    private static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<1_000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting for the output run")
        throw Failure.timeout
    }
    private static func child(_ item: BatchCaptionQueueItem, silent: Bool) -> CollectionCutExportCoordinator.PreparedChild {
        let source = URL(fileURLWithPath: "/tmp/fixture.mov")
        let clip = makeNLESaveClip(id: item.id.uuidString, order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30, sourceMediaFrameCount: 30)
        return .init(id: item.id, name: item.displayName, clips: [clip], assets: [AVURLAsset(url: source)],
            cues: silent ? [] : [.init(start: .zero, end: CMTime(value: 1, timescale: 1), text: "caption")],
            subtitles: silent ? [] : [.init(index: 1, start: 0, end: 1, text: "caption")],
            fps: 30, outputFPS: 30, sourceSize: .init(width: 320, height: 180), accessURLs: [])
    }
    @MainActor
    private struct Fixture {
        let root: URL
        let output: URL
        let queue: BatchCaptionQueueCoordinator
        static func make(phases: [BatchCaptionQueueItemPhase], createProjectFolder: Bool = true) async throws -> Fixture {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("QueueRun-\(UUID())")
            let output = root.appendingPathComponent("output")
            let project = root.appendingPathComponent("project")
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            if createProjectFolder { try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true) }
            let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
            var job = BatchCaptionQueueJob()
            let defaults = TaptionProjectUserSettingsAsset.default
            var editor = defaults.editorInterfaceSettings
            editor.autoCaptionEnabled = true
            let settings = TaptionProjectUserSettingsAsset(subtitleStyle: defaults.subtitleStyle,
                editorInterfaceSettings: editor, videoCanvasDisplaySettings: defaults.videoCanvasDisplaySettings,
                clipAnalysisPrecisionStep: defaults.clipAnalysisPrecisionStep,
                autoCutBoundaryDuringVADEnabled: defaults.autoCutBoundaryDuringVADEnabled,
                subtitleAutoSnapToCutEnabled: defaults.subtitleAutoSnapToCutEnabled)
            job.settings = .init(project: settings, audioPipeline: .init(), applyAudioFilter: false, translation: .initial)
            job.items = phases.enumerated().map { index, phase in
                var item = BatchCaptionQueueItem(source: .photos("fixture-\(index)"), displayName: "Clip-\(index).mov")
                item.phase = phase; item.hasProjectSnapshot = phase.isSuccessful; return item
            }
            for index in job.items.indices where job.items[index].phase.isSuccessful {
                job.items[index] = try await checkpoint(job.items[index], jobID: job.id, store: store)
            }
            if phases.allSatisfy(\.isSuccessful) { job.phase = .completed }
            try await store.save(job)
            let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false, subtitleProjectDirectoryURL: project)
            await queue.restoreIfNeeded()
            return .init(root: root, output: output, queue: queue)
        }
        func completed(_ item: BatchCaptionQueueItem, job: BatchCaptionQueueJob) async throws -> BatchCaptionQueueItem {
            try await Self.checkpoint(item, jobID: job.id, store: queue.store)
        }
        private static func checkpoint(_ item: BatchCaptionQueueItem, jobID: UUID,
                                       store: BatchCaptionQueueStore) async throws -> BatchCaptionQueueItem {
            let project = try await store.projectURL(jobID: jobID, itemID: item.id, revisionID: item.artifactRevisionID)
            try FileManager.default.createDirectory(
                at: project.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FinalierTestSupport.publishProject(at: project, text: "caption")
            var result = item
            result.phase = .completed
            result.hasProjectSnapshot = true
            result.projectProofs = try BatchCaptionQueueProjectProofs.capture(at: project, fileManager: .default)
            return result
        }
        func remove() { queue.outputRun.cancel(); queue.runner = nil; try? FileManager.default.removeItem(at: root) }
    }
}
