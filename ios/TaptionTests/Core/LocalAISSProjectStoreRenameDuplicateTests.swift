import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// Rename / duplicate / memo of managed `.finalier` packages. Identity is the
/// package's `projectID`, so rename is one directory rename and duplicate mints
/// a new identity with the head generation only.
struct LocalAISSProjectStoreRenameDuplicateTests {
    private final class FailingMoveManager: FileManager, @unchecked Sendable {
        var hasFailed = false
        override func moveItem(at source: URL, to destination: URL) throws {
            if !hasFailed {
                hasFailed = true
                throw CocoaError(.fileWriteNoPermission)
            }
            try super.moveItem(at: source, to: destination)
        }
    }

    private func projectID(_ url: URL) throws -> UUID {
        try FinalierPackage(url: url).readManifest().projectID
    }

    @Test func renameKeepsIdentityGenerationsAndWorkingSet() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("My Project.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original, text: "Keep me")
        let identity = try projectID(original)
        let workingBefore = FinalierProjectPaths.workingDirectory(for: original)
        try Data("vad".utf8).write(to: workingBefore.appendingPathComponent("waveform-vad.tpwvad"))

        let newURL = try #require(try store.renameProject(at: original, to: "Renamed Project"))

        #expect(newURL.lastPathComponent == "Renamed Project.finalier")
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(try projectID(newURL) == identity)
        // The app-private working set followed the rename (checked before any
        // open, because open rebuilds the working set from the generation).
        let workingAfter = FinalierProjectPaths.workingDirectory(for: newURL)
        #expect(workingAfter != workingBefore)
        #expect(try Data(contentsOf: workingAfter.appendingPathComponent("waveform-vad.tpwvad"))
            == Data("vad".utf8))
        let reopened = try FinalierProjectStore.open(url: newURL)
        #expect(reopened.generation.sequence == 1)
        #expect(reopened.decoded.subtitles.records.map(\.text) == ["Keep me"])
        FinalierProjectPaths.removeState(for: newURL)
    }

    /// Holds the project's lock on another thread (as an in-flight publish
    /// does), runs `operation` on a third thread and reports whether it had
    /// finished while the lock was still held.
    private func finishedWhileProjectLockWasHeld(
        projectID: UUID,
        _ operation: @escaping @Sendable () -> Void
    ) -> Bool {
        let lockHeld = DispatchSemaphore(value: 0)
        let releaseLock = DispatchSemaphore(value: 0)
        let operationDone = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            FinalierProjectRegistry.shared.serialize(projectID) {
                lockHeld.signal()
                releaseLock.wait()
            }
        }
        lockHeld.wait()
        Thread.detachNewThread {
            operation()
            operationDone.signal()
        }
        let finishedEarly = operationDone.wait(timeout: .now() + 0.4) == .success
        releaseLock.signal()
        if !finishedEarly { operationDone.wait() }
        return finishedEarly
    }

    @Test(.tags(.timingSensitive))
    func renameWaitsForTheProjectLock() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let original = directory.appendingPathComponent("Locked Rename.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)
        let identity = try projectID(original)
        let renamed = directory.appendingPathComponent("Renamed While Locked.finalier", isDirectory: true)

        let finishedEarly = finishedWhileProjectLockWasHeld(projectID: identity) {
            _ = try? LocalAISSProjectStore(projectDirectoryURL: directory)
                .renameProject(at: original, to: "Renamed While Locked")
        }

        #expect(!finishedEarly)
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(try projectID(renamed) == identity)
        FinalierProjectPaths.removeState(for: renamed)
    }

    @Test(.tags(.timingSensitive))
    func deleteWaitsForTheProjectLock() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let original = directory.appendingPathComponent("Locked Delete.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)
        let identity = try projectID(original)

        let finishedEarly = finishedWhileProjectLockWasHeld(projectID: identity) {
            _ = try? LocalAISSProjectStore(projectDirectoryURL: directory).deleteProject(at: original)
        }

        #expect(!finishedEarly)
        #expect(!FileManager.default.fileExists(atPath: original.path))
    }

    @Test func aFailedRenameLeavesTheOriginalPackageUntouched() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let manager = FailingMoveManager()
        let store = LocalAISSProjectStore(projectDirectoryURL: directory, fileManager: manager)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)

        #expect(throws: (any Error).self) { try store.renameProject(at: original, to: "Renamed") }

        #expect(manager.hasFailed)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["Original.finalier"])
        #expect(try FinalierProjectStore.open(url: original).generation.sequence == 1)
    }

    @Test func renameToSameNameIsANoOp() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Stable.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)

        let result = try store.renameProject(at: original, to: "Stable")

        #expect(result?.standardizedFileURL == original.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test func renameAvoidsCollidingWithAnExistingProject() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let taken = directory.appendingPathComponent("Taken.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: taken, text: "taken")
        let original = directory.appendingPathComponent("Source.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original, text: "source")

        let newURL = try #require(try store.renameProject(at: original, to: "Taken"))

        #expect(newURL.lastPathComponent != "Taken.finalier")
        #expect(try FinalierProjectStore.open(url: taken).decoded.subtitles.records.map(\.text) == ["taken"])
        #expect(try FinalierProjectStore.open(url: newURL).decoded.subtitles.records.map(\.text) == ["source"])
        #expect(newURL.deletingLastPathComponent() == directory)
    }

    @Test func duplicateMintsAnIndependentIdentityWithTheHeadGenerationOnly() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original, text: "v1")
        try FinalierTestSupport.publishProject(at: original, text: "v2")

        let copyURL = try #require(try store.duplicateProject(at: original))

        #expect(copyURL.lastPathComponent == "Original copy.finalier")
        #expect(try projectID(copyURL) != projectID(original))
        let copy = try FinalierProjectStore.open(url: copyURL)
        #expect(copy.generation.sequence == 1)
        #expect(copy.decoded.subtitles.records.map(\.text) == ["v2"])
        let source = try FinalierProjectStore.open(url: original)
        #expect(source.generation.sequence == 2)
        #expect(source.decoded.subtitles.records.map(\.text) == ["v2"])
        FinalierProjectPaths.removeState(for: copyURL)
    }

    @Test func duplicatingTwiceProducesDistinctSuffixedCopies() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Clip.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)

        let first = try #require(try store.duplicateProject(at: original))
        let second = try #require(try store.duplicateProject(at: original))

        #expect(first.lastPathComponent == "Clip copy.finalier")
        #expect(second.lastPathComponent != first.lastPathComponent)
        #expect(try Set([projectID(original), projectID(first), projectID(second)]).count == 3)
        FinalierProjectPaths.removeState(for: first)
        FinalierProjectPaths.removeState(for: second)
    }

    @Test func editRenamesProjectAndPersistsNormalizedMemoAsOneGeneration() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)

        let edited = try #require(try store.editProject(
            at: original, title: "Edited", memo: "  First line\r\nSecond line  "
        ))

        #expect(edited.lastPathComponent == "Edited.finalier")
        #expect(store.projectBrowserMemo(for: edited) == "First line\nSecond line")
        #expect(store.projectBrowserMemo(for: original) == nil)
        #expect(try FinalierProjectStore.open(url: edited).generation.sequence == 2)
    }

    /// RV-A A8: when the memo publish fails after the rename, the package AND
    /// its working set roll back to the original location.
    @Test func aFailedMemoUpdateRollsBackTheWorkingSetWithThePackage() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)
        let working = FinalierProjectPaths.workingDirectory(for: original)
        try Data("vad".utf8).write(to: working.appendingPathComponent("waveform-vad.tpwvad"))
        // A read-only `.staging/` makes the memo generation fail after the rename.
        let staging = original.appendingPathComponent(".staging", isDirectory: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: staging.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path) }

        #expect(throws: (any Error).self) {
            try store.editProject(at: original, title: "Renamed", memo: "memo")
        }
        #expect(FileManager.default.fileExists(atPath: original.path))
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("Renamed.finalier").path))
        #expect(try Data(contentsOf: working.appendingPathComponent("waveform-vad.tpwvad")) == Data("vad".utf8))
        let renamedWorking = FinalierProjectPaths.workingDirectory(
            forProjectID: try projectID(original),
            packageURL: directory.appendingPathComponent("Renamed.finalier", isDirectory: true)
        )
        #expect(!FileManager.default.fileExists(atPath: renamedWorking.path))
    }

    @Test func duplicateCarriesProjectBrowserMemo() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(at: original)
        _ = try store.editProject(at: original, title: "Original", memo: "Keep this memo")

        let duplicate = try #require(try store.duplicateProject(at: original))

        #expect(store.projectBrowserMemo(for: duplicate) == "Keep this memo")
        FinalierProjectPaths.removeState(for: duplicate)
    }

    @Test func legacyDocumentsAreNeverRenamedOrDuplicated() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let legacy = directory.appendingPathComponent("Old.fcpxml")
        try Data("<fcpxml/>".utf8).write(to: legacy)

        #expect(try store.renameProject(at: legacy, to: "New") == nil)
        #expect(try store.duplicateProject(at: legacy) == nil)
        #expect(try String(contentsOf: legacy, encoding: .utf8) == "<fcpxml/>")
    }
}
