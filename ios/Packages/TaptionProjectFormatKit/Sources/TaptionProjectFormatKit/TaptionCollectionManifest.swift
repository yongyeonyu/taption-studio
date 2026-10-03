import Foundation

/// Portable collection metadata shared by project-store implementations.
///
/// This value validates lexical paths only. Callers remain responsible for
/// checking filesystem containment when resolving paths, including symlinks.
public struct TaptionCollectionManifest: Codable, Equatable, Sendable {
    public static let schemaVersion = 1

    public let schema: Int
    public let id: UUID
    public let title: String
    public let activeChildID: UUID?
    public let children: [TaptionCollectionChild]

    public init(
        id: UUID = UUID(),
        title: String,
        activeChildID: UUID? = nil,
        children: [TaptionCollectionChild] = []
    ) {
        schema = Self.schemaVersion
        self.id = id
        self.title = title
        self.activeChildID = activeChildID
        self.children = children
    }

    public func validated() throws -> Self {
        guard schema == Self.schemaVersion else {
            throw TaptionCollectionManifestError.unsupportedSchema
        }

        var childIDs = Set<UUID>()
        for child in children {
            guard childIDs.insert(child.id).inserted else {
                throw TaptionCollectionManifestError.duplicateChild
            }
            guard child.editGeneration >= 0, child.analysisGeneration >= 0 else {
                throw TaptionCollectionManifestError.invalidGeneration
            }
            if let path = child.projectRelativePath,
               !Self.isSafeRelativePath(path) {
                throw TaptionCollectionManifestError.unsafeProjectPath
            }
        }

        if let activeChildID, !childIDs.contains(activeChildID) {
            throw TaptionCollectionManifestError.invalidActiveChild
        }

        return self
    }

    private static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains("\\"),
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else {
            return false
        }

        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." })
        else {
            return false
        }

        if let colon = components[0].firstIndex(of: ":") {
            let scheme = components[0][..<colon].unicodeScalars
            guard let first = scheme.first,
                  CharacterSet.letters.contains(first),
                  scheme.dropFirst().allSatisfy({
                      CharacterSet.letters.contains($0)
                          || CharacterSet.decimalDigits.contains($0)
                          || $0 == "+" || $0 == "." || $0 == "-"
                  })
            else {
                return false
            }
            return false
        }

        // Percent-encoded path syntax can become a separator, dot component,
        // scheme delimiter, or another escape after URL decoding.
        let bytes = Array(path.utf8)
        var index = 0
        while index < bytes.count {
            guard bytes[index] == 0x25 else {
                index += 1
                continue
            }
            guard index + 2 < bytes.count,
                  let high = hexValue(bytes[index + 1]),
                  let low = hexValue(bytes[index + 2])
            else {
                return false
            }
            let decoded = high * 16 + low
            if decoded == 0x2E || decoded == 0x2F || decoded == 0x5C
                || decoded == 0x3A || decoded == 0x25 || decoded < 0x20 || decoded == 0x7F {
                return false
            }
            index += 3
        }

        return true
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: byte - 0x30
        case 0x41...0x46: byte - 0x41 + 10
        case 0x61...0x66: byte - 0x61 + 10
        default: nil
        }
    }
}

public struct TaptionCollectionChild: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let projectRelativePath: String?
    public let editGeneration: Int
    public let analysisGeneration: Int
    public let settingsFingerprint: String?

    public init(
        id: UUID = UUID(),
        title: String,
        projectRelativePath: String? = nil,
        editGeneration: Int = 0,
        analysisGeneration: Int = 0,
        settingsFingerprint: String? = nil
    ) {
        self.id = id
        self.title = title
        self.projectRelativePath = projectRelativePath
        self.editGeneration = editGeneration
        self.analysisGeneration = analysisGeneration
        self.settingsFingerprint = settingsFingerprint
    }
}

public enum TaptionCollectionManifestError: Error, Equatable {
    case unsupportedSchema
    case duplicateChild
    case invalidActiveChild
    case invalidGeneration
    case unsafeProjectPath
}
