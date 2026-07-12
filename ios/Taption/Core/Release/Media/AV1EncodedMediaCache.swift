import CryptoKit
import Foundation

/// Managed, bounded AV1 -> HEVC compatibility cache.
///
/// The cache keeps a successful encode in Library/Caches and validates the
/// source's size, modification time, and duration before reuse. It is derived
/// data: Clear Cache may remove it at any time and a miss simply retranscodes.
nonisolated enum AV1EncodedMediaCache {
    static let schemaVersion = 1
    static let defaultMaximumEntryCount = 3
    static let defaultMaximumByteCount: Int64 = 4 * 1_024 * 1_024 * 1_024

    enum MissReason: String, Equatable, Sendable {
        case missingSourceMetadata = "missing_source_metadata"
        case missingEntry = "missing_entry"
        case unreadableMetadata = "unreadable_metadata"
        case staleSource = "stale_source"
        case missingOutput = "missing_output"
        case emptyOutput = "empty_output"
    }

    enum LookupResult: Equatable, Sendable {
        case hit(URL)
        case miss(MissReason)
    }

    struct SourceSignature: Codable, Equatable, Sendable {
        let fileSize: Int64
        let modificationTimeMicros: Int64
        let durationMicros: Int64
    }

    private struct Metadata: Codable, Equatable, Sendable {
        let schemaVersion: Int
        let sourceSignature: SourceSignature
        let outputFilename: String
        let createdAtMicros: Int64
        var lastAccessedAtMicros: Int64
    }

    private struct EvictionCandidate {
        let directoryURL: URL
        let lastAccessedAtMicros: Int64
        let usage: TaptionTemporaryWorkspaceUsage
    }

    static func lookup(
        sourceURL: URL,
        sourceDuration: TimeInterval,
        now: Date = Date(),
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> LookupResult {
        guard let signature = sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else {
            return .miss(.missingSourceMetadata)
        }
        let entryDirectory = entryDirectory(
            for: sourceURL,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let metadataURL = entryDirectory.appendingPathComponent("metadata.json")
        guard fileManager.fileExists(atPath: metadataURL.path) else {
            return .miss(.missingEntry)
        }
        guard let data = try? Data(contentsOf: metadataURL),
              var metadata = try? JSONDecoder().decode(Metadata.self, from: data),
              metadata.schemaVersion == schemaVersion else {
            return .miss(.unreadableMetadata)
        }
        guard metadata.sourceSignature == signature else {
            try? fileManager.removeItem(at: entryDirectory)
            return .miss(.staleSource)
        }
        let outputURL = entryDirectory.appendingPathComponent(metadata.outputFilename)
        guard fileManager.fileExists(atPath: outputURL.path) else {
            try? fileManager.removeItem(at: entryDirectory)
            return .miss(.missingOutput)
        }
        let outputSize = (try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard outputSize > 0 else {
            try? fileManager.removeItem(at: entryDirectory)
            return .miss(.emptyOutput)
        }
        metadata.lastAccessedAtMicros = timestampMicros(now)
        try? write(metadata, to: metadataURL)
        return .hit(outputURL)
    }

    @discardableResult
    static func store(
        transcodedURL: URL,
        sourceURL: URL,
        sourceDuration: TimeInterval,
        now: Date = Date(),
        maximumEntryCount: Int = defaultMaximumEntryCount,
        maximumByteCount: Int64 = defaultMaximumByteCount,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) throws -> URL {
        guard let signature = sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else {
            throw CocoaError(.fileReadUnknown)
        }
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let entryDirectory = entryDirectory(
            for: sourceURL,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: entryDirectory.path) {
            try fileManager.removeItem(at: entryDirectory)
        }
        try fileManager.createDirectory(at: entryDirectory, withIntermediateDirectories: true)

        let fileExtension = transcodedURL.pathExtension.isEmpty ? "mp4" : transcodedURL.pathExtension
        let outputFilename = sourceURL.deletingPathExtension().lastPathComponent + "_enc." + fileExtension
        let outputURL = entryDirectory.appendingPathComponent(outputFilename)
        let stagingURL = entryDirectory.appendingPathComponent(".staging-\(UUID().uuidString).\(fileExtension)")
        do {
            try fileManager.copyItem(at: transcodedURL, to: stagingURL)
            try fileManager.moveItem(at: stagingURL, to: outputURL)
            let timestamp = timestampMicros(now)
            try write(
                Metadata(
                    schemaVersion: schemaVersion,
                    sourceSignature: signature,
                    outputFilename: outputFilename,
                    createdAtMicros: timestamp,
                    lastAccessedAtMicros: timestamp
                ),
                to: entryDirectory.appendingPathComponent("metadata.json")
            )
            trim(
                preserving: entryDirectory,
                maximumEntryCount: maximumEntryCount,
                maximumByteCount: maximumByteCount,
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            return outputURL
        } catch {
            try? fileManager.removeItem(at: entryDirectory)
            throw error
        }
    }

    static func sourceSignature(
        sourceURL: URL,
        sourceDuration: TimeInterval,
        fileManager: FileManager = .default
    ) -> SourceSignature? {
        guard sourceURL.isFileURL,
              sourceDuration.isFinite,
              sourceDuration > 0,
              let attributes = try? fileManager.attributesOfItem(atPath: sourceURL.path),
              (attributes[.type] as? FileAttributeType) == .typeRegular,
              let fileSize = (attributes[.size] as? NSNumber)?.int64Value,
              fileSize > 0,
              let modificationDate = attributes[.modificationDate] as? Date else {
            return nil
        }
        return SourceSignature(
            fileSize: fileSize,
            modificationTimeMicros: timestampMicros(modificationDate),
            durationMicros: Int64((sourceDuration * 1_000_000).rounded())
        )
    }

    private static func entryDirectory(
        for sourceURL: URL,
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) -> URL {
        let path = sourceURL.standardizedFileURL.path
        let digest = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        return TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).appendingPathComponent(String(digest.prefix(24)), isDirectory: true)
    }

    private static func trim(
        preserving preservedDirectory: URL,
        maximumEntryCount: Int,
        maximumByteCount: Int64,
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) {
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        guard let directories = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        var candidates: [EvictionCandidate] = directories.compactMap { directory in
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let data = try? Data(contentsOf: directory.appendingPathComponent("metadata.json")),
                  let metadata = try? JSONDecoder().decode(Metadata.self, from: data) else {
                return nil
            }
            return EvictionCandidate(
                directoryURL: directory,
                lastAccessedAtMicros: metadata.lastAccessedAtMicros,
                usage: directoryUsage(directory, fileManager: fileManager)
            )
        }
        candidates.sort { $0.lastAccessedAtMicros < $1.lastAccessedAtMicros }
        var totalBytes = candidates.reduce(Int64(0)) { $0 + $1.usage.byteCount }
        var totalEntries = candidates.count
        for candidate in candidates where candidate.directoryURL != preservedDirectory {
            guard totalEntries > max(1, maximumEntryCount)
                    || totalBytes > max(1, maximumByteCount) else { break }
            guard (try? fileManager.removeItem(at: candidate.directoryURL)) != nil else { continue }
            totalEntries -= 1
            totalBytes -= candidate.usage.byteCount
        }
    }

    private static func directoryUsage(
        _ directory: URL,
        fileManager: FileManager
    ) -> TaptionTemporaryWorkspaceUsage {
        let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        var bytes: Int64 = 0
        var files = 0
        while let url = enumerator?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            bytes += Int64(values.fileSize ?? 0)
            files += 1
        }
        return TaptionTemporaryWorkspaceUsage(byteCount: bytes, fileCount: files)
    }

    private static func write(_ metadata: Metadata, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(metadata).write(to: url, options: .atomic)
    }

    private static func timestampMicros(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
    }
}
