@preconcurrency import AVFoundation
import Foundation
import UIKit

nonisolated private struct WhisperMenuSTT2PostpassResult: Sendable {
    let laneStatus: WhisperRecognitionEnsembleLaneStatus
    let runtimeStatus: String
    let fields: [String: AutomationLogValue]
}

nonisolated private struct WhisperMenuBatterySnapshot: Sendable {
    let level: Double?
    let state: String
}

nonisolated private struct WhisperMenuSTT1ProgressiveResult: Sendable {
    let snapshotCount: Int
    let lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
    let lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
}

nonisolated enum WhisperMenuContinuedPreparationStage: CaseIterable, Sendable {
    case modelResolved
    case modelPreparationStarted
    case modelPrepared
    case audioPrepared
    case sttStarted

    var autoCaptionProgress: Double {
        switch self {
        case .modelResolved:
            return 0.01
        case .modelPreparationStarted:
            return 0.03
        case .modelPrepared:
            return 0.06
        case .audioPrepared:
            return 0.09
        case .sttStarted:
            return 0.12
        }
    }
}

extension ContentViewModel {
    func selectWhisperRecognitionModel(_ modelID: WhisperRecognitionModelID) {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        updateWhisperRecognitionMenuState(
            selectedModelID: modelID,
            phase: whisperRecognitionMenuState.phase.isBusy ? whisperRecognitionMenuState.phase : .idle,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: descriptor.map { "\($0.displayName) selected" } ?? "Unknown model selected"
        )
        logAutomation(
            "whisper_menu_model_selected",
            fields: [
                "model_id": .string(modelID.rawValue),
                "gate": .string(descriptor?.gate.rawValue ?? "unknown"),
                "status": .string("ok")
            ]
        )
        prewarmWhisperMenuModelIfAvailable(modelID, reason: "model_selected")
    }

    func prewarmSelectedWhisperRecognitionModelForMenu() {
        prewarmWhisperMenuModelIfAvailable(
            whisperRecognitionMenuState.selectedModelID,
            reason: "popup_opened"
        )
    }

    func prewarmSelectedWhisperRecognitionModelForEditorReady(environment: [String: String]) {
        guard Self.whisperEditorReadyPrewarmIsEnabled(environment: environment) else { return }
        guard installedWhisperMenuModelURL(for: whisperRecognitionMenuState.selectedModelID) != nil else { return }
        prewarmWhisperMenuModelIfAvailable(
            whisperRecognitionMenuState.selectedModelID,
            reason: "editor_ready"
        )
    }

    func hydrateWhisperMenuInstalledModelsFromDisk(
        reason: String,
        fileManager: FileManager = .default
    ) {
        let restored = Self.restoredWhisperMenuModels(fileManager: fileManager)
        guard !restored.installedModelIDs.isEmpty else {
            logAutomation(
                "whisper_menu_model_cache_restore_skipped",
                fields: [
                    "reason": .string(reason),
                    "restored_model_count": .int(0),
                    "checksum_mismatch_model_count": .int(restored.checksumMismatchModelIDs.count),
                    "checksum_mismatch_model_ids": .string(restored.checksumMismatchModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "checksum_mismatch_repaired_model_count": .int(restored.checksumMismatchRepairedModelIDs.count),
                    "checksum_mismatch_repaired_model_ids": .string(restored.checksumMismatchRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "checksum_unreadable_model_count": .int(restored.checksumUnreadableModelIDs.count),
                    "checksum_unreadable_model_ids": .string(restored.checksumUnreadableModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "partial_repaired_model_count": .int(restored.partialRepairedModelIDs.count),
                    "partial_repaired_model_ids": .string(restored.partialRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "partial_repair_failed_model_count": .int(restored.partialRepairFailedModelIDs.count),
                    "partial_repair_failed_model_ids": .string(restored.partialRepairFailedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "status": .string("empty")
                ]
            )
            return
        }

        whisperMenuModelURLsByID.merge(restored.modelURLsByID) { _, new in new }
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.formUnion(restored.installedModelIDs)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos.merge(restored.installInfosByID) { _, new in new }
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        logAutomation(
            "whisper_menu_model_cache_restored",
            fields: [
                "reason": .string(reason),
                "restored_model_count": .int(restored.installedModelIDs.count),
                "restored_model_ids": .string(restored.installedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "migrated_model_count": .int(restored.migratedModelIDs.count),
                "migrated_model_ids": .string(restored.migratedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_verified_model_count": .int(restored.checksumVerifiedModelIDs.count),
                "checksum_verified_model_ids": .string(restored.checksumVerifiedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_mismatch_model_count": .int(restored.checksumMismatchModelIDs.count),
                "checksum_mismatch_model_ids": .string(restored.checksumMismatchModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_mismatch_repaired_model_count": .int(restored.checksumMismatchRepairedModelIDs.count),
                "checksum_mismatch_repaired_model_ids": .string(restored.checksumMismatchRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_unreadable_model_count": .int(restored.checksumUnreadableModelIDs.count),
                "checksum_unreadable_model_ids": .string(restored.checksumUnreadableModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "partial_repaired_model_count": .int(restored.partialRepairedModelIDs.count),
                "partial_repaired_model_ids": .string(restored.partialRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "partial_repair_failed_model_count": .int(restored.partialRepairFailedModelIDs.count),
                "partial_repair_failed_model_ids": .string(restored.partialRepairFailedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "status": .string("ok")
            ]
        )
    }

    func setWhisperRecognitionSTT2CandidateEnabled(_ enabled: Bool) {
        guard showsWhisperSTT2CandidateControls else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "not_run"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields["requested_stt2_candidate_enabled"] = .bool(enabled)
            fields["current_stt2_candidate_enabled"] = .bool(whisperRecognitionMenuState.usesSTT2Candidate)
            fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
            fields["reason"] = .string("internal_only")
            logAutomation(
                "whisper_menu_stt2_candidate_toggle_ignored",
                fields: fields
            )
            return
        }

        guard !whisperRecognitionMenuState.phase.isBusy else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "not_run"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields["requested_stt2_candidate_enabled"] = .bool(enabled)
            fields["current_stt2_candidate_enabled"] = .bool(whisperRecognitionMenuState.usesSTT2Candidate)
            fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
            fields["reason"] = .string("busy")
            logAutomation(
                "whisper_menu_stt2_candidate_toggle_ignored",
                fields: fields
            )
            return
        }

        let candidate = WhisperRecognitionSTT2Candidate.fixed
        updateWhisperRecognitionMenuState(
            usesSTT2Candidate: enabled,
            usesFullSTT2Comparison: enabled ? nil : false,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: enabled ? "Selective STT2 enabled" : "STT2 disabled",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: whisperMenuCurrentLaneStatus(.stt1, fallback: .off),
                stt2: enabled ? .queued : .off,
                vad: whisperMenuCurrentLaneStatus(.vad, fallback: .on)
            )
        )
        var fields = Self.whisperMenuSTT2CandidateFields(
            enabled: enabled,
            runtimeStatus: enabled ? "gated_not_run" : "off"
        )
        fields.merge(
            Self.whisperMenuRuntimeContextFields(
                resourceProfile: DeviceResourceManager.currentProfile(),
                vadRuntimeStatus: "not_run"
            ),
            uniquingKeysWith: { _, new in new }
        )
        fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
        fields["candidate_model_id"] = .string(candidate.runtimeModelID.rawValue)
        logAutomation("whisper_menu_stt2_candidate_toggled", fields: fields)
        if enabled {
            prewarmWhisperSTT2CandidateModelIfAvailable(reason: "stt2_candidate_queued")
        }
    }

    func setWhisperRecognitionSTT2FullComparisonEnabled(_ enabled: Bool) {
        guard showsWhisperSTT2CandidateControls else {
            logAutomation(
                "whisper_menu_stt2_full_comparison_toggle_ignored",
                fields: [
                    "requested_enabled": .bool(enabled),
                    "reason": .string("internal_only")
                ]
            )
            return
        }
        guard !whisperRecognitionMenuState.phase.isBusy else {
            logAutomation(
                "whisper_menu_stt2_full_comparison_toggle_ignored",
                fields: [
                    "requested_enabled": .bool(enabled),
                    "reason": .string("busy")
                ]
            )
            return
        }
        guard UIDevice.current.userInterfaceIdiom != .phone || !enabled else {
            logAutomation(
                "whisper_menu_stt2_full_comparison_toggle_ignored",
                fields: [
                    "requested_enabled": .bool(enabled),
                    "reason": .string("iphone_full_comparison_disabled")
                ]
            )
            return
        }
        updateWhisperRecognitionMenuState(
            usesSTT2Candidate: enabled ? true : whisperRecognitionMenuState.usesSTT2Candidate,
            usesFullSTT2Comparison: enabled,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: enabled ? "Full STT2 comparison enabled" : "Selective STT2 enabled"
        )
        logAutomation(
            "whisper_menu_stt2_full_comparison_toggled",
            fields: [
                "enabled": .bool(enabled),
                "stt2_enabled": .bool(enabled || whisperRecognitionMenuState.usesSTT2Candidate),
                "status": .string("ok")
            ]
        )
    }

    func downloadSelectedWhisperRecognitionModel() {
        downloadWhisperRecognitionModel(whisperRecognitionMenuState.selectedModelID)
    }

    func downloadWhisperRecognitionSTT2TurboModel() {
        guard showsWhisperSTT2CandidateControls else {
            rejectWhisperMenuAction(
                "download_stt2_turbo",
                modelID: .largeV3TurboSTT2,
                reason: "internal_only"
            )
            return
        }
        downloadWhisperRecognitionModel(.largeV3TurboSTT2)
    }

    private func downloadWhisperRecognitionModel(_ modelID: WhisperRecognitionModelID) {
        guard canRunWhisperMenuModelOperation else { return }
        if let modelURL = installedWhisperMenuModelURL(for: modelID) {
            let installChecksum = (try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [Self.whisperMenuModelInstallInfoFilename]
            )) ?? whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.checksum ?? ""
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: modelURL,
                checksum: installChecksum
            )
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
            whisperMenuModelURLsByID[modelID] = modelURL
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready",
                installInfo: installInfo
            )
            var fields = whisperMenuModelAvailabilityFields(modelID)
            fields.merge(
                [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(installInfo.runtimeVariant),
                    "installed_version": .string(installInfo.installedVersion),
                    "available_version": .string(installInfo.availableVersion),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "status": .string("ready")
                ],
                uniquingKeysWith: { _, new in new }
            )
            logAutomation(
                "whisper_menu_model_download_skipped_local_cache",
                fields: fields
            )
            prewarmWhisperMenuModelIfAvailable(modelID, reason: "local_cache_restored")
            return
        }
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("download_model", modelID: modelID, reason: "model_gate")
            return
        }

        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "model_id": .string(modelID.rawValue),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("started")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_menu_model_download_started", fields: fields)

        startWhisperModelDownloadProgressTicker(modelID: modelID)
        whisperModelDownloadModelID = modelID
        whisperModelDownloadTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDownload(modelID: modelID)
        }
    }

    func updateSelectedWhisperRecognitionModel() {
        guard canRunWhisperMenuModelOperation else { return }
        let modelID = whisperRecognitionMenuState.selectedModelID
        guard whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.isUpdateAvailable == true else {
            logAutomation(
                "whisper_menu_model_update_ignored",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string("no_update_available"),
                    "status": .string("ignored")
                ]
            )
            return
        }
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("update_model", modelID: modelID, reason: "model_gate")
            return
        }
        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Updating \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_update_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "installed_version": .string(whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.installedVersion ?? ""),
                "available_version": .string(whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.availableVersion ?? ""),
                "status": .string("started")
            ]
        )
        startWhisperModelDownloadProgressTicker(modelID: modelID)
        whisperModelDownloadTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDownload(modelID: modelID)
        }
    }

