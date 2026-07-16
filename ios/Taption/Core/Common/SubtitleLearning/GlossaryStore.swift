import Foundation

/// Persists the user's active glossary (Q6) as portable JSON in a directory (the
/// app document / Application Support container in production; a temp directory in
/// tests). Fail-open on read: a missing or unreadable file yields an empty glossary
/// rather than throwing, so a corrupt file never blocks editing or export. Mirrors
/// `WordCorrectionNoteStore` (N10), with which the glossary is paired.
public nonisolated struct GlossaryStore: Sendable {
    public static let fileName = "glossary.v1.json"

    private let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent(Self.fileName, isDirectory: false)
    }

    public func load() -> Glossary {
        guard let data = try? Data(contentsOf: fileURL),
              let glossary = try? Glossary.imported(from: data) else {
            return Glossary()
        }
        return glossary
    }

    public func save(_ glossary: Glossary) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try glossary.exportedJSON()
        try data.write(to: fileURL, options: [.atomic])
    }

    /// Imports an external glossary and merges it into the stored one (fail-closed
    /// merge: local terms win on a content collision), persisting the result.
    @discardableResult
    public func importMerging(from data: Data) throws -> Glossary {
        let incoming = try Glossary.imported(from: data)
        let merged = load().merging(incoming)
        try save(merged)
        return merged
    }

    /// Exports the stored glossary as portable JSON for sharing.
    public func exportedJSON() throws -> Data {
        try load().exportedJSON()
    }
}
