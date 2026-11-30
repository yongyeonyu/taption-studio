import AVFoundation
import TaptionCoreEngine
import TaptionFileSupportKit
import Combine
import Foundation
import Photos
import UIKit

@MainActor
final class BatchCaptionQueueCoordinator: ObservableObject {
    typealias Checkpoint = @MainActor (BatchCaptionQueueItem) async throws -> Void
    typealias Runner = @MainActor (BatchCaptionQueueJob, BatchCaptionQueueItem, @escaping Checkpoint) async throws -> BatchCaptionQueueItem

    @Published private(set) var job = BatchCaptionQueueJob() { didSet { refreshSummary() } }
    @Published private(set) var activeItemID: UUID? { didSet { refreshSummary() } }
    @Published private(set) var progress: Double = 0
    @Published private(set) var activity: BatchCaptionQueueActivity?

    var activityContext: BatchCaptionQueueActivity.Context? {
        guard let activeItemID, let generation, let itemAttemptID else { return nil }
        return .init(jobID: job.id, itemID: activeItemID, executionID: generation, attemptID: itemAttemptID)
    }

    func reportActivity(_ operation: BatchCaptionQueueActivity.Operation,
                        context: BatchCaptionQueueActivity.Context,
                        range: RecognitionTimeRange? = nil, fraction: Double? = nil,
                        concurrentCutFraction: Double? = nil) {
        guard context == activityContext, isPanelVisible else { return }
        var next: BatchCaptionQueueActivity
        if let current = activity, current.context == context { next = current }
        else {
            guard let index = job.items.firstIndex(where: { $0.id == context.itemID }) else { return }
            next = .init(context: context, filename: job.items[index].displayName,
                position: index + 1, total: job.items.count, operation: operation)
        }
        next.operation = operation
        next.range = BatchCaptionQueueActivity.validRange(range)
        next.percent = BatchCaptionQueueActivity.progressPercent(fraction)
        next.concurrentCutPercent = BatchCaptionQueueActivity.progressPercent(concurrentCutFraction)
        if next != activity { activity = next }
    }
    @Published private(set) var estimatedRemainingSeconds: Double?
    @Published private(set) var isStopping = false
    @Published private(set) var isPanelDismissed = false
    @Published var isCollapsed = false
    @Published var isImportMenuPresented = false
    @Published var isSourceMenuPresented = false
    @Published var isOutputMenuPresented = false
    @Published var isPhotosPickerPresented = false
    @Published var pickerPurpose: PickerPurpose?
    @Published var message: String?
    @Published var requestedFolderURL: URL?
    @Published private(set) var pendingDuplicateAddition: DuplicateAddition?
    @Published var isDuplicateConfirmationPresented = false
    @Published private(set) var pendingExtensionSelection: ExtensionSelection?
    @Published var isExtensionSelectionPresented = false
    @Published private(set) var isImporting = false
    @Published var isProjectFolderCreationPresented = false
    private var selectedExtensionItems: [BatchCaptionQueueItem]?
    private let subtitleProjectDirectoryURL: URL
    private struct PendingProjectFolderStart {
        let jobID: UUID
        let dismissalID: UUID
        let settings: BatchCaptionQueueSettings
        let retryFailed: Bool
        let selectedItemIDs: Set<UUID>?
        let trace: ProjectOperationTrace?
        var regenerationInputs: [BatchCaptionQueueSubtitleRegenerationInput] = []
        /// The completed card a reanalysis demoted before this start was admitted.
        var restartOriginal: BatchCaptionQueueItem?
    }
    private var pendingProjectFolderStart: PendingProjectFolderStart?
    /// The admitted run's item selection, kept for in-process automatic resume
    /// (cold recovery never resumes on its own). Nil means the whole queue.
    private var runSelection: (jobID: UUID, itemIDs: Set<UUID>)?
    private var resumeSelection: Set<UUID>? {
        runSelection?.jobID == job.id ? runSelection?.itemIDs : nil
    }

    struct ExtensionSelection: Identifiable {
        let id = UUID()
        let jobID: UUID
        let items: [BatchCaptionQueueItem]
        let conflicts: [BatchCaptionQueueSourceResolver.ExtensionConflict]
        let trace: ProjectOperationTrace
    }

    struct DuplicateAddition: Identifiable {
        let id = UUID()
        let jobID: UUID
        let items: [BatchCaptionQueueItem]
        let duplicateNames: [String]
        let trace: ProjectOperationTrace
    }

    enum PickerPurpose: String, Identifiable {
        case files, folder, photosOutput, grantFolder, collectionFolder, unifiedFolder, cutOutputFolder, queueOutputFolder
        var id: String { rawValue }
    }

    let store: BatchCaptionQueueStore
    let outputRun = BatchCaptionQueueRunCoordinator()
    var runner: Runner?
    var cancelProcessing: () -> Void = {}
    var cancelForegroundPreview: () -> Void = {}
    var onStart: (Bool) -> Void = { _ in }
    var canBeginProcessing: () -> Bool = { true }
    var latestSettings: (() -> BatchCaptionQueueSettings)?
    var onOpenItem: (BatchCaptionQueueItem) -> Void = { _ in }
    var onRestartItem: (BatchCaptionQueueItem) -> Void = { _ in }
    var onExportCuts: (CollectionCutExportCoordinator.Scope) -> Void = { _ in }
    var onExportOutput: (CollectionQueueOutputCoordinator.Request) -> Void = { _ in }
    var onExportCutPhotos: (CollectionCutExportCoordinator.Scope) -> Void = { _ in }
    var prepareCollectionTransition: () async throws -> Void = {}
    var onCollectionProjectsChanged: ([RecentProjectEntry]) -> Void = { _ in }
    private var task: Task<Void, Never>?
    private var generation: UUID?
    // Cancellation revokes generation; that task still owns its cleanup.
    private var taskExecutionID: UUID?
    private var itemAttemptID: UUID?
    private var runStartedAt: Double?
    private var itemStartedAt: Double?
    private let operationLogger: AutomationLogger
    private let monotonicNow: () -> Double
    private var lastProgressPublication: Double = 0
    private var continuationLease: ContinuedAnalysisTaskLease?
    private var subscriptions = Set<AnyCancellable>()
    private var didRestore = false
    private let usesContinuationLease: Bool
    private var progressSummary = BatchCaptionQueueProgressEngineAdapter.Summary()
    var successfulCount: Int { progressSummary.successfulCount }
    var failedCount: Int { progressSummary.failedCount }
    var remainingCount: Int { progressSummary.remainingCount }
    var totalCount: Int { progressSummary.totalCount }
    var executionID: UUID? { generation }
    var canContinueWithoutBackgroundGPU: () -> Bool = { false }

