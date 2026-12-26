import BackgroundTasks
import Combine
import Foundation
import os
import Photos
import UIKit
import UserNotifications

@MainActor
protocol BackgroundBurnedExportPhotosClient {
    func authorizationStatus(for accessLevel: PHAccessLevel) -> PHAuthorizationStatus
    func existingVideoAssetIdentifier(localIdentifier: String?, filename: String) -> String?
    func saveVideo(at url: URL) async throws -> String
}

@MainActor
private struct SystemBackgroundBurnedExportPhotosClient: BackgroundBurnedExportPhotosClient {
    func authorizationStatus(for accessLevel: PHAccessLevel) -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: accessLevel)
    }

    func existingVideoAssetIdentifier(localIdentifier: String?, filename: String) -> String? {
        if let localIdentifier,
           let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject {
            return asset.localIdentifier
        }

        let assets = PHAsset.fetchAssets(with: .video, options: nil)
        var candidate: PHAsset?
        var hasMultipleMatches = false
        assets.enumerateObjects { asset, _, stop in
            guard PHAssetResource.assetResources(for: asset).contains(where: {
                $0.originalFilename == filename
            }) else {
                return
            }
            if candidate == nil {
                candidate = asset
            } else {
                hasMultipleMatches = true
                stop.pointee = true
            }
        }
        return hasMultipleMatches ? nil : candidate?.localIdentifier
    }

    func saveVideo(at url: URL) async throws -> String {
        try await PhotoLibraryVideoSavePipeline.saveVideo(at: url)
    }
}

