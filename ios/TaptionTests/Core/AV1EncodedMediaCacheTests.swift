import Foundation
import Testing
@testable import Taption

struct AV1EncodedMediaCacheTests {
    @Test func storedEncodeIsReusedOnlyWhileSourceSignatureMatches() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("source.mp4")
        let encoded = root.appendingPathComponent("encoded.mp4")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: source)
        try Data(repeating: 2, count: 128).write(to: encoded)
        let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: source.path)

        let cachedURL = try AV1EncodedMediaCache.store(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 12.5,
            cachesDirectoryURL: caches
        )

        #expect(cachedURL.lastPathComponent == "source_enc.mp4")
        #expect(FileManager.default.fileExists(atPath: cachedURL.path))
        #expect(
            AV1EncodedMediaCache.lookup(
                sourceURL: source,
                sourceDuration: 12.5,
                cachesDirectoryURL: caches
            ) == .hit(cachedURL)
        )

        try Data(repeating: 3, count: 65).write(to: source)
        #expect(
            AV1EncodedMediaCache.lookup(
                sourceURL: source,
                sourceDuration: 12.5,
                cachesDirectoryURL: caches
            ) == .miss(.staleSource)
        )
        #expect(!FileManager.default.fileExists(atPath: cachedURL.path))
    }

    @Test func durationMismatchInvalidatesEncodeEvenWhenFileMetadataMatches() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = root.appendingPathComponent("duration-source.mkv")
        let encoded = root.appendingPathComponent("duration-output.mov")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(repeating: 4, count: 32).write(to: source)
        try Data(repeating: 5, count: 48).write(to: encoded)
        _ = try AV1EncodedMediaCache.store(
            transcodedURL: encoded,
            sourceURL: source,
            sourceDuration: 30,
            cachesDirectoryURL: caches
        )

        #expect(
            AV1EncodedMediaCache.lookup(
                sourceURL: source,
                sourceDuration: 31,
                cachesDirectoryURL: caches
            ) == .miss(.staleSource)
        )
    }

    @Test func leastRecentlyUsedEntryIsEvictedAtBound() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var sources: [URL] = []
        for index in 0..<3 {
            let source = root.appendingPathComponent("source-\(index).webm")
            let encoded = root.appendingPathComponent("encoded-\(index).mp4")
            try Data(repeating: UInt8(index + 1), count: 32).write(to: source)
            try Data(repeating: UInt8(index + 2), count: 64).write(to: encoded)
            _ = try AV1EncodedMediaCache.store(
                transcodedURL: encoded,
                sourceURL: source,
                sourceDuration: 20,
                now: Date(timeIntervalSince1970: TimeInterval(1_700_000_000 + index)),
                maximumEntryCount: 2,
                maximumByteCount: 10_000,
                cachesDirectoryURL: caches
            )
            sources.append(source)
        }

        #expect(
            AV1EncodedMediaCache.lookup(
                sourceURL: sources[0],
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) == .miss(.missingEntry)
        )
        for source in sources.dropFirst() {
            guard case .hit = AV1EncodedMediaCache.lookup(
                sourceURL: source,
                sourceDuration: 20,
                cachesDirectoryURL: caches
            ) else {
                Issue.record("Expected retained cache hit for \(source.lastPathComponent)")
                continue
            }
        }
    }
}
