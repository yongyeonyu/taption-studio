import AVFoundation
import TaptionCoreEngine
import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueProcessingTests {
    @Test(.timeLimit(.minutes(2)))
    func processingSecondNoAudioItemTracksPreviewForAutomaticSaveGuard() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QueueNoAudioPreviewIdentity-\(UUID().uuidString)", isDirectory: true)
        let projectDirectory = root.appendingPathComponent("projects", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/no_audio_fallback_8s.mp4")
        #expect(FileManager.default.fileExists(atPath: fixture.path))
        let firstURL = root.appendingPathComponent("01_no_audio.mp4")
        let secondURL = root.appendingPathComponent("02_no_audio.mp4")
        try FileManager.default.copyItem(at: fixture, to: firstURL)
        try FileManager.default.copyItem(at: fixture, to: secondURL)

        let editor = ContentViewModel(previewMode: false,
            localProjectStore: LocalAISSProjectStore(projectDirectoryURL: projectDirectory))
        defer { editor.exitEditorSession() }
        var interfaceSettings = editor.editorInterfaceSettings
        interfaceSettings.autoCaptionEnabled = true
        interfaceSettings.waveformVADEnabled = true
        interfaceSettings.clipAnalysisEnabled = false
        interfaceSettings.speakerRecognitionEnabled = false
        editor.editorInterfaceSettings = interfaceSettings.normalized
        let settings = BatchCaptionQueueSettings(
            project: editor.currentProjectUserSettingsAsset,
            audioPipeline: AudioEnhancementPipelineSettings(),
            applyAudioFilter: false,
            translation: .initial
        )

        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var job = BatchCaptionQueueJob()
        let firstItem = BatchCaptionQueueItem(source: .file(.init(url: firstURL)), displayName: firstURL.lastPathComponent)
        let secondItem = BatchCaptionQueueItem(source: .file(.init(url: secondURL)), displayName: secondURL.lastPathComponent)
        job.items = [firstItem, secondItem]
        try await store.save(job)

        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
            subtitleProjectDirectoryURL: projectDirectory)
        await queue.restoreIfNeeded()
        queue.latestSettings = { settings }
        let adapter = BatchCaptionQueueProcessingAdapter(model: editor, queue: queue,
            translationRunner: { _ in .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:]) },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        adapter.preview(firstItem, job: queue.job)
        let openDeadline = ProcessInfo.processInfo.systemUptime + 30
        while queue.isForegroundOpening && ProcessInfo.processInfo.systemUptime < openDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!queue.isForegroundOpening)
        #expect(editor.selectedVideoURL?.standardizedFileURL == firstURL.standardizedFileURL)

        queue.runner = { runJob, item, checkpoint in
            try await adapter.run(job: runJob, item: item, checkpoint: checkpoint)
        }
        queue.start(settings: settings)
        let runDeadline = ProcessInfo.processInfo.systemUptime + 110
        while (queue.isRunning || queue.isStopping)
            && ProcessInfo.processInfo.systemUptime < runDeadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(!queue.isRunning && !queue.isStopping)
        #expect(queue.job.items.count == 2)
        #expect(queue.job.items.allSatisfy { $0.phase.isSuccessful })
        #expect(editor.selectedVideoURL?.standardizedFileURL == secondURL.standardizedFileURL)
        #expect(editor.loadedAISSProjectURL == nil)
        #expect(editor.shouldSkipUneditedQueueProjectSave())

        let automaticSaveURL = root.appendingPathComponent("should-not-be-created/project.fcpxml")
        #expect(await editor.saveProjectAsFCPXML(to: automaticSaveURL, reason: "edit_mode_exit", silent: true))
        #expect(!FileManager.default.fileExists(atPath: automaticSaveURL.path))

        let original = SubtitleSegment(index: 1, start: 0.2, end: 1.2, text: "Queue preview")
        editor.subtitles = [original]
        editor.resetSubtitleSaveBaseline()
        editor.updateSubtitleText(for: original.id, to: "User edit")
        #expect(editor.hasUnsavedQueueIndividualContentChanges)
        #expect(!editor.shouldSkipUneditedQueueProjectSave())
    }

    @Test(.timeLimit(.minutes(1)))
    func readySourcePreviewPreservesSelectedAutoCaptionGatesBeforeQueueStart() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QueuePreviewSettings-\(UUID().uuidString)")
        let editor = ContentViewModel(previewMode: false)
        defer { editor.exitEditorSession(); try? FileManager.default.removeItem(at: root) }
        var wanted = editor.editorInterfaceSettings
        wanted.autoCaptionEnabled = true
        wanted.waveformVADEnabled = true
        wanted.clipAnalysisEnabled = false
        wanted.speakerRecognitionEnabled = false
        editor.editorInterfaceSettings = wanted.normalized
        let expected = editor.editorInterfaceSettings
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/no_audio_fallback_8s.mp4")
        #expect(FileManager.default.fileExists(atPath: fixture.path))
        let store = BatchCaptionQueueStore(rootURL: root)
        var job = BatchCaptionQueueJob()
        let item = BatchCaptionQueueItem(source: .file(.init(url: fixture)), displayName: fixture.lastPathComponent)
        job.items = [item]
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        queue.latestSettings = {
            .init(project: editor.currentProjectUserSettingsAsset, audioPipeline: .init(),
                applyAudioFilter: false, translation: .initial)
        }
        let adapter = BatchCaptionQueueProcessingAdapter(model: editor, queue: queue,
            translationRunner: { _ in .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:]) },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        adapter.preview(item, job: job)
        while queue.isForegroundOpening { try await Task.sleep(for: .milliseconds(20)) }
        #expect(editor.isVideoLoaded && editor.videoState.totalFrames > 0)
        #expect(editor.editorInterfaceSettings == expected)
        #expect(queue.latestSettings?().stages == [.vad, .autoCaption])
        // The ordinary attach's factory reset deliberately differs from the
        // selected queue gates; the test must distinguish that old behavior.
        #expect(expected.resettingAutoCaptionFeatureGatesToDefaults() != expected)
    }

    @Test func cachedCaptionsFinishWithoutAMovieOrRecognition() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptionOnly-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("output")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let editor = ContentViewModel(previewMode: false)
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var job = BatchCaptionQueueJob()
        job.settings = .init(project: editor.currentProjectUserSettingsAsset,
            audioPipeline: AudioEnhancementPipelineSettings(), applyAudioFilter: false, translation: .initial)
        job.photosOutputFolder = .init(url: output)
        var item = BatchCaptionQueueItem(source: .photos("cached-fixture"), displayName: "Cached.mov")
        item.completedStages = try #require(job.settings).stages
        item.subtitleCount = 1
        item.outputNames = BatchCaptionQueueOutputNamePlanner.reserve(stem: "Cached", unavailable: [])
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try FinalierTestSupport.publishProject(at: project, text: "Cached caption")
        defer { FinalierProjectPaths.removeState(for: project) }
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.hasProjectSnapshot = true
        let expected = "1\n00:00:00,000 --> 00:00:01,000\nCached caption\n"
        item.srtProof = try await store.writeSRT(expected, jobID: job.id, itemID: item.id)
        job.items = [item]
        try await store.save(job)
        // Without an existing project folder `start` waits for the folder
        // confirmation instead of running the item.
        let projectDirectory = root.appendingPathComponent("projects", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
            subtitleProjectDirectoryURL: projectDirectory)
        await queue.restoreIfNeeded()
        let settings = try #require(job.settings)
        queue.latestSettings = { settings }
        let adapter = BatchCaptionQueueProcessingAdapter(model: editor, queue: queue,
            translationRunner: { _ in
                Issue.record("Cached captions must not rerun translation")
                return .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:])
            },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        var checkpoints: [BatchCaptionQueueItem] = []
        // The adapter only runs an item the queue itself has activated: its
        // activity context (active item, execution and attempt ids) is created
        // by the queue, so drive the run through `start` like production does.
        queue.runner = { runJob, runItem, checkpoint in
            try await adapter.run(job: runJob, item: runItem) { updated in
                checkpoints.append(updated)
                try await checkpoint(updated)
            }
        }
        let started = ProcessInfo.processInfo.systemUptime
        queue.start(settings: settings)
        let runDeadline = started + 60
        while (queue.isRunning || queue.isStopping)
            && ProcessInfo.processInfo.systemUptime < runDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!queue.isRunning && !queue.isStopping)
        let result = try #require(queue.job.items.first { $0.id == item.id })
        #expect(result.phase == .completed && result.srtDelivered)
        #expect(result.movieProof == nil && !result.movieDelivered && !result.photosDeliveryAttempted)
        #expect(!checkpoints.contains { $0.phase == .analyzing || $0.phase == .exporting })
        let files = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
        #expect(files.map(\.pathExtension) == ["srt"])
        #expect(try String(contentsOf: #require(files.first), encoding: .utf8) == expected)
        print("QCP013E451 cached-caption seconds=\(ProcessInfo.processInfo.systemUptime - started), video-renders=0, recognition-runs=0")
    }
}
