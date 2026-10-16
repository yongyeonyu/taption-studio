import CryptoKit
import Foundation

/// Names, relative-path rules and hashing shared by every `.finalier` reader and
/// writer. Pure value logic only.
public nonisolated enum TaptionFinalierPackageLayout {
    public static let packageExtension = "finalier"
    public static let manifestFileName = "package.json"
    public static let generationFileName = "generation.json"
    public static let generationsDirectoryName = "Generations"
    public static let blobsDirectoryName = "Blobs"
    public static let blobAlgorithmDirectoryName = "sha256"
    public static let mediaDirectoryName = "Media"
    public static let stagingDirectoryName = ".staging"
    public static let quarantineDirectoryName = "Quarantine"

    public static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func isValidSHA256Hex(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66)
        }
    }

    /// `<sequence>-<lowercase uuid>`.
    public static func generationDirectoryName(sequence: Int, generationID: UUID) -> String {
        "\(sequence)-\(generationID.uuidString.lowercased())"
    }

    public static func parseGenerationDirectoryName(
        _ name: String
    ) -> (sequence: Int, generationID: UUID)? {
        guard let dash = name.firstIndex(of: "-") else { return nil }
        let digits = name[name.startIndex..<dash]
        guard !digits.isEmpty, digits.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
              let sequence = Int(digits), sequence >= 1,
              let id = UUID(uuidString: String(name[name.index(after: dash)...]))
        else { return nil }
        return (sequence, id)
    }

    /// Leading sequence of any generation-like directory name (also quarantined
    /// names with suffixes). Used to never reuse a sequence number.
    public static func leadingSequence(ofDirectoryName name: String) -> Int? {
        let digits = name.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, name.dropFirst(digits.count).first == "-" else { return nil }
        return Int(digits)
    }

    /// `Blobs/sha256/<aa>/<hash>`.
    public static func blobRelativePath(sha256: String) -> String {
        "\(blobsDirectoryName)/\(blobAlgorithmDirectoryName)/\(sha256.prefix(2))/\(sha256)"
    }

    public static func managedMediaRelativePath(mediaID: UUID, fileName: String) -> String {
        "\(mediaDirectoryName)/\(mediaID.uuidString.lowercased())/\(fileName)"
    }

    /// A single path component that is safe to use as a file name.
    public static func isSafeFileName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && name.utf8.count <= 255
            && !name.contains("/") && !name.contains("\\") && !name.contains("\0")
    }

    /// Package-relative path: no absolute prefix, no empty, `.` or `..` components,
    /// no backslash or NUL.
    public static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\0") else {
            return false
        }
        return path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy {
            !$0.isEmpty && $0 != "." && $0 != ".."
        }
    }

    public static func millis(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    public static func date(fromMillis millis: Int64) -> Date {
        Date(timeIntervalSince1970: Double(millis) / 1000)
    }
}

/// Deterministic JSON coding for every canonical file (sorted keys, no slash
/// escaping, compact). Equal values always encode to identical bytes.
public nonisolated enum TaptionFinalierCodec {
    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw TaptionFinalierFormatError.unreadable(String(describing: type))
        }
    }
}

/// Opaque JSON payload slot. B2 binds real DTOs; this layer only guarantees
/// lossless, deterministic round trips (integers stay integers).
public nonisolated enum TaptionFinalierJSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([TaptionFinalierJSONValue])
    case object([String: TaptionFinalierJSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Int64.self) { self = .int(value) }
        else if let value = try? container.decode(Double.self) { self = .double(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([TaptionFinalierJSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: TaptionFinalierJSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
