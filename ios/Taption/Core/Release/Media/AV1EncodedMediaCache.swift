import CryptoKit
import Foundation

/// Managed, bounded AV1 -> HEVC compatibility cache.
///
/// The cache keeps a successful encode in Library/Caches and reuses it only
/// when the full source hash and the requested codec/container/policy identity
/// match. It is derived data: Clear Cache may remove it at any time and a miss
/// simply retranscodes.
nonisolated enum AV1EncodedMediaCache {
    static let schemaVersion = 4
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

    struct DerivativeIdentity: Codable, Equatable, Sendable {
        let sourceContentHash: String
        let sourceCodec: String
        let sourceContainer: String
        let outputCodec: String
        let outputContainer: String
        let conversionPolicyID: String
    }

    private struct Metadata: Codable, Equatable, Sendable {
        let schemaVersion: Int
        let derivativeIdentity: DerivativeIdentity
        let outputFilename: String
        let createdAtMicros: Int64
        var lastAccessedAtMicros: Int64
    }

    private struct LegacyMetadataV2: Codable, Equatable, Sendable {
        let schemaVersion: Int
        let sourceSignature: SourceSignature
        let outputFilename: String
        let createdAtMicros: Int64
        let lastAccessedAtMicros: Int64
    }

    private enum StoredMetadata {
        case current(Metadata)
        case legacyV2(LegacyMetadataV2)

        var outputFilename: String {
            switch self {
            case .current(let metadata): metadata.outputFilename
            case .legacyV2(let metadata): metadata.outputFilename
            }
        }

        var lastAccessedAtMicros: Int64 {
            switch self {
            case .current(let metadata): metadata.lastAccessedAtMicros
            case .legacyV2(let metadata): metadata.lastAccessedAtMicros
            }
        }
    }

    private struct EvictionCandidate {
        let directoryURL: URL
        let lastAccessedAtMicros: Int64
        let usage: TaptionTemporaryWorkspaceUsage
    }

    static func lookup(
        sourceURL: URL,
        sourceDuration: TimeInterval,
        sourceCodec: MediaCodecVideoCodec,
        sourceContainer: String,
        outputCodec: MediaCodecVideoCodec,
        outputContainer: MediaCodecContainer,
        conversionPolicyID: String,
        now: Date = Date(),
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> LookupResult {
        guard sourceDuration.isFinite,
              sourceDuration > 0,
              let identity = derivativeIdentity(
                sourceURL: sourceURL,
                sourceCodec: sourceCodec,
                sourceContainer: sourceContainer,
                outputCodec: outputCodec,
                outputContainer: outputContainer,
                conversionPolicyID: conversionPolicyID,
                fileManager: fileManager
              ) else {
            return .miss(.missingSourceMetadata)
        }
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        return TaptionManagedCacheTransactionCoordinator.withEncodedMediaRoot(
            root: root
        ) {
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
            guard let storedMetadata = readMetadata(
                in: entryDirectory,
                fileManager: fileManager
            ) else {
                return .miss(.unreadableMetadata)
            }
            guard case .current(var metadata) = storedMetadata else {
                return .miss(.unreadableMetadata)
            }
            guard metadata.derivativeIdentity == identity else {
                if metadata.derivativeIdentity.sourceContentHash
                    != identity.sourceContentHash {
                    try? fileManager.removeItem(at: entryDirectory)
                }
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
        sourceCodec: MediaCodecVideoCodec,
        sourceContainer: String,
        outputCodec: MediaCodecVideoCodec,
        outputContainer: MediaCodecContainer,
        conversionPolicyID: String,
        now: Date = Date(),
        maximumEntryCount: Int = defaultMaximumEntryCount,
        maximumByteCount: Int64 = defaultMaximumByteCount,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        stagingCopy: ((URL, URL) throws -> Void)? = nil
    ) throws -> URL {
        try Task.checkCancellation()
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let generation = TaptionManagedCacheTransactionCoordinator
            .beginEncodedMediaStore(root: root)
        guard sourceDuration.isFinite,
              sourceDuration > 0,
              let identity = derivativeIdentity(
                sourceURL: sourceURL,
                sourceCodec: sourceCodec,
                sourceContainer: sourceContainer,
                outputCodec: outputCodec,
                outputContainer: outputContainer,
                conversionPolicyID: conversionPolicyID,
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
        let outputFilename = sourceURL.deletingPathExtension().lastPathComponent
            + "_enc."
            + outputContainer.fileExtension
        let timestamp = timestampMicros(now)
        let metadata = Metadata(
            schemaVersion: schemaVersion,
            derivativeIdentity: identity,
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
            try Task.checkCancellation()
            guard derivativeIdentity(
                sourceURL: sourceURL,
                sourceCodec: sourceCodec,
                sourceContainer: sourceContainer,
                outputCodec: outputCodec,
                outputContainer: outputContainer,
                conversionPolicyID: conversionPolicyID,
                fileManager: fileManager
            ) == identity else {
                throw CocoaError(.fileReadUnknown)
            }
            let publishedURL = try TaptionManagedCacheTransactionCoordinator
                .publishEncodedMedia(
                    root: root,
                    generation: generation
                ) {
                // Cancellation linearizes immediately before this atomic publish.
                // Once moved under the root lock, the complete derivative is committed.
                try Task.checkCancellation()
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

    static func sourceContentHash(
        sourceURL: URL,
        fileManager: FileManager = .default,
        chunkByteCount: Int = 1 * 1_024 * 1_024
    ) -> String? {
        guard chunkByteCount > 0,
              let before = sourceFileState(
                sourceURL: sourceURL,
                fileManager: fileManager
              ),
              let handle = try? FileHandle(forReadingFrom: sourceURL) else {
            return nil
        }
        defer { try? handle.close() }

        var hasher = SHA256()
        var totalByteCount: Int64 = 0
        do {
            while let chunk = try handle.read(upToCount: chunkByteCount),
                  !chunk.isEmpty {
                hasher.update(data: chunk)
                totalByteCount += Int64(chunk.count)
            }
        } catch {
            return nil
        }
        guard totalByteCount == before.fileSize,
              sourceFileState(
                sourceURL: sourceURL,
                fileManager: fileManager
              ) == before else {
            return nil
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func derivativeIdentity(
        sourceURL: URL,
        sourceCodec: MediaCodecVideoCodec,
        sourceContainer: String,
        outputCodec: MediaCodecVideoCodec,
        outputContainer: MediaCodecContainer,
        conversionPolicyID: String,
        fileManager: FileManager = .default
    ) -> DerivativeIdentity? {
        let policyID = conversionPolicyID.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let container = sourceContainer.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).lowercased()
        guard sourceCodec != .unknown,
              !container.isEmpty,
              outputCodec != .unknown,
              !policyID.isEmpty,
              let contentHash = sourceContentHash(
                sourceURL: sourceURL,
                fileManager: fileManager
              ) else {
            return nil
        }
        return DerivativeIdentity(
            sourceContentHash: contentHash,
            sourceCodec: sourceCodec.rawValue,
            sourceContainer: container,
            outputCodec: outputCodec.rawValue,
            outputContainer: outputContainer.rawValue,
            conversionPolicyID: policyID
        )
    }

    private struct SourceFileState: Equatable {
        let fileSize: Int64
        let modificationTimeMicros: Int64
    }

    private static func sourceFileState(
        sourceURL: URL,
        fileManager: FileManager
    ) -> SourceFileState? {
        guard sourceURL.isFileURL,
              let attributes = try? fileManager.attributesOfItem(
                atPath: sourceURL.path
              ),
              (attributes[.type] as? FileAttributeType) == .typeRegular,
              let fileSize = (attributes[.size] as? NSNumber)?.int64Value,
              fileSize > 0,
              let modificationDate = attributes[.modificationDate] as? Date else {
            return nil
        }
        return SourceFileState(
            fileSize: fileSize,
            modificationTimeMicros: timestampMicros(modificationDate)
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
    ) -> StoredMetadata? {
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
               let metadata = decodedMetadata(data) {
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
              let metadata = decodedMetadata(data) else {
            return nil
        }
        if case .current(let current) = metadata,
           (try? write(current, in: directory, fileManager: fileManager)) != nil {
            try? fileManager.removeItem(at: legacyURL)
        }
        return metadata
    }

    private static func decodedMetadata(_ data: Data) -> StoredMetadata? {
        let decoder = JSONDecoder()
        if let metadata = try? decoder.decode(Metadata.self, from: data),
           metadata.schemaVersion == schemaVersion {
            return .current(metadata)
        }
        if let metadata = try? decoder.decode(LegacyMetadataV2.self, from: data),
           metadata.schemaVersion == 2 {
            return .legacyV2(metadata)
        }
        return nil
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

nonisolated enum AV1EncodedMediaCachePolicy {
    static let av1ToHEVCMP4 = "av1-to-hevc-mp4-v4"
    static let matroskaToHEVCAACMP4 = "matroska-to-hevc-aac-mp4-v4"

    static func compatibilityPolicyID(
        sourceCodec: MediaCodecVideoCodec,
        sourceContainer: String
    ) -> String {
        let container = sourceContainer.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).lowercased()
        if ["webm", "mkv"].contains(container)
            || sourceCodec == .vp8
            || sourceCodec == .vp9 {
            return matroskaToHEVCAACMP4
        }
        return av1ToHEVCMP4
    }
}
