import CryptoKit
import Foundation

/// Production file system. Stateless; uses `FileManager.default` per call.
public struct FinalierLocalFileSystem: FinalierPackageFileSystem {
    private static let chunkSize = 4 * 1_048_576

    public init() {}

    public func itemExists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    public func attributes(at url: URL) throws -> FinalierFileAttributes {
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (values[.size] as? NSNumber)?.int64Value ?? 0
        let date = (values[.modificationDate] as? Date) ?? Date(timeIntervalSince1970: 0)
        let type = values[.type] as? FileAttributeType
        return FinalierFileAttributes(
            byteSize: size, modificationDate: date, isDirectory: type == .typeDirectory
        )
    }

    public func availability(at url: URL) -> FinalierFileAvailability {
        guard itemExists(at: url) else {
            // A dataless iCloud item is listed only as `.<name>.icloud`; its
            // content is "not yet downloaded" (retriable), never "missing".
            let placeholder = url.deletingLastPathComponent()
                .appendingPathComponent(".\(url.lastPathComponent).icloud")
            guard itemExists(at: placeholder) else { return .missing }
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            return .notDownloaded
        }
        let keys: Set<URLResourceKey> = [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              values.isUbiquitousItem == true,
              let status = values.ubiquitousItemDownloadingStatus
        else { return .available }
        if status == .current || status == .downloaded { return .available }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        return .notDownloaded
    }

    public func availableCapacity(at url: URL) -> Int64? {
        var probe = url
        while !FileManager.default.fileExists(atPath: probe.path), probe.path != "/" {
            probe.deleteLastPathComponent()
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    public func createDirectory(at url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    public func contentsOfDirectory(at url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }

    public func readFile(at url: URL) throws -> Data {
        try Data(contentsOf: url)
    }

    public func readBytes(at url: URL, offset: Int64, length: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(max(0, offset)))
        return try handle.read(upToCount: length) ?? Data()
    }

    public func hashFile(
        at url: URL, isCancelled: @Sendable () -> Bool
    ) throws -> (sha256: String, byteSize: Int64) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var total: Int64 = 0
        while true {
            if isCancelled() { throw CancellationError() }
            guard let chunk = try handle.read(upToCount: Self.chunkSize), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            total += Int64(chunk.count)
        }
        return (hasher.finalize().map { String(format: "%02x", $0) }.joined(), total)
    }

    public func writeFile(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [])
    }

    public func copyFile(
        from source: URL, to destination: URL, isCancelled: @Sendable () -> Bool
    ) throws {
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        while true {
            if isCancelled() { throw CancellationError() }
            guard let chunk = try input.read(upToCount: Self.chunkSize), !chunk.isEmpty else { break }
            try output.write(contentsOf: chunk)
        }
    }

    public func synchronize(at url: URL) throws {
        let descriptor = open(url.path, O_RDONLY)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        // F_FULLFSYNC where supported, plain fsync otherwise; best effort by design.
        if fcntl(descriptor, F_FULLFSYNC) != 0, fsync(descriptor) != 0 {
            let code = errno
            // Directories on some providers reject sync; that is not a data error.
            if code != EINVAL && code != ENOTSUP && code != EBADF {
                throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
            }
        }
    }

    public func moveItem(at source: URL, to destination: URL) throws {
        try FileManager.default.moveItem(at: source, to: destination)
    }

    public func removeItem(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    public func setModificationDate(_ date: Date, at url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
    }

    public func markExcludedFromSync(at url: URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = url
        try target.setResourceValues(values)
    }

    public func isExcludedFromSync(at url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true
    }
}