    init(store: BatchCaptionQueueStore = BatchCaptionQueueStore(), usesContinuationLease: Bool = true,
         subtitleProjectDirectoryURL: URL? = nil,
         operationLogger: AutomationLogger = .shared,
         monotonicNow: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.store = store
        self.operationLogger = operationLogger
        self.usesContinuationLease = usesContinuationLease
        self.monotonicNow = monotonicNow
        self.subtitleProjectDirectoryURL = subtitleProjectDirectoryURL ?? LocalAISSProjectStore.defaultProjectDirectoryURL()
        outputRun.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .taptionContinuedAnalysisExpired)
            .sink { [weak self] _ in
                Task { @MainActor in self?.pause(systemInitiated: true, reason: .backgroundContinuationExpired) }
            }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .sink { [weak self] _ in Task { @MainActor in self?.handleMemoryWarning() } }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.handleThermalStateChange(AdaptiveResourceGovernor.shared.currentThermalState)
                }
            }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .taptionAdaptiveCacheBudgetDidChange)
            .sink { [weak self] _ in Task { @MainActor in self?.attemptSystemResume() } }
            .store(in: &subscriptions)
    }

    // MARK: System pause / automatic resume (QUE018)

    /// Owner's iPad log (2026-10-18 04:39:16): a UIKit memory warning while
    /// the editor played another video paused the running queue permanently.
    /// A system pause now records its reason and resumes once pressure clears.
    @Published private(set) var systemPauseReason: BatchCaptionQueueSystemPauseReason?
    private(set) var systemResumeAttempts = 0
    private var systemResumeChecks = 0
    private var systemPausedAt: Double?
    private var systemResumeTask: Task<Void, Never>?
    var systemResumeCooldownSeconds: Double = BatchCaptionQueueSystemPausePolicy.resumeCooldownSeconds
    var systemResumeConditions: @MainActor () -> BatchCaptionQueueSystemPausePolicy.Conditions = {
        let governor = AdaptiveResourceGovernor.shared
        return .init(cacheSheddingLevel: governor.currentBudget.cacheSheddingLevel.rawValue,
                     memoryPressureStage: AdaptiveResourceBudgetPolicy.normalizedMemoryStage(
                        governor.currentEffectiveSignals.memoryPressureStage),
                     thermalStateRawValue: governor.currentThermalState.rawValue,
                     isBackgrounded: UIApplication.shared.applicationState == .background)
    }

    func handleMemoryWarning() {
        pause(systemInitiated: true, reason: .memoryPressure)
    }

    // MARK: Heat (THM018)

    /// `.critical` does not pause the queue by itself: the governor budget and
    /// analysis checkpoints already degrade the worker. The queue pauses only
    /// when the device has stayed critical for the policy's escalation window,
    /// and resumes through the existing system-resume path once it cools.
    var thermalPauseEscalationSeconds: TimeInterval = ThermalWorkloadPolicy.criticalPauseEscalationSeconds
    private var thermalEscalationTask: Task<Void, Never>?
    private(set) var thermalCriticalSince: Double?

    func handleThermalStateChange(_ thermalState: ProcessInfo.ThermalState) {
        guard ThermalWorkloadPolicy.isDegraded(thermalState) else {
            thermalEscalationTask?.cancel()
            thermalEscalationTask = nil
            thermalCriticalSince = nil
            attemptSystemResume()
            return
        }
        guard thermalCriticalSince == nil else { return }
        thermalCriticalSince = monotonicNow()
        AutomationLogger.shared.log("caption_queue_thermal_degraded", fields: [
            "job_id": .string(job.id.uuidString),
            "pause_after_sec": .double(thermalPauseEscalationSeconds)])
        let delay = thermalPauseEscalationSeconds
        thermalEscalationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.escalateThermalPauseIfStillCritical(AdaptiveResourceGovernor.shared.currentThermalState)
        }
    }

    /// A run that starts while the device is already `.critical` receives no
    /// thermal notification, so re-arm the escalation window from the current
    /// state instead of waiting for the next state change.
    private func armThermalEscalationForNewRun() {
        let thermalState = AdaptiveResourceGovernor.shared.currentThermalState
        guard ThermalWorkloadPolicy.isDegraded(thermalState) else { return }
        thermalEscalationTask?.cancel()
        thermalEscalationTask = nil
        thermalCriticalSince = nil
        handleThermalStateChange(thermalState)
    }

    /// Separated so tests can drive the escalation without waiting.
    func escalateThermalPauseIfStillCritical(_ thermalState: ProcessInfo.ThermalState) {
        thermalEscalationTask = nil
        guard let since = thermalCriticalSince else { return }
        guard ThermalWorkloadPolicy.isDegraded(thermalState),
              monotonicNow() - since >= thermalPauseEscalationSeconds else { return }
        pause(systemInitiated: true, reason: .thermalCritical)
    }

    private func clearSystemPause(resetAttempts: Bool) {
        systemResumeTask?.cancel()
        systemResumeTask = nil
        systemPauseReason = nil
        systemPausedAt = nil
        systemResumeChecks = 0
        if resetAttempts { systemResumeAttempts = 0 }
    }

    private func scheduleSystemResumeCheck() {
        guard systemPauseReason != nil, systemResumeTask == nil,
              systemResumeChecks < BatchCaptionQueueSystemPausePolicy.resumeCheckLimit else { return }
        systemResumeChecks += 1
        let delay = max(0, systemResumeCooldownSeconds)
        systemResumeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.systemResumeTask = nil
            self.attemptSystemResume()
        }
    }

    func attemptSystemResume() {
        guard let reason = systemPauseReason else { return }
        guard task == nil, !isStopping, !isImporting, job.phase == .paused, remainingCount > 0 else {
            scheduleSystemResumeCheck()
            return
        }
        guard BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(reason, attempts: systemResumeAttempts) else {
            clearSystemPause(resetAttempts: false)
            return
        }
        if let pausedAt = systemPausedAt,
           monotonicNow() - pausedAt < systemResumeCooldownSeconds {
            scheduleSystemResumeCheck()
            return
        }
        guard BatchCaptionQueueSystemPausePolicy.canResume(reason, conditions: systemResumeConditions()) else {
            scheduleSystemResumeCheck()
            return
        }
        systemResumeAttempts += 1
        AutomationLogger.shared.log("caption_queue_system_resume", fields: [
            "job_id": .string(job.id.uuidString), "reason": .string(reason.rawValue),
            "attempt": .int(systemResumeAttempts), "status": .string("resuming")])
        clearSystemPause(resetAttempts: false)
        message = nil
        // A system resume is not a user Start: keep the frozen run settings so
        // the foreground document cannot rebase unfinished checkpoints, and
        // keep the paused run's selection.
        start(settings: job.settings, selectedItemIDs: resumeSelection)
    }

    @Published private(set) var foregroundPresentation: BatchCaptionQueueForegroundPresentation = .none
    /// The processing adapter refines the stored presentation with editor truth
    /// (worker live preview, unrelated document, home screen).
    var foregroundPresentationResolver: (@MainActor (BatchCaptionQueueForegroundPresentation) -> BatchCaptionQueueForegroundPresentation)?
    var resolvedForegroundPresentation: BatchCaptionQueueForegroundPresentation {
        foregroundPresentationResolver?(foregroundPresentation) ?? foregroundPresentation
    }
    var foregroundItemID: UUID? {
        if case .item(let id) = foregroundPresentation { return id }
        return nil
    }
    @Published private(set) var isForegroundOpening = false
    private var foregroundOpenGeneration: UUID?
    private var panelDismissalID = UUID()
    private var pendingClearJobID: UUID?

    func beginForegroundOpen(_ generation: UUID) {
        foregroundOpenGeneration = generation
        isForegroundOpening = true
    }

    func finishForegroundOpen(_ generation: UUID) {
        guard foregroundOpenGeneration == generation else { return }
        foregroundOpenGeneration = nil
        isForegroundOpening = false
    }

    func ownsForegroundOpen(_ generation: UUID) -> Bool {
        foregroundOpenGeneration == generation && !isPanelDismissed
    }

    // Queue mutation stays locked (`isDocumentLocked`); the editor lock follows
    // `BatchCaptionQueueEditLockPolicy` for the presented item only.
    var isForegroundDocumentLocked: Bool {
        BatchCaptionQueueEditLockPolicy.isLocked(presentation: resolvedForegroundPresentation,
            items: job.allItems, activeItemID: activeItemID,
            isPanelDismissed: isPanelDismissed, isForegroundOpening: isForegroundOpening,
            isOutputProcessing: outputRun.phase == .processing)
    }

    func didOpenForegroundItem(_ item: BatchCaptionQueueItem, jobID: UUID) {
        guard job.id == jobID, !isPanelDismissed,
              job.allItems.contains(where: { $0.id == item.id }) else { return }
        foregroundPresentation = .item(item.id)
        job.collectionActiveItemID = item.id
        Task { await persist() }
    }

    /// `presentsInEditor` is false when the worker runs behind a user-opened
    /// document; that document keeps its own presentation and editability.
    func followProcessingItem(_ id: UUID, jobID: UUID, presentsInEditor: Bool = true) {
        guard job.id == jobID, activeItemID == id, !isPanelDismissed else { return }
        if presentsInEditor { foregroundPresentation = .processingPreview(id) }
        else if case .processingPreview = foregroundPresentation { foregroundPresentation = .none }
    }

    func didLeaveForegroundItem() {
        foregroundPresentation = .none
    }

    var hasItems: Bool { !job.items.isEmpty }
    var isPanelVisible: Bool {
        !isPanelDismissed && (hasItems || pendingExtensionSelection != nil)
    }
    /// Editor truth for `isPanelPresentedInEditor`; without an editor (tests,
    /// before the adapter is attached) the queue is treated as on the home screen.
    var isEditorHomeScreenResolver: (@MainActor () -> Bool)?
    /// QUEPRJ1129: `isPanelVisible` narrowed to the queue's own work. Panel
    /// mounts and the Auto Caption command routing use this; queue execution,
    /// import and recovery keep using `isPanelVisible`.
    var isPanelPresentedInEditor: Bool {
        BatchCaptionQueuePanelPresentationPolicy.presentsInEditor(
            isPanelVisible: isPanelVisible,
            isHomeScreen: isEditorHomeScreenResolver?() ?? true,
            presentation: resolvedForegroundPresentation,
            isForegroundOpening: isForegroundOpening,
            hasPendingPrompt: isImporting || pendingExtensionSelection != nil
                || pendingDuplicateAddition != nil,
            isExecuting: isRunning || isStopping || task != nil || outputRun.phase == .processing)
    }
    var isRunning: Bool { task != nil && job.phase == .running }
    var isDocumentLocked: Bool {
        isStopping || isForegroundOpening || job.phase == .running || job.phase == .paused
            || outputRun.phase == .processing
    }
    private var isIdleForQueueMutation: Bool { !isDocumentLocked && task == nil && !isStopping && !isImporting }
    var canEditQueue: Bool {
        isIdleForQueueMutation && pendingDuplicateAddition == nil && pendingExtensionSelection == nil
    }
    var canStart: Bool { remainingCount > 0 && canEditQueue }
    var canResume: Bool {
        remainingCount > 0 && (job.phase == .paused || job.phase == .stopped)
            && task == nil && !isStopping && !isImporting && !isForegroundOpening
            && pendingDuplicateAddition == nil
            && pendingExtensionSelection == nil
    }
    var canStartOrResume: Bool { canStart || canResume }
    var canStartWithOutput: Bool { outputRun.canStart(queue: self) }
    func jobForCaptionRegeneration() throws -> BatchCaptionQueueJob {
        var snapshot = job
        if snapshot.collectionFolder == nil {
            var directory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: subtitleProjectDirectoryURL.path, isDirectory: &directory),
                  directory.boolValue else { throw BatchCaptionQueueError.stageFailed(BatchCaptionQueueStrings.projectFolderUnavailable) }
            snapshot.collectionFolder = .init(url: subtitleProjectDirectoryURL.appendingPathComponent(
                "FINALiERCollection-" + job.id.uuidString, isDirectory: true))
        }
        return snapshot
    }
    var canChooseCollectionFolder: Bool {
        guard canEditQueue || canResume else { return false }
        guard let reference = job.collectionFolder else { return true }
        // A folder whose bookmark no longer resolves fails every save; only
        // then may the user choose it again.
        return (try? reference.resolve()) == nil
    }
    var canRetryFailed: Bool { failedCount > 0 && canEditQueue }
    var overallProgress: Double {
        progressSummary.overallProgress(activeFraction: progress)
    }

    func canRemove(_ item: BatchCaptionQueueItem) -> Bool {
        guard !outputRun.isActive, !isStopping, !isImporting, item.id != activeItemID else { return false }
        // Completed removal only archives the card. Foreground opens and
        // duplicate admission still retain its ID, project and output proofs.
        if item.phase.isSuccessful { return true }
        return canEditQueue
    }

    var canRemoveCompleted: Bool { job.items.contains { $0.phase.isSuccessful && canRemove($0) } }
    var canRemoveAll: Bool {
        hasItems && !isImporting && !isForegroundOpening && pendingClearJobID == nil
    }

    var folderNeedingAccess: URL? {
        for item in job.items {
            guard case .file(let reference) = item.source else { continue }
            let source = ((try? reference.resolve()) ?? reference.url).resolvingSymlinksInPath()
            let parent = source.deletingLastPathComponent().standardizedFileURL
            if BatchCaptionQueueSourceResolver.folder(URL(fileURLWithPath: NSHomeDirectory()), coversSource: source) { continue }
            if !job.folderAccesses.contains(where: {
                guard let url = try? $0.resolve() else { return false }
                return BatchCaptionQueueSourceResolver.folder(url, coversSource: source)
            }) { return parent }
        }
        return nil
    }
    var elapsedSeconds: Double {
        job.elapsedSeconds + BatchCaptionQueueExecutionPolicy.elapsed(since: runStartedAt, at: monotonicNow())
    }

    func restoreIfNeeded() async {
        guard !didRestore else { return }
        didRestore = true
        let initialJob = job
        let dismissalID = panelDismissalID
        do {
            if let restored = try await store.restore(), job == initialJob,
               !hasItems, canEditQueue {
                guard panelDismissalID == dismissalID else {
                    try store.setPanelDismissed(true, for: restored.id)
                    return
                }
                isPanelDismissed = try store.isPanelDismissed(for: restored.id)
                job = restored
                try await publishCollectionProjects(restored)
            }
        } catch {
            guard job == initialJob, !hasItems, canEditQueue else { return }
            message = error.localizedDescription
        }
    }

    private func operationTrace(_ operation: String, fields: [String: AutomationLogValue] = [:]) -> ProjectOperationTrace {
        ProjectOperationTrace(operation, fields: fields.merging([
            "job_id": .string(job.id.uuidString)
        ]) { _, value in value }, logger: operationLogger)
    }

    func addFiles(_ urls: [URL], folderAccess: URL? = nil, trace: ProjectOperationTrace? = nil) async {
        let trace = trace ?? operationTrace("queue_import", fields: ["source": .string("files")])
        trace.log("import_admission", fields: ["input_count": .int(urls.count)])
        guard canEditQueue, pendingDuplicateAddition == nil else {
            trace.log("import_admission", "rejected", fields: ["reason": .string("queue_not_editable")])
            return
        }
        guard showPanel(trace: trace) else { return }
        let identity = job.id
        let dismissalID = panelDismissalID
        let newURLs = BatchCaptionQueueSourceResolver.uniqueVideoURLs(urls)
        if let folderAccess { grantFolder(folderAccess) }
        isImporting = true
        var items: [BatchCaptionQueueItem] = []
        trace.log("read_metadata", fields: ["video_count": .int(newURLs.count)])
        for (index, url) in newURLs.enumerated() {
            let itemFields: [String: AutomationLogValue] = ["filename": .string(url.lastPathComponent),
                "position": .int(index + 1), "total": .int(newURLs.count)]
            trace.log("read_item_metadata", fields: itemFields)
            let access = url.startAccessingSecurityScopedResource()
            let reference = BatchCaptionQueueAccessReference(url: url)
            var info = BatchCaptionQueueMediaInfo()
            // Cloud-only inputs stay references; preparing the active item is
            // the only path allowed to download its media.
            let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
            if values?.isUbiquitousItem != true || values?.ubiquitousItemDownloadingStatus == .current {
                if let core = await BatchCaptionQueueImportMetadata.load(from: CameraProxyVideoAsset.make(url: url)),
                   core.metadata.duration > 0 || core.metadata.resolution.width > 0 {
                    info = BatchCaptionQueueMediaInfo(duration: core.metadata.duration, fps: core.metadata.fps,
                        width: Int(core.metadata.resolution.width), height: Int(core.metadata.resolution.height))
                }
            }
            var item = BatchCaptionQueueItem(source: .file(reference), displayName: url.lastPathComponent, media: info)
            let originals = BatchCaptionQueueOriginalMediaResolver.candidateURLs(for: url, in: newURLs)
            if originals.count == 1, let original = originals.first {
                let originalAccess = original.startAccessingSecurityScopedResource()
                if let core = await BatchCaptionQueueImportMetadata.load(from: CameraProxyVideoAsset.make(url: original)) {
                    let media = BatchCaptionQueueMediaInfo(duration: core.metadata.duration, fps: core.metadata.fps,
                        width: Int(core.metadata.resolution.width), height: Int(core.metadata.resolution.height))
                    if (try? BatchCaptionQueueOriginalMediaResolver.resolve(
                        proxy: .init(url: url, duration: info.duration, fps: info.fps, width: info.width, height: info.height),
                        candidates: [.init(url: original, duration: media.duration, fps: media.fps, width: media.width, height: media.height)])) != nil {
                        item.originalSource = .init(url: original)
                        item.originalMedia = media
                    }
                }
                if originalAccess { original.stopAccessingSecurityScopedResource() }
            }
            if access { url.stopAccessingSecurityScopedResource() }
            trace.log("read_item_metadata", "ok", fields: itemFields.merging([
                "metadata_available": .bool(info.duration > 0 || info.width > 0),
                "cloud_only": .bool(values?.isUbiquitousItem == true && values?.ubiquitousItemDownloadingStatus != .current)
            ]) { _, value in value })
            items.append(item)
        }
        // A verified proxy/original link is retained on the proxy, but does
        // not choose the imported extension. Admission asks the user first.
        // Collection is complete before admission/persistence can suspend.
        // An old import must not clear a later import's lock on return.
        isImporting = false
        trace.log("read_metadata", "ok", fields: ["item_count": .int(items.count)])
        guard panelDismissalID == dismissalID else {
            trace.log("import_admission", "discarded", fields: ["reason": .string("panel_dismissed")])
            return
        }
        await offerImportedItems(items, jobID: identity, trace: trace)
    }

    func addPhotos(_ identifiers: [String]) async {
        let trace = operationTrace("queue_import", fields: ["source": .string("photos")])
        trace.log("read_metadata", fields: ["input_count": .int(identifiers.count)])
        guard canEditQueue, pendingDuplicateAddition == nil else {
            trace.log("import_admission", "rejected", fields: ["reason": .string("queue_not_editable")])
            return
        }
        guard showPanel(trace: trace) else { return }
        let identity = job.id
        var items: [BatchCaptionQueueItem] = []
        for identifier in identifiers {
            guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject,
                  asset.mediaType == .video else { continue }
            let name = PhotoLibraryVideoPlaybackPipeline.displayName(for: asset)
            guard !BatchCaptionQueueSourceResolver.isGeneratedSubtitleMovie(URL(fileURLWithPath: name)) else { continue }
            items.append(.init(source: .photos(identifier), displayName: name,
                media: .init(duration: asset.duration, width: asset.pixelWidth, height: asset.pixelHeight)))
        }
        trace.log("read_metadata", "ok", fields: ["item_count": .int(items.count)])
        await offerImportedItems(items, jobID: identity, trace: trace)
    }

    func addFolder(_ url: URL) async {
        let trace = operationTrace("queue_import", fields: ["source": .string("folder"), "folder_path": .string(url.path)])
        trace.log("folder_scan")
        guard canEditQueue, pendingDuplicateAddition == nil else {
            trace.log("import_admission", "rejected", fields: ["reason": .string("queue_not_editable")])
            return
        }
        guard showPanel(trace: trace) else { return }
        let identity = job.id
        let dismissalID = panelDismissalID
        isImporting = true
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let urls = try await Task.detached(priority: .utility) {
                try BatchCaptionQueueSourceResolver.videoURLs(in: url)
            }.value
            trace.log("folder_scan", "ok", fields: ["video_count": .int(urls.count)])
            isImporting = false
            guard job.id == identity, canEditQueue, !isPanelDismissed,
                  panelDismissalID == dismissalID else {
                trace.log("import_admission", "discarded", fields: ["reason": .string("request_superseded")])
                return
            }
            await addFiles(urls, folderAccess: url, trace: trace)
        } catch {
            trace.log("folder_scan", "failed", error: error)
            isImporting = false
            guard job.id == identity else { return }
            message = error.localizedDescription
        }
    }

    func grantFolder(_ url: URL) {
        guard !isRunning, !isStopping else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        job.folderAccesses.removeAll {
            BatchCaptionQueueSourceResolver.sameFolder((try? $0.resolve()) ?? $0.url, url)
        }
        job.folderAccesses.append(.init(url: url))
        Task { await persist() }
    }

    func setPhotosOutputFolder(_ url: URL) {
        guard !isRunning, !isStopping else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        job.photosOutputFolder = .init(url: url)
        Task { await persist() }
    }

    func setUnifiedFolder(_ url: URL) async {
        let trace = operationTrace("group_create", fields: ["folder_path": .string(url.path)])
        trace.log("folder_admission")
        guard canEditQueue else {
            trace.log("folder_admission", "rejected", fields: ["reason": .string("queue_not_editable")])
            return
        }
        var stage = "protect_editor"
        let previous = job
        let dismissalID = panelDismissalID
        let needsCollection = previous.collectionFolder == nil
        isImporting = true
        defer { isImporting = false }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            if needsCollection { try await prepareCollectionTransition() }
            guard ownsFolderSelection(previous, dismissalID: dismissalID) else {
                trace.log(stage, "discarded", fields: ["reason": .string("request_superseded")])
                return
            }
            stage = "create_group_folder"
            trace.log(stage)
            var updated = previous
            updated.folderAccesses.removeAll {
                BatchCaptionQueueSourceResolver.sameFolder((try? $0.resolve()) ?? $0.url, url)
            }
            updated.folderAccesses.append(.init(url: url))
            updated.photosOutputFolder = .init(url: url)
            if needsCollection {
                let destination = url.appendingPathComponent("FINALiERCollection-" + previous.id.uuidString)
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
                updated.collectionFolder = .init(url: destination)
            }
            let previousRequestedFolderURL = requestedFolderURL
            job = updated
            requestedFolderURL = url
            stage = "save_group"
            do { try await store.save(updated, trace: trace) }
            catch {
                if job == updated && panelDismissalID == dismissalID {
                    job = previous
                    requestedFolderURL = previousRequestedFolderURL
                }
                throw error
            }
            guard job == updated, panelDismissalID == dismissalID, !isPanelDismissed else {
                trace.log("catalog_publish", "discarded", fields: ["reason": .string("request_superseded")])
                return
            }
            stage = "catalog_publish"
            if needsCollection { try await publishCollectionProjects(updated, trace: trace) }
            if job == updated, panelDismissalID == dismissalID, !isPanelDismissed { trace.log("completed", "ok") }
        } catch {
            trace.log(stage, "failed", error: error)
            message = error.localizedDescription
        }
    }

    func remove(_ id: UUID) {
        guard let item = job.items.first(where: { $0.id == id }), canRemove(item) else { return }
        if !item.phase.isSuccessful {
            // Durable before publication: a failed or late save cannot restore it.
            do { try store.recordRemovedItems([id], for: job.id) }
            catch { message = error.localizedDescription; return }
        }
        var updated = job
        if item.phase.isSuccessful { updated.archivedItems = (updated.archivedItems ?? []) + [item] }
        updated.items.removeAll { $0.id == id }
        if updated.collectionActiveItemID == id && !item.phase.isSuccessful { updated.collectionActiveItemID = nil }
        job = updated
        Task { await persist() }
    }

    func removeCompleted() {
        let completed = job.items.filter { $0.phase.isSuccessful && canRemove($0) }
        guard !completed.isEmpty else { return }
        let ids = Set(completed.map(\.id))
        var updated = job
        updated.archivedItems = (updated.archivedItems ?? []) + completed
        updated.items.removeAll { ids.contains($0.id) }
        job = updated
        Task { await persist() }
    }

    func move(_ id: UUID, by offset: Int) {
        guard canEditQueue, let index = job.items.firstIndex(where: { $0.id == id }) else { return }
        let destination = min(job.items.count - 1, max(0, index + offset))
        guard index != destination else { return }
        let item = job.items.remove(at: index)
        job.items.insert(item, at: destination)
        Task { await persist() }
    }

    func removeAll() {
        guard canRemoveAll else { return }
        pendingClearJobID = job.id
        cancelDuplicateAddition()
        cancelExtensionSelection()
        stop()
        if task == nil, !isStopping { clear() }
    }

    func clear() {
        guard !isDocumentLocked, !isStopping else { return }
        cancelProjectFolderCreation()
        let previous = job
        let ownsCleanup = pendingClearJobID == previous.id
        var fresh = BatchCaptionQueueJob()
        fresh.folderAccesses = previous.folderAccesses
        fresh.photosOutputFolder = previous.photosOutputFolder
        let empty = fresh
        job = empty
        pendingClearJobID = nil
        foregroundPresentation = .none
        progress = 0
        estimatedRemainingSeconds = nil
        message = nil
        cancelDuplicateAddition()
        cancelExtensionSelection()
        if ownsCleanup { isStopping = true }
        Task {
            defer { if ownsCleanup { isStopping = false } }
            var preservationError: Error?
            do {
                // Retain the old group's projects/results before publishing
                // the empty queue. No source or artifact is deleted.
                do { try await store.save(previous) }
                catch {
                    guard ownsCleanup else { throw error }
                    // External group publication must not undo Remove All.
                    // The retained job/artifacts stay on disk, and publishing
                    // the empty local queue is still attempted independently.
                    preservationError = error
                }
                guard job.id == empty.id else { return }
                try await store.save(job)
                if let preservationError { message = preservationError.localizedDescription }
            } catch {
                if job.id == empty.id {
                    // A direct clear may already have a later import waiting
                    // or admitted. Roll back only the untouched empty queue.
                    if !ownsCleanup, job == empty, !isImporting, task == nil,
                       pendingDuplicateAddition == nil, pendingExtensionSelection == nil {
                        job = previous
                        isPanelDismissed = false
                    }
                    message = error.localizedDescription
                }
            }
        }
    }

    func requestStart(retryFailed: Bool = false) {
        guard canBeginProcessing() else { return }
        onStart(retryFailed)
    }

    func setCollectionFolder(_ selectedFolder: URL) async {
        let trace = operationTrace("group_create", fields: ["folder_path": .string(selectedFolder.path)])
        trace.log("folder_admission")
        guard canChooseCollectionFolder else {
            trace.log("folder_admission", "rejected", fields: ["reason": .string("queue_not_editable")])
            return
        }
        var stage = "protect_editor"
        let previous = job
        let dismissalID = panelDismissalID
        isImporting = true
        defer { isImporting = false }
        let accessed = selectedFolder.startAccessingSecurityScopedResource()
        defer { if accessed { selectedFolder.stopAccessingSecurityScopedResource() } }
        do {
            try await prepareCollectionTransition()
            guard ownsFolderSelection(previous, dismissalID: dismissalID) else {
                trace.log(stage, "discarded", fields: ["reason": .string("request_superseded")])
                return
            }
            stage = "create_group_folder"
            trace.log(stage)
            var updated = previous
            let destination = selectedFolder.appendingPathComponent("FINALiERCollection-" + previous.id.uuidString)
            // Capture the bookmark after the granted child directory exists.
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            updated.collectionFolder = .init(url: destination)
            job = updated
            stage = "save_group"
            do { try await store.save(updated, trace: trace) }
            catch {
                if job == updated && panelDismissalID == dismissalID { job = previous }
                throw error
            }
            guard job == updated, panelDismissalID == dismissalID, !isPanelDismissed else {
                trace.log("catalog_publish", "discarded", fields: ["reason": .string("request_superseded")])
                return
            }
            stage = "catalog_publish"
            try await publishCollectionProjects(updated, trace: trace)
            if job == updated, panelDismissalID == dismissalID, !isPanelDismissed { trace.log("completed", "ok") }
        } catch {
            trace.log(stage, "failed", error: error)
            message = error.localizedDescription
        }
    }

    private func ownsFolderSelection(_ previous: BatchCaptionQueueJob, dismissalID: UUID) -> Bool {
        job == previous && panelDismissalID == dismissalID
            && !isPanelDismissed && !isStopping && !isForegroundOpening && task == nil
    }

    func openCollection(_ url: URL, selectedItemID: UUID? = nil) async {
        guard canEditQueue else { return }
        let dismissalID = panelDismissalID
        isImporting = true
        defer { isImporting = false }
        do {
            try await prepareCollectionTransition()
            var restored = try await store.restoreCollection(from: url)
            if let selectedItemID, !restored.allItems.contains(where: { $0.id == selectedItemID && $0.canOpen }) {
                throw BatchCaptionQueueError.invalidSnapshot
            }
            // A group opens its complete set of children, including cards that
            // were hidden by Remove Completed in the previous queue session.
            restored.items = restored.allItems
            restored.archivedItems = nil
            if let selectedItemID { restored.collectionActiveItemID = selectedItemID }
            guard panelDismissalID == dismissalID else { return }
            try await store.save(restored)
            guard panelDismissalID == dismissalID else {
                try store.setPanelDismissed(true, for: restored.id)
                return
            }
            try store.setPanelDismissed(false, for: restored.id)
            job = restored
            isPanelDismissed = false
            foregroundPresentation = .none
            try await publishCollectionProjects(restored)
            guard panelDismissalID == dismissalID, !isPanelDismissed,
                  job.id == restored.id else { return }
            if let id = job.collectionActiveItemID, let item = job.allItems.first(where: { $0.id == id }), item.canOpen {
                onOpenItem(item)
            }
        } catch { message = error.localizedDescription }
    }

    func deleteCollectionProject(at manifest: URL, expectedID: UUID, childID: UUID?,
                                 trace: ProjectOperationTrace? = nil) async throws -> Bool {
        let trace = trace ?? ProjectOperationTrace("project_delete", fields: ["job_id": .string(expectedID.uuidString)])
        guard !isImporting else {
            trace.log("delete_admission", "rejected", fields: ["reason": .string("import_in_progress")])
            throw BatchCaptionQueueError.stageFailed(BatchCaptionQueueStrings.unavailable)
        }
        trace.log("drain_queue", fields: ["job_id": .string(expectedID.uuidString)])
        isImporting = true
        defer { isImporting = false }
        let ownsJob = job.id == expectedID
        if ownsJob {
            stop()
            foregroundOpenGeneration = nil
            isForegroundOpening = false
            if let execution = task { await execution.value }
            // Drain/checkpoint without recreating a missing collection before deletion.
            let alreadyDeleted = try await store.isCollectionProjectDeleted(for: expectedID)
            if !alreadyDeleted {
                try await store.save(job, publishingCollection: false)
            }
        }
        trace.log("delete_storage", fields: ["job_id": .string(expectedID.uuidString)])
        let updated = try await store.deleteCollectionProject(at: manifest, expectedID: expectedID, childID: childID, trace: trace)
        if ownsJob, job.id == expectedID {
            foregroundPresentation = .none
            if let updated {
                job = updated
            } else {
                var fresh = BatchCaptionQueueJob()
                fresh.folderAccesses = job.folderAccesses
                fresh.photosOutputFolder = job.photosOutputFolder
                job = fresh
                progress = 0
                estimatedRemainingSeconds = nil
                try await store.save(fresh)
            }
        }
        trace.log("delete_storage", "ok", fields: ["job_id": .string(expectedID.uuidString)])
        return true
    }

    func restartItem(_ id: UUID, editedProject: URL, inputProofs: [String: BatchCaptionQueueFileProof]? = nil) {
        guard canEditQueue, canBeginProcessing(),
              runner != nil, let settings = latestSettings?(), settings.project.editorInterfaceSettings.autoCaptionEnabled,
              let index = job.items.firstIndex(where: { $0.id == id }), job.items[index].canOpen,
              (job.items[index].analysisGeneration ?? 0) < Int.max,
              (job.items[index].editGeneration ?? 0) < Int.max else { return }
        let relative: String?
        if let collection = job.collectionFolder {
            guard let folder = try? collection.resolve(),
                  let path = try? BatchCaptionQueueStore.relativeProjectPath(file: editedProject, directory: folder),
                  path.hasPrefix("children/\(id.uuidString)/inputs/"), path.hasSuffix("/project.finalier"),
                  inputProofs != nil else { message = BatchCaptionQueueStrings.unavailable; return }
            relative = path
        } else { relative = nil }
        let original = job.items[index]
        if job.items[index].srtDelivered { job.items[index].replaceableSRTProof = job.items[index].srtProof }
        if job.items[index].movieDelivered { job.items[index].replaceableMovieProof = job.items[index].movieProof }
        BatchCaptionQueueProjectProofs.invalidateStageResults(in: &job.items[index])
        job.items[index].reanalysisProject = .init(url: editedProject)
        job.items[index].reanalysisInputRelativePath = relative
        job.items[index].reanalysisInputProofs = inputProofs
        job.items[index].analysisGeneration = (job.items[index].analysisGeneration ?? 0) + 1
        job.items[index].editGeneration = (job.items[index].editGeneration ?? 0) + 1
        job.items[index].artifactRevisionID = UUID()
        job.items[index].photosAssetIdentifier = nil
        job.items[index].photosDeliveryAttempted = false
        job.items[index].phase = .ready
        job.items[index].error = nil
        job.items[index].failureDetail = nil
        job.items[index].automaticRetryCount = nil
        job.items[index].automaticRetryFailure = nil
        let ownsPendingStart = pendingProjectFolderStart == nil
        start(settings: settings, selectedItemIDs: [id])
        settleRestart(original, jobID: job.id, ownsPendingStart: ownsPendingStart)
    }

    /// `start` can still refuse after the card was demoted. A refused or
    /// cancelled reanalysis leaves the completed card and its results as they were.
    private func settleRestart(_ original: BatchCaptionQueueItem, jobID: UUID, ownsPendingStart: Bool = true) {
        guard task == nil else { return }
        if ownsPendingStart, pendingProjectFolderStart != nil {
            pendingProjectFolderStart?.restartOriginal = original
            return
        }
        guard job.id == jobID, let index = job.items.firstIndex(where: { $0.id == original.id }) else { return }
        job.items[index] = original
    }

    /// Stage results produced under another settings fingerprint are stale for
    /// an unfinished item; its next attempt must run with `fingerprint`.
    private static func rebaseUnfinishedItem(_ item: inout BatchCaptionQueueItem, to fingerprint: String) {
        if item.settingsFingerprint != fingerprint {
            if item.srtDelivered { item.replaceableSRTProof = item.srtProof }
            if item.movieDelivered { item.replaceableMovieProof = item.movieProof }
            BatchCaptionQueueProjectProofs.invalidateStageResults(in: &item)
            item.automaticRetryCount = nil
            item.automaticRetryFailure = nil
            item.artifactRevisionID = UUID()
            item.photosAssetIdentifier = nil
            item.photosDeliveryAttempted = false
        }
        item.settingsFingerprint = fingerprint
    }

    /// QSET019: a successful Auto Caption menu Save while this queue owns the
    /// editor makes those settings the queue's single settings snapshot.
    /// Published synchronously on the main actor before the Save returns:
    /// every unfinished card (ready, paused, failed, and the cards a running
    /// worker has not reached) reads the new snapshot for its next attempt.
    /// Completed and archived cards keep their results and provenance; a later
    /// reanalysis captures the current settings again. The item a running
    /// worker is generating keeps the snapshot it started with.
    @discardableResult
    func adoptMenuSettings(_ settings: BatchCaptionQueueSettings) -> Bool {
        guard !isPanelDismissed, hasItems, !isStopping, !isImporting,
              let fingerprint = try? settings.fingerprint() else { return false }
        let previousFingerprint = try? job.settings?.fingerprint()
        let generatingID = task != nil ? activeItemID : nil
        var updated = job
        updated.settings = settings
        var rebased = 0
        for index in updated.items.indices where !updated.items[index].phase.isSuccessful
            && updated.items[index].id != generatingID {
            if updated.items[index].settingsFingerprint == nil {
                updated.items[index].settingsFingerprint = previousFingerprint ?? "unproven"
            }
            if updated.items[index].settingsFingerprint != fingerprint { rebased += 1 }
            Self.rebaseUnfinishedItem(&updated.items[index], to: fingerprint)
        }
        job = updated
        AutomationLogger.shared.log("caption_queue_settings_adopted", fields: [
            "job_id": .string(job.id.uuidString),
            "settings_fingerprint": .string(fingerprint),
            "changed": .bool(previousFingerprint != fingerprint),
            "rebased_item_count": .int(rebased),
            "queue_running": .bool(isRunning),
            "status": .string("ok")])
        Task { await persist() }
        return true
    }

    func didSaveUserEditedItem(_ id: UUID, jobID: UUID, analysisGeneration: Int, project: URL) async throws {
        guard job.id == jobID,
              let current = job.allItems.first(where: { $0.id == id }),
              (current.analysisGeneration ?? 0) == analysisGeneration else { throw CancellationError() }
        let savedAt = try await store.recordUserEdit(job: job, item: current, project: project)
        guard job.id == jobID else { throw CancellationError() }
        func edited(_ item: BatchCaptionQueueItem) throws -> BatchCaptionQueueItem {
            guard (item.analysisGeneration ?? 0) == analysisGeneration else { throw CancellationError() }
            var result = item
            result.hasUserEdits = true
            result.lastUserEditAt = savedAt
            result.editGeneration = min(Int.max - 1, result.editGeneration ?? 0) + 1
            return result
        }
        if let index = job.items.firstIndex(where: { $0.id == id }) {
            job.items[index] = try edited(job.items[index])
        } else if let index = job.archivedItems?.firstIndex(where: { $0.id == id }) {
            job.archivedItems![index] = try edited(job.archivedItems![index])
        } else { throw CancellationError() }
        // Publish the live edit flag before suspending; a processing checkpoint
        // may advance another item while the actor writes this snapshot.
        let snapshot = job
        try await store.save(snapshot)
        try await publishCollectionProjects(snapshot)
    }

    func start(settings: BatchCaptionQueueSettings? = nil, retryFailed: Bool = false, selectedItemIDs: Set<UUID>? = nil,
               creationTrace: ProjectOperationTrace? = nil,
               regenerationInputs: [BatchCaptionQueueSubtitleRegenerationInput] = []) {
        guard canBeginProcessing() else { return }
        guard task == nil, !isStopping, !isImporting, pendingDuplicateAddition == nil,
              pendingExtensionSelection == nil, pendingProjectFolderStart == nil, let runner else { return }
        guard hasItems else { message = BatchCaptionQueueStrings.noItems; return }
        let admission: BatchCaptionQueueJob
        do { admission = try job.regeneratingSubtitles(from: regenerationInputs) }
        catch { message = error.localizedDescription; return }
        guard retryFailed ? admission.failedCount > 0 : admission.remainingCount > 0 else { return }
        let previousSettings = job.settings
        let snapshot = settings ?? latestSettings?() ?? previousSettings
        guard let snapshot, snapshot.project.editorInterfaceSettings.autoCaptionEnabled else {
            message = BatchCaptionQueueStrings.requiresAutoCaption; return
        }
        let selectedRunIDs = BatchCaptionQueueExecutionPolicy.selectedIDs(in: admission,
            retryFailed: retryFailed, requested: selectedItemIDs)
        let requestedItems = admission.items.filter { selectedRunIDs.contains($0.id) }
        guard !requestedItems.isEmpty else { return }
        let creationTrace = creationTrace ?? (job.collectionFolder == nil
            ? operationTrace("group_create", fields: ["source": .string("queue_start")]) : nil)
        if job.collectionFolder == nil
            || BatchCaptionQueueOutputDestinations.requiresProjectDirectory(items: requestedItems, job: job) {
            var isDirectory: ObjCBool = false
            if !FileManager.default.fileExists(atPath: subtitleProjectDirectoryURL.path, isDirectory: &isDirectory) {
                pendingProjectFolderStart = PendingProjectFolderStart(jobID: job.id, dismissalID: panelDismissalID,
                    settings: snapshot, retryFailed: retryFailed, selectedItemIDs: selectedItemIDs, trace: creationTrace,
                    regenerationInputs: regenerationInputs)
                isProjectFolderCreationPresented = true
                creationTrace?.log("project_folder_confirmation", "waiting")
                return
            }
            guard isDirectory.boolValue else {
                creationTrace?.log("validate_project_folder", "rejected", fields: ["reason": .string("path_is_not_directory")])
                message = BatchCaptionQueueStrings.projectFolderUnavailable
                return
            }
        }
        if let folder = folderNeedingAccess {
            creationTrace?.log("folder_access", "waiting", fields: ["folder_path": .string(folder.path)])
            requestedFolderURL = folder
            pickerPurpose = .grantFolder
            message = BatchCaptionQueueStrings.readOnlyMessage
            return
        }
        guard let fingerprint = try? snapshot.fingerprint() else {
            creationTrace?.log("settings_fingerprint", "failed")
            message = BatchCaptionQueueStrings.unavailable
            return
        }
        var managedCollectionFolder: URL?
        if job.collectionFolder == nil {
            creationTrace?.log("create_group_folder")
            let folder = subtitleProjectDirectoryURL.appendingPathComponent(
                "FINALiERCollection-" + job.id.uuidString, isDirectory: true)
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) {
                guard isDirectory.boolValue else {
                    creationTrace?.log("create_group_folder", "rejected", fields: ["reason": .string("path_is_not_directory")])
                    message = BatchCaptionQueueStrings.projectFolderUnavailable
                    return
                }
            } else {
                do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false) }
                catch {
                    creationTrace?.log("create_group_folder", "failed", error: error)
                    message = error.localizedDescription
                    return
                }
            }
            managedCollectionFolder = folder
        }
        guard showPanel(trace: creationTrace) else { return }
        job = admission
        if let managedCollectionFolder {
            // The queue's managed project directory is already the default SRT
            // destination. Keep an explicit Files collection choice when present.
            job.collectionFolder = .init(url: managedCollectionFolder)
        }
        let previousFingerprint = try? previousSettings?.fingerprint()
        let retriedIDs = Set(job.items.filter { $0.phase == .failed }.map(\.id))
        for index in job.items.indices where !job.items[index].phase.isSuccessful {
            if let selectedItemIDs, !selectedItemIDs.contains(job.items[index].id) { continue }
            // Record legacy provenance even for an item excluded from this run;
            // a later retry cannot attribute its old stages to the new job settings.
            if job.items[index].settingsFingerprint == nil {
                job.items[index].settingsFingerprint = previousFingerprint ?? "unproven"
            }
            let selected = retryFailed ? retriedIDs.contains(job.items[index].id)
                : job.items[index].phase != .failed && (selectedItemIDs?.contains(job.items[index].id) ?? true)
            guard selected else { continue }
            Self.rebaseUnfinishedItem(&job.items[index], to: fingerprint)
        }
        job.settings = snapshot
        if retryFailed {
            for index in job.items.indices where job.items[index].phase == .failed
                && selectedRunIDs.contains(job.items[index].id) {
                job.items[index].phase = .ready
                job.items[index].error = nil
                job.items[index].failureDetail = nil
                if selectedItemIDs?.contains(job.items[index].id) ?? true {
                    job.items[index].automaticRetryCount = nil
                    job.items[index].automaticRetryFailure = nil
                }
            }
        }
        guard job.remainingCount > 0 else { return }
        // A partial run (selected cards or failed-only retry) resumes with the
        // cards it was admitted with, not the whole queue.
        runSelection = selectedItemIDs == nil && !retryFailed ? nil : (jobID: job.id, itemIDs: selectedRunIDs)
        if systemPauseReason != nil { clearSystemPause(resetAttempts: false) }
        let token = UUID()
        generation = token
        taskExecutionID = token
        activity = nil
        job.phase = .running
        job.resumeOnForeground = false
        message = nil
        runStartedAt = monotonicNow()
        if usesContinuationLease {
            continuationLease = ContinuedAnalysisTaskCoordinator.shared.begin(components: [.captionQueue], requiresGPU: true)
        }
        armThermalEscalationForNewRun()
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.finishExecution(token) }
            do {
                try await self.store.save(self.persistenceSnapshot(), trace: creationTrace)
                creationTrace?.log("completed", "ok")
                try self.requireOwnership(token)
                guard self.taskExecutionID == token, self.job.id == admission.id else {
                    throw CancellationError()
                }
                if managedCollectionFolder != nil {
                    try await self.publishCollectionProjects(self.job, trace: creationTrace,
                        executionToken: token)
                    try self.requireOwnership(token)
                    guard self.taskExecutionID == token, self.job.id == admission.id else {
                        throw CancellationError()
                    }
                }
                let itemIDs = self.job.items.filter { selectedRunIDs.contains($0.id) }.map(\.id)
                for id in itemIDs {
                    try self.requireOwnership(token)
                    guard self.job.items.contains(where: { $0.id == id }) else { continue }
                    self.activeItemID = id
                    while true {
                        try self.requireOwnership(token)
                        guard let index = self.job.items.firstIndex(where: { $0.id == id }) else { break }
                        let item = self.job.items[index]
                        let attemptID = UUID()
                        self.itemAttemptID = attemptID
                        if let context = self.activityContext { self.reportActivity(.preparing, context: context) }
                        self.progress = 0
                        self.itemStartedAt = self.monotonicNow()
                        do {
                            var completed = try await runner(self.job, item) { [weak self] checkpoint in
                                guard let self else { throw CancellationError() }
                                try self.requireOwnership(token)
                                guard self.itemAttemptID == attemptID, checkpoint.id == id,
                                      let current = self.job.items.firstIndex(where: { $0.id == id }) else {
                                    throw CancellationError()
                                }
                                self.job.items[current] = BatchCaptionQueueExecutionPolicy.merging(checkpoint, with: self.job.items[current])
                                try await self.store.save(self.persistenceSnapshot())
                            }
                            try self.requireOwnership(token)
                            guard completed.id == id,
                                  let current = self.job.items.firstIndex(where: { $0.id == id }) else {
                                throw CancellationError()
                            }
                            completed.processingSeconds += BatchCaptionQueueExecutionPolicy.elapsed(since: self.itemStartedAt, at: self.monotonicNow())
                            completed = BatchCaptionQueueExecutionPolicy.merging(completed, with: self.job.items[current])
                            self.job.items[current] = completed
                            if let context = self.activityContext {
                                self.reportActivity(completed.isNoSpeech ? .noSpeech : .completed, context: context)
                            }
                        } catch {
                            guard self.generation == token, !Task.isCancelled else { return }
                            if error is CancellationError || error as? BatchCaptionQueueError == .interrupted {
                                self.pause(systemInitiated: true, reason: self.systemPauseReason)
                                return
                            }
                            guard let current = self.job.items.firstIndex(where: { $0.id == id }) else { return }
                            let detail = BatchCaptionQueueFailureDetail(error: error,
                                phase: self.job.items[current].phase)
                            let retries = max(0, self.job.items[current].automaticRetryCount ?? 0)
                            let shouldRetry = BatchCaptionQueueExecutionPolicy.permitsAutomaticRetry(for: self.job.items[current])
                            self.job.items[current].processingSeconds += BatchCaptionQueueExecutionPolicy.elapsed(
                                since: self.itemStartedAt, at: self.monotonicNow())
                            self.itemStartedAt = nil
                            if shouldRetry {
                                self.job.items[current].automaticRetryCount = 1
                                self.job.items[current].automaticRetryFailure = detail
                                self.job.items[current].phase = .ready
                                self.job.items[current].error = nil
                                self.job.items[current].failureDetail = nil
                                self.message = nil
                            } else {
                                self.job.items[current].phase = .failed
                                self.job.items[current].error = error.localizedDescription
                                self.job.items[current].failureDetail = detail
                                self.message = error.localizedDescription
                            }
                            AutomationLogger.shared.log(shouldRetry ? "caption_queue_item_retrying" : "caption_queue_item_failed", fields: [
                                "job_id": .string(self.job.id.uuidString), "item_id": .string(id.uuidString),
                                "error": .string(error.localizedDescription),
                                "phase": .string(detail.phase.rawValue),
                                "stage": .string(detail.stage?.rawValue ?? ""),
                                "reason": .string(detail.reason ?? ""),
                                "error_domain": .string(detail.domain), "error_code": .int(detail.code),
                                "failed_path": .string(detail.path ?? ""),
                                "underlying_error": .string(detail.underlying.joined(separator: "\n")),
                                "attempt": .int(retries + 1),
                                "automatic_retry_limit": .int(BatchCaptionQueueExecutionPolicy.automaticRetryLimit),
                                "status": .string(shouldRetry ? "retrying" : "failed")])
                            if let context = self.activityContext {
                                self.reportActivity(shouldRetry ? .retrying : .failed, context: context)
                            }
                            self.itemAttemptID = nil
                            if shouldRetry {
                                // Persist the spent budget and partial checkpoint
                                // before another runner can start on the same item.
                                try await self.store.save(self.persistenceSnapshot())
                                continue
                            }
                        }
                        self.itemAttemptID = nil
                        try await self.store.save(self.persistenceSnapshot())
                        self.updateProgress(1, force: true)
                        self.itemStartedAt = nil
                        break
                    }
                }
                try self.requireOwnership(token)
                self.job.phase = self.job.remainingCount > 0 ? .stopped : .completed
                self.systemResumeAttempts = 0
                self.estimatedRemainingSeconds = 0
                self.message = self.job.failedCount > 0 ? BatchCaptionQueueStrings.finishedWithFailures : nil
            } catch {
                guard self.generation == token, !Task.isCancelled else { return }
                self.job.phase = .stopped
                self.message = error.localizedDescription
            }
        }
    }

    func confirmProjectFolderCreation() {
        let pending = pendingProjectFolderStart
        cancelProjectFolderCreation(cancelOutput: false)
        guard let pending, job.id == pending.jobID, panelDismissalID == pending.dismissalID,
              !isStopping, !isImporting, task == nil, canBeginProcessing() else {
            pending?.trace?.log("project_folder_confirmation", "discarded", fields: ["reason": .string("request_superseded")])
            if let pending, let original = pending.restartOriginal { settleRestart(original, jobID: pending.jobID) }
            return
        }
        defer { if let original = pending.restartOriginal { settleRestart(original, jobID: pending.jobID) } }
        do {
            try FileManager.default.createDirectory(at: subtitleProjectDirectoryURL, withIntermediateDirectories: true)
            start(settings: pending.settings, retryFailed: pending.retryFailed, selectedItemIDs: pending.selectedItemIDs,
                  creationTrace: pending.trace, regenerationInputs: pending.regenerationInputs)
        } catch {
            pending.trace?.log("create_project_folder", "failed", error: error)
            message = error.localizedDescription
            outputRun.cancel()
        }
    }

    func cancelProjectFolderCreation(cancelOutput: Bool = true) {
        pendingProjectFolderStart?.trace?.log("project_folder_confirmation", cancelOutput ? "cancelled" : "confirmed")
        if cancelOutput { outputRun.cancel() }
        let cancelled = cancelOutput ? pendingProjectFolderStart : nil
        pendingProjectFolderStart = nil
        isProjectFolderCreationPresented = false
        if let cancelled, let original = cancelled.restartOriginal { settleRestart(original, jobID: cancelled.jobID) }
    }

    func pause(systemInitiated: Bool = false, reason: BatchCaptionQueueSystemPauseReason? = nil) {
        guard task != nil, !isStopping else { return }
        if let context = activityContext { reportActivity(.paused, context: context) }
        if systemInitiated, let reason {
            if systemPauseReason == nil {
                systemPauseReason = reason
                systemPausedAt = monotonicNow()
                systemResumeChecks = 0
            }
            if BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(reason, attempts: systemResumeAttempts) {
                message = reason == .thermalCritical
                    ? BatchCaptionQueueStrings.systemPauseThermal : BatchCaptionQueueStrings.systemPauseMemory
            }
            AutomationLogger.shared.log("caption_queue_system_pause", fields: [
                "job_id": .string(job.id.uuidString), "reason": .string(reason.rawValue),
                "resume_attempts": .int(systemResumeAttempts),
                "automatic_resume": .bool(BatchCaptionQueueSystemPausePolicy.permitsAutomaticResume(reason, attempts: systemResumeAttempts)),
                "status": .string("paused")])
        } else if !systemInitiated {
            clearSystemPause(resetAttempts: true)
        }
        isStopping = true
        job.phase = .paused
        job.resumeOnForeground = systemInitiated && UIApplication.shared.applicationState != .active
        generation = nil
        cancelProcessing()
        task?.cancel()
        if let id = activeItemID, let index = job.items.firstIndex(where: { $0.id == id }),
           !job.items[index].phase.isSuccessful { job.items[index].phase = .paused }
    }

    func stop() {
        // Publish dismissal before cancellation or asynchronous cleanup. Keep
        // durable queue results available for explicit group reopen/resume.
        isPanelDismissed = true
        activity = nil
        panelDismissalID = UUID()
        do { try store.setPanelDismissed(true, for: job.id) }
        catch { message = error.localizedDescription }
        isImportMenuPresented = false
        isSourceMenuPresented = false
        isOutputMenuPresented = false
        isPhotosPickerPresented = false
        pickerPurpose = nil
        cancelProjectFolderCreation()
        cancelDuplicateAddition()
        cancelExtensionSelection()
        cancelForegroundPreview()
        pause()
        clearSystemPause(resetAttempts: true)
        guard isStopping || job.phase == .paused || remainingCount > 0 else { return }
        guard job.phase != .stopped || job.resumeOnForeground else { return }
        job.phase = .stopped
        job.resumeOnForeground = false
        if !isStopping { Task { await persist() } }
    }

    func applicationDidEnterBackground() {
        guard isRunning else { return }
        let canContinue = ContinuedAnalysisTaskCoordinator.shared.allowsBackgroundGPU
            || canContinueWithoutBackgroundGPU()
        ContinuedAnalysisTaskCoordinator.shared.logBackgroundGPUState(
            context: "queue_background_enter", fields: [
                "queue_phase": .string(job.phase.rawValue),
                "queue_stage_can_continue": .bool(canContinue)
            ]
        )
        if !canContinue { pause(systemInitiated: true, reason: .backgroundWithoutGPU) }
    }

    func applicationWillEnterForeground() {
        if job.resumeOnForeground, !isStopping, task == nil {
            start(settings: job.settings, selectedItemIDs: resumeSelection)
        }
    }

    func updateProgress(_ fraction: Double, force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - lastProgressPublication >= 0.5 else { return }
        lastProgressPublication = now
        progress = BatchCaptionQueueProgressEngineAdapter.Summary.normalizedFraction(fraction)
        if let lease = continuationLease {
            ContinuedAnalysisTaskCoordinator.shared.update(.captionQueue,
                progress: overallProgress, lease: lease)
        }
        estimatedRemainingSeconds = progressSummary.estimatedRemainingSeconds(activeFraction: progress)
    }

    /// Shared Files/Photos/folder import boundary. No partial batch is published
    /// until filename-extension choices and source-identity duplicates are
    /// resolved. Existing cards are never replaced by an extension choice.
    func offerImportedItems(_ items: [BatchCaptionQueueItem], jobID: UUID, trace: ProjectOperationTrace? = nil) async {
        let trace = trace ?? operationTrace("queue_import")
        trace.log("import_admission", fields: ["input_count": .int(items.count), "job_id": .string(jobID.uuidString)])
        guard job.id == jobID, canEditQueue, !isPanelDismissed, pendingDuplicateAddition == nil else {
            trace.log("import_admission", "discarded", fields: ["reason": .string("request_superseded_or_queue_locked")])
            return
        }
        var seen = Set<String>()
        let uniqueItems = items.filter { seen.insert($0.source.identity).inserted }
        let conflicts = BatchCaptionQueueSourceResolver.extensionConflicts(
            in: uniqueItems.map(\.displayName), existingFilenames: job.items.map(\.displayName)
        )
        if !conflicts.isEmpty {
            pendingExtensionSelection = ExtensionSelection(jobID: jobID, items: uniqueItems, conflicts: conflicts, trace: trace)
            selectedExtensionItems = nil
            isExtensionSelectionPresented = true
            trace.log("extension_selection", "waiting", fields: ["conflict_count": .int(conflicts.count)])
            return
        }
        await admitImportedItems(uniqueItems, jobID: jobID, trace: trace)
    }

    func selectExtensions(_ requestID: UUID, choices: [String: String]) {
        guard let request = pendingExtensionSelection, request.id == requestID,
              request.jobID == job.id, isIdleForQueueMutation, !isPanelDismissed,
              Set(choices.keys) == Set(request.conflicts.map(\.id)),
              request.conflicts.allSatisfy({ conflict in
                  conflict.options.contains { $0.selectedCount > 0 && $0.fileExtension == choices[conflict.id] }
              }) else { return }
        selectedExtensionItems = request.items.filter { item in
            guard let parts = BatchCaptionQueueSourceResolver.extensionIdentity(for: item.displayName),
                  let chosen = choices[parts.stem] else { return true }
            return parts.fileExtension == chosen
        }
        isExtensionSelectionPresented = false
    }

    /// The sheet's onDismiss is the completion signal, so an identity prompt
    /// cannot be presented underneath a sheet that is still closing.
    func finishExtensionSelection(_ requestID: UUID) async {
        guard let request = pendingExtensionSelection, request.id == requestID else { return }
        let selected = selectedExtensionItems
        cancelExtensionSelection(outcome: selected == nil ? "cancelled" : "selected")
        guard let selected else { return }
        guard request.jobID == job.id, !isPanelDismissed, canEditQueue else {
            request.trace.log("import_admission", "discarded", fields: ["reason": .string("request_superseded")])
            return
        }
        await admitImportedItems(selected, jobID: request.jobID, trace: request.trace)
    }

    func cancelExtensionSelection(_ requestID: UUID? = nil, outcome: String = "cancelled") {
        if let requestID, pendingExtensionSelection?.id != requestID { return }
        pendingExtensionSelection?.trace.log("extension_selection", outcome)
        pendingExtensionSelection = nil
        selectedExtensionItems = nil
        isExtensionSelectionPresented = false
    }

    private func admitImportedItems(_ uniqueItems: [BatchCaptionQueueItem], jobID: UUID, trace: ProjectOperationTrace) async {
        guard job.id == jobID, canEditQueue, !isPanelDismissed else {
            trace.log("import_admission", "discarded", fields: ["reason": .string("request_superseded")])
            return
        }
        let existing = Set(job.items.map { $0.source.identity })
        let duplicates = uniqueItems.filter { existing.contains($0.source.identity) }
        if !duplicates.isEmpty {
            pendingDuplicateAddition = DuplicateAddition(jobID: jobID, items: uniqueItems,
                duplicateNames: duplicates.map(\.displayName), trace: trace)
            isDuplicateConfirmationPresented = true
            trace.log("duplicate_selection", "waiting", fields: ["duplicate_count": .int(duplicates.count)])
            return
        }
        if !uniqueItems.isEmpty, job.items.isEmpty, job.phase == .completed,
           !(job.archivedItems ?? []).isEmpty {
            // A completely cleared, finished batch is not a resume. Keep its
            // durable records before admitting a fresh batch/settings snapshot.
            let previous = job
            do { try await store.save(previous, trace: trace) }
            catch {
                guard job == previous else { return }
                message = error.localizedDescription
                return
            }
            guard job == previous, canEditQueue, !isPanelDismissed else {
                trace.log("import_admission", "discarded", fields: ["reason": .string("request_superseded")])
                return
            }
            var fresh = BatchCaptionQueueJob()
            fresh.folderAccesses = previous.folderAccesses
            fresh.photosOutputFolder = previous.photosOutputFolder
            job = fresh
            progress = 0
            estimatedRemainingSeconds = nil
            message = nil
        }
        appendImportedItems(uniqueItems)
        trace.log("append_items", "ok", fields: ["added_count": .int(uniqueItems.count), "job_id": .string(job.id.uuidString)])
        await persist(trace: trace.adding(["job_id": .string(job.id.uuidString)]))
    }

    func resolveDuplicateAddition(_ requestID: UUID, includeDuplicates: Bool) {
        guard let request = pendingDuplicateAddition, request.id == requestID,
              request.jobID == job.id, isIdleForQueueMutation else { return }
        let existing = Set(job.items.map { $0.source.identity })
        let items = request.items.filter { includeDuplicates || !existing.contains($0.source.identity) }
        cancelDuplicateAddition(outcome: "selected")
        appendImportedItems(items)
        request.trace.log("append_items", "ok", fields: ["added_count": .int(items.count), "include_duplicates": .bool(includeDuplicates)])
        Task { await persist(trace: request.trace) }
    }

    func cancelDuplicateAddition(outcome: String = "cancelled") {
        pendingDuplicateAddition?.trace.log("duplicate_selection", outcome)
        pendingDuplicateAddition = nil
        isDuplicateConfirmationPresented = false
    }

    private func appendImportedItems(_ items: [BatchCaptionQueueItem]) {
        guard !items.isEmpty else { return }
        // Each import owns fresh runtime/output state, including an explicitly
        // approved duplicate; never share the completed item's checkpoint.
        job.items += items.map {
            var item = BatchCaptionQueueItem(source: $0.source, displayName: $0.displayName, media: $0.media)
            item.originalSource = $0.originalSource
            item.originalMedia = $0.originalMedia
            return item
        }
        if job.phase == .completed { job.phase = .stopped }
    }

    private func refreshSummary() {
        progressSummary = BatchCaptionQueueProgressEngineAdapter.summarize(job, activeItemID: activeItemID)
    }

    private func requireOwnership(_ token: UUID) throws {
        guard generation == token, !Task.isCancelled else { throw CancellationError() }
    }

    private func finishExecution(_ token: UUID) {
        guard taskExecutionID == token else { return }
        isStopping = true
        if let start = itemStartedAt, let id = activeItemID,
           let index = job.items.firstIndex(where: { $0.id == id }), job.items[index].phase == .paused {
            job.items[index].processingSeconds += BatchCaptionQueueExecutionPolicy.elapsed(since: start, at: monotonicNow())
        }
        job.elapsedSeconds += BatchCaptionQueueExecutionPolicy.elapsed(since: runStartedAt, at: monotonicNow())
        runStartedAt = nil
        itemStartedAt = nil
        itemAttemptID = nil
        task = nil
        activeItemID = nil
        generation = nil
        taskExecutionID = nil
        if let lease = continuationLease {
            ContinuedAnalysisTaskCoordinator.shared.finish(.captionQueue, success: job.phase == .completed && job.failedCount == 0, lease: lease)
        }
        continuationLease = nil
        let terminal = job
        Task {
            do { try await store.save(terminal) }
            catch { if job.id == terminal.id { message = error.localizedDescription } }
            guard job.id == terminal.id, taskExecutionID == nil else { return }
            isStopping = false
            if pendingClearJobID == job.id {
                clear()
            } else if job.resumeOnForeground, UIApplication.shared.applicationState == .active {
                start(settings: job.settings, selectedItemIDs: resumeSelection)
            }
            else {
                outputRun.processingSettled()
                if systemPauseReason != nil { attemptSystemResume() }
            }
        }
    }

    private func persist(trace: ProjectOperationTrace? = nil) async {
        let snapshot = persistenceSnapshot()
        let dismissalID = panelDismissalID
        do {
            try await store.save(snapshot, trace: trace)
            trace?.log("completed", job.id == snapshot.id && panelDismissalID == dismissalID ? "ok" : "superseded",
                       fields: ["item_count": .int(snapshot.items.count)])
        } catch {
            trace?.log("persist_queue", "failed", error: error)
            guard job.id == snapshot.id, panelDismissalID == dismissalID else { return }
            message = error.localizedDescription
        }
    }

    private func showPanel(trace: ProjectOperationTrace? = nil) -> Bool {
        do { try store.setPanelDismissed(false, for: job.id) }
        catch {
            trace?.log("show_queue", "failed", error: error)
            message = error.localizedDescription
            return false
        }
        isPanelDismissed = false
        return true
    }

    private func persistenceSnapshot() -> BatchCaptionQueueJob {
        BatchCaptionQueueExecutionPolicy.persistenceSnapshot(job, runStartedAt: runStartedAt,
            itemStartedAt: itemStartedAt, activeItemID: activeItemID, at: monotonicNow())
    }

    private func publishCollectionProjects(_ snapshot: BatchCaptionQueueJob, trace: ProjectOperationTrace? = nil,
                                           executionToken: UUID? = nil) async throws {
        let dismissalID = panelDismissalID
        trace?.log("catalog_publish")
        let entries = try await store.collectionProjectEntries(for: snapshot)
        guard job.id == snapshot.id, panelDismissalID == dismissalID else {
            trace?.log("catalog_publish", "discarded", fields: ["reason": .string("request_superseded")])
            if executionToken != nil { throw CancellationError() }
            return
        }
        if let executionToken {
            guard generation == executionToken, taskExecutionID == executionToken,
                  !Task.isCancelled else {
                trace?.log("catalog_publish", "discarded", fields: ["reason": .string("run_superseded")])
                throw CancellationError()
            }
        }
        onCollectionProjectsChanged(entries)
        trace?.log("catalog_publish", "ok", fields: ["entry_count": .int(entries.count)])
    }
}

