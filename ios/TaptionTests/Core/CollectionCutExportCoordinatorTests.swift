import AVFoundation
import TaptionCoreEngine
import CoreMedia
import Foundation
import TaptionFileSupportKit
import SwiftUI
import Testing
@testable import Taption

@MainActor
struct CollectionCutExportCoordinatorTests {
    @Test func continuedProgressIsMonotonicBelowCompletionAndPreservesFailure() {
        var active = 0.0
        active = CollectionCutExportCoordinator.monotonicActiveProgress(candidate: 0.25, previous: active)
        active = CollectionCutExportCoordinator.monotonicActiveProgress(candidate: 0.1, previous: active)
        #expect(active == 0.25)

        // Recovered batches use the same aggregate fraction as rendered batches.
        active = CollectionCutExportCoordinator.monotonicActiveProgress(candidate: 0.5, previous: active)
        active = CollectionCutExportCoordinator.monotonicActiveProgress(candidate: 1, previous: active)
        #expect(active == 0.99)
        #expect(CollectionCutExportCoordinator.terminalProgress(after: active, succeeded: false) == 0.99)
        #expect(CollectionCutExportCoordinator.terminalProgress(after: active, succeeded: true) == 1)
        #expect(CollectionCutExportCoordinator.monotonicActiveProgress(candidate: .nan, previous: active) == active)
    }