@MainActor
final class BackgroundBurnedExportCoordinator: NSObject, ObservableObject,
    UNUserNotificationCenterDelegate {
    static let shared = BackgroundBurnedExportCoordinator()
    static let taskIdentifier = "com.taption.studio.burned-export"
    private static let dynamicTaskIdentifierPrefix = "com.taption.studio.burned-export"

    /// Thread-safe flag read by `HardwareVideoCompositor` and the AV1 frame
    /// pump off the main actor. When `false` while in `.background`, rendering
    /// automatically switches to the CPU `CIContext` + hardware VideoToolbox (`A4`).
    private static let backgroundGPUFlag = OSAllocatedUnfairLock(initialState: false)
    nonisolated static var allowsBackgroundGPUExecution: Bool {
        backgroundGPUFlag.withLock { $0 }
    }
    private static func setAllowsBackgroundGPUExecution(_ allowed: Bool) {
        backgroundGPUFlag.withLock { $0 = allowed }
    }

    typealias ProgressHandler = @Sendable (BackgroundBurnedExportJob) async -> Void
    typealias Runner = @Sendable (
        BackgroundBurnedExportJob,
        BackgroundBurnedExportJobStore,
        @escaping ProgressHandler
    ) async throws -> BackgroundBurnedExportJob

    @Published private(set) var job: BackgroundBurnedExportJob?
    @Published private(set) var isStopping = false
    @Published private(set) var isPreparingSnapshot = false
    @Published private(set) var preparingProjectIdentifier: String?
    @Published private(set) var preparingProjectDisplayName: String?
    @Published private(set) var resultURL: URL?
    // A receipt is issued by a successful delivery, never by restoring an
    // old completed job or by a progress value reaching 100%.
    @Published private(set) var savedVideoMessage: String?

    func acknowledgeSavedVideo() {
        savedVideoMessage = nil
    }

    @Published var isDetailPresented = false {
        didSet {
            // Closing the detail sheet of a finished export acknowledges it,
            // so its chip leaves the top bar (BGXPOS1126).
            guard oldValue, !isDetailPresented,
                  let job, job.phase == .completed else { return }
            acknowledgedCompletedJobID = job.snapshot.jobID
        }
    }
    /// Owner decision: a new export first asks what to do with a finished
    /// result that is not in Photos, instead of leaving it behind.
    @Published var isUnsavedResultPromptPresented = false
    @Published var isMinimizedToBackgroundChip = false

    func minimizeToBackgroundChip() {
        isMinimizedToBackgroundChip = true
        isDetailPresented = false
    }

    func cancelActiveExport() async {
        if isPreparingSnapshot {
            cancelSnapshotPreparation()
            return
        }
        if let activeJob = job, !activeJob.phase.isTerminal || isStopping {
            await cancel(jobID: activeJob.snapshot.jobID)
        }
    }

    private let store: BackgroundBurnedExportJobStore
    private let runner: Runner
    private let photosClient: any BackgroundBurnedExportPhotosClient
    private var executionTask: Task<Void, Never>?
    private var requestedStopReason: BackgroundBurnedExportStopReason?
    private var cancelledJobID: UUID?
    private var continuedTask: BGTask?
    private var finiteBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var continuedTaskIdentifier: String?
    private var requestedBackgroundGPU = false
    private var needsContinuedTaskRenewal = false
    private var didRegisterContinuedTask = false
    private var didAttemptContinuedTaskRegistration = false
    private var didAttemptRecovery = false
    private var snapshotPreparationTask: Task<Void, Never>?
    private var backgroundExecutionAdmissionPending = false
    private var backgroundedDuringAdmission = false
    private var resumeAfterStop = false
    private var isResuming = false
    private var photosSaveInFlightJobID: UUID?
    private var pendingNewExportStart: (jobID: UUID, start: @MainActor () -> Void)?
    private var acknowledgedCompletedJobID: UUID?

    init(
        store: BackgroundBurnedExportJobStore = .shared,
        runner: Runner? = nil,
        photosClient: (any BackgroundBurnedExportPhotosClient)? = nil
    ) {
        self.store = store
        self.photosClient = photosClient ?? SystemBackgroundBurnedExportPhotosClient()
        self.runner = runner ?? { job, store, report in
            try await BackgroundBurnedExportRuntime.run(
                job: job,
                store: store,
                report: report
            )
        }
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    var hasActiveJob: Bool {
        guard let job else { return false }
        return !job.phase.isTerminal
    }

    var activeProjectIdentifier: String? {
        if let job, !job.phase.isTerminal || isStopping {
            return job.snapshot.projectIdentifier
        }
        return isPreparingSnapshot ? preparingProjectIdentifier : nil
    }

    /// Owner decision (BGXPOS1126): a finished export does not hold the top
    /// bar. Its "Completed 100%" chip shows only while the video is neither in
    /// Photos nor acknowledged by closing its detail sheet. A result kept in
    /// the app is still offered for save or delete when the next export starts.
    var showsStatusChip: Bool {
        if isPreparingSnapshot { return true }
        guard let job else { return false }
        if !job.phase.isTerminal || isStopping { return true }
        guard resultURL != nil else { return false }
        guard job.phase == .completed else { return true }
        return job.photosAssetIdentifier == nil
            && acknowledgedCompletedJobID != job.snapshot.jobID
    }

    func isProjectLocked(_ identifier: String?) -> Bool {
        guard let identifier,
              let activeProjectIdentifier else {
            return false
        }
        return identifier == activeProjectIdentifier
    }

    func beginSnapshotPreparation(
        projectIdentifier: String,
        projectDisplayName: String
    ) -> Bool {
        guard !hasActiveJob, executionTask == nil, !isPreparingSnapshot else {
            return false
        }
        isPreparingSnapshot = true
        isMinimizedToBackgroundChip = false
        preparingProjectIdentifier = projectIdentifier
        preparingProjectDisplayName = projectDisplayName
        #if os(iOS)
        acquireBackgroundExecution(
            title: AppUIStrings.backgroundBurnedExportTaskTitle,
            subtitle: projectDisplayName,
            jobID: nil
        )
        #endif
        return true
    }

    /// The finished result whose video was never saved to Photos, while its
    /// output file is still on disk.
    var unsavedCompletedResult: BackgroundBurnedExportJob? {
        guard let job,
              job.phase == .completed,
              job.photosAssetIdentifier == nil,
              !isStopping,
              let resultURL,
              FileManager.default.fileExists(atPath: resultURL.path) else {
            return nil
        }
        return job
    }

    var unsavedResultCanSaveToPhotos: Bool {
        guard let format = unsavedCompletedResult?.snapshot.outputFormat else { return false }
        return format == .mp4 || format == .mov
    }

    /// Holds a new export back while an unsaved result exists and asks the
    /// user to save or delete it first. Returns `false` when nothing needs a
    /// decision; the caller then starts the export itself.
    func deferNewExportForUnsavedResult(
        _ start: @escaping @MainActor () -> Void
    ) -> Bool {
        guard let unsaved = unsavedCompletedResult else { return false }
        pendingNewExportStart = (unsaved.snapshot.jobID, start)
        isUnsavedResultPromptPresented = true
        return true
    }

    /// Applies the user's choice for the unsaved result, then starts the held
    /// export. Cancel, or a Photos save that does not finish, starts nothing.
    func resolveUnsavedResult(_ choice: BackgroundBurnedExportUnsavedResultChoice) async {
        isUnsavedResultPromptPresented = false
        guard let pending = pendingNewExportStart else { return }
        pendingNewExportStart = nil
        guard choice != .cancel else { return }
        guard let current = unsavedCompletedResult,
              current.snapshot.jobID == pending.jobID else {
            // Resolved elsewhere meanwhile; nothing is left behind.
            pending.start()
            return
        }
        switch choice {
        case .saveToPhotos:
            guard unsavedResultCanSaveToPhotos else { return }
            await deliverToPhotos(current)
            guard job?.snapshot.jobID == pending.jobID,
                  job?.phase == .completed,
                  job?.photosAssetIdentifier != nil else {
                // Permission or the save failed; the detail sheet shows why
                // and keeps the video.
                isDetailPresented = true
                return
            }
        case .delete:
            do {
                try await store.removeJob(pending.jobID)
            } catch {
                isDetailPresented = true
                return
            }
            if job?.snapshot.jobID == pending.jobID {
                job = nil
                resultURL = nil
            }
        case .cancel:
            return
        }
        pending.start()
    }

    /// Removes a finished export's output and clears its status chip. Only a
    /// completed job qualifies; running work is stopped through `cancel`.
    /// A failed store removal keeps the job and its detail sheet open.
    func deleteCompletedResult(jobID: UUID) async {
        guard let current = job,
              current.snapshot.jobID == jobID,
              current.phase == .completed,
              !isStopping else { return }
        do {
            try await store.removeJob(jobID)
        } catch {
            isDetailPresented = true
            return
        }
        if job?.snapshot.jobID == jobID {
            job = nil
            resultURL = nil
        }
        isMinimizedToBackgroundChip = false
        isDetailPresented = false
    }

    func registerBackgroundTaskAtLaunch() {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        // Mac Catalyst has no continued processing task; a Mac app keeps running in the background.
        guard #available(iOS 26.0, *), !didAttemptContinuedTaskRegistration else { return }
        didAttemptContinuedTaskRegistration = true
        didRegisterContinuedTask = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.taskIdentifier,
            using: nil
        ) { [weak self] task in
            Task { @MainActor in
                self?.attachContinuedTask(task, identifier: Self.taskIdentifier)
            }
        }
        AutomationLogger.shared.log(
            "background_burned_export_task_registration",
            fields: ["status": .string(didRegisterContinuedTask ? "ok" : "unavailable")]
        )
        #endif
    }

    func cancelSnapshotPreparation() {
        guard isPreparingSnapshot else {
            if let active = job, !active.phase.isTerminal {
                let jobID = active.snapshot.jobID
                Task { await self.cancel(jobID: jobID) }
            }
            return
        }
        isStopping = true
        let task = snapshotPreparationTask
        task?.cancel()
        if task == nil {
            finishSnapshotPreparation()
        }
    }

    func registerSnapshotPreparationTask(_ task: Task<Void, Never>) {
        guard isPreparingSnapshot else {
            task.cancel()
            return
        }
        snapshotPreparationTask = task
    }

    func finishSnapshotPreparation(keepingBackgroundExecution: Bool = false) {
        snapshotPreparationTask = nil
        isPreparingSnapshot = false
        preparingProjectIdentifier = nil
        preparingProjectDisplayName = nil
        isStopping = false
        if !keepingBackgroundExecution {
            isMinimizedToBackgroundChip = false
            releaseBackgroundExecution(success: false)
        }
    }

    func start(snapshot: BackgroundBurnedExportSnapshot) async throws {
        try Task.checkCancellation()
        guard !hasActiveJob, executionTask == nil else {
            throw BackgroundBurnedExportCoordinatorError.jobAlreadyActive
        }
        if isPreparingSnapshot,
           preparingProjectIdentifier != snapshot.projectIdentifier {
            throw BackgroundBurnedExportCoordinatorError.jobAlreadyActive
        }
        let created: BackgroundBurnedExportJob
        do {
            created = try await store.createJob(snapshot: snapshot)
        } catch {
            finishSnapshotPreparation()
            throw error
        }
        if Task.isCancelled {
            store.markJobCancelledImmediately(snapshot.jobID)
            try? await store.removeJob(snapshot.jobID)
            finishSnapshotPreparation()
            throw CancellationError()
        }
        finishSnapshotPreparation(keepingBackgroundExecution: true)
        EditorExportReceipt.bind(self, snapshot.jobID.uuidString)
        job = created
        requestedStopReason = nil
        cancelledJobID = nil
        await beginExecution(for: created)
    }

    func recoverPendingJob() async {
        guard executionTask == nil, !didAttemptRecovery else { return }
        didAttemptRecovery = true
        do {
            try await store.discardIncompleteStagingDirectories()
            guard var restored = try await store.loadActiveJob() else {
                if let completed = try await store.loadMostRecentCompletedResult() {
                    job = completed
                    await updateResultURL(for: completed)
                    _ = try? await store.removeDeliveredJobs(
                        createdBefore: completed.snapshot.createdAt,
                        keeping: completed.snapshot.jobID
                    )
                }
                return
            }
            _ = try? await store.removeDeliveredJobs(
                createdBefore: restored.snapshot.createdAt,
                keeping: restored.snapshot.jobID
            )
            let integrity = try await store.validateCompletedChunks(restored)
            restored = integrity.0
            switch BackgroundBurnedExportRecoveryPolicy.action(
                phase: restored.phase,
                stopReason: restored.stopReason,
                deliveryNeedsUserConfirmation: restored.deliveryNeedsUserConfirmation
            ) {
            case .discard:
                try await store.removeJob(restored.snapshot.jobID)
                job = nil
            case .keepPaused:
                restored.phase = .paused
                job = restored
                try await store.save(restored)
            case .requireResume:
                restored.phase = .recoveryRequired
                job = restored
                try await store.save(restored)
            case .resolveDelivery:
                if await reconcileAmbiguousPhotosDelivery(restored) { return }
                restored.phase = .needsUserAction
                restored.lastError = AppUIStrings.backgroundBurnedExportDeliveryUncertainMessage
                job = restored
                try await store.save(restored)
            case .resumeAutomatically:
                if restored.phase == .delivering {
                    if await reconcileAmbiguousPhotosDelivery(restored) { return }
                    restored.phase = .needsUserAction
                    restored.deliveryNeedsUserConfirmation = true
                    restored.lastError = AppUIStrings.backgroundBurnedExportDeliveryUncertainMessage
                    job = restored
                    try await store.save(restored)
                    return
                }
                job = restored
                await beginExecution(for: restored, interruptedProcess: true)
            }
        } catch {
            didAttemptRecovery = false
            AutomationLogger.shared.log(
                "background_burned_export_recovery_failed",
                fields: [
                    "reason": .string(error.localizedDescription),
                    "status": .string("needs_attention")
                ]
            )
        }
    }

    func pause(jobID: UUID) async {
        guard var current = job,
              current.snapshot.jobID == jobID,
              hasActiveJob else { return }
        isStopping = true
        requestedStopReason = .userPaused
        current.phase = .paused
        current.stopReason = .userPaused
        job = current
        // Cancel BEFORE awaiting actor storage so a long I/O call never blocks stop.
        executionTask?.cancel()
        await saveStopRecordKeepingCommittedProgress(current)
        if executionTask == nil {
            await finishStoppedRun(jobID: jobID, generation: job?.executionGeneration)
        }
    }

    func resume(jobID: UUID) async {
        if executionTask != nil, isStopping, job?.snapshot.jobID == jobID {
            resumeAfterStop = true
            return
        }
        // A Photos save that is still running finishes the job by itself;
        // resuming now would deliver the same video a second time.
        guard photosSaveInFlightJobID != jobID else { return }
        guard var current = job,
              current.snapshot.jobID == jobID,
              current.phase == .paused
                || current.phase == .recoveryRequired
                || current.phase == .failed else {
            return
        }
        // The job stays `.paused` while the chunks below are hashed. A second
        // resume (foreground return plus a tap, or a double tap) would copy
        // the stale record over the run the first one started: the UI froze
        // on the old generation and the finished output was never delivered.
        guard !isResuming else { return }
        isResuming = true
        defer { isResuming = false }
        let resumedGeneration = current.executionGeneration
        do {
            // The in-memory copy can miss a chunk the runtime committed just
            // before the stop; validating it alone would delete that chunk.
            current = try await store.mergingCommittedProgress(into: current)
            current = try await store.validateCompletedChunks(current).0
        } catch {
            current.phase = .failed
            current.lastError = error.localizedDescription
            job = current
            return
        }
        // Pause, cancel or a stop may have landed during the awaits above.
        guard !isStopping,
              let latest = job,
              latest.snapshot.jobID == jobID,
              latest.executionGeneration == resumedGeneration,
              latest.phase == .paused
                || latest.phase == .recoveryRequired
                || latest.phase == .failed else {
            return
        }
        current.stopReason = nil
        current.lastError = nil
        current.resumeCount += 1
        current.inFlightRange = nil
        current.phaseProgress = 0
        current.phase = current.completedFrameCount == current.snapshot.totalFrameCount
            ? .processingAudio
            : .renderingVideo
        job = current
        requestedStopReason = nil
        isStopping = false
        await beginExecution(for: current)
    }

    func cancel(jobID: UUID) async {
        guard var current = job,
              current.snapshot.jobID == jobID,
              !current.phase.isTerminal || (isStopping && executionTask == nil) else {
            return
        }
        let priorPhase = current.phase
        let hadExecutionTask = executionTask != nil
        // Synchronous cancel FIRST: write actor-free tombstone & cancel tasks
        // BEFORE any `await store.*` so a busy store actor can never deadlock cancel.
        isStopping = true
        resumeAfterStop = false
        cancelledJobID = jobID
        requestedStopReason = nil
        current.phase = .cancelled
        current.stopReason = nil
        job = current
        isDetailPresented = false
        isMinimizedToBackgroundChip = false
        store.markJobCancelledImmediately(jobID)
        snapshotPreparationTask?.cancel()
        executionTask?.cancel()
        AutomationLogger.shared.log(
            "background_burned_export_cancel_requested",
            fields: [
                "job_id": .string(jobID.uuidString),
                "phase": .string(priorPhase.rawValue),
                "had_execution_task": .bool(hadExecutionTask)
            ]
        )
        if !hadExecutionTask || priorPhase == .delivering {
            await finishCancelledJob(jobID: jobID)
        }
    }

    func applicationDidEnterBackground() async {
        guard hasActiveJob || isPreparingSnapshot else {
            return
        }
        if isPreparingSnapshot {
            #if os(iOS)
            acquireBackgroundExecution(
                title: AppUIStrings.backgroundBurnedExportTaskTitle,
                subtitle: preparingProjectDisplayName ?? "",
                jobID: nil
            )
            #endif
            return
        }
        // Only a job that is actually running needs background protection. A
        // user pause, failure, recovery or confirmation state keeps its own
        // reason so returning never rewrites it or double-saves to Photos.
        switch job?.phase {
        case .paused, .recoveryRequired, .needsUserAction, .failed:
            return
        default:
            break
        }
        // A4 (owner 2026-12-24): Never stop burned export just because
        // background GPU access was denied or unavailable. Switch the Core
        // Image compositor to CPU and keep hardware VideoToolbox encoding alive.
        let gpuAllowed = requestedBackgroundGPU && continuedTask != nil
        Self.setAllowsBackgroundGPUExecution(gpuAllowed)
        if !gpuAllowed {
            if let jobID = job?.snapshot.jobID {
                beginFiniteBackgroundTask(jobID: jobID)
            }
            AutomationLogger.shared.log(
                "background_burned_export_cpu_fallback_active",
                fields: [
                    "job_id": .string(job?.snapshot.jobID.uuidString ?? ""),
                    "requested_gpu": .bool(requestedBackgroundGPU),
                    "handler_attached": .bool(continuedTask != nil),
                    "status": .string("continuing_cpu_compositor_hw_encoder")
                ]
            )
        }
    }

    func applicationWillEnterForeground() async {
        backgroundedDuringAdmission = false
        if hasActiveJob && needsContinuedTaskRenewal {
            #if os(iOS) && !targetEnvironment(macCatalyst)
            if #available(iOS 26.0, *), let current = job {
                renewContinuedExportTask(for: current)
            }
            #endif
        }
        guard let current = job,
              current.phase == .paused,
              current.stopReason == .backgroundExecutionUnavailable
                || current.stopReason == .systemExpiration else {
            return
        }
        await resume(jobID: current.snapshot.jobID)
    }

    func confirmDelivery(jobID: UUID, saveToPhotos: Bool) async {
        guard var current = job,
              current.snapshot.jobID == jobID,
              current.phase == .needsUserAction else {
            return
        }
        current.deliveryNeedsUserConfirmation = false
        current.phase = saveToPhotos ? .delivering : .completed
        job = current
        try? await store.save(current)
        await updateResultURL(for: current)
        if saveToPhotos {
            await deliverToPhotos(current)
        } else {
            await completeJob(current)
        }
    }

    private func beginExecution(
        for initialJob: BackgroundBurnedExportJob,
        interruptedProcess: Bool = false
    ) async {
        guard executionTask == nil else { return }
        var current = initialJob
        current.executionGeneration = UUID()
        current.stopReason = nil
        current.phase = current.completedFrameCount < current.snapshot.totalFrameCount
            ? .renderingVideo
            : .processingAudio
        if interruptedProcess {
            current.resumeCount += 1
            current.lastError = nil
        }
        job = current
        try? await store.save(current)
        let generation = current.executionGeneration
        let executionJob = current
        backgroundExecutionAdmissionPending = true
        executionTask = Task { [weak self] in
            guard let self else { return }
            await self.acquireBackgroundExecution(for: executionJob)
            self.backgroundExecutionAdmissionPending = false
            self.backgroundedDuringAdmission = false
            guard self.owns(executionJob.snapshot.jobID, generation: generation) else { return }
            do {
                let finished = try await self.runner(executionJob, self.store) { updated in
                    await self.publish(
                        updated,
                        expectedJobID: executionJob.snapshot.jobID,
                        generation: generation
                    )
                }
                guard self.owns(executionJob.snapshot.jobID, generation: generation) else { return }
                if self.isStopping {
                    self.executionTask = nil
                    self.releaseBackgroundExecution(success: false)
                    await self.finishStoppedRun(
                        jobID: executionJob.snapshot.jobID,
                        generation: generation
                    )
                    return
                }
                self.job = finished
                try? await self.store.save(finished)
                if finished.phase == .delivering {
                    await self.deliverToPhotos(finished)
                } else if finished.phase == .completed {
                    await self.completeJob(finished)
                }
                if self.isStopping {
                    self.executionTask = nil
                    self.releaseBackgroundExecution(success: false)
                    await self.finishStoppedRun(
                        jobID: executionJob.snapshot.jobID,
                        generation: generation
                    )
                    return
                }
                self.executionTask = nil
                self.releaseBackgroundExecution(success: true)
            } catch is CancellationError {
                guard self.owns(executionJob.snapshot.jobID, generation: generation) else { return }
                self.executionTask = nil
                self.releaseBackgroundExecution(success: false)
                if self.cancelledJobID == executionJob.snapshot.jobID {
                    await self.finishCancelledJob(jobID: executionJob.snapshot.jobID)
                } else {
                    await self.finishStoppedRun(
                        jobID: executionJob.snapshot.jobID,
                        generation: generation
                    )
                }
            } catch {
                guard self.owns(executionJob.snapshot.jobID, generation: generation) else { return }
                if self.isStopping {
                    self.executionTask = nil
                    self.releaseBackgroundExecution(success: false)
                    await self.finishStoppedRun(
                        jobID: executionJob.snapshot.jobID,
                        generation: generation
                    )
                    return
                }
                var failed = self.job ?? executionJob
                EditorExportReceipt.resolve(self, executionJob.snapshot.jobID.uuidString, false)
                failed.phase = .failed
                failed.stopReason = nil
                failed.inFlightRange = nil
                failed.lastError = error.localizedDescription
                self.job = failed
                await self.saveStopRecordKeepingCommittedProgress(failed)
                self.executionTask = nil
                self.releaseBackgroundExecution(success: false)
                self.isStopping = false
                FinalierAnalytics.feature("export", "finish", result: .fail)
                FinalierAnalytics.error(error, feature: "export")
                AutomationLogger.shared.log(
                    "background_burned_export_failed",
                    fields: [
                        "job_id": .string(failed.snapshot.jobID.uuidString),
                        "phase": .string(failed.phase.rawValue),
                        "reason": .string(error.localizedDescription),
                        "status": .string("failed")
                    ]
                )
            }
        }
    }

    private func publish(
        _ updated: BackgroundBurnedExportJob,
        expectedJobID: UUID,
        generation: UUID
    ) async {
        guard owns(expectedJobID, generation: generation), !isStopping else { return }
        job = updated
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *),
           let continuedTask = continuedTask as? BGContinuedProcessingTask {
            continuedTask.progress.completedUnitCount = Int64((updated.progress * 1_000).rounded())
        }
        #endif
    }

    private func owns(_ jobID: UUID, generation: UUID) -> Bool {
        job?.snapshot.jobID == jobID && job?.executionGeneration == generation
    }

    private func requestStop(reason: BackgroundBurnedExportStopReason) async {
        guard var current = job, hasActiveJob, !isStopping else { return }
        requestedStopReason = reason
        isStopping = true
        current.stopReason = reason
        current.phase = reason == .systemExpiration ? .recoveryRequired : .paused
        job = current
        executionTask?.cancel()
        await saveStopRecordKeepingCommittedProgress(current)
        if executionTask == nil {
            await finishStoppedRun(jobID: current.snapshot.jobID, generation: current.executionGeneration)
        }
    }

    private func finishStoppedRun(jobID: UUID, generation: UUID?) async {
        guard var current = job,
              current.snapshot.jobID == jobID,
              generation == nil || current.executionGeneration == generation else {
            return
        }
        if cancelledJobID == jobID {
            await finishCancelledJob(jobID: jobID)
            return
        }
        let reason = requestedStopReason ?? current.stopReason ?? .processInterrupted
        current.phase = reason == .systemExpiration ? .recoveryRequired : .paused
        current.stopReason = reason
        current.inFlightRange = nil
        current.phaseProgress = 0
        current.executionGeneration = UUID()
        current.lastError = nil
        job = current
        await saveStopRecordKeepingCommittedProgress(current)
        requestedStopReason = nil
        isStopping = false
        if resumeAfterStop {
            resumeAfterStop = false
            await resume(jobID: current.snapshot.jobID)
        }
    }

    /// Persists a stop or failure record and adopts the checkpoints the
    /// manifest already holds, so a chunk committed just before the stop is
    /// never overwritten by this older copy.
    private func saveStopRecordKeepingCommittedProgress(
        _ record: BackgroundBurnedExportJob
    ) async {
        guard let saved = try? await store.saveKeepingCommittedProgress(record),
              job?.snapshot.jobID == saved.snapshot.jobID,
              job?.executionGeneration == saved.executionGeneration,
              job?.phase == saved.phase else {
            return
        }
        job = saved
    }

    private func finishCancelledJob(jobID: UUID) async {
        guard job?.snapshot.jobID == jobID || cancelledJobID == jobID else { return }
        store.markJobCancelledImmediately(jobID)
        executionTask = nil
        releaseBackgroundExecution(success: false)
        EditorExportReceipt.resolve(self, jobID.uuidString, false)
        FinalierAnalytics.feature("export", "cancel", result: .cancel)
        job = nil
        resultURL = nil
        cancelledJobID = nil
        requestedStopReason = nil
        isStopping = false
        isDetailPresented = false
        isMinimizedToBackgroundChip = false
        try? await store.removeJob(jobID)
        AutomationLogger.shared.log(
            "background_burned_export_cancel_completed",
            fields: ["job_id": .string(jobID.uuidString), "status": .string("cancelled")]
        )
    }

    private func completeJob(_ completed: BackgroundBurnedExportJob) async {
        guard job?.snapshot.jobID == completed.snapshot.jobID else { return }
        var current = completed
        current.phase = .completed
        current.phaseProgress = 1
        job = current
        await updateResultURL(for: current)
        guard job?.snapshot.jobID == current.snapshot.jobID else { return }
        EditorExportReceipt.resolve(self, current.snapshot.jobID.uuidString,
            current.photosAssetIdentifier != nil || resultURL.map { FileManager.default.fileExists(atPath: $0.path) } == true)
        if current.photosAssetIdentifier != nil {
            savedVideoMessage = AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage(
                resultURL?.lastPathComponent ?? current.snapshot.projectDisplayName)
        } else if let resultURL, FileManager.default.fileExists(atPath: resultURL.path) {
            savedVideoMessage = AppUIStrings.videoWithSubtitlesExportCompletedMessage(
                "FINALiER / " + resultURL.lastPathComponent)
        }
        let frameRate = Double(current.snapshot.frameRateNumerator)
            / Double(max(1, current.snapshot.frameRateDenominator))
        FinalierAnalytics.exportFinished(
            // Wall time is the render time only when the job never paused.
            elapsedMilliseconds: current.resumeCount == 0
                ? Int(Date().timeIntervalSince(current.snapshot.createdAt) * 1000) : nil,
            outputBytes: current.outputArtifact?.byteCount,
            format: current.snapshot.outputFormat.rawValue,
            mediaSeconds: frameRate > 0 ? Double(current.snapshot.totalFrameCount) / frameRate : nil
        )
        try? await store.save(current)
        try? await store.removeIntermediateArtifacts(for: current.snapshot.jobID)
        isMinimizedToBackgroundChip = false
        await postCompletionNotification(for: current)
        releaseBackgroundExecution(success: true)
    }

    private func reconcileAmbiguousPhotosDelivery(
        _ current: BackgroundBurnedExportJob
    ) async -> Bool {
        let readWriteStatus = photosClient.authorizationStatus(for: .readWrite)
        guard current.snapshot.outputFormat == .mp4 || current.snapshot.outputFormat == .mov,
              readWriteStatus == .authorized || readWriteStatus == .limited,
              let artifact = current.outputArtifact,
              let outputURL = try? await store.resolveArtifactURL(
                artifact,
                jobID: current.snapshot.jobID
            ) else {
            return false
        }
        guard let existingAssetIdentifier = photosClient.existingVideoAssetIdentifier(
            localIdentifier: current.photosAssetIdentifier,
            filename: outputURL.lastPathComponent
        ) else { return false }
        var reconciled = current
        reconciled.photosAssetIdentifier = existingAssetIdentifier
        reconciled.deliveryNeedsUserConfirmation = false
        reconciled.phase = .completed
        reconciled.phaseProgress = 1
        reconciled.lastError = nil
        job = reconciled
        do {
            try await store.save(reconciled)
        } catch {
            return false
        }
        await completeJob(reconciled)
        AutomationLogger.shared.log("background_burned_photos_recovered", fields: [
            "job_id": .string(current.snapshot.jobID.uuidString),
            "asset_identifier": .string(existingAssetIdentifier),
            "status": .string("existing_asset_confirmed")
        ])
        return true
    }

    private func deliverToPhotos(_ current: BackgroundBurnedExportJob) async {
        guard current.snapshot.outputFormat == .mp4 || current.snapshot.outputFormat == .mov,
              let relativePath = current.outputRelativePath else {
            await completeJob(current)
            return
        }
        await updateResultURL(for: current)
        guard owns(current.snapshot.jobID, generation: current.executionGeneration), !isStopping else {
            return
        }
        let status = photosClient.authorizationStatus(for: .addOnly)
        let canRequestPermissionInForeground = status == .notDetermined
            && UIApplication.shared.applicationState == .active
        guard status == .authorized || status == .limited || canRequestPermissionInForeground else {
            var needsAction = current
            needsAction.phase = .needsUserAction
            needsAction.deliveryNeedsUserConfirmation = status == .notDetermined
            needsAction.lastError = status == .denied || status == .restricted
                ? AppUIStrings.backgroundBurnedExportPhotosAccessMissingMessage
                : AppUIStrings.backgroundBurnedExportNotificationActionMessage
            job = needsAction
            try? await store.save(needsAction)
            await postCompletionNotification(for: needsAction)
            return
        }
        guard let directory = try? await store.jobDirectoryURL(for: current.snapshot.jobID) else { return }
        let outputURL = directory.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            var failed = current
            failed.phase = .failed
            EditorExportReceipt.resolve(self, current.snapshot.jobID.uuidString, false)
            failed.lastError = AppUIStrings.backgroundBurnedExportOutputFileMissingMessage
            job = failed
            try? await store.save(failed)
            return
        }
        resultURL = outputURL
        var saving = current
        saving.phase = .delivering
        saving.deliveryNeedsUserConfirmation = true
        job = saving
        try? await store.save(saving)
        guard owns(saving.snapshot.jobID, generation: saving.executionGeneration), !isStopping else {
            return
        }
        photosSaveInFlightJobID = saving.snapshot.jobID
        do {
            let assetIdentifier = try await photosClient.saveVideo(at: outputURL)
            photosSaveInFlightJobID = nil
            // The video is in Photos now. A pause or a background stop that
            // arrived during the save must still record it as delivered, or
            // the resumed job would save a duplicate. Only a cancel, which
            // deletes the job, skips the record.
            guard var saved = job,
                  saved.snapshot.jobID == saving.snapshot.jobID,
                  cancelledJobID != saving.snapshot.jobID else {
                return
            }
            requestedStopReason = nil
            resumeAfterStop = false
            isStopping = false
            saved.photosAssetIdentifier = assetIdentifier
            saved.deliveryNeedsUserConfirmation = false
            saved.stopReason = nil
            saved.inFlightRange = nil
            saved.phase = .completed
            job = saved
            try? await store.save(saved)
            await completeJob(saved)
        } catch {
            photosSaveInFlightJobID = nil
            guard owns(saving.snapshot.jobID, generation: saving.executionGeneration), !isStopping else {
                return
            }
            var retained = saving
            retained.phase = .needsUserAction
            retained.lastError = error.localizedDescription
            retained.deliveryNeedsUserConfirmation = false
            job = retained
            try? await store.save(retained)
            await postCompletionNotification(for: retained)
        }
    }

    private func postCompletionNotification(for job: BackgroundBurnedExportJob) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }
        let content = UNMutableNotificationContent()
        content.title = AppUIStrings.backgroundBurnedExportNotificationTitle
        content.body = job.phase == .completed
            ? AppUIStrings.backgroundBurnedExportNotificationReadyMessage
            : AppUIStrings.backgroundBurnedExportNotificationActionMessage
        content.userInfo = ["backgroundBurnedExportJobID": job.snapshot.jobID.uuidString]
        let request = UNNotificationRequest(
            identifier: "background-burned-export-\(job.snapshot.jobID.uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(request)
    }

    private func acquireBackgroundExecution(for job: BackgroundBurnedExportJob) async {
        #if os(iOS)
        acquireBackgroundExecution(
            title: AppUIStrings.backgroundBurnedExportTaskTitle,
            subtitle: job.snapshot.projectDisplayName,
            jobID: job.snapshot.jobID
        )
        #endif
    }

    #if os(iOS)
    private func acquireBackgroundExecution(
        title: String,
        subtitle: String,
        jobID: UUID?
    ) {
        if continuedTask != nil || continuedTaskIdentifier != nil {
            #if !targetEnvironment(macCatalyst)
            if #available(iOS 26.0, *),
               let task = continuedTask as? BGContinuedProcessingTask,
               let job {
                task.progress.completedUnitCount = Int64((job.progress * 1_000).rounded())
            }
            #endif
            if let jobID {
                beginFiniteBackgroundTask(jobID: jobID)
            } else {
                beginFiniteBackgroundTask(jobID: UUID())
            }
            return
        }
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            // Submit a unique wildcard identifier so multiple exports and
            // foreground renewals always receive a fresh OS time budget.
            let identifier = "\(Self.dynamicTaskIdentifierPrefix).\(UUID().uuidString.lowercased())"
            let didRegister = BGTaskScheduler.shared.register(
                forTaskWithIdentifier: identifier,
                using: nil
            ) { [weak self] task in
                Task { @MainActor in
                    self?.attachContinuedTask(task, identifier: identifier)
                }
            }
            if didRegister {
                let wantsGPU = Self.supportsBackgroundGPU
                let request = BGContinuedProcessingTaskRequest(
                    identifier: identifier,
                    title: title,
                    subtitle: subtitle
                )
                request.strategy = .fail
                request.requiredResources = wantsGPU ? .gpu : []
                do {
                    try BGTaskScheduler.shared.submit(request)
                    continuedTaskIdentifier = identifier
                    requestedBackgroundGPU = wantsGPU
                    needsContinuedTaskRenewal = false
                    Self.setAllowsBackgroundGPUExecution(wantsGPU)
                    beginFiniteBackgroundTask(jobID: jobID ?? UUID())
                    return
                } catch {
                    // Retry without GPU requirement before falling back to CPU assertion.
                    if wantsGPU {
                        let cpuRequest = BGContinuedProcessingTaskRequest(
                            identifier: identifier,
                            title: title,
                            subtitle: subtitle
                        )
                        cpuRequest.strategy = .fail
                        cpuRequest.requiredResources = []
                        if (try? BGTaskScheduler.shared.submit(cpuRequest)) != nil {
                            continuedTaskIdentifier = identifier
                            requestedBackgroundGPU = false
                            needsContinuedTaskRenewal = false
                            Self.setAllowsBackgroundGPUExecution(false)
                            beginFiniteBackgroundTask(jobID: jobID ?? UUID())
                            return
                        }
                    }
                    requestedBackgroundGPU = false
                    Self.setAllowsBackgroundGPUExecution(false)
                    AutomationLogger.shared.log(
                        "background_burned_export_task_submission_failed",
                        fields: [
                            "job_id": .string(jobID?.uuidString ?? "preparing"),
                            "reason": .string(error.localizedDescription),
                            "status": .string("cpu_fallback_assertion")
                        ]
                    )
                }
            }
        }
        #endif
        Self.setAllowsBackgroundGPUExecution(false)
        beginFiniteBackgroundTask(jobID: jobID ?? UUID())
    }
    #endif

    #if os(iOS)
    #if !targetEnvironment(macCatalyst)
    @available(iOS 26.0, *)
    private func renewContinuedExportTask(for job: BackgroundBurnedExportJob) {
        let identifier = "\(Self.dynamicTaskIdentifierPrefix).\(UUID().uuidString.lowercased())"
        let didRegister = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: identifier,
            using: nil
        ) { [weak self] task in
            Task { @MainActor in
                self?.attachContinuedTask(task, identifier: identifier)
            }
        }
        guard didRegister else { return }
        let wantsGPU = Self.supportsBackgroundGPU
        let request = BGContinuedProcessingTaskRequest(
            identifier: identifier,
            title: AppUIStrings.backgroundBurnedExportTaskTitle,
            subtitle: job.snapshot.projectDisplayName
        )
        request.strategy = .fail
        request.requiredResources = wantsGPU ? .gpu : []
        if let old = continuedTask as? BGContinuedProcessingTask {
            old.setTaskCompleted(success: true)
            continuedTask = nil
        }
        continuedTaskIdentifier = identifier
        requestedBackgroundGPU = wantsGPU
        do {
            try BGTaskScheduler.shared.submit(request)
            needsContinuedTaskRenewal = false
            Self.setAllowsBackgroundGPUExecution(wantsGPU)
        } catch {
            requestedBackgroundGPU = false
            Self.setAllowsBackgroundGPUExecution(false)
        }
    }

    @available(iOS 26.0, *)
    private func attachContinuedTask(_ task: BGTask, identifier: String) {
        guard let task = task as? BGContinuedProcessingTask,
              continuedTaskIdentifier == identifier,
              (job != nil || isPreparingSnapshot),
              task.identifier == identifier else {
            task.setTaskCompleted(success: true)
            return
        }
        let attachedJobID = job?.snapshot.jobID
        continuedTask = task
        Self.setAllowsBackgroundGPUExecution(requestedBackgroundGPU)
        task.progress.totalUnitCount = 1_000
        task.progress.completedUnitCount = Int64(((job?.progress ?? 0) * 1_000).rounded())
        task.expirationHandler = { [weak self, weak task] in
            Task { @MainActor in
                guard let self,
                      let task,
                      self.continuedTask === task,
                      self.isPreparingSnapshot || self.hasActiveJob else {
                    task?.setTaskCompleted(success: true)
                    return
                }
                self.continuedTask = nil
                let isBackground = UIApplication.shared.applicationState == .background
                if !isBackground {
                    // Never stop an active foreground export when an earlier
                    // OS continuation budget expires; renew on next active turn.
                    self.needsContinuedTaskRenewal = true
                    task.setTaskCompleted(success: false)
                    if UIApplication.shared.applicationState == .active, let activeJob = self.job {
                        self.renewContinuedExportTask(for: activeJob)
                    } else {
                        self.beginFiniteBackgroundTask(jobID: attachedJobID ?? self.job?.snapshot.jobID ?? UUID())
                    }
                    return
                }
                Self.setAllowsBackgroundGPUExecution(false)
                self.beginFiniteBackgroundTask(jobID: attachedJobID ?? self.job?.snapshot.jobID ?? UUID())
                task.setTaskCompleted(success: false)
                if self.finiteBackgroundTask == .invalid, let activeJobID = self.job?.snapshot.jobID {
                    await self.handleAmbiguousSystemExpiration(jobID: activeJobID)
                }
            }
        }
    }
    #endif

    private func beginFiniteBackgroundTask(jobID: UUID) {
        guard finiteBackgroundTask == .invalid else { return }
        finiteBackgroundTask = UIApplication.shared.beginBackgroundTask(
            withName: "FINALiER subtitle export"
        ) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let isBackground = UIApplication.shared.applicationState == .background
                if self.finiteBackgroundTask != .invalid {
                    UIApplication.shared.endBackgroundTask(self.finiteBackgroundTask)
                    self.finiteBackgroundTask = .invalid
                }
                guard isBackground, self.continuedTask == nil else {
                    self.needsContinuedTaskRenewal = true
                    return
                }
                await self.handleAmbiguousSystemExpiration(jobID: jobID)
            }
        }
    }

    private func handleAmbiguousSystemExpiration(jobID: UUID) async {
        guard job?.snapshot.jobID == jobID, hasActiveJob, !isStopping else { return }
        await requestStop(reason: .systemExpiration)
    }

    private func updateResultURL(for job: BackgroundBurnedExportJob) async {
        guard let relativePath = job.outputRelativePath,
              let directory = try? await store.jobDirectoryURL(for: job.snapshot.jobID) else {
            resultURL = nil
            return
        }
        resultURL = directory.appendingPathComponent(relativePath)
    }

    private func releaseBackgroundExecution(success: Bool) {
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *), let continuedTask {
            continuedTask.setTaskCompleted(success: success)
            self.continuedTask = nil
        }
        #endif
        continuedTaskIdentifier = nil
        requestedBackgroundGPU = false
        needsContinuedTaskRenewal = false
        Self.setAllowsBackgroundGPUExecution(false)
        if finiteBackgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(finiteBackgroundTask)
            finiteBackgroundTask = .invalid
        }
    }

    #if !targetEnvironment(macCatalyst)
    @available(iOS 26.0, *)
    private static var supportsBackgroundGPU: Bool {
        BGTaskScheduler.supportedResources.contains(.gpu)
    }
    #endif
    #else
    private func releaseBackgroundExecution(success: Bool) {}
    #endif
}

