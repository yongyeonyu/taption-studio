import Foundation
import TaptionProjectFormatKit

/// Write-ahead journal for one project save generation.
///
/// A canonical project is nine files written in sequence. Each file is
/// published atomically on its own, but the *set* is not, so a process kill
/// between two writes leaves a mixed generation on disk: some files from the
/// new save, some from the previous one. Because `manifest.json` is written
/// last, the manifest then describes a generation that never existed, the
/// reader rejects it, and the open path degrades the project to reset app-only
/// state instead of reporting the loss.
///
/// This journal makes the mixed state decidable. Before the first canonical
/// byte is written it copies the previous generation's bytes into
/// `<name>.assets/.save-journal/<generation>/previous/`, and it publishes a
/// commit marker only after the last canonical byte is on disk. The next open
/// therefore has exactly two choices:
///
/// - commit marker present and the manifest validates -> keep the new
///   generation (`forwardCommitted`);
/// - otherwise -> restore the previous generation byte for byte (`rolledBack`).
///
/// The commit marker is the only definition of a successful save. It is
/// written after the speaker-avatar directory install, not before, because the
/// manifest lists avatar files: committing earlier would let a kill between
/// manifest and avatar publish an "committed" generation whose avatars are
/// missing.
///
/// ## Guarantee scope
///
/// This covers **process termination** — a crash, a force quit, a stopped
/// debugger. It does not cover power loss or a kernel panic, because `.atomic`
/// writes provide rename atomicity, not `fsync` durability. That is a
/// deliberate boundary.
///
/// ## Cost
///
/// Two generations are retained: the one in flight and the one that just
/// committed. A project therefore carries up to two extra copies of its
/// canonical files plus its avatar directory. Copying is deliberately plain
/// here; hardlinking same-volume copies is the obvious optimization and is left
/// as follow-up work.
nonisolated enum TaptionFCPXMLProjectSaveJournal {
    /// Hidden so it never collides with a real project asset.
    static let directoryName = ".save-journal"
    static let intentFilename = "intent.json"
    static let committedFilename = "committed.json"
    static let previousDirectoryName = "previous"
    static let previousAvatarDirectoryName = "previous-avatar"
    /// In-flight generation plus the generation that just committed.
    static let retainedGenerationCount = 2

    /// One canonical file this save may overwrite.
    struct Target: Equatable, Sendable {
        let url: URL
        /// Manifest-style path relative to `<name>.assets`. The canonical FCPXML
        /// uses `"../<name>.fcpxml"` because it sits beside the directory.
        let relativePath: String
        let role: String
    }

    static func directoryURL(for fcpxmlURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    static func intentURL(for fcpxmlURL: URL) -> URL {
        directoryURL(for: fcpxmlURL).appendingPathComponent(intentFilename)
    }

    static func committedURL(for fcpxmlURL: URL) -> URL {
        directoryURL(for: fcpxmlURL).appendingPathComponent(committedFilename)
    }

    static func generationURL(for fcpxmlURL: URL, generationID: String) -> URL {
        directoryURL(for: fcpxmlURL)
            .appendingPathComponent(generationID, isDirectory: true)
    }

    /// Resolves a manifest-style relative path against the assets directory.
    /// Mirrors the reader's `"../<name>.fcpxml"` convention.
    static func resolve(_ relativePath: String, assetsDirectory: URL) -> URL {
        if relativePath.hasPrefix("../") {
            return assetsDirectory.deletingLastPathComponent()
                .appendingPathComponent(String(relativePath.dropFirst(3)))
                .standardizedFileURL
        }
        return assetsDirectory.appendingPathComponent(relativePath).standardizedFileURL
    }

    /// Captures the previous generation and publishes the intent record.
    ///
    /// Call this after the caller has staged everything it needs but before the
    /// first canonical byte is written, so that the fixed subtitle backup is
    /// snapshotted in its pre-save form.
    static func begin(
        fcpxmlURL: URL,
        targets: [Target],
        avatarDirectoryName: String?,
        startedAt: Date,
        fileManager: FileManager = .default
    ) throws -> TaptionFCPXMLProjectSaveJournalSession {
        // Serialize against a generation an earlier failure left in flight. The
        // autosave and explicit-save paths can otherwise interleave.
        //
        // A recovery that throws must NOT block this save. The save is itself the
        // healing action — it rewrites all nine files and the manifest — so
        // refusing to run would leave the project degraded with no way out.
        // Failing closed here would repeat the mistake that once let a single
        // stale hash brick a project permanently. The failure is not swallowed
        // silently either: the open path logs it as `fcpxml_project_save_recovery`
        // with status `failed`, and every save follows an open.
        _ = try? recoverIfNeeded(for: fcpxmlURL, fileManager: fileManager)

        let assetsDirectory = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        let generationID = UUID().uuidString
        let generationDirectory = generationURL(for: fcpxmlURL, generationID: generationID)
        let previousDirectory = generationDirectory.appendingPathComponent(
            previousDirectoryName,
            isDirectory: true
        )

        var previousFiles: [TaptionFCPXMLProjectSaveJournalRecord.FileEntry] = []
        do {
            try fileManager.createDirectory(
                at: previousDirectory,
                withIntermediateDirectories: true
            )
            for target in targets {
                let copyName = target.url.lastPathComponent
                guard fileManager.fileExists(atPath: target.url.path) else {
                    previousFiles.append(
                        TaptionFCPXMLProjectSaveJournalRecord.FileEntry(
                            relativePath: target.relativePath,
                            copyName: copyName,
                            role: target.role,
                            existedBefore: false,
                            sha256: nil,
                            byteSize: nil
                        )
                    )
                    continue
                }
                let data = try Data(contentsOf: target.url)
                try data.write(
                    to: previousDirectory.appendingPathComponent(copyName),
                    options: .atomic
                )
                previousFiles.append(
                    TaptionFCPXMLProjectSaveJournalRecord.FileEntry(
                        relativePath: target.relativePath,
                        copyName: copyName,
                        role: target.role,
                        existedBefore: true,
                        sha256: TaptionProjectAssetIntegrity.sha256(data),
                        byteSize: data.count
                    )
                )
            }
        } catch {
            try? fileManager.removeItem(at: generationDirectory)
            throw TaptionFCPXMLProjectSaveJournalError.journalWriteFailed(
                error.localizedDescription
            )
        }

        let avatar = avatarDirectoryName.map { name in
            TaptionFCPXMLProjectSaveJournalRecord.AvatarEntry(
                directoryName: name,
                existedBefore: fileManager.fileExists(
                    atPath: assetsDirectory
                        .appendingPathComponent(name, isDirectory: true)
                        .path
                )
            )
        }
        let record = TaptionFCPXMLProjectSaveJournalRecord(
            schema: TaptionFCPXMLProjectSaveJournalRecord.schema,
            generationID: generationID,
            projectFilename: fcpxmlURL.lastPathComponent,
            startedAt: startedAt,
            previousFiles: previousFiles,
            avatar: avatar
        )
        do {
            try sortedJSONEncoder.encode(record)
                .write(to: intentURL(for: fcpxmlURL), options: .atomic)
        } catch {
            try? fileManager.removeItem(at: generationDirectory)
            throw TaptionFCPXMLProjectSaveJournalError.journalWriteFailed(
                error.localizedDescription
            )
        }
        pruneGenerations(
            for: fcpxmlURL,
            keeping: retainedGenerationCount,
            fileManager: fileManager
        )
        return TaptionFCPXMLProjectSaveJournalSession(
            record: record,
            fcpxmlURL: fcpxmlURL
        )
    }

    /// Resolves a generation an earlier process left behind.
    ///
    /// Forward-commit is checked first on purpose: when the kill lands after the
    /// manifest but before the commit marker, the new generation is complete and
    /// valid, and discarding it would throw away a good save.
    @discardableResult
    static func recoverIfNeeded(
        for fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> TaptionFCPXMLProjectSaveRecovery {
        let intentURL = intentURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: intentURL.path) else { return .notNeeded }

        let record: TaptionFCPXMLProjectSaveJournalRecord
        do {
            record = try JSONDecoder().decode(
                TaptionFCPXMLProjectSaveJournalRecord.self,
                from: Data(contentsOf: intentURL)
            )
        } catch {
            // An intent we cannot read can never be acted on. Drop it so it does
            // not block every future save.
            try? fileManager.removeItem(at: intentURL)
            throw TaptionFCPXMLProjectSaveJournalError.recoveryFailed(
                error.localizedDescription
            )
        }
        guard record.schema == TaptionFCPXMLProjectSaveJournalRecord.schema else {
            try? fileManager.removeItem(at: intentURL)
            throw TaptionFCPXMLProjectSaveJournalError.recoveryFailed(
                "unsupported journal schema \(record.schema)"
            )
        }
        // A rename between the crash and this open makes the recorded paths
        // stale, and restoring them would write the wrong filenames. Treat the
        // record as abandoned instead of guessing.
        guard record.projectFilename == fcpxmlURL.lastPathComponent else {
            try? fileManager.removeItem(at: intentURL)
            throw TaptionFCPXMLProjectSaveJournalError.recoveryFailed(
                "journal belongs to \(record.projectFilename)"
            )
        }

        let session = TaptionFCPXMLProjectSaveJournalSession(
            record: record,
            fcpxmlURL: fcpxmlURL
        )
        if isCommitted(for: fcpxmlURL, record: record, fileManager: fileManager),
           validatedAssetStateExists(for: fcpxmlURL, fileManager: fileManager) {
            session.finishCleanup(fileManager: fileManager)
            return .forwardCommitted(generationID: record.generationID)
        }
        do {
            try session.rollback(fileManager: fileManager)
        } catch {
            throw TaptionFCPXMLProjectSaveJournalError.recoveryFailed(
                error.localizedDescription
            )
        }
        session.finishCleanup(fileManager: fileManager)
        return .rolledBack(generationID: record.generationID)
    }

    static func isCommitted(
        for fcpxmlURL: URL,
        record: TaptionFCPXMLProjectSaveJournalRecord,
        fileManager: FileManager = .default
    ) -> Bool {
        let committedURL = committedURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: committedURL.path),
              let marker = try? JSONDecoder().decode(
                  TaptionFCPXMLProjectSaveJournalCommitMarker.self,
                  from: Data(contentsOf: committedURL)
              ) else {
            return false
        }
        return marker.schema == TaptionFCPXMLProjectSaveJournalRecord.schema
            && marker.generationID == record.generationID
    }

    /// True when the manifest is present and every entry still hashes, which is
    /// the same bar the reader applies before trusting app-only state.
    private static func validatedAssetStateExists(
        for fcpxmlURL: URL,
        fileManager: FileManager
    ) -> Bool {
        let state = try? TaptionFCPXMLProjectAssetsReader.validatedState(
            for: fcpxmlURL,
            fileManager: fileManager
        )
        return state != nil
    }

    /// Keeps the newest `count` generation directories and removes the rest.
    static func pruneGenerations(
        for fcpxmlURL: URL,
        keeping count: Int,
        fileManager: FileManager = .default
    ) {
        let journalDirectory = directoryURL(for: fcpxmlURL)
        guard let entries = try? fileManager.contentsOfDirectory(
            at: journalDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        ) else {
            return
        }
        let generations: [(url: URL, modified: Date)] = entries.compactMap { url in
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                return nil
            }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            return (url, modified)
        }
        .sorted { $0.modified > $1.modified }
        for generation in generations.dropFirst(max(0, count)) {
            try? fileManager.removeItem(at: generation.url)
        }
    }

    static var sortedJSONEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

