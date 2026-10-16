import Foundation
import TaptionFinalierPackageIO
import TaptionProjectFormatKit
import Testing
@testable import Taption

/// Listing and transactional deletion of managed `.finalier` packages.
struct LocalAISSProjectStoreTests {
    @Test func deniedProjectTraversalPreservesFilesAndAllowsDeletionRetry() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("local-denied-\(UUID().uuidString)")
        let directory = root.appendingPathComponent("project")
        let project = directory.appendingPathComponent("Denied.finalier", isDirectory: true)
        let output = root.appendingPathComponent("exports/export.srt")
        try fm.createDirectory(at: project, withIntermediateDirectories: true)
        try fm.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            try? fm.removeItem(at: root)
        }
        try Data("native project".utf8).write(to: project.appendingPathComponent("package.json"))
        try Data("exported subtitles".utf8).write(to: output)
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        #expect(try !store.isProjectMissing(at: project))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: directory.path)
        #expect(!fm.fileExists(atPath: project.path))
        // Denied traversal is not proof of absence: the entry is preserved and a
        // deletion attempt fails without touching anything.
        #expect(try !store.isProjectMissing(at: project))
        #expect(throws: (any Error).self) { try store.deleteProject(at: project) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        #expect(try Data(contentsOf: project.appendingPathComponent("package.json"))
            == Data("native project".utf8))
        #expect(try store.deleteProject(at: project))
        #expect(try store.isProjectMissing(at: project))
        #expect(try Data(contentsOf: output) == Data("exported subtitles".utf8))
    }

    @Test func projectFilesListsOnlyFinalierPackages() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        // Legacy documents and folders of the removed formats are never listed.
        try "{}".write(to: directory.appendingPathComponent("Legacy.aissproj"), atomically: true, encoding: .utf8)
        let legacyFolder = directory.appendingPathComponent("OldNative", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyFolder, withIntermediateDirectories: false)
        try "<fcpxml/>".write(
            to: legacyFolder.appendingPathComponent("OldNative.fcpxml"), atomically: true, encoding: .utf8
        )
        // A file merely named like a package is not a package.
        try "x".write(to: directory.appendingPathComponent("File.finalier"), atomically: true, encoding: .utf8)
        try FinalierTestSupport.publishProject(
            at: directory.appendingPathComponent("Native.finalier", isDirectory: true)
        )

        let listed = store.projectFiles().map { $0.url.lastPathComponent }

        #expect(listed == ["Native.finalier"])
        #expect(store.isManagedProjectURL(directory.appendingPathComponent("Native.finalier")))
        #expect(!store.isManagedProjectURL(legacyFolder.appendingPathComponent("OldNative.fcpxml")))
        #expect(store.projectFiles().first.map { $0.modifiedAt > .distantPast } == true)
    }

    @Test func deleteProjectRemovesThePackageWorkingSetAndKeepsExports() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let project = directory.appendingPathComponent("Native.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: project)
        let export = directory.appendingPathComponent("Native.srt")
        try Data("separate subtitles".utf8).write(to: export)
        let working = FinalierProjectPaths.workingDirectory(for: project)
        #expect(FileManager.default.fileExists(atPath: working.path))

        #expect(try store.deleteProject(at: project))

        #expect(!FileManager.default.fileExists(atPath: project.path))
        #expect(!FileManager.default.fileExists(atPath: working.path))
        #expect(store.projectFiles().isEmpty)
        #expect(try Data(contentsOf: export) == Data("separate subtitles".utf8))
        // Anything that is not a managed package is refused.
        #expect(try store.deleteProject(at: export) == false)
    }

    @Test func deleteProjectRestoresThePackageWhenStagingFailsAndAllowsRetry() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { fixture.cleanup() }
        let fileManager = ProjectDeletionTransactionFileManager()
        fileManager.failNextMoveFrom = fixture.project.path
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)
        let before = try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) }

        #expect(throws: CocoaError.self) { try store.deleteProject(at: fixture.project) }

        #expect(try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) } == before)
        #expect(store.projectFiles().map(\.url) == [FinalierProjectPaths.canonicalPackageURL(fixture.project)])
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)

        #expect(try store.deleteProject(at: fixture.project))
        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)
    }

    @Test func committedDeletionCleanupFailureStaysHiddenAndRetriesCleanup() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { fixture.cleanup() }
        let fileManager = ProjectDeletionTransactionFileManager()
        fileManager.failQuarantinedPackageRemoval = true
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)

        #expect(try store.deleteProject(at: fixture.project))

        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(store.projectFiles().isEmpty)
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try fileManager.contentsOfDirectory(at: fixture.directory, includingPropertiesForKeys: nil)
            .contains { $0.lastPathComponent.hasPrefix(".taption-project-delete-") })

        fileManager.failQuarantinedPackageRemoval = false
        #expect(store.projectFiles().isEmpty)
        #expect(try fileManager.contentsOfDirectory(at: fixture.directory, includingPropertiesForKeys: nil)
            .allSatisfy { !$0.lastPathComponent.hasPrefix(".taption-project-delete-") })
    }

    @Test func indeterminateCommitMarkerPreservesTheStagedPackage() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { fixture.cleanup() }
        let quarantine = fixture.directory.appendingPathComponent(
            ".taption-project-delete-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let intent: [String: Any] = [
            "schema": 2,
            "projectFilename": fixture.project.lastPathComponent
        ]
        try JSONSerialization.data(withJSONObject: intent, options: [.sortedKeys])
            .write(to: quarantine.appendingPathComponent("deletion.json"))
        let invalidMarker = Data("{ definitely not a commit marker }".utf8)
        try invalidMarker.write(to: quarantine.appendingPathComponent("committed.json"))
        try FileManager.default.moveItem(
            at: fixture.project, to: quarantine.appendingPathComponent(fixture.project.lastPathComponent)
        )
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory)

        #expect(store.projectFiles().isEmpty)
        #expect(try !store.isProjectMissing(at: fixture.project))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent(fixture.project.lastPathComponent)
            .appendingPathComponent("package.json")) == Data("package.json".utf8))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent("committed.json")) == invalidMarker)
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
    }

    @Test func foreignDeletionJournalCannotEscapeProjectDirectory() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-foreign-delete-\(UUID().uuidString)", isDirectory: true)
        let directory = root.appendingPathComponent("project", isDirectory: true)
        let outside = root.appendingPathComponent("outside", isDirectory: true)
        let outsidePayload = outside.appendingPathComponent("sentinel.txt")
        let quarantine = directory.appendingPathComponent(
            ".taption-project-delete-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let sentinel = Data("outside data must survive".utf8)
        try sentinel.write(to: outsidePayload)
        try FileManager.default.createSymbolicLink(
            at: directory.appendingPathComponent("Escape.finalier"), withDestinationURL: outside
        )
        let journal: [String: Any] = ["schema": 2, "projectFilename": "../outside/Escape.finalier"]
        try JSONSerialization.data(withJSONObject: journal, options: [.sortedKeys])
            .write(to: quarantine.appendingPathComponent("deletion.json"))
        let quarantinedPayload = Data("foreign quarantine payload".utf8)
        try quarantinedPayload.write(to: quarantine.appendingPathComponent("Escape.finalier"))
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)

        #expect(store.projectFiles().isEmpty)
        #expect(try Data(contentsOf: outsidePayload) == sentinel)
        #expect(try Data(contentsOf: quarantine.appendingPathComponent("Escape.finalier")) == quarantinedPayload)
        #expect(FileManager.default.fileExists(atPath: quarantine.appendingPathComponent("deletion.json").path))
    }

    @Test(arguments: [true, false], [true, false])
    func unattributedNonemptyDeletionQuarantinePreventsRecentPruning(
        journalPresent: Bool,
        malformedName: Bool
    ) throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { fixture.cleanup() }
        let otherProject = fixture.directory.appendingPathComponent("Other.finalier", isDirectory: true)
        try FileManager.default.createDirectory(at: otherProject, withIntermediateDirectories: true)
        try Data("other project".utf8).write(to: otherProject.appendingPathComponent("package.json"))

        let suiteName = "LocalAISSProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recents = RecentProjectStore(defaults: defaults)
        let entry = try #require(recents.recordProject(url: fixture.project).first)
        let matchingIDs = recents.matchingManagedProjectEntryIDs(for: entry)

        let quarantineSuffix = malformedName ? "interrupted-name" : UUID().uuidString
        let quarantine = fixture.directory.appendingPathComponent(
            ".taption-project-delete-\(quarantineSuffix)", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        if journalPresent {
            try Data("corrupt deletion intent".utf8)
                .write(to: quarantine.appendingPathComponent("deletion.json"))
        }
        try FileManager.default.moveItem(
            at: fixture.project, to: quarantine.appendingPathComponent(fixture.project.lastPathComponent)
        )
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory)

        #expect(store.projectFiles().map(\.url) == [FinalierProjectPaths.canonicalPackageURL(otherProject)])
        let isMissing = try store.isProjectMissing(at: fixture.project)
        if isMissing {
            _ = recents.removeDeletedProject(entry, matchingIDs: matchingIDs)
        }

        #expect(!isMissing)
        #expect(recents.load().contains(entry))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent(fixture.project.lastPathComponent)
            .appendingPathComponent("package.json")) == Data("package.json".utf8))
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
    }

    @Test func interruptedRollbackRestoresThePackageBeforeListingAndAllowsRetry() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { fixture.cleanup() }
        let fileManager = ProjectDeletionTransactionFileManager()
        // Fail the commit marker write path: stage succeeds, then the first
        // rollback attempt fails and must be retried by the next listing.
        fileManager.failNativeRollback = true
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)
        // Plant an uncommitted deletion exactly as a kill leaves it behind.
        let quarantine = fixture.directory.appendingPathComponent(
            ".taption-project-delete-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let intent: [String: Any] = ["schema": 2, "projectFilename": fixture.project.lastPathComponent]
        try JSONSerialization.data(withJSONObject: intent, options: [.sortedKeys])
            .write(to: quarantine.appendingPathComponent("deletion.json"))
        let before = try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) }
        try FileManager.default.moveItem(
            at: fixture.project, to: quarantine.appendingPathComponent(fixture.project.lastPathComponent)
        )

        #expect(store.projectFiles().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(try !store.isProjectMissing(at: fixture.project))

        fileManager.failNativeRollback = false
        #expect(store.projectFiles().map(\.url) == [FinalierProjectPaths.canonicalPackageURL(fixture.project)])
        #expect(try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) } == before)
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)

        #expect(try store.deleteProject(at: fixture.project))
        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
    }
}

