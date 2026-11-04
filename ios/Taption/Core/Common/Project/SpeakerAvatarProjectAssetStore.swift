import Foundation

nonisolated enum SpeakerAvatarProjectAssetStore {
    static let directoryName = "AvatarCharacters"

    struct StagedFile: Equatable, Sendable {
        let sourceURL: URL
        let relativePath: String
    }

    struct StagedSave: Equatable, Sendable {
        let temporaryDirectoryURL: URL
        let destinationDirectoryURL: URL
        let files: [StagedFile]
    }

    /// One step of the journaled working-set commit (`AVTPCK1104`). A crash may
    /// stop the transaction after any of them; `recoverInterruptedCommits`
    /// converges every resulting directory state.
    enum CommitStep: String, CaseIterable, Sendable {
        /// The journal naming the staged and parked directories is durable.
        case journalWritten
        /// The previous live directory was moved to its parked name.
        case previousParked
        /// The staged directory now has the live name.
        case stagedInstalled
        /// The parked previous directory is gone; only the journal remains.
        case previousRemoved
    }

    enum TransactionError: Error, Equatable, Sendable {
        case interruptedForTest(CommitStep)
        case journalMismatch
    }

    /// Journal of one in-flight commit. Written after the package generation is
    /// committed, so a journal always means "the staged directory is the
    /// working copy of the published generation".
    struct CommitJournal: Codable, Equatable, Sendable {
        static let schemaVersion = 1
        let schemaVersion: Int
        let stagedDirectoryName: String
        let parkedDirectoryName: String
        let createdAt: Date

        init(stagedDirectoryName: String, parkedDirectoryName: String, createdAt: Date = Date()) {
            self.schemaVersion = Self.schemaVersion
            self.stagedDirectoryName = stagedDirectoryName
            self.parkedDirectoryName = parkedDirectoryName
            self.createdAt = createdAt
        }
    }

    struct RecoveryReport: Equatable, Sendable {
        var completedCommits = 0
        var restoredPrevious = 0
        var removedOrphans = 0
    }

#if DEBUG
    /// Test seam: returns true to stop the commit right after `step` without any
    /// cleanup, which models a crash or power loss at that point.
    nonisolated(unsafe) static var commitInterruption: (@Sendable (CommitStep) -> Bool)?
#endif

    private static let stagingPrefix = ".\(directoryName)-"
    private static let parkedPrefix = ".\(directoryName).old-"
    private static let journalPrefix = ".\(directoryName).commit-"
    private static let journalSuffix = ".json"

    /// Staging directories this process is still filling or about to commit.
    /// Recovery never removes them, so a save in flight cannot lose its stage.
    private static let activeStagingLock = NSLock()
    nonisolated(unsafe) private static var activeStagingPaths = Set<String>()

    static func directoryURL(projectURL: URL) -> URL {
        FinalierProjectPaths.workingDirectory(for: projectURL)
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    static func save(
        configuration: SpeakerAvatarProjectConfiguration,
        projectURL: URL,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default
    ) throws {
        let staged = try stage(
            configuration: configuration,
            projectURL: projectURL,
            packStore: packStore,
            fileManager: fileManager
        )
        try commit(staged, fileManager: fileManager)
    }

    /// Builds the complete project-owned avatar directory without touching the
    /// live destination. The FCPXML writer commits this staged directory only
    /// after every canonical file and manifest entry has been prepared.
    static func stage(
        configuration: SpeakerAvatarProjectConfiguration,
        projectURL: URL,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default
    ) throws -> StagedSave {
        let importedCharacters = uniqueImportedCharacters(in: configuration)
        let destination = directoryURL(projectURL: projectURL)
        let assetsDirectory = destination.deletingLastPathComponent()
        _ = recoverInterruptedCommits(workingDirectory: assetsDirectory, fileManager: fileManager)
        let temporary = assetsDirectory.appendingPathComponent(
            stagingPrefix + UUID().uuidString,
            isDirectory: true
        )
        try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
        retainStaging(temporary)
        do {
            for character in importedCharacters {
                try packStore.copyPack(for: character, to: temporary)
            }
            return StagedSave(
                temporaryDirectoryURL: temporary,
                destinationDirectoryURL: destination,
                files: try stagedFiles(in: temporary, fileManager: fileManager)
            )
        } catch {
            releaseStaging(temporary)
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    /// Replaces the live `AvatarCharacters` with the staged directory as one
    /// journaled transaction. Every intermediate state is recoverable by
    /// `recoverInterruptedCommits`; a synchronous failure before the journal
    /// exists discards the stage and leaves the live directory untouched.
    static func commit(
        _ staged: StagedSave,
        fileManager: FileManager = .default
    ) throws {
        defer { releaseStaging(staged.temporaryDirectoryURL) }
        let parent = staged.destinationDirectoryURL.deletingLastPathComponent()
        let transactionID = UUID().uuidString
        let parked = parent.appendingPathComponent(parkedPrefix + transactionID, isDirectory: true)
        let journalURL = parent.appendingPathComponent(journalPrefix + transactionID + journalSuffix)
        let journal = CommitJournal(
            stagedDirectoryName: staged.temporaryDirectoryURL.lastPathComponent,
            parkedDirectoryName: parked.lastPathComponent
        )
        guard fileManager.fileExists(atPath: staged.temporaryDirectoryURL.path) else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }
        do {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(journal).write(to: journalURL, options: [.atomic])
        } catch {
            discard(staged, fileManager: fileManager)
            throw error
        }
        try interruptIfRequested(.journalWritten)
        try finishCommit(
            journal: journal,
            journalURL: journalURL,
            parent: parent,
            destination: staged.destinationDirectoryURL,
            fileManager: fileManager
        )
    }

    /// The part of a commit that runs after the journal is durable. Idempotent:
    /// recovery calls it again from whatever state the interruption left.
    private static func finishCommit(
        journal: CommitJournal,
        journalURL: URL,
        parent: URL,
        destination: URL,
        fileManager: FileManager
    ) throws {
        let stagedURL = parent.appendingPathComponent(journal.stagedDirectoryName, isDirectory: true)
        let parkedURL = parent.appendingPathComponent(journal.parkedDirectoryName, isDirectory: true)
        let stagedExists = fileManager.fileExists(atPath: stagedURL.path)
        let liveExists = fileManager.fileExists(atPath: destination.path)
        let parkedExists = fileManager.fileExists(atPath: parkedURL.path)

        if stagedExists {
            if liveExists {
                try fileManager.moveItem(at: destination, to: parkedURL)
            }
            try interruptIfRequested(.previousParked)
            try fileManager.moveItem(at: stagedURL, to: destination)
            try interruptIfRequested(.stagedInstalled)
        } else if !liveExists, parkedExists {
            // Interrupted between parking the previous directory and installing
            // the stage, and the stage itself is gone: the previous copy is the
            // best working copy; the next open rebuilds from the generation.
            try fileManager.moveItem(at: parkedURL, to: destination)
        } else if !liveExists {
            throw TransactionError.journalMismatch
        }
        if fileManager.fileExists(atPath: parkedURL.path) {
            try fileManager.removeItem(at: parkedURL)
        }
        try interruptIfRequested(.previousRemoved)
        if fileManager.fileExists(atPath: journalURL.path) {
            try fileManager.removeItem(at: journalURL)
        }
    }

    static func discard(
        _ staged: StagedSave,
        fileManager: FileManager = .default
    ) {
        releaseStaging(staged.temporaryDirectoryURL)
        try? fileManager.removeItem(at: staged.temporaryDirectoryURL)
    }

    /// Converges the working directory after an interrupted commit: finishes
    /// every journaled transaction, restores a parked previous directory whose
    /// commit never installed its stage, and removes staging directories no
    /// journal and no live save owns. Never touches the package.
    @discardableResult
    static func recoverInterruptedCommits(
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> RecoveryReport {
        recoverInterruptedCommits(
            workingDirectory: FinalierProjectPaths.workingDirectory(for: projectURL),
            fileManager: fileManager
        )
    }

    @discardableResult
    static func recoverInterruptedCommits(
        workingDirectory parent: URL,
        fileManager: FileManager = .default
    ) -> RecoveryReport {
        var report = RecoveryReport()
        guard let names = try? fileManager.contentsOfDirectory(atPath: parent.path) else { return report }
        let destination = parent.appendingPathComponent(directoryName, isDirectory: true)
        var referencedNames = Set<String>()

        for name in names.sorted() where name.hasPrefix(journalPrefix) && name.hasSuffix(journalSuffix) {
            let journalURL = parent.appendingPathComponent(name)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            guard let data = try? Data(contentsOf: journalURL),
                  let journal = try? decoder.decode(CommitJournal.self, from: data),
                  journal.schemaVersion == CommitJournal.schemaVersion,
                  journal.stagedDirectoryName.hasPrefix(stagingPrefix),
                  journal.parkedDirectoryName.hasPrefix(parkedPrefix),
                  !journal.stagedDirectoryName.contains("/"),
                  !journal.parkedDirectoryName.contains("/") else {
                // An unreadable journal names nothing; the directories it would
                // have named are handled as orphans below.
                try? fileManager.removeItem(at: journalURL)
                continue
            }
            referencedNames.insert(journal.stagedDirectoryName)
            referencedNames.insert(journal.parkedDirectoryName)
            do {
                try finishCommit(
                    journal: journal,
                    journalURL: journalURL,
                    parent: parent,
                    destination: destination,
                    fileManager: fileManager
                )
                report.completedCommits += 1
            } catch {
                try? fileManager.removeItem(at: journalURL)
            }
        }

        let active = activeStagingNames()
        let liveExists = fileManager.fileExists(atPath: destination.path)
        for name in names.sorted() {
            if name.hasPrefix(stagingPrefix) {
                guard !referencedNames.contains(name), !active.contains(name) else { continue }
                try? fileManager.removeItem(at: parent.appendingPathComponent(name, isDirectory: true))
                report.removedOrphans += 1
            } else if name.hasPrefix(parkedPrefix) {
                guard !referencedNames.contains(name) else { continue }
                let parkedURL = parent.appendingPathComponent(name, isDirectory: true)
                if !liveExists, !fileManager.fileExists(atPath: destination.path) {
                    if (try? fileManager.moveItem(at: parkedURL, to: destination)) != nil {
                        report.restoredPrevious += 1
                        continue
                    }
                }
                try? fileManager.removeItem(at: parkedURL)
                report.removedOrphans += 1
            }
        }
        return report
    }

    static func restore(
        configuration: SpeakerAvatarProjectConfiguration,
        projectURL: URL,
        packStore: SpeakerAvatarPackStore = .shared,
        fileManager: FileManager = .default
    ) -> SpeakerAvatarPackAvailabilityResult {
        _ = recoverInterruptedCommits(projectURL: projectURL, fileManager: fileManager)
        let root = directoryURL(projectURL: projectURL)
        for character in uniqueImportedCharacters(in: configuration)
            where !packStore.hasPack(for: character) {
            let packagedDirectory = root
                .appendingPathComponent(character.characterID, isDirectory: true)
                .appendingPathComponent(character.versionID, isDirectory: true)
            guard fileManager.fileExists(atPath: packagedDirectory.path) else { continue }
            _ = try? packStore.installPackFromProject(packagedDirectory)
        }
        return SpeakerAvatarPackAvailability.repairingMissingPacks(
            in: configuration,
            store: packStore
        )
    }

    // MARK: Staging registry and test seam

    private static func retainStaging(_ url: URL) {
        activeStagingLock.lock()
        activeStagingPaths.insert(url.lastPathComponent)
        activeStagingLock.unlock()
    }

    private static func releaseStaging(_ url: URL) {
        activeStagingLock.lock()
        activeStagingPaths.remove(url.lastPathComponent)
        activeStagingLock.unlock()
    }

    private static func activeStagingNames() -> Set<String> {
        activeStagingLock.lock()
        defer { activeStagingLock.unlock() }
        return activeStagingPaths
    }

    private static func interruptIfRequested(_ step: CommitStep) throws {
#if DEBUG
        if let commitInterruption, commitInterruption(step) {
            throw TransactionError.interruptedForTest(step)
        }
#endif
    }

    private static func uniqueImportedCharacters(
        in configuration: SpeakerAvatarProjectConfiguration
    ) -> [SpeakerAvatarCharacterReference] {
        var seen = Set<SpeakerAvatarCharacterReference>()
        return configuration.normalized.speakerBehaviors.compactMap { behavior in
            guard let character = behavior.character,
                  character.isImported,
                  seen.insert(character).inserted else { return nil }
            return character
        }
    }

    private static func stagedFiles(
        in directory: URL,
        fileManager: FileManager
    ) throws -> [StagedFile] {
        let root = directory.standardizedFileURL.path
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw SpeakerAvatarPackValidationError.failedToWritePack
        }

        var files: [StagedFile] = []
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let path = fileURL.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else {
                throw SpeakerAvatarPackValidationError.failedToWritePack
            }
            let suffix = String(path.dropFirst(root.count + 1))
            files.append(
                StagedFile(
                    sourceURL: fileURL,
                    relativePath: directoryName + "/" + suffix
                )
            )
        }
        return files.sorted { $0.relativePath < $1.relativePath }
    }
}