nonisolated struct TaptionFCPXMLProjectSaveJournalRecord: Codable, Equatable, Sendable {
    static let schema = "taption.project_save_journal.v1"

    struct FileEntry: Codable, Equatable, Sendable {
        /// Manifest-style path relative to `<name>.assets`.
        let relativePath: String
        /// Flat name of the byte copy inside the generation's `previous/`.
        let copyName: String
        let role: String
        /// False when the file did not exist before this save, so a rollback
        /// must delete it rather than restore it.
        let existedBefore: Bool
        let sha256: String?
        let byteSize: Int?
    }

    struct AvatarEntry: Codable, Equatable, Sendable {
        let directoryName: String
        let existedBefore: Bool
    }

    let schema: String
    let generationID: String
    let projectFilename: String
    let startedAt: Date
    let previousFiles: [FileEntry]
    let avatar: AvatarEntry?
}

nonisolated struct TaptionFCPXMLProjectSaveJournalCommitMarker: Codable, Equatable, Sendable {
    let schema: String
    let generationID: String
    let committedAt: Date
}

nonisolated enum TaptionFCPXMLProjectSaveRecovery: Equatable, Sendable {
    /// No generation was in flight.
    case notNeeded
    /// The interrupted save had already published every byte, so it was kept.
    case forwardCommitted(generationID: String)
    /// The previous generation was restored byte for byte.
    case rolledBack(generationID: String)

    var generationID: String? {
        switch self {
        case .notNeeded:
            return nil
        case .forwardCommitted(let generationID), .rolledBack(let generationID):
            return generationID
        }
    }

    /// Stable token for the `fcpxml_project_save_recovery` automation log.
    var automationStatus: String {
        switch self {
        case .notNeeded:
            return "not_needed"
        case .forwardCommitted:
            return "forward_committed"
        case .rolledBack:
            return "rolled_back"
        }
    }
}

