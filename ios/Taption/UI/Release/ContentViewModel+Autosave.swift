import Foundation
import Combine

// MARK: - Subtitle Autosave & Recovery Extension
extension ContentViewModel {
    func scheduleAutosaveBackupIfNeeded() {
        guard !previewMode,
              hasUnsavedPersistenceMetadataChanges else {
            subtitleAutosaveTask?.cancel()
            subtitleAutosaveTask = nil
            return
        }
        guard subtitleAutosaveTask == nil else { return }

        let interval = subtitleAutosaveDebounceInterval
        subtitleAutosaveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                if interval > 0 {
                    let nanoseconds = UInt64((interval * 1_000_000_000).rounded())
                    do {
                        try await Task.sleep(nanoseconds: nanoseconds)
                    } catch {
                        return
                    }
                }
                guard !Task.isCancelled else { return }
                guard !self.previewMode,
                      self.hasUnsavedPersistenceMetadataChanges else {
                    self.subtitleAutosaveTask = nil
                    return
                }
                self.performAutosaveBackup(trigger: .debounce)
                if interval <= 0 {
                    self.subtitleAutosaveTask = nil
                    return
                }
            }
        }
    }

    func performAutosaveBackup(trigger: SubtitleAutosaveTrigger) {
        performAutosaveBackup(reason: trigger.rawValue)
    }

    func performAutosaveBackup(reason: String) {
        guard !previewMode,
              hasUnsavedPersistenceMetadataChanges else {
            return
        }

        let context = subtitleAutosaveContext
        let metadata = SubtitleAutosaveBackupMetadata(
            savedAt: Date(),
            trigger: reason,
            sourceDisplayName: subtitleAutosaveSourceDisplayName,
            subtitleCount: subtitles.filter { !$0.isGap }.count,
            changedSegmentCount: unsavedSubtitleChanges.changedSegmentCount,
            projectPath: loadedAISSProjectURL?.standardizedFileURL.path,
            subtitlePath: activeSRTSaveURL?.standardizedFileURL.path,
            videoPath: selectedVideoURL?.standardizedFileURL.path,
            photoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
            subtitleMetadata: subtitleMetadataSidecarSnapshot
        )

        let env = SubtitleAutosaveBackupEnvironment(
            playheadFrame: videoState.currentFrame,
            zoomScale: timelineZoomScale,
            editHistory: subtitleEditHistory
        )
        let store = subtitleAutosaveBackupStore
        let srtContent = srtExportDocument.content
        let generation = subtitleAutosaveGeneration
        let shouldRecordRecentMediaSession = loadedAISSProjectURL == nil
            && projectEditableFinalTrackURL == nil
            && activeSRTSaveURL != nil
            && (selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
        let recentSubtitleURL = activeSRTSaveURL
        let recentVideoURL = selectedVideoURL
        let recentPhotoLibraryVideoIdentifier = selectedPhotoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        let recentDisplayName = subtitleAutosaveSourceDisplayName

        let writeTask = Task.detached(priority: .background) { () -> (fileSet: SubtitleAutosaveBackupFileSet?, failure: String?) in
            do {
                let fileSet = try store.writeBackup(
                    for: context,
                    metadata: metadata,
                    srtContent: srtContent,
                    env: env
                )
                return (fileSet, nil)
            } catch {
                return (nil, error.localizedDescription)
            }
        }

        Task { [weak self] in
            let result = await writeTask.value
            guard let self else { return }
            guard self.subtitleAutosaveGeneration == generation else {
                Task.detached(priority: .background) {
                    try? store.removeBackup(for: context)
                }
                return
            }
            guard let fileSet = result.fileSet else {
                self.logAutomation(
                    "subtitle_autosave_backup_failed",
                    fields: [
                        "reason": .string(reason),
                        "source_display_name": .string(metadata.sourceDisplayName),
                        "subtitle_count": .int(metadata.subtitleCount),
                        "changed_segment_count": .int(metadata.changedSegmentCount),
                        "status": .string("error"),
                        "failure": .string(result.failure ?? "Unknown autosave failure")
                    ]
                )
                return
            }

            self.logAutomation(
                "subtitle_autosave_backup_saved",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(metadata.sourceDisplayName),
                    "subtitle_count": .int(metadata.subtitleCount),
                    "changed_segment_count": .int(metadata.changedSegmentCount),
                    "backup_filename": .string(fileSet.srtURL.lastPathComponent),
                    "metadata_filename": .string(fileSet.metadataURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )
            if shouldRecordRecentMediaSession,
               let recentSubtitleURL {
                self.recordRecentMediaSessionIfPossible(
                    reason: "autosave_\(reason)",
                    subtitleURL: recentSubtitleURL,
                    videoURL: recentVideoURL,
                    photoLibraryVideoIdentifier: recentPhotoLibraryVideoIdentifier,
                    displayName: recentDisplayName,
                    autosaveContext: context
                )
            }
        }
    }

    func requestSubtitleAutosaveRecoveryRestore() {
        guard pendingSubtitleAutosaveRecoverySnapshot != nil else { return }
        let decision = MonetizationPolicy.decision(for: .autosaveRecovery, state: monetizationState)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "autosave_recovery")
        guard request.shouldShowAd else {
            restoreSubtitleAutosaveRecovery()
            return
        }
        pendingAutosaveRecoveryAdRequest = request
        showAutosaveRecoveryAdRequest(request)
    }

    func showAutosaveRecoveryAdRequest(_ request: AdMobAdapterRequest) {
        if request.adUnit?.provider == .placeholder {
            let result = PlaceholderAdMobAdapter.immediateShowResult(for: request)
            handleAutosaveRecoveryAdGateResult(result, request: request)
            return
        }

        Task { [weak self] in
            guard let self else { return }
            let result = await self.showFullScreenAdRequest(request)
            self.handleAutosaveRecoveryAdGateResult(result, request: request)
        }
    }

    func handleAutosaveRecoveryAdGateResult(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) {
        logAdAdapterResult(result, request: request)
        if let sampleRequest = internalSampleFallbackRequestIfNeeded(
            after: result,
            request: request,
            fallbackEventName: "autosave_recovery_ad_internal_sample_fallback_requested"
        ) {
            pendingAutosaveRecoveryAdRequest = sampleRequest
            showAutosaveRecoveryAdRequest(sampleRequest)
            return
        }

        let shouldContinueWithoutAd = shouldContinueAutosaveRecoveryAfterUnavailableAd(result, request: request)
        guard result.adAllowedToContinue || shouldContinueWithoutAd else {
            pendingAutosaveRecoveryAdRequest = nil
            refreshPlaybackAfterExternalPresentation(reason: "autosave_recovery_ad_unavailable")
            return
        }

        pendingAutosaveRecoveryAdRequest = nil
        refreshPlaybackAfterExternalPresentation(reason: "autosave_recovery_ad_completed")
        restoreSubtitleAutosaveRecovery()
    }

    func shouldContinueAutosaveRecoveryAfterUnavailableAd(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) -> Bool {
        guard result.status == .unavailable || result.status == .failed else {
            return false
        }

        logAutomation(
            "autosave_recovery_ad_fallback_used",
            fields: [
                "placement": .string(request.placement.rawValue),
                "purchase_state": .string(request.purchaseState),
                "ad_format": .string(request.format.rawValue),
                "provider": .string(result.provider.rawValue),
                "status": .string(result.status.rawValue),
                "context": .string(request.context)
            ]
        )
        return true
    }

    func removeAutosaveBackupIfPossible(reason: SubtitleAutosaveTrigger) {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil
        subtitleAutosaveGeneration += 1

        do {
            let removed = try subtitleAutosaveBackupStore.removeBackup(for: subtitleAutosaveContext)
            guard removed else { return }
            logAutomation(
                "subtitle_autosave_backup_removed",
                fields: [
                    "reason": .string(reason.rawValue),
                    "source_display_name": .string(subtitleAutosaveSourceDisplayName),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_autosave_backup_remove_failed",
                fields: [
                    "reason": .string(reason.rawValue),
                    "source_display_name": .string(subtitleAutosaveSourceDisplayName),
                    "status": .string("error"),
                    "failure": .string(error.localizedDescription)
                ]
            )
        }
    }

    func dismissSubtitleAutosaveRecoveryPrompt() {
        guard let snapshot = pendingSubtitleAutosaveRecoverySnapshot else {
            subtitleAutosaveRecoveryPrompt = nil
            return
        }

        subtitleAutosaveRecoveryPrompt = nil
        pendingSubtitleAutosaveRecoverySnapshot = nil
        logAutomation(
            "subtitle_autosave_recovery_dismissed",
            fields: [
                "source_display_name": .string(snapshot.metadata.sourceDisplayName),
                "saved_at": .string(Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt)),
                "status": .string("deferred")
            ]
        )
    }

    func restoreSubtitleAutosaveRecovery() {
        guard let snapshot = pendingSubtitleAutosaveRecoverySnapshot else { return }

        subtitleAutosaveRecoveryPrompt = nil
        pendingSubtitleAutosaveRecoverySnapshot = nil

        if let env = snapshot.env {
            timelineZoomScale = env.zoomScale
            pendingAutosaveRecoveryPlayheadFrame = env.playheadFrame
            if let history = env.editHistory {
                subtitleEditHistory = history
                canUndoSubtitleEdit = history.canUndo
                canRedoSubtitleEdit = history.canRedo
            }
        }

        let restoredEditableSource = restoreAutosaveLinkedSourceIfPossible(from: snapshot.metadata)

        if videoState.totalFrames == 0, let pending = pendingAutosaveRecoveryPlayheadFrame {
            seek(toFrame: pending, exact: true, clearsSelection: false)
            pendingAutosaveRecoveryPlayheadFrame = nil
        }

        let restoredSegments = normalizedImportedSubtitles(
            SRTParser.parse(snapshot.srtContent),
            fps: currentImportedSubtitleNormalizationFPS
        )
        let restoredMetadata = snapshot.metadata.subtitleMetadata
        let appliedRecovery = applyLoadedSubtitleMetadataSidecar(
            restoredMetadata,
            to: restoredSegments,
            sourceURL: activeSRTSaveURL,
            context: "autosave_recovery"
        )

        if !restoredEditableSource {
            savedSubtitleBaseline = SubtitleSavedChangeBaseline([])
        }

        subtitles = appliedRecovery.subtitles
        subtitleStyleSettings = appliedRecovery.styleSettings
        subtitleAutosaveRecoveryContextOverride = snapshot.context
        subtitleAutosaveRecoverySourceDisplayNameOverride = snapshot.metadata.sourceDisplayName
        dismissedSubtitleImportRepairFingerprint = nil
        subtitleImportRepairPrompt = nil
        needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "autosave_recovery")
        autoRepairImportedSubtitleErrorsIfNeeded(context: "autosave_recovery")
        restoredLastEditedSubtitleID = nil
        selectedSubtitleID = nil
        lastPlaybackActiveSubtitleID = nil
        lastPlaybackActiveSubtitleSyncSignature = nil
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        voiceScriptState = VoiceScriptAuthoringState()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil

        if snapshot.env?.editHistory == nil {
            resetSubtitleEditHistory()
        }

        refreshSubtitleUnsavedChanges()
        statusMessage = AppUIStrings.subtitleAutosaveRecoveryAppliedMessage
        logAutomation(
            "subtitle_autosave_recovery_restored",
            fields: [
                "source_display_name": .string(snapshot.metadata.sourceDisplayName),
                "saved_at": .string(Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt)),
                "subtitle_count": .int(snapshot.metadata.subtitleCount),
                "changed_segment_count": .int(snapshot.metadata.changedSegmentCount),
                "restored_editable_source": .bool(restoredEditableSource),
                "restored_video_context": .bool(selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil),
                "status": .string("ok")
            ]
        )
    }

    func checkSubtitleAutosaveRecoveryIfNeeded() {
        guard !didCheckSubtitleAutosaveRecovery,
              subtitleAutosaveRecoveryEnabled,
              !previewMode else {
            return
        }
        didCheckSubtitleAutosaveRecovery = true

        guard isHomeScreen,
              subtitles.isEmpty,
              selectedVideoURL == nil,
              selectedSrtURL == nil,
              loadedAISSProjectURL == nil,
              projectEditableFinalTrackURL == nil else {
            return
        }

        do {
            guard let snapshot = try subtitleAutosaveBackupStore.latestBackup(),
                  Self.isRecoverableAutosaveSnapshot(snapshot) else {
                return
            }
            pendingSubtitleAutosaveRecoverySnapshot = snapshot
            subtitleAutosaveRecoveryPrompt = SubtitleAutosaveRecoveryPromptState(
                sourceDisplayName: snapshot.metadata.sourceDisplayName,
                savedAtDisplayText: Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt),
                subtitleCount: snapshot.metadata.subtitleCount,
                changedSegmentCount: snapshot.metadata.changedSegmentCount
            )
            logAutomation(
                "subtitle_autosave_recovery_prompted",
                fields: [
                    "source_display_name": .string(snapshot.metadata.sourceDisplayName),
                    "saved_at": .string(Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt)),
                    "subtitle_count": .int(snapshot.metadata.subtitleCount),
                    "changed_segment_count": .int(snapshot.metadata.changedSegmentCount),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_autosave_recovery_lookup_failed",
                fields: [
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func restoreAutosaveLinkedSourceIfPossible(
        from metadata: SubtitleAutosaveBackupMetadata
    ) -> Bool {
        var restoredEditableSource = false

        if let projectPath = metadata.projectPath {
            restoredEditableSource = restoreAutosaveProjectIfPossible(projectPath)
        }

        if !restoredEditableSource {
            restoreAutosaveVideoContextIfPossible(from: metadata)
        }

        if !restoredEditableSource,
           let subtitlePath = metadata.subtitlePath {
            let subtitleURL = URL(fileURLWithPath: subtitlePath)
            if FileManager.default.fileExists(atPath: subtitleURL.path) {
                restoredEditableSource = loadSrt(
                    from: subtitleURL,
                    allowCompanionFolderFallback: false
                )
            }
        }

        return restoredEditableSource
    }

    func restoreAutosaveVideoContextIfPossible(
        from metadata: SubtitleAutosaveBackupMetadata
    ) {
        guard selectedVideoURL == nil,
              selectedPhotoLibraryVideoIdentifier == nil else {
            return
        }

        if let photoLibraryVideoIdentifier = metadata.photoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty {
            replaceSelectedPhotoLibraryVideo(with: photoLibraryVideoIdentifier)
            Task {
                await handlePhotoLibraryVideoSelection(localIdentifier: photoLibraryVideoIdentifier)
            }
            return
        }

        if let videoPath = metadata.videoPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !videoPath.isEmpty {
            let videoURL = URL(fileURLWithPath: videoPath)
            if FileManager.default.fileExists(atPath: videoURL.path) {
                loadVideo(from: videoURL)
            }
        }
    }

    func restoreAutosaveProjectIfPossible(_ projectPath: String) -> Bool {
        let normalizedProjectPath = Self.securityScopeKey(forPath: projectPath)

        if let entry = recentProjects.first(where: {
            Self.securityScopeKey(forPath: $0.path) == normalizedProjectPath
        }) {
            openRecentProject(entry)
            if Self.securityScopeKey(for: loadedAISSProjectURL ?? URL(fileURLWithPath: "/")) == normalizedProjectPath {
                return true
            }
        }

        let projectURL = URL(fileURLWithPath: projectPath)
        guard FileManager.default.fileExists(atPath: projectURL.path) else {
            return false
        }

        loadAISSProject(from: projectURL)
        return Self.securityScopeKey(for: loadedAISSProjectURL ?? URL(fileURLWithPath: "/")) == normalizedProjectPath
    }

    func clearSubtitleAutosaveRecoveryOverride() {
        subtitleAutosaveRecoveryContextOverride = nil
        subtitleAutosaveRecoverySourceDisplayNameOverride = nil
    }

    static func autosaveRecoveryTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    static func isRecoverableAutosaveSnapshot(_ snapshot: SubtitleAutosaveBackupSnapshot) -> Bool {
        guard snapshot.metadata.subtitleCount > 0 else { return false }
        return SRTParser.parse(snapshot.srtContent).contains { segment in
            !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
