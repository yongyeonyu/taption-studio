import Foundation

/// Persisted project-browser presentation metadata.
///
/// The project store still owns atomic writes and rollback. This value keeps the
/// schema and normalization identical for every project-format consumer.
public struct TaptionProjectBrowserMetadataRecord: Codable, Equatable, Sendable {
    public static let schema = "taption.project_browser_metadata.v1"
    public static let maximumMemoCharacterCount = 500

    public let schemaVersion: String
    public let memo: String

    public init(memo: String) {
        schemaVersion = Self.schema
        self.memo = String(memo.prefix(Self.maximumMemoCharacterCount))
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case memo
    }
}
