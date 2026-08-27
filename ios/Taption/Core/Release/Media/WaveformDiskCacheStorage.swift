import CryptoKit
import Foundation

nonisolated struct WaveformDiskCachePruneResult: Equatable, Sendable {
    var removedFileCount = 0
    var removedByteCount = 0
    var residentFileCount = 0
    var residentByteCount = 0
    var failedOperationCount = 0
}

nonisolated struct WaveformDiskCachePayload: Sendable {
    let data: Data
    let storedByteCount: Int
    let requiresVersionedMigration: Bool
}

/// The on-disk layout every waveform-family cache shares:
/// `Caches/<folderName>/<sha256(key)>.<fileExtension>`, pruned newest-first to
/// `maximumStoredFiles` entries and `maximumStoredBytes` total. Each cache
/// supplies only its own folder, extension and budget; the directory
/// resolution, key hashing, LRU touch and prune policy live here once so the
/// peak, speech-region and combined caches cannot drift apart.
nonisolated struct WaveformDiskCacheDirectory: Sendable {
    let folderName: String
    let fileExtension: String
    let maximumStoredFiles: Int
    let maximumStoredBytes: Int

    var directoryURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(folderName, isDirectory: true)
    }

    func fileURL(for key: String) -> URL? {
        directoryURL?
            .appendingPathComponent(Self.hashedFilename(for: key))
            .appendingPathExtension(fileExtension)
    }

    /// Reads one cache entry with a decoded-size bound. Existing raw payloads
    /// remain readable until their owner validates them; the owner then calls
    /// `migrateLegacyPayloadIfNeeded` so a corrupt or semantically stale file
    /// is never promoted merely because it can be compressed.
    func payload(
        for key: String,
        maximumExpandedByteCount: Int
    ) throws -> WaveformDiskCachePayload? {
        guard let url = fileURL(for: key) else { return nil }
        let stored = try TaptionManagedCacheTransactionCoordinator
            .withActiveStorage(url) {
                try Data(contentsOf: url, options: .mappedIfSafe)
            }
        guard stored.count <= maximumStoredBytes,
              let decoded = TaptionGzip.decodeCompatible(
                stored,
                maximumOutputByteCount: maximumExpandedByteCount
              ) else {
            throw TaptionGzip.StreamError.invalidArchive
        }
        return WaveformDiskCachePayload(
            data: decoded,
            storedByteCount: stored.count,
            requiresVersionedMigration:
                TaptionGzip.compatibleStorageFormat(of: stored) != .versioned
        )
    }

    @discardableResult
    func writeCompressedPayload(
        _ data: Data,
        to url: URL,
        maximumExpandedByteCount: Int
    ) throws -> Int {
        guard data.count <= maximumExpandedByteCount else {
            throw TaptionGzip.StreamError.sizeLimitExceeded
        }
        try TaptionManagedCacheTransactionCoordinator.withActiveStorage(url) {
            _ = try TaptionGzip.writeVersionedCompressedAtomically(
                data,
                to: url,
                maximumInputByteCount: Int64(maximumExpandedByteCount)
            )
        }
        return try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    }

    func migrateLegacyPayloadIfNeeded(
        _ payload: WaveformDiskCachePayload,
        for key: String,
        maximumExpandedByteCount: Int
    ) {
        guard payload.requiresVersionedMigration,
              let url = fileURL(for: key) else { return }
        _ = try? TaptionManagedCacheTransactionCoordinator
            .withExclusiveStorageIfIdle(url) {
                let current = try Data(contentsOf: url, options: .mappedIfSafe)
                guard current.count <= maximumStoredBytes,
                      TaptionGzip.compatibleStorageFormat(of: current)
                        != .versioned,
                      TaptionGzip.decodeCompatible(
                        current,
                        maximumOutputByteCount: maximumExpandedByteCount
                      ) == payload.data else {
                    return
                }
                _ = try TaptionGzip.writeVersionedCompressedAtomically(
                    payload.data,
                    to: url,
                    maximumInputByteCount: Int64(maximumExpandedByteCount)
                )
            }
    }

    /// Marks an entry as most recently used. `prune(in:)` orders by
    /// modification date, so a cache hit must refresh it.
    @discardableResult
    func touch(_ url: URL) -> Bool {
        do {
            try FileManager.default.setAttributes(
                [.modificationDate: Date()],
                ofItemAtPath: url.path
            )
            return true
        } catch {
            return false
        }
    }

    func removeAll() {
        guard let directoryURL else { return }
        try? FileManager.default.removeItem(at: directoryURL)
    }

    @discardableResult
    func prune(in directory: URL) -> WaveformDiskCachePruneResult {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [
                    .contentModificationDateKey,
                    .fileSizeKey
                ],
                options: [.skipsHiddenFiles]
            )
        } catch {
            return WaveformDiskCachePruneResult(
                failedOperationCount: 1
            )
        }

        var result = WaveformDiskCachePruneResult()
        var entries: [(url: URL, modifiedAt: Date, size: Int)] = []
        for url in files where url.pathExtension == fileExtension {
            do {
                let values = try url.resourceValues(
                    forKeys: [.contentModificationDateKey, .fileSizeKey]
                )
                entries.append(
                    (
                        url,
                        values.contentModificationDate ?? .distantPast,
                        values.fileSize ?? 0
                    )
                )
            } catch {
                result.failedOperationCount += 1
            }
        }
        entries.sort { $0.modifiedAt > $1.modifiedAt }

        var totalBytes = 0
        for (index, entry) in entries.enumerated() {
            let entryBytes = max(0, entry.size)
            totalBytes += entryBytes
            let exceedsFileLimit = index >= maximumStoredFiles
            let exceedsByteLimit = totalBytes > maximumStoredBytes
            if exceedsFileLimit || exceedsByteLimit {
                if (try? FileManager.default.removeItem(at: entry.url)) != nil {
                    result.removedFileCount += 1
                    result.removedByteCount += entryBytes
                } else {
                    result.failedOperationCount += 1
                    result.residentFileCount += 1
                    result.residentByteCount += entryBytes
                }
            } else {
                result.residentFileCount += 1
                result.residentByteCount += entryBytes
            }
        }
        return result
    }

    private static func hashedFilename(for key: String) -> String {
        let digest = SHA256.hash(data: Data(key.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// Fixed-width little-endian scalars for the binary cache headers. The peak and
/// combined caches both frame their payloads this way; keeping one definition
/// keeps their byte layout provably identical.
nonisolated enum WaveformCacheByteCodec {
    static func appendUInt32(_ value: UInt32, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { buffer in
            data.append(buffer.bindMemory(to: UInt8.self))
        }
    }

    static func appendUInt64(_ value: UInt64, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { buffer in
            data.append(buffer.bindMemory(to: UInt8.self))
        }
    }

    static func readUInt32(from data: Data, offset: Int) -> UInt32? {
        guard offset >= 0, data.count >= offset + MemoryLayout<UInt32>.size else {
            return nil
        }
        var rawValue: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &rawValue) { buffer in
            data.copyBytes(to: buffer, from: offset..<(offset + MemoryLayout<UInt32>.size))
        }
        return UInt32(littleEndian: rawValue)
    }

    static func readUInt64(from data: Data, offset: Int) -> UInt64? {
        guard offset >= 0, data.count >= offset + MemoryLayout<UInt64>.size else {
            return nil
        }
        var rawValue: UInt64 = 0
        _ = withUnsafeMutableBytes(of: &rawValue) { buffer in
            data.copyBytes(to: buffer, from: offset..<(offset + MemoryLayout<UInt64>.size))
        }
        return UInt64(littleEndian: rawValue)
    }
}
