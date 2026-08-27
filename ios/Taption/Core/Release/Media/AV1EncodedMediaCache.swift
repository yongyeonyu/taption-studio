import CryptoKit
import Foundation

/// Managed, bounded AV1 -> HEVC compatibility cache.
///
/// The cache keeps a successful encode in Library/Caches and validates the
/// source's size, modification time, and duration before reuse. It is derived
/// data: Clear Cache may remove it at any time and a miss simply retranscodes.
nonisolated enum AV1EncodedMediaCache {
    static let schemaVersion = 2
    private static let metadataFilename = "metadata.json.gz"
    private static let legacyMetadataFilename = "metadata.json"
    private static let maximumMetadataByteCount: Int64 = 1 * 1_024 * 1_024
    static let defaultMaximumEntryCount = 3
    static let defaultMaximumByteCount =
        TaptionManagedCacheBudgetPolicy.encodedMediaMaximumByteCount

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
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        return TaptionManagedCacheTransactionCoordinator.withEncodedMediaRoot(
            root: root
        ) {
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
            guard metadataExists(
                in: entryDirectory,
                fileManager: fileManager
            ) else {
                return .miss(.missingEntry)
            }
            guard var metadata = readMetadata(
                in: entryDirectory,
                fileManager: fileManager
            ),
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
            try? write(metadata, in: entryDirectory, fileManager: fileManager)
            return .hit(outputURL)
        }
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
        cachesDirectoryURL: URL? = nil,
        stagingCopy: ((URL, URL) throws -> Void)? = nil
    ) throws -> URL {
        guard let signature = sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else {
            throw CocoaError(.fileReadUnknown)
        }
        let generatedByteCount = (
            (try? fileManager.attributesOfItem(
                atPath: transcodedURL.path
            )[.size]) as? NSNumber
        )?.int64Value ?? 0
        guard generatedByteCount > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let fileExtension = transcodedURL.pathExtension.isEmpty ? "mp4" : transcodedURL.pathExtension
        let outputFilename = sourceURL.deletingPathExtension().lastPathComponent + "_enc." + fileExtension
        let timestamp = timestampMicros(now)
        let metadata = Metadata(
            schemaVersion: schemaVersion,
            sourceSignature: signature,
            outputFilename: outputFilename,
            createdAtMicros: timestamp,
            lastAccessedAtMicros: timestamp
        )
        let metadataData = try encoded(metadata)
        guard maximumEntryCount > 0,
              maximumByteCount > 0,
              generatedByteCount <= maximumByteCount,
              Int64(metadataData.count) <= maximumByteCount - generatedByteCount else {
            throw CocoaError(.fileWriteOutOfSpace)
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
        let stagingRoot = TaptionManagedCacheWorkspace
            .encodedMediaStagingDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        let stagingEntry = stagingRoot.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        let generation = TaptionManagedCacheTransactionCoordinator
            .beginEncodedMediaStore(root: root)
        TaptionManagedCacheTransactionCoordinator
            .beginEncodedMediaStaging(stagingEntry)
        defer {
            TaptionManagedCacheTransactionCoordinator
                .endEncodedMediaStaging(stagingEntry)
            try? fileManager.removeItem(at: stagingEntry)
        }
        do {
            try fileManager.createDirectory(
                at: stagingRoot,
                withIntermediateDirectories: true
            )
            try fileManager.createDirectory(
                at: stagingEntry,
                withIntermediateDirectories: true
            )
            let outputURL = entryDirectory.appendingPathComponent(outputFilename)
            let stagingURL = stagingEntry.appendingPathComponent(outputFilename)
            if let stagingCopy {
                try stagingCopy(transcodedURL, stagingURL)
            } else {
                try fileManager.copyItem(at: transcodedURL, to: stagingURL)
            }
            try TaptionGzip.writeVersionedCompressedAtomically(
                metadataData,
                to: stagingEntry.appendingPathComponent(metadataFilename),
                maximumInputByteCount: maximumMetadataByteCount
            )
            let publishedURL = try TaptionManagedCacheTransactionCoordinator
                .publishEncodedMedia(
                    root: root,
                    generation: generation
                ) {
                try fileManager.createDirectory(
                    at: root,
                    withIntermediateDirectories: true
                )
                try TaptionManagedCacheTransactionCoordinator.withActiveStorage(
                    entryDirectory
                ) {
                    if fileManager.fileExists(atPath: entryDirectory.path) {
                        _ = try fileManager.replaceItemAt(
                            entryDirectory,
                            withItemAt: stagingEntry,
                            backupItemName: nil,
                            options: .usingNewMetadataOnly
                        )
                    } else {
                        try fileManager.moveItem(
                            at: stagingEntry,
                            to: entryDirectory
                        )
                    }
                }
                trim(
                    preserving: entryDirectory,
                    maximumEntryCount: maximumEntryCount,
                    maximumByteCount: maximumByteCount,
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                )
                return outputURL
            }
            guard let publishedURL else { throw CancellationError() }
            _ = TaptionManagedCacheWorkspace.enforceAggregateBudget(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            return publishedURL
        } catch {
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
            options: []
        ) else { return }
        var candidates: [EvictionCandidate] = directories.compactMap { directory in
            if directory.lastPathComponent.hasPrefix(".staging-") {
                try? fileManager.removeItem(at: directory)
                return nil
            }
            guard isManagedEntryDirectory(directory),
                  (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let metadata = readMetadata(
                    in: directory,
                    fileManager: fileManager
                  ),
                  metadata.schemaVersion == schemaVersion,
                  ((try? directory.appendingPathComponent(metadata.outputFilename)
                      .resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0 else {
                if directory != preservedDirectory,
                   isManagedEntryDirectory(directory) {
                    try? fileManager.removeItem(at: directory)
                }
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

    private static func isManagedEntryDirectory(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.count == 24
            && name.unicodeScalars.allSatisfy {
                (48...57).contains($0.value) || (97...102).contains($0.value)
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

    private static func metadataExists(
        in directory: URL,
        fileManager: FileManager
    ) -> Bool {
        fileManager.fileExists(
            atPath: directory.appendingPathComponent(metadataFilename).path
        ) || fileManager.fileExists(
            atPath: directory.appendingPathComponent(legacyMetadataFilename).path
        )
    }

    private static func readMetadata(
        in directory: URL,
        fileManager: FileManager
    ) -> Metadata? {
        let compressedURL = directory.appendingPathComponent(metadataFilename)
        if fileManager.fileExists(atPath: compressedURL.path) {
            if let stored = try? TaptionManagedCacheTransactionCoordinator
                    .withActiveStorage(compressedURL, {
                        try Data(contentsOf: compressedURL)
                    }),
               Int64(stored.count) <= maximumMetadataByteCount * 2 + 1_024,
               let data = TaptionGzip.decodeCompatible(
                    stored,
                    maximumOutputByteCount: Int(maximumMetadataByteCount),
                    allowsRaw: false
               ),
               let metadata = try? JSONDecoder().decode(Metadata.self, from: data) {
                return metadata
            }
        }

        let legacyURL = directory.appendingPathComponent(legacyMetadataFilename)
        guard let stored = try? TaptionManagedCacheTransactionCoordinator
                .withActiveStorage(legacyURL, {
                    try Data(contentsOf: legacyURL)
                }),
              Int64(stored.count) <= maximumMetadataByteCount * 2 + 1_024,
              let data = TaptionGzip.decodeCompatible(
                stored,
                maximumOutputByteCount: Int(maximumMetadataByteCount)
              ),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data) else {
            return nil
        }
        if (try? write(metadata, in: directory, fileManager: fileManager)) != nil {
            try? fileManager.removeItem(at: legacyURL)
        }
        return metadata
    }

    private static func write(
        _ metadata: Metadata,
        in directory: URL,
        fileManager: FileManager
    ) throws {
        let data = try encoded(metadata)
        let url = directory.appendingPathComponent(metadataFilename)
        try TaptionManagedCacheTransactionCoordinator.withActiveStorage(url) {
            _ = try TaptionGzip.writeVersionedCompressedAtomically(
                data,
                to: url,
                maximumInputByteCount: maximumMetadataByteCount
            )
        }
        guard let stored = try? Data(contentsOf: url),
              TaptionGzip.decodeCompatible(
                stored,
                maximumOutputByteCount: Int(maximumMetadataByteCount),
                allowsRaw: false
              ) == data else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func encoded(_ metadata: Metadata) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(metadata)
    }

    private static func timestampMicros(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
    }
}
