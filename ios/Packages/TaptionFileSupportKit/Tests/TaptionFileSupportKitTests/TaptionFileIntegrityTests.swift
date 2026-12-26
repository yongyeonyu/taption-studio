import Foundation
import XCTest
import TaptionFileSupportKit

final class TaptionFileIntegrityTests: XCTestCase {
    private func fixture() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    func testChangeStampAndMemoRejectRestoredTimestampRewrite() throws {
        let url = try fixture().appendingPathComponent("source")
        let time = Date(timeIntervalSince1970: 1_600_000_000.125)
        try Data("abc".utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
        let stamp = try TaptionFileChangeStamp.read(at: url)
        var memo = TaptionFileProofMemo()
        let first = try memo.proof(at: url)
        XCTAssertEqual(try memo.proof(at: url), first)
        XCTAssertEqual(memo.hitCount, 1)
        let handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Data("xyz".utf8))
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
        let changed = try TaptionFileChangeStamp.read(at: url)
        XCTAssertEqual(stamp.inode, changed.inode)
        XCTAssertEqual(stamp.byteCount, changed.byteCount)
        XCTAssertEqual(stamp.modifiedSeconds, changed.modifiedSeconds)
        XCTAssertEqual(stamp.modifiedNanoseconds, changed.modifiedNanoseconds)
        XCTAssertNotEqual(stamp, changed)
        XCTAssertNotEqual(try memo.proof(at: url), first)
        XCTAssertEqual(memo.hitCount, 1)
        try FileManager.default.removeItem(at: url)
        XCTAssertThrowsError(try memo.proof(at: url))
    }

    func testStreamingProofMatchesKnownSHAAndPersistedKeys() throws {
        let url = try fixture().appendingPathComponent("source")
        try Data("abc".utf8).write(to: url)
        let proof = try TaptionFileIntegrity.proof(at: url, chunkSize: 1)
        XCTAssertEqual(proof.byteCount, 3)
        XCTAssertEqual(proof.sha256, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let encoded = try JSONEncoder().encode(proof)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["byteCount", "sha256"])
        XCTAssertEqual(try JSONDecoder().decode(TaptionFileProof.self, from: encoded), proof)
        XCTAssertThrowsError(try TaptionFileIntegrity.proof(at: url, chunkSize: 0))
    }

    func testStreamingProofRejectsMutationAndCancellation() throws {
        let url = try fixture().appendingPathComponent("source")
        try Data(repeating: 1, count: 200_000).write(to: url)
        var calls = 0
        XCTAssertThrowsError(try TaptionFileIntegrity.proof(at: url, chunkSize: 1024) {
            calls += 1
            if calls == 3 {
                let handle = try FileHandle(forWritingTo: url)
                try handle.write(contentsOf: Data([2]))
                try handle.close()
            }
        }) { XCTAssertEqual($0 as? TaptionFileIntegrityError, .sourceChanged) }
        XCTAssertThrowsError(try TaptionFileIntegrity.proof(at: url) { throw CancellationError() }) {
            XCTAssertTrue($0 is CancellationError)
        }
    }

    func testStampRejectsDirectoryAndMissingFile() throws {
        let root = try fixture()
        XCTAssertThrowsError(try TaptionFileChangeStamp.read(at: root))
        XCTAssertThrowsError(try TaptionFileChangeStamp.read(at: root.appendingPathComponent("missing")))
    }

    func testGrowingFileStopsAtTheFirstReadBeyondItsInitialSize() throws {
        let url = try fixture().appendingPathComponent("source")
        try Data([1]).write(to: url)
        var calls = 0
        XCTAssertThrowsError(try TaptionFileIntegrity.proof(at: url, chunkSize: 16) {
            calls += 1
            if calls == 2 {
                let handle = try FileHandle(forWritingTo: url)
                try handle.seekToEnd()
                try handle.write(contentsOf: Data([2, 3]))
                try handle.close()
            }
        }) { XCTAssertEqual($0 as? TaptionFileIntegrityError, .sourceChanged) }
        XCTAssertEqual(calls, 2)
    }

    func testBoundedReadChecksActualBytesAndJSONContract() throws {
        let url = try fixture().appendingPathComponent("record.json")
        let bytes = Data("{\"value\":1}".utf8)
        try bytes.write(to: url)
        XCTAssertEqual(try TaptionBoundedFileReader.read(at: url, maximumBytes: bytes.count), bytes)
        XCTAssertThrowsError(try TaptionBoundedFileReader.read(at: url, maximumBytes: bytes.count - 1)) {
            XCTAssertEqual($0 as? TaptionBoundedFileReader.ReadError, .exceedsLimit)
        }
        XCTAssertThrowsError(try TaptionBoundedFileReader.read(at: url, maximumBytes: -1))
        XCTAssertEqual(try TaptionJSONFileStore.read([String: Int].self, from: url, maximumBytes: 100), ["value": 1])
        try Data().write(to: url)
        XCTAssertEqual(try TaptionBoundedFileReader.read(at: url, maximumBytes: 0), Data())
    }

    func testContainedPathRejectsInvalidComponentsAndSymlinkAncestors() throws {
        let root = try fixture()
        let child = try TaptionContainedPath.resolve("child/assets/manifest.json", in: root)
        XCTAssertTrue(child.path.hasSuffix("/child/assets/manifest.json"))
        for relative in ["", "/absolute", "../escape", "child//file", "a/./b", "a\\b", "a%2fb", "a:b", "a\0b"] {
            XCTAssertThrowsError(try TaptionContainedPath.resolve(relative, in: root), relative)
        }
        for literal in ["100%.mov", "a:b.mov", "a\\b.mov", "%2e%2e.mov"] {
            let url = try TaptionContainedPath.resolve(literal, in: root, syntax: .fileSystem)
            XCTAssertEqual(url.lastPathComponent, literal)
        }
        XCTAssertThrowsError(try TaptionContainedPath.resolve("../escape", in: root, syntax: .fileSystem))
        XCTAssertThrowsError(try TaptionContainedPath.resolve("a\0b", in: root, syntax: .fileSystem))
        let outside = try fixture()
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: outside)
        XCTAssertThrowsError(try TaptionContainedPath.resolve("link/missing/file", in: root))
        XCTAssertThrowsError(try TaptionContainedPath.resolve("link/missing/file", in: root, syntax: .fileSystem))
    }

    func testCheckpointDigestPreservesLegacyStreamAndDetectsChanges() {
        let project: [String: TaptionFileProof] = ["b": .init(byteCount: 2, sha256: "b2"), "a": .init(byteCount: 1, sha256: "a1")]
        let subtitle = TaptionFileProof(byteCount: 3, sha256: "s3")
        let actual = TaptionCheckpointDigest.collection(project: project, subtitle: subtitle, movie: nil)
        // Independently calculated from the legacy NUL-separated byte stream.
        XCTAssertEqual(actual, "9b6bb0e3444a80e4a85f5bc77aba274146cd08a1df5825e1db7bb9ccf520fc25")
        XCTAssertNotEqual(actual, TaptionCheckpointDigest.collection(project: project, subtitle: nil, movie: subtitle))
        XCTAssertNotEqual(actual, TaptionCheckpointDigest.collection(project: ["a": .init(byteCount: 9, sha256: "a1")], subtitle: subtitle, movie: nil))
        XCTAssertEqual(TaptionCheckpointDigest.collection(project: [:], subtitle: nil, movie: nil), "pending")
    }
}
