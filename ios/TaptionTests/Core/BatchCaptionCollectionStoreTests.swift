import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Testing
import FinalierProjectFormatKit
@testable import Taption

struct BatchCaptionCollectionStoreTests {
    @Test(arguments: [false, true], [false, true])
    func deletionRecoversUnbookmarkedCollectionFromParentGrant(child: Bool, manifestMissing: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("current-parent")
        let oldParent = root.appendingPathComponent("old-parent")
        let collection = parent.appendingPathComponent("group")
        let local = root.appendingPathComponent("local")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: collection)
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        job.collectionFolder = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: ["url": oldParent.appendingPathComponent("group").absoluteString]))
        job.folderAccesses = [try reference(.init(url: parent), storing: oldParent)]
        #expect(job.collectionFolder?.bookmark == nil)
        try JSONEncoder().encode(job).write(to: local.appendingPathComponent("\(job.id.uuidString)/queue.json"))
        let native = collection.appendingPathComponent("children/\(item.id.uuidString)/edits/project.finalier")
        try writeProject(native, text: "owned edit")
        let retained = collection.appendingPathComponent("retained.srt")
        let retainedBytes = Data("independent retained export".utf8)
        try retainedBytes.write(to: retained)
        let manifest = collection.appendingPathComponent("collection.json")
        if manifestMissing { try FileManager.default.removeItem(at: manifest) }
        let requested = oldParent.appendingPathComponent("group/collection.json")
        #expect(BatchCaptionCollectionStore.canonicalFilePath(BatchCaptionQueueStore.collectionDeletionManifest(
            for: requested, expectedID: job.id, rootURL: local)) == BatchCaptionCollectionStore.canonicalFilePath(manifest))
        _ = try await store.deleteCollectionProject(at: requested, expectedID: job.id, childID: child ? item.id : nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: retained) == retainedBytes)
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == !child)
        if child {
            #expect(try await BatchCaptionQueueStore(rootURL: local).restore()?.items[0].hasUserEdits == false)
            #expect(FileManager.default.fileExists(atPath: manifest.path) == !manifestMissing)
        }
    }

    @Test(arguments: [false, true])
    func reconstructedCollectionRejectsAmbiguousGrantsAndSymlinkEscape(escape: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let oldParent = root.appendingPathComponent("old-parent")
        let firstParent = root.appendingPathComponent("first-parent")
        let secondParent = root.appendingPathComponent("second-parent")
        let local = root.appendingPathComponent("local")
        try FileManager.default.createDirectory(at: firstParent, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondParent.appendingPathComponent("group"), withIntermediateDirectories: true)
        let original = secondParent.appendingPathComponent("group/original.mov")
        let bytes = Data("do not touch ambiguous or linked target".utf8)
        try bytes.write(to: original)
        if escape {
            try FileManager.default.createSymbolicLink(at: firstParent.appendingPathComponent("group"),
                withDestinationURL: secondParent.appendingPathComponent("group"))
        } else {
            try FileManager.default.createDirectory(at: firstParent.appendingPathComponent("group"), withIntermediateDirectories: true)
        }
        var job = BatchCaptionQueueJob()
        job.collectionFolder = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: ["url": oldParent.appendingPathComponent("group").absoluteString]))
        job.folderAccesses = [try reference(.init(url: firstParent), storing: oldParent)]
        if !escape { job.folderAccesses.append(try reference(.init(url: secondParent), storing: oldParent)) }
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job, publishingCollection: false)
        let checkpoint = local.appendingPathComponent("\(job.id.uuidString)/queue.json")
        let checkpointBytes = try Data(contentsOf: checkpoint)
        let requested = oldParent.appendingPathComponent("group/collection.json")
        #expect(BatchCaptionQueueStore.collectionDeletionManifest(for: requested, expectedID: job.id, rootURL: local) == requested)
        await #expect(throws: CocoaError.self) {
            try await store.deleteCollectionProject(at: requested, expectedID: job.id, childID: nil)
        }
        #expect(try Data(contentsOf: original) == bytes)
        #expect(try Data(contentsOf: checkpoint) == checkpointBytes)
        #expect(!FileManager.default.fileExists(atPath: local.appendingPathComponent("\(job.id.uuidString)/project-deletion.json").path))
    }

    @Test(arguments: [false, true])
    func relocatedCollectionOriginalInsideAssetsBlocksDeletion(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("current-parent")
        let oldParent = root.appendingPathComponent("old-parent")
        let collection = parent.appendingPathComponent("group")
        let local = root.appendingPathComponent("local")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("temporary"), displayName: "Original.mov")
        let suffix = "children/\(item.id.uuidString)/edits/project.finalier/Media/original.mov"
        let source = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: ["url": oldParent.appendingPathComponent("group/" + suffix).absoluteString]))
        item.source = .file(source)
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: collection)
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        job.collectionFolder = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: ["url": oldParent.appendingPathComponent("group").absoluteString]))
        job.folderAccesses = [try reference(.init(url: parent), storing: oldParent)]
        let checkpoint = local.appendingPathComponent("\(job.id.uuidString)/queue.json")
        try JSONEncoder().encode(job).write(to: checkpoint)
        let checkpointBytes = try Data(contentsOf: checkpoint)
        let original = collection.appendingPathComponent(suffix)
        try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = Data("original media in relocated assets".utf8)
        try bytes.write(to: original)
        let native = original.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("project.finalier")
        try writeProject(native, text: "keep native project")
        let nativeBytes = try Data(contentsOf: ledger(in: native))
        try FileManager.default.removeItem(at: collection.appendingPathComponent("collection.json"))
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try await store.deleteCollectionProject(at: oldParent.appendingPathComponent("group/collection.json"),
                expectedID: job.id, childID: child ? item.id : nil)
        }
        #expect(try Data(contentsOf: original) == bytes)
        #expect(try Data(contentsOf: ledger(in: native)) == nativeBytes)
        #expect(try Data(contentsOf: checkpoint) == checkpointBytes)
        #expect(!FileManager.default.fileExists(atPath: local.appendingPathComponent("\(job.id.uuidString)/project-deletion.json").path))
    }

    @Test(arguments: [false, true], [false, true])
    func deletionResolvesBoundCollectionBookmarkBeforeStoredPath(child: Bool, manifestMissing: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("authorized")
        let collection = parent.appendingPathComponent("current-group")
        let oldCollection = root.appendingPathComponent("old-group")
        let local = root.appendingPathComponent("local")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: collection)
        job.folderAccesses = [.init(url: parent)]
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let manifest = collection.appendingPathComponent("collection.json")
        let native = collection.appendingPathComponent("children/\(item.id.uuidString)/edits/project.finalier")
        try writeProject(native, text: "owned edit")
        let original = collection.appendingPathComponent("retained.mov")
        let originalBytes = Data("retained separate output".utf8)
        try originalBytes.write(to: original)
        job.collectionFolder = try reference(.init(url: collection), storing: oldCollection)
        try JSONEncoder().encode(job).write(to: local.appendingPathComponent("\(job.id.uuidString)/queue.json"))
        if manifestMissing { try FileManager.default.removeItem(at: manifest) }
        let requested = oldCollection.appendingPathComponent("collection.json")
        let resolved = BatchCaptionQueueStore.collectionDeletionManifest(for: requested, expectedID: job.id, rootURL: local)
        #expect(BatchCaptionCollectionStore.canonicalFilePath(resolved) == BatchCaptionCollectionStore.canonicalFilePath(manifest))
        #expect(resolved != requested)

        let result = try await store.deleteCollectionProject(at: requested, expectedID: job.id,
            childID: child ? item.id : nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: original) == originalBytes)
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == !child)
        if child {
            #expect(result?.items[0].hasUserEdits == false)
            #expect(try result?.collectionFolder?.resolve().resolvingSymlinksInPath().standardizedFileURL
                == collection.resolvingSymlinksInPath().standardizedFileURL)
            #expect(FileManager.default.fileExists(atPath: manifest.path) == !manifestMissing)
        } else {
            #expect(result == nil)
            #expect(!FileManager.default.fileExists(atPath: manifest.path))
            #expect(try await BatchCaptionQueueStore(rootURL: local).restore() == nil)
        }
    }

    @Test func deletionBookmarkRedirectRejectsOtherFolderAndInvalidCheckpoint() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let collection = root.appendingPathComponent("current-group")
        let oldCollection = root.appendingPathComponent("old-group")
        let local = root.appendingPathComponent("local")
        let store = BatchCaptionQueueStore(rootURL: local)
        var job = BatchCaptionQueueJob()
        job.collectionFolder = .init(url: collection)
        try await store.save(job)
        let manifest = collection.appendingPathComponent("collection.json")
        let originalBytes = try Data(contentsOf: manifest)
        job.collectionFolder = try reference(.init(url: collection), storing: oldCollection)
        let checkpoint = local.appendingPathComponent("\(job.id.uuidString)/queue.json")
        try JSONEncoder().encode(job).write(to: checkpoint)
        let unrelated = root.appendingPathComponent("unrelated/collection.json")
        #expect(BatchCaptionQueueStore.collectionDeletionManifest(for: unrelated, expectedID: job.id, rootURL: local) == unrelated)
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try await store.deleteCollectionProject(at: unrelated, expectedID: job.id, childID: nil)
        }
        let requested = oldCollection.appendingPathComponent("collection.json")
        let otherID = UUID()
        #expect(BatchCaptionQueueStore.collectionDeletionManifest(for: requested, expectedID: otherID, rootURL: local) == requested)
        var invalid = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(job)) as? [String: Any])
        invalid["schema"] = BatchCaptionQueueJob.schemaVersion + 1
        try JSONSerialization.data(withJSONObject: invalid).write(to: checkpoint)
        let invalidBytes = try Data(contentsOf: checkpoint)
        #expect(BatchCaptionQueueStore.collectionDeletionManifest(for: requested, expectedID: job.id, rootURL: local) == requested)
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try await store.deleteCollectionProject(at: requested, expectedID: job.id, childID: nil)
        }
        #expect(try Data(contentsOf: manifest) == originalBytes)
        #expect(try Data(contentsOf: checkpoint) == invalidBytes)
        #expect(!FileManager.default.fileExists(atPath: local.appendingPathComponent("\(job.id.uuidString)/project-deletion.json").path))
    }

    @Test(arguments: [false, true])
    func missingManifestDeletionUsesResolvedAncestorBookmark(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("authorized")
        let collection = parent.appendingPathComponent("group")
        let local = root.appendingPathComponent("local")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        item.editGeneration = 1
        job.items = [item]
        job.collectionFolder = .init(url: collection)
        job.folderAccesses = [.init(url: parent)]
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let manifest = collection.appendingPathComponent("collection.json")
        let native = collection.appendingPathComponent("children/\(item.id.uuidString)/edits/1/project.finalier")
        try writeProject(native, text: "preserved edit")
        let retained = collection.appendingPathComponent("retained.mov")
        let retainedBytes = Data("separate output".utf8)
        try retainedBytes.write(to: retained)

        // The grant is valid, but its persisted URL predates a folder move.
        // Exercise Foundation's bookmark, not a mocked missing-file check.
        job.folderAccesses = [try reference(job.folderAccesses[0], storing: root.appendingPathComponent("old-location"))]
        #expect(job.folderAccesses[0].url != parent)
        #expect(try BatchCaptionCollectionStore.canonicalFilePath(job.folderAccesses[0].resolve())
            == BatchCaptionCollectionStore.canonicalFilePath(parent))
        try JSONEncoder().encode(job).write(to: local.appendingPathComponent("\(job.id.uuidString)/queue.json"))
        try FileManager.default.removeItem(at: manifest)

        let result = try await store.deleteCollectionProject(at: manifest, expectedID: job.id,
            childID: child ? item.id : nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: retained) == retainedBytes)
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == !child)
        if child {
            #expect(result?.items[0].hasUserEdits == false)
            #expect(try await BatchCaptionQueueStore(rootURL: local).restore()?.items[0].hasUserEdits == false)
        } else {
            #expect(result == nil)
            #expect(try await BatchCaptionQueueStore(rootURL: local).restore() == nil)
            await #expect(throws: CancellationError.self) { try await store.save(job) }
        }
    }

    @Test(arguments: [false, true])
    func missingManifestDeletionRejectsUnrelatedOrDeniedResolvedAncestor(denied: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("authorized")
        let collection = parent.appendingPathComponent("group")
        let unrelated = root.appendingPathComponent("unrelated")
        let local = root.appendingPathComponent("local")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)
        var job = BatchCaptionQueueJob()
        job.collectionFolder = .init(url: collection)
        job.folderAccesses = [.init(url: denied ? parent : unrelated)]
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let native = local.appendingPathComponent("\(job.id.uuidString)/editing/preserved/project.finalier")
        try writeProject(native, text: "keep native bytes")
        let nativeBytes = try Data(contentsOf: ledger(in: native))
        job.folderAccesses = [try reference(job.folderAccesses[0], storing: denied
            ? root.appendingPathComponent("old-location") : parent)]
        let queueFile = local.appendingPathComponent("\(job.id.uuidString)/queue.json")
        try JSONEncoder().encode(job).write(to: queueFile)
        let queueBytes = try Data(contentsOf: queueFile)
        try FileManager.default.removeItem(at: collection.appendingPathComponent("collection.json"))
        let subject = BatchCaptionQueueStore(rootURL: local, fileManager: denied
            ? CollectionDeletionDeniedFileManager(denied: parent) : FileManager.default)
        #expect(BatchCaptionQueueStore.collectionDeletionManifest(
            for: collection.appendingPathComponent("collection.json"), expectedID: job.id, rootURL: local)
            == collection.appendingPathComponent("collection.json"))

        await #expect(throws: CocoaError.self) {
            try await subject.deleteCollectionProject(at: collection.appendingPathComponent("collection.json"),
                expectedID: job.id, childID: nil)
        }
        #expect(try Data(contentsOf: queueFile) == queueBytes)
        #expect(try Data(contentsOf: ledger(in: native)) == nativeBytes)
        #expect(try await subject.isCollectionProjectDeleted(for: job.id) == false)
        #expect(!FileManager.default.fileExists(atPath: local.appendingPathComponent("\(job.id.uuidString)/project-deletion.json").path))
    }

    private func reference(_ reference: BatchCaptionQueueAccessReference, storing url: URL) throws -> BatchCaptionQueueAccessReference {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(reference)) as? [String: Any])
        #expect(reference.bookmark != nil)
        object["url"] = url.absoluteString
        return try JSONDecoder().decode(BatchCaptionQueueAccessReference.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @Test func missingManifestChildDeletionPreservesAnotherCurrentQueue() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("external")
        let collection = parent.appendingPathComponent("group")
        var target = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        target.items = [item]
        target.collectionFolder = .init(url: collection)
        target.folderAccesses = [.init(url: parent)]
        let local = root.appendingPathComponent("local")
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(target)
        let other = BatchCaptionQueueJob()
        try await store.save(other)
        let selection = local.appendingPathComponent("current.txt")
        let before = try Data(contentsOf: selection)
        let manifest = collection.appendingPathComponent("collection.json")
        try FileManager.default.removeItem(at: manifest)

        let updated = try await store.deleteCollectionProject(at: manifest, expectedID: target.id, childID: item.id)
        #expect(updated?.id == target.id && updated?.items[0].hasUserEdits == false)
        #expect(try Data(contentsOf: selection) == before)
        let restarted = BatchCaptionQueueStore(rootURL: local)
        #expect(try await restarted.restore()?.id == other.id)
        #expect(try await restarted.isCollectionProjectDeleted(for: target.id) == false)
        #expect(!FileManager.default.fileExists(atPath: manifest.path))
    }

    @Test func missingCollectionManifestDeletesOnlyOwnedProjectsAndRejectsLateRestore() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("external")
        let collection = parent.appendingPathComponent("group")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let original = root.appendingPathComponent("original.mov")
        let originalBytes = Data("original-media".utf8)
        try originalBytes.write(to: original)
        var job = BatchCaptionQueueJob()
        job.items = [.init(source: .file(.init(url: original)), displayName: "Original.mov")]
        job.collectionFolder = .init(url: collection)
        job.folderAccesses = [.init(url: parent)]
        let local = root.appendingPathComponent("local")
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let child = collection.appendingPathComponent("children/\(job.items[0].id.uuidString)")
        let native = child.appendingPathComponent("analysis/0/project.finalier")
        try writeProject(native, text: "generated project")
        let srt = child.appendingPathComponent("retained.srt")
        let mov = child.appendingPathComponent("retained.mov")
        let exportBytes = Data("separate-output".utf8)
        try exportBytes.write(to: srt)
        try exportBytes.write(to: mov)
        let manifest = collection.appendingPathComponent("collection.json")
        try FileManager.default.removeItem(at: manifest)
        let queueFile = local.appendingPathComponent("\(job.id.uuidString)/queue.json")
        let queueBytes = try Data(contentsOf: queueFile)

        let ancestor = try job.folderAccesses[0].resolve()
        #expect(try BatchCaptionCollectionStore.provesMissingDocument(at: manifest, within: ancestor))

        let result = try await store.deleteCollectionProject(at: manifest, expectedID: job.id, childID: nil)
        #expect(result == nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: original) == originalBytes)
        #expect(try Data(contentsOf: srt) == exportBytes)
        #expect(try Data(contentsOf: mov) == exportBytes)
        #expect(try Data(contentsOf: queueFile) == queueBytes)
        let restarted = BatchCaptionQueueStore(rootURL: local)
        let restored = try await restarted.restore()
        #expect(restored == nil)
        await #expect(throws: CancellationError.self) { try await restarted.save(job) }
        #expect(!FileManager.default.fileExists(atPath: manifest.path))
    }

    @Test func missingCollectionFolderRequiresAnAccessibleAuthorizedAncestor() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("external")
        let collection = parent.appendingPathComponent("group")
        var job = BatchCaptionQueueJob()
        job.collectionFolder = .init(url: collection)
        let local = root.appendingPathComponent("local")
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        try FileManager.default.removeItem(at: collection)
        let manifest = collection.appendingPathComponent("collection.json")

        // No parent grant is not proof of absence, even when fileExists is false.
        await #expect(throws: CocoaError.self) {
            try await store.deleteCollectionProject(at: manifest, expectedID: job.id, childID: nil)
        }
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == false)
        job.folderAccesses = [.init(url: parent)]
        try await store.save(job, publishingCollection: false)
        let removed = try await store.deleteCollectionProject(at: manifest, expectedID: job.id, childID: nil)
        #expect(removed == nil)
        #expect(try await store.isCollectionProjectDeleted(for: job.id))
    }

    @Test func inaccessibleAncestorAndCorruptManifestDoNotWriteDeletionMarkers() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("external")
        let collection = parent.appendingPathComponent("group")
        let local = root.appendingPathComponent("local")
        var job = BatchCaptionQueueJob()
        job.collectionFolder = .init(url: collection)
        job.folderAccesses = [.init(url: parent)]
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let manifest = collection.appendingPathComponent("collection.json")
        try Data("corrupt".utf8).write(to: manifest)
        await #expect(throws: DecodingError.self) {
            try await store.deleteCollectionProject(at: manifest, expectedID: job.id, childID: nil)
        }
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == false)
        try FileManager.default.removeItem(at: collection)
        let denied = BatchCaptionQueueStore(rootURL: local,
            fileManager: CollectionDeletionDeniedFileManager(denied: parent))
        await #expect(throws: CocoaError.self) {
            try await denied.deleteCollectionProject(at: manifest, expectedID: job.id, childID: nil)
        }
        #expect(try await denied.isCollectionProjectDeleted(for: job.id) == false)
    }

    @Test func sandboxRelocationKeepsDocumentSuffixAndNeverRebasesExternalProviders() {
        let sandbox = UUID().uuidString
        let documents = URL(fileURLWithPath: "/current/Documents", isDirectory: true)
        let old = URL(fileURLWithPath: "/private/var/mobile/Containers/Data/Application/\(sandbox)/Documents/private/group/collection.json")
        let known = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(sandbox)/Documents")
        #expect(BatchCaptionCollectionStore.currentAppDocumentsURL(for: old, documents: documents,
            knownPreviousDocuments: [known]).path
            == "/current/Documents/private/group/collection.json")
        #expect(BatchCaptionCollectionStore.currentAppDocumentsURL(for: old, documents: documents) == old)
        let foreign = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(UUID().uuidString)/Documents/private/group/collection.json")
        #expect(BatchCaptionCollectionStore.currentAppDocumentsURL(for: foreign, documents: documents,
            knownPreviousDocuments: [known]) == foreign)
        let external = URL(fileURLWithPath: "/var/mobile/Containers/Shared/AppGroup/\(sandbox)/File Provider Storage/Downloads/group/collection.json")
        #expect(BatchCaptionCollectionStore.currentAppDocumentsURL(for: external, documents: documents) == external)
    }

    @Test(arguments: [false, true])
    func protectedSourceRejectionPreservesEditsAndAllNativeTrees(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let folder = root.appendingPathComponent("group")
        var job = BatchCaptionQueueJob()
        job.collectionFolder = .init(url: folder)
        var first = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        first.hasUserEdits = true
        first.editGeneration = 2
        var protected = BatchCaptionQueueItem(source: .photos("second"), displayName: "Second.mov")
        protected.hasUserEdits = true
        protected.editGeneration = 3
        let firstNative = folder.appendingPathComponent("children/\(first.id.uuidString)/edits/project.finalier")
        let protectedNative = folder.appendingPathComponent("children/\(protected.id.uuidString)/edits/project.finalier")
        let original = protectedNative.appendingPathComponent("Media/original.mov")
        try writeProject(firstNative, text: "first user edit")
        try writeProject(protectedNative, text: "second user edit")
        let originalBytes = Data("protected original".utf8)
        try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        try originalBytes.write(to: original)
        protected.source = .file(.init(url: original))
        job.items = [first, protected]
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let manifest = folder.appendingPathComponent("collection.json")
        let observed = [try ledger(in: firstNative), try ledger(in: protectedNative), original, manifest]
        let before = try observed.map { try Data(contentsOf: $0) }
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try await store.deleteCollectionProject(at: manifest, expectedID: job.id,
                childID: child ? protected.id : nil)
        }
        #expect(try observed.map { try Data(contentsOf: $0) } == before)
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == false)
        #expect(!FileManager.default.fileExists(atPath: local.appendingPathComponent("\(job.id.uuidString)/project-deletion.json").path))
        let restarted = BatchCaptionQueueStore(rootURL: local)
        #expect(try await restarted.restore()?.items.map(\.hasUserEdits) == [true, true])
        // A rejected preflight has no pending intent: ordinary publication is allowed.
        try await restarted.save(job)
        #expect(try await restarted.restoreCollection(from: manifest).items.map(\.hasUserEdits) == [true, true])
    }

    @Test(arguments: [false, true])
    func nativeTreePermissionRejectionDoesNotRecordDeletionIntent(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let folder = root.appendingPathComponent("group")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: folder)
        let native = folder.appendingPathComponent("children/\(item.id.uuidString)/edits/project.finalier")
        try writeProject(native, text: "saved user edit")
        let store = BatchCaptionQueueStore(rootURL: local)
        try await store.save(job)
        let bytes = try Data(contentsOf: ledger(in: native))
        let deniedRoot = folder.appendingPathComponent("children/\(item.id.uuidString)")
        let permissions = try FileManager.default.attributesOfItem(atPath: deniedRoot.path)[.posixPermissions]!
        defer { try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: deniedRoot.path) }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: deniedRoot.path)
        await #expect(throws: CocoaError.self) {
            try await store.deleteCollectionProject(at: folder.appendingPathComponent("collection.json"), expectedID: job.id, childID: child ? item.id : nil)
        }
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: deniedRoot.path)
        #expect(try Data(contentsOf: ledger(in: native)) == bytes)
        #expect(try await store.restore()?.items[0].hasUserEdits == true)
        #expect(!FileManager.default.fileExists(atPath: local.appendingPathComponent("\(job.id.uuidString)/project-deletion.json").path))
        // Restoring access permits a normal retry with the same saved project.
        try await store.deleteCollectionProject(at: folder.appendingPathComponent("collection.json"), expectedID: job.id, childID: child ? item.id : nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        if child {
            #expect(try await store.restore()?.items[0].hasUserEdits == false)
        } else {
            #expect(try await store.restore() == nil)
        }
    }

    @Test(arguments: [false, true])
    func removeFailurePreservesPendingEditsAndBlocksLatePublication(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let folder = root.appendingPathComponent("group")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        item.editGeneration = 2
        job.items = [item]
        job.collectionFolder = .init(url: folder)
        let native = folder.appendingPathComponent("children/\(item.id.uuidString)/edits/project.finalier")
        try writeProject(native, text: "saved user edit")
        let normal = BatchCaptionQueueStore(rootURL: local)
        try await normal.save(job)
        let bytes = try Data(contentsOf: ledger(in: native))
        let failed = BatchCaptionQueueStore(rootURL: local,
            fileManager: CollectionRemoveFailingFileManager(failedURL: native))
        let manifest = folder.appendingPathComponent("collection.json")
        await #expect(throws: CocoaError.self) {
            try await failed.deleteCollectionProject(at: manifest, expectedID: job.id, childID: child ? item.id : nil)
        }
        #expect(FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: ledger(in: native)) == bytes)
        let restarted = BatchCaptionQueueStore(rootURL: local)
        #expect(try await restarted.isCollectionProjectDeleted(for: job.id) == false)
        let manifestBytes = try Data(contentsOf: manifest)
        await #expect(throws: BatchCaptionQueueError.interrupted) { try await restarted.save(job) }
        await #expect(throws: BatchCaptionQueueError.interrupted) {
            try await restarted.recordUserEdit(job: job, item: item, project: native)
        }
        await #expect(throws: BatchCaptionQueueError.interrupted) {
            try await restarted.projectURL(jobID: job.id, itemID: item.id)
        }
        if !child {
            await #expect(throws: BatchCaptionQueueError.interrupted) {
                try await restarted.restoreCollection(from: manifest)
            }
        }
        #expect(try Data(contentsOf: manifest) == manifestBytes)
        #expect(FileManager.default.fileExists(atPath: native.path))
        _ = try await restarted.deleteCollectionProject(at: manifest, expectedID: job.id, childID: child ? item.id : nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        if child {
            #expect(try await restarted.restore()?.items[0].hasUserEdits == false)
            // Completed child intent has cleared; unrelated group publication can continue.
            try await restarted.save(job)
        } else {
            #expect(try await restarted.isCollectionProjectDeleted(for: job.id))
            #expect(try await restarted.restore() == nil)
            await #expect(throws: CancellationError.self) { try await restarted.save(job) }
        }
    }

    /// A partial removal must not freeze the queue for good: the next cold
    /// restore finishes the recorded intent and publication works again.
    @Test(arguments: [false, true])
    func coldRestoreCompletesInterruptedDeletionAndUnblocksPublication(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let folder = root.appendingPathComponent("group")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.hasUserEdits = true
        item.editGeneration = 2
        job.items = [item]
        job.collectionFolder = .init(url: folder)
        let native = folder.appendingPathComponent("children/\(item.id.uuidString)/edits/project.finalier")
        try writeProject(native, text: "saved user edit")
        try await BatchCaptionQueueStore(rootURL: local).save(job)
        let retained = folder.appendingPathComponent("retained.srt")
        let retainedBytes = Data("independent retained export".utf8)
        try retainedBytes.write(to: retained)
        let failed = BatchCaptionQueueStore(rootURL: local,
            fileManager: CollectionRemoveFailingFileManager(failedURL: native))
        let manifest = folder.appendingPathComponent("collection.json")
        await #expect(throws: CocoaError.self) {
            try await failed.deleteCollectionProject(at: manifest, expectedID: job.id, childID: child ? item.id : nil)
        }
        let restarted = BatchCaptionQueueStore(rootURL: local)
        await #expect(throws: BatchCaptionQueueError.interrupted) { try await restarted.save(job) }
        let restored = try await restarted.restore()
        #expect(!FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: retained) == retainedBytes)
        if child {
            #expect(restored?.items[0].hasUserEdits == false)
            try await restarted.save(try #require(restored))
        } else {
            #expect(restored == nil)
            #expect(try await restarted.isCollectionProjectDeleted(for: job.id))
        }
    }

    @Test func staleFolderBookmarkResolvesAndIsRecreated() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let moved = root.appendingPathComponent("moved")
        try FileManager.default.createDirectory(at: moved, withIntermediateDirectories: true)
        let reference = BatchCaptionQueueAccessReference(url: root)
        _ = try #require(reference.bookmark)
        let resolution = try reference.resolveRefreshing { _, stale in stale = true; return moved }
        #expect(resolution.url == moved)
        #expect(resolution.refreshed?.url == moved && resolution.refreshed?.bookmark != nil)
        #expect(try reference.resolveRefreshing().refreshed == nil)
    }

    @Test func publishFallsBackToAppDocumentsWhenFolderBookmarkCannotResolve() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let group = documents.appendingPathComponent("unresolvable-bookmark-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: group) }
        func unresolvable(_ url: URL) throws -> BatchCaptionQueueAccessReference {
            try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
                from: JSONSerialization.data(withJSONObject: [
                    "url": url.absoluteString, "bookmark": Data([1, 2, 3]).base64EncodedString()
                ]))
        }
        var job = BatchCaptionQueueJob()
        job.items = [BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")]
        job.collectionFolder = try unresolvable(group)
        #expect(throws: (any Error).self) { try job.collectionFolder?.resolve() }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        try await store.save(job)
        #expect(FileManager.default.fileExists(atPath: group.appendingPathComponent("collection.json").path))
        // The re-created reference is persisted for the next cold restore.
        let restored = try #require(try await store.restore())
        #expect(try restored.collectionFolder?.resolve().lastPathComponent == group.lastPathComponent)
        // A folder outside app Documents never falls back to its recorded path.
        let external = root.appendingPathComponent("external")
        job.collectionFolder = try unresolvable(external)
        await #expect(throws: (any Error).self) { try await store.save(job) }
        #expect(!FileManager.default.fileExists(atPath: external.path))
    }

    @Test func failedNativeCopyLeavesNoStagingDirectory() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("children")
        #expect(throws: (any Error).self) {
            try BatchCaptionCollectionStore.copyNativeProject(
                from: root.appendingPathComponent("missing/project.finalier"),
                to: parent.appendingPathComponent("target"), proofs: nil)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: parent.path).isEmpty)
    }

    @Test func legacyDeletionRecordRemainsReadable() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        item.editGeneration = 2
        item.hasUserEdits = true
        job.items = [item]
        try await store.save(job)
        let marker = root.appendingPathComponent("\(job.id.uuidString)/project-deletion.json")
        try Data("{\"groupDeleted\":false,\"childEditGenerations\":{\"\(item.id.uuidString)\":2}}".utf8).write(to: marker)
        #expect(try await store.restore()?.items[0].hasUserEdits == false)
        try Data("{\"groupDeleted\":true,\"childEditGenerations\":{}}".utf8).write(to: marker)
        #expect(try await store.restore() == nil)
    }

    @Test(arguments: [false, true])
    func appCapturedDocumentRootRestoresMissingManifestAfterRelocation(child: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("local")
        let oldDocuments = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(UUID().uuidString)/Documents")
        let documents = root.appendingPathComponent("Documents")
        var job = BatchCaptionQueueJob()
        let original = documents.appendingPathComponent("media/original.mov")
        try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        let originalBytes = Data("controlled source".utf8)
        try originalBytes.write(to: original)
        var item = BatchCaptionQueueItem(source: .file(.init(url: oldDocuments.appendingPathComponent("media/original.mov"))), displayName: "Original.mov")
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: oldDocuments.appendingPathComponent("group"))
        let previous = BatchCaptionQueueStore(rootURL: local,
            fileManager: CollectionDocumentsFileManager(documents: oldDocuments))
        try await previous.save(job, publishingCollection: false)
        let fm = CollectionDocumentsFileManager(documents: documents)
        let manifest = documents.appendingPathComponent("group/collection.json")
        let native = documents.appendingPathComponent("group/children/\(item.id.uuidString)/edits/project.finalier")
        try writeProject(native, text: "relocated generated project")
        if child {
            let document = BatchCaptionCollectionStore.Document(manifest: TaptionCollectionManifest(id: job.id,
                title: "group", children: [TaptionCollectionChild(id: item.id, title: item.displayName)]), queue: job)
            try JSONEncoder().encode(document).write(to: manifest)
        }
        #expect(BatchCaptionQueueStore.currentAppDocumentsURL(for: job.collectionFolder!.url.appendingPathComponent("collection.json"),
            rootURL: local, fileManager: fm) == manifest)
        let restarted = BatchCaptionQueueStore(rootURL: local, fileManager: fm)
        _ = try await restarted.deleteCollectionProject(at: job.collectionFolder!.url.appendingPathComponent("collection.json"),
            expectedID: job.id, childID: child ? item.id : nil)
        #expect(!FileManager.default.fileExists(atPath: native.path))
        #expect(try Data(contentsOf: original) == originalBytes)
        #expect(try await restarted.isCollectionProjectDeleted(for: job.id) == !child)
        if child {
            let restored = try #require(try await restarted.restore())
            #expect(restored.items[0].hasUserEdits == false)
            #expect(try restored.collectionFolder?.resolve().resolvingSymlinksInPath().standardizedFileURL
                == manifest.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL)
        }
    }

    @Test func foreignDocumentsCannotDeleteMatchingLocalCopy() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = root.appendingPathComponent("Documents")
        let local = root.appendingPathComponent("local")
        let foreign = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(UUID().uuidString)/Documents")
        let fm = CollectionDocumentsFileManager(documents: documents)
        let store = BatchCaptionQueueStore(rootURL: local, fileManager: fm)
        var job = BatchCaptionQueueJob()
        let item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        job.items = [item]
        job.collectionFolder = .init(url: foreign.appendingPathComponent("group"))
        let native = documents.appendingPathComponent("group/children/\(item.id.uuidString)/project.finalier")
        try writeProject(native, text: "independent local project")
        let before = try Data(contentsOf: ledger(in: native))
        try await store.save(job, publishingCollection: false)
        let foreignManifest = foreign.appendingPathComponent("group/collection.json")
        #expect(BatchCaptionQueueStore.currentAppDocumentsURL(for: foreignManifest, rootURL: local, fileManager: fm) == foreignManifest)
        await #expect(throws: CocoaError.self) {
            try await store.deleteCollectionProject(at: foreignManifest, expectedID: job.id, childID: nil)
        }
        #expect(try Data(contentsOf: ledger(in: native)) == before)
        #expect(try await store.isCollectionProjectDeleted(for: job.id) == false)
    }

    @Test func cutInputSnapshotIsIndependentOfLaterEditorSave() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        let job = UUID(), item = UUID()
        let project = try await store.projectURL(jobID: job, itemID: item)
        try writeProject(project, text: "cut at start")
        let snapshot = try await store.cutInputSnapshot(from: project, jobID: job, itemID: item)
        let before = try BatchCaptionQueueProjectProofs.packageProof(at: snapshot)
        try writeProject(project, text: "later editor save")
        #expect(snapshot != project)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: snapshot) == before)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: project) != before)
        #expect(try FinalierProjectStore.open(url: snapshot).decoded.subtitles.records.map(\.text) == ["cut at start"])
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
        let editedProof = try BatchCaptionQueueProjectProofs.packageProof(at: edited)
        let oldCheckpointProof = try BatchCaptionQueueProjectProofs.packageProof(at: project)
        item.analysisGeneration = 1
        item.artifactRevisionID = UUID()
        let newProject = try await store.projectURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        try writeProject(newProject, text: "new recognition")
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        job.items = [item]
        try await store.save(job)
        let nextEdit = try await store.editableProjectURL(job: job, item: item)
        #expect(nextEdit != edited)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: edited) == editedProof)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: project) == oldCheckpointProof)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: nextEdit) == BatchCaptionQueueProjectProofs.packageProof(at: newProject))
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
        let corruptedLedgerKey = try ledgerKey(item.projectProofs)
        item.projectProofs?[corruptedLedgerKey] = .init(byteCount: 1, sha256: "not-an-owned-hash")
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
            try BatchCaptionCollectionStore.contained("children/escape/project.finalier", in: external)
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
        let relative = "children/\(item.id.uuidString)/inputs/\(UUID().uuidString)/project.finalier"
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
        let expected = FinalierProjectPaths.canonicalPackageURL(
            moved.appendingPathComponent(relative).resolvingSymlinksInPath()
        ).path
        #expect(restored.items[0].reanalysisProject.map {
            FinalierProjectPaths.canonicalPackageURL($0.url.resolvingSymlinksInPath()).path
        } == expected)
        #expect(expected != FinalierProjectPaths.canonicalPackageURL(input.resolvingSymlinksInPath()).path)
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
        let editedProof = try BatchCaptionQueueProjectProofs.packageProof(at: editing)
        item.hasUserEdits = true
        job.items = [item]
        job.collectionFolder = .init(url: root.appendingPathComponent("external"))
        try await store.save(job)
        let externalEditing = try await store.editableProjectURL(job: job, item: item)
        #expect(externalEditing != editing)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: externalEditing) == editedProof)
        #expect(try BatchCaptionQueueProjectProofs.packageProof(at: project) != editedProof)
    }

    @Test func unchangedContentWithANewGenerationPublishesIndependentCheckpoint() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        let external = root.appendingPathComponent("external")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try writeProject(project, text: "same recognized caption")
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        let firstProofs = item.projectProofs
        job.items = [item]
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        let parent = external.appendingPathComponent("collection.json")
        let firstDocument = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: parent))
        let firstPath = try #require(firstDocument.manifest.children.first?.projectRelativePath)
        let firstCheckpoint = external.appendingPathComponent(firstPath).deletingLastPathComponent()

        // Same recognized text, new generation: the generation ledger differs.
        try writeProject(project, text: "same recognized caption")
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        #expect(item.projectProofs != firstProofs)
        job.items = [item]
        // This save used to throw outputCollision even though the new native
        // proof set was valid. Identical content is the discriminating case.
        try await store.save(job)
        let secondDocument = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: parent))
        let secondPath = try #require(secondDocument.manifest.children.first?.projectRelativePath)
        #expect(secondPath != firstPath)
        #expect(BatchCaptionQueueProjectProofs.validates(firstProofs, in: firstCheckpoint))
        let secondCheckpoint = external.appendingPathComponent(secondPath).deletingLastPathComponent()
        #expect(BatchCaptionQueueProjectProofs.validates(item.projectProofs, in: secondCheckpoint))
        #expect(try ledgerKey(item.projectProofs) != ledgerKey(firstProofs))
        let rebuilt = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("rebuilt"))
        let restored = try await rebuilt.restoreCollection(from: parent)
        #expect(restored.items.first?.projectProofs == item.projectProofs)
    }

    @Test func legacyCheckpointRestoresRejectsCorruptionAndPreservesExistingPath() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("local"))
        let external = root.appendingPathComponent("external")
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("first"), displayName: "First.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        try writeProject(project, text: "legacy recognized caption")
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        job.items = [item]
        job.collectionFolder = .init(url: external)
        try await store.save(job)
        let parent = external.appendingPathComponent("collection.json")
        var document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: parent))
        let publishedPath = try #require(document.manifest.children.first?.projectRelativePath)
        let canonicalHash = try #require(item.projectProofs?[try ledgerKey(item.projectProofs)]?.sha256)
        let legacyPath = "children/\(item.id.uuidString)/revisions/legacy/\(canonicalHash)/project.finalier"
        let legacyProject = external.appendingPathComponent(legacyPath)
        try FileManager.default.moveItem(at: external.appendingPathComponent(publishedPath).deletingLastPathComponent(),
            to: legacyProject.deletingLastPathComponent())
        let child = try #require(document.manifest.children.first)
        document.manifest = TaptionCollectionManifest(id: document.manifest.id,
            title: document.manifest.title, activeChildID: document.manifest.activeChildID,
            children: [.init(id: child.id, title: child.title, projectRelativePath: legacyPath,
                editGeneration: child.editGeneration, analysisGeneration: child.analysisGeneration,
                settingsFingerprint: child.settingsFingerprint)])
        try JSONEncoder().encode(document).write(to: parent, options: .atomic)
        let originalParent = try Data(contentsOf: parent)
        let legacyLedger = try ledger(in: legacyProject)
        let originalProject = try Data(contentsOf: legacyLedger)
        let rebuilt = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("rebuilt"))
        // A legacy path is not permission to skip the complete proof check.
        try Data("tampered".utf8).write(to: legacyLedger, options: .atomic)
        await #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try await rebuilt.restoreCollection(from: parent)
        }
        #expect(try Data(contentsOf: parent) == originalParent)
        try originalProject.write(to: legacyLedger, options: .atomic)
        let restored = try await rebuilt.restoreCollection(from: parent)
        #expect(restored.items.first?.projectProofs == item.projectProofs)
        try await rebuilt.save(restored)
        let republished = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: parent))
        #expect(republished.manifest.children.first?.projectRelativePath == legacyPath)
        #expect(!FileManager.default.fileExists(atPath: external.appendingPathComponent(publishedPath).path))
        #expect(try Data(contentsOf: legacyLedger) == originalProject)
        #expect(BatchCaptionQueueProjectProofs.validates(item.projectProofs, in: legacyProject.deletingLastPathComponent()))
    }

    private func writeProject(_ project: URL, text: String) throws {
        try FinalierTestSupport.publishProject(at: project, text: text)
    }

    /// `generation.json` of the head generation of a `.finalier` checkpoint.
    private func ledger(in package: URL) throws -> URL {
        let generations = package.appendingPathComponent("Generations")
        let names = try FileManager.default.contentsOfDirectory(atPath: generations.path).sorted()
        return generations.appendingPathComponent(try #require(names.last))
            .appendingPathComponent("generation.json")
    }

    private func ledgerKey(_ proofs: [String: BatchCaptionQueueFileProof]?) throws -> String {
        try #require(proofs?.keys.filter { $0.hasSuffix("/generation.json") }.sorted().last)
    }
}