    func cancelWhisperRecognitionModelDownload() {
        let modelID = whisperModelDownloadModelID ?? whisperRecognitionMenuState.selectedModelID
        guard let task = whisperModelDownloadTask else {
            logAutomation(
                "whisper_menu_model_download_cancel_ignored",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string("not_downloading")
                ]
            )
            return
        }
        task.cancel()
        whisperModelDownloadTask = nil
        whisperModelDownloadModelID = nil
        whisperModelDownloadProgressTask?.cancel()
        whisperModelDownloadProgressTask = nil
        cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "cancelled")
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: "Model download cancelled"
        )
        logAutomation(
            "whisper_menu_model_download_cancelled",
            fields: [
                "model_id": .string(modelID.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "status": .string("cancelled")
            ]
        )
    }

    func deleteSelectedWhisperRecognitionModel() {
        deleteWhisperRecognitionModel(whisperRecognitionMenuState.selectedModelID)
    }

    func deleteWhisperRecognitionSTT2TurboModel() {
        guard showsWhisperSTT2CandidateControls else {
            rejectWhisperMenuAction(
                "delete_stt2_turbo",
                modelID: .largeV3TurboSTT2,
                reason: "internal_only"
            )
            return
        }
        setWhisperRecognitionSTT2CandidateEnabled(false)
        deleteWhisperRecognitionModel(.largeV3TurboSTT2)
    }

    private func deleteWhisperRecognitionModel(_ modelID: WhisperRecognitionModelID) {
        if whisperModelDownloadTask != nil {
            cancelWhisperRecognitionModelDownload()
        }
        if whisperRecognitionMenuState.isRecognitionRunning {
            stopWhisperRecognition()
        }
        guard whisperMenuModelCanDelete(modelID) else {
            rejectWhisperMenuAction("delete_model", modelID: modelID, reason: "model_gate")
            return
        }

        updateWhisperRecognitionMenuState(
            phase: .deleting,
            progressFraction: 0,
            detailText: "Deleting \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_delete_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "runtime_download_supported": .bool(whisperMenuModelCanDownload(modelID)),
                "status": .string("started")
            ]
        )

        Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDelete(modelID: modelID)
        }
    }

    func startWhisperRecognition() {
        guard canRunWhisperMenuModelOperation else { return }
        let modelID = whisperRecognitionMenuState.selectedModelID
        guard whisperMenuModelIsReadyForRecognition(modelID) || whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("start_recognition", modelID: modelID, reason: "model_gate")
            return
        }
        guard let recognitionSource = currentWhisperMenuRecognitionSource() else {
            rejectWhisperMenuAction("start_recognition", modelID: modelID, reason: "missing_video")
            return
        }

        ContinuedAnalysisTaskCoordinator.shared.begin(
            components: [.autoCaption, .vad, .videoCutAnalysis]
        )
        // Owner contract: Auto Caption and precise video-cut analysis share one
        // foreground user action and run concurrently. Preserve existing clip
        // edits; the cut lane adds newly confirmed boundaries and gives them
        // priority in both current and future subtitle snapshot alignment.
        let concurrentCutAnalysisActive = startVideoClipAnalysisDetection(
            prefersMaximumPerformance: true,
            resetsExistingSplits: false
        )
        if !concurrentCutAnalysisActive {
            ContinuedAnalysisTaskCoordinator.shared.finish(.videoCutAnalysis, success: false)
        }

        let resourceProfile = DeviceResourceManager.currentProfile()
        let basePerformanceProfile = WhisperRecognitionPerformanceProfile.firstProof(for: resourceProfile)
        let duration = Self.whisperMenuRecognitionDuration(
            videoDuration: videoState.duration,
            proofClipLimit: basePerformanceProfile.firstProofClipLimit
        )
        let livePerformanceProfile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).accuracyFirstLiveDraftPublishing(modelID: modelID)
        let resourceGovernorPlaybackActive = isPlaying || playbackController.isPlaying
        let resourceGovernorEditActive = timelineDragSession != nil
        let resourceGovernorDecision = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: livePerformanceProfile,
            modelID: modelID,
            playbackActive: resourceGovernorPlaybackActive,
            editActive: resourceGovernorEditActive,
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage,
            prefersMaximumPerformance: concurrentCutAnalysisActive
                && ProcessInfo.processInfo.thermalState != .serious
                && ProcessInfo.processInfo.thermalState != .critical
        )
        let performanceProfile = resourceGovernorDecision.profile
        let recognitionStartedUptime = ProcessInfo.processInfo.systemUptime
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: "Auto Caption starting",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
        )
        statusMessage = "Auto Caption starting"
        var fields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "runtime_variant": .string(
                WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
            ),
            "installed_version": .string(
                whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.installedVersion ?? ""
            ),
            "available_version": .string(
                whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.availableVersion
                    ?? WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion
                    ?? ""
            ),
            "model_cache_restored": .bool(whisperMenuModelURLsByID[modelID] != nil),
            "media_filename": .string(recognitionSource.displayName),
            "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
            "subtitle_count_before_recognition": .int(subtitles.count),
            "blank_subtitle_state_before_recognition": .bool(subtitles.isEmpty),
            "video_loaded_before_recognition": .bool(isVideoLoaded),
            "selected_srt_present_before_recognition": .bool(selectedSrtURL != nil),
            "duration_sec": .double(duration),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "duration_policy": .string("full_video"),
            "base_worker_count": .int(livePerformanceProfile.transcriptionWorkerCount),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "live_accuracy_policy": .string("stable_rows_only"),
            "recognizing_rows_published": .bool(false),
            "resource_governor_policy": .string(resourceGovernorDecision.policyID),
            "resource_governor_throttled": .bool(resourceGovernorDecision.isThrottled),
            "resource_governor_playback_active": .bool(resourceGovernorPlaybackActive),
            "resource_governor_edit_active": .bool(resourceGovernorEditActive),
            "concurrent_cut_analysis_active": .bool(concurrentCutAnalysisActive),
            "combined_analysis_priority": .string("cut_exact_then_subtitle_packaging"),
            "combined_analysis_performance_mode": .string(
                concurrentCutAnalysisActive ? "foreground_concurrent_max" : "recognition_only"
            ),
            "recognition_background_task_priority": .string(
                Self.whisperRecognitionBackgroundTaskPriorityLabel(
                    modelID: modelID,
                    playbackActive: resourceGovernorPlaybackActive,
                    editActive: resourceGovernorEditActive
                )
            ),
            "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
            "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
            "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
            "progress_visible": .bool(true),
            "status": .string("started")
        ]
        let vadPreflightStatus = startWhisperRecognitionWaveformVADPreflightIfNeeded(
            recognitionSource: recognitionSource,
            duration: duration
        )
        fields["vad_preflight_status"] = .string(vadPreflightStatus)
        fields.merge(whisperMenuModelAvailabilityFields(modelID), uniquingKeysWith: { _, new in new })
        fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .running), uniquingKeysWith: { _, new in new })
        fields.merge(
            Self.whisperMenuRecognitionRuntimeFields(
                stt2CandidateEnabled: stt2CandidateEnabled,
                resourceProfile: resourceProfile,
                vadRuntimeStatus: "pending"
            ),
            uniquingKeysWith: { _, new in new }
        )
        fields.merge(
            Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_menu_recognition_started", fields: fields)
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        whisperProgressivePlaceholderSegmentIDs.removeAll()
        whisperProgressiveRecognitionDuration = duration
        whisperProgressiveRecognitionStartUptime = recognitionStartedUptime
        whisperProgressivePlaceholderInstalledUptime = nil
        whisperProgressiveLastAppliedSnapshotUptime = nil
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveLatestVADMetricFields = [:]
        pendingSpeechAutoCaptionReplacement = nil
        installWhisperProgressivePlaceholderTimeline(
            duration: duration,
            reason: "recognition_started",
            startedUptime: recognitionStartedUptime
        )

        whisperUserRecognitionTask = Task(priority: .userInitiated) { @MainActor [weak self] in
            await self?.performWhisperMenuRecognition(
                recognitionSource: recognitionSource,
                modelID: modelID,
                duration: duration,
                performanceProfile: performanceProfile,
                fallbackDepth: 0
            )
        }
    }

    @discardableResult
    private func startWhisperRecognitionWaveformVADPreflightIfNeeded(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        duration: TimeInterval
    ) -> String {
        let cachedRanges = Self.whisperRecognitionVADSpeechRanges(
            from: waveformSpeechRanges,
            duration: duration
        )
        if !cachedRanges.isEmpty {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("cached_ranges"),
                    "range_count": .int(cachedRanges.count),
                    "status": .string("skipped")
                ]
            )
            return "cached_ranges"
        }

        if case .loading = waveformSpeechRegionLoadState,
           waveformSpeechRegionSession.loadTask != nil {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("existing_task"),
                    "status": .string("skipped")
                ]
            )
            return "existing_task"
        }

        guard editorInterfaceSettings.waveformVADEnabled else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("disabled"),
                    "status": .string("skipped")
                ]
            )
            return "disabled"
        }

        let hasResolvedMedia = recognitionSource.playerAsset != nil
            || (
                recognitionSource.mediaURL.isFileURL
                && FileManager.default.fileExists(atPath: recognitionSource.mediaURL.path)
            )
        guard hasResolvedMedia else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("missing_media"),
                    "media_filename": .string(recognitionSource.displayName),
                    "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                    "status": .string("skipped")
                ]
            )
            return "missing_media"
        }

        startManualWaveformSpeechRegionDetection(reason: .recognitionPreflight)
        let status: String
        if case .loading = waveformSpeechRegionLoadState,
           waveformSpeechRegionSession.loadTask != nil {
            status = "started"
        } else {
            status = "unavailable"
        }
        logAutomation(
            "whisper_menu_vad_preflight_requested",
            fields: [
                "vad_preflight_status": .string(status),
                "media_filename": .string(recognitionSource.displayName),
                "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                "status": .string(status)
            ]
        )
        return status
    }

    private func currentWhisperMenuRecognitionSource() -> WhisperMenuRecognitionMediaSource? {
        if nleTimelineClips.count > 1,
           let runtimeOverrides = loadedMediaRuntimeOverrides,
           runtimeOverrides.prefersPlayerAssetWaveformReload,
           runtimeOverrides.waveformSourceID == "nle_multisource_composition",
           let asset = player?.currentItem?.asset {
            let displayName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "\(nleTimelineClips.count) clips"
                : videoState.sourceName
            return WhisperMenuRecognitionMediaSource(
                mediaURL: URL(string: "taption-nle://multisource-composition/current")!,
                displayName: displayName,
                recognitionMediaSource: "nle_player_asset",
                sharedAudioCacheSourceKey: [
                    "nle_multisource_composition",
                    runtimeOverrides.waveformCacheKey ?? "current"
                ].joined(separator: "|"),
                playerAsset: asset
            )
        }

        if let selectedVideoURL {
            return WhisperMenuRecognitionMediaSource(
                mediaURL: selectedVideoURL,
                displayName: selectedVideoURL.lastPathComponent,
                recognitionMediaSource: "file_url",
                sharedAudioCacheSourceKey: Self.whisperSharedClipAudioSourceKey(for: selectedVideoURL),
                playerAsset: nil
            )
        }

        if let selectedPhotoLibraryVideoIdentifier,
           let asset = player?.currentItem?.asset {
            let displayName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Photos video"
                : videoState.sourceName
            return WhisperMenuRecognitionMediaSource(
                mediaURL: URL(string: "taption-photos://selected-video/current")!,
                displayName: displayName,
                recognitionMediaSource: "photo_library_player_asset",
                sharedAudioCacheSourceKey: [
                    "photo_library",
                    selectedPhotoLibraryVideoIdentifier
                ].joined(separator: "|"),
                playerAsset: asset
            )
        }

        return nil
    }

    func stopWhisperRecognition() {
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = whisperRecognitionMenuState.usesSTT2Candidate ? .queued : .off
        let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "stop")
        pendingSpeechAutoCaptionReplacement = nil
        guard let task = whisperUserRecognitionTask else {
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption is not running",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
            )
            logAutomation(
                "whisper_menu_recognition_stop_ignored",
                fields: [
                    "reason": .string("not_running"),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate)
                ]
            )
            return
        }
        task.cancel()
        whisperUserRecognitionTask = nil
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: "Auto Caption stopped",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
        )
        statusMessage = "Auto Caption stopped."
        logAutomation(
            "whisper_menu_recognition_stopped",
            fields: [
                "model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate),
                "stt2_runtime_status": .string("not_run"),
                "vad_runtime_status": .string("not_run"),
                "status": .string("cancelled")
            ]
        )
    }

    private var canRunWhisperMenuModelOperation: Bool {
        guard !whisperRecognitionMenuState.phase.isBusy else {
            logAutomation(
                "whisper_menu_action_ignored",
                fields: [
                    "reason": .string("busy"),
                    "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                ]
            )
            return false
        }
        return true
    }

    private func prewarmWhisperMenuModelIfAvailable(
        _ modelID: WhisperRecognitionModelID,
        reason: String
    ) {
        if let prewarmModelID = whisperModelPrewarmModelID,
           prewarmModelID != modelID {
            requestCancelWhisperMenuModelPrewarm(reason: "selected_model_changed")
        }
        guard whisperMenuModelIsReadyForRecognition(modelID) || whisperMenuModelCanDownload(modelID) else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "model_gate", trigger: reason)
            return
        }
        guard !whisperRecognitionMenuState.isRecognitionRunning else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "recognition_running", trigger: reason)
            return
        }
        guard let modelURL = installedWhisperMenuModelURL(for: modelID) else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "model_missing", trigger: reason)
            return
        }
        guard Self.whisperMenuPassivePrewarmIsEnabled(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        ) else {
            logWhisperMenuModelPrewarmSkipped(
                modelID: modelID,
                reason: "phone_recognition_owned_prepare",
                trigger: reason
            )
            return
        }

        let modelPath = modelURL.standardizedFileURL.path
        if whisperModelPrewarmModelID == modelID,
           whisperModelPrewarmModelPath == modelPath,
           whisperModelPrewarmTask != nil {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "existing_task", trigger: reason)
            return
        }
        if whisperModelPrewarmTask != nil {
            requestCancelWhisperMenuModelPrewarm(reason: "model_path_changed")
        }

        whisperMenuModelURLsByID[modelID] = modelURL
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )

        logAutomation(
            "whisper_menu_model_prewarm_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "trigger": .string(reason),
                "status": .string("started")
            ]
        )

        let runtime = whisperRecognitionRuntime
        whisperModelPrewarmModelID = modelID
        whisperModelPrewarmModelPath = modelPath
        whisperModelPrewarmTask = Task(priority: .utility) { [weak self] in
            do {
                let result = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                let installChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
                await MainActor.run {
                    let appliedChecksum = self?.refreshWhisperMenuModelInstallInfoAfterPrepare(
                        modelID: modelID,
                        modelURL: modelURL,
                        checksum: installChecksum
                    ) ?? ""
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_completed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "checksum": .string(appliedChecksum),
                            "trigger": .string(reason),
                            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
                            "whisperkit_cache_hit": .bool(result.cacheHit),
                            "status": .string("ok")
                        ]
                    )
                }
                return result
            } catch is CancellationError {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_cancelled",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "status": .string("cancelled")
                        ]
                    )
                }
                return nil
            } catch {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_failed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "error": .string(String(describing: error)),
                            "status": .string("failed")
                        ]
                    )
                }
                return nil
            }
        }
    }

    static func whisperEditorReadyPrewarmIsEnabled(environment: [String: String]) -> Bool {
        guard environment["TAPTION_ENABLE_WHISPER_EDITOR_READY_PREWARM"] == "1" else {
            return false
        }
        let disabledFlags = [
            "TAPTION_WHISPER_DEVICE_PROOF",
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF",
            "TAPTION_BETA_DEVICE_TEST",
            "TAPTION_DISABLE_WHISPER_EDITOR_READY_PREWARM",
            // DEX-104: fixture model artifacts are fake — never prewarm them.
            whisperModelStorageFixtureEnvironmentKey
        ]
        return !disabledFlags.contains { environment[$0] == "1" }
    }

    nonisolated static func whisperMenuPassivePrewarmIsEnabled(isPhone: Bool) -> Bool {
        !isPhone
    }

    @discardableResult
    func requestCancelWhisperMenuModelPrewarm(
        modelID: WhisperRecognitionModelID? = nil,
        reason: String
    ) -> Task<WhisperKitRecognitionPreparationResult?, Never>? {
        guard let task = whisperModelPrewarmTask else { return nil }
        if let modelID, whisperModelPrewarmModelID != modelID {
            return nil
        }
        let cancelledModelID = whisperModelPrewarmModelID
        let cancelledModelPath = whisperModelPrewarmModelPath
        task.cancel()
        whisperModelPrewarmTask = nil
        whisperModelPrewarmModelID = nil
        whisperModelPrewarmModelPath = nil
        logAutomation(
            "whisper_menu_model_prewarm_cancel_requested",
            fields: [
                "model_id": .string(cancelledModelID?.rawValue ?? ""),
                "model_path_tail": .string(URL(fileURLWithPath: cancelledModelPath ?? "").lastPathComponent),
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
        return task
    }

    private func cancelWhisperMenuModelPrewarmAndWait(
        modelID: WhisperRecognitionModelID,
        reason: String
    ) async {
        guard let task = requestCancelWhisperMenuModelPrewarm(modelID: modelID, reason: reason) else {
            return
        }
        _ = await task.value
    }

    private func prepareWhisperMenuModelForRecognition(
        modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) async throws -> WhisperKitRecognitionPreparationResult {
        let modelPath = modelURL.standardizedFileURL.path
        ContinuedAnalysisTaskCoordinator.shared.update(
            .autoCaption,
            progress: WhisperMenuContinuedPreparationStage.modelPreparationStarted.autoCaptionProgress
        )
        if whisperModelPrewarmModelID == modelID,
           whisperModelPrewarmModelPath == modelPath,
           let prewarmTask = whisperModelPrewarmTask {
            if UIDevice.current.userInterfaceIdiom == .phone {
                _ = requestCancelWhisperMenuModelPrewarm(
                    modelID: modelID,
                    reason: "recognition_owned_prepare"
                )
                logAutomation(
                    "whisper_menu_model_prewarm_handed_off",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "recognition_prepare_source": .string("recognition_owned_prepare"),
                        "status": .string("cancelled_without_await")
                    ]
                )
            } else {
                logAutomation(
                    "whisper_menu_model_prewarm_await_started",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "status": .string("started")
                    ]
                )
                let recognitionPrepareAwaitStarted = ProcessInfo.processInfo.systemUptime
                let prewarmResult = await prewarmTask.value
                let recognitionPrepareWaitElapsed = max(
                    0,
                    ProcessInfo.processInfo.systemUptime - recognitionPrepareAwaitStarted
                )
                if whisperModelPrewarmModelID == modelID,
                   whisperModelPrewarmModelPath == modelPath {
                    whisperModelPrewarmTask = nil
                    whisperModelPrewarmModelID = nil
                    whisperModelPrewarmModelPath = nil
                }
                if let prewarmResult {
                    let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
                    let installChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                        modelID: modelID,
                        modelURL: modelURL,
                        checksum: computedChecksum
                    )
                    let prepareFields: [String: AutomationLogValue] = [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "checksum": .string(installChecksum),
                        "recognition_prepare_source": .string("prewarm_task"),
                        "recognition_prepare_cache_hit": .bool(true),
                        "recognition_prepare_wait_elapsed_sec": .double(recognitionPrepareWaitElapsed),
                        "whisperkit_prepare_elapsed_sec": .double(prewarmResult.elapsed),
                        "whisperkit_cache_hit": .bool(prewarmResult.cacheHit),
                        "status": .string("ok")
                    ]
                    whisperMenuLastRecognitionPrepareProofFields = prepareFields
                    ContinuedAnalysisTaskCoordinator.shared.update(
                        .autoCaption,
                        progress: WhisperMenuContinuedPreparationStage.modelPrepared.autoCaptionProgress
                    )
                    logAutomation(
                        "whisper_menu_model_prewarm_await_completed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "checksum": .string(installChecksum),
                            "whisperkit_prepare_elapsed_sec": .double(prewarmResult.elapsed),
                            "whisperkit_cache_hit": .bool(prewarmResult.cacheHit),
                            "status": .string("ok")
                        ]
                    )
                    logAutomation(
                        "whisper_menu_model_recognition_prepare_completed",
                        fields: prepareFields
                    )
                    return prewarmResult
                }
                logAutomation(
                    "whisper_menu_model_prewarm_await_fallback",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "status": .string("fallback")
                    ]
                )
            }
        }

        let recognitionPrepareStarted = ProcessInfo.processInfo.systemUptime
        logAutomation(
            "whisper_menu_model_recognition_prepare_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "recognition_prepare_source": .string("recognition_owned_prepare"),
                "status": .string("started")
            ]
        )
        let result = try await whisperRecognitionRuntime.prepareSmallModel(from: modelURL)
        let recognitionPrepareWaitElapsed = max(
            0,
            ProcessInfo.processInfo.systemUptime - recognitionPrepareStarted
        )
        let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        let installChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: computedChecksum
        )
        let prepareFields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "model_folder": .string(modelURL.lastPathComponent),
            "checksum": .string(installChecksum),
            "recognition_prepare_source": .string("direct_prepare"),
            "recognition_prepare_cache_hit": .bool(result.cacheHit),
            "recognition_prepare_wait_elapsed_sec": .double(recognitionPrepareWaitElapsed),
            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
            "whisperkit_cache_hit": .bool(result.cacheHit),
            "status": .string("ok")
        ]
        whisperMenuLastRecognitionPrepareProofFields = prepareFields
        ContinuedAnalysisTaskCoordinator.shared.update(
            .autoCaption,
            progress: WhisperMenuContinuedPreparationStage.modelPrepared.autoCaptionProgress
        )
        logAutomation(
            "whisper_menu_model_recognition_prepare_completed",
            fields: prepareFields
        )
        return result
    }

    private func installedWhisperMenuModelURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) -> URL? {
        let candidates = [
            whisperMenuModelURLsByID[modelID],
            Self.migrateLegacyWhisperMenuModelIfNeeded(for: modelID, fileManager: fileManager).modelURL,
            Self.legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }
        var seen: Set<String> = []
        for candidate in candidates where !seen.contains(candidate.path) {
            seen.insert(candidate.path)
            if whisperMenuModelURLsByID[modelID]?.standardizedFileURL == candidate,
               whisperRecognitionMenuState.installedModelIDs.contains(modelID),
               whisperRecognitionMenuState.modelInstallInfosByID[modelID] != nil,
               Self.isCompleteWhisperMenuModelDirectory(candidate, fileManager: fileManager) {
                return candidate
            }
            if Self.verifiedWhisperMenuModelInstallInfo(
                for: modelID,
                modelURL: candidate,
                fileManager: fileManager
            ) != nil {
                return candidate
            }
        }
        return nil
    }

    private func logWhisperMenuModelPrewarmSkipped(
        modelID: WhisperRecognitionModelID,
        reason: String,
        trigger: String
    ) {
        logAutomation(
            "whisper_menu_model_prewarm_skipped",
            fields: [
                "model_id": .string(modelID.rawValue),
                "trigger": .string(trigger),
                "reason": .string(reason),
                "status": .string("skipped")
            ]
        )
    }

    private func prewarmWhisperSTT2CandidateModelIfAvailable(reason: String) {
        let modelID = WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
        guard showsWhisperSTT2CandidateControls else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "internal_only", trigger: reason)
            return
        }
        guard !whisperRecognitionMenuState.isRecognitionRunning else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "recognition_running", trigger: reason)
            return
        }
        guard let modelURL = installedWhisperMenuModelURL(for: modelID) else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "model_missing", trigger: reason)
            return
        }
        logWhisperSTT2CandidatePrewarmSkipped(
            modelID: modelID,
            reason: "deferred_until_stt1_complete",
            trigger: "\(reason):\(modelURL.lastPathComponent)"
        )
    }

    private func logWhisperSTT2CandidatePrewarmSkipped(
        modelID: WhisperRecognitionModelID,
        reason: String,
        trigger: String
    ) {
        logAutomation(
            "whisper_menu_stt2_candidate_prewarm_skipped",
            fields: [
                "model_id": .string(modelID.rawValue),
                "trigger": .string(trigger),
                "reason": .string(reason),
                "stt2_prepare_mitigation_policy": .string("sequential_after_stt1"),
                "stt2_prepare_mitigation_status": .string("source_internal_stt2_load_deferred_until_stt1_complete"),
                "status": .string("skipped")
            ]
        )
    }

    private func performWhisperMenuModelDownload(modelID: WhisperRecognitionModelID) async {
        defer {
            whisperModelDownloadTask = nil
            whisperModelDownloadModelID = nil
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
        }
        do {
            let record = try await downloadWhisperMenuModel(modelID)
            try Task.checkCancellation()
            guard let modelURL = record.localURL else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            whisperMenuModelURLsByID[modelID] = modelURL
            updateWhisperRecognitionMenuState(
                phase: .downloading,
                progressFraction: max(whisperRecognitionMenuState.progressFraction, 0.985),
                detailText: "Preparing \(whisperMenuModelDisplayName(modelID))"
            )
            logAutomation(
                "whisper_menu_model_prepare_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "reason": .string("after_download"),
                    "status": .string("started")
                ]
            )
            let whisperKitPrepare = try await whisperRecognitionRuntime.prepareSmallModel(from: modelURL)
            try Task.checkCancellation()
            let computedChecksum = await Self.whisperMenuModelArtifactChecksum(
                for: modelURL,
                fallbackChecksum: record.checksum ?? ""
            )
            let preparedChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: computedChecksum
            )
            let preparedInstallInfo = whisperRecognitionMenuState.modelInstallInfosByID[modelID]
                ?? Self.whisperMenuModelInstallInfo(
                    for: modelID,
                    modelURL: modelURL,
                    checksum: preparedChecksum
                )
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready",
                installInfo: preparedInstallInfo
            )
            logAutomation(
                "whisper_menu_model_download_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "checksum": .string(preparedChecksum),
                    "installed_version": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion ?? ""
                    ),
                    "available_version": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion ?? ""
                    ),
                    "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                    "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                    "model_prepare_reason": .string("after_download"),
                    "status": .string("ok")
                ]
            )
        } catch is CancellationError {
            cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "cancelled")
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Model download cancelled"
            )
            logAutomation(
                "whisper_menu_model_download_cancelled",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "status": .string("cancelled")
                ]
            )
        } catch {
            rollbackWhisperMenuModelDownloadFailure(modelID: modelID)
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: whisperMenuDownloadFailureDetail(modelID: modelID, error: error)
            )
            logAutomation(
                "whisper_menu_model_download_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                    ),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    @discardableResult
    func rollbackWhisperMenuModelDownloadFailure(modelID: WhisperRecognitionModelID) -> Int {
        let removedCount = cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "download_failed")
        logAutomation(
            "whisper_menu_model_download_rollback_completed",
            fields: [
                "model_id": .string(modelID.rawValue),
                "removed_artifact_count": .int(removedCount),
                "reason": .string("download_failed"),
                "status": .string("ok")
            ]
        )
        return removedCount
    }

    private func startWhisperModelDownloadProgressTicker(modelID: WhisperRecognitionModelID) {
        whisperModelDownloadProgressTask?.cancel()
        whisperModelDownloadProgressTask = Task { @MainActor [weak self] in
            var progress = 0.08
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard let self else { return }
                guard self.whisperRecognitionMenuState.phase == .downloading,
                      self.whisperRecognitionMenuState.selectedModelID == modelID
                else {
                    return
                }
                progress = Self.nextWhisperMenuDownloadDisplayProgress(
                    current: max(progress, self.whisperRecognitionMenuState.progressFraction)
                )
                let displayStage = Self.whisperMenuDownloadDisplayStage(progress)
                self.updateWhisperRecognitionMenuState(
                    phase: .downloading,
                    progressFraction: progress,
                    detailText: "\(displayStage) \(self.whisperMenuModelDisplayName(modelID))"
                )
                self.logAutomation(
                    "whisper_menu_model_download_progress",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "progress_fraction": .double(progress),
                        "display_stage": .string(displayStage.lowercased()),
                        "status": .string("running")
                    ]
                )
            }
        }
    }

    @discardableResult
    func cleanupWhisperMenuPartialDownload(
        modelID: WhisperRecognitionModelID,
        reason: String = "partial_download"
    ) -> Int {
        guard !whisperRecognitionMenuState.installedModelIDs.contains(modelID) else { return 0 }
        let fileManager = FileManager.default
        let directoryURL = Self.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        let deleteURLs = Self.whisperMenuModelDeleteCandidateURLs(
            for: modelID,
            recordedURL: whisperMenuModelURLsByID[modelID],
            fileManager: fileManager
        )
        .filter { fileManager.fileExists(atPath: $0.path) }
        guard !deleteURLs.isEmpty || fileManager.fileExists(atPath: directoryURL.path) else { return 0 }

        do {
            var deletedParentURLs: [URL] = []
            var deletedPathTails: [String] = []
            for deleteURL in deleteURLs {
                try fileManager.removeItem(at: deleteURL)
                deletedParentURLs.append(deleteURL.deletingLastPathComponent())
                deletedPathTails.append(deleteURL.lastPathComponent)
                Task { await whisperRecognitionRuntime.clearCachedModel(at: deleteURL) }
            }
            if deleteURLs.isEmpty {
                try fileManager.removeItem(at: directoryURL)
                deletedParentURLs.append(directoryURL.deletingLastPathComponent())
                deletedPathTails.append(directoryURL.lastPathComponent)
                Task { await whisperRecognitionRuntime.clearCachedModel(at: directoryURL) }
            }
            let prunedParentDirectoryCount = Self.pruneEmptyWhisperMenuParentDirectories(
                startingAt: deletedParentURLs,
                baseURLs: Self.whisperMenuModelDeleteBaseURLs(fileManager: fileManager),
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = nil
            logAutomation(
                "whisper_menu_model_partial_download_removed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(reason),
                    "path_tail": .string(deletedPathTails.joined(separator: ",")),
                    "deleted_artifact_count": .int(deletedPathTails.count),
                    "pruned_parent_directory_count": .int(prunedParentDirectoryCount),
                    "status": .string("ok")
                ]
            )
            return deletedPathTails.count
        } catch {
            logAutomation(
                "whisper_menu_model_partial_download_remove_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(reason),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
            return 0
        }
    }

    /// Storage summary for the settings "모델 저장 공간" row (owner-approved
    /// storage-cleanup UI): installed model count/bytes plus which installed
    /// models are unused (installed but not the currently selected one).
    var whisperModelStorageSummary: WhisperModelStorageSummary {
        let state = whisperRecognitionMenuState
        var totalBytes = 0
        var unused: [WhisperRecognitionModelID] = []
        for modelID in WhisperRecognitionModelID.allCases where state.installedModelIDs.contains(modelID) {
            totalBytes += state.modelInstallInfosByID[modelID]?.installedByteCount ?? 0
            if modelID != state.selectedModelID {
                unused.append(modelID)
            }
        }
        return WhisperModelStorageSummary(
            installedModelCount: state.installedModelIDs.count,
            totalInstalledByteCount: totalBytes,
            unusedModelIDs: unused
        )
    }

    /// Deletes every installed model except the currently selected one
    /// (owner-approved explicit cleanup — never automatic). Sequential so the
    /// existing per-model delete path (which also removes HF download staging and
    /// prunes empty parents) is reused unchanged.
    func deleteUnusedWhisperRecognitionModels() {
        guard canRunWhisperMenuModelOperation else {
            rejectWhisperMenuAction(
                "delete_unused_models",
                modelID: whisperRecognitionMenuState.selectedModelID,
                reason: "busy"
            )
            return
        }
        let unusedModelIDs = whisperModelStorageSummary.unusedModelIDs
        guard !unusedModelIDs.isEmpty else { return }
        logAutomation(
            "whisper_menu_unused_models_delete_started",
            fields: [
                "unused_model_ids": .string(unusedModelIDs.map(\.rawValue).joined(separator: ",")),
                "unused_model_count": .int(unusedModelIDs.count),
                "selected_model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "status": .string("started")
            ]
        )
        Task { @MainActor [weak self] in
            for modelID in unusedModelIDs {
                guard let self else { return }
                await self.performWhisperMenuModelDelete(modelID: modelID)
            }
        }
    }

    private func performWhisperMenuModelDelete(modelID: WhisperRecognitionModelID) async {
        do {
            await cancelWhisperMenuModelPrewarmAndWait(modelID: modelID, reason: "delete_model")
            let fileManager = FileManager.default
            let deleteURLs = Self.whisperMenuModelDeleteCandidateURLs(
                for: modelID,
                recordedURL: whisperMenuModelURLsByID[modelID],
                fileManager: fileManager
            )
            var deletedPathTails: [String] = []
            var deletedParentURLs: [URL] = []
            for deleteURL in deleteURLs where fileManager.fileExists(atPath: deleteURL.path) {
                try fileManager.removeItem(at: deleteURL)
                deletedPathTails.append(deleteURL.lastPathComponent)
                deletedParentURLs.append(deleteURL.deletingLastPathComponent())
                await whisperRecognitionRuntime.clearCachedModel(at: deleteURL)
            }
            let prunedParentDirectoryCount = Self.pruneEmptyWhisperMenuParentDirectories(
                startingAt: deletedParentURLs,
                baseURLs: Self.whisperMenuModelDeleteBaseURLs(fileManager: fileManager),
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = nil
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.remove(modelID)
            var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
            installInfos.removeValue(forKey: modelID)
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                modelInstallInfosByID: installInfos,
                phase: .idle,
                progressFraction: 0,
                detailText: "\(whisperMenuModelDisplayName(modelID)) deleted"
            )
            logAutomation(
                "whisper_menu_model_delete_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "deleted_path_tail": .string(deletedPathTails.joined(separator: ",")),
                    "deleted_artifact_count": .int(deletedPathTails.count),
                    "delete_candidate_count": .int(deleteURLs.count),
                    "pruned_parent_directory_count": .int(prunedParentDirectoryCount),
                    "runtime_download_supported": .bool(whisperMenuModelCanDownload(modelID)),
                    "status": .string("ok")
                ]
            )
        } catch {
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: "Model delete failed"
            )
            logAutomation(
                "whisper_menu_model_delete_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func fallbackWhisperRecognitionModelID(
        after error: Error,
        failedModelID: WhisperRecognitionModelID,
        fallbackDepth: Int
    ) -> WhisperRecognitionModelID? {
        guard fallbackDepth == 0,
              failedModelID != .smallMultilingual,
              Self.whisperRecognitionErrorCanFallbackToSmall(error),
              whisperMenuModelIsReadyForRecognition(.smallMultilingual) || whisperMenuModelCanDownload(.smallMultilingual) else {
            return nil
        }
        return .smallMultilingual
    }

    nonisolated private static func whisperRecognitionErrorCanFallbackToSmall(_ error: Error) -> Bool {
        let message = String(describing: error).lowercased()
        return message.contains("failed to build the model execution plan")
            || message.contains("error code: -14")
            || (message.contains("coreml") && message.contains("model.mil"))
            || (message.contains("core ml") && message.contains("model.mil"))
    }

    private func fallbackWhisperRecognitionPerformanceProfile(
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval
    ) -> WhisperRecognitionPerformanceProfile {
        let resourceProfile = DeviceResourceManager.currentProfile()
        let liveProfile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).accuracyFirstLiveDraftPublishing(modelID: modelID)
        return WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: liveProfile,
            modelID: modelID,
            playbackActive: isPlaying || playbackController.isPlaying,
            editActive: timelineDragSession != nil,
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage,
            prefersMaximumPerformance: cutBoundaryDetectionTask != nil
                && ProcessInfo.processInfo.thermalState != .serious
                && ProcessInfo.processInfo.thermalState != .critical
        ).profile
    }

    private func performWhisperMenuRecognition(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        fallbackDepth: Int
    ) async {
        let mediaURL = recognitionSource.mediaURL
        defer { whisperUserRecognitionTask = nil }
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off
        var recognitionModelURL: URL?
        if stt2CandidateEnabled {
            await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: nil)
        }
        do {
            let record = try await ensureWhisperMenuModelDownloaded(modelID)
            guard let modelURL = record.localURL ?? whisperMenuModelURLsByID[modelID] else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            recognitionModelURL = modelURL
            whisperMenuModelURLsByID[modelID] = modelURL
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.insert(modelID)
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                phase: .recognizing,
                progressFraction: max(
                    whisperRecognitionMenuState.progressFraction,
                    Self.whisperMenuInitialRecognitionProgress
                ),
                detailText: "Auto Caption running",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
            )
            ContinuedAnalysisTaskCoordinator.shared.update(
                .autoCaption,
                progress: WhisperMenuContinuedPreparationStage.modelResolved.autoCaptionProgress
            )

            let preparationProgressTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    guard !Task.isCancelled, let self,
                          self.whisperRecognitionMenuState.phase == .recognizing else {
                        return
                    }
                    let current = self.whisperRecognitionMenuState.progressFraction
                    let next = Self.nextWhisperMenuPreparationDisplayProgress(current: current)
                    guard next > current else { return }
                    self.updateWhisperRecognitionMenuState(
                        phase: .recognizing,
                        progressFraction: next,
                        detailText: self.whisperRecognitionMenuState.detailText
                    )
                }
            }
            defer { preparationProgressTask.cancel() }

