import Foundation

/// Reference from a generation to one content-addressed blob
/// (`Blobs/sha256/<aa>/<hash>`).
public struct TaptionFinalierBlobRef: Codable, Equatable, Hashable, Sendable {
    public let role: String
    public let sha256: String
    public let byteSize: Int

    public init(role: String, sha256: String, byteSize: Int) {
        self.role = role
        self.sha256 = sha256
        self.byteSize = byteSize
    }

    public var relativePath: String {
        TaptionFinalierPackageLayout.blobRelativePath(sha256: sha256)
    }

    public func validate() throws {
        guard TaptionFinalierPackageLayout.isSafeFileName(role) else {
            throw TaptionFinalierFormatError.invalid("blob role")
        }
        guard TaptionFinalierPackageLayout.isValidSHA256Hex(sha256), byteSize >= 0 else {
            throw TaptionFinalierFormatError.invalid("blob \(role)")
        }
    }
}
