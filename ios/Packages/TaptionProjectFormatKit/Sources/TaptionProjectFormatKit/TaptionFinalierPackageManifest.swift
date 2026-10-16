import Foundation

/// Version gate shared by `package.json` and `generation.json`. It reads only the
/// version header so a newer schema is rejected as `newerFormat` (never as
/// "corrupt") before any strict decoding or modification happens.
public nonisolated enum TaptionFinalierSchema {
    public static let supportedFormatVersion = 1

    private struct Header: Decodable {
        let format: String?
        let formatVersion: Int?
        let minReaderVersion: Int?
    }

    public static func gate(
        _ data: Data,
        expectedFormat: String,
        supported: Int = supportedFormatVersion
    ) throws {
        guard let header = try? JSONDecoder().decode(Header.self, from: data),
              let version = header.formatVersion
        else { throw TaptionFinalierFormatError.unreadable(expectedFormat) }
        guard header.format == expectedFormat else {
            throw TaptionFinalierFormatError.unsupportedFormat(header.format ?? "")
        }
        let required = max(version, header.minReaderVersion ?? version)
        if required > supported {
            throw TaptionFinalierFormatError.newerFormat(found: required, supported: supported)
        }
    }
}

/// `package.json`: write-once identity of a `.finalier` package.
public struct TaptionFinalierPackageManifest: Codable, Equatable, Sendable {
    public static let format = "finalier.project"

    public let format: String
    public let formatVersion: Int
    public let minReaderVersion: Int
    public let projectID: UUID
    public let createdAtMilliseconds: Int64

    public init(projectID: UUID, createdAt: Date) {
        self.format = Self.format
        self.formatVersion = TaptionFinalierSchema.supportedFormatVersion
        self.minReaderVersion = TaptionFinalierSchema.supportedFormatVersion
        self.projectID = projectID
        self.createdAtMilliseconds = TaptionFinalierPackageLayout.millis(createdAt)
    }

    public var createdAt: Date {
        TaptionFinalierPackageLayout.date(fromMillis: createdAtMilliseconds)
    }

    public func validate() throws {
        guard format == Self.format else {
            throw TaptionFinalierFormatError.unsupportedFormat(format)
        }
        guard formatVersion >= 1, minReaderVersion >= 1, minReaderVersion <= formatVersion else {
            throw TaptionFinalierFormatError.invalid("package versions")
        }
        guard createdAtMilliseconds >= 0 else {
            throw TaptionFinalierFormatError.invalid("package createdAt")
        }
    }

    public func encoded() throws -> Data { try TaptionFinalierCodec.encode(self) }

    /// Gate, strict decode and validate in one step.
    public static func decode(_ data: Data) throws -> Self {
        try TaptionFinalierSchema.gate(data, expectedFormat: format)
        let value = try TaptionFinalierCodec.decode(Self.self, from: data)
        try value.validate()
        return value
    }
}
