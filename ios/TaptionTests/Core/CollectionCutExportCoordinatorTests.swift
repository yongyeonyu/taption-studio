import CoreMedia
import Foundation
import SwiftUI
import Testing
@testable import Taption

@MainActor
struct CollectionCutExportCoordinatorTests {
    @Test func iPadPresentationCarriesLiveProgressAndCancelAction() {
        var environment = EnvironmentValues()
        #expect(!environment.batchCaptionQueueCutExportPresentation.isRunning)
        var cancelled = false
        environment.batchCaptionQueueCutExportPresentation = .init(isRunning: true, progress: 0.35, cancel: { cancelled = true })
        #expect(environment.batchCaptionQueueCutExportPresentation.isRunning)
        #expect(environment.batchCaptionQueueCutExportPresentation.progress == 0.35)
        environment.batchCaptionQueueCutExportPresentation.cancel()
        #expect(cancelled)
    }
    @Test func childCaptionIsClampedBeforeMovingIntoCombinedTimeline() {
        let first = CollectionCutExportCoordinator.offsetCues([
            .init(start: CMTime(value: 1, timescale: 1), end: CMTime(value: 9, timescale: 1), text: "First")
        ], duration: CMTime(value: 4, timescale: 1), offset: .zero)
        let second = CollectionCutExportCoordinator.offsetCues([
            .init(start: CMTime(value: 1, timescale: 1), end: CMTime(value: 3, timescale: 1), text: "Second")
        ], duration: CMTime(value: 2, timescale: 1), offset: CMTime(value: 4, timescale: 1))
        #expect(first == [.init(start: CMTime(value: 1, timescale: 1), end: CMTime(value: 4, timescale: 1), text: "First")])
        #expect(second == [.init(start: CMTime(value: 5, timescale: 1), end: CMTime(value: 6, timescale: 1), text: "Second")])
    }
    @Test func cutSidecarMatchesClampedNonoverlappingVideoCaptions() {
        let cues: [SmartCutSubtitleCue] = [
            .init(start: CMTime(value: -1, timescale: 1), end: CMTime(value: 3, timescale: 1), text: "A"),
            .init(start: CMTime(value: 2, timescale: 1), end: CMTime(value: 5, timescale: 1), text: "B"),
            .init(start: CMTime(value: 5, timescale: 1), end: CMTime(value: 9, timescale: 1), text: "outside")
        ]
        let normalized = SmartCutSubtitleTrack.normalizedCues(cues, duration: CMTime(value: 4, timescale: 1))
        #expect(normalized == [
            .init(start: .zero, end: CMTime(value: 2, timescale: 1), text: "A"),
            .init(start: CMTime(value: 2, timescale: 1), end: CMTime(value: 4, timescale: 1), text: "B")
        ])
        #expect(CollectionCutExportCoordinator.srt(normalized) ==
            "1\n00:00:00,000 --> 00:00:02,000\nA\n\n2\n00:00:02,000 --> 00:00:04,000\nB\n")
    }

    @Test func unlinkedAdditionalProxyFailsBeforeReadingOriginal() async throws {
        let clip = makeNLESaveClip(id: "other", order: 0, sourcePath: "/camera/other.LRF",
            startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30, sourceMediaFrameCount: 30)
        do {
            _ = try await SmartCutOriginalSourceAdapter.replacingProxyAssets(clips: [clip], assets: [nil],
                binding: .init(proxyURL: URL(fileURLWithPath: "/camera/primary.LRF"),
                    original: .init(url: URL(fileURLWithPath: "/camera/primary.MP4"))))
            Issue.record("Unlinked proxy must not reach export")
        } catch let error as SmartCutVideoExportError {
            #expect(error == .incompatibleSources("collection_proxy_original_not_linked"))
        }
    }
    @Test func outputScopesPreserveOrderAndRejectDuplicateChildren() throws {
        let ids = [UUID(), UUID(), UUID()]
        #expect(try CollectionCutExportCoordinator.outputGroups(scope: .individual, itemIDs: ids) == ids.map { [$0] })
        #expect(try CollectionCutExportCoordinator.outputGroups(scope: .combined, itemIDs: ids) == [ids])
        #expect(try CollectionCutExportCoordinator.outputGroups(scope: .both, itemIDs: ids) == ids.map { [$0] } + [ids])
        #expect(try CollectionCutExportCoordinator.outputGroups(scope: .both, itemIDs: []).isEmpty)
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try CollectionCutExportCoordinator.outputGroups(scope: .combined, itemIDs: [ids[0], ids[0]])
        }
    }

    @Test func captionSidecarFormatsExactCombinedOffsetsAndEmptySpeech() {
        let text = CollectionCutExportCoordinator.srt([
            .init(start: CMTime(value: 1001, timescale: 1000), end: CMTime(value: 2500, timescale: 1000), text: "한국어"),
            .init(start: CMTime(value: 3661002, timescale: 1000), end: CMTime(value: 3662003, timescale: 1000), text: "Second")
        ])
        #expect(text == "1\n00:00:01,001 --> 00:00:02,500\n한국어\n\n2\n01:01:01,002 --> 01:01:02,003\nSecond\n")
        #expect(CollectionCutExportCoordinator.srt([]).isEmpty)
    }

    @Test func cancellationDuringPreparationReleasesQueueAndRetainsJournal() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("CollectionCutLifecycle-\(UUID().uuidString)")
        let store = BatchCaptionQueueStore(rootURL: directory.appendingPathComponent("queue"))
        var item = BatchCaptionQueueItem(id: UUID(), source: .file(.init(url: directory.appendingPathComponent("source.mp4"))), displayName: "source.mp4")
        item.hasProjectSnapshot = true
        item.phase = .completed
        var job = BatchCaptionQueueJob()
        job.items = [item]
        job.phase = .completed
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let export = CollectionCutExportCoordinator(usesContinuationLease: false)
        export.pendingScope = .individual
        var preparing = false
        let destination = directory.appendingPathComponent("output")
        export.start(queue: queue, directory: destination, prepare: { _, _ in
            preparing = true
            while true { try await Task.sleep(nanoseconds: 10_000_000) }
        }, protectEditor: {}, canvas: .default)
        for _ in 0..<200 where !preparing { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(preparing && export.isRunning && queue.isForegroundDocumentLocked)
        export.cancel()
        for _ in 0..<200 where export.isRunning { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(!export.isRunning && !queue.isForegroundDocumentLocked)
        #expect(queue.job.items == [item])
        let files = try FileManager.default.contentsOfDirectory(at: destination, includingPropertiesForKeys: nil)
        let journal = try #require(files.first { $0.pathExtension == "json" })
        let content = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: journal)) as? [String: Any])
        #expect(content["state"] as? String == "cancelled")
        #expect((content["outputs"] as? [Any])?.isEmpty == true)
    }
}
