import Combine
import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit

/// Owns the Media Manager's state machine (`MEDMGR1104`): listing, compare-then-
/// relink, cancellable copy into the project and confirmed reference removal.
/// Every write reuses `FinalierProjectStore+Media`; this type never edits the
/// package itself. `ContentViewModel` only constructs it, hands it the probe and
/// the reopen hook, and routes the Project menu intent.
@MainActor
final class FinalierMediaManagerCoordinator: ObservableObject {
    struct Dependencies {
        /// AVFoundation probe in the app; a fixed value in tests.
        var probe: @Sendable (URL) async -> FinalierMediaProbe?
        /// Reopens the loaded project after a generation changed `media.json`.
        var projectChanged: @MainActor (URL) -> Void
        var log: @MainActor (String, [String: AutomationLogValue]) -> Void
        /// Every change reopens the project from its package, which would discard
        /// edits still in memory. Returns the package the save landed in, which
        /// differs for a project opened from outside the library; nil refuses the
        /// change with nothing written.
        var saveBeforeChange: @MainActor (URL) async -> URL?

        init(
            probe: @escaping @Sendable (URL) async -> FinalierMediaProbe? = { _ in nil },
            projectChanged: @escaping @MainActor (URL) -> Void = { _ in },
            log: @escaping @MainActor (String, [String: AutomationLogValue]) -> Void = { _, _ in },
            saveBeforeChange: @escaping @MainActor (URL) async -> URL? = { $0 }
        ) {
            self.probe = probe
            self.projectChanged = projectChanged
            self.log = log
            self.saveBeforeChange = saveBeforeChange
        }
    }

    @Published private(set) var state: FinalierMediaManagerState?
    var dependencies: Dependencies

    private var copyHandle: Task<Result<FinalierSaveOutcome, Error>, Never>?
    private var pendingRelinkAccess: (url: URL, didAccess: Bool)?
    private var refreshToken = UUID()

    init(dependencies: Dependencies = Dependencies()) {
        self.dependencies = dependencies
    }

    // MARK: Presentation

    /// Publishes the popup synchronously; the listing is read afterwards.
    func present(packageURL: URL?, copyMedia: Bool = false) {
        guard state == nil || state?.isWorking != true else { return }
        guard let packageURL else {
            state = FinalierMediaManagerState(packageURL: nil, message: AppUIStrings.finalierMediaManagerNoProjectMessage)
            return
        }
        var fresh = FinalierMediaManagerState(packageURL: packageURL)
        fresh.isLoading = true
        state = fresh
        refresh(copyMedia: copyMedia)
    }

    func dismiss() {
        guard state?.isWorking != true else { return }
        releasePendingRelinkAccess()
        refreshToken = UUID()
        state = nil
        dependencies.log("finalier_media_manager_dismissed", [:])
    }

    /// Re-reads the saved head: records, resolution, timeline references.
    func refresh() { refresh(copyMedia: false) }