extension BackgroundBurnedExportCoordinator {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let jobIDString = response.notification.request.content.userInfo[
            "backgroundBurnedExportJobID"
        ] as? String,
        let jobID = UUID(uuidString: jobIDString) else {
            return
        }
        if job?.snapshot.jobID != jobID,
           let restored = try? await store.loadJob(jobID) {
            job = restored
            await updateResultURL(for: restored)
        }
        guard job?.snapshot.jobID == jobID else { return }
        isDetailPresented = true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

enum BackgroundBurnedExportUnsavedResultChoice: Equatable, Sendable {
    case saveToPhotos
    case delete
    case cancel
}

enum BackgroundBurnedExportCoordinatorError: Error, Equatable {
    case jobAlreadyActive
}



extension BackgroundBurnedExportCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \BackgroundBurnedExportCoordinator.job,
            \BackgroundBurnedExportCoordinator._job,
            \BackgroundBurnedExportCoordinator.isStopping,
            \BackgroundBurnedExportCoordinator._isStopping,
            \BackgroundBurnedExportCoordinator.isPreparingSnapshot,
            \BackgroundBurnedExportCoordinator._isPreparingSnapshot,
            \BackgroundBurnedExportCoordinator.preparingProjectIdentifier,
            \BackgroundBurnedExportCoordinator._preparingProjectIdentifier,
            \BackgroundBurnedExportCoordinator.preparingProjectDisplayName,
            \BackgroundBurnedExportCoordinator._preparingProjectDisplayName,
            \BackgroundBurnedExportCoordinator.savedVideoMessage,
            \BackgroundBurnedExportCoordinator._savedVideoMessage,
            \BackgroundBurnedExportCoordinator.resultURL,
            \BackgroundBurnedExportCoordinator._resultURL,
            \BackgroundBurnedExportCoordinator.isDetailPresented,
            \BackgroundBurnedExportCoordinator._isDetailPresented,
            \BackgroundBurnedExportCoordinator.isUnsavedResultPromptPresented,
            \BackgroundBurnedExportCoordinator._isUnsavedResultPromptPresented,
            \BackgroundBurnedExportCoordinator.isMinimizedToBackgroundChip,
            \BackgroundBurnedExportCoordinator._isMinimizedToBackgroundChip
        ]
    }
}
