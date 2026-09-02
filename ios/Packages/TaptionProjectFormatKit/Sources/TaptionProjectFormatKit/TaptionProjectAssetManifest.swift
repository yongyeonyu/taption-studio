import Foundation

/// Stable identity and hash ledger for one Taption FCPXML project generation.
///
/// File I/O, path containment and hash calculation remain app-owned. This value
/// owns only the persisted schema, deterministic project-rename migration and
/// identity checks shared by the writer and readers.
public struct TaptionProjectAssetManifest: Codable, Equatable, Sendable {
    public static let schema = "taption.fcpxml_project_assets.v1"
    public static let canonicalAuthority = "fcpxml"

    public struct Entry: Codable, Equatable, Sendable {
        public let relativePath: String
        public let role: String
        public let sha256: String
        public let byteSize: Int

        public init(relativePath: String, role: String, sha256: String, byteSize: Int) {
            self.relativePath = relativePath
            self.role = role
            self.sha256 = sha256
            self.byteSize = byteSize
        }

        enum CodingKeys: String, CodingKey {
            case relativePath = "relative_path"
            case role
            case sha256
            case byteSize = "byte_size"
        }
    }

    public let schemaVersion: String
    public let projectFilename: String
    public let canonicalAuthority: String
    public let policyVersion: String
    public let policySHA256: String
    public let entries: [Entry]

    public init(
        projectFilename: String,
        policyVersion: String,
        policySHA256: String,
        entries: [Entry]
    ) {
        self.schemaVersion = Self.schema
        self.projectFilename = projectFilename
        self.canonicalAuthority = Self.canonicalAuthority
        self.policyVersion = policyVersion
        self.policySHA256 = policySHA256
        self.entries = entries
    }

    public func matches(projectFilename: String) -> Bool {
        schemaVersion == Self.schema
            && canonicalAuthority == Self.canonicalAuthority
            && self.projectFilename == projectFilename
    }

    public func entry(relativePath: String, role: String) -> Entry? {
        entries.first { $0.relativePath == relativePath && $0.role == role }
    }

    public func renamingProject(
        from oldStem: String,
        to newStem: String,
        projectFilename: String
    ) -> Self {
        func renamedRelativePath(_ path: String) -> String {
            if path == "../\(oldStem).fcpxml" { return "../\(newStem).fcpxml" }
            if path.hasPrefix("\(oldStem).") {
                return newStem + String(path.dropFirst(oldStem.count))
            }
            return path
        }

        return Self(
            projectFilename: projectFilename,
            policyVersion: policyVersion,
            policySHA256: policySHA256,
            entries: entries.map {
                Entry(
                    relativePath: renamedRelativePath($0.relativePath),
                    role: $0.role,
                    sha256: $0.sha256,
                    byteSize: $0.byteSize
                )
            }
        )
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case projectFilename = "project_filename"
        case canonicalAuthority = "canonical_authority"
        case policyVersion = "lora_policy_version"
        case policySHA256 = "lora_policy_sha256"
        case entries
    }
}