    private func refresh(copyMedia: Bool) {
        guard var current = state, let packageURL = current.packageURL else { return }
        current.isLoading = true
        state = current
        let token = UUID()
        refreshToken = token
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try FinalierProjectStore.open(url: packageURL, materializesWorkingSet: false) }
            }.value
            guard let self, self.refreshToken == token, var live = self.state,
                  live.packageURL == packageURL
            else { return }
            live.isLoading = false
            switch result {
            case .success(let opened):
                live.items = Self.items(from: opened)
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
            }
            self.state = live
            if copyMedia, case .success = result { self.copyIntoProject() }
        }
    }

    nonisolated static func items(from opened: FinalierOpenedProject) -> [FinalierMediaManagerItem] {
        let referenced = FinalierMediaInventory.referencedMediaIDs(clips: opened.decoded.timeline.clips)
        return opened.decoded.mediaCatalog.records.map { record in
            let key = record.mediaID.uuidString.lowercased()
            return FinalierMediaManagerItem(
                record: record,
                isResolved: !opened.unresolvedMediaIDs.contains(key),
                isReferenced: referenced.contains(key),
                resolvedPath: opened.mediaURLByID[key]?.path
            )
        }
    }

    // MARK: Relink

    /// Compares the chosen file with the record. A clean match relinks at once;
    /// a rejected one only reports; anything that warned waits for
    /// `confirmPendingRelink()`. The security scope stays open until the relink
    /// ran or the user chose another file.
    func beginRelink(mediaID: UUID, candidate: URL) {
        guard var current = state, !current.isBusy, let packageURL = current.packageURL,
              let item = current.items.first(where: { $0.mediaID == mediaID })
        else { return }
        releasePendingRelinkAccess()
        pendingRelinkAccess = (candidate, candidate.startAccessingSecurityScopedResource())
        current.pendingRelink = nil
        current.message = nil
        current.messageReplacements = [:]
        current.isWorking = true
        current.canCancelWork = false
        current.workingMessage = AppUIStrings.finalierMediaManagerLoadingMessage
        state = current
        let probe = dependencies.probe
        Task { [weak self] in
            let probed = await probe(candidate)
            let comparison = await Task.detached(priority: .userInitiated) {
                Self.compare(packageURL: packageURL, mediaID: mediaID, candidate: candidate, probe: probed)
            }.value
            guard let self, var live = self.state, live.packageURL == packageURL else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch comparison {
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
                self.state = live
                self.releasePendingRelinkAccess()
            case .success(let compared):
                switch compared.verdict {
                case .rejected(let error):
                    (live.message, live.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
                    self.state = live
                    self.releasePendingRelinkAccess()
                    self.dependencies.log("finalier_media_manager_relink_rejected", [
                        "media_id": .string(mediaID.uuidString.lowercased()),
                        "reason": .string(String(describing: error))
                    ])
                case .needsConfirmation:
                    live.pendingRelink = FinalierMediaManagerPendingRelink(
                        mediaID: mediaID, fileName: item.fileName, candidateURL: candidate, comparison: compared
                    )
                    self.state = live
                case .clean:
                    self.state = live
                    await self.performRelink(mediaID: mediaID, candidate: candidate, probe: probed)
                }
            }
        }
    }

    nonisolated private static func compare(
        packageURL: URL, mediaID: UUID, candidate: URL, probe: FinalierMediaProbe?
    ) -> Result<FinalierMediaRelinkComparison, Error> {
        Result {
            let url = candidate.standardizedFileURL
            let fileManager = FileManager.default
            guard fileManager.fileExists(atPath: url.path) else {
                throw FinalierMediaRelinkError.fileMissing(url.lastPathComponent)
            }
            guard let record = FinalierProjectStore.lightHead(of: packageURL)?.catalog?.records
                .first(where: { $0.mediaID == mediaID })
            else { throw FinalierMediaRelinkError.recordNotFound(mediaID) }
            let size = ((try fileManager.attributesOfItem(atPath: url.path))[.size] as? NSNumber)?.int64Value ?? 0
            return FinalierMediaRelinkComparison.compare(
                record: record,
                candidateFileName: url.lastPathComponent,
                candidateByteSize: size,
                candidateFingerprint: FinalierMediaCatalogBuilder.fingerprint(at: url, size: size),
                probe: probe
            )
        }
    }

    func confirmPendingRelink() {
        guard let current = state, let pending = current.pendingRelink, !current.isBusy else { return }
        var live = current
        live.pendingRelink = nil
        state = live
        let probe = dependencies.probe
        Task { [weak self] in
            let probed = await probe(pending.candidateURL)
            await self?.performRelink(mediaID: pending.mediaID, candidate: pending.candidateURL, probe: probed)
        }
    }

    func cancelPendingRelink() {
        guard var current = state else { return }
        current.pendingRelink = nil
        state = current
        releasePendingRelinkAccess()
    }

    /// Holds the popup busy across the save. False leaves the reason on screen.
    /// A record's id can change when the save created a new package, so a change
    /// aimed at one record stops there and lets the user pick from the fresh list.
    private func savedBeforeChange(targetsOneRecord: Bool) async -> Bool {
        guard var current = state, let packageURL = current.packageURL else { return false }
        current.isWorking = true
        current.canCancelWork = false
        current.workingMessage = AppUIStrings.finalierMediaManagerSavingMessage
        current.message = nil
        current.messageReplacements = [:]
        state = current
        let savedURL = await dependencies.saveBeforeChange(packageURL)
        guard var live = state else { return false }
        live.isWorking = false
        live.workingMessage = nil
        guard let savedURL else {
            live.message = AppUIStrings.finalierMediaManagerSaveFailedMessage
            state = live
            dependencies.log("finalier_media_manager_save_refused", [:])
            return false
        }
        let moved = savedURL != packageURL
        live.packageURL = savedURL
        if moved, targetsOneRecord {
            live.message = AppUIStrings.finalierMediaManagerSavedAsCopyMessage
        }
        state = live
        guard moved, targetsOneRecord else { return true }
        refresh()
        return false
    }

    private func performRelink(mediaID: UUID, candidate: URL, probe: FinalierMediaProbe?) async {
        guard await savedBeforeChange(targetsOneRecord: true) else {
            releasePendingRelinkAccess()
            return
        }
        guard var current = state, let packageURL = current.packageURL, !current.isWorking else { return }
        current.isWorking = true
        current.canCancelWork = false
        current.workingMessage = AppUIStrings.finalierMediaRelinkWorkingMessage
        state = current
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                try FinalierProjectStore.relinkMedia(
                    packageURL: packageURL, mediaID: mediaID, to: candidate, probe: probe
                )
            }
        }.value
        releasePendingRelinkAccess()
        guard var live = state, live.packageURL == packageURL else { return }
        live.isWorking = false
        live.workingMessage = nil
        switch result {
        case .success(let relinked):
            live.message = AppUIStrings.finalierMediaRelinkDoneMessage
            live.messageReplacements = [:]
            state = live
            dependencies.log("finalier_media_manager_relinked", [
                "media_id": .string(mediaID.uuidString.lowercased()),
                "generation": .int(relinked.outcome.generation.sequence),
                "warnings": .int(relinked.warnings.count)
            ])
            dependencies.projectChanged(packageURL)
            refresh()
        case .failure(let error):
            (live.message, live.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
            state = live
        }
    }

    private func releasePendingRelinkAccess() {
        if let pendingRelinkAccess, pendingRelinkAccess.didAccess {
            pendingRelinkAccess.url.stopAccessingSecurityScopedResource()
        }
        pendingRelinkAccess = nil
    }

    // MARK: Copy into project

    /// Streams every resolvable linked file into the package. Cancelling stops
    /// the store before it publishes, so a cancelled copy leaves `media.json` and
    /// the originals exactly as they were.
    func copyIntoProject() {
        guard let current = state, !current.isBusy, current.packageURL != nil, copyHandle == nil else { return }
        Task { [weak self] in
            guard let self, await self.savedBeforeChange(targetsOneRecord: false) else { return }
            self.startCopy()
        }
    }

    private func startCopy() {
        guard var current = state, !current.isBusy, let packageURL = current.packageURL,
              copyHandle == nil
        else { return }
        current.isWorking = true
        current.canCancelWork = true
        current.workingMessage = AppUIStrings.finalierMediaConsolidateWorkingMessage
        current.progressCompleted = 0
        current.progressTotal = current.items.filter { $0.mode == .external && $0.isResolved }.count
        current.message = nil
        current.messageReplacements = [:]
        state = current
        let handle = Task.detached(priority: .userInitiated) { [weak self] in
            Result {
                try FinalierProjectStore.consolidateMedia(
                    packageURL: packageURL,
                    isCancelled: { Task.isCancelled },
                    progress: { completed, total in
                        Task { @MainActor [weak self] in
                            guard var live = self?.state, live.isWorking, live.canCancelWork else { return }
                            live.progressCompleted = completed
                            live.progressTotal = total
                            self?.state = live
                        }
                    }
                )
            }
        }
        copyHandle = handle
        Task { [weak self] in
            let result = await handle.value
            guard let self else { return }
            self.copyHandle = nil
            guard var live = self.state, live.packageURL == packageURL else { return }
            live.isWorking = false
            live.canCancelWork = false
            live.workingMessage = nil
            live.progressCompleted = 0
            live.progressTotal = 0
            switch result {
            case .success(let outcome):
                live.message = AppUIStrings.finalierMediaConsolidateDoneMessage
                live.messageReplacements = [:]
                self.state = live
                self.dependencies.log("finalier_media_manager_copied", [
                    "generation": .int(outcome.generation.sequence)
                ])
                self.dependencies.projectChanged(packageURL)
                self.refresh()
            case .failure(let error):
                if let packageError = error as? FinalierPackageError, case .cancelled = packageError {
                    live.message = AppUIStrings.finalierMediaManagerCopyCancelledMessage
                    live.messageReplacements = [:]
                } else {
                    (live.message, live.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
                }
                self.state = live
                self.dependencies.log("finalier_media_manager_copy_failed", [
                    "reason": .string(String(describing: error))
                ])
            }
        }
    }

    func cancelCopy() {
        copyHandle?.cancel()
    }

    // MARK: Unused references

    func requestRemoval(mediaID: UUID) {
        guard var current = state, !current.isBusy,
              let item = current.items.first(where: { $0.mediaID == mediaID }), item.canRemoveReference
        else { return }
        current.pendingRemovalMediaID = mediaID
        current.message = nil
        current.messageReplacements = [:]
        state = current
    }

    func cancelRemoval() {
        guard var current = state else { return }
        current.pendingRemovalMediaID = nil
        state = current
    }

    /// Drops only the project's reference through the store; the source file on
    /// disk is never touched, and a managed copy is refused by the store.
    func confirmRemoval() {
        guard var current = state, !current.isBusy, current.packageURL != nil,
              let mediaID = current.pendingRemovalMediaID
        else { return }
        current.pendingRemovalMediaID = nil
        state = current
        Task { [weak self] in
            guard let self, await self.savedBeforeChange(targetsOneRecord: true),
                  var working = self.state, let packageURL = working.packageURL
            else { return }
            working.isWorking = true
            working.canCancelWork = false
            working.workingMessage = AppUIStrings.finalierMediaManagerLoadingMessage
            self.state = working
            let result = await Task.detached(priority: .userInitiated) {
                Result {
                    try FinalierProjectStore.removeUnreferencedMediaRecords(
                        packageURL: packageURL, mediaIDs: [mediaID]
                    )
                }
            }.value
            guard var live = self.state, live.packageURL == packageURL else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch result {
            case .failure(FinalierMediaRelinkError.recordNotFound(mediaID)):
                // The save just dropped this unused external record itself.
                live.message = AppUIStrings.finalierMediaManagerRemovedMessage
                live.messageReplacements = [:]
                self.state = live
                self.refresh()
            case .success(let outcome):
                live.message = AppUIStrings.finalierMediaManagerRemovedMessage
                live.messageReplacements = [:]
                self.state = live
                self.dependencies.log("finalier_media_manager_reference_removed", [
                    "media_id": .string(mediaID.uuidString.lowercased()),
                    "generation": .int(outcome.generation.sequence)
                ])
                self.dependencies.projectChanged(packageURL)
                self.refresh()
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.finalierMediaRelinkFailure(error)
                self.state = live
            }
        }
    }
}

extension FinalierMediaManagerCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \FinalierMediaManagerCoordinator.state,
            \FinalierMediaManagerCoordinator._state
        ]
    }
}
