import AVFoundation
import TaptionCoreEngine
import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueMediaPreparationTests {
    @Test func subtitleSnapshotAvoidsPlaybackAndRejectsTamperedOrTranslatedProjects() async throws {
        let source = try #require(Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4"))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SubtitleSnapshot-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root)
        var item = BatchCaptionQueueItem(source: .file(.init(url: source)), displayName: "fixture.mp4")
        var job = BatchCaptionQueueJob()
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        let writer = ContentViewModel(batchCaptionQueueWorker: true, subtitleStyleSettings: .init())
        defer { writer.exitEditorSession() }
        writer.selectedVideoURL = source
        writer.nleTimelinePrimaryFPS = 30
        writer.nleTimelineClips = [makeNLESaveClip(id: "fixture", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 60, sourceStartFrame: 0, sourceEndFrame: 60, sourceMediaFrameCount: 236)]
        writer.videoState = .init(currentTime: 0, duration: 2, currentFrame: 0, totalFrames: 60,
            fps: 30, resolution: CGSize(width: 320, height: 180), sourceName: "fixture.mp4")
        writer.subtitles = [.init(index: 1, start: 0.2, end: 1.8, text: "Preserved caption")]
        #expect(await writer.saveProjectAsFCPXML(to: project, reason: "subtitle_export_snapshot_test"))
        let snapshot = try #require(BatchCaptionQueueProcessingAdapter.subtitleExportSnapshot(at: project))
        #expect(snapshot.importedSubtitles == writer.correctedSubtitlesForCurrentFPS())
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.hasProjectSnapshot = true
        item.phase = .completed
        job.items = [item]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        let adapter = BatchCaptionQueueProcessingAdapter(model: writer, queue: queue,
            translationRunner: { _ in fatalError("No speech work in output") }, translationProgress: { nil },
            translationCancellation: {}, selectTranslationModel: { _ in })
        let start = ProcessInfo.processInfo.systemUptime
        let prepared = try await adapter.prepareCutExport(job: job, item: item, prefersSubtitleSnapshot: true)
        defer { prepared.accessURLs.forEach { $0.stopAccessingSecurityScopedResource() } }
        #expect(prepared.subtitles == snapshot.importedSubtitles)
        #expect(prepared.clips.map(\.timelineEndFrame) == [60])
        #expect(prepared.fps == 30 && prepared.assets.count == 1)
        print("QEP014R459_SNAPSHOT_PREPARATION_MS \((ProcessInfo.processInfo.systemUptime - start) * 1_000)")
        // A presentation track in the head generation requires the existing
        // canonical restoration path; the same media without a track admits the
        // fast path (control).
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let language = SubtitleSourceLanguageProvenance(languageTag: "en", origin: .recognitionMetadata)
        let track = SubtitleTranslationTrack(
            sourceRevision: 1, sourceLanguage: language, targetLanguageTag: "ko",
            providerID: .localLLM, outputStyle: .translatedOnly,
            cues: [SubtitleTranslationCue(
                sourceSegment: .init(index: 1, start: 0.2, end: 1.8, text: "Preserved caption"),
                translatedText: "보존된 자막", requestSucceeded: true, failureDetail: nil
            )]
        )
        var translated = SubtitleTranslationProjectState.initial
        translated.isEnabled = true
        translated.sourceLanguage = language
        translated.targetLanguageTags = ["ko"]
        translated.tracks = [track]
        translated.activeTrackID = track.id
        let plainURL = root.appendingPathComponent("plain.finalier")
        let translatedURL = root.appendingPathComponent("translated.finalier")
        try FinalierTestSupport.publishProject(at: plainURL, text: "Preserved caption", mediaURL: source)
        try FinalierTestSupport.publishProject(
            at: translatedURL, text: "Preserved caption", mediaURL: source, subtitleTranslationState: translated
        )
        #expect(BatchCaptionQueueProcessingAdapter.subtitleExportSnapshot(at: plainURL) != nil)
        #expect(BatchCaptionQueueProcessingAdapter.subtitleExportSnapshot(at: translatedURL) == nil)
        // Negative control: stale canonical bytes must never authorize the fast
        // path. The package has a single generation, so no earlier valid head
        // can be recovered in its place.
        let generations = project.appendingPathComponent("Generations")
        let head = try #require(try FileManager.default.contentsOfDirectory(atPath: generations.path).sorted().last)
        try Data("tampered".utf8).write(to: generations.appendingPathComponent(head).appendingPathComponent("subtitles.json"))
        #expect(BatchCaptionQueueProcessingAdapter.subtitleExportSnapshot(at: project) == nil)
        writer.exitEditorSession()
    }

    @Test func workerTeardownPreservesSharedPreviewCacheWhileHomeCleanupStillReclaimsIt() async throws {
        let cache = TaptionManagedCacheWorkspace.previewProxyCacheDirectory()
            .appendingPathComponent("QueueOutputCache-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let preview = cache.appendingPathComponent("preview.mp4")
        let contents = Data("active shared preview".utf8)
        try contents.write(to: preview)
        defer { try? FileManager.default.removeItem(at: cache) }

        let worker = ContentViewModel(batchCaptionQueueWorker: true)
        worker.exitEditorSession()
        if let cleanup = worker.automaticCacheCleanupTask { await cleanup.value }
        #expect(worker.automaticCacheCleanupTask == nil)
        #expect(FileManager.default.fileExists(atPath: preview.path))
        if FileManager.default.fileExists(atPath: preview.path) {
            #expect(try Data(contentsOf: preview) == contents)
        }

        // Negative control: the same bytes remain an ordinary reclaimable
        // cache on a real foreground Home transition.
        let editor = ContentViewModel(previewMode: false)
        editor.exitEditorSession()
        let cleanup = try #require(editor.automaticCacheCleanupTask)
        await cleanup.value
        #expect(!FileManager.default.fileExists(atPath: preview.path))
    }

    @Test func compositionFailurePublishesTerminalWaveformAndRejectsQueuePreparation() async throws {
        let model = try Self.invalidCompositionModel()
        defer { model.exitEditorSession() }
        let adapter = Self.adapter(model)
        model.scheduleNLEMultisourcePlayerRebuild(reason: "queue_failure_regression",
            forcesEditedQueueComposition: true)
        let requestID = model.waveformRequestID
        let composition = try #require(model.nleMultisourceCompositionTask)
        await composition.value
        guard case .failed(let failedID, let message) = model.waveformLoadState else {
            Issue.record("A failed composition left queue media preparation without a terminal result.")
            return
        }
        #expect(failedID == requestID && !message.isEmpty)
        #expect(!model.waveformLoadState.isLoading)
        #expect(!model.waveformLoadState.isResolvedForPresentation)
        do {
            try await adapter.awaitProjectMedia()
            Issue.record("A failed media preparation authorized output.")
        } catch let error as BatchCaptionQueueError {
            #expect(error == .stageFailed(message))
        }
    }

    @Test func lateCompositionFailureDoesNotReplaceANewerWaveformRequest() async throws {
        let model = try Self.invalidCompositionModel()
        defer { model.exitEditorSession() }
        model.scheduleNLEMultisourcePlayerRebuild(reason: "queue_stale_failure_regression",
            forcesEditedQueueComposition: true)
        let composition = try #require(model.nleMultisourceCompositionTask)
        let replacement = UUID()
        model.waveformRequestID = replacement
        model.waveformLoadState = .loading(requestID: replacement)
        await composition.value
        #expect(model.waveformLoadState == .loading(requestID: replacement))
    }

    @Test func cancelledCompositionPublishesCancellationInsteadOfAnExportFailure() async throws {
        let model = try Self.invalidCompositionModel()
        defer { model.exitEditorSession() }
        let adapter = Self.adapter(model)
        model.scheduleNLEMultisourcePlayerRebuild(reason: "queue_composition_cancellation",
            forcesEditedQueueComposition: true)
        let requestID = model.waveformRequestID
        let composition = try #require(model.nleMultisourceCompositionTask)
        composition.cancel()
        await composition.value
        #expect(model.waveformLoadState == .cancelled(requestID: requestID))
        do {
            try await adapter.awaitProjectMedia()
            Issue.record("Cancelled composition authorized queue output.")
        } catch is CancellationError { }
    }

    @Test func terminalFailureWakesAnAlreadyWaitingQueuePreparation() async throws {
        let model = ContentViewModel(batchCaptionQueueWorker: true)
        let adapter = Self.adapter(model)
        let requestID = UUID()
        model.waveformLoadState = .loading(requestID: requestID)
        let entered = Gate()
        let waiter = Task {
            entered.open()
            try await adapter.awaitProjectMedia()
        }
        await entered.wait()
        model.waveformLoadState = .failed(requestID: requestID, message: "composition source unavailable")
        defer { waiter.cancel() }
        do {
            try await waiter.value
            Issue.record("A waiting queue advanced after a failed composition.")
        } catch let error as BatchCaptionQueueError {
            #expect(error == .stageFailed("composition source unavailable"))
        }
    }

    @Test func cancellingQueueDoesNotCancelForegroundMediaPreparationOrChangeEditorSettings() async throws {
        let model = ContentViewModel(previewMode: false)
        let original = model.editorInterfaceSettings
        let gate = Gate()
        var foregroundCancelled = false
        model.metadataLoadTask = Task {
            await gate.wait()
            foregroundCancelled = Task.isCancelled
        }
        try await Self.waitUntil { gate.hasWaiter }
        let adapter = Self.adapter(model)
        adapter.cancel()
        #expect(model.metadataLoadTask?.isCancelled == false)
        #expect(model.editorInterfaceSettings == original)
        gate.open()
        await model.metadataLoadTask?.value
        #expect(!foregroundCancelled)
        model.metadataLoadTask = nil
    }

    @Test func metadataCreatedCompositionAndDeferredWaveformCompleteBeforeReturning() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        let metadata = Gate()
        let composition = Gate()
        let deferredWaveform = Gate()
        let presentation = Gate()
        let requestID = UUID()
        var events: [String] = []
        var returned = false
        model.metadataLoadTask = Task {
            await metadata.wait()
            events.append("metadata")
            model.nleMultisourceCompositionTask = Task {
                await composition.wait()
                events.append("composition")
                model.deferredWaveformStartTask = Task {
                    await deferredWaveform.wait()
                    events.append("deferred_waveform")
                    model.waveformLoadState = .loading(requestID: requestID)
                    Task { @MainActor in
                        await presentation.wait()
                        model.waveformLoadState = .empty(requestID: requestID)
                        events.append("presented")
                    }
                }
            }
        }
        let waiter = Task {
            try await adapter.awaitProjectMedia()
            returned = true
        }
        defer {
            metadata.open(); composition.open(); deferredWaveform.open(); presentation.open()
            waiter.cancel()
        }
        try await Self.waitUntil { metadata.hasWaiter }
        #expect(!returned)
        metadata.open()
        try await Self.waitUntil { composition.hasWaiter }
        #expect(!returned)
        composition.open()
        try await Self.waitUntil { deferredWaveform.hasWaiter }
        #expect(!returned)
        deferredWaveform.open()
        try await Self.waitUntil { presentation.hasWaiter }
        #expect(!returned)
        presentation.open()
        try await waiter.value
        #expect(events == ["metadata", "composition", "deferred_waveform", "presented"])
        #expect(returned)
        #expect(model.waveformLoadState == .empty(requestID: requestID))
    }

    @Test func completedDecoderDoesNotReplaceTheOwnersTerminalPublication() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        let presentation = Gate()
        let requestID = UUID()
        var decoderCompleted = false
        var returned = false
        model.waveformLoadState = .loading(requestID: requestID)
        model.metadataLoadTask = Task { decoderCompleted = true }
        let publication = Task { @MainActor in
            await presentation.wait()
            model.waveformLoadState = .loaded(requestID: requestID, peakCount: 1, cacheLevelCount: 1)
        }
        let waiter = Task {
            try await adapter.awaitProjectMedia()
            returned = true
        }
        defer { presentation.open(); publication.cancel(); waiter.cancel() }
        try await Self.waitUntil { decoderCompleted && presentation.hasWaiter }
        #expect(!returned)
        presentation.open()
        try await waiter.value
        #expect(returned)
        #expect(model.waveformLoadState.isResolvedForPresentation)
    }

    @Test func cancellingPreparationWhileWaveformLoadsCannotAdvanceAnalysis() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        model.waveformLoadState = .loading(requestID: UUID())
        let entered = Gate()
        let waiter = Task {
            entered.open()
            try await adapter.awaitProjectMedia()
        }
        await entered.wait()
        waiter.cancel()
        do {
            try await waiter.value
            Issue.record("Cancelled preparation must not advance queue analysis.")
        } catch is CancellationError { }
    }

    @Test func cancelledWaveformResultCannotAdvanceAnalysis() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        model.waveformLoadState = .cancelled(requestID: UUID())
        do {
            try await adapter.awaitProjectMedia()
            Issue.record("A cancelled media result must not advance queue analysis.")
        } catch is CancellationError { }
    }

    private static func adapter(_ model: ContentViewModel) -> BatchCaptionQueueProcessingAdapter {
        let queue = BatchCaptionQueueCoordinator(usesContinuationLease: false)
        return BatchCaptionQueueProcessingAdapter(model: model, queue: queue,
            translationRunner: { _ in fatalError("Translation is outside media preparation.") },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
    }

    private static func invalidCompositionModel() throws -> ContentViewModel {
        let model = ContentViewModel(batchCaptionQueueWorker: true)
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-queue-source-\(UUID().uuidString).mov")
        let clip = makeNLESaveClip(id: "failed-source", order: 0, sourcePath: missing.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30,
            sourceMediaFrameCount: 30)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [clip]
        // A retained AVAsset can fail after admission (for example, if a shared
        // preview was deleted), so exercise the actual detached build failure.
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: missing)]
        return model
    }

    private static func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(3)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 1_000_000) }
        #expect(condition())
        if !condition() { throw WaitError.timeout }
    }

    private enum WaitError: Error { case timeout }

    private final class Gate {
        private var isOpen = false
        private var continuation: CheckedContinuation<Void, Never>?
        var hasWaiter: Bool { continuation != nil }
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { continuation = $0 }
        }
        func open() {
            isOpen = true
            continuation?.resume()
            continuation = nil
        }
    }
}
