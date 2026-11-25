import Darwin
import Foundation
import XCTest
@testable import TaptionFileSupportKit

/// CAP1126S01: iOS bumps only the ctime of files in a renamed folder a few ms
/// after a `.finalier` publish. A ctime-only move during hashing is re-read; a
/// content write or a ctime that keeps moving still fails.
final class TaptionFileProofChangeTimeTests: XCTestCase {
    private func fixture(_ bytes: Data) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("generation.json")
        try bytes.write(to: url)
        return url
    }

    /// Changes only the ctime, as an attribute update does.
    private func touchChangeTime(_ url: URL, _ value: Int) {
        var byte = UInt8(truncatingIfNeeded: value)
        _ = setxattr(url.path, "com.taption.test.protection", &byte, 1, 0, 0)
    }

    func testOneChangeTimeMoveDuringHashingIsReReadAndProven() throws {
        let bytes = Data(repeating: 7, count: 200_000)
        let url = try fixture(bytes)
        var calls = 0
        let proof = try TaptionFileIntegrity.proof(at: url, chunkSize: 1024) {
            calls += 1
            if calls == 3 { self.touchChangeTime(url, calls) }
        }
        XCTAssertEqual(proof, TaptionFileIntegrity.proof(of: bytes))
    }

    func testChangeTimeThatKeepsMovingFailsAfterBoundedRetries() throws {
        let url = try fixture(Data(repeating: 1, count: 50_000))
        var calls = 0
        XCTAssertThrowsError(try TaptionFileIntegrity.proof(
            at: url, chunkSize: 1024,
            checkCancellation: { calls += 1; if calls % 5 == 0 { self.touchChangeTime(url, calls) } },
            retryDelays: [0, 0]
        )) { XCTAssertEqual($0 as? TaptionFileIntegrityError, .sourceChanged) }
        // Three reads of ~50 chunks each: the first attempt plus two retries.
        XCTAssertGreaterThan(calls, 100)
        XCTAssertLessThan(calls, 200)
    }

    func testChangeTimeMovingBetweenTheFinalDescriptorAndPathReadsIsReRead() throws {
        let bytes = Data(repeating: 3, count: 10_000)
        let url = try fixture(bytes)
        var touched = false
        let proof = try TaptionFileIntegrity.proof(
            at: url, chunkSize: 1024, checkCancellation: {}, retryDelays: [0, 0],
            betweenFinalStamps: { if !touched { touched = true; self.touchChangeTime(url, 1) } }
        )
        XCTAssertTrue(touched)
        XCTAssertEqual(proof, TaptionFileIntegrity.proof(of: bytes))
    }
}
