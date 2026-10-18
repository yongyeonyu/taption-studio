import Foundation
import Testing
@testable import Taption

private final class GeneratedDocumentFailingFileManager: FileManager, @unchecked Sendable {
    var deniedRemoval: String?
    override func removeItem(at URL: URL) throws {
        if URL.path == deniedRemoval { throw CocoaError(.fileWriteNoPermission) }
        try super.removeItem(at: URL)
    }
}

struct TaptionGeneratedDocumentStoreTests {
    private struct Fixture {
        let root: URL
        let store: TaptionGeneratedDocumentStore
        var original: URL { root.appendingPathComponent("original.mp4") }
        init(fileManager: FileManager = .default) throws {
            root = fileManager.temporaryDirectory.appendingPathComponent("generated-docs-\(UUID().uuidString)")
            store = TaptionGeneratedDocumentStore(documents: root.appendingPathComponent("Documents"),
                applicationSupport: root.appendingPathComponent("Support"), fileManager: fileManager)
            try fileManager.createDirectory(at: store.documents, withIntermediateDirectories: true)
            try Data("working-copy".utf8).write(to: original)
        }
        func file(_ relative: String, text: String = "working-copy") throws -> URL {
            let url = store.documents.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
            return url
        }
        func project(_ relative: String, source: URL) throws -> URL {
            let escaped = source.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
            return try file(relative, text: "<fcpxml version=\"1.11\"><resources><asset id=\"r1\"><media-rep src=\"\(escaped)\"/></asset></resources></fcpxml>")
        }
        /// A real `.finalier` package whose `media.json` references `source`.
        func package(_ relative: String, source: URL) throws -> URL {
            let url = store.documents.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FinalierTestSupport.publishProject(at: url, mediaURL: source)
            return url
        }
        func clear(preserving: [URL] = [], projects: [URL] = [], active: Bool = false) throws -> TaptionGeneratedDocumentStore.CleanupResult {
            try store.clear(preserving: preserving, projectURLs: projects, workActive: active)
        }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    @Test func unusedRegisteredCopyIsUnlinkedAndOriginalExportsAndModelsRemain() throws {
        let fixture = try Fixture(); defer { fixture.remove() }
        let copy = try fixture.file("Analysis/clip.mp4")
        let original = try fixture.file("User/clip.mp4", text: "original")
        let exported = try fixture.file("Analysis/final.srt", text: "reviewed subtitles")
        let model = try fixture.file("WhisperModels/model.bin", text: "model bytes")
        try fixture.store.register(copy, kind: .analysisInputCopy, originalSourceURL: fixture.original)
        let before = try fixture.store.usage(preserving: [], projectURLs: [], workActive: false)
        #expect(before.byteCount == 12 && before.fileCount == 1 && before.reclaimableByteCount > 0)
        let result = try fixture.clear()
        #expect(result.removed.byteCount == 12 && result.removed.fileCount == 1 && result.failedFileCount == 0)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        #expect(try Data(contentsOf: original) == Data("original".utf8))
        #expect(try Data(contentsOf: exported) == Data("reviewed subtitles".utf8))
        #expect(try Data(contentsOf: model) == Data("model bytes".utf8))
        #expect(try fixture.store.usage(preserving: [], projectURLs: [], workActive: false) == .empty)
        #expect(try fixture.clear().removed == .empty)
    }

    @Test func sharedWorkingCopySurvivesUntilLastNativeProjectIsDeleted() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/shared.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let a = try f.package("project/A.finalier", source: copy)
        let b = try f.package("project/B.finalier", source: copy)
        let store = LocalAISSProjectStore(projectDirectoryURL: f.store.documents.appendingPathComponent("project"))
        #expect(try f.clear().removed == .empty)
        #expect(try store.deleteProject(at: a))
        #expect(try f.clear().removed == .empty)
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
        #expect(try store.deleteProject(at: b))
        #expect(try f.clear().removed.fileCount == 1)
    }

