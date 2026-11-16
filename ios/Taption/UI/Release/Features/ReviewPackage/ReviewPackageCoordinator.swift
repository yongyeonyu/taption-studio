import Combine
import Foundation
import TaptionFileSupportKit

/// Owns the Review Package popup (`REVPKG1104`): the content choice, the
/// save-then-build export, share clean-up, and the untrusted comments import.
/// Building, decoding and persistence live in `Core/Common/Review/`; the model
/// only supplies the snapshot, the save hook, the media list and the log.
@MainActor
final class ReviewPackageCoordinator: ObservableObject {
    /// The in-memory document after the save, read on the main actor.
    struct Snapshot: Sendable {
        let projectName: String
        let fps: Double
        let segments: [SubtitleSegment]
        let findings: [UUID: [SubtitleLintFinding]]
    }

    struct Dependencies {
        /// Saves the open project; returns the package the save landed in
        /// (different for a project opened from outside the library) or nil when
        /// the save was refused.
        var saveBeforeExport: @MainActor (URL) async -> URL?
        var snapshot: @MainActor () -> Snapshot?
        /// Media the timeline still references, resolved to readable files.
        var mediaFiles: @Sendable (URL) async -> [ReviewPackageMediaFile]
        var log: @MainActor (String, [String: AutomationLogValue]) -> Void
        var store: ReviewCommentStore
        var exportDirectoryURL: URL
        var now: @Sendable () -> Date

        init(
            saveBeforeExport: @escaping @MainActor (URL) async -> URL? = { $0 },
            snapshot: @escaping @MainActor () -> Snapshot? = { nil },
            mediaFiles: @escaping @Sendable (URL) async -> [ReviewPackageMediaFile] = { _ in [] },
            log: @escaping @MainActor (String, [String: AutomationLogValue]) -> Void = { _, _ in },
            store: ReviewCommentStore = .shared,
            exportDirectoryURL: URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("ReviewPackageExport", isDirectory: true),
            now: @escaping @Sendable () -> Date = { Date() }
        ) {
            self.saveBeforeExport = saveBeforeExport
            self.snapshot = snapshot
            self.mediaFiles = mediaFiles
            self.log = log
            self.store = store
            self.exportDirectoryURL = exportDirectoryURL
            self.now = now
        }
    }

    @Published private(set) var state: ReviewPackageState?
    var dependencies: Dependencies

    private var mediaToken = UUID()

    init(dependencies: Dependencies = Dependencies()) {
        self.dependencies = dependencies
    }

    // MARK: Presentation

    /// Publishes the popup synchronously. `emptyMessage` names why no project can
    /// be exported (no saved package, Help practice); `projectID` comes from the
    /// saved package manifest.
    func present(packageURL: URL?, projectID: UUID?, emptyMessage: String? = nil) {
        guard state == nil || state?.isWorking != true else { return }
        guard let packageURL, let projectID else {
            var empty = ReviewPackageState()
            empty.message = emptyMessage ?? AppUIStrings.reviewPackageNoProjectMessage
            state = empty
            return
        }
        var fresh = ReviewPackageState()
        fresh.packageURL = packageURL
        fresh.projectID = projectID
        state = fresh
        refreshComments()
        refreshMedia()
    }

    func dismiss() {
        guard state?.isWorking != true else { return }
        mediaToken = UUID()
        state = nil
        dependencies.log("review_package_dismissed", [:])
    }

    func setIncludesCaptions(_ value: Bool) {
        guard var current = state, !current.isWorking else { return }
        current.options.includesCaptions = value
        state = current
    }

    func setIncludesMedia(_ value: Bool) {
        guard var current = state, !current.isWorking else { return }
        current.options.includesMedia = value
        state = current
    }

    /// Lists what a media export would copy, so the statement can name the
    /// count and size before the owner chooses.
    func refreshMedia() {
        guard var current = state, let packageURL = current.packageURL else { return }
        current.isLoadingMedia = true
        state = current
        let token = UUID()
        mediaToken = token
        let list = dependencies.mediaFiles
        Task { [weak self] in
            let files = await list(packageURL)
            guard let self, self.mediaToken == token, var live = self.state, live.packageURL == packageURL else { return }
            live.isLoadingMedia = false
            live.media = files
            self.state = live
        }
    }

    // MARK: Export