#if DEBUG
            if let rawHold = ProcessInfo.processInfo.environment[
                "TAPTION_XCUI_WHISPER_PREPARATION_HOLD_SECONDS"
            ], let holdSeconds = Double(rawHold), holdSeconds > 0 {
                let boundedHoldSeconds = min(holdSeconds, 10)
                logAutomation(
                    "whisper_menu_preparation_visual_proof_hold",
                    fields: [
                        "hold_sec": .double(boundedHoldSeconds),
                        "status": .string("started")
                    ]
                )
                try await Task.sleep(
                    nanoseconds: UInt64(boundedHoldSeconds * 1_000_000_000)
                )
            }
#endif

            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent("WhisperMenuRecognition", isDirectory: true)
            let backgroundPlaybackActive = isPlaying || playbackController.isPlaying
            let backgroundEditActive = timelineDragSession != nil
            let backgroundTaskPriority = Self.whisperRecognitionBackgroundTaskPriority(
                modelID: modelID,
                playbackActive: backgroundPlaybackActive,
                editActive: backgroundEditActive
            )
            let backgroundTaskPriorityLabel = Self.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: modelID,
                playbackActive: backgroundPlaybackActive,
                editActive: backgroundEditActive
            )
            let sharedClipAudioCacheKey = Self.whisperSharedClipAudioCacheKey(
                sourceKey: recognitionSource.sharedAudioCacheSourceKey,
                duration: duration
            )
            logAutomation(
                "whisper_menu_recognition_background_lane_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "shared_clip_audio_cache_task_priority": .string(backgroundTaskPriorityLabel),
                    "shared_clip_audio_cache_key_length": .int(sharedClipAudioCacheKey.count),
                    "shared_clip_audio_cache_ttl_sec": .double(Self.whisperSharedClipAudioCacheTTL),
                    "resource_governor_playback_active": .bool(backgroundPlaybackActive),
                    "resource_governor_edit_active": .bool(backgroundEditActive),
                    "status": .string("started")
                ]
            )
            let sharedClipAudioTask = Task.detached(priority: backgroundTaskPriority) {
                try await Self.whisperSharedClipAudioCacheStore.acquire(key: sharedClipAudioCacheKey) {
                    try await Self.prepareWhisperRecognitionSharedClipAudioCache(
                        mediaURL: mediaURL,
                        sourceAsset: recognitionSource.playerAsset,
                        duration: duration,
                        scratchDirectory: scratchURL
                    )
                }
            }
            defer { sharedClipAudioTask.cancel() }
            let vadTask = Task { @MainActor [weak self] in
                guard let sharedClipAudioLease = try? await sharedClipAudioTask.value else {
                    return WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "unavailable",
                        source: "shared_clip_audio_cache_failed",
                        vadWindowPolicy: .productionDefault,
                        speechRanges: [],
                        rawRangeCount: 0,
                        rangeCount: 0,
                        coverage: 0,
                        duration: duration,
                        elapsed: 0,
                        detectorLabel: "",
                        detectorSource: "",
                        usesSharedClipAudioCache: false,
                        sharedClipAudioCacheElapsed: 0
                    )
                }
                return await self?.prepareWhisperRecognitionVADWindowPlan(
                    mediaURL: mediaURL,
                    duration: duration,
                    sharedClipAudioCache: sharedClipAudioLease.cache
                ) ?? WhisperRecognitionVADWindowPlan(
                    runtimeStatus: "unavailable",
                    source: "view_model_released",
                    vadWindowPolicy: .productionDefault,
                    speechRanges: [],
                    rawRangeCount: 0,
                    rangeCount: 0,
                    coverage: 0,
                    duration: duration,
                    elapsed: 0,
                    detectorLabel: "",
                    detectorSource: "",
                    usesSharedClipAudioCache: false,
                    sharedClipAudioCacheElapsed: 0
                )
            }
            defer { vadTask.cancel() }
            let whisperKitPrepare = try await prepareWhisperMenuModelForRecognition(
                modelID: modelID,
                modelURL: modelURL
            )
            let sharedClipAudioLease = try await sharedClipAudioTask.value
            ContinuedAnalysisTaskCoordinator.shared.update(
                .autoCaption,
                progress: WhisperMenuContinuedPreparationStage.audioPrepared.autoCaptionProgress
            )
            defer {
                Task { @MainActor [weak self] in
                    let release = await Self.whisperSharedClipAudioCacheStore.release(
                        sharedClipAudioLease,
                        ttl: Self.whisperSharedClipAudioCacheTTL
                    )
                    self?.logAutomation(
                        "whisper_shared_clip_audio_cache_released",
                        fields: [
                            "key_length": .int(release.key.count),
                            "reference_count_after_release": .int(release.referenceCountAfterRelease),
                            "scheduled_for_removal": .bool(release.scheduledForRemoval),
                            "ttl_sec": .double(release.ttl),
                            "status": .string("ok")
                        ]
                    )
                }
            }
            let sharedClipAudioCache = sharedClipAudioLease.cache
            let vadPlan = await vadTask.value
            ContinuedAnalysisTaskCoordinator.shared.finish(
                .vad,
                success: vadPlan.runtimeStatus != "unavailable"
            )
            try Task.checkCancellation()
            preparationProgressTask.cancel()
            ContinuedAnalysisTaskCoordinator.shared.update(
                .autoCaption,
                progress: WhisperMenuContinuedPreparationStage.sttStarted.autoCaptionProgress
            )
            // Consume STT1 in a nested async scope. Returning from this helper
            // releases the stream task and its local WhisperKit reference before
            // the separate Turbo lane samples memory pressure.
            let stt1Result = try await consumeWhisperMenuSTT1ProgressiveStream(
                mediaURL: mediaURL,
                modelURL: modelURL,
                scratchURL: scratchURL,
                duration: duration,
                performanceProfile: performanceProfile,
                modelID: modelID,
                sharedClipAudioCache: sharedClipAudioCache,
                vadPlan: vadPlan
            )
            let snapshotCount = stt1Result.snapshotCount
            let lastAudioPreprocessingMetrics = stt1Result.lastAudioPreprocessingMetrics
            let lastPacket = stt1Result.lastPacket
            let stt2Postpass = try await performWhisperMenuSTT2Postpass(
                primaryModelID: modelID,
                primaryModelURL: modelURL,
                duration: duration,
                performanceProfile: performanceProfile,
                scratchDirectory: scratchURL,
                sharedClipAudioCache: sharedClipAudioCache,
                vadPlan: vadPlan,
                stt1FinalPacket: lastPacket
            )
            if SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition {
                let correctionLanguage = SubtitleLearningRuntime.languageKey(
                    for: editorInterfaceSettings.voiceInputLocaleIdentifier
                )
                _ = await applyWordCorrectionsAsync(language: correctionLanguage)
            }
            let timelinePrewarmFields = prewarmWhisperPostRecognitionPlaybackTimelineCache(
                modelID: modelID,
                snapshotCount: snapshotCount
            )
            let checksumRefresh = await whisperMenuModelInstallChecksumForRefresh(
                modelID: modelID,
                modelURL: modelURL
            )
            let finalInstallChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: checksumRefresh.checksum
            )
            updateWhisperRecognitionMenuState(
                phase: .installed,
                progressFraction: 1,
                detailText: "Auto Caption complete",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .complete,
                    stt2: stt2Postpass.laneStatus,
                    vad: .complete
                )
            )
            statusMessage = "Auto Caption complete · \(subtitles.count) draft rows"
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "snapshot_count": .int(snapshotCount),
                "subtitle_count": .int(subtitles.count),
                "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
                "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
                "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                "model_prepare_includes_whisperkit_load": .bool(true),
                "checksum": .string(finalInstallChecksum),
                "model_install_checksum_source": .string(checksumRefresh.source),
                "status": .string("ok")
            ]
            fields.merge(timelinePrewarmFields, uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuEnsembleFields(
                    stt1: .complete,
                    stt2: stt2Postpass.laneStatus,
                    vad: .complete
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: vadPlan.runtimeStatus
                ),
                uniquingKeysWith: { _, new in new }
            )
            // The runtime summary supplies defaults for an unexecuted STT2
            // lane. Apply the real postpass result last so completed/blocked
            // diagnostics cannot be overwritten by those defaults.
            fields.merge(stt2Postpass.fields, uniquingKeysWith: { _, new in new })
            fields.merge(Self.whisperRecognitionVADFields(vadPlan), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            fields["shared_clip_audio_cache_task_priority"] = .string(backgroundTaskPriorityLabel)
            fields["shared_clip_audio_cache_key_length"] = .int(sharedClipAudioCacheKey.count)
            fields["shared_clip_audio_cache_hit"] = .bool(sharedClipAudioLease.cacheHit)
            fields["shared_clip_audio_cache_ref_count_after_acquire"] = .int(sharedClipAudioLease.referenceCountAfterAcquire)
            fields["shared_clip_audio_cache_ttl_sec"] = .double(Self.whisperSharedClipAudioCacheTTL)
            if let lastPacket {
                fields["window_strategy"] = .string(lastPacket.windowStrategyID.rawValue)
                fields["planned_window_count"] = .int(lastPacket.plannedWindowCount)
                fields["effective_window_sec"] = .double(lastPacket.effectiveWindowDuration)
            }
            if let lastAudioPreprocessingMetrics {
                fields.merge(
                    Self.whisperAudioPreprocessingFields(lastAudioPreprocessingMetrics),
                    uniquingKeysWith: { _, new in new }
                )
            }
            let completionMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: modelURL,
                    memoryPressureStage: completionMemoryPressureStage,
                    trigger: "recognition_completed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperProgressiveCompletionRuntimeFields(
                    lastPacket?.runtimeMetrics,
                    latestRuntimeMetricFields: whisperProgressiveLatestRuntimeMetricFields
                ),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation("whisper_menu_recognition_completed", fields: fields)
            ContinuedAnalysisTaskCoordinator.shared.finish(.autoCaption, success: true)
            ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: true)
        } catch is CancellationError {
            let cancelInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(modelID: modelID)
            cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "recognition_cancelled")
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "cancelled")
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
            )
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "checksum": .string(cancelInstallChecksum.checksum),
                "model_install_checksum_source": .string(cancelInstallChecksum.source),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("cancelled")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .off, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "cancelled"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            let cancellationMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: recognitionModelURL,
                    memoryPressureStage: cancellationMemoryPressureStage,
                    trigger: "recognition_cancelled"
                ),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation(
                "whisper_menu_recognition_cancelled",
                fields: fields
            )
            ContinuedAnalysisTaskCoordinator.shared.finish(.autoCaption, success: false)
            ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
        } catch {
            if let fallbackModelID = fallbackWhisperRecognitionModelID(
                after: error,
                failedModelID: modelID,
                fallbackDepth: fallbackDepth
            ) {
                let failedInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(modelID: modelID)
                let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "model_runtime_fallback")
                pendingWhisperProgressiveSnapshot = nil
                latestWhisperProgressiveSnapshot = nil
                whisperProgressiveRecognizingSegmentIDs.removeAll()
                whisperProgressivePlaceholderSegmentIDs.removeAll()
                whisperProgressiveRecognitionDuration = duration
                let fallbackStartedUptime = ProcessInfo.processInfo.systemUptime
                whisperProgressiveRecognitionStartUptime = fallbackStartedUptime
                whisperProgressivePlaceholderInstalledUptime = nil
                whisperProgressiveLastAppliedSnapshotUptime = nil
                whisperProgressiveLatestRuntimeMetricFields = [:]
                whisperProgressiveLatestVADMetricFields = [:]
                pendingSpeechAutoCaptionReplacement = nil
                let fallbackProfile = fallbackWhisperRecognitionPerformanceProfile(
                    modelID: fallbackModelID,
                    duration: duration
                )
                updateWhisperRecognitionMenuState(
                    selectedModelID: fallbackModelID,
                    phase: .recognizing,
                    progressFraction: Self.whisperMenuInitialRecognitionProgress,
                    detailText: "Auto Caption retrying with \(whisperMenuModelDisplayName(fallbackModelID))",
                    ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .on)
                )
                statusMessage = "Auto Caption retrying with \(whisperMenuModelDisplayName(fallbackModelID))"
                installWhisperProgressivePlaceholderTimeline(
                    duration: duration,
                    reason: "recognition_model_runtime_fallback",
                    startedUptime: fallbackStartedUptime
                )
                var fields: [String: AutomationLogValue] = [
                    "failed_model_id": .string(modelID.rawValue),
                    "fallback_model_id": .string(fallbackModelID.rawValue),
                    "checksum": .string(failedInstallChecksum.checksum),
                    "model_install_checksum_source": .string(failedInstallChecksum.source),
                    "error": .string(String(describing: error)),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                    "media_filename": .string(recognitionSource.displayName),
                    "fallback_depth": .int(fallbackDepth + 1),
                    "status": .string("retrying")
                ]
                fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
                fields.merge(
                    Self.whisperMenuRecognitionComputeFields(workerCount: fallbackProfile.transcriptionWorkerCount),
                    uniquingKeysWith: { _, new in new }
                )
                let fallbackMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
                fields.merge(
                    await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                        modelURL: recognitionModelURL,
                        memoryPressureStage: fallbackMemoryPressureStage,
                        trigger: "recognition_model_runtime_fallback"
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                logAutomation("whisper_menu_recognition_model_runtime_fallback", fields: fields)
                await performWhisperMenuRecognition(
                    recognitionSource: recognitionSource,
                    modelID: fallbackModelID,
                    duration: duration,
                    performanceProfile: fallbackProfile,
                    fallbackDepth: fallbackDepth + 1
                )
                return
            }
            let failureInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(modelID: modelID)
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "failed")
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption failed",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .failed, stt2: stt2Status, vad: .on)
            )
            statusMessage = "Auto Caption failed."
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "checksum": .string(failureInstallChecksum.checksum),
                "model_install_checksum_source": .string(failureInstallChecksum.source),
                "error": .string(String(describing: error)),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("failed")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .failed, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "failed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            let failureMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: recognitionModelURL,
                    memoryPressureStage: failureMemoryPressureStage,
                    trigger: "recognition_failed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation("whisper_menu_recognition_failed", fields: fields)
            ContinuedAnalysisTaskCoordinator.shared.finish(.autoCaption, success: false)
            ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
        }
    }

    private func consumeWhisperMenuSTT1ProgressiveStream(
        mediaURL: URL,
        modelURL: URL,
        scratchURL: URL,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        modelID: WhisperRecognitionModelID,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache,
        vadPlan: WhisperRecognitionVADWindowPlan
    ) async throws -> WhisperMenuSTT1ProgressiveResult {
        let stream = await whisperRecognitionRuntime.transcribeSmallModelMediaProgressively(
            mediaURL: mediaURL,
            modelFolder: modelURL,
            scratchDirectory: scratchURL,
            duration: duration,
            windowDuration: performanceProfile.firstStableWindowDuration,
            localeIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier ?? "ko-KR",
            modelID: modelID,
            sourceLabel: Self.whisperProgressiveRecognitionSourceLabel,
            performanceProfile: performanceProfile,
            windowStrategy: .defaultStrategy,
            vadSpeechRanges: vadPlan.speechRanges,
            vadWindowPolicy: vadPlan.vadWindowPolicy,
            vadElapsed: vadPlan.elapsed,
            cachedClipAudioResult: sharedClipAudioCache.audioResult,
            cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
            resourceGovernorStateProvider: { [weak self] in
                self?.whisperRecognitionResourceGovernorState() ?? .idle
            }
        )
        var snapshotCount = 0
        var lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
        var lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
        for try await packet in stream {
            try Task.checkCancellation()
            snapshotCount += 1
            lastPacket = packet
            lastAudioPreprocessingMetrics = packet.audioPreprocessingMetrics
            await applyWhisperProgressiveSnapshotPreparingOffMain(packet)
            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: Self.whisperMenuRecognitionDisplayProgress(
                    reported: packet.progress.fraction,
                    current: whisperRecognitionMenuState.progressFraction
                ),
                detailText: Self.whisperProgressiveStatusMessage(
                    progress: packet.progress,
                    subtitleCount: subtitles.count
                )
            )
            ContinuedAnalysisTaskCoordinator.shared.update(
                .autoCaption,
                progress: packet.progress.fraction
            )
        }
        return WhisperMenuSTT1ProgressiveResult(
            snapshotCount: snapshotCount,
            lastAudioPreprocessingMetrics: lastAudioPreprocessingMetrics,
            lastPacket: lastPacket
        )
    }

    private func performWhisperMenuSTT2Postpass(
        primaryModelID: WhisperRecognitionModelID,
        primaryModelURL: URL,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        scratchDirectory: URL,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache,
        vadPlan: WhisperRecognitionVADWindowPlan,
        stt1FinalPacket: WhisperRecognitionProgressiveSnapshotPacket?
    ) async throws -> WhisperMenuSTT2PostpassResult {
        let profile = DeviceResourceManager.currentProfile()
        let battery = Self.whisperMenuBatterySnapshot()
        let candidate = WhisperRecognitionSTT2Candidate.fixed
        let stt2ModelURL = installedWhisperMenuModelURL(for: candidate.runtimeModelID)
        let shouldReleasePrimaryBeforeSTT2Gate =
            WhisperRecognitionSTT2LaneHandoffPolicy.shouldReleasePrimaryCacheBeforeResourceGate(
                stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                primaryModelID: primaryModelID,
                candidateModelID: candidate.runtimeModelID,
                candidateInstalled: stt2ModelURL != nil
            )
        if shouldReleasePrimaryBeforeSTT2Gate {
            // STT1 and Turbo must never be resident together on mobile. Sample
            // the STT2 resource gate only after the STT1 Core ML cache is gone;
            // otherwise a transient warning caused by the still-resident STT1
            // model blocks the very lane handoff that would release it.
            await whisperRecognitionRuntime.clearCachedModel(at: primaryModelURL)
        }
        let initialMemoryPressure = PlaybackResourceSampler.memoryOnlySample().pressureStage
        var memoryPressure = initialMemoryPressure
        var recoveryPolls = 0
        while recoveryPolls < WhisperRecognitionSTT2LaneHandoffPolicy.recoveryPollCount,
              WhisperRecognitionSTT2LaneHandoffPolicy.requiresBoundedRecoveryPoll(
                didReleasePrimaryLane: shouldReleasePrimaryBeforeSTT2Gate,
                memoryPressureStage: memoryPressure
              ) {
            try await Task.sleep(
                nanoseconds: WhisperRecognitionSTT2LaneHandoffPolicy.recoveryPollNanoseconds
            )
            recoveryPolls += 1
            memoryPressure = PlaybackResourceSampler.memoryOnlySample().pressureStage
        }
        let decision = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
            fullComparisonRequested: whisperRecognitionMenuState.usesFullSTT2Comparison,
            internalBuild: showsWhisperSTT2CandidateControls,
            profile: profile,
            batteryState: battery.state,
            memoryPressureStage: memoryPressure
        )
        var fields: [String: AutomationLogValue] = [
            "stt2_mode": .string(decision.mode.rawValue),
            "stt2_gate_reason": .string(decision.reason),
            "stt2_model_id": .string(WhisperRecognitionSTT2Candidate.fixed.runtimeModelID.rawValue),
            "stt2_runtime_variant": .string(WhisperRecognitionSTT2Candidate.fixed.runtimeVariant),
            "stt2_full_comparison_requested": .bool(whisperRecognitionMenuState.usesFullSTT2Comparison),
            "stt2_mobile_track_presentation": .string("final_assembled_only"),
            "stt2_stt1_visible_before_postpass": .bool(true),
            "stt2_stt1_runtime_cache_released_before_gate": .bool(
                shouldReleasePrimaryBeforeSTT2Gate
            ),
            "stt2_memory_pressure_stage_before_recovery": .string(initialMemoryPressure),
            "stt2_memory_recovery_poll_count": .int(recoveryPolls),
            "memory_pressure_stage": .string(memoryPressure),
            "battery_state": .string(battery.state),
            "battery_level": .double(battery.level ?? -1)
        ]
        guard decision.isAllowed else {
            fields["stt2_runtime_status"] = .string("blocked")
            let laneStatus: WhisperRecognitionEnsembleLaneStatus = decision.reason == "user_disabled"
                ? .off
                : .blocked
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: laneStatus,
                runtimeStatus: "blocked",
                fields: fields
            )
        }
        guard let stt1FinalPacket else {
            fields["stt2_runtime_status"] = .string("missing_stt1_final")
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .failed,
                runtimeStatus: "missing_stt1_final",
                fields: fields
            )
        }

        guard candidate.runtimeModelID != primaryModelID else {
            fields["stt2_runtime_status"] = .string("same_model_as_stt1")
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .blocked,
                runtimeStatus: "same_model_as_stt1",
                fields: fields
            )
        }
        guard let stt2ModelURL else {
            fields["stt2_runtime_status"] = .string("model_not_installed")
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .blocked,
                runtimeStatus: "model_not_installed",
                fields: fields
            )
        }
        fields["stt2_stt1_runtime_cache_released"] = .bool(
            shouldReleasePrimaryBeforeSTT2Gate
        )

        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: max(whisperRecognitionMenuState.progressFraction, 0.96),
            detailText: decision.mode == .fullComparison
                ? "Full STT2 comparison running"
                : "Selected STT2 refinement running",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: .complete,
                stt2: .running,
                vad: .complete
            )
        )
        logAutomation("whisper_menu_stt2_postpass_started", fields: fields)

        do {
            let stt2Rows: [WhisperRecognitionDraftRow]
            let recheckPlan: WhisperRecognitionSTT2RecheckPlan
            let elapsed: TimeInterval
            if decision.mode == .fullComparison {
                recheckPlan = WhisperRecognitionSTT2RecheckPlan(
                    ranges: [],
                    rawRangeCount: 0,
                    totalAudioDuration: duration
                )
                let started = ProcessInfo.processInfo.systemUptime
                let stream = await whisperSTT2CandidatePrewarmRuntime.transcribeSmallModelMediaProgressively(
                    mediaURL: sharedClipAudioCache.audioResult.audioURL,
                    modelFolder: stt2ModelURL,
                    scratchDirectory: scratchDirectory,
                    duration: duration,
                    windowDuration: performanceProfile.firstStableWindowDuration,
                    localeIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier ?? "ko-KR",
                    modelID: candidate.runtimeModelID,
                    sourceLabel: "STT2 Turbo Full Comparison",
                    performanceProfile: performanceProfile,
                    windowStrategy: .defaultStrategy,
                    vadSpeechRanges: vadPlan.speechRanges,
                    vadWindowPolicy: vadPlan.vadWindowPolicy,
                    vadElapsed: vadPlan.elapsed,
                    cachedClipAudioResult: sharedClipAudioCache.audioResult,
                    cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
                    resourceGovernorStateProvider: { [weak self] in
                        self?.whisperRecognitionResourceGovernorState() ?? .idle
                    }
                )
                var lastSTT2Packet: WhisperRecognitionProgressiveSnapshotPacket?
                for try await packet in stream {
                    try Task.checkCancellation()
                    lastSTT2Packet = packet
                }
                stt2Rows = lastSTT2Packet?.snapshot.rows ?? []
                elapsed = max(0, ProcessInfo.processInfo.systemUptime - started)
            } else {
                recheckPlan = WhisperRecognitionSelectiveSTT2Planner.plan(
                    stt1Rows: stt1FinalPacket.snapshot.rows,
                    vadRanges: vadPlan.speechRanges,
                    mediaDuration: duration
                )
                fields["stt2_raw_range_count"] = .int(recheckPlan.rawRangeCount)
                fields["stt2_range_count"] = .int(recheckPlan.ranges.count)
                fields["stt2_range_audio_sec"] = .double(recheckPlan.totalAudioDuration)
                guard !recheckPlan.ranges.isEmpty else {
                    await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
                    fields["stt2_runtime_status"] = .string("no_ranges")
                    logAutomation("whisper_menu_stt2_postpass_completed", fields: fields)
                    return WhisperMenuSTT2PostpassResult(
                        laneStatus: .complete,
                        runtimeStatus: "no_ranges",
                        fields: fields
                    )
                }
                let output = try await whisperSTT2CandidatePrewarmRuntime.transcribeSelectiveSTT2Ranges(
                    sourceAudioURL: sharedClipAudioCache.audioResult.audioURL,
                    modelFolder: stt2ModelURL,
                    scratchDirectory: scratchDirectory,
                    ranges: recheckPlan.ranges,
                    localeIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier ?? "ko-KR",
                    performanceProfile: performanceProfile
                )
                stt2Rows = output.rows
                elapsed = output.elapsed
                fields["stt2_prepared_range_count"] = .int(output.preparedRangeCount)
            }

            try Task.checkCancellation()
            let assembly = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
                stt1Rows: stt1FinalPacket.snapshot.rows,
                stt2Rows: stt2Rows,
                recheckPlan: recheckPlan,
                mode: decision.mode
            )
            if decision.mode == .selective,
               assembly.replacedRowCount > 0 || assembly.insertedRowCount > 0 {
                let finalPacket = WhisperRecognitionProgressiveSnapshotPacket(
                    jobID: stt1FinalPacket.jobID,
                    windowID: stt1FinalPacket.windowID,
                    windowRange: stt1FinalPacket.windowRange,
                    snapshot: WhisperRecognitionDraftTimelineSnapshot(
                        rows: assembly.finalRows,
                        dirtyRanges: recheckPlan.ranges.map {
                            WhisperRecognitionDirtyRange(start: $0.start, end: $0.end)
                        },
                        generatedThrough: stt1FinalPacket.snapshot.generatedThrough
                    ),
                    progress: stt1FinalPacket.progress,
                    sequence: stt1FinalPacket.sequence,
                    isFinal: true,
                    windowStrategyID: stt1FinalPacket.windowStrategyID,
                    vadWindowPolicy: stt1FinalPacket.vadWindowPolicy,
                    plannedWindowCount: stt1FinalPacket.plannedWindowCount,
                    effectiveWindowDuration: stt1FinalPacket.effectiveWindowDuration,
                    resolvedLocaleIdentifier: stt1FinalPacket.resolvedLocaleIdentifier,
                    audioPreprocessingMetrics: stt1FinalPacket.audioPreprocessingMetrics,
                    runtimeMetrics: stt1FinalPacket.runtimeMetrics
                )
                await applyWhisperProgressiveSnapshotPreparingOffMain(finalPacket)
            }
            fields["stt2_runtime_status"] = .string("completed")
            fields["stt2_latency_sec"] = .double(elapsed)
            fields["stt2_candidate_row_count"] = .int(assembly.candidateRowCount)
            fields["stt2_replaced_row_count"] = .int(assembly.replacedRowCount)
            fields["stt2_inserted_row_count"] = .int(assembly.insertedRowCount)
            fields["stt2_final_publish_count"] = .int(
                assembly.replacedRowCount > 0 || assembly.insertedRowCount > 0 ? 1 : 0
            )
            await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
            fields["stt2_runtime_cache_released"] = .bool(true)
            logAutomation("whisper_menu_stt2_postpass_completed", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .complete,
                runtimeStatus: "completed",
                fields: fields
            )
        } catch is CancellationError {
            await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
            throw CancellationError()
        } catch {
            await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
            fields["stt2_runtime_status"] = .string("failed")
            fields["stt2_runtime_cache_released"] = .bool(true)
            fields["stt2_error"] = .string(String(describing: error))
            logAutomation("whisper_menu_stt2_postpass_failed", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .failed,
                runtimeStatus: "failed",
                fields: fields
            )
        }
    }

    nonisolated static func prepareWhisperRecognitionSharedClipAudioCache(
        mediaURL: URL,
        sourceAsset: AVAsset? = nil,
        duration: TimeInterval,
        scratchDirectory: URL,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice
    ) async throws -> WhisperRecognitionSharedClipAudioCache {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let extractor = WhisperRecognitionMediaAudioExtractor()
        let maximumDuration = duration > 0 ? duration : nil
        let result: WhisperRecognitionAudioExtractionResult
        if let sourceAsset {
            result = try await extractor.extractAudio(
                request: WhisperRecognitionAudioAssetExtractionRequest(
                    sourceAsset: sourceAsset,
                    sourceMediaURL: mediaURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: maximumDuration,
                    startTime: 0,
                    preprocessingMode: preprocessingMode
                )
            )
        } else {
            result = try await extractor.extractAudio(
                request: WhisperRecognitionAudioExtractionRequest(
                    sourceMediaURL: mediaURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: maximumDuration,
                    startTime: 0,
                    preprocessingMode: preprocessingMode
                )
            )
        }
        return WhisperRecognitionSharedClipAudioCache(
            audioResult: result,
            elapsed: ProcessInfo.processInfo.systemUptime - startedAt
        )
    }

    nonisolated static func removeWhisperRecognitionTemporaryAudio(
        _ result: WhisperRecognitionAudioExtractionResult,
        fileManager: FileManager = .default
    ) {
        for url in result.temporaryAudioURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) async -> WhisperRecognitionVADWindowPlan {
        await prepareWhisperRecognitionVADWindowPlan(
            mediaURL: mediaURL,
            duration: duration,
            sharedClipAudioCache: nil,
            vadWindowPolicy: vadWindowPolicy
        )
    }

    func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache? = nil,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) async -> WhisperRecognitionVADWindowPlan {
        let cachedRanges = Self.whisperRecognitionVADSpeechRanges(
            from: waveformSpeechRanges,
            duration: duration
        )
        if !cachedRanges.isEmpty {
            let plan = Self.whisperRecognitionVADWindowPlan(
                source: "waveform_loaded_ranges",
                rawRanges: waveformSpeechRanges,
                speechRanges: cachedRanges,
                duration: duration,
                elapsed: 0,
                detectorLabel: "Waveform VAD",
                detectorSource: "waveform_cache",
                usesSharedClipAudioCache: false,
                sharedClipAudioCacheElapsed: 0,
                vadWindowPolicy: vadWindowPolicy
            )
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_completed", fields: fields)
            return plan
        }

        if case .loading = waveformSpeechRegionLoadState,
           let existingTask = waveformSpeechRegionSession.loadTask {
            logAutomation(
                "whisper_menu_vad_started",
                fields: [
                    "vad_source": .string("waveform_existing_task"),
                    "status": .string("started")
                ]
            )
            let startedAt = ProcessInfo.processInfo.systemUptime
            let result = await existingTask.value
            return applyWhisperRecognitionVADResult(
                result,
                source: "waveform_existing_task",
                duration: duration,
                elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt,
                vadWindowPolicy: vadWindowPolicy
            )
        }

        let requestID = UUID()
        let vadURL = sharedClipAudioCache?.audioResult.audioURL ?? mediaURL
        let vadSource = sharedClipAudioCache == nil ? "speech_region_loader" : "shared_clip_audio_cache"
        let request = WaveformSpeechRegionLoadRequest(
            requestID: requestID,
            url: vadURL,
            sourceID: mediaURL.lastPathComponent,
            durationHint: duration > 0 ? duration : nil,
            sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
            noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
        )
        logAutomation(
            "whisper_menu_vad_started",
            fields: [
                "vad_source": .string(vadSource),
                "media_filename": .string(mediaURL.lastPathComponent),
                "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                "vad_uses_shared_clip_audio_cache": .bool(sharedClipAudioCache != nil),
                "vad_shared_clip_audio_cache_elapsed_sec": .double(sharedClipAudioCache?.elapsed ?? 0),
                "status": .string("started")
            ]
        )
        let startedAt = ProcessInfo.processInfo.systemUptime
        let result = await speechRegionLoader(request).value
        return applyWhisperRecognitionVADResult(
            result,
            source: vadSource,
            duration: duration,
            elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt,
            usesSharedClipAudioCache: sharedClipAudioCache != nil,
            sharedClipAudioCacheElapsed: sharedClipAudioCache?.elapsed ?? 0,
            vadWindowPolicy: vadWindowPolicy
        )
    }

    private func applyWhisperRecognitionVADResult(
        _ result: WaveformSpeechRegionLoadResult,
        source: String,
        duration: TimeInterval,
        elapsedOverride: TimeInterval? = nil,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) -> WhisperRecognitionVADWindowPlan {
        let elapsed = max(0, elapsedOverride ?? (Double(result.elapsedMilliseconds) / 1000))
        if result.isCancelled {
            let plan = WhisperRecognitionVADWindowPlan(
                runtimeStatus: "cancelled",
                source: source,
                vadWindowPolicy: vadWindowPolicy,
                speechRanges: [],
                rawRangeCount: result.extraction.speechRanges.count,
                rangeCount: 0,
                coverage: 0,
                duration: max(0, duration),
                elapsed: elapsed,
                detectorLabel: result.extraction.detectorLabel,
                detectorSource: result.extraction.detectorSource,
                usesSharedClipAudioCache: usesSharedClipAudioCache,
                sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed
            )
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_cancelled", fields: fields)
            return plan
        }

        let speechRanges = Self.whisperRecognitionVADSpeechRanges(
            from: result.extraction.speechRanges,
            duration: duration
        )
        let plan = Self.whisperRecognitionVADWindowPlan(
            source: source,
            rawRanges: result.extraction.speechRanges,
            speechRanges: speechRanges,
            duration: duration,
            elapsed: elapsed,
            detectorLabel: result.extraction.detectorLabel,
            detectorSource: result.extraction.detectorSource,
            usesSharedClipAudioCache: usesSharedClipAudioCache,
            sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed,
            vadWindowPolicy: vadWindowPolicy
        )
        let fields = Self.whisperRecognitionVADFields(plan)
        whisperProgressiveLatestVADMetricFields = fields
        logAutomation("whisper_menu_vad_completed", fields: fields)
        return plan
    }

    private func ensureWhisperMenuModelDownloaded(
        _ modelID: WhisperRecognitionModelID
    ) async throws -> WhisperRecognitionModelRecord {
        if let modelURL = whisperMenuModelURLsByID[modelID],
           let installInfo = Self.verifiedWhisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            fileManager: .default
           ) {
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_existing_url",
                installInfo: installInfo
            )
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: installInfo.checksum,
                checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
                updatedAt: Date()
            )
        }
        if let modelURL = installedWhisperMenuModelURL(for: modelID),
           let installInfo = Self.verifiedWhisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            fileManager: .default
           ) {
            whisperMenuModelURLsByID[modelID] = modelURL
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_disk_cache",
                installInfo: installInfo
            )
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: installInfo.checksum,
                checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
                updatedAt: Date()
            )
        }
        guard whisperMenuModelCanDownload(modelID) else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
        }
        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        startWhisperModelDownloadProgressTicker(modelID: modelID)
        defer {
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
        }
        let record = try await downloadWhisperMenuModel(modelID)
        if let modelURL = record.localURL,
           Self.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: .default) {
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: modelURL,
                checksum: record.checksum ?? ""
            )
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_download_completed",
                installInfo: installInfo
            )
        }
        return record
    }

    private func restoreWhisperMenuModelState(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        reason: String,
        installInfo providedInstallInfo: WhisperRecognitionModelInstallInfo? = nil
    ) {
        let installInfo = providedInstallInfo
            ?? Self.verifiedWhisperMenuModelInstallInfo(for: modelID, modelURL: modelURL, fileManager: .default)
            ?? Self.whisperMenuModelInstallInfo(for: modelID, modelURL: modelURL, checksum: "")
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos[modelID] = installInfo
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        logAutomation(
            "whisper_menu_model_cache_restored",
            fields: [
                "reason": .string(reason),
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "installed_version": .string(installInfo.installedVersion),
                "available_version": .string(installInfo.availableVersion),
                "status": .string("ok")
            ]
        )
    }

    private func downloadWhisperMenuModel(_ modelID: WhisperRecognitionModelID) async throws -> WhisperRecognitionModelRecord {
        try Task.checkCancellation()
        let downloadBase = Self.whisperMenuModelBaseURL(fileManager: .default)
        try? FileManager.default.createDirectory(at: downloadBase, withIntermediateDirectories: true)
        Self.markWhisperMenuStorageUserVisible(at: downloadBase.deletingLastPathComponent())
        let record = try await whisperRecognitionRuntime.downloadModel(
            modelID,
            downloadBase: downloadBase
        )
        try Task.checkCancellation()
        if let modelURL = record.localURL {
            let migrated = Self.migrateLegacyWhisperMenuModelIfNeeded(
                for: modelID,
                fileManager: .default
            )
            let finalModelURL = Self.isCompleteWhisperMenuModelDirectory(
                migrated.modelURL,
                fileManager: .default
            ) ? migrated.modelURL : modelURL
            whisperMenuModelURLsByID[modelID] = finalModelURL
            let installChecksum = await Self.whisperMenuModelArtifactChecksum(
                for: finalModelURL,
                fallbackChecksum: record.checksum ?? ""
            )
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: finalModelURL,
                checksum: installChecksum
            )
            // DEX-194: a cancel that arrives during the async checksum computation
            // above already ran `cancelWhisperRecognitionModelDownload` →
            // `cleanupWhisperMenuPartialDownload`, which removed the model directory.
            // Writing the install-info sidecar now would re-create ONE residual file
            // (`taption-model-install.json`) that outlives that cleanup. Bail before
            // the write so a cancelled download persists nothing; the cancellation
            // then propagates to `performWhisperMenuModelDownload`'s CancellationError
            // path, which is a no-op because the directory is already gone.
            try Task.checkCancellation()
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: finalModelURL, fileManager: .default)
            return WhisperRecognitionModelRecord(
                modelID: record.modelID,
                state: record.state,
                localURL: finalModelURL,
                checksum: installChecksum,
                checksumSource: record.checksumSource,
                updatedAt: record.updatedAt
            )
        }
        return record
    }

    private func markWhisperMenuModelInstalled(
        _ modelID: WhisperRecognitionModelID,
        detailText: String,
        installInfo: WhisperRecognitionModelInstallInfo? = nil
    ) {
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        if let installInfo {
            installInfos[modelID] = installInfo
        }
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: .installed,
            progressFraction: 1,
            detailText: detailText
        )
    }

    @discardableResult
    private func refreshWhisperMenuModelInstallInfoAfterPrepare(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        checksum: String
    ) -> String {
        guard !checksum.isEmpty else { return "" }
        let installInfo = Self.whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: checksum
        )
        Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
        whisperMenuModelURLsByID[modelID] = modelURL
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos[modelID] = installInfo
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        return checksum
    }

    static func reusableWhisperMenuModelInstallInfoChecksum(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        installInfo: WhisperRecognitionModelInstallInfo?
    ) -> String? {
        guard let installInfo,
              !installInfo.checksum.isEmpty else {
            return nil
        }
        let currentInstallInfo = whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: installInfo.checksum,
            installedVersion: installInfo.installedVersion,
            installedAtISO8601: installInfo.installedAtISO8601
        )
        guard installInfo == currentInstallInfo else {
            return nil
        }
        return installInfo.checksum
    }

    private func whisperMenuModelInstallChecksumForRefresh(
        modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) async -> WhisperMenuInstallChecksumRefreshResult {
        if let checksum = Self.reusableWhisperMenuModelInstallInfoChecksum(
            for: modelID,
            modelURL: modelURL,
            installInfo: whisperRecognitionMenuState.modelInstallInfosByID[modelID]
        ) {
            return WhisperMenuInstallChecksumRefreshResult(
                checksum: checksum,
                source: "cached_install_info"
            )
        }
        let checksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        return WhisperMenuInstallChecksumRefreshResult(
            checksum: checksum,
            source: "artifact_digest"
        )
    }

    @discardableResult
    private func refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
        modelID: WhisperRecognitionModelID
    ) async -> WhisperMenuInstallChecksumRefreshResult {
        guard let modelURL = whisperMenuModelURLsByID[modelID] else {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "missing_model_url")
        }
        let refresh = await whisperMenuModelInstallChecksumForRefresh(
            modelID: modelID,
            modelURL: modelURL
        )
        let appliedChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: refresh.checksum
        )
        guard !appliedChecksum.isEmpty else {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "empty_checksum")
        }
        return WhisperMenuInstallChecksumRefreshResult(
            checksum: appliedChecksum,
            source: refresh.source
        )
    }

    nonisolated private static func whisperMenuModelArtifactChecksum(
        for modelURL: URL,
        fallbackChecksum: String = ""
    ) async -> String {
        await Task.detached(priority: .utility) {
            (try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
            )) ?? fallbackChecksum
        }.value
    }

    private func rejectWhisperMenuAction(
        _ action: String,
        modelID: WhisperRecognitionModelID,
        reason: String
    ) {
        let detail: String
        switch reason {
        case "missing_video":
            detail = "Open a video before Auto Caption"
        case "model_missing":
            detail = "Download \(whisperMenuModelDisplayName(modelID)) before Auto Caption"
        case "model_gate":
            detail = whisperMenuModelGateDetail(modelID)
        default:
            detail = "Auto Caption action unavailable"
        }
        updateWhisperRecognitionMenuState(
            phase: .failed,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: detail
        )
        statusMessage = detail
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "action": .string(action),
                "model_id": .string(modelID.rawValue),
                "reason": .string(reason),
                "runtime_download_supported": .bool(
                    WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
                ),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("rejected")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation(
            "whisper_menu_action_rejected",
            fields: fields
        )
    }

    nonisolated static func whisperRecognitionVADSpeechRanges(
        from ranges: [WaveformSpeechRange],
        duration: TimeInterval
    ) -> [RecognitionTimeRange] {
        let clampedDuration = max(0, duration)
        guard clampedDuration > 0 else { return [] }
        var converted: [RecognitionTimeRange] = []
        converted.reserveCapacity(ranges.count)
        for range in ranges {
            let start = max(0, min(clampedDuration, range.start))
            let end = max(0, min(clampedDuration, range.end))
            if end > start {
                converted.append(RecognitionTimeRange(start: start, end: end))
            }
        }
        converted.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }
        return converted
    }

    static func whisperRecognitionVADWindowPlan(
        source: String,
        rawRanges: [WaveformSpeechRange],
        speechRanges: [RecognitionTimeRange],
        duration: TimeInterval,
        elapsed: TimeInterval,
        detectorLabel: String,
        detectorSource: String,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) -> WhisperRecognitionVADWindowPlan {
        let coverage = speechRanges.reduce(0) { total, range in
            total + max(0, range.end - range.start)
        }
        return WhisperRecognitionVADWindowPlan(
            runtimeStatus: speechRanges.isEmpty ? "empty" : "complete",
            source: source,
            vadWindowPolicy: vadWindowPolicy,
            speechRanges: speechRanges,
            rawRangeCount: rawRanges.count,
            rangeCount: speechRanges.count,
            coverage: coverage,
            duration: max(0, duration),
            elapsed: max(0, elapsed),
            detectorLabel: detectorLabel,
            detectorSource: detectorSource,
            usesSharedClipAudioCache: usesSharedClipAudioCache,
            sharedClipAudioCacheElapsed: max(0, sharedClipAudioCacheElapsed)
        )
    }

    static func whisperRecognitionDisabledVADWindowPlan(
        duration: TimeInterval
    ) -> WhisperRecognitionVADWindowPlan {
        WhisperRecognitionVADWindowPlan(
            runtimeStatus: "disabled",
            source: "proof_policy_disabled",
            vadWindowPolicy: .disabled,
            speechRanges: [],
            rawRangeCount: 0,
            rangeCount: 0,
            coverage: 0,
            duration: max(0, duration),
            elapsed: 0,
            detectorLabel: "",
            detectorSource: "",
            usesSharedClipAudioCache: false,
            sharedClipAudioCacheElapsed: 0
        )
    }

    static func whisperRecognitionVADFields(
        _ plan: WhisperRecognitionVADWindowPlan
    ) -> [String: AutomationLogValue] {
        [
            "vad_runtime_status": .string(plan.runtimeStatus),
            "vad_source": .string(plan.source),
            "vad_window_policy": .string(plan.vadWindowPolicy.rawValue),
            "vad_policy": .string(plan.vadWindowPolicy.rawValue),
            "vad_raw_range_count": .int(plan.rawRangeCount),
            "vad_range_count": .int(plan.rangeCount),
            "vad_segment_count": .int(plan.rangeCount),
            "vad_coverage_sec": .double(plan.coverage),
            "vad_coverage_ratio": .double(plan.coverageRatio),
            "vad_elapsed_sec": .double(plan.elapsed),
            "runtime_vad_elapsed_sec": .double(plan.elapsed),
            "vad_detector_label": .string(plan.detectorLabel),
            "vad_detector_source": .string(plan.detectorSource),
            "vad_uses_shared_clip_audio_cache": .bool(plan.usesSharedClipAudioCache),
            "vad_shared_clip_audio_cache_elapsed_sec": .double(plan.sharedClipAudioCacheElapsed),
            "status": .string(plan.runtimeStatus == "complete" || plan.runtimeStatus == "empty" ? "ok" : plan.runtimeStatus)
        ]
    }

    private func whisperMenuModelCanDownload(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
    }

    private func whisperMenuModelCanDelete(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.descriptor(for: modelID) != nil
    }

    private func whisperMenuCurrentLaneStatus(
        _ lane: WhisperRecognitionEnsembleLane,
        fallback: WhisperRecognitionEnsembleLaneStatus
    ) -> WhisperRecognitionEnsembleLaneStatus {
        whisperRecognitionMenuState.ensembleIndicators.first { $0.lane == lane }?.status ?? fallback
    }

    private func whisperMenuModelIsReadyForRecognition(_ modelID: WhisperRecognitionModelID) -> Bool {
        guard whisperRecognitionMenuState.installedModelIDs.contains(modelID) else {
            return false
        }
        if let modelURL = whisperMenuModelURLsByID[modelID],
           Self.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: .default) {
            return true
        }
        return installedWhisperMenuModelURL(for: modelID) != nil
    }

    private func whisperMenuModelAvailabilityFields(
        _ modelID: WhisperRecognitionModelID
    ) -> [String: AutomationLogValue] {
        let installedUsable = whisperMenuModelIsReadyForRecognition(modelID)
        let manifestDecision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        let runtimeDownloadSupported = WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
        let manifestGateReason = installedUsable
            ? "local_model_installed_manifest_not_required"
            : manifestDecision.reason
        let manifestGateBlocksCurrentOperation = !installedUsable && !runtimeDownloadSupported
        return [
            "model_gate_reason": .string(whisperMenuModelGateReason(modelID)),
            "model_installed_usable": .bool(installedUsable),
            "manifest_gate_reason": .string(manifestGateReason),
            "manifest_gate_original_reason": .string(manifestDecision.reason),
            "manifest_gate_scope": .string(
                installedUsable ? "remote_download_or_update_only" : "runtime_catalog_or_remote_manifest"
            ),
            "manifest_gate_blocks_current_operation": .bool(manifestGateBlocksCurrentOperation),
            "runtime_download_supported": .bool(runtimeDownloadSupported)
        ]
    }

    private func whisperMenuModelDisplayName(_ modelID: WhisperRecognitionModelID) -> String {
        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.displayName ?? modelID.rawValue
    }

    private func whisperMenuDownloadFailureDetail(
        modelID: WhisperRecognitionModelID,
        error: Error
    ) -> String {
        let displayName = whisperMenuModelDisplayName(modelID)
        if let runtimeError = error as? WhisperKitRecognitionRuntimeError {
            switch runtimeError {
            case .unsupportedModel, .unsupportedRuntimeVariant:
                return "\(displayName) download failed · unsupported model variant"
            case .artifactManifestMissing:
                return "\(displayName) download failed · artifact manifest missing"
            case .artifactIntegrityMismatch:
                return "\(displayName) download failed · artifact verification failed"
            }
        }
        return "\(displayName) download failed"
    }

    private func whisperMenuModelGateDetail(_ modelID: WhisperRecognitionModelID) -> String {
        let displayName = whisperMenuModelDisplayName(modelID)
        if whisperRecognitionMenuState.installedModelIDs.contains(modelID),
           !whisperMenuModelIsReadyForRecognition(modelID) {
            return "\(displayName) installed model is incomplete · delete it and install again"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return "\(displayName) is not enabled yet · manifest/checksum proof required"
        case "large_requires_small_pipeline_proof":
            return "\(displayName) is not enabled yet · Small pipeline proof required"
        default:
            guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
                return "\(displayName) is not available for runtime download in this build"
            }
            return "\(displayName) is not enabled yet"
        }
    }

    private func whisperMenuModelGateReason(_ modelID: WhisperRecognitionModelID) -> String {
        if whisperMenuModelIsReadyForRecognition(modelID) {
            return "installed_usable"
        }
        if whisperRecognitionMenuState.installedModelIDs.contains(modelID) {
            return "installed_artifact_missing"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return decision.reason
        default:
            break
        }
        guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
            return "runtime_download_unsupported"
        }
        return "runtime_download_supported"
    }

    /// DEX-104 model-storage fixture: pins the selected model without the
    /// prewarm side effect of `selectWhisperRecognitionModel` (the fixture
    /// artifacts are fake and must never be loaded by WhisperKit).
    func selectWhisperMenuModelForModelStorageFixture(_ modelID: WhisperRecognitionModelID) {
        updateWhisperRecognitionMenuState(
            selectedModelID: modelID,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
    }

    private func updateWhisperRecognitionMenuState(
        selectedModelID: WhisperRecognitionModelID? = nil,
        installedModelIDs: Set<WhisperRecognitionModelID>? = nil,
        modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo]? = nil,
        usesSTT2Candidate: Bool? = nil,
        usesFullSTT2Comparison: Bool? = nil,
        phase: WhisperRecognitionMenuPhase,
        progressFraction: Double,
        detailText: String,
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator]? = nil
    ) {
        whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: selectedModelID ?? whisperRecognitionMenuState.selectedModelID,
            installedModelIDs: installedModelIDs ?? whisperRecognitionMenuState.installedModelIDs,
            modelInstallInfosByID: modelInstallInfosByID ?? whisperRecognitionMenuState.modelInstallInfosByID,
            usesSTT2Candidate: usesSTT2Candidate ?? whisperRecognitionMenuState.usesSTT2Candidate,
            usesFullSTT2Comparison: usesFullSTT2Comparison ?? whisperRecognitionMenuState.usesFullSTT2Comparison,
            phase: phase,
            progressFraction: progressFraction,
            detailText: detailText,
            ensembleIndicators: ensembleIndicators ?? whisperRecognitionMenuState.ensembleIndicators
        )
    }

    private static func whisperMenuEnsembleIndicators(
        stt1: WhisperRecognitionEnsembleLaneStatus,
        stt2: WhisperRecognitionEnsembleLaneStatus = .off,
        vad: WhisperRecognitionEnsembleLaneStatus = .on
    ) -> [WhisperRecognitionEnsembleIndicator] {
        [
            WhisperRecognitionEnsembleIndicator(lane: .stt1, status: stt1),
            WhisperRecognitionEnsembleIndicator(lane: .stt2, status: stt2),
            WhisperRecognitionEnsembleIndicator(lane: .vad, status: vad)
        ]
    }

    private static func whisperMenuEnsembleFields(
        stt1: WhisperRecognitionEnsembleLaneStatus,
        stt2: WhisperRecognitionEnsembleLaneStatus = .off,
        vad: WhisperRecognitionEnsembleLaneStatus = .on
    ) -> [String: AutomationLogValue] {
        [
            "stt1_status": .string(stt1.rawValue),
            "stt2_status": .string(stt2.rawValue),
            "vad_status": .string(vad.rawValue)
        ]
    }

    private static func whisperMenuRecognitionRuntimeFields(
        stt2CandidateEnabled: Bool,
        resourceProfile: DeviceResourceProfile,
        vadRuntimeStatus: String = "not_run"
    ) -> [String: AutomationLogValue] {
        var fields = whisperMenuSTT2CandidateFields(
            enabled: stt2CandidateEnabled,
            runtimeStatus: "not_run"
        )
        fields.merge(
            whisperMenuRuntimeContextFields(
                resourceProfile: resourceProfile,
                vadRuntimeStatus: vadRuntimeStatus
            ),
            uniquingKeysWith: { _, new in new }
        )
        return fields
    }

    nonisolated static func whisperMenuRecognitionComputeFields(
        workerCount: Int
    ) -> [String: AutomationLogValue] {
        let policy = WhisperKitRecognitionRuntime.recognitionComputePolicy
        return [
            "whisper_compute_mel": .string(policy.melCompute),
            "whisper_compute_audio_encoder": .string(policy.audioEncoderCompute),
            "whisper_compute_text_decoder": .string(policy.textDecoderCompute),
            "whisper_parallel_worker_count": .int(workerCount),
            "whisper_compute_policy_status": .string("continued_analysis_background_safe"),
            "whisper_compute_uses_gpu": .bool(false),
            "background_gpu_capability_required": .bool(false)
        ]
    }

    private static func whisperMenuRuntimeContextFields(
        resourceProfile: DeviceResourceProfile,
        vadRuntimeStatus: String
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [:]
        fields["recognition_runtime_mode"] = .string("single_whisperkit_progressive")
        fields["vad_candidate_enabled"] = .bool(true)
        fields["vad_runtime_status"] = .string(vadRuntimeStatus)
        fields["device_performance_tier"] = .string(resourceProfile.performanceTier.rawValue)
        fields["physical_memory_bytes"] = .int(Int(min(resourceProfile.physicalMemoryBytes, UInt64(Int.max))))
        fields["active_processor_count"] = .int(resourceProfile.activeProcessorCount)
        fields["low_power_mode_enabled"] = .bool(resourceProfile.lowPowerModeEnabled)
        fields["thermal_state"] = .string(thermalStateName(resourceProfile.thermalState))
        fields.merge(whisperMenuBatteryFields(), uniquingKeysWith: { _, new in new })
        return fields
    }

    private static func whisperMenuSTT2CandidateFields(
        enabled: Bool,
        runtimeStatus: String
    ) -> [String: AutomationLogValue] {
        let candidate = WhisperRecognitionSTT2Candidate.fixed
        return [
            "stt2_candidate_enabled": .bool(enabled),
            "stt2_candidate_source_model_id": .string(candidate.sourceModelID),
            "stt2_candidate_source_model_card_url": .string(candidate.sourceModelCardURL),
            "stt2_candidate_source_license": .string(candidate.sourceLicense),
            "stt2_candidate_model_id": .string(candidate.runtimeModelID.rawValue),
            "stt2_candidate_runtime_variant": .string(candidate.runtimeVariant),
            "stt2_candidate_model_repository": .string(candidate.modelRepository),
            "stt2_license_metadata_status": .string(candidate.licenseMetadataStatus),
            "stt2_release_gate": .string(candidate.releaseGate),
            "stt2_runtime_status": .string(runtimeStatus),
            "stt2_candidate_count": .int(enabled ? 1 : 0),
            "stt2_coverage_ratio": .double(0),
            "stt2_selected_source_ratio": .double(0),
            "stt2_latency_sec": .double(0),
            "stt2_memory_bytes_peak": .int(0),
            "stt2_cancellation_status": .string("not_started"),
            "stt2_prepare_mitigation_policy": .string(enabled ? "explicit_queued_ui" : "off"),
            "stt2_prepare_mitigation_status": .string(
                enabled ? "source_ui_queue_only_no_public_exposure" : "off"
            )
        ]
    }

    private static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    private static func whisperMenuBatteryFields() -> [String: AutomationLogValue] {
        let snapshot = whisperMenuBatterySnapshot()
        return [
            "battery_level": .double(snapshot.level ?? -1),
            "battery_level_status": .string(snapshot.level == nil ? "unavailable" : "sampled"),
            "battery_state": .string(snapshot.state)
        ]
    }

    private static func whisperMenuBatterySnapshot() -> WhisperMenuBatterySnapshot {
        let device = UIDevice.current
        let wasBatteryMonitoringEnabled = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        let batteryLevel = Double(device.batteryLevel)
        let batteryLevelIsAvailable = batteryLevel >= 0
        let batteryState = whisperMenuBatteryStateName(device.batteryState)
        if !wasBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = false
        }
        return WhisperMenuBatterySnapshot(
            level: batteryLevelIsAvailable ? batteryLevel : nil,
            state: batteryState
        )
    }

    private static func whisperMenuBatteryStateName(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown:
            return "unknown"
        case .unplugged:
            return "unplugged"
        case .charging:
            return "charging"
        case .full:
            return "full"
        @unknown default:
            return "unknown"
        }
    }
}
