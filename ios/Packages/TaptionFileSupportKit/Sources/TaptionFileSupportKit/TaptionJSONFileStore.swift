import Foundation

/// The `JSONEncoder.OutputFormatting` combinations the app actually uses.
///
/// This is deliberately a parameter rather than one global default: persisted
/// files are compared byte-for-byte in a few places (backup de-duplication,
/// archive integrity checks), so silently "normalising" a store that was
/// written with `[.sortedKeys]` into `[.prettyPrinted, .sortedKeys]` would
/// rewrite history and break those comparisons.
public struct TaptionJSONEncodingStyle: Equatable, Sendable {
    public var isPrettyPrinted: Bool
    public var areKeysSorted: Bool
    public var leavesSlashesUnescaped: Bool

    public init(
        isPrettyPrinted: Bool,
        areKeysSorted: Bool,
        leavesSlashesUnescaped: Bool = false
    ) {
        self.isPrettyPrinted = isPrettyPrinted
        self.areKeysSorted = areKeysSorted
        self.leavesSlashesUnescaped = leavesSlashesUnescaped
    }

    public static let compactSorted = Self(isPrettyPrinted: false, areKeysSorted: true)
    public static let prettySorted = Self(isPrettyPrinted: true, areKeysSorted: true)
    public static let compactSortedUnescaped = Self(
        isPrettyPrinted: false,
        areKeysSorted: true,
        leavesSlashesUnescaped: true
    )
    public static let prettySortedUnescaped = Self(
        isPrettyPrinted: true,
        areKeysSorted: true,
        leavesSlashesUnescaped: true
    )

    public var outputFormatting: JSONEncoder.OutputFormatting {
        var formatting: JSONEncoder.OutputFormatting = []
        if isPrettyPrinted { formatting.insert(.prettyPrinted) }
        if areKeysSorted { formatting.insert(.sortedKeys) }
        if leavesSlashesUnescaped { formatting.insert(.withoutEscapingSlashes) }
        return formatting
    }
}

/// Read/write helpers for the JSON documents the app keeps on disk.
public enum TaptionJSONFileStore: Sendable {
    public static func makeEncoder(
        _ style: TaptionJSONEncodingStyle = .prettySorted
    ) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = style.outputFormatting
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        JSONDecoder()
    }

    public static func write<T: Encodable>(
        _ value: T,
        to url: URL,
        style: TaptionJSONEncodingStyle = .prettySorted
    ) throws {
        let data = try makeEncoder(style).encode(value)
        try data.write(to: url, options: [.atomic])
    }

    public static func read<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        return try makeDecoder().decode(type, from: data)
    }

    public static func read<T: Decodable>(_ type: T.Type, from url: URL, maximumBytes: Int) throws -> T {
        let data = try TaptionBoundedFileReader.read(at: url, maximumBytes: maximumBytes)
        return try makeDecoder().decode(type, from: data)
    }
}