    /// Save first (the package equals the saved document), then build from the
    /// in-memory snapshot off the main actor and hand the file to the share
    /// sheet. A refused save exports nothing.
    func export(copy: ReviewPackageCopy) {
        // Only real work blocks export; the media listing is advisory and the
        // export reads the media list itself when it needs it.
        guard var current = state, !current.isWorking, let packageURL = current.packageURL, current.shareItem == nil else { return }
        current.isWorking = true
        current.workingMessage = AppUIStrings.reviewPackageSavingMessage
        current.message = nil
        current.messageReplacements = [:]
        state = current
        let options = current.options
        Task { [weak self] in
            guard let self else { return }
            let savedURL = await self.dependencies.saveBeforeExport(packageURL)
            guard var live = self.state else { return }
            guard let savedURL else {
                live.isWorking = false
                live.workingMessage = nil
                live.message = AppUIStrings.reviewPackageSaveFailedMessage
                self.state = live
                self.dependencies.log("review_package_save_refused", [:])
                return
            }
            let projectID = FinalierProjectPaths.projectID(for: savedURL)
            live.packageURL = savedURL
            live.projectID = projectID
            live.workingMessage = AppUIStrings.reviewPackageBuildingMessage
            self.state = live
            guard let snapshot = self.dependencies.snapshot() else {
                self.finishExport(.failure(ReviewPackageBuildError.noDocument), options: options)
                return
            }
            let media = options.includesMedia ? await self.dependencies.mediaFiles(savedURL) : []
            let source = ReviewPackageSource(
                projectID: projectID,
                projectName: snapshot.projectName,
                fps: snapshot.fps,
                segments: snapshot.segments,
                findings: snapshot.findings,
                media: media
            )
            let directory = self.dependencies.exportDirectoryURL.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let now = self.dependencies.now()
            let result = await Task.detached(priority: .userInitiated) {
                Result {
                    let document = ReviewPackageBuilder.makeDocument(source: source, options: options, copy: copy, now: now)
                    let url = try ReviewPackageBuilder.write(document, media: media, options: options, to: directory)
                    return (url, document.cues.count, media.count)
                }
            }.value
            self.finishExport(result, options: options)
        }
    }

    private func finishExport(_ result: Result<(URL, Int, Int), Error>, options: ReviewPackageOptions) {
        guard var live = state else { return }
        live.isWorking = false
        live.workingMessage = nil
        switch result {
        case .success(let (url, cueCount, mediaCount)):
            live.shareItem = ReviewPackageShareItem(fileURL: url)
            live.message = AppUIStrings.reviewPackageExportedTemplate
            live.messageReplacements = ["{file}": url.lastPathComponent]
            state = live
            dependencies.log("review_package_exported", [
                "cues": .int(cueCount),
                "includes_captions": .bool(options.includesCaptions),
                "includes_media": .bool(options.includesMedia),
                "media_files": .int(mediaCount),
                "zip": .bool(url.pathExtension == "zip")
            ])
        case .failure(let error):
            (live.message, live.messageReplacements) = Self.exportFailureMessage(error)
            state = live
            dependencies.log("review_package_export_failed", ["reason": .string(String(describing: error))])
        }
    }

    static func exportFailureMessage(_ error: Error) -> (String, [String: String]) {
        if let buildError = error as? ReviewPackageBuildError {
            switch buildError {
            case .mediaUnreadable(let name):
                return (AppUIStrings.reviewPackageMediaUnreadableTemplate, ["{name}": name])
            case .insufficientSpace(let neededBytes):
                return (AppUIStrings.reviewPackageInsufficientSpaceTemplate, [
                    "{size}": ByteCountFormatter.string(fromByteCount: neededBytes, countStyle: .file)
                ])
            case .zipFailed(let reason):
                return (AppUIStrings.reviewPackageZipFailedTemplate, ["{reason}": reason])
            case .noDocument:
                return (AppUIStrings.reviewPackageNoProjectMessage, [:])
            }
        }
        if error is CancellationError { return (AppUIStrings.reviewPackageExportCancelledMessage, [:]) }
        return (AppUIStrings.reviewPackageExportFailedTemplate, ["{reason}": error.localizedDescription])
    }

