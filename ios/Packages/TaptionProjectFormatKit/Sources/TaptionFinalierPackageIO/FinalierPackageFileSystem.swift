import Foundation

public enum FinalierFileAvailability: Sendable, Equatable {
    case available
    /// Ubiquitous item whose data is not local yet. Retriable, never "corrupt".
    case notDownloaded
    case missing
}

public struct FinalierFileAttributes: Sendable, Equatable {
    public var byteSize: Int64
    public var modificationDate: Date
    public var isDirectory: Bool

    public init(byteSize: Int64, modificationDate: Date, isDirectory: Bool) {
        self.byteSize = byteSize
        self.modificationDate = modificationDate
        self.isDirectory = isDirectory
    }
}

/// Every file operation of the package library goes through this seam so tests
/// can inject kills, ENOSPC, EIO and rename failures. No method performs file
/// coordination; that belongs to the app seam.
public protocol FinalierPackageFileSystem: Sendable {
    func itemExists(at url: URL) -> Bool
    func attributes(at url: URL) throws -> FinalierFileAttributes
    func availability(at url: URL) -> FinalierFileAvailability
    /// Free bytes for important usage on the volume holding `url`; nil if unknown.
    func availableCapacity(at url: URL) -> Int64?

    /// Creates the directory and any missing parents; existing is fine.
    func createDirectory(at url: URL) throws
    func contentsOfDirectory(at url: URL) throws -> [String]

    func readFile(at url: URL) throws -> Data
    func readBytes(at url: URL, offset: Int64, length: Int) throws -> Data
    /// Streaming SHA-256; `isCancelled` is polled per chunk.
    func hashFile(at url: URL, isCancelled: @Sendable () -> Bool) throws -> (sha256: String, byteSize: Int64)

    /// Create-or-replace, not atomic by itself (callers stage then rename).
    func writeFile(_ data: Data, to url: URL) throws
    /// Chunked copy; `isCancelled` is polled per chunk. Destination must not exist.
    func copyFile(from source: URL, to destination: URL, isCancelled: @Sendable () -> Bool) throws
    /// Flush file or directory contents to storage.
    func synchronize(at url: URL) throws
    /// Rename. Fails when `destination` already exists.
    func moveItem(at source: URL, to destination: URL) throws
    func removeItem(at url: URL) throws
    func setModificationDate(_ date: Date, at url: URL) throws

    func markExcludedFromSync(at url: URL) throws
    func isExcludedFromSync(at url: URL) -> Bool
}