    @Test func selectedMediaAndActiveWorkCannotBeReclaimed() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        #expect(try f.clear(preserving: [copy]).removed == .empty)
        #expect(try f.clear(active: true).removed == .empty)
        #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: true).reclaimableByteCount == 0)
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
    }

    @Test func workingCopyIsRetainedWhenItsOriginalIsUnavailable() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        #expect(throws: NSError.self) { try f.store.register(copy, kind: .analysisInputCopy) }
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        try FileManager.default.removeItem(at: f.original)
        #expect(try f.clear().removed == .empty)
        #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount == 0)
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
    }

    @Test func nativeFrameSidecarPinsSourceWhenFCPXMLResourcesAreEmpty() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        // The package's media.json pins the source; no FCPXML or sidecar exists.
        let package = try f.package("project/Keep.finalier", source: copy)
        #expect(try f.clear().removed == .empty)
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
        try FileManager.default.removeItem(at: package)
        #expect(try f.clear().removed.fileCount == 1)
    }

    @Test func partialRemovalReportsActualBytesAndRetainsRetryableReceipts() throws {
        let fm = GeneratedDocumentFailingFileManager()
        let f = try Fixture(fileManager: fm); defer { f.remove() }
        let first = try f.file("Analysis/first.mp4")
        let denied = try f.file("Analysis/second.mp4")
        try f.store.register(first, kind: .analysisInputCopy, originalSourceURL: f.original)
        try f.store.register(denied, kind: .analysisInputCopy, originalSourceURL: f.original)
        fm.deniedRemoval = denied.path
        let result = try f.clear()
        #expect(result.failedFileCount == 1 && result.removed.fileCount == 1 && result.removed.byteCount == 12)
        #expect(!fm.fileExists(atPath: first.path))
        #expect(try Data(contentsOf: denied) == Data("working-copy".utf8))
        fm.deniedRemoval = nil
        #expect(try f.clear().removed.fileCount == 1)
        #expect(!fm.fileExists(atPath: denied.path))
    }

    @Test func modifiedOrReplacedFileDoesNotInheritDeletionAuthority() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        try Data("modified user media".utf8).write(to: copy)
        #expect(try f.clear().removed == .empty)
        #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount == 0)
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let modified = try #require(copy.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        try FileManager.default.moveItem(at: copy, to: copy.appendingPathExtension("kept-original"))
        try Data("different user data".utf8).write(to: copy)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: copy.path)
        #expect(try f.clear().removed == .empty)
        #expect(try Data(contentsOf: copy) == Data("different user data".utf8))
    }

    @Test func unreadableOrMalformedNativeReferencesFailClosed() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let project = f.store.documents.appendingPathComponent("project/Bad/Bad.fcpxml")
        for xml in ["<fcpxml><broken>", "<envelope><fcpxml/></envelope>"] {
            _ = try f.file("project/Bad/Bad.fcpxml", text: xml)
            #expect(throws: NSError.self) { try f.clear() }
            #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount == 0)
            #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
        }
        try FileManager.default.removeItem(at: project)
        #expect(throws: NSError.self) { try f.clear(projects: [project]) }
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
    }

    @Test func externalProjectAndRelativePercentEncodedMediaPinTheCopy() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/a b.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let external = f.root.appendingPathComponent("External.fcpxml")
        try Data("<fcpxml><asset src=\"Documents/Analysis/a%20b.mp4\"/></fcpxml>".utf8).write(to: external)
        #expect(try f.clear(projects: [external]).removed == .empty)
        #expect(try f.clear().removed.fileCount == 1) // discriminating reference-removal control
    }

    @Test func queueReferencesRemainAfterProjectRemoval() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        var job = BatchCaptionQueueJob()
        job.items = [BatchCaptionQueueItem(source: .file(.init(url: copy)), displayName: "Clip")]
        let queue = f.store.applicationSupport.appendingPathComponent("BatchCaptionQueue/\(job.id)/queue.json")
        try FileManager.default.createDirectory(at: queue.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = try JSONEncoder().encode(job)
        try bytes.write(to: queue)
        #expect(try f.clear().removed == .empty)
        #expect(try Data(contentsOf: queue) == bytes)
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
        try FileManager.default.removeItem(at: queue)
        #expect(try f.clear().removed.fileCount == 1)
    }

    @Test(arguments: [false, true])
    func unresolvableQueueBookmarkDefersCleanup(original: Bool) throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let object: [String: Any] = [
            "url": URL(fileURLWithPath: "/old-external/unknown-source.mov").absoluteString,
            "bookmark": Data([0, 1, 2, 3]).base64EncodedString()
        ]
        let access = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: object))
        var item = BatchCaptionQueueItem(source: original ? .photos("controlled") : .file(access), displayName: "Clip")
        if original { item.originalSource = access }
        var job = BatchCaptionQueueJob(); job.items = [item]
        let queue = f.store.applicationSupport.appendingPathComponent("BatchCaptionQueue/\(job.id)/queue.json")
        try FileManager.default.createDirectory(at: queue.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = try JSONEncoder().encode(job); try bytes.write(to: queue)
        #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount == 0)
        #expect(throws: NSError.self) { try f.clear() }
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
        #expect(try Data(contentsOf: queue) == bytes)
        try FileManager.default.removeItem(at: queue)
        #expect(try f.clear().removed.fileCount == 1)
    }

    @Test(arguments: [false, true])
    func photoBackedCopyIgnoresOnlyUnrelatedUnavailableQueueBookmark(pointsAtCopy: Bool) throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        // The local original supplies the test's availability proof; the
        // Photos identifier exercises the distinct app-created-copy policy.
        try f.store.register(copy, kind: .analysisInputCopy,
            originalSourceURL: f.original, originalPhotoIdentifier: "known-photo")
        let recordedURL = pointsAtCopy ? copy : URL(fileURLWithPath: "/old-external/unknown.mov")
        let object: [String: Any] = [
            "url": recordedURL.absoluteString,
            "bookmark": Data([0, 1, 2, 3]).base64EncodedString()
        ]
        let access = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: object))
        var job = BatchCaptionQueueJob()
        job.items = [BatchCaptionQueueItem(source: .file(access), displayName: "Clip")]
        let queue = f.store.applicationSupport.appendingPathComponent("BatchCaptionQueue/\(job.id)/queue.json")
        try FileManager.default.createDirectory(at: queue.deletingLastPathComponent(), withIntermediateDirectories: true)
        let queueBytes = try JSONEncoder().encode(job)
        try queueBytes.write(to: queue)

        if pointsAtCopy {
            #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount == 0)
            #expect(throws: NSError.self) { try f.clear() }
            #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
        } else {
            #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount > 0)
            #expect(try f.clear().removed.fileCount == 1)
            #expect(!FileManager.default.fileExists(atPath: copy.path))
        }
        #expect(try Data(contentsOf: queue) == queueBytes)
        #expect(try Data(contentsOf: f.original) == Data("working-copy".utf8))
    }

    @Test func recordedTaptionContainerPinsMediaButOtherAppContainerDoesNot() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let previous = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(UUID())/Documents")
        let roots = f.store.applicationSupport.appendingPathComponent("BatchCaptionQueue/app-document-roots.json")
        try FileManager.default.createDirectory(at: roots.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode([previous]).write(to: roots)
        let project = try f.project("project/Keep/Keep.fcpxml", source: previous.appendingPathComponent("Analysis/clip.mp4"))
        #expect(try f.clear().removed == .empty)
        let other = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(UUID())/Documents/Analysis/clip.mp4")
        _ = try f.project("project/Keep/Keep.fcpxml", source: other)
        #expect(try f.clear().removed.fileCount == 1)
        #expect(FileManager.default.fileExists(atPath: project.path))
    }

    @Test func reservedRootsAndUserExportsCannotBeRegistered() throws {
        let f = try Fixture(); defer { f.remove() }
        for path in ["project/A/A.mp4", "WhisperModels/model.mp4", "Avatars/avatar.json", "huggingface/tokenizer.json", "User/final.srt", "User/user.fcpxml"] {
            let file = try f.file(path)
            #expect(throws: NSError.self) { try f.store.register(file, kind: .analysisDerivative) }
            #expect(try Data(contentsOf: file) == Data("working-copy".utf8))
        }
    }

    @Test func symlinksAndTraversalReceiptsCannotEscapeTheirOwnedRoot() throws {
        let f = try Fixture(); defer { f.remove() }
        let external = f.root.appendingPathComponent("original.mp4")
        try Data("original".utf8).write(to: external)
        let link = f.store.documents.appendingPathComponent("Analysis/clip.mp4")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: external)
        #expect(throws: NSError.self) { try f.store.register(link, kind: .analysisInputCopy, originalSourceURL: f.original) }
        var registry = TaptionGeneratedDocumentStore.Registry()
        registry.files = [.init(relativePath: "../original.mp4", kind: .analysisInputCopy, byteCount: 8, modifiedAt: 0)]
        try FileManager.default.createDirectory(at: f.store.registryURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(registry).write(to: f.store.registryURL)
        #expect(throws: NSError.self) { try f.clear() }
        #expect(try Data(contentsOf: external) == Data("original".utf8))
    }

    @Test func corruptQueueAndUnknownRegistrySchemaDeferCleanup() throws {
        let f = try Fixture(); defer { f.remove() }
        let copy = try f.file("Analysis/clip.mp4")
        try f.store.register(copy, kind: .analysisInputCopy, originalSourceURL: f.original)
        let queue = f.store.applicationSupport.appendingPathComponent("BatchCaptionQueue/\(UUID())/queue.json")
        try FileManager.default.createDirectory(at: queue.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("corrupt".utf8).write(to: queue)
        #expect(throws: Error.self) { try f.clear() }
        #expect(try f.store.usage(preserving: [], projectURLs: [], workActive: false).reclaimableByteCount == 0)
        var registry = try JSONDecoder().decode(TaptionGeneratedDocumentStore.Registry.self, from: Data(contentsOf: f.store.registryURL))
        registry.schemaVersion = 2
        try JSONEncoder().encode(registry).write(to: f.store.registryURL)
        #expect(throws: NSError.self) { try f.clear() }
        #expect(try Data(contentsOf: copy) == Data("working-copy".utf8))
    }
}
