import Foundation
import TaptionFileSupportKit
import FinalierPackageIO
import FinalierProjectFormatKit

struct LocalAISSProjectFile: Equatable, Sendable {
    let url: URL
    let modifiedAt: Date
}

/// Lists, creates, renames, duplicates and deletes the managed `.finalier`
/// packages in the app's project directory (`Documents/project/<name>.finalier`).
/// Package content (open/save/recovery) belongs to `FinalierProjectStore`.
nonisolated struct LocalAISSProjectStore {
    /// One journal per deletion. The package is staged into a quarantine folder
    /// first; a committed marker makes the outcome decidable after a kill.
    private struct ProjectDeletionJournal: Codable {
        static let schemaVersion = 2
        var schema = 2
        let projectFilename: String
    }

    private static let deletionQuarantinePrefix = ".taption-project-delete-"
    private static let deletionJournalFilename = "deletion.json"
    private static let deletionCommitFilename = "committed.json"

    private enum DeletionCommitState: Equatable {
        case absent
        case committed
        case indeterminate
    }

    private struct ProjectDeletionRecoveryResult {
        var blockedProjectPaths = Set<String>()
        var hasUnattributedPendingDeletion = false

        func preservesRecentEntry(at url: URL) -> Bool {
            hasUnattributedPendingDeletion
                || blockedProjectPaths.contains(LocalAISSProjectStore.canonicalPath(url))
        }
    }

    let projectDirectoryURL: URL
    private let fileManager: FileManager

    init(
        projectDirectoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.projectDirectoryURL = projectDirectoryURL ?? Self.defaultProjectDirectoryURL(fileManager: fileManager)
    }

    static func defaultProjectDirectoryURL(fileManager: FileManager = .default) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent("project", isDirectory: true)
    }

    /// `.finalier` packages are the sole managed project format. Legacy
    /// `.fcpxml`/`.aissproj` files are intentionally neither listed nor opened.
    static let managedProjectExtensions: Set<String> = [FinalierProjectPaths.packageExtension]

    func isManagedProjectURL(_ url: URL?) -> Bool {
        guard let url,
              url.pathExtension.lowercased() == FinalierProjectPaths.packageExtension else {
            return false
        }
        return Self.canonicalPath(url.standardizedFileURL.deletingLastPathComponent())
            == Self.canonicalPath(projectDirectoryURL)
    }

    func projectFiles() -> [LocalAISSProjectFile] {
        let recovery = recoverPendingProjectDeletions()
        guard let urls = try? fileManager.contentsOfDirectory(
            at: projectDirectoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return urls.compactMap { url -> LocalAISSProjectFile? in
            guard url.pathExtension.lowercased() == FinalierProjectPaths.packageExtension,
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  !recovery.blockedProjectPaths.contains(Self.canonicalPath(url)) else { return nil }
            return LocalAISSProjectFile(
                url: FinalierProjectPaths.canonicalPackageURL(url),
                modifiedAt: Self.modificationDate(ofPackage: url)
            )
        }
        .sorted { lhs, rhs in
            if lhs.modifiedAt == rhs.modifiedAt {
                return lhs.url.lastPathComponent < rhs.url.lastPathComponent
            }
            return lhs.modifiedAt > rhs.modifiedAt
        }
    }

    /// A save adds a generation directory (and prunes one), so the
    /// `Generations` folder's date is the package's last-saved date.
    private static func modificationDate(ofPackage url: URL) -> Date {
        let generations = url.appendingPathComponent(
            TaptionFinalierPackageLayout.generationsDirectoryName, isDirectory: true
        )
        for candidate in [generations, url] {
            if let date = try? candidate.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate {
                return date
            }
        }
        return .distantPast
    }

    @discardableResult
    func deleteProject(at url: URL) throws -> Bool {
        let projectURL = url.standardizedFileURL
        // Delete only a managed package, never an arbitrary containing directory
        // or separately exported media.
        guard isManagedProjectURL(projectURL),
              Self.canonicalPath(projectURL).hasPrefix(Self.canonicalPath(projectDirectoryURL) + "/") else {
            return false
        }
        let recovery = recoverPendingProjectDeletions()
        guard !recovery.blockedProjectPaths.contains(Self.canonicalPath(projectURL)) else {
            throw Self.projectDeletionFailure(code: 2)
        }
        // Deletion takes the project's lock, so it never interleaves with a
        // publish or an open of the same package.
        return try Self.serialized(onProjectAt: projectURL) {
            try deletePackage(at: projectURL)
        }
    }

    /// Runs `body` under the per-project lock that open and publish use. A
    /// package without a readable manifest has no identity to lock on.
    private static func serialized<T>(onProjectAt projectURL: URL, _ body: () throws -> T) rethrows -> T {
        guard let projectID = (try? FinalierPackage(url: projectURL).readManifest())?.projectID else {
            return try body()
        }
        return try FinalierProjectRegistry.shared.serialize(projectID, body)
    }

    /// Inaccessible projects must remain available for a later deletion retry.
    /// fileExists returns false for both missing files and denied traversal.
    func isProjectMissing(at url: URL) throws -> Bool {
        // A package in an uncommitted quarantine is recoverable, even when this
        // attempt cannot yet move it back. Do not let the home catalog purge the
        // entry while rollback remains pending.
        if recoverPendingProjectDeletions().preservesRecentEntry(at: url) { return false }
        do {
            _ = try fileManager.attributesOfItem(atPath: url.path)
            return false
        } catch {
            let failure = error as NSError
            guard failure.domain == NSCocoaErrorDomain,
                  [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) else { throw error }
            return true
        }
    }

    private func deletePackage(at projectURL: URL) throws -> Bool {
        guard try !isProjectMissing(at: projectURL) else { return false }
        // Captured before the move: the working set and derived caches are keyed
        // by `projectID`, which is unreadable once the package is staged away.
        let deletedProjectID = (try? FinalierPackage(url: projectURL).readManifest())?.projectID
        try fileManager.createDirectory(at: projectDirectoryURL, withIntermediateDirectories: true)
        let quarantine = projectDirectoryURL.appendingPathComponent(
            Self.deletionQuarantinePrefix + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let journalURL = quarantine.appendingPathComponent(Self.deletionJournalFilename)
        let commitURL = quarantine.appendingPathComponent(Self.deletionCommitFilename)
        let journal = ProjectDeletionJournal(projectFilename: projectURL.lastPathComponent)
        func finishCommitted() {
            cleanupCommittedDeletion(in: quarantine, journal: journal)
            if let deletedProjectID {
                FinalierProjectRegistry.shared.forget(deletedProjectID)
                FinalierProjectPaths.removeWorkingSet(forProjectID: deletedProjectID, packageURL: projectURL)
            }
        }
        do {
            try Self.writeDeletionJournal(journal, to: journalURL)
            try fileManager.moveItem(
                at: projectURL,
                to: quarantine.appendingPathComponent(projectURL.lastPathComponent)
            )
            do {
                try Self.writeDeletionJournal(journal, to: commitURL)
            } catch let commitWriteError {
                switch readDeletionCommitState(at: commitURL, expected: journal, quarantine: quarantine) {
                case .committed:
                    finishCommitted()
                    return true
                case .absent:
                    throw commitWriteError
                case .indeterminate:
                    throw Self.projectDeletionFailure(code: 3, primaryError: commitWriteError)
                }
            }
        } catch let primaryError {
            switch readDeletionCommitState(at: commitURL, expected: journal, quarantine: quarantine) {
            case .committed:
                finishCommitted()
                return true
            case .indeterminate:
                // The marker may have reached disk. Preserve the staged package
                // until recovery can establish whether deletion committed.
                throw Self.projectDeletionFailure(code: 3, primaryError: primaryError)
            case .absent:
                break
            }
            do {
                try restoreUncommittedDeletion(in: quarantine, journal: journal)
            } catch let rollbackError {
                throw Self.projectDeletionFailure(
                    code: 1,
                    underlyingError: rollbackError,
                    primaryError: primaryError
                )
            }
            try? fileManager.removeItem(at: quarantine)
            throw primaryError
        }
        // Once the package is staged and the durable commit marker is present,
        // cleanup can retry later without making the project visible.
        finishCommitted()
        return true
    }

    private func recoverPendingProjectDeletions() -> ProjectDeletionRecoveryResult {
        var result = ProjectDeletionRecoveryResult()
        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(
                at: projectDirectoryURL, includingPropertiesForKeys: [.isDirectoryKey], options: [])
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain,
               [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) {
                return result
            }
            result.hasUnattributedPendingDeletion = true
            return result
        }
        for quarantine in entries where quarantine.lastPathComponent.hasPrefix(Self.deletionQuarantinePrefix) {
            let values = try? quarantine.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true,
                  Self.isDeletionQuarantineName(quarantine.lastPathComponent) else {
                // An interrupted or foreign quarantine name cannot establish
                // a deletion outcome. Preserve its data and affected recents;
                // never follow a symbolic link to inspect unrelated contents.
                if values?.isDirectory == true, values?.isSymbolicLink != true {
                    result.hasUnattributedPendingDeletion = hasNonemptyOrUnreadableDeletionQuarantine(quarantine)
                        || result.hasUnattributedPendingDeletion
                } else {
                    result.hasUnattributedPendingDeletion = true
                }
                continue
            }
            do {
                let journalURL = quarantine.appendingPathComponent(Self.deletionJournalFilename)
                guard fileManager.fileExists(atPath: journalURL.path) else {
                    // Cleanup can remove the intent after the committed data
                    // has already been deleted. The marker is a duplicate,
                    // validated recovery source for that final cleanup step.
                    let commitURL = quarantine.appendingPathComponent(Self.deletionCommitFilename)
                    if fileManager.fileExists(atPath: commitURL.path) {
                        let committedJournal = try JSONDecoder().decode(
                            ProjectDeletionJournal.self,
                            from: Data(contentsOf: commitURL)
                        )
                        try validateDeletionJournal(committedJournal, quarantine: quarantine)
                        guard readDeletionCommitState(at: commitURL, expected: committedJournal, quarantine: quarantine) == .committed else {
                            result.hasUnattributedPendingDeletion = hasNonemptyOrUnreadableDeletionQuarantine(quarantine)
                                || result.hasUnattributedPendingDeletion
                            continue
                        }
                        cleanupCommittedDeletion(in: quarantine, journal: committedJournal)
                        continue
                    }
                    if (try? fileManager.contentsOfDirectory(atPath: quarantine.path).isEmpty) == true {
                        try? fileManager.removeItem(at: quarantine)
                    } else {
                        result.hasUnattributedPendingDeletion = true
                    }
                    continue
                }
                let journal = try JSONDecoder().decode(ProjectDeletionJournal.self, from: Data(contentsOf: journalURL))
                try validateDeletionJournal(journal, quarantine: quarantine)
                let projectURL = projectDirectoryURL
                    .appendingPathComponent(journal.projectFilename)
                switch readDeletionCommitState(
                    at: quarantine.appendingPathComponent(Self.deletionCommitFilename),
                    expected: journal,
                    quarantine: quarantine
                ) {
                case .committed:
                    cleanupCommittedDeletion(in: quarantine, journal: journal)
                case .absent:
                    do {
                        try restoreUncommittedDeletion(in: quarantine, journal: journal)
                        try? fileManager.removeItem(at: quarantine)
                    } catch {
                        result.blockedProjectPaths.insert(Self.canonicalPath(projectURL))
                    }
                case .indeterminate:
                    result.blockedProjectPaths.insert(Self.canonicalPath(projectURL))
                }
            } catch {
                // Corrupt or foreign quarantine state is retained untouched.
                if hasNonemptyOrUnreadableDeletionQuarantine(quarantine) {
                    result.hasUnattributedPendingDeletion = true
                }
            }
        }
        return result
    }

    private func hasNonemptyOrUnreadableDeletionQuarantine(_ quarantine: URL) -> Bool {
        do {
            return try !fileManager.contentsOfDirectory(atPath: quarantine.path).isEmpty
        } catch {
            return true
        }
    }

    private func validateDeletionJournal(_ journal: ProjectDeletionJournal, quarantine: URL) throws {
        guard journal.schema == ProjectDeletionJournal.schemaVersion,
              Self.isSinglePathComponent(journal.projectFilename),
              journal.projectFilename.lowercased().hasSuffix(".\(FinalierProjectPaths.packageExtension)"),
              Self.canonicalPath(quarantine.deletingLastPathComponent()) == Self.canonicalPath(projectDirectoryURL),
              Self.canonicalPath(quarantine).hasPrefix(Self.canonicalPath(projectDirectoryURL) + "/"),
              Self.isDeletionQuarantineName(quarantine.lastPathComponent) else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    private func restoreUncommittedDeletion(in quarantine: URL, journal: ProjectDeletionJournal) throws {
        try validateDeletionJournal(journal, quarantine: quarantine)
        let project = projectDirectoryURL.appendingPathComponent(journal.projectFilename)
        let stagedProject = quarantine.appendingPathComponent(journal.projectFilename)
        if fileManager.fileExists(atPath: stagedProject.path) {
            guard !fileManager.fileExists(atPath: project.path) else { throw CocoaError(.fileWriteFileExists) }
            try fileManager.moveItem(at: stagedProject, to: project)
        } else if !fileManager.fileExists(atPath: project.path) {
            throw CocoaError(.fileReadNoSuchFile)
        }
    }

    private func cleanupCommittedDeletion(in quarantine: URL, journal: ProjectDeletionJournal) {
        do {
            try validateDeletionJournal(journal, quarantine: quarantine)
            let commitURL = quarantine.appendingPathComponent(Self.deletionCommitFilename)
            guard readDeletionCommitState(at: commitURL, expected: journal, quarantine: quarantine) == .committed else { return }
            let stagedProject = quarantine.appendingPathComponent(journal.projectFilename)
            if fileManager.fileExists(atPath: stagedProject.path) { try fileManager.removeItem(at: stagedProject) }
            let journalURL = quarantine.appendingPathComponent(Self.deletionJournalFilename)
            if fileManager.fileExists(atPath: journalURL.path) {
                try fileManager.removeItem(at: journalURL)
            }
            try fileManager.removeItem(at: commitURL)
            try fileManager.removeItem(at: quarantine)
        } catch {
            // The committed marker remains with any undeleted data, so the next
            // project listing or deletion retries cleanup without restoration.
        }
    }

    private func readDeletionCommitState(
        at url: URL,
        expected journal: ProjectDeletionJournal,
        quarantine: URL
    ) -> DeletionCommitState {
        do {
            let data = try Data(contentsOf: url)
            let marker = try JSONDecoder().decode(ProjectDeletionJournal.self, from: data)
            try validateDeletionJournal(marker, quarantine: quarantine)
            guard marker.projectFilename == journal.projectFilename,
                  marker.schema == journal.schema else { return .indeterminate }
            return .committed
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain,
               [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) {
                return .absent
            }
            return .indeterminate
        }
    }

    private static func projectDeletionFailure(
        code: Int,
        underlyingError: Error? = nil,
        primaryError: Error? = nil
    ) -> CocoaError {
        var diagnosticInfo: [String: Any] = [:]
        if let underlyingError { diagnosticInfo[NSUnderlyingErrorKey] = underlyingError }
        if let primaryError { diagnosticInfo["TaptionPrimaryDeletionError"] = primaryError }
        let diagnostic = NSError(
            domain: "Taption.LocalProjectDeletion",
            code: code,
            userInfo: diagnosticInfo
        )
        return CocoaError(.fileWriteNoPermission, userInfo: [NSUnderlyingErrorKey: diagnostic])
    }

    private static func writeDeletionJournal(_ journal: ProjectDeletionJournal, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(journal).write(to: url, options: .atomic)
    }

    private static func isSinglePathComponent(_ value: String) -> Bool {
        !value.isEmpty && value != "." && value != ".."
            && !value.contains("/") && !value.contains("\\")
    }

    private static func isDeletionQuarantineName(_ value: String) -> Bool {
        guard value.hasPrefix(deletionQuarantinePrefix) else { return false }
        return UUID(uuidString: String(value.dropFirst(deletionQuarantinePrefix.count))) != nil
    }

    private nonisolated static func canonicalPath(_ url: URL) -> String {
        var existingAncestor = url.standardizedFileURL
        var missingComponents: [String] = []
        while existingAncestor.pathComponents.count > 1,
              !FileManager.default.fileExists(atPath: existingAncestor.path) {
            missingComponents.append(existingAncestor.lastPathComponent)
            existingAncestor.deleteLastPathComponent()
        }
        var resolved = existingAncestor.resolvingSymlinksInPath().standardizedFileURL
        for component in missingComponents.reversed() {
            resolved.appendPathComponent(component)
        }
        return resolved.standardizedFileURL.path
    }

    // MARK: Rename, memo, duplicate

    /// Renames a managed package on disk. The package directory is renamed
    /// atomically; identity is `projectID`, so nothing inside changes. Returns the
    /// new URL, or nil when the URL is not a managed package. A no-op when the
    /// name is unchanged.
    @discardableResult
    func renameProject(at url: URL, to newName: String) throws -> URL? {
        let projectURL = url.standardizedFileURL
        // The move takes the project's lock, so an in-flight publish finishes
        // first and a later one sees that the package is no longer there.
        return try Self.serialized(onProjectAt: projectURL) {
            try renameProjectLocked(at: projectURL, to: newName)
        }
    }

    private func renameProjectLocked(at projectURL: URL, to newName: String) throws -> URL? {
        guard isManagedProjectURL(projectURL),
              fileManager.fileExists(atPath: projectURL.path) else {
            return nil
        }
        let oldStem = projectURL.deletingPathExtension().lastPathComponent
        let requestedStem = safeFilenameStem(normalizedProjectName(newName))
        guard requestedStem != oldStem else { return projectURL }
        let newStem = uniqueProjectStem(preferred: requestedStem)
        let destinationURL = packageURL(forStem: newStem)
        let renamedProjectID = (try? FinalierPackage(url: projectURL).readManifest())?.projectID
        try fileManager.moveItem(at: projectURL, to: destinationURL)
        if let renamedProjectID {
            FinalierProjectPaths.relocateWorkingSet(
                projectID: renamedProjectID, from: projectURL, to: destinationURL
            )
        }
        return destinationURL
    }

    func projectBrowserMemo(for url: URL) -> String? {
        guard let memo = FinalierProjectStore.lightHead(of: url.standardizedFileURL)?.memo else {
            return nil
        }
        let normalized = normalizedProjectMemo(memo)
        return normalized.isEmpty ? nil : normalized
    }

    /// Renames and sets the browser memo. The memo is part of the package's
    /// `settings.json`, so changing it publishes one new generation.
    @discardableResult
    func editProject(at url: URL, title: String, memo: String) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL) else { return nil }
        // Rename, memo generation and rollback are one step under the lock.
        return try Self.serialized(onProjectAt: projectURL) {
            try editProjectLocked(at: projectURL, title: title, memo: memo)
        }
    }

    private func editProjectLocked(at projectURL: URL, title: String, memo: String) throws -> URL? {
        let editedProjectID = (try? FinalierPackage(url: projectURL).readManifest())?.projectID
        guard let editedURL = try renameProject(at: projectURL, to: title) else { return nil }
        do {
            try FinalierProjectStore.updateBrowserMemo(
                of: editedURL,
                to: normalizedProjectMemo(memo)
            )
        } catch {
            if editedURL != projectURL {
                try? fileManager.moveItem(at: editedURL, to: projectURL)
                // The working set followed the rename; bring it back as well.
                if let editedProjectID {
                    FinalierProjectPaths.relocateWorkingSet(
                        projectID: editedProjectID, from: editedURL, to: projectURL
                    )
                }
            }
            throw error
        }
        return editedURL
    }

    private func normalizedProjectMemo(_ memo: String) -> String {
        let lineNormalized = memo.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return String(lineNormalized.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
    }

    /// Duplicates a managed package into an independent package (new `projectID`,
    /// head generation only). Source media stays an external reference unless it
    /// is managed inside the package, in which case it is copied.
    @discardableResult
    func duplicateProject(at url: URL) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL),
              fileManager.fileExists(atPath: projectURL.path) else {
            return nil
        }
        let oldStem = projectURL.deletingPathExtension().lastPathComponent
        let newStem = uniqueProjectStem(preferred: safeFilenameStem("\(oldStem) copy"))
        return try FinalierProjectStore.copyPackage(
            from: projectURL,
            to: packageURL(forStem: newStem)
        )
    }

    // MARK: Names

    private func packageURL(forStem stem: String) -> URL {
        projectDirectoryURL
            .appendingPathComponent("\(stem).\(FinalierProjectPaths.packageExtension)", isDirectory: true)
            .standardizedFileURL
    }

    /// A package name that does not collide with an existing package.
    func uniqueProjectStem(preferred: String) -> String {
        var candidate = preferred
        var suffix = 1
        while stemIsTaken(candidate) {
            candidate = "\(preferred)_\(suffix)"
            suffix += 1
        }
        return candidate
    }

    private func stemIsTaken(_ stem: String) -> Bool {
        fileManager.fileExists(atPath: packageURL(forStem: stem).path)
    }

    /// New native projects are `.finalier` packages directly in the project
    /// directory; source videos remain external bookmarked references.
    func newFinalierProjectURL(projectName: String) -> URL {
        packageURL(
            forStem: uniqueProjectStem(preferred: safeFilenameStem(normalizedProjectName(projectName)))
        )
    }

    private func normalizedProjectName(_ name: String) -> String {
        nonEmpty(name) ?? "Untitled Project"
    }

    private func safeFilenameStem(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let sanitized = value
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return nonEmpty(sanitized) ?? "Untitled Project"
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
