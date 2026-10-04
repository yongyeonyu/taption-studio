import Foundation
import Testing
import TaptionProjectFormatKit
@testable import Taption

struct BatchCaptionCollectionStoreTests {
    @Test func cutInputSnapshotIsIndependentOfLaterEditorSave() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        let job = UUID(), item = UUID()
        let project = try await store.projectURL(jobID: job, itemID: item)
        try writeProject(project, text: "cut at start")
        let snapshot = try await store.cutInputSnapshot(from: project, jobID: job, itemID: item)
        let before = try BatchCaptionQueueStore.proof(at: snapshot)
        try writeProject(project, text: "later editor save")
        #expect(snapshot != project)
        #expect(try BatchCaptionQueueStore.proof(at: snapshot) == before)
        #expect(try BatchCaptionQueueStore.proof(at: project) != before)
        #expect(try String(contentsOf: snapshot, encoding: .utf8).contains("cut at start"))
    }
    @Test func collectionPreservesOrderSettingsAndRequiresExplicitResume() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local"), external = root.appendingPathComponent("external")
        let store = BatchCaptionQueueStore(rootURL: local)
        var job = BatchCaptionQueueJob()
        job.items = [.init(source: .photos("first"), displayName: "First.mov"),
                     .init(source: .photos("second"), displayName: "Second.mov")]
        job.collectionFolder = .init(url: external)
        job.collectionActiveItemID = job.items[1].id
        job.phase = .running
        job.resumeOnForeground = true
        job.items[0].phase = .analyzing
        try await store.save(job)
        let restored = try await store.restoreCollection(from: external.appendingPathComponent("collection.json"))
        #expect(restored.items.map(\.id) == job.items.map(\.id))
        #expect(restored.collectionActiveItemID == job.items[1].id)
        #expect(restored.phase == .paused && !restored.resumeOnForeground)
        #expect(restored.items[0].phase == .paused)
    }

    @Test func editedChildAndPreviousAnalysisSurviveNewGeneration() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        let external = root.appendingPathComponent("external")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try writeProject(project, text: "old caption")
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.hasProjectSnapshot = true
        item.phase = .completed
        job.items = [item]
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        let edited = try await store.editableProjectURL(job: job, item: item)
        try writeProject(edited, text: "manual edit")
        let editedProof = try BatchCaptionQueueStore.proof(at: edited)
        let oldCheckpointProof = try BatchCaptionQueueStore.proof(at: project)
        item.analysisGeneration = 1
        item.artifactRevisionID = UUID()
        let newProject = try await store.projectURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        try writeProject(newProject, text: "new recognition")
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        job.items = [item]
        try await store.save(job)
        let nextEdit = try await store.editableProjectURL(job: job, item: item)
        #expect(nextEdit != edited)
        #expect(try BatchCaptionQueueStore.proof(at: edited) == editedProof)
        #expect(try BatchCaptionQueueStore.proof(at: project) == oldCheckpointProof)
        #expect(try BatchCaptionQueueStore.proof(at: nextEdit) == BatchCaptionQueueStore.proof(at: newProject))
    }

    @Test func changedCheckpointPublishesBeforeManifestAndCorruptionKeepsPreviousParent() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try writeProject(project, text: "stage one")
        item.hasProjectSnapshot = true
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        job.items = [item]
        let external = root.appendingPathComponent("external")
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        let parent = external.appendingPathComponent("collection.json")
        let oldBytes = try Data(contentsOf: parent)
        try writeProject(project, text: "stage two")
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        job.items = [item]
        try await store.save(job)
        let newBytes = try Data(contentsOf: parent)
        #expect(oldBytes != newBytes)
        // A previously published checkpoint remains independently usable even
        // while its internal worker path is being updated for the next stage.
        // New proof metadata must fail before changing the parent.
        item.projectProofs?["project.fcpxml"] = .init(byteCount: 1, sha256: "not-an-owned-hash")
        job.items = [item]
        try writeProject(project, text: "corruption without matching proof")
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) { try await store.save(job) }
        #expect(try Data(contentsOf: parent) == newBytes)
    }

    @Test func unrelatedManifestAndSymlinkEscapeAreRejected() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let external = root.appendingPathComponent("external")
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        var first = BatchCaptionQueueJob()
        first.collectionFolder = .init(url: external)
        try await store.save(first)
        let original = try Data(contentsOf: external.appendingPathComponent("collection.json"))
        var unrelated = BatchCaptionQueueJob()
        unrelated.collectionFolder = .init(url: external)
        await #expect(throws: BatchCaptionQueueError.outputCollision) { try await store.save(unrelated) }
        #expect(try Data(contentsOf: external.appendingPathComponent("collection.json")) == original)
        let outside = root.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: external.appendingPathComponent("children"), withDestinationURL: outside)
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try BatchCaptionCollectionStore.contained("children/escape/project.fcpxml", in: external)
        }
        for path in ["../outside", "/absolute", "children/%2e%2e/outside", "children/../outside"] {
            #expect(throws: BatchCaptionQueueError.invalidSnapshot) { try BatchCaptionCollectionStore.contained(path, in: external) }
        }
    }

    @Test func movedCollectionRebasesVerifiedReanalysisInputAndRejectsAbsoluteOnlyReference() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        let external = root.appendingPathComponent("external")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let relative = "children/\(item.id.uuidString)/inputs/\(UUID().uuidString)/project.fcpxml"
        let input = external.appendingPathComponent(relative)
        try writeProject(input, text: "edited input")
        item.reanalysisProject = .init(url: input)
        item.reanalysisInputRelativePath = relative
        item.reanalysisInputProofs = try await store.captureReanalysisProofs(at: input)
        job.items = [item]
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        let moved = root.appendingPathComponent("moved")
        try FileManager.default.copyItem(at: external, to: moved)
        let restored = try await store.restoreCollection(from: moved.appendingPathComponent("collection.json"))
        // Physical iOS exposes /private/var and /var aliases for the same
        // sandbox. Still require the exact moved child, never the old folder.
        let expected = moved.appendingPathComponent(relative).resolvingSymlinksInPath().standardizedFileURL
        #expect(restored.items[0].reanalysisProject?.url.resolvingSymlinksInPath().standardizedFileURL == expected)
        #expect(expected != input.resolvingSymlinksInPath().standardizedFileURL)
        #expect(restored.items[0].reanalysisInputProofs == item.reanalysisInputProofs)
        var document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: moved.appendingPathComponent("collection.json")))
        document.queue.items[0].reanalysisInputRelativePath = nil
        document.queue.items[0].reanalysisProject = .init(url: URL(fileURLWithPath: "/unrelated.fcpxml"))
        try JSONEncoder().encode(document).write(to: moved.appendingPathComponent("collection.json"), options: .atomic)
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try await store.restoreCollection(from: moved.appendingPathComponent("collection.json"))
        }
    }

    @Test func lateCollectionAttachmentCopiesTheCurrentEditedGeneration() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let store = BatchCaptionQueueStore(rootURL: local)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        item.analysisGeneration = 2
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try writeProject(project, text: "analysis checkpoint")
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        job.items = [item]
        let editing = try await store.editableProjectURL(jobID: job.id, item: item)
        try writeProject(editing, text: "manual edits after second analysis")
        let editedProof = try BatchCaptionQueueStore.proof(at: editing)
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: root.appendingPathComponent("external"))
        try await store.save(job)
        let externalEditing = try await store.editableProjectURL(job: job, item: item)
        #expect(externalEditing != editing)
        #expect(try BatchCaptionQueueStore.proof(at: externalEditing) == editedProof)
        #expect(try BatchCaptionQueueStore.proof(at: project) != editedProof)
    }

    private func writeProject(_ project: URL, text: String) throws {
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project)
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        try Data("<fcpxml>\(text)</fcpxml>".utf8).write(to: project, options: .atomic)
        try Data("{\"schema\":1}".utf8).write(to: assets.appendingPathComponent("manifest.json"), options: .atomic)
    }
}