private struct LocalProjectDeletionFixture {
    let root: URL
    let directory: URL
    let project: URL
    let exportSRT: URL
    let exportMOV: URL
    let exportSRTBytes = Data("separate subtitles".utf8)
    let exportMOVBytes = Data("separate video".utf8)

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-delete-\(UUID().uuidString)", isDirectory: true)
        directory = root.appendingPathComponent("project", isDirectory: true)
        project = directory.appendingPathComponent("Native.finalier", isDirectory: true)
        exportSRT = directory.appendingPathComponent("Native.srt")
        exportMOV = directory.appendingPathComponent("Native.mov")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        for name in ["package.json", "notes.json"] {
            try Data(name.utf8).write(to: project.appendingPathComponent(name))
        }
        try exportSRTBytes.write(to: exportSRT)
        try exportMOVBytes.write(to: exportMOV)
    }

    var preservedFiles: [String: URL] {
        Dictionary(uniqueKeysWithValues: (try? FileManager.default.contentsOfDirectory(
            at: project, includingPropertiesForKeys: nil).map { ($0.path, $0) }) ?? [])
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: root)
    }
}

private final class ProjectDeletionTransactionFileManager: FileManager, @unchecked Sendable {
    var failNextMoveFrom: String?
    var failNativeRollback = false
    var failQuarantinedPackageRemoval = false

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if let path = failNextMoveFrom, srcURL.standardizedFileURL.path == path {
            failNextMoveFrom = nil
            throw CocoaError(.fileWriteNoPermission)
        }
        if failNativeRollback,
           srcURL.pathExtension.lowercased() == "finalier",
           srcURL.deletingLastPathComponent().lastPathComponent.hasPrefix(".taption-project-delete-"),
           !dstURL.deletingLastPathComponent().lastPathComponent.hasPrefix(".taption-project-delete-") {
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }

    override func removeItem(at URL: URL) throws {
        if failQuarantinedPackageRemoval,
           URL.pathExtension.lowercased() == "finalier",
           URL.deletingLastPathComponent().lastPathComponent.hasPrefix(".taption-project-delete-") {
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.removeItem(at: URL)
    }
}
