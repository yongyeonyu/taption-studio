import Foundation

public enum DetailedVersionInventoryKind: String, Codable, Sendable {
    case library
    case package
}

public enum DetailedVersionInventoryScope: String, Codable, Sendable {
    case shipping
    case buildTest = "build_test"
}

public struct DetailedVersionInventoryEntry: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let kind: DetailedVersionInventoryKind
    public let sourceOwner: String
    public let scope: DetailedVersionInventoryScope
}

public enum DetailedVersionInventoryError: Error, Equatable, Sendable {
    case unsupportedSchema
    case invalidEntry
}

public enum DetailedVersionInventory {
    public static let schemaVersion = 3

    public static func decode(_ data: Data) throws -> [DetailedVersionInventoryEntry] {
        let manifest = try JSONDecoder().decode(Manifest.self, from: data)
        guard manifest.schemaVersion == schemaVersion else {
            throw DetailedVersionInventoryError.unsupportedSchema
        }
        var identifiers = Set<String>()
        return try manifest.entries.map { entry in
            guard normalized(entry.id) != nil,
                  identifiers.insert(entry.id).inserted,
                  normalized(entry.name) != nil,
                  normalized(entry.version) != nil,
                  normalized(entry.sourceOwner) != nil else {
                throw DetailedVersionInventoryError.invalidEntry
            }
            return entry
        }
    }

    private static func normalized(_ value: String) -> String? {
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    private struct Manifest: Decodable {
        let schemaVersion: Int
        let entries: [DetailedVersionInventoryEntry]
    }
}
