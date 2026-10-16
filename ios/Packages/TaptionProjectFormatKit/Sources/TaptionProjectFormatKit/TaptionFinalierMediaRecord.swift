import Foundation

/// Content fingerprint: byte size plus SHA-256 of the first and last
/// `sampleLength` bytes. Used to recognise a relinked or moved original.
public struct TaptionFinalierMediaFingerprint: Codable, Equatable, Sendable {
    public static let sampleLength = 1_048_576

    public let byteSize: Int64
    public let headSHA256: String
    public let tailSHA256: String

    public init(byteSize: Int64, headSHA256: String, tailSHA256: String) {
        self.byteSize = byteSize
        self.headSHA256 = headSHA256
        self.tailSHA256 = tailSHA256
    }

    public init(byteSize: Int64, head: Data, tail: Data) {
        self.init(
            byteSize: byteSize,
            headSHA256: TaptionFinalierPackageLayout.sha256Hex(head),
            tailSHA256: TaptionFinalierPackageLayout.sha256Hex(tail)
        )
    }

    public func validate() throws {
        guard byteSize >= 0,
              TaptionFinalierPackageLayout.isValidSHA256Hex(headSHA256),
              TaptionFinalierPackageLayout.isValidSHA256Hex(tailSHA256)
        else { throw TaptionFinalierFormatError.invalid("media fingerprint") }
    }
}

/// One entry of `media.json`. `bookmark` / `originBookmark` are opaque
/// security-scoped bookmark bytes owned by the app; this layer never resolves
/// them. A failed resolution means the caller relinks.
public struct TaptionFinalierMediaRecord: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable {
        case external
        case managed
    }

    public let mediaID: UUID
    public let mode: Mode
    public let fileName: String
    public let byteSize: Int64
    public let bookmark: Data?
    /// Bookmark of the original after a Consolidate flipped `mode` to `managed`.
    public let originBookmark: Data?
    /// Last known absolute path; a hint only, never authority.
    public let lastKnownPath: String?
    /// `Media/<mediaID>/<fileName>` for managed media, otherwise nil.
    public let relativePath: String?
    public let fingerprint: TaptionFinalierMediaFingerprint
    public let durationFrames: Int?
    public let fpsNumerator: Int?
    public let fpsDenominator: Int?
    public let width: Int?
    public let height: Int?

    public init(
        mediaID: UUID,
        mode: Mode,
        fileName: String,
        byteSize: Int64,
        bookmark: Data? = nil,
        originBookmark: Data? = nil,
        lastKnownPath: String? = nil,
        relativePath: String? = nil,
        fingerprint: TaptionFinalierMediaFingerprint,
        durationFrames: Int? = nil,
        fpsNumerator: Int? = nil,
        fpsDenominator: Int? = nil,
        width: Int? = nil,
        height: Int? = nil
    ) {
        self.mediaID = mediaID
        self.mode = mode
        self.fileName = fileName
        self.byteSize = byteSize
        self.bookmark = bookmark
        self.originBookmark = originBookmark
        self.lastKnownPath = lastKnownPath
        self.relativePath = relativePath
        self.fingerprint = fingerprint
        self.durationFrames = durationFrames
        self.fpsNumerator = fpsNumerator
        self.fpsDenominator = fpsDenominator
        self.width = width
        self.height = height
    }

    public func validate() throws {
        guard TaptionFinalierPackageLayout.isSafeFileName(fileName), byteSize >= 0 else {
            throw TaptionFinalierFormatError.invalid("media \(mediaID)")
        }
        try fingerprint.validate()
        guard fingerprint.byteSize == byteSize else {
            throw TaptionFinalierFormatError.invalid("media fingerprint size \(mediaID)")
        }
        if let fpsNumerator, let fpsDenominator {
            guard fpsNumerator > 0, fpsDenominator > 0 else {
                throw TaptionFinalierFormatError.invalid("media fps \(mediaID)")
            }
        } else if fpsNumerator != nil || fpsDenominator != nil {
            throw TaptionFinalierFormatError.invalid("media fps \(mediaID)")
        }
        if let durationFrames, durationFrames < 0 {
            throw TaptionFinalierFormatError.invalid("media duration \(mediaID)")
        }
        switch mode {
        case .external:
            guard let bookmark, !bookmark.isEmpty, relativePath == nil else {
                throw TaptionFinalierFormatError.invalid("external media \(mediaID)")
            }
        case .managed:
            let expected = TaptionFinalierPackageLayout.managedMediaRelativePath(
                mediaID: mediaID, fileName: fileName
            )
            guard relativePath == expected,
                  TaptionFinalierPackageLayout.isSafeRelativePath(expected)
            else { throw TaptionFinalierFormatError.unsafePath(relativePath ?? "") }
        }
    }
}

/// `media.json` payload.
public struct TaptionFinalierMediaCatalog: Codable, Equatable, Sendable {
    public var records: [TaptionFinalierMediaRecord]

    public init(records: [TaptionFinalierMediaRecord] = []) {
        self.records = records
    }

    public func validate() throws {
        var seen = Set<UUID>()
        for record in records {
            try record.validate()
            guard seen.insert(record.mediaID).inserted else {
                throw TaptionFinalierFormatError.invalid("duplicate media \(record.mediaID)")
            }
        }
    }
}
