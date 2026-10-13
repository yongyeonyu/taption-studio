import AVFoundation
import Combine
import Foundation
import Photos
import TaptionSpeechPolicy
import UIKit

/// Foreground group-card publication policy. Navigation and playback do not
/// create an individual project; only a changed document is promoted.
@MainActor
final class BatchCaptionQueueEditorSession {
    let workingURL: URL
    let individualURL: URL
    let collection: BatchCaptionQueueAccessReference
    let displayName: String
    let projectIdentity: String
    private let publish: (URL) async throws -> Void
    private(set) var pendingPublication = false
    private(set) var savedURL: URL?

    init(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem, workingURL: URL,
         publish: @escaping (URL) async throws -> Void) throws {
        guard let collection = job.collectionFolder,
              let individualURL = try BatchCaptionCollectionStore.individualProjectURL(job: job, item: item) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        self.workingURL = workingURL.standardizedFileURL
        self.individualURL = individualURL.standardizedFileURL
        self.collection = collection
        self.displayName = item.displayName
        self.projectIdentity = "collection:\(job.id.uuidString):child:\(item.id.uuidString)"
        self.publish = publish
        if item.hasIndividualProject { savedURL = self.individualURL }
    }

    func owns(_ url: URL?) -> Bool {
        guard let url = url?.standardizedFileURL else { return false }
        return url == workingURL || url == individualURL
    }

    func finishPublication(at url: URL) async throws {
        savedURL = url
        pendingPublication = true
        try await publish(url)
        pendingPublication = false
    }
}

