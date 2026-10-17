import Foundation

extension Notification.Name {
    static let taptionWordCorrectionNoteChanged = Notification.Name("TaptionWordCorrectionNoteChanged")
}

/// Persists the user's active word-correction note as portable JSON in a
/// directory (the app document/Application Support container in production; a
/// temp directory in tests). Fail-open on read: a missing or unreadable file
/// yields an empty note rather than throwing, so a corrupt note never blocks
/// editing.
public nonisolated struct WordCorrectionNoteStore: Sendable {
    public static let fileName = "word_correction_note.v1.json"
    private static let mutationLock = NSRecursiveLock()

    private let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent(Self.fileName, isDirectory: false)
    }

    public func load() -> WordCorrectionNote {
        Self.mutationLock.lock()
        defer { Self.mutationLock.unlock() }
        guard let data = try? Data(contentsOf: fileURL),
              let note = try? WordCorrectionNote.imported(from: data) else {
            return WordCorrectionNote()
        }
        return note
    }

    public func save(_ note: WordCorrectionNote) throws {
        Self.mutationLock.lock()
        defer { Self.mutationLock.unlock() }
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try note.exportedJSON()
        try data.write(to: fileURL, options: [.atomic])
        NotificationCenter.default.post(name: .taptionWordCorrectionNoteChanged, object: directory)
    }

    /// Imports an external note and merges it into the stored one (fail-closed
    /// merge: local rules win on a content collision), persisting the result.
    @discardableResult
    public func importMerging(from data: Data) throws -> WordCorrectionNote {
        Self.mutationLock.lock()
        defer { Self.mutationLock.unlock() }
        let incoming = try WordCorrectionNote.imported(from: data)
        let merged = load().merging(incoming)
        try save(merged)
        return merged
    }

    /// Apply the user's draft delta to the latest note. Background registrations
    /// made while Settings was open are preserved; deletions affect only rules
    /// that were actually present in the draft's baseline.
    @discardableResult
    func saveChanges(from baseline: WordCorrectionNote, to draft: WordCorrectionNote) throws -> WordCorrectionNote {
        Self.mutationLock.lock()
        defer { Self.mutationLock.unlock() }
        var latest = load()
        let old = Dictionary(baseline.rules.map { ($0.contentKey, $0) }, uniquingKeysWith: { first, _ in first })
        let new = Dictionary(draft.rules.map { ($0.contentKey, $0) }, uniquingKeysWith: { first, _ in first })
        latest.rules.removeAll { old[$0.contentKey] != nil && new[$0.contentKey] == nil }
        for rule in draft.rules {
            guard old[rule.contentKey] != rule else { continue }
            if let index = latest.rules.firstIndex(where: { $0.contentKey == rule.contentKey }) {
                // A rule that is new in the draft (manual add, accepted suggestion or
                // glossary import) never overwrites one that appeared concurrently;
                // only edits of rules the draft started from replace the stored rule.
                guard old[rule.contentKey] != nil else { continue }
                latest.rules[index] = rule
            } else if WordCorrectionLearningPolicy.canAdd(rule, to: latest) {
                latest.rules.append(rule)
            }
        }
        try save(latest)
        return latest
    }

    @discardableResult
    func register(_ rule: WordCorrectionRule) throws -> Bool {
        Self.mutationLock.lock()
        defer { Self.mutationLock.unlock() }
        var latest = load()
        guard WordCorrectionLearningPolicy.canAdd(rule, to: latest) else { return false }
        latest.rules.append(rule)
        try save(latest)
        return true
    }

    /// Exports the stored note as portable JSON for sharing.
    public func exportedJSON() throws -> Data {
        try load().exportedJSON()
    }
}