nonisolated enum TaptionFCPXMLProjectSaveJournalError: LocalizedError {
    case journalWriteFailed(String)
    case recoveryFailed(String)

    var errorDescription: String? {
        switch self {
        case .journalWriteFailed(let reason):
            return "Could not write the project save journal (\(reason))."
        case .recoveryFailed(let reason):
            return "Could not recover an interrupted project save (\(reason))."
        }
    }
}

/// Handle for one in-flight save generation.
///
/// The session is a value: every piece of state lives on disk, so a recovery
/// performed by a later process uses the same code path as an in-process
/// rollback.
nonisolated struct TaptionFCPXMLProjectSaveJournalSession: Equatable, Sendable {
    let record: TaptionFCPXMLProjectSaveJournalRecord
    let fcpxmlURL: URL

    /// Publishes the commit marker. This is the point at which the generation
    /// stops being recoverable and starts being the project.
    func commit(fileManager: FileManager = .default) throws {
        let marker = TaptionFCPXMLProjectSaveJournalCommitMarker(
            schema: TaptionFCPXMLProjectSaveJournalRecord.schema,
            generationID: record.generationID,
            committedAt: Date()
        )
        do {
            try TaptionFCPXMLProjectSaveJournal.sortedJSONEncoder.encode(marker)
                .write(
                    to: TaptionFCPXMLProjectSaveJournal.committedURL(for: fcpxmlURL),
                    options: .atomic
                )
        } catch {
            throw TaptionFCPXMLProjectSaveJournalError.journalWriteFailed(
                error.localizedDescription
            )
        }
    }

    /// Moves the live avatar directory into the generation.
    ///
    /// The avatar install replaces the destination in place, so the previous
    /// directory has to be moved aside first or a rollback could not bring it
    /// back. A same-volume move is a rename, so it cannot half-complete.
    func suspendAvatar(fileManager: FileManager = .default) throws {
        guard let avatar = record.avatar else { return }
        let assetsDirectory = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        let live = assetsDirectory.appendingPathComponent(
            avatar.directoryName,
            isDirectory: true
        )
        let suspended = suspendedAvatarURL
        guard fileManager.fileExists(atPath: live.path) else { return }
        if fileManager.fileExists(atPath: suspended.path) {
            try fileManager.removeItem(at: suspended)
        }
        try fileManager.moveItem(at: live, to: suspended)
    }

    /// Puts the previous avatar directory back and removes an avatar directory
    /// this save created where none existed before.
    func restoreSuspendedAvatar(fileManager: FileManager = .default) throws {
        guard let avatar = record.avatar else { return }
        let assetsDirectory = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        let live = assetsDirectory.appendingPathComponent(
            avatar.directoryName,
            isDirectory: true
        )
        let suspended = suspendedAvatarURL
        if fileManager.fileExists(atPath: suspended.path) {
            if fileManager.fileExists(atPath: live.path) {
                try fileManager.removeItem(at: live)
            }
            try fileManager.moveItem(at: suspended, to: live)
        } else if !avatar.existedBefore, fileManager.fileExists(atPath: live.path) {
            try fileManager.removeItem(at: live)
        }
    }

    /// Restores every recorded file and the avatar directory.
    func rollback(fileManager: FileManager = .default) throws {
        let assetsDirectory = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
            .standardizedFileURL
        let previousDirectory = TaptionFCPXMLProjectSaveJournal
            .generationURL(for: fcpxmlURL, generationID: record.generationID)
            .appendingPathComponent(
                TaptionFCPXMLProjectSaveJournal.previousDirectoryName,
                isDirectory: true
            )
        // The record is on-disk state, so it is treated as untrusted input: a
        // tampered relative path must not be able to write outside the project
        // folder or read outside the generation's own copies.
        let projectSibling = assetsDirectory.deletingLastPathComponent()
            .appendingPathComponent(record.projectFilename)
            .standardizedFileURL
        for entry in record.previousFiles {
            guard !entry.copyName.contains("/"), !entry.copyName.contains("..") else {
                continue
            }
            let destination = TaptionFCPXMLProjectSaveJournal.resolve(
                entry.relativePath,
                assetsDirectory: assetsDirectory
            )
            guard destination == projectSibling
                || destination.path.hasPrefix(assetsDirectory.path + "/") else {
                continue
            }
            if entry.existedBefore {
                let data = try Data(
                    contentsOf: previousDirectory.appendingPathComponent(entry.copyName)
                )
                try data.write(to: destination, options: .atomic)
            } else if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
        }
        try restoreSuspendedAvatar(fileManager: fileManager)
    }

    /// Retires the generation. Callers that failed to roll back must NOT call
    /// this: leaving `intent.json` on disk is what lets the next open retry.
    func finishCleanup(fileManager: FileManager = .default) {
        try? fileManager.removeItem(at: TaptionFCPXMLProjectSaveJournal.intentURL(for: fcpxmlURL))
        try? fileManager.removeItem(
            at: TaptionFCPXMLProjectSaveJournal.committedURL(for: fcpxmlURL)
        )
        TaptionFCPXMLProjectSaveJournal.pruneGenerations(
            for: fcpxmlURL,
            keeping: TaptionFCPXMLProjectSaveJournal.retainedGenerationCount,
            fileManager: fileManager
        )
    }

    private var suspendedAvatarURL: URL {
        TaptionFCPXMLProjectSaveJournal
            .generationURL(for: fcpxmlURL, generationID: record.generationID)
            .appendingPathComponent(
                TaptionFCPXMLProjectSaveJournal.previousAvatarDirectoryName,
                isDirectory: true
            )
    }
}