/// Bridges the queue to existing media, recognition, project and export owners.
/// No caption engine or project schema is implemented by the batch feature.
@MainActor
final class BatchCaptionQueueProcessingAdapter {
    private let model: ContentViewModel
    private let editorModel: ContentViewModel
    private let store: BatchCaptionQueueStore
    private weak var queue: BatchCaptionQueueCoordinator?
    private let translationRunner: @MainActor (SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult
    private let translationProgress: () -> Double?
    private let translationCancellation: () -> Void
    private let selectTranslationModel: (String) -> Void
    private var progressSubscription: AnyCancellable?
    private var livePreview: BatchCaptionQueueLivePreview?
    private var previewTask: Task<Void, Never>?
    private var previewOpenID: UUID?
    private var previewSource: (jobID: UUID, source: BatchCaptionQueueSource)?

    private var isUneditedSourcePreview: Bool {
        guard let previewSource, queue?.job.id == previewSource.jobID,
              editorModel.loadedAISSProjectURL == nil,
              !editorModel.hasUnsavedQueueIndividualContentChanges else { return false }
        switch previewSource.source {
        case .file(let file):
            return editorModel.selectedVideoURL?.standardizedFileURL == file.url.standardizedFileURL
        case .photos(let identifier):
            return editorModel.selectedPhotoLibraryVideoIdentifier == identifier
        }
    }

    var canContinueWithoutBackgroundGPU: Bool {
        guard let queue, let id = queue.activeItemID,
              let item = queue.job.items.first(where: { $0.id == id }) else { return false }
        switch item.phase {
        case .analyzing: return model.autoCaptionMenuRunState.activeStage == .vad
        case .saving, .snapshotting: return true
        default: return false
        }
    }

    init(model: ContentViewModel, queue: BatchCaptionQueueCoordinator,
         translationRunner: @escaping @MainActor (SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult,
         translationProgress: @escaping () -> Double?, translationCancellation: @escaping () -> Void,
         selectTranslationModel: @escaping (String) -> Void) {
        editorModel = model
        // Persisted preferences/backups for a headless job must not replace the
        // editor's defaults, recent projects or media-session backup.
        let workerRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BatchCaptionQueue/Worker", isDirectory: true)
        self.model = ContentViewModel(batchCaptionQueueWorker: true,
            subtitleStyleSettings: model.subtitleStyleSettings,
            editorInterfaceSettings: model.editorInterfaceSettings,
            recentProjectStore: RecentProjectStore(storageKey: "batch_caption_queue_worker_recents"),
            editorInterfaceSettingsStore: EditorInterfaceSettingsStore(storageKey: "batch_caption_queue_worker_settings"),
            editorInterfaceUserSettingsStore: EditorInterfaceUserSettingsStore(baseDirectoryURL: workerRoot),
            subtitleStyleUserSettingsStore: SubtitleStyleUserSettingsStore(baseDirectoryURL: workerRoot),
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: workerRoot.appendingPathComponent("Backups")))
        self.model.batchCaptionQueueOwnsDurability = true
        self.queue = queue
        store = queue.store
        self.translationRunner = translationRunner
        self.translationProgress = translationProgress
        self.translationCancellation = translationCancellation
        self.selectTranslationModel = selectTranslationModel
        editorModel.shouldSkipUneditedQueueProjectSave = { [weak self] in self?.isUneditedSourcePreview == true }
    }

    func prepareCutExport(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) async throws -> CollectionCutExportCoordinator.PreparedChild {
        var scoped = beginAccess(job: job, item: item)
        var handedOff = false
        defer {
            model.exitEditorSession()
            if !handedOff { endAccess(scoped) }
        }
        if let previous = item.sourceFingerprint,
           !BatchCaptionQueueSourceFingerprint.matches(previous, try sourceFingerprint(item.source)) {
            throw BatchCaptionQueueError.sourceChanged
        }
        let editingURL = try await store.editableProjectURL(job: job, item: item)
        let url = try await store.cutInputSnapshot(from: editingURL, jobID: job.id, itemID: item.id)
        model.exitEditorSession()
        guard model.loadFCPXMLProject(from: url) else { throw BatchCaptionQueueError.invalidSnapshot }
        try await awaitProjectMedia(using: model)
        try Task.checkCancellation()
        guard model.loadedAISSProjectURL?.standardizedFileURL == url.standardizedFileURL,
              model.nleClipTransitions.isEmpty, model.timelineFillerState.isEmpty else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let clips = model.nleTimelineClips.sorted {
            ($0.timelineStartFrame, $0.order) < ($1.timelineStartFrame, $1.order)
        }
        _ = try SmartCutTimelineRequestBuilder.clipRanges(clips: clips, timelineFPS: model.nleTimelinePrimaryFPS)
        var assets: [AVAsset?] = []
        for clip in clips {
            try Task.checkCancellation()
            if let asset = model.nleRuntimeAssetByClipID[clip.id] ?? model.fileBackedRuntimeAsset(for: clip) {
                assets.append(asset)
            } else if let source = clip.sourceURL,
                      let identifier = PhotoLibraryVideoPlaybackPipeline.candidateLocalIdentifiers(from: source.absoluteString).first {
                assets.append(try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier).asset)
            } else { throw SmartCutVideoExportError.missingVideoTrack }
        }
        let binding = try await Task.detached(priority: .utility) {
            try BatchCaptionCollectionStore.originalBinding(for: editingURL)
        }.value
        if let binding {
            let original = try binding.original.resolve()
            if original.startAccessingSecurityScopedResource() { scoped.append(original) }
            assets = try await SmartCutOriginalSourceAdapter.replacingProxyAssets(clips: clips, assets: assets, binding: binding)
        } else if case .file(let reference) = item.source,
                  ["lrf", "lrv"].contains(reference.url.pathExtension.lowercased()) {
            guard let original = item.originalSource else {
                throw SmartCutVideoExportError.incompatibleSources("collection_proxy_original_not_linked")
            }
            let originalURL = try original.resolve()
            if originalURL.startAccessingSecurityScopedResource() { scoped.append(originalURL) }
            assets = try await SmartCutOriginalSourceAdapter.replacingProxyAssets(clips: clips, assets: assets,
                binding: .init(proxyURL: try reference.resolve(), original: original))
        }
        let resolved = try assets.map { asset -> AVAsset in
            guard let asset else { throw SmartCutVideoExportError.missingVideoTrack }
            return asset
        }
        guard let first = resolved.first else { throw SmartCutVideoExportError.noSegments }
        let metadata = await VideoFileMetadata.loadCore(from: first).metadata
        let subtitles = model.effectiveSubtitlePresentationSubtitles(
            for: model.correctedSubtitlesForCurrentFPS())
        let cues = SmartCutTimelineRequestBuilder.cues(subtitles: subtitles, fps: model.nleTimelinePrimaryFPS)
        try Task.checkCancellation()
        let result = CollectionCutExportCoordinator.PreparedChild(id: item.id,
            name: item.displayName, clips: clips, assets: resolved, cues: cues, subtitles: subtitles,
            fps: model.nleTimelinePrimaryFPS, outputFPS: metadata.fps,
            sourceSize: metadata.resolution, accessURLs: scoped)
        handedOff = true
        return result
    }

    func cancel() {
        // Pausing the queue must not cancel the independent editor open.
        translationCancellation()
        model.stopCombinedAutoCaptionMenuRun(reason: "caption_queue_pause")
        model.stopAudioEnhancement()
        model.mediaOpenPreparationTask?.cancel()
        model.metadataLoadTask?.cancel()
    }

    func cancelForegroundPreview() {
        guard previewOpenID != nil else { return }
        previewTask?.cancel()
        editorModel.mediaOpenPreparationTask?.cancel()
        editorModel.metadataLoadTask?.cancel()
    }