    @Test func iPadPresentationCarriesLiveProgressAndCancelAction() {
        var environment = EnvironmentValues()
        #expect(!environment.batchCaptionQueueCutExportPresentation.isRunning)
        var cancelled = false
        environment.batchCaptionQueueCutExportPresentation = .init(isRunning: true, progress: 0.35, cancel: { cancelled = true })
        #expect(environment.batchCaptionQueueCutExportPresentation.isRunning)
        #expect(environment.batchCaptionQueueCutExportPresentation.progress == 0.35)
        environment.batchCaptionQueueCutExportPresentation.cancel()
        #expect(cancelled)
        var outputCancelled = false
        environment.batchCaptionQueueCutExportPresentation = .init(
            outputIsRunning: true, outputProgress: 0.65, outputCancel: { outputCancelled = true })
        #expect(environment.batchCaptionQueueCutExportPresentation.outputIsRunning)
        #expect(environment.batchCaptionQueueCutExportPresentation.outputProgress == 0.65)
        environment.batchCaptionQueueCutExportPresentation.outputCancel()
        #expect(outputCancelled)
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
        let continuation = ContinuedAnalysisTaskCoordinator()
        let export = CollectionCutExportCoordinator(recoveryRootURL: directory.appendingPathComponent("receipts"),
            continuationCoordinator: continuation)
        export.pendingScope = .individual
        var preparing = false
        let destination = directory.appendingPathComponent("output")
        export.start(queue: queue, directory: destination, prepare: { _, _ in
            preparing = true
            while true { try await Task.sleep(nanoseconds: 10_000_000) }
        }, protectEditor: {}, canvas: .default)
        defer { export.cancel() }
        for _ in 0..<200 where !preparing { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(preparing && export.isRunning && queue.isForegroundDocumentLocked)
        #expect(continuation.isActive && export.activeContinuationLease != nil)
        let operationID = try #require(export.activeOperationID)
        func continuationProgress() throws -> Double {
            let owners = try #require(Mirror(reflecting: continuation).children.first {
                $0.label == "progressByOwnerByComponent"
            }?.value as? [ContinuedAnalysisComponent: [UUID: Double]])
            return try #require(owners[.captionQueue]?.values.first)
        }
        #expect(try continuationProgress() == 0)
        export.publishActiveProgress(0.4, operationID: operationID)
        #expect(export.progress == 0.4)
        #expect(try continuationProgress() == 0.4)
        export.cancel()
        export.publishActiveProgress(0.9, operationID: operationID)
        #expect(export.progress == 0.4)
        #expect(try continuationProgress() == 0.4)
        for _ in 0..<200 where export.isRunning { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(!export.isRunning && !queue.isForegroundDocumentLocked)
        #expect(!continuation.isActive)
        #expect(queue.job.items == [item])
        let files = try FileManager.default.contentsOfDirectory(at: destination, includingPropertiesForKeys: nil)
        let journal = try #require(files.first { $0.pathExtension == "json" })
        let content = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: journal)) as? [String: Any])
        #expect(content["state"] as? String == "cancelled")
        #expect((content["outputs"] as? [Any])?.isEmpty == true)
    }

    @Test func interruptedMOVRecoversOnlyMissingSubtitleUsingReservedName() async throws {
        var fixture = try recoveryFixture()
        let recovered = try #require(try await CollectionCutExportCoordinator.recover(
            priorRuns: [fixture.journal], jobID: fixture.journal.jobID, scope: .individual,
            directory: fixture.directory, childIDs: fixture.output.childIDs, inputFingerprint: "input-v1", srt: "caption"))
        #expect(recovered.needsSubtitle)
        #expect(recovered.output.filename == "video_cut_01.mov")
        fixture.journal.outputs = [recovered.output]
        try await CollectionCutExportCoordinator.finishSubtitle(outputIndex: 0, journal: &fixture.journal,
            directory: fixture.directory, text: "caption")
        #expect(fixture.journal.outputs[0].subtitleFilename == "video_cut_01.srt")
        let complete = try #require(try await CollectionCutExportCoordinator.recover(
            priorRuns: [fixture.journal], jobID: fixture.journal.jobID, scope: .individual,
            directory: fixture.directory, childIDs: fixture.output.childIDs, inputFingerprint: "input-v1", srt: "caption"))
        #expect(!complete.needsSubtitle)
        #expect(try Data(contentsOf: fixture.directory.appendingPathComponent("video_cut_01.mov")) == Data("completed movie".utf8))
    }

    @Test func recoveryRejectsChangedInputScopeDestinationAndCompletedRuns() async throws {
        let f = try recoveryFixture()
        for (input, scope, destination) in [
            ("edited-input", CollectionCutExportCoordinator.Scope.individual, f.directory),
            ("input-v1", .combined, f.directory),
            ("input-v1", .individual, f.directory.appendingPathComponent("different"))
        ] {
            #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [f.journal],
                jobID: f.journal.jobID, scope: scope, directory: destination,
                childIDs: f.output.childIDs, inputFingerprint: input, srt: "caption") == nil)
        }
        var completed = f.journal
        completed.state = "completed"
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [completed],
            jobID: completed.jobID, scope: .individual, directory: f.directory,
            childIDs: f.output.childIDs, inputFingerprint: "input-v1", srt: "caption") == nil)
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [f.journal],
            jobID: f.journal.jobID, scope: .individual, directory: f.directory,
            childIDs: f.output.childIDs, inputFingerprint: nil, srt: "caption") == nil)
    }

    @Test func recoveryRejectsDamagedMovieForeignSubtitleAndPathEscape() async throws {
        let f = try recoveryFixture()
        let subtitle = f.directory.appendingPathComponent("video_cut_01.srt")
        try Data("foreign subtitle".utf8).write(to: subtitle)
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [f.journal],
            jobID: f.journal.jobID, scope: .individual, directory: f.directory,
            childIDs: f.output.childIDs, inputFingerprint: "input-v1", srt: "caption") == nil)
        #expect(try Data(contentsOf: subtitle) == Data("foreign subtitle".utf8))
        let movie = f.directory.appendingPathComponent("video_cut_01.mov")
        try Data("damaged".utf8).write(to: movie)
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [f.journal],
            jobID: f.journal.jobID, scope: .individual, directory: f.directory,
            childIDs: f.output.childIDs, inputFingerprint: "input-v1", srt: "caption") == nil)
        var escaped = f.journal
        escaped.outputs = [.init(childIDs: f.output.childIDs, filename: "../video_cut_01.mov",
            proof: f.output.proof, reencoded: false, inputFingerprint: "input-v1")]
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [escaped],
            jobID: escaped.jobID, scope: .individual, directory: f.directory,
            childIDs: f.output.childIDs, inputFingerprint: "input-v1", srt: "caption") == nil)
    }

    @Test func recoveryAdoptsIdenticalSubtitleAfterReceiptWriteInterruption() async throws {
        let f = try recoveryFixture()
        try Data("caption".utf8).write(to: f.directory.appendingPathComponent("video_cut_01.srt"))
        let recovered = try #require(try await CollectionCutExportCoordinator.recover(priorRuns: [f.journal],
            jobID: f.journal.jobID, scope: .individual, directory: f.directory,
            childIDs: f.output.childIDs, inputFingerprint: "input-v1", srt: "caption"))
        #expect(!recovered.needsSubtitle && recovered.output.subtitleProof != nil)
    }

    @Test func completedRecoveryConsumesAncestorsAndExternalJournalDoesNotAdmitRecovery() async throws {
        let f = try recoveryFixture()
        let receipts = f.directory.appendingPathComponent("receipts")
        try FileManager.default.createDirectory(at: receipts, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        var resumed = CollectionCutExportCoordinator.Journal(id: UUID(), jobID: f.journal.jobID,
            scope: .individual, state: "completed")
        resumed.resumedRunIDs = [f.journal.id]
        for run in [f.journal, resumed] {
            try encoder.encode(run).write(to: receipts.appendingPathComponent("\(run.id.uuidString).json"))
        }
        #expect(try await CollectionCutExportCoordinator.loadRecoverableRuns(at: receipts, excluding: UUID()).isEmpty)
        let emptyReceipts = f.directory.appendingPathComponent("emptyReceipts")
        try encoder.encode(f.journal).write(to: f.directory.appendingPathComponent("collection-cut-\(f.journal.id.uuidString).json"))
        #expect(try await CollectionCutExportCoordinator.loadRecoverableRuns(at: emptyReceipts, excluding: UUID()).isEmpty)
    }

    @Test func recoveryFingerprintChangesWithMediaBytesCanvasCutsAndExactCueTime() async throws {
        let f = try recoveryFixture()
        let source = f.directory.appendingPathComponent("source.mp4")
        try Data("source v1".utf8).write(to: source)
        let modifiedAt = Date(timeIntervalSince1970: 1_600_000_000.125)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: source.path)
        let clip = makeNLESaveClip(id: "source", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 0, sourceEndFrame: 30, sourceMediaFrameCount: 60)
        func child(clips: [AISSProjectMappedClip]) -> CollectionCutExportCoordinator.PreparedChild {
            .init(id: f.output.childIDs[0], name: "video", clips: clips, assets: [AVURLAsset(url: source)],
                cues: [], subtitles: [], fps: 30, outputFPS: 30,
                sourceSize: CGSize(width: 320, height: 180), accessURLs: [])
        }
        var proofs = TaptionFileProofMemo()
        func fingerprint(_ clips: [AISSProjectMappedClip], size: CGSize = CGSize(width: 320, height: 180),
                         cues: [SmartCutSubtitleCue] = []) async throws -> String? {
            return try await CollectionCutExportCoordinator.inputFingerprint(children: [child(clips: clips)],
                renderSize: size, cues: cues, mediaProofs: &proofs)
        }
        let original = try #require(try await fingerprint([clip]))
        #expect(try await fingerprint([clip]) == original)
        #expect(try await fingerprint([clip], size: CGSize(width: 640, height: 360)) != original)
        let edited = makeNLESaveClip(id: "source", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 1, sourceEndFrame: 31, sourceMediaFrameCount: 60)
        #expect(try await fingerprint([edited]) != original)
        let cueA = [SmartCutSubtitleCue(start: .zero, end: CMTime(value: 10001, timescale: 10000), text: "A")]
        let cueB = [SmartCutSubtitleCue(start: .zero, end: CMTime(value: 10002, timescale: 10000), text: "A")]
        #expect(CollectionCutExportCoordinator.srt(cueA) == CollectionCutExportCoordinator.srt(cueB))
        let firstCueFingerprint = try await fingerprint([clip], cues: cueA)
        let secondCueFingerprint = try await fingerprint([clip], cues: cueB)
        #expect(firstCueFingerprint != secondCueFingerprint)
        try Data("source v2".utf8).write(to: source)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: source.path)
        #expect(try await fingerprint([clip]) != original)
    }

    private func recoveryFixture() throws -> (directory: URL, journal: CollectionCutExportCoordinator.Journal,
                                              output: CollectionCutExportCoordinator.Output) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("CutRecovery-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let movie = directory.appendingPathComponent("video_cut_01.mov")
        try Data("completed movie".utf8).write(to: movie)
        let output = CollectionCutExportCoordinator.Output(childIDs: [UUID()], filename: movie.lastPathComponent,
            proof: try BatchCaptionQueueStore.proof(at: movie), reencoded: false, inputFingerprint: "input-v1")
        var journal = CollectionCutExportCoordinator.Journal(id: UUID(), jobID: UUID(), scope: .individual, state: "failed")
        journal.outputs = [output]
        journal.destination = directory.resolvingSymlinksInPath().standardizedFileURL.path
        return (directory, journal, output)
    }

    @Test func bothOutputsCannotAliasOneRecoveredMovieAndSymlinksAreRejected() async throws {
        let f = try recoveryFixture()
        var both = CollectionCutExportCoordinator.Journal(id: f.journal.id,
            jobID: f.journal.jobID, scope: .both, state: "failed")
        both.destination = f.journal.destination
        both.outputs = f.journal.outputs
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [both], jobID: both.jobID,
            scope: .both, directory: f.directory, childIDs: f.output.childIDs, inputFingerprint: "input-v1",
            srt: "caption", excludingFilenames: [f.output.filename]) == nil)
        let movie = f.directory.appendingPathComponent(f.output.filename)
        let target = f.directory.appendingPathComponent("elsewhere.mov")
        try FileManager.default.moveItem(at: movie, to: target)
        try FileManager.default.createSymbolicLink(at: movie, withDestinationURL: target)
        #expect(try await CollectionCutExportCoordinator.recover(priorRuns: [f.journal], jobID: f.journal.jobID,
            scope: .individual, directory: f.directory, childIDs: f.output.childIDs,
            inputFingerprint: "input-v1", srt: "caption") == nil)
    }

    @Test func freshSuccessfulOutputSupersedesOldFailureWithoutReusingItAgain() async throws {
        let f = try recoveryFixture()
        let receipts = f.directory.appendingPathComponent("receipts")
        try FileManager.default.createDirectory(at: receipts, withIntermediateDirectories: true)
        var completed = CollectionCutExportCoordinator.Journal(id: UUID(), jobID: f.journal.jobID,
            scope: .individual, state: "completed")
        completed.destination = f.journal.destination
        completed.outputs = f.journal.outputs
        let encoder = JSONEncoder()
        for run in [f.journal, completed] {
            try encoder.encode(run).write(to: receipts.appendingPathComponent("\(run.id.uuidString).json"))
        }
        #expect(try await CollectionCutExportCoordinator.loadRecoverableRuns(at: receipts, excluding: UUID()).isEmpty)
        completed.outputs[0].inputFingerprint = "different-input"
        try encoder.encode(completed).write(to: receipts.appendingPathComponent("\(completed.id.uuidString).json"))
        let remaining = try await CollectionCutExportCoordinator.loadRecoverableRuns(at: receipts, excluding: UUID())
        #expect(remaining.map(\.id) == [f.journal.id])
    }
}
