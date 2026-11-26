import FinalierProjectFormatKit
import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Testing
@testable import Taption

/// Queue persistence hygiene: incremental checkpoint proofs, stale derived-copy
/// collection and removed-card tombstones.
struct BatchCaptionQueueStoreHygieneTests {
    @Test func repeatedSaveReusesUnchangedCheckpointProofsAndStillDetectsRewrite() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try FinalierTestSupport.publishProject(at: project, text: "stage one")
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.srtProof = try await store.writeSRT("1\n00:00:00,000 --> 00:00:01,000\nHello\n", jobID: job.id, itemID: item.id)
        job.items = [item]
        let external = root.appendingPathComponent("external")
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        try await store.save(job)
        let warmed = await store.publicationProofReuseCount
        let warmedCheckpoints = await store.publicationCheckpointReuseCount
        try await store.save(job)
        // QUESAV1126: the verified, unchanged checkpoint is reused by its file
        // stamps alone; no proof is read or rehashed.
        #expect(await store.publicationCheckpointReuseCount - warmedCheckpoints == 1)
        #expect(await store.publicationProofReuseCount - warmed == 0)

        // A rewritten checkpoint file is hashed again and rejected.
        let revisions = external.appendingPathComponent("children/\(item.id.uuidString)/revisions/legacy")
        let identity = try #require(try FileManager.default.contentsOfDirectory(atPath: revisions.path)
            .first { !$0.hasPrefix(".") })
        let published = revisions.appendingPathComponent(identity).appendingPathComponent("captions.srt")
        let original = try Data(contentsOf: published)
        var tampered = original
        tampered[tampered.startIndex] = tampered[tampered.startIndex] == 0x31 ? 0x32 : 0x31
        try tampered.write(to: published)
        await #expect(throws: BatchCaptionQueueError.outputCollision) { try await store.save(job) }
    }

    @Test func reusedCheckpointThatWasDeletedIsVerifiedAndCopiedAgain() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try FinalierTestSupport.publishProject(at: project, text: "stage one")
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        job.items = [item]
        let external = root.appendingPathComponent("external")
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        try await store.save(job)
        try await store.save(job)
        let reused = await store.publicationCheckpointReuseCount
        #expect(reused == 1)

        // Removing the published checkpoint (e.g. in the Files app) misses the
        // reuse; the save verifies again and restores the copy.
        let children = external.appendingPathComponent("children/\(item.id.uuidString)")
        try FileManager.default.removeItem(at: children)
        try await store.save(job)
        #expect(await store.publicationCheckpointReuseCount == reused)
        let document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: external.appendingPathComponent("collection.json")))
        let path = try #require(document.manifest.children.first?.projectRelativePath)
        let generation = external.appendingPathComponent(path)
            .appendingPathComponent(TaptionFinalierPackageLayout.generationsDirectoryName)
        #expect(!(try FileManager.default.contentsOfDirectory(atPath: generation.path)).isEmpty)
    }

    @Test func coldRestoreCollectsOnlyStaleCutInputs() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let store = BatchCaptionQueueStore(rootURL: local)
        let jobID = UUID(), itemID = UUID()
        let project = try await store.projectURL(jobID: jobID, itemID: itemID)
        try FinalierTestSupport.publishProject(at: project, text: "checkpoint")
        let live = try await store.cutInputSnapshot(from: project, jobID: jobID, itemID: itemID)
        let inputs = local.appendingPathComponent(jobID.uuidString).appendingPathComponent("cut-inputs")
        // A cut input left by an earlier process: no live owner can reference it.
        let stale = inputs.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: stale.appendingPathComponent(itemID.uuidString),
            withIntermediateDirectories: true)
        try Data("stale".utf8).write(to: stale.appendingPathComponent("\(itemID.uuidString)/payload"))
        let foreign = inputs.appendingPathComponent("not-an-allocation")
        try Data("keep".utf8).write(to: foreign)

        #expect(try await store.restore() == nil)
        #expect(!FileManager.default.fileExists(atPath: stale.path))
        #expect(FileManager.default.fileExists(atPath: live.path))
        #expect(FileManager.default.fileExists(atPath: foreign.path))
        #expect(FileManager.default.fileExists(atPath: project.path))
        // Another store instance in the same process keeps the live copy too.
        _ = try await BatchCaptionQueueStore(rootURL: local).restore()
        #expect(FileManager.default.fileExists(atPath: live.path))
    }

    @Test func removedItemTombstoneSurvivesUnpublishedRemovalStaleSaveAndGroupReopen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        var job = BatchCaptionQueueJob()
        let removed = BatchCaptionQueueItem(source: .photos("removed"), displayName: "Removed.mov")
        let kept = BatchCaptionQueueItem(source: .photos("kept"), displayName: "Kept.mov")
        job.items = [removed, kept]
        job.collectionActiveItemID = removed.id
        job.collectionFolder = .init(url: root.appendingPathComponent("external"))
        try await store.save(job)
        // The removal is durable before any save publishes it.
        try store.recordRemovedItems([removed.id], for: job.id)
        #expect(try store.removedItemIDs(for: job.id) == [removed.id])

        var restored = try #require(try await store.restore())
        #expect(restored.allItems.map(\.id) == [kept.id])
        #expect(restored.collectionActiveItemID == nil)
        let manifest = root.appendingPathComponent("external/collection.json")
        restored = try await store.restoreCollection(from: manifest)
        #expect(restored.allItems.map(\.id) == [kept.id])

        // A late snapshot that still carries the card cannot republish it.
        try await store.save(job)
        restored = try #require(try await store.restore())
        #expect(restored.allItems.map(\.id) == [kept.id])
        let document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: manifest))
        #expect(document.queue.allItems.map(\.id) == [kept.id])
        #expect(document.manifest.children.map(\.id) == [kept.id])

        // Tombstones are per queue: another job keeps an item of that ID shape.
        var other = BatchCaptionQueueJob()
        other.items = [kept]
        try await store.save(other)
        #expect(try #require(try await store.restore()).items.map(\.id) == [kept.id])
    }
}
