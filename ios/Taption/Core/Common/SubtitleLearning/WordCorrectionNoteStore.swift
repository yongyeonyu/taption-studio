import Foundation

/// Persists the user's active word-correction note as portable JSON in a
/// directory (the app document/Application Support container in production; a
/// temp directory in tests). Fail-open on read: a missing or unreadable file
/// yields an empty note rather than throwing, so a corrupt note never blocks
/// editing.
public nonisolated struct WordCorrectionNoteStore: Sendable {
    public static let fileName = "word_correction_note.v1.json"

    private let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent(Self.fileName, isDirectory: false)
    }

    public func load() -> WordCorrectionNote {
        guard let data = try? Data(contentsOf: fileURL),
              let note = try? WordCorrectionNote.imported(from: data) else {
            return WordCorrectionNote()
        }
        return note
    }

    public func save(_ note: WordCorrectionNote) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try note.exportedJSON()
        try data.write(to: fileURL, options: [.atomic])
    }

    /// Imports an external note and merges it into the stored one (fail-closed
    /// merge: local rules win on a content collision), persisting the result.
    @discardableResult
    public func importMerging(from data: Data) throws -> WordCorrectionNote {
        let incoming = try WordCorrectionNote.imported(from: data)
        let merged = load().merging(incoming)
        try save(merged)
        return merged
    }

    /// Exports the stored note as portable JSON for sharing.
    public func exportedJSON() throws -> Data {
        try load().exportedJSON()
    }
}
