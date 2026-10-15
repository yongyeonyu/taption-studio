import AVFoundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueOutputPreparationSessionTests {
    private func identity(_ root: URL, item: BatchCaptionQueueItem? = nil, proof: String = "original") -> BatchCaptionQueueOutputPreparationSession.Identity {
        .init(jobID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            item: item ?? .init(source: .file(.init(url: root)), displayName: "clip.mov"),
            projectURL: root.appendingPathComponent("project.fcpxml"),
            proofs: ["project.fcpxml": .init(byteCount: 10, sha256: proof)])
    }

    @Test func preparedReuseRequiresMatchingProofRouteAndMedia() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("prepared-\(UUID()).mov")
        try Data([1, 2, 3]).write(to: file)
        let modifiedAt = Date(timeIntervalSince1970: 1_600_000_000.125)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: file.path)
        defer { try? FileManager.default.removeItem(at: file) }
        let session = BatchCaptionQueueOutputPreparationSession()
        defer { session.invalidate() }
        let id = identity(file)
        let child = CollectionCutExportCoordinator.PreparedChild(id: id.item.id, name: "clip.mov", clips: [],
            assets: [AVURLAsset(url: file)], cues: [], subtitles: [.init(index: 1, start: 0, end: 1, text: "kept")],
            fps: 30, outputFPS: 30, sourceSize: .init(width: 640, height: 360), accessURLs: [])
        try session.storeSnapshot(file, identity: id)
        try session.storePrepared(child, identity: id, subtitleOnly: true)
        let hit = try #require(try session.prepared(for: id, subtitleOnly: true))
        #expect(hit.subtitles.map(\.text) == ["kept"])
        #expect(try session.prepared(for: id, subtitleOnly: false) == nil)
        #expect(try session.snapshot(for: id) == file)
        let writer = try FileHandle(forWritingTo: file)
        try writer.write(contentsOf: Data([4, 5, 6]))
        try writer.close()
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: file.path)
        #expect(try session.prepared(for: id, subtitleOnly: true) == nil)
        let edited = identity(file, item: id.item, proof: "edited")
        #expect(try session.snapshot(for: edited) == nil)
        #expect(session.preparedHits == 1)
    }

    @Test func capacityAndRunInvalidationPreventStaleReuse() throws {
        let root = FileManager.default.temporaryDirectory
        let session = BatchCaptionQueueOutputPreparationSession(capacity: 2)
        let ids = (0..<3).map { _ in identity(root) }
        for id in ids { try session.storeSnapshot(id.projectURL, identity: id) }
        #expect(try session.snapshot(for: ids[0]) == nil)
        #expect(try session.snapshot(for: ids[2]) == ids[2].projectURL)
        session.invalidate()
        do { _ = try session.snapshot(for: ids[2]); Issue.record("Closed run reused data") }
        catch is CancellationError { }
        do { try session.storeSnapshot(root, identity: ids[1]); Issue.record("Late preparation repopulated cache") }
        catch is CancellationError { }
        let nextRun = BatchCaptionQueueOutputPreparationSession()
        #expect(try nextRun.snapshot(for: ids[2]) == nil)
        nextRun.invalidate()
    }

    @Test func adapterReusesValidatedPreparationAndMakesOneInputCopy() async throws {
        let source = try #require(Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4"))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QueuePreparation-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root)
        var item = BatchCaptionQueueItem(source: .file(.init(url: source)), displayName: "fixture.mp4")
        var job = BatchCaptionQueueJob()
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        let model = ContentViewModel(batchCaptionQueueWorker: true, subtitleStyleSettings: .init())
        defer { model.exitEditorSession() }
        model.selectedVideoURL = source
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [makeNLESaveClip(id: "fixture", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 60, sourceStartFrame: 0, sourceEndFrame: 60, sourceMediaFrameCount: 236)]
        model.videoState = .init(currentTime: 0, duration: 2, currentFrame: 0, totalFrames: 60,
            fps: 30, resolution: .init(width: 320, height: 180), sourceName: "fixture.mp4")
        model.subtitles = [.init(index: 1, start: 0.2, end: 1.8, text: "Preserved caption")]
        #expect(await model.saveProjectAsFCPXML(to: project, reason: "queue_preparation_reuse_test"))
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.hasProjectSnapshot = true; item.phase = .completed
        job.items = [item]; job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        let adapter = BatchCaptionQueueProcessingAdapter(model: model, queue: queue,
            translationRunner: { _ in fatalError("No recognition during export") }, translationProgress: { nil },
            translationCancellation: {}, selectTranslationModel: { _ in })
        let session = BatchCaptionQueueOutputPreparationSession()
        defer { session.invalidate() }
        session.prefetch(itemID: item.id) {
            try await adapter.prefetchCutExportSnapshot(job: job, item: item, session: session)
        }
        var milliseconds: [Double] = []
        var results: [CollectionCutExportCoordinator.PreparedChild] = []
        for _ in 0..<2 {
            let start = ProcessInfo.processInfo.systemUptime
            results.append(try await adapter.prepareCutExport(job: job, item: item,
                prefersSubtitleSnapshot: true, preparationSession: session))
            milliseconds.append((ProcessInfo.processInfo.systemUptime - start) * 1_000)
        }
        defer { results.flatMap(\.accessURLs).forEach { $0.stopAccessingSecurityScopedResource() } }
        #expect(session.preparedHits == 1)
        #expect(session.snapshotHits >= 1)
        #expect(results[0].subtitles == results[1].subtitles)
        #expect(results[0].subtitles.map(\.text) == ["Preserved caption"])
        #expect(results[0].clips == results[1].clips)
        let inputs = root.appendingPathComponent(job.id.uuidString).appendingPathComponent("cut-inputs")
        #expect(try FileManager.default.contentsOfDirectory(atPath: inputs.path).count == 1)
        print("QEP014A474_PREPARATION_MS \(milliseconds)")
    }

    @Test func lookaheadIsBoundedAndLateCancelledPreparationCannotPublish() async throws {
        let session = BatchCaptionQueueOutputPreparationSession()
        let id = identity(FileManager.default.temporaryDirectory)
        var resume: CheckedContinuation<Void, Never>?
        var finished = false
        var published = false
        session.prefetch(itemID: id.item.id) {
            defer { finished = true }
            await withCheckedContinuation { resume = $0 }
            try session.storeSnapshot(id.projectURL, identity: id)
            published = true
        }
        for _ in 0..<100 where resume == nil { await Task.yield() }
        let continuation = try #require(resume)
        // Duplicate speculation for the same item must not start another copy.
        session.prefetch(itemID: id.item.id) { Issue.record("Duplicate prefetch") }
        session.invalidate()
        continuation.resume()
        for _ in 0..<100 where !finished { await Task.yield() }
        #expect(finished && !published)
        do { try await session.waitForPrefetch(itemID: id.item.id); Issue.record("Closed run accepted lookahead") }
        catch is CancellationError { }
    }
}
