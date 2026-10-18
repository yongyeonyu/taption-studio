import Foundation
import TaptionFinalierPackageIO
import TaptionProjectFormatKit
import Testing
@testable import Taption

/// Queue checkpoint copies are one-generation snapshots written by the package
/// I/O target: the proven generation, byte-identical, with only its blobs and
/// managed media; never a directory copy of the whole source package.
struct BatchCaptionQueueGenerationSnapshotTests {
    /// A production file system whose first blob/file copy runs `onFirstCopy`
    /// (used to land a new generation in the source while a snapshot is in flight).
    final class HookedFileSystem: FinalierPackageFileSystem, @unchecked Sendable {
        private let base = FinalierLocalFileSystem()
        private let lock = NSLock()
        private var fired = false
        let onFirstCopy: @Sendable () -> Void
        init(onFirstCopy: @escaping @Sendable () -> Void) { self.onFirstCopy = onFirstCopy }

        func itemExists(at url: URL) -> Bool { base.itemExists(at: url) }
        func attributes(at url: URL) throws -> FinalierFileAttributes { try base.attributes(at: url) }
        func availability(at url: URL) -> FinalierFileAvailability { base.availability(at: url) }
        func availableCapacity(at url: URL) -> Int64? { base.availableCapacity(at: url) }
        func createDirectory(at url: URL) throws { try base.createDirectory(at: url) }
        func contentsOfDirectory(at url: URL) throws -> [String] { try base.contentsOfDirectory(at: url) }
        func readFile(at url: URL) throws -> Data { try base.readFile(at: url) }
        func readBytes(at url: URL, offset: Int64, length: Int) throws -> Data {
            try base.readBytes(at: url, offset: offset, length: length)
        }
        func hashFile(at url: URL, isCancelled: @Sendable () -> Bool) throws -> (sha256: String, byteSize: Int64) {
            try base.hashFile(at: url, isCancelled: isCancelled)
        }
        func writeFile(_ data: Data, to url: URL) throws { try base.writeFile(data, to: url) }
        func copyFile(from source: URL, to destination: URL, isCancelled: @Sendable () -> Bool) throws {
            lock.lock()
            let first = !fired
            fired = true
            lock.unlock()
            if first { onFirstCopy() }
            try base.copyFile(from: source, to: destination, isCancelled: isCancelled)
        }
        func synchronize(at url: URL) throws { try base.synchronize(at: url) }
        func moveItem(at source: URL, to destination: URL) throws { try base.moveItem(at: source, to: destination) }
        func removeItem(at url: URL) throws { try base.removeItem(at: url) }
        func setModificationDate(_ date: Date, at url: URL) throws { try base.setModificationDate(date, at: url) }
        func markExcludedFromSync(at url: URL) throws { try base.markExcludedFromSync(at: url) }
        func isExcludedFromSync(at url: URL) -> Bool { base.isExcludedFromSync(at: url) }
    }