private final class CollectionDeletionDeniedFileManager: FileManager, @unchecked Sendable {
    let denied: URL

    init(denied: URL) {
        self.denied = denied.resolvingSymlinksInPath().standardizedFileURL
        super.init()
    }

    override func contentsOfDirectory(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []) throws -> [URL] {
        if url.resolvingSymlinksInPath().standardizedFileURL == denied { throw CocoaError(.fileReadNoPermission) }
        return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
    }
}

private final class CollectionRemoveFailingFileManager: FileManager, @unchecked Sendable {
    let failedURL: URL
    init(failedURL: URL) { self.failedURL = failedURL.resolvingSymlinksInPath().standardizedFileURL; super.init() }
    override func removeItem(at url: URL) throws {
        if url.resolvingSymlinksInPath().standardizedFileURL == failedURL { throw CocoaError(.fileWriteNoPermission) }
        try super.removeItem(at: url)
    }
}

private final class CollectionDocumentsFileManager: FileManager, @unchecked Sendable {
    let documents: URL
    init(documents: URL) { self.documents = documents; super.init() }
    override func urls(for directory: FileManager.SearchPathDirectory, in domainMask: FileManager.SearchPathDomainMask) -> [URL] {
        directory == .documentDirectory ? [documents] : super.urls(for: directory, in: domainMask)
    }
}
