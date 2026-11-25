import Darwin
import Foundation

/// A cheap, fresh filesystem change token. This is not a content digest.
public struct TaptionFileChangeStamp: Equatable, Hashable, Sendable {
    public let device: Int32
    public let inode: UInt64
    public let byteCount: Int64
    public let modifiedSeconds: Int64
    public let modifiedNanoseconds: Int64
    public let changedSeconds: Int64
    public let changedNanoseconds: Int64

    public static func read(at url: URL) throws -> Self {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        var value = stat()
        let result = url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return Int32(-1) }
            return fstatat(AT_FDCWD, path, &value, 0)
        }
        guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return try Self(value)
    }

    static func read(descriptor: Int32) throws -> Self {
        var value = stat()
        guard fstat(descriptor, &value) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return try Self(value)
    }

    private init(_ value: stat) throws {
        guard (value.st_mode & S_IFMT) == S_IFREG, value.st_size >= 0 else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        device = value.st_dev
        inode = value.st_ino
        byteCount = value.st_size
        modifiedSeconds = Int64(value.st_mtimespec.tv_sec)
        modifiedNanoseconds = Int64(value.st_mtimespec.tv_nsec)
        changedSeconds = Int64(value.st_ctimespec.tv_sec)
        changedNanoseconds = Int64(value.st_ctimespec.tv_nsec)
    }

    public var token: String {
        "\(device)|\(inode)|\(byteCount)|\(modifiedSeconds).\(modifiedNanoseconds)|\(changedSeconds).\(changedNanoseconds)"
    }

    /// Same file, size and modification time; only the status-change time
    /// moved (an attribute, permission or data-protection update).
    func differsOnlyInChangeTime(from other: Self) -> Bool {
        device == other.device && inode == other.inode && byteCount == other.byteCount
            && modifiedSeconds == other.modifiedSeconds && modifiedNanoseconds == other.modifiedNanoseconds
            && (changedSeconds != other.changedSeconds || changedNanoseconds != other.changedNanoseconds)
    }
}
