import AVFoundation
import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueProcessingTests {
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
        let assets = project.deletingLastPathComponent().appendingPathComponent("project.assets")
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        try Data("<fcpxml version=\"1.11\"><resources/></fcpxml>".utf8).write(to: project)
        try Data("{}".utf8).write(to: assets.appendingPathComponent("manifest.json"))
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.hasProjectSnapshot = true
        let expected = "1\n00:00:00,000 --> 00:00:01,000\nCached caption\n"
        item.srtProof = try await store.writeSRT(expected, jobID: job.id, itemID: item.id)
        job.items = [item]
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let adapter = BatchCaptionQueueProcessingAdapter(model: editor, queue: queue,
            translationRunner: { _ in
                Issue.record("Cached captions must not rerun translation")
                return .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:])
            },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        var checkpoints: [BatchCaptionQueueItem] = []
        let started = ProcessInfo.processInfo.systemUptime
        let result = try await adapter.run(job: job, item: item) { checkpoints.append($0) }
        #expect(result.phase == .completed && result.srtDelivered)
        #expect(result.movieProof == nil && !result.movieDelivered && !result.photosDeliveryAttempted)
        #expect(!checkpoints.contains { $0.phase == .analyzing || $0.phase == .exporting })
        let files = try FileManager.default.contentsOfDirectory(at: output, includingPropertiesForKeys: nil)
        #expect(files.map(\.pathExtension) == ["srt"])
        #expect(try String(contentsOf: #require(files.first), encoding: .utf8) == expected)
        print("QCP013E451 cached-caption seconds=\(ProcessInfo.processInfo.systemUptime - started), video-renders=0, recognition-runs=0")
    }
}
