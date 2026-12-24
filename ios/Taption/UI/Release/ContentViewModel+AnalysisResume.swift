import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    var currentAnalysisResumeFingerprint: String {
        AnalysisResumeCheckpointStore.mediaFingerprint(
            projectURL: loadedAISSProjectURL,
            videoURL: selectedVideoURL,
            photoLibraryIdentifier: selectedPhotoLibraryVideoIdentifier,
            totalFrames: max(0, videoState.totalFrames)
        )
    }

    func buildCurrentAnalysisResumeCheckpoint(
        runMode: AnalysisResumeRunMode? = nil,
        plannedStagesOverride: [AutoCaptionMenuRunStage]? = nil,
        completedStagesOverride: [AutoCaptionMenuRunStage]? = nil,
        activeStageOverride: AutoCaptionMenuRunStage? = nil,
        translationCheckpoint: AnalysisResumeTranslationCheckpoint? = nil,
        cloudConsentConfirmedForMedia: Bool = false
    ) -> AnalysisResumeCheckpoint {
        let fps = FrameClockSync.normalizeFPS(
            videoState.totalFrames > 0 ? videoState.normalizedFPS : nleTimelinePrimaryFPS
        )
        let totalFrames = max(0, videoState.totalFrames)
        let duration = videoState.durationFrameTime > 0
            ? videoState.durationFrameTime
            : videoState.duration

        let resolvedRunMode: AnalysisResumeRunMode
        let planned: [AutoCaptionMenuRunStage]
        var completed: [AutoCaptionMenuRunStage]
        let active: AutoCaptionMenuRunStage?

        if let runMode {
            resolvedRunMode = runMode
            planned = plannedStagesOverride ?? autoCaptionMenuRunState.plannedStages
            completed = completedStagesOverride ?? autoCaptionMenuRunState.completedStages
            active = activeStageOverride ?? autoCaptionMenuRunState.activeStage
        } else if !autoCaptionMenuRunState.plannedStages.isEmpty {
            resolvedRunMode = .combined
            planned = autoCaptionMenuRunState.plannedStages
            completed = autoCaptionMenuRunState.completedStages
            active = autoCaptionMenuRunState.activeStage
        } else if whisperUserRecognitionTask != nil {
            resolvedRunMode = .autoCaptionOnly
            planned = [.autoCaption]
            completed = []
            active = .autoCaption
        } else if cutBoundaryDetectionTask != nil {
            resolvedRunMode = .cutAnalysisOnly
            planned = [.cutAnalysis]
            completed = []
            active = .cutAnalysis
        } else if waveformSpeechRegionSession.loadTask != nil {
            resolvedRunMode = .vadOnly
            planned = [.vad]
            completed = []
            active = .vad
        } else if speakerDiarizationTask != nil {
            resolvedRunMode = .speakerOnly
            planned = [.speakerRecognition]
            completed = []
            active = .speakerRecognition
        } else {
            resolvedRunMode = .translationOnly
            planned = [.translation]
            completed = []
            active = .translation
        }

        // Preserve concurrent cut completion even when Auto Caption pauses mid-run.
        if analysisResumeCoordinator.concurrentCutAnalysisCompletedInRun,
           planned.contains(.cutAnalysis),
           !completed.contains(.cutAnalysis) {
            completed.append(.cutAnalysis)
        }

        let subtitleAnchor = AnalysisSegmentRollbackPolicy.subtitleRollbackAnchor(
            completedSubtitles: subtitles,
            fps: fps
        )
        let analysisCutFrames = timelineCutBoundaryCandidates.candidates
            .filter { $0.kind == .exact && $0.origin == .analysis }
            .map(\.frame)
            .sorted()
        let manualCutFrames = timelineCutBoundaryCandidates.candidates
            .filter { $0.origin == .manual }
            .map(\.frame)
            .sorted()
        let clipStarts = nleTimelineClips
            .filter { ($0.kind == .video || $0.timelineTrackType == "video") && $0.timelineStartFrame > 0 }
            .map(\.timelineStartFrame)
        let cutAnchor = AnalysisSegmentRollbackPolicy.cutAnalysisRollbackAnchor(
            confirmedCutFrames: analysisCutFrames,
            clipStartFrames: clipStarts,
            totalFrames: totalFrames
        )
        let vadAnchor = AnalysisSegmentRollbackPolicy.vadRollbackAnchor(
            completedRanges: waveformSpeechRanges
        )
        let speakerCompleted = subtitles.filter {
            !$0.isGap && $0.speaker != nil && !($0.speaker ?? "").isEmpty
        }
        let speakerAnchor = AnalysisSegmentRollbackPolicy.subtitleRollbackAnchor(
            completedSubtitles: speakerCompleted,
            fps: fps
        )

        return AnalysisResumeCheckpoint(
            mediaFingerprint: currentAnalysisResumeFingerprint,
            isSavedProject: loadedAISSProjectURL != nil,
            runMode: resolvedRunMode,
            plannedStages: planned,
            completedStages: completed,
            activeStage: active,
            pendingDeferredCutSubtitleAlignment:
                analysisResumeCoordinator.pendingDeferredCutSubtitleAlignment
                || autoCaptionDefersCutAlignmentUntilBothComplete,
            fps: fps,
            totalFrames: totalFrames,
            mediaDuration: duration,
            preferredModelIDRawValue: whisperRecognitionMenuState.stt1ModelID?.rawValue,
            cloudConsentConfirmedForMedia: cloudConsentConfirmedForMedia
                || analysisResumeCoordinator.allowsAutoResumeCloudConsent(
                    for: currentAnalysisResumeFingerprint
                ),
            preservedSubtitles: subtitles.filter {
                !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            },
            protectedSubtitleIDs: Array(whisperProgressiveProtectedRanges.keys),
            subtitleRollbackTime: subtitleAnchor.anchorTime,
            cutAnalysisRollbackAlignedFrame: cutAnchor.alignedStartFrame,
            confirmedCutFrames: analysisCutFrames,
            manualCutFrames: manualCutFrames,
            vadRollbackTime: vadAnchor.anchorTime,
            completedVADRanges: waveformSpeechRanges,
            speakerRollbackTime: speakerAnchor.anchorTime,
            translationCheckpoint: translationCheckpoint
        )
    }

    func persistPeriodicAnalysisCheckpoint(
        translationCheckpoint: AnalysisResumeTranslationCheckpoint? = nil
    ) {
        guard isVideoLoaded else { return }
        guard !autoCaptionMenuRunState.plannedStages.isEmpty
            || whisperUserRecognitionTask != nil
            || cutBoundaryDetectionTask != nil
            || waveformSpeechRegionSession.loadTask != nil
            || speakerDiarizationTask != nil
            || translationCheckpoint != nil else { return }
        let checkpoint = buildCurrentAnalysisResumeCheckpoint(
            translationCheckpoint: translationCheckpoint
        )
        guard checkpoint.hasIncompleteWork else { return }
        analysisResumeCoordinator.savePeriodicCheckpoint(checkpoint)
    }

    func clearActiveAnalysisResumeCheckpoint(reason: String) {
        let fingerprint = currentAnalysisResumeFingerprint
        analysisResumeCoordinator.clearCheckpoint(for: fingerprint)
        analysisResumeCoordinator.resetRunTracking()
        logAutomation(
            "analysis_resume_checkpoint_cleared",
            fields: [
                "reason": .string(reason),
                "status": .string("cleared")
            ]
        )
    }

    func inspectAnalysisResumeCheckpointForLoadedMedia() {
        guard isVideoLoaded else {
            analysisResumeCoordinator.dismissRecoveryBanner(clearingCheckpoint: false)
            return
        }
        analysisResumeCoordinator.inspectDiskCheckpoint(for: currentAnalysisResumeFingerprint)
    }

    /// Called instead of destructive cancellation when background execution is
    /// genuinely exhausted while in `.background`. Saves `-5 segment` rollback
    /// state and pauses cleanly so foreground return resumes automatically (`A1`).
    func handleContinuedAnalysisBackgroundPause(
        translationCoordinator: AutoCaptionTranslationCoordinator? = nil
    ) {
        let hasActiveWork = combinedAutoCaptionMenuRunTask != nil
            || autoCaptionMenuRunState.isRunning
            || whisperUserRecognitionTask != nil
            || cutBoundaryDetectionTask != nil
            || waveformSpeechRegionSession.loadTask != nil
            || speakerDiarizationTask != nil
            || (translationCoordinator?.presentation.isRunning == true)
            || subtitleVideoExportTask != nil

        if subtitleVideoExportTask != nil, isSubtitleVideoExportInProgress {
            // Preserve export retry hook for automatic foreground resume.
            let resumeExport = pendingVideoExportResumeAction
            let pausedOperation = subtitleVideoExportOperation.map { "\($0)" } ?? "unknown"
            invalidateSubtitleVideoExportSession()
            subtitleVideoExportTask?.cancel()
            subtitleVideoExportTask = nil
            isSubtitleVideoExportInProgress = false
            if let lease = videoExportContinuedAnalysisLease {
                ContinuedAnalysisTaskCoordinator.shared.finish(.videoExport, success: false, lease: lease)
                videoExportContinuedAnalysisLease = nil
            }
            pendingVideoExportResumeAction = resumeExport
            logAutomation(
                "video_export_paused_for_background_limit",
                fields: [
                    "operation": .string(pausedOperation),
                    "has_resume_action": .bool(resumeExport != nil),
                    "status": .string("paused")
                ]
            )
        }

        guard hasActiveWork else {
            ContinuedAnalysisTaskCoordinator.shared.cancelSessionAfterExpiredBackgroundContinuation()
            return
        }

        let translationCheckpoint = translationCoordinator?.buildResumeCheckpoint()
        let hasAnalysisWork = combinedAutoCaptionMenuRunTask != nil
            || autoCaptionMenuRunState.isRunning
            || whisperUserRecognitionTask != nil
            || cutBoundaryDetectionTask != nil
            || waveformSpeechRegionSession.loadTask != nil
            || speakerDiarizationTask != nil
            || (translationCoordinator?.presentation.isRunning == true)

        if hasAnalysisWork {
            let checkpoint = buildCurrentAnalysisResumeCheckpoint(
                translationCheckpoint: translationCheckpoint
            )
            analysisResumeCoordinator.stageInProcessPause(checkpoint: checkpoint)
            logAutomation(
                "analysis_paused_for_background_resume",
                fields: [
                    "run_mode": .string(checkpoint.runMode.rawValue),
                    "completed_stages": .string(checkpoint.completedStages.map(\.rawValue).joined(separator: ",")),
                    "active_stage": .string(checkpoint.activeStage?.rawValue ?? ""),
                    "subtitle_rollback_sec": .double(checkpoint.subtitleRollbackTime),
                    "cut_rollback_frame": .int(checkpoint.cutAnalysisRollbackAlignedFrame),
                    "preserved_subtitle_count": .int(checkpoint.preservedSubtitles.count),
                    "concurrent_cut_completed": .bool(
                        analysisResumeCoordinator.concurrentCutAnalysisCompletedInRun
                    ),
                    "is_saved_project": .bool(checkpoint.isSavedProject),
                    "status": .string("paused_with_checkpoint")
                ]
            )
        }

        // Pause tasks gently without wiping stable subtitles or completed cuts.
        if combinedAutoCaptionMenuRunTask != nil || autoCaptionMenuRunState.isRunning {
            combinedAutoCaptionMenuRunTask?.cancel()
            combinedAutoCaptionMenuRunTask = nil
            invalidateCombinedAutoCaptionMenuRunGeneration()
            autoCaptionMenuRunState.activeStage = nil
        }
        if whisperUserRecognitionTask != nil {
            pauseWhisperRecognitionForBackgroundResume()
        }
        if cutBoundaryDetectionTask != nil {
            AppForegroundState.shared.pauseAnalysisUntilActive()
            renewVideoCutContinuedAnalysisAfterForegroundReturn()
        }
        if speakerDiarizationTask != nil {
            cancelSpeakerDiarization(reason: "background_pause_checkpoint")
        }
        if waveformSpeechRegionSession.loadTask != nil {
            cancelWaveformLoad(resetState: false)
        }
        if translationCoordinator?.presentation.isRunning == true {
            translationCoordinator?.pauseForBackgroundResume()
        }

        statusMessage = AppUIStrings.analysisPausedForBackgroundLimitMessage
        ContinuedAnalysisTaskCoordinator.shared.cancelSessionAfterExpiredBackgroundContinuation()
    }

    private func pauseWhisperRecognitionForBackgroundResume() {
        cancelSourceSubtitleRecognition()
        let stt2Status: WhisperRecognitionEnsembleLaneStatus =
            whisperRecognitionMenuState.usesSTT2Candidate ? .queued : .off
        let stoppedRequestID = whisperRecognitionRequestID
        invalidateWhisperRecognitionRequest()
        if let stoppedRequestID,
           whisperModelDownloadProgressRequestID == stoppedRequestID {
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
            whisperModelDownloadProgressRequestID = nil
        }
        finishAutoCaptionContinuedAnalysis(success: false)
        // Only remove blank placeholder gaps and unstable recognizing rows;
        // completed stable drafts stay on the timeline for -5 rollback merge.
        let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "background_pause")
        pendingSpeechAutoCaptionReplacement = nil
        whisperUserRecognitionTask?.cancel()
        whisperUserRecognitionTask = nil
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: AppUIStrings.analysisPausedForBackgroundLimitMessage,
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: .off,
                stt2: stt2Status,
                vad: .on
            )
        )
        logAutomation(
            "whisper_menu_recognition_paused_for_background",
            fields: [
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "preserved_subtitle_count": .int(subtitles.filter { !$0.isGap }.count),
                "status": .string("paused")
            ]
        )
    }

    /// Immediately auto-resumes in-process paused analysis and video exports
    /// when the user returns to FINALiER (`A1`).
    func handleForegroundReturnAutoResumeIfNeeded(
        translationCoordinator: AutoCaptionTranslationCoordinator? = nil
    ) {
        if let pendingExport = pendingVideoExportResumeAction,
           !isSubtitleVideoExportInProgress {
            pendingVideoExportResumeAction = nil
            statusMessage = AppUIStrings.videoExportAutoResumedMessage
            EditorStatusEventCenter.post(AppUIStrings.videoExportAutoResumedMessage)
            logAutomation(
                "video_export_auto_resumed",
                fields: ["status": .string("resumed")]
            )
            pendingExport()
        }

        guard let checkpoint = analysisResumeCoordinator.takeInProcessPausedCheckpoint() else {
            return
        }
        resumeFromAnalysisCheckpoint(
            checkpoint,
            source: "foreground_auto_resume",
            translationCoordinator: translationCoordinator
        )
    }

    func resumeFromColdRecoveryBanner(
        _ checkpoint: AnalysisResumeCheckpoint,
        translationCoordinator: AutoCaptionTranslationCoordinator? = nil
    ) {
        _ = analysisResumeCoordinator.takeColdRecoveryCheckpoint()
        resumeFromAnalysisCheckpoint(
            checkpoint,
            source: "cold_relaunch_banner",
            translationCoordinator: translationCoordinator
        )
    }

    func dismissAnalysisResumeBanner() {
        analysisResumeCoordinator.dismissRecoveryBanner(clearingCheckpoint: true)
    }

    private func resumeFromAnalysisCheckpoint(
        _ checkpoint: AnalysisResumeCheckpoint,
        source: String,
        translationCoordinator: AutoCaptionTranslationCoordinator?
    ) {
        guard checkpoint.mediaFingerprint == currentAnalysisResumeFingerprint,
              checkpoint.hasIncompleteWork else {
            clearActiveAnalysisResumeCheckpoint(reason: "stale_or_complete_checkpoint")
            return
        }

        analysisResumeCoordinator.prepareResumeAnchors(from: checkpoint)
        for protectedID in checkpoint.protectedSubtitleIDs {
            if let seg = checkpoint.preservedSubtitles.first(where: { $0.id == protectedID }) {
                whisperProgressiveProtectedRanges[protectedID] = RecognitionTimeRange(
                    start: seg.start,
                    end: seg.end
                )
            }
        }
        // Restore preserved prefix subtitles when resuming from cold relaunch
        // where the in-memory timeline started empty.
        if subtitles.filter({ !$0.isGap }).isEmpty, !checkpoint.preservedSubtitles.isEmpty {
            subtitles = checkpoint.preservedSubtitles
        }
        if waveformSpeechRanges.isEmpty, !checkpoint.completedVADRanges.isEmpty {
            waveformSpeechRanges = checkpoint.completedVADRanges
        }

        // If both Auto Caption and Cut Analysis completed except for the
        // deferred cut-to-subtitle alignment, finalize alignment right away.
        if checkpoint.pendingDeferredCutSubtitleAlignment,
           checkpoint.remainingStages.isEmpty {
            autoCaptionDefersCutAlignmentUntilBothComplete = false
            alignCurrentSubtitlesToExistingCutsAfterEnablingAutoSnap()
            analysisResumeCoordinator.clearDeferredCutSubtitleAlignment()
            clearActiveAnalysisResumeCheckpoint(reason: "deferred_alignment_completed")
            return
        }

        statusMessage = AppUIStrings.analysisAutoResumedFromRollbackMessage
        EditorStatusEventCenter.post(AppUIStrings.analysisAutoResumedFromRollbackMessage)
        logAutomation(
            "analysis_auto_resumed_from_rollback",
            fields: [
                "source": .string(source),
                "run_mode": .string(checkpoint.runMode.rawValue),
                "remaining_stages": .string(
                    checkpoint.remainingStages.map(\.rawValue).joined(separator: ",")
                ),
                "subtitle_rollback_sec": .double(checkpoint.subtitleRollbackTime),
                "cut_rollback_frame": .int(checkpoint.cutAnalysisRollbackAlignedFrame),
                "vad_rollback_sec": .double(checkpoint.vadRollbackTime),
                "speaker_rollback_sec": .double(checkpoint.speakerRollbackTime),
                "status": .string("resumed")
            ]
        )

        let translationRunner: (@MainActor (SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult)?
        if let translationCoordinator {
            let savedTranslation = checkpoint.translationCheckpoint
            translationRunner = { request in
                await translationCoordinator.run(
                    request,
                    resumeCheckpoint: savedTranslation
                )
            }
        } else {
            translationRunner = nil
        }

        let isTabOnlyAutoCaption = checkpoint.runMode == .autoCaptionOnly
        func armOptionalEngineForResume(bindTo generation: UUID?) {
            guard checkpoint.remainingStages.contains(.autoCaption) else { return }
            switch SpeechRecognitionSTT1EngineRoute.route(
                forSTT1: whisperRecognitionMenuState.stt1ModelID
            ) {
            case .cohere(let modelID):
                cohereTranscribeRunGate.arm(
                    pickedModelID: modelID,
                    isTabOnlyStart: isTabOnlyAutoCaption,
                    restart: { [weak self] in
                        self?.startWhisperRecognition()
                    }
                )
                cohereTranscribeRunGate.bindArmedRun(toGeneration: generation)
            case .userKeyCloud(let provider):
                guard checkpoint.cloudConsentConfirmedForMedia,
                      let scope = autoCaptionCloudConsentScope,
                      cartesiaInkRunGate.route(
                          projectID: scope.id,
                          sendConfirmed: true,
                          provider: provider
                      ) == .cloud else { return }
                cartesiaInkRunGate.arm(
                    CartesiaInkArmedRun(
                        provider: provider,
                        isTabOnlyStart: isTabOnlyAutoCaption,
                        restart: { [weak self] in
                            self?.startWhisperRecognition()
                        }
                    )
                )
                cartesiaInkRunGate.bindArmedRun(toGeneration: generation)
            case .settingsDecide, .deepgramRelay:
                break
            }
        }

        switch checkpoint.runMode {
        case .combined:
            startCombinedAutoCaptionMenuRun(
                stagesOverride: checkpoint.plannedStages,
                translationRunner: translationRunner,
                translationProgress: translationCoordinator.map { coord in
                    { coord.presentation.overallProgress }
                },
                translationCancellation: translationCoordinator.map { coord in
                    { coord.cancel(reason: .cancelled) }
                },
                completedStages: Set(checkpoint.completedStages)
            )
            armOptionalEngineForResume(bindTo: combinedAutoCaptionMenuRunGenerationID)
        case .autoCaptionOnly:
            let token = UUID()
            tabOnlySTTEngineRunGenerationID = token
            armOptionalEngineForResume(bindTo: token)
            startWhisperRecognition()
        case .cutAnalysisOnly:
            _ = startVideoClipAnalysisDetection(
                intent: .automaticConcurrent,
                restartActiveScan: true
            )
        case .vadOnly:
            startManualWaveformSpeechRegionDetection(reason: .recognitionPreflight)
        case .speakerOnly:
            _ = startSpeakerDiarization()
        case .translationOnly:
            guard let translationCoordinator,
                  let request = subtitleTranslationRunRequest() else { return }
            let savedTranslation = checkpoint.translationCheckpoint
            Task { @MainActor [weak self] in
                let result = await translationCoordinator.run(
                    request,
                    resumeCheckpoint: savedTranslation
                )
                guard let self else { return }
                _ = self.installSubtitleTranslationRunResult(result)
                if result.succeeded {
                    self.clearActiveAnalysisResumeCheckpoint(reason: "translation_resume_completed")
                }
            }
        }
    }
}
