import Foundation
import Testing
@testable import Taption

/// `REVPKG1104`: imported comments persist per project in app storage, as a
/// versioned document that is never destroyed when this build cannot read it.
struct ReviewCommentStoreTests {
    private func makeStore() throws -> (ReviewCommentStore, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("review-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (ReviewCommentStore(baseDirectoryURL: directory), directory)
    }

    private func anImport(_ texts: [String]) -> ReviewCommentImport {
        ReviewCommentImport(
            id: UUID(), importedAt: Date(timeIntervalSince1970: 1_762_300_000), packageID: UUID(), reviewer: "Dana",
            rejectedCount: 1,
            comments: texts.map { ReviewComment(id: UUID(), segmentID: nil, startFrame: nil, endFrame: nil, textHash: nil, text: $0) }
        )
    }

    @Test func appendWritesGenerationsPerProjectAndLoadsThemBack() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let project = UUID(), other = UUID()
        #expect(store.loadState(projectID: project) == .missing)
        #expect(store.load(projectID: project) == .empty(projectID: project))
        let first = try store.append(anImport(["a"]), projectID: project)
        #expect(first.generation == 1 && first.imports.count == 1)
        let second = try store.append(anImport(["b", "c"]), projectID: project)
        #expect(second.generation == 2 && second.allComments.map(\.text) == ["a", "b", "c"])
        #expect(store.load(projectID: project) == second)
        #expect(store.load(projectID: other).imports.isEmpty, "another project's file is separate")
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("\(project.uuidString.lowercased()).json").path))
        let cleared = try store.removeAll(projectID: project)
        #expect(cleared.generation == 3 && cleared.imports.isEmpty)
    }

    @Test func unreadableFileIsPreservedAsASidecarBeforeTheFirstWrite() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let project = UUID()
        let url = store.fileURL(projectID: project)
        try Data("{ not json".utf8).write(to: url)
        #expect(store.loadState(projectID: project) == .unreadable)
        #expect(store.load(projectID: project).imports.isEmpty)
        try store.append(anImport(["a"]), projectID: project)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        #expect(names.count == 2)
        #expect(names.contains { $0.contains(".unreadable-") })
        let sidecar = try #require(names.first { $0.contains(".unreadable-") })
        #expect(try Data(contentsOf: directory.appendingPathComponent(sidecar)) == Data("{ not json".utf8))
    }

    @Test func newerSchemaBlocksSavingAndLoadsEmpty() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let project = UUID()
        let newer = """
        {"format":"finalier.review-comments","schema_version":99,"generation":7,"project_id":"\(project.uuidString)","imports":[]}
        """
        try Data(newer.utf8).write(to: store.fileURL(projectID: project))
        #expect(store.loadState(projectID: project) == .newerSchemaVersion(99))
        #expect(store.load(projectID: project).imports.isEmpty)
        #expect(throws: ReviewCommentStoreError.newerLibraryOnDisk(schemaVersion: 99)) {
            try store.append(anImport(["a"]), projectID: project)
        }
        #expect(try Data(contentsOf: store.fileURL(projectID: project)) == Data(newer.utf8), "left byte-identical")
    }

    @Test func fileForAnotherProjectIsTreatedAsUnreadable() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let project = UUID(), other = UUID()
        try store.append(anImport(["a"]), projectID: other)
        try FileManager.default.moveItem(at: store.fileURL(projectID: other), to: store.fileURL(projectID: project))
        #expect(store.loadState(projectID: project) == .unreadable)
    }

    @Test func sharedStoreLivesUnderTheExistingFinalierRoot() {
        let path = ReviewCommentStore.shared.baseDirectoryURL.path
        #expect(path.hasSuffix("/FINALiER/ReviewComments"))
        #expect(path.contains("Application Support"))
    }
}