extension BatchCaptionQueueCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \BatchCaptionQueueCoordinator.job,
            \BatchCaptionQueueCoordinator._job,
            \BatchCaptionQueueCoordinator.activeItemID,
            \BatchCaptionQueueCoordinator._activeItemID,
            \BatchCaptionQueueCoordinator.progress,
            \BatchCaptionQueueCoordinator._progress,
            \BatchCaptionQueueCoordinator.activity,
            \BatchCaptionQueueCoordinator._activity,
            \BatchCaptionQueueCoordinator.estimatedRemainingSeconds,
            \BatchCaptionQueueCoordinator._estimatedRemainingSeconds,
            \BatchCaptionQueueCoordinator.isStopping,
            \BatchCaptionQueueCoordinator._isStopping,
            \BatchCaptionQueueCoordinator.isPanelDismissed,
            \BatchCaptionQueueCoordinator._isPanelDismissed,
            \BatchCaptionQueueCoordinator.isCollapsed,
            \BatchCaptionQueueCoordinator._isCollapsed,
            \BatchCaptionQueueCoordinator.isImportMenuPresented,
            \BatchCaptionQueueCoordinator._isImportMenuPresented,
            \BatchCaptionQueueCoordinator.isSourceMenuPresented,
            \BatchCaptionQueueCoordinator._isSourceMenuPresented,
            \BatchCaptionQueueCoordinator.isOutputMenuPresented,
            \BatchCaptionQueueCoordinator._isOutputMenuPresented,
            \BatchCaptionQueueCoordinator.isPhotosPickerPresented,
            \BatchCaptionQueueCoordinator._isPhotosPickerPresented,
            \BatchCaptionQueueCoordinator.pickerPurpose,
            \BatchCaptionQueueCoordinator._pickerPurpose,
            \BatchCaptionQueueCoordinator.message,
            \BatchCaptionQueueCoordinator._message,
            \BatchCaptionQueueCoordinator.requestedFolderURL,
            \BatchCaptionQueueCoordinator._requestedFolderURL,
            \BatchCaptionQueueCoordinator.pendingDuplicateAddition,
            \BatchCaptionQueueCoordinator._pendingDuplicateAddition,
            \BatchCaptionQueueCoordinator.isDuplicateConfirmationPresented,
            \BatchCaptionQueueCoordinator._isDuplicateConfirmationPresented,
            \BatchCaptionQueueCoordinator.pendingExtensionSelection,
            \BatchCaptionQueueCoordinator._pendingExtensionSelection,
            \BatchCaptionQueueCoordinator.isExtensionSelectionPresented,
            \BatchCaptionQueueCoordinator._isExtensionSelectionPresented,
            \BatchCaptionQueueCoordinator.isImporting,
            \BatchCaptionQueueCoordinator._isImporting,
            \BatchCaptionQueueCoordinator.isProjectFolderCreationPresented,
            \BatchCaptionQueueCoordinator._isProjectFolderCreationPresented,
            \BatchCaptionQueueCoordinator.systemPauseReason,
            \BatchCaptionQueueCoordinator._systemPauseReason,
            \BatchCaptionQueueCoordinator.foregroundPresentation,
            \BatchCaptionQueueCoordinator._foregroundPresentation,
            \BatchCaptionQueueCoordinator.isForegroundOpening,
            \BatchCaptionQueueCoordinator._isForegroundOpening
        ]
    }
}