    func preview(_ item: BatchCaptionQueueItem, job: BatchCaptionQueueJob) {
        guard queue?.isPanelVisible == true, queue?.isForegroundOpening != true else { return }
        guard item.canOpen || (item.phase == .ready && queue?.canEditQueue == true) else { return }
        let previous = previewTask
        previous?.cancel()
        let openID = UUID()
        previewOpenID = openID
        queue?.beginForegroundOpen(openID)
        previewTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.previewOpenID == openID { self.previewOpenID = nil }
                self.queue?.finishForegroundOpen(openID)
            }
            if let previous { await previous.value }
            do {
                try Task.checkCancellation()
                try await self.protectCurrentEditor()
                self.livePreview?.end()
                self.livePreview = nil
                try Task.checkCancellation()
                guard self.queue?.job.id == job.id, self.queue?.ownsForegroundOpen(openID) == true else {
                    throw CancellationError()
                }
                let scoped = self.beginAccess(job: job, item: item)
                defer { self.endAccess(scoped) }
                if item.canOpen {
                    // Editing a completed item may never mutate retry checkpoints.
                    let url = try await self.store.editableProjectURL(job: job, item: item)
                    try Task.checkCancellation()
                    guard self.queue?.job.id == job.id, self.queue?.ownsForegroundOpen(openID) == true else {
                        throw CancellationError()
                    }
                    self.editorModel.exitEditorSession()
                    self.editorModel.batchCaptionQueueEditorSession = nil
                    if job.collectionFolder != nil {
                        self.editorModel.batchCaptionQueueEditorSession = try BatchCaptionQueueEditorSession(
                            job: job, item: item, workingURL: url,
                            publish: { [weak queue = self.queue] project in
                                guard let queue else { throw CancellationError() }
                                try await queue.didSaveUserEditedItem(item.id, jobID: job.id,
                                    analysisGeneration: item.analysisGeneration ?? 0, project: project)
                            })
                    }
                    guard self.editorModel.loadFCPXMLProject(from: url) else { throw BatchCaptionQueueError.invalidSnapshot }
                    try await self.awaitProjectMedia(using: self.editorModel)
                    guard self.editorModel.loadedAISSProjectURL?.resolvingSymlinksInPath().standardizedFileURL
                            == url.resolvingSymlinksInPath().standardizedFileURL,
                          self.editorModel.isVideoLoaded,
                          self.editorModel.videoState.totalFrames > 0 else {
                        throw BatchCaptionQueueError.invalidSnapshot
                    }
                    if job.collectionFolder != nil, item.hasIndividualProject {
                        self.editorModel.recentProjects = self.editorModel.recentProjectStore.recordProject(
                            url: url, sourceKind: .collectionChildProject, displayName: item.displayName,
                            projectIdentity: "collection:\(job.id.uuidString):child:\(item.id.uuidString)")
                    }
                } else {
                    self.editorModel.batchCaptionQueueEditorSession = nil
                    try await self.openSource(item, using: self.editorModel)
                }
                try Task.checkCancellation()
                guard self.queue?.job.id == job.id, self.queue?.ownsForegroundOpen(openID) == true else {
                    throw CancellationError()
                }
                // Input remains locked until media preparation returns. Its
                // hydration must not be mistaken for a user document edit.
                self.editorModel.resetSubtitleSaveBaseline()
                self.previewSource = (job.id, item.source)
                self.queue?.didOpenForegroundItem(item, jobID: job.id)
                self.editorModel.logAutomation("caption_queue_foreground_opened", fields: [
                    "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
                    "queue_running": .bool(self.queue?.isRunning == true),
                    "independent_edit_copy": .bool(item.canOpen)])
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.queue?.job.id == job.id else { return }
                self.queue?.message = error.localizedDescription
            }
        }
    }

    func run(job: BatchCaptionQueueJob, item original: BatchCaptionQueueItem,
             checkpoint: @escaping BatchCaptionQueueCoordinator.Checkpoint) async throws -> BatchCaptionQueueItem {
        guard let settings = job.settings else { throw BatchCaptionQueueError.invalidSnapshot }
        let executionID = queue?.executionID
        try Task.checkCancellation()
        let scoped = beginAccess(job: job, item: original)
        defer {
            endAccess(scoped)
            progressSubscription = nil
            livePreview?.end()
            // Keep only the current worker media resident alongside the editor.
            model.exitEditorSession()
        }
        var item = original
        item.error = nil
        item.failureDetail = nil
        item.phase = .preparing
        try await checkpoint(item)
        let itemStartedAt = ProcessInfo.processInfo.systemUptime
        model.logAutomation("caption_queue_item_started", fields: [
            "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString)
        ])
        let savedSRT = try await store.srtURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        let savedMovie = try await store.movieURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        let validSRT = await store.validates(item.srtProof, at: savedSRT)
        let validMovie = await store.validates(item.movieProof, at: savedMovie)
        var validProject = false
        if item.hasProjectSnapshot {
            validProject = try await store.validatesProject(item.projectProofs, jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        }
        let deliveryOnly = BatchCaptionQueueProjectProofs.canReuseOutputs(item: item,
            requiredStages: settings.stages, projectIsValid: validProject,
            srtIsValid: validSRT, movieIsValid: validMovie)
        if !deliveryOnly {
        let fingerprint = try sourceFingerprint(item.source)
        if let previous = item.sourceFingerprint {
            let matches = BatchCaptionQueueSourceFingerprint.matches(previous, fingerprint)
            model.logAutomation("caption_queue_source_validation", fields: [
                "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
                "expected_fingerprint": .string(previous), "current_fingerprint": .string(fingerprint),
                "matches": .bool(matches), "path_alias_only": .bool(matches && previous != fingerprint)
            ])
            guard matches else { throw BatchCaptionQueueError.sourceChanged }
        }
        item.sourceFingerprint = BatchCaptionQueueSourceFingerprint.canonical(fingerprint)

        // Persisted engine outputs are reusable only with an intact native
        // checkpoint. Reopening a damaged bundle must never silently degrade
        // into a successful recognition with zero subtitles.
        let canRestore = validProject
        if !canRestore, item.srtDelivered, let deliveredProof = item.srtProof {
            // Early SRT delivery may outlive an interrupted movie render. If
            // its native checkpoint later needs regeneration, replace only
            // bytes that still match this queue-owned delivery proof.
            item.replaceableSRTProof = deliveredProof
        }
        if canRestore {
            let url = try await store.projectURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
            model.exitEditorSession()
            guard model.loadFCPXMLProject(from: url) else { throw BatchCaptionQueueError.invalidSnapshot }
            // The project sidecar restores these ranges synchronously. Media
            // reattachment clears its visible waveform/VAD state while loading,
            // so retain only a verified completed VAD checkpoint across it.
            let checkpointedSpeechRanges = item.completedStages.contains(.vad)
                ? model.waveformSpeechRanges : []
            try await awaitProjectMedia(using: model)
            if !checkpointedSpeechRanges.isEmpty,
               original.sourceFingerprint != nil,
               model.loadedAISSProjectURL?.standardizedFileURL == url.standardizedFileURL {
                model.restoreQueueCheckpointedSpeechRanges(checkpointedSpeechRanges)
            }
        } else if let edited = item.reanalysisProject {
            BatchCaptionQueueProjectProofs.invalidateStageResults(in: &item)
            let url = try edited.resolve()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            model.exitEditorSession()
            guard model.loadFCPXMLProject(from: url) else { throw BatchCaptionQueueError.invalidSnapshot }
            try await awaitProjectMedia(using: model)
        } else {
            BatchCaptionQueueProjectProofs.invalidateStageResults(in: &item)
            try await openSource(item, using: model)
        }
        try Task.checkCancellation()
        if item.reanalysisProject != nil {
            // Even one retained, trimmed clip must be recognized from its
            // edited timeline rather than the complete referenced source.
            model.scheduleNLEMultisourcePlayerRebuild(
                reason: "caption_queue_edited_reanalysis",
                preservesExistingSpeechRanges: true,
                preservesExistingWaveform: true,
                forcesEditedQueueComposition: true
            )
            try await awaitProjectMedia(using: model)
            guard model.currentWhisperMenuRecognitionSource()?.recognitionMediaSource == "nle_player_asset" else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
        }
        guard model.videoState.totalFrames > 0, model.isVideoLoaded else { throw BatchCaptionQueueError.missingSource }
        if !canRestore || item.media.duration <= 0 || item.media.fps <= 0 {
            item.media = .init(duration: model.videoState.durationFrameTime, fps: model.videoState.normalizedFPS,
                width: Int(model.videoState.resolution.width), height: Int(model.videoState.resolution.height))
        }
        try await BatchCaptionQueueWorkerConfiguration.awaitInstallationPublication(from: editorModel)
        BatchCaptionQueueWorkerConfiguration.apply(settings, to: model, installedIn: editorModel,
            preservingTranslation: item.completedStages.contains(.translation),
            selectTranslationModel: selectTranslationModel)
        try await protectCurrentEditor()
        try Task.checkCancellation()
        livePreview?.end()
        let followedItemID = item.id
        let followedJobID = job.id
        livePreview = BatchCaptionQueueLivePreview(worker: model, editor: editorModel,
            isCurrent: { [weak queue] in
                queue?.job.id == followedJobID && queue?.activeItemID == followedItemID
                    && queue?.executionID == executionID && queue?.isPanelVisible == true
            })
        queue?.followProcessingItem(item.id, jobID: job.id)
        livePreview?.begin()
        if AutoCaptionPowerDeviceSnapshot.currentRoute() != .externalPower {
            queue?.message = BatchCaptionQueueStrings.batteryWarning
            model.logAutomation("caption_queue_power_warning", fields: [
                "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
                "power_route": .string(AutoCaptionPowerDeviceSnapshot.currentRoute().rawValue),
                "status": .string("continuing")])
        }
        model.logAutomation("caption_queue_recognition_preflight", fields: [
            "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
            "requested_model_ids": .string(model.whisperRecognitionMenuState.modelSelectionOrder.map(\.rawValue).joined(separator: ",")),
            "installed_model_ids": .string(model.whisperRecognitionMenuState.installedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
            "start_action": .string(String(describing: STTRecognitionPopupInteractionPolicy.startTap(state: model.whisperRecognitionMenuState))),
            "runtime_status": .string("not_run")
        ])
        item.phase = .analyzing
        try await checkpoint(item)
        queue?.updateProgress(0.1, force: true)
        let itemID = item.id
        progressSubscription = model.$autoCaptionMenuRunState.sink { [weak self] state in
            guard let self, self.queue?.activeItemID == itemID,
                  self.queue?.executionID == executionID else { return }
            let active: Double? = state.activeStage == .autoCaption
                ? self.model.whisperRecognitionMenuState.progressFraction : nil
            self.livePreview?.publish()
            self.queue?.updateProgress(0.1 + 0.5 * state.overallProgress(activeStageProgress: active))
        }
        let projectURL = try await store.projectURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        model.startCombinedAutoCaptionMenuRun(
            translationRunner: translationRunner, translationProgress: translationProgress,
            translationCancellation: translationCancellation, completedStages: Set(item.completedStages),
            stopsAfterFailure: true, skipsEmptySpeechConsumers: true,
            preservesEditedCuts: item.reanalysisProject != nil,
            onStageWillStart: { [weak self] stage in
                guard let self else { throw CancellationError() }
                if stage != .vad { try self.requireForegroundOrBackgroundGPU() }
            },
            onStageCompleted: { [self] stage in
                try Task.checkCancellation()
                livePreview?.publish()
                // Save the native result before marking the stage durable.
                guard await model.saveProjectAsFCPXML(to: projectURL, reason: "caption_queue_checkpoint", silent: true) else {
                    throw BatchCaptionQueueError.stageFailed(model.statusMessage)
                }
                try Task.checkCancellation()
                item.hasProjectSnapshot = true
                do {
                    item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
                } catch {
                    let diagnostic = error as NSError
                    model.logAutomation("caption_queue_checkpoint_failed", fields: [
                        "stage": .string(stage.rawValue), "operation": .string("native_proof_capture"),
                        "error": .string(error.localizedDescription),
                        "error_domain": .string(diagnostic.domain), "error_code": .int(diagnostic.code),
                        "failed_path": .string(diagnostic.userInfo[NSFilePathErrorKey] as? String ?? ""),
                        "underlying_error": .string((diagnostic.userInfo[NSUnderlyingErrorKey] as? NSError)?.localizedDescription ?? "")])
                    throw error
                }
                if !item.completedStages.contains(stage) { item.completedStages.append(stage) }
                // Auto Caption can finish after its concurrent cut lane. The
                // saved native checkpoint already contains that cut result;
                // record both stages together so a pause cannot repeat the scan.
                if stage == .autoCaption, settings.stages.contains(.cutAnalysis),
                   let cutRequestID = model.combinedAutoCaptionConcurrentCutAnalysisRequestID,
                   model.cutBoundaryDetectionLastTerminalRequestID == cutRequestID,
                   (model.cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_ok")
                    || model.cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_empty")) {
                    if !item.completedStages.contains(.cutAnalysis) { item.completedStages.append(.cutAnalysis) }
                    model.logAutomation("caption_queue_concurrent_cut_checkpointed", fields: [
                        "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
                        "cut_request_id": .string(cutRequestID.uuidString)
                    ])
                }
                if stage == .autoCaption { item.subtitleCount = captionCount() }
                try await checkpoint(item)
            }
        )
        guard let analysisTask = model.combinedAutoCaptionMenuRunTask else { throw BatchCaptionQueueError.invalidSnapshot }
        await withTaskCancellationHandler(operation: { await analysisTask.value }, onCancel: { [weak self] in
            Task { @MainActor in self?.model.stopCombinedAutoCaptionMenuRun(reason: "caption_queue_cancelled") }
        })
        try Task.checkCancellation()
        let result = model.autoCaptionMenuRunState
        if let failure = result.failures.first {
            let detail = failure.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw BatchCaptionQueueStageFailure(stage: failure.stage, reason: failure.reason.rawValue,
                detail: detail.isEmpty ? BatchCaptionQueueStrings.unavailable : detail)
        }
        guard Set(settings.stages).isSubset(of: Set(item.completedStages)) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        item.subtitleCount = captionCount()
        }
        item.phase = .snapshotting
        try await checkpoint(item)

        let output = try BatchCaptionQueueOutputDestinations.directories(job: job, item: item)
        if item.outputNames == nil {
            var unavailable = try await Task.detached(priority: .utility) {
                try BatchCaptionQueueOutputDestinations.unavailableNames(job: job, item: item)
            }.value
            if case .photos = item.source {
                let photoNames = try await Task.detached(priority: .utility) {
                    try BatchCaptionQueuePhotosDelivery.existingNames()
                }.value
                unavailable.formUnion(photoNames)
            }
            item.outputNames = BatchCaptionQueueOutputNamePlanner.reserve(stem: item.stem, unavailable: unavailable)
            try await checkpoint(item)
        }
        guard let names = item.outputNames else { throw BatchCaptionQueueError.invalidSnapshot }
        let srtURL = try await store.srtURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        let movieURL = try await store.movieURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        if !(await store.validates(item.srtProof, at: srtURL)) {
            let captions = model.effectiveSubtitlePresentationSubtitles(for: model.correctedSubtitlesForCurrentFPS())
                .filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let mode: SRTSpeakerColorMode = settings.project.editorInterfaceSettings.subtitleSaveFormat == .speakerColorTags
                ? .speakerColorTags : .plain
            let srt = SRTExport.contents(for: captions, speakerColorMode: mode, styleSettings: settings.project.subtitleStyle)
            item.srtProof = try await store.writeSRT(srt, jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
            try await checkpoint(item)
        }
        guard let srtProof = item.srtProof else { throw BatchCaptionQueueError.invalidSnapshot }
        // Deliver the durable subtitle result before burning the movie so a
        // long render does not delay access to the already completed captions.
        // The receipt is checkpointed independently for interruption/retry.
        let srtDestination = output.subtitles.appendingPathComponent(names.srtFilename)
        if item.srtDelivered, item.srtDeliveryURL?.standardizedFileURL != srtDestination.standardizedFileURL {
            item.srtDelivered = false
            try await checkpoint(item)
        }
        try await store.deliverFile(from: srtURL, to: srtDestination, proof: srtProof,
            replacing: item.replaceableSRTProof)
        item.srtDelivered = true
        item.srtDeliveryURL = srtDestination
        try await checkpoint(item)
        model.logAutomation("caption_queue_srt_delivered", fields: [
            "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
            "elapsed_seconds": .double(max(0, ProcessInfo.processInfo.systemUptime - itemStartedAt))
        ])
        if !item.isNoSpeech, !(await store.validates(item.movieProof, at: movieURL)) {
            try requireForegroundOrBackgroundGPU()
            item.phase = .exporting
            try await checkpoint(item)
            let movieStartedAt = ProcessInfo.processInfo.systemUptime
            model.logAutomation("caption_queue_movie_render_started", fields: [
                "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString)
            ])
            let captions = model.effectiveSubtitlePresentationSubtitles(for: model.correctedSubtitlesForCurrentFPS())
            let plan = try SubtitleVideoExportRenderer.makePlan(
                subtitles: captions, settings: settings.project.subtitleStyle, outputFormat: .mov,
                widthMode: .matchLoadedVideo, customWidth: nil,
                loadedVideoWidth: item.media.width, loadedVideoHeight: item.media.height,
                loadedVideoDuration: item.media.duration, canvasSettings: settings.project.videoCanvasDisplaySettings,
                presentationReferenceWidth: model.subtitleExportPresentationReferenceWidth,
                sourceDisplayName: item.displayName, fallbackBaseName: item.stem, fps: item.media.fps
            )
            let priorityOwner = UUID()
            WordCorrectionAppleReviewRuntime.notePriorityWork(true, owner: priorityOwner, kind: "queue_export")
            defer { WordCorrectionAppleReviewRuntime.clearPriorityWork(owner: priorityOwner) }
            let rendered = try await SubtitleVideoExportRenderer.renderWithDiagnostics(
                plan: plan, subtitles: captions, settings: settings.project.subtitleStyle,
                reportProgress: { [weak queue] fraction in
                    await MainActor.run {
                        guard queue?.activeItemID == original.id, queue?.job.id == job.id,
                              queue?.executionID == executionID, queue?.isRunning == true else { return }
                        queue?.updateProgress(0.6 + 0.3 * fraction)
                    }
                }, forceActualRenderInTests: true
            )
            defer { try? FileManager.default.removeItem(at: rendered.0) }
            try Task.checkCancellation()
            item.movieProof = try await store.retainMovie(from: rendered.0, jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
            try await checkpoint(item)
            model.logAutomation("caption_queue_movie_rendered", fields: [
                "item_id": .string(item.id.uuidString), "fps": .double(item.media.fps),
                "duration": .double(item.media.duration), "encoder": .string(rendered.1.encodingBackend),
                "sha256": .string(item.movieProof?.sha256 ?? ""),
                "elapsed_seconds": .double(max(0, ProcessInfo.processInfo.systemUptime - movieStartedAt))
            ])
        }
        item.phase = .saving
        try await checkpoint(item)
        queue?.updateProgress(0.92, force: true)
        // Delivery is idempotent per output. A partial success is retained even
        // when the other destination disappears or the app is interrupted.
        if !item.isNoSpeech {
            guard let proof = item.movieProof else { throw BatchCaptionQueueError.invalidSnapshot }
            switch item.source {
            case .file:
                guard let movieFolder = output.movie else { throw BatchCaptionQueueError.invalidSnapshot }
                try await store.deliverFile(from: movieURL, to: movieFolder.appendingPathComponent(names.movieFilename), proof: proof,
                    replacing: item.replaceableMovieProof)
            case .photos:
                let receipt = try await store.photosReceipt(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID) ?? item.photosAssetIdentifier
                if item.photosDeliveryAttempted || receipt != nil {
                    item.photosAssetIdentifier = try await BatchCaptionQueuePhotosDelivery.reconcile(
                        identifier: receipt, filename: names.movieFilename, proof: proof
                    )
                }
                if item.photosAssetIdentifier == nil {
                    item.photosDeliveryAttempted = true
                    try await checkpoint(item)
                    let identifier = try await PhotoLibraryVideoSavePipeline.saveVideo(at: movieURL, originalFilename: names.movieFilename)
                    // Receipt is journaled even when cancellation has revoked
                    // the run callback. Recovery checks this before saving again.
                    try await store.recordPhotosReceipt(identifier, jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
                    item.photosAssetIdentifier = identifier
                    guard try await BatchCaptionQueuePhotosDelivery.reconcile(identifier: identifier,
                        filename: names.movieFilename, proof: proof) == identifier else {
                        throw BatchCaptionQueueError.ambiguousDelivery
                    }
                }
            }
            item.movieDelivered = true
            try await checkpoint(item)
        }
        try Task.checkCancellation()
        item.phase = item.isNoSpeech ? .noSpeech : .completed
        model.logAutomation("caption_queue_item_completed", fields: [
            "job_id": .string(job.id.uuidString), "item_id": .string(item.id.uuidString),
            "subtitle_count": .int(item.subtitleCount ?? 0), "srt_saved": .bool(item.srtDelivered),
            "movie_saved": .bool(item.movieDelivered), "srt_name": .string(names.srtFilename),
            "movie_name": .string(names.movieFilename), "photos_asset_id": .string(item.photosAssetIdentifier ?? "")
        ])
        return item
    }

    func prepareReanalysis(_ item: BatchCaptionQueueItem, job: BatchCaptionQueueJob) async throws
        -> (url: URL, proofs: [String: BatchCaptionQueueFileProof]) {
        guard queue?.canEditQueue == true, item.canOpen, queue?.job.id == job.id else { throw CancellationError() }
        queue?.beginForegroundOpen(item.id)
        defer { queue?.finishForegroundOpen(item.id) }
        defer { model.exitEditorSession() }
        try await protectCurrentEditor()
        guard queue?.ownsForegroundOpen(item.id) == true else { throw CancellationError() }
        let editable = try await store.editableProjectURL(job: job, item: item)
        guard queue?.ownsForegroundOpen(item.id) == true else { throw CancellationError() }
        model.exitEditorSession()
        guard model.loadFCPXMLProject(from: editable) else { throw BatchCaptionQueueError.invalidSnapshot }
        try await awaitProjectMedia(using: model)
        guard queue?.job.id == job.id,
              queue?.ownsForegroundOpen(item.id) == true,
              model.loadedAISSProjectURL?.resolvingSymlinksInPath().standardizedFileURL == editable.resolvingSymlinksInPath().standardizedFileURL else {
            throw CancellationError()
        }
        let input = try await store.reanalysisInputURL(job: job, item: item)
        guard await model.saveProjectAsFCPXML(to: input, reason: "caption_queue_reanalysis_input", silent: true) else {
            throw BatchCaptionQueueError.stageFailed(model.statusMessage)
        }
        let proofs = try await store.captureReanalysisProofs(at: input)
        guard queue?.ownsForegroundOpen(item.id) == true else { throw CancellationError() }
        return (input, proofs)
    }

    func protectCurrentEditor() async throws {
        editorModel.subtitleAutosaveTask?.cancel()
        if let task = editorModel.subtitleAutosaveTask { await task.value }
        editorModel.subtitleAutosaveTask = nil
        guard editorModel.isVideoLoaded else { return }
        if livePreview?.ownsEditor == true && !editorModel.hasUnsavedQueueIndividualContentChanges { return }
        if isUneditedSourcePreview { return }
        if editorModel.batchCaptionQueueEditorSession?.owns(editorModel.loadedAISSProjectURL) == true,
           !editorModel.hasUnsavedPersistenceMetadataChanges,
           editorModel.batchCaptionQueueEditorSession?.pendingPublication != true { return }
        guard await editorModel.saveCurrentProjectAsFCPXMLForSaveAction(reason: "caption_queue_transition") else {
            throw BatchCaptionQueueError.stageFailed(editorModel.statusMessage)
        }
    }

    private func openSource(_ item: BatchCaptionQueueItem, using model: ContentViewModel) async throws {
        try Task.checkCancellation()
        model.exitEditorSession()
        switch item.source {
        case .file(let reference):
            let url = (try? reference.resolve()) ?? reference.url
            try await Task.detached(priority: .userInitiated) {
                var error: NSError?
                NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { _ in }
                if let error { throw error }
                guard FileManager.default.fileExists(atPath: url.path) else { throw BatchCaptionQueueError.missingSource }
            }.value
            try Task.checkCancellation()
            model.loadVideoDirectlyIfAllowed(from: url, displayName: item.displayName, skipAV1Prompt: false,
                allowsInteractivePrompts: false)
        case .photos(let identifier):
            let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
            try Task.checkCancellation()
            model.openPhotoLibraryVideoDirectlyIfAllowed(video, skipAV1Prompt: false, allowsInteractivePrompts: false)
        }
        if let preparation = model.mediaOpenPreparationTask { await preparation.value }
        try Task.checkCancellation()
        if model.av1TranscodingPrompt != nil {
            model.av1TranscodingPrompt = nil
            throw BatchCaptionQueueError.stageFailed(BatchCaptionQueueStrings.unavailable)
        }
        try await awaitProjectMedia(using: model)
        guard model.videoState.totalFrames > 0 else { throw BatchCaptionQueueError.stageFailed(model.statusMessage) }
    }

    func awaitProjectMedia(using requestedModel: ContentViewModel? = nil) async throws {
        let model = requestedModel ?? editorModel
        try Task.checkCancellation()
        if let task = model.nlePhotoLibraryRuntimeReattachmentTask { await task.value }
        if let task = model.directProjectOpenPlayerPreparationTask { await task.value }
        // Metadata can create the composition task. Its player-ready handoff
        // can then replace the waveform and reset VAD, so drain in owner order.
        if let task = model.metadataLoadTask { await task.value }
        if let task = model.nleMultisourceCompositionTask { await task.value }
        if let task = model.deferredWaveformStartTask { await task.value }
        if let task = model.waveformCachedPreviewTask { await task.value }
        if let task = model.waveformLoadTask { await task.value }
        try Task.checkCancellation()
        // A decoded result precedes its main-actor presentation callback.
        // Wait for that owner's actual terminal publication, not progress text.
        if model.waveformLoadState.isLoading {
            for await state in model.waveformPresentationStore.$state.values {
                try Task.checkCancellation()
                if !state.loadState.isLoading { break }
            }
        }
        try Task.checkCancellation()
        if case .cancelled = model.waveformLoadState { throw CancellationError() }
    }

    private func captionCount() -> Int {
        model.subtitles.filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    private func requireForegroundOrBackgroundGPU() throws {
        guard UIApplication.shared.applicationState != .active,
              !ContinuedAnalysisTaskCoordinator.shared.allowsBackgroundGPU else { return }
        ContinuedAnalysisTaskCoordinator.shared.logBackgroundGPUState(
            context: "queue_gpu_stage_blocked", fields: [
                "analysis_stage": .string(String(describing: model.autoCaptionMenuRunState.activeStage))
            ]
        )
        queue?.pause(systemInitiated: true)
        throw CancellationError()
    }

    private func beginAccess(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) -> [URL] {
        var references = job.folderAccesses
        if let output = job.photosOutputFolder { references.append(output) }
        if let collection = job.collectionFolder { references.append(collection) }
        if let edited = item.reanalysisProject { references.append(edited) }
        if case .file(let reference) = item.source { references.append(reference) }
        return references.compactMap { reference in
            guard let url = try? reference.resolve(), url.startAccessingSecurityScopedResource() else { return nil }
            return url
        }
    }

    private func endAccess(_ urls: [URL]) { urls.forEach { $0.stopAccessingSecurityScopedResource() } }

    private func sourceFingerprint(_ source: BatchCaptionQueueSource) throws -> String {
        switch source {
        case .file(let reference):
            let url = (try? reference.resolve()) ?? reference.url
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return "\(source.identity):\(values.fileSize ?? -1):\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        case .photos(let identifier):
            guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
                throw BatchCaptionQueueError.missingSource
            }
            return "\(source.identity):\(asset.modificationDate?.timeIntervalSince1970 ?? 0):\(asset.duration):\(asset.pixelWidth)x\(asset.pixelHeight)"
        }
    }
}