    /// The share sheet closed: the temporary file goes away, like
    /// `DiagnosticsLogPackageShareItem(removesFileAfterSharing:)`.
    func shareFinished() {
        guard var current = state, let item = current.shareItem else { return }
        current.shareItem = nil
        state = current
        let folder = item.fileURL.deletingLastPathComponent()
        Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: folder)
        }
        dependencies.log("review_package_share_finished", [:])
    }

    // MARK: Comments

    func requestImport() {
        guard var current = state, current.hasProject, !current.isWorking else { return }
        current.isImportPickerPresented = true
        current.message = nil
        current.messageReplacements = [:]
        state = current
    }

    func importPickerDismissed() {
        guard var current = state else { return }
        current.isImportPickerPresented = false
        state = current
    }

    /// Untrusted file from the Files picker. Decoded and validated in
    /// `ReviewCommentCodec`; stored only when the project matches; the document
    /// is never touched.
    func importComments(from url: URL) {
        guard var current = state, let projectID = current.projectID, !current.isWorking else { return }
        current.isImportPickerPresented = false
        current.isWorking = true
        current.workingMessage = nil
        state = current
        let store = dependencies.store
        let now = dependencies.now()
        Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { () -> Result<ReviewCommentImport, Error> in
                let didAccess = url.startAccessingSecurityScopedResource()
                defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
                return Result {
                    let data = try TaptionBoundedFileReader.read(at: url, maximumBytes: ReviewCommentCodec.maximumBytes)
                    let file = try ReviewCommentCodec.decode(data, expectedProjectID: projectID)
                    let anImport = ReviewCommentImport(
                        id: UUID(), importedAt: now, packageID: file.packageID, reviewer: file.reviewer,
                        rejectedCount: file.rejectedCount, comments: file.comments
                    )
                    try store.append(anImport, projectID: projectID)
                    return anImport
                }
            }.value
            guard let self, var live = self.state, live.projectID == projectID else { return }
            live.isWorking = false
            switch outcome {
            case .success(let anImport):
                live.message = AppUIStrings.reviewPackageImportSummaryTemplate
                live.messageReplacements = [
                    "{accepted}": String(anImport.comments.count),
                    "{rejected}": String(anImport.rejectedCount)
                ]
                self.state = live
                self.dependencies.log("review_package_comments_imported", [
                    "accepted": .int(anImport.comments.count),
                    "rejected": .int(anImport.rejectedCount)
                ])
                self.refreshComments()
            case .failure(let error):
                (live.message, live.messageReplacements) = Self.importFailureMessage(error)
                self.state = live
                self.dependencies.log("review_package_comments_import_refused", [
                    "reason": .string(String(describing: error))
                ])
            }
        }
    }

    static func importFailureMessage(_ error: Error) -> (String, [String: String]) {
        if let decodeError = error as? ReviewCommentDecodeError {
            switch decodeError {
            case .wrongProject: return (AppUIStrings.reviewPackageImportWrongProject, [:])
            case .tooLarge: return (AppUIStrings.reviewPackageImportTooLarge, [:])
            case .newerVersion: return (AppUIStrings.reviewPackageImportNewer, [:])
            case .malformed, .foreignFormat: return (AppUIStrings.reviewPackageImportMalformed, [:])
            }
        }
        if let storeError = error as? ReviewCommentStoreError, case .newerLibraryOnDisk = storeError {
            return (AppUIStrings.reviewPackageImportNewer, [:])
        }
        if let readError = error as? TaptionBoundedFileReader.ReadError, readError == .exceedsLimit {
            return (AppUIStrings.reviewPackageImportTooLarge, [:])
        }
        return (AppUIStrings.reviewPackageImportStoreFailedTemplate, ["{reason}": error.localizedDescription])
    }

    /// Recomputes every stored comment's status against the live document.
    func refreshComments() {
        guard var current = state, let projectID = current.projectID else { return }
        let library = dependencies.store.load(projectID: projectID)
        guard let snapshot = dependencies.snapshot() else {
            current.comments = []
            state = current
            return
        }
        current.comments = library.imports.flatMap { anImport in
            ReviewCommentReconciler.records(
                comments: anImport.comments,
                reviewer: anImport.reviewer,
                importedAt: anImport.importedAt,
                projectID: projectID,
                segments: snapshot.segments,
                fps: snapshot.fps
            )
        }
        .sorted { lhs, rhs in
            let l = lhs.displayStartFrame ?? Int.max, r = rhs.displayStartFrame ?? Int.max
            if l != r { return l < r }
            return lhs.importedAt < rhs.importedAt
        }
        state = current
    }

    func removeAllComments() {
        guard var current = state, let projectID = current.projectID, !current.isWorking else { return }
        do {
            try dependencies.store.removeAll(projectID: projectID)
            current.comments = []
            current.message = AppUIStrings.reviewPackageCommentsRemovedMessage
            current.messageReplacements = [:]
            dependencies.log("review_package_comments_removed", [:])
        } catch {
            (current.message, current.messageReplacements) = Self.importFailureMessage(error)
        }
        state = current
    }
}

extension ReviewPackageCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \ReviewPackageCoordinator.state,
            \ReviewPackageCoordinator._state
        ]
    }
}