    private static func generationNames(_ package: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            atPath: package.appendingPathComponent(TaptionFinalierPackageLayout.generationsDirectoryName).path
        ).filter { TaptionFinalierPackageLayout.parseGenerationDirectoryName($0) != nil }.sorted()
    }

    private static func blobNames(_ package: URL) -> Set<String> {
        let root = package.appendingPathComponent("Blobs/sha256")
        guard let enumerator = FileManager.default.enumerator(atPath: root.path) else { return [] }
        var names = Set<String>()
        while let entry = enumerator.nextObject() as? String {
            let name = (entry as NSString).lastPathComponent
            if TaptionFinalierPackageLayout.isValidSHA256Hex(name) { names.insert(name) }
        }
        return names
    }

    @Test func copyNativeProjectSnapshotsOnlyTheProvenGenerationByteForByte() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let source = directory.appendingPathComponent("src/project.finalier", isDirectory: true)
        defer { FinalierProjectPaths.removeState(for: source) }
        let media = directory.appendingPathComponent("clip.mov")
        try Data(repeating: 0xAB, count: 4096).write(to: media)
        try FinalierTestSupport.publishProject(at: source, text: "one", mediaURL: media)
        try FinalierTestSupport.publishProject(at: source, text: "two", mediaURL: media)
        let head = try FinalierTestSupport.publishProject(at: source, text: "three", mediaURL: media)
        let sourceGenerations = try Self.generationNames(source)
        #expect(sourceGenerations.count == 3)

        let proofs = try BatchCaptionQueueProjectProofs.capture(at: source, fileManager: .default)
        #expect(BatchCaptionQueueProjectProofs.provenGenerationID(proofs) == head.generation.generationID)

        let target = directory.appendingPathComponent("checkpoint", isDirectory: true)
        try BatchCaptionCollectionStore.copyNativeProject(from: source, to: target, proofs: proofs)
        let snapshot = target.appendingPathComponent("project.finalier", isDirectory: true)

        // Exactly one generation: the head, under its original directory name.
        #expect(try Self.generationNames(snapshot) == [head.generation.directoryName])
        #expect(!FileManager.default.fileExists(atPath: snapshot.appendingPathComponent(".staging/x").path))
        let sourceHead = source.appendingPathComponent("Generations/\(head.generation.directoryName)")
        let copiedHead = snapshot.appendingPathComponent("Generations/\(head.generation.directoryName)")
        for name in TaptionFinalierCanonicalFile.allCases.map(\.fileName) + ["generation.json"] {
            #expect(try Data(contentsOf: sourceHead.appendingPathComponent(name))
                == Data(contentsOf: copiedHead.appendingPathComponent(name)), "\(name)")
        }
        // Only the head's blobs, and every one of them.
        let headBlobs = Set(head.generation.blobs.map(\.sha256))
        #expect(Self.blobNames(snapshot) == headBlobs)
        #expect(Self.blobNames(source).isSuperset(of: headBlobs))
        // Same identity, proofs validate, and the snapshot opens on its own.
        let sourceManifest = try TaptionFinalierPackageManifest.decode(
            Data(contentsOf: source.appendingPathComponent("package.json")))
        let copiedManifest = try TaptionFinalierPackageManifest.decode(
            Data(contentsOf: snapshot.appendingPathComponent("package.json")))
        #expect(sourceManifest.projectID == copiedManifest.projectID)
        #expect(BatchCaptionQueueProjectProofs.validates(proofs, in: target))
        let opened = try FinalierPackage(url: snapshot).open(verifyBlobHashes: true)
        #expect(opened.head.generation == head.generation)
        #expect(opened.conflictHeads.isEmpty && opened.quarantined.isEmpty)
        // Discriminating case: a flipped byte in the snapshot is caught by the proofs.
        let subtitles = copiedHead.appendingPathComponent("subtitles.json")
        var bytes = try Data(contentsOf: subtitles)
        bytes[bytes.count / 2] ^= 0x01
        try bytes.write(to: subtitles)
        #expect(!BatchCaptionQueueProjectProofs.validates(proofs, in: target))
    }

    @Test func publishDuringSnapshotLeavesTheSnapshotOnTheProvenGeneration() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let source = directory.appendingPathComponent("src/project.finalier", isDirectory: true)
        defer { FinalierProjectPaths.removeState(for: source) }
        try FinalierTestSupport.publishProject(at: source, text: "one")
        let proven = try FinalierTestSupport.publishProject(at: source, text: "two")
        let expectedBytes = try Data(contentsOf: source.appendingPathComponent(
            "Generations/\(proven.generation.directoryName)/generation.json"))

        let fileSystem = HookedFileSystem(onFirstCopy: {
            // Another writer lands a newer generation while the copy is running.
            _ = try? FinalierTestSupport.publishProject(at: source, text: "three")
        })
        let destination = directory.appendingPathComponent("snapshot/project.finalier", isDirectory: true)
        let result = try FinalierPackage(url: source, environment: FinalierPackageEnvironment(fileSystem: fileSystem))
            .writeGenerationSnapshot(to: destination, isCancelled: { false })

        #expect(result.generation == proven.generation)
        #expect(try Self.generationNames(source).count == 3)
        #expect(try Self.generationNames(destination) == [proven.generation.directoryName])
        #expect(try Data(contentsOf: destination.appendingPathComponent(
            "Generations/\(proven.generation.directoryName)/generation.json")) == expectedBytes)
        let opened = try FinalierPackage(url: destination).open(verifyBlobHashes: true)
        #expect(opened.head.generation == proven.generation && opened.quarantined.isEmpty)
        let sourceOpened = try FinalierPackage(url: source).open()
        #expect(sourceOpened.head.generation.sequence == 3)
    }

    @Test func snapshotOfAProofedGenerationIgnoresANewerSourceHead() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let source = directory.appendingPathComponent("src/project.finalier", isDirectory: true)
        defer { FinalierProjectPaths.removeState(for: source) }
        try FinalierTestSupport.publishProject(at: source, text: "one")
        let proofs = try BatchCaptionQueueProjectProofs.capture(at: source, fileManager: .default)
        let newer = try FinalierTestSupport.publishProject(at: source, text: "two")
        let target = directory.appendingPathComponent("checkpoint", isDirectory: true)
        try BatchCaptionCollectionStore.copyNativeProject(from: source, to: target, proofs: proofs)
        let names = try Self.generationNames(target.appendingPathComponent("project.finalier"))
        #expect(names.count == 1 && names != [newer.generation.directoryName])
        #expect(BatchCaptionQueueProjectProofs.validates(proofs, in: target))
        // An unknown generation is rejected instead of silently falling back to the head.
        var foreign = proofs
        let key = try #require(proofs.keys.first { $0.hasSuffix("/generation.json") })
        let unknown = TaptionFinalierPackageLayout.generationDirectoryName(sequence: 9, generationID: UUID())
        foreign["project.finalier/Generations/\(unknown)/generation.json"] = foreign.removeValue(forKey: key)
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try BatchCaptionCollectionStore.copyNativeProject(
                from: source, to: directory.appendingPathComponent("other"), proofs: foreign)
        }
    }
}
