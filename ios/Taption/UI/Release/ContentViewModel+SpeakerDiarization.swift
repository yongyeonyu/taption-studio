@preconcurrency import AVFoundation
import Foundation

extension ContentViewModel {
    /// The owner's Settings gate. Every diarization entry point funnels through
    /// `startSpeakerDiarization()`, so checking it first is what makes the off
    /// state cost exactly zero: no audio decode, no detached task, no
    /// continued-analysis registration and no speaker attribute on any subtitle.
    var isSpeakerRecognitionEnabled: Bool {
        editorInterfaceSettings.speakerRecognitionEnabled
    }

    /// 화자학습. Off means the store is never read and never written, so the run
    /// produces exactly the same assignments it did before the feature existed.
    var isSpeakerLearningEnabled: Bool {
        editorInterfaceSettings.resolvedSpeakerLearningEnabled
    }

    /// Owner-facing forget button for remembered voices.
    @discardableResult
    func resetLearnedSpeakerVoiceProfiles() -> Bool {
        do {
            try SpeakerVoiceProfileStore.shared.reset()
            statusMessage = AppUIStrings.speakerLearningResetMessage
            logAutomation(
                "speaker_learning_reset",
                fields: ["status": .string("ok")]
            )
            return true
        } catch {
            statusMessage = AppUIStrings.speakerLearningResetFailedMessage(
                error.localizedDescription
            )
            logAutomation(
                "speaker_learning_reset",
                fields: [
                    "error": .string(String(reflecting: error)),
                    "status": .string("failed")
                ]
            )
            return false
        }
    }

    @discardableResult
    func startSpeakerDiarization() -> Bool {
        guard speakerDiarizationTask == nil else { return true }
        guard isSpeakerRecognitionEnabled else {
            statusMessage = AppUIStrings.speakerRecognitionDisabledMessage
            logAutomation(
                "speaker_diarization_skipped",
                fields: [
                    "status": .string("disabled_in_settings"),
                    "setting": .string("speaker_recognition_enabled"),
                    "engine_started": .bool(false)
                ]
            )
            return false
        }
        let sourceSubtitles = speakerDiarizationSourceSubtitles()
        guard !sourceSubtitles.isEmpty else {
            statusMessage = AppUIStrings.speakerRecognitionNeedsSubtitlesMessage
            logAutomation(
                "speaker_diarization_skipped",
                fields: ["status": .string("missing_subtitles")]
            )
            return false
        }
        guard let resolvedAsset = resolvedSpeakerDiarizationAsset() else {
            statusMessage = AppUIStrings.speakerRecognitionNeedsAudioMessage
            logAutomation(
                "speaker_diarization_skipped",
                fields: ["status": .string("missing_audio_asset")]
            )
            return false
        }

        let requestID = UUID()
        let mediaRequestID = photoLibraryVideoLoadRequestID
        let totalFrames = videoState.totalFrames
        let duration = videoState.durationFrameTime
        let sourceName = resolvedAsset.sourceName
        // Read the remembered voices once, on the gate, so the off state performs
        // no profile I/O at all.
        let learningEnabled = isSpeakerLearningEnabled
        let learnedProfiles = learningEnabled
            ? SpeakerVoiceProfileStore.shared.loadLibrary()
            : .empty
        speakerDiarizationRequestID = requestID
        speakerDiarizationProgress = 0
        statusMessage = AppUIStrings.speakerRecognitionStartedMessage
        ContinuedAnalysisTaskCoordinator.shared.begin(components: [.speakerDiarization])
        logAutomation(
            "speaker_diarization_started",
            fields: [
                "request_id": .string(requestID.uuidString),
                "source_name": .string(sourceName),
                "subtitle_count": .int(sourceSubtitles.count),
                "duration_sec": .double(duration),
                "engine": .string("on_device_acoustic_window_cluster_v2"),
                "analysis_window_sec": .double(OnDeviceSpeakerDiarizer.analysisWindowSeconds),
                "analysis_hop_sec": .double(OnDeviceSpeakerDiarizer.analysisWindowHopSeconds),
                "assignment": .string("maximum_accumulated_overlap"),
                "existing_speaker_anchor": .bool(
                    sourceSubtitles.contains {
                        SpeakerPresentation.normalizedID($0.speaker) != nil
                    }
                ),
                "external_model": .bool(false),
                "cloud_upload": .bool(false),
                "maximum_speakers": .int(OnDeviceSpeakerDiarizer.maximumSpeakerCount),
                "speaker_learning_enabled": .bool(learningEnabled),
                "learned_profile_count": .int(learnedProfiles.profiles.count),
                "status": .string("running")
            ]
        )

        let request = SpeakerDiarizationAssetRequest(
            asset: resolvedAsset.asset,
            duration: duration,
            subtitles: sourceSubtitles,
            learnedProfiles: learnedProfiles
        )
        let owner = WeakSpeakerDiarizationOwner(self)
        speakerDiarizationTask = Task.detached(priority: .userInitiated) {
            do {
                let audio = try await SpeakerDiarizationAudioExtractor.load(
                    from: request.asset,
                    durationHint: request.duration,
                    onProgress: { fraction in
                        Task { @MainActor in
                            guard let model = owner.value,
                                  model.speakerDiarizationRequestID == requestID else { return }
                            let progress = min(0.35, max(0, fraction) * 0.35)
                            model.speakerDiarizationProgress = progress
                            ContinuedAnalysisTaskCoordinator.shared.update(
                                .speakerDiarization,
                                progress: progress
                            )
                        }
                    }
                )
                let result = try await OnDeviceSpeakerDiarizer.analyze(
                    audio: audio,
                    subtitles: request.subtitles,
                    learnedProfiles: request.learnedProfiles,
                    onProgress: { fraction in
                        Task { @MainActor in
                            guard let model = owner.value,
                                  model.speakerDiarizationRequestID == requestID else { return }
                            let progress = 0.35 + min(1, max(0, fraction)) * 0.65
                            model.speakerDiarizationProgress = progress
                            ContinuedAnalysisTaskCoordinator.shared.update(
                                .speakerDiarization,
                                progress: progress
                            )
                        }
                    }
                )
                await MainActor.run {
                    guard let model = owner.value,
                          model.speakerDiarizationRequestID == requestID,
                          model.photoLibraryVideoLoadRequestID == mediaRequestID,
                          model.videoState.totalFrames == totalFrames,
                          model.speakerDiarizationSourceSubtitles() == request.subtitles else {
                        owner.value?.finishStaleSpeakerDiarization(requestID: requestID)
                        return
                    }
                    model.applySpeakerDiarizationResult(
                        result,
                        sourceName: sourceName,
                        requestID: requestID
                    )
                }
            } catch {
                await MainActor.run {
                    guard let model = owner.value,
                          model.speakerDiarizationRequestID == requestID else { return }
                    model.speakerDiarizationTask = nil
                    model.speakerDiarizationRequestID = nil
                    model.speakerDiarizationProgress = nil
                    if Task.isCancelled || error as? SpeakerDiarizationError == .cancelled {
                        model.statusMessage = AppUIStrings.speakerRecognitionCancelledMessage
                        model.logAutomation(
                            "speaker_diarization_cancelled",
                            fields: [
                                "request_id": .string(requestID.uuidString),
                                "status": .string("cancelled")
                            ]
                        )
                    } else {
                        model.statusMessage = AppUIStrings.speakerRecognitionFailedMessage(
                            error.localizedDescription
                        )
                        model.logAutomation(
                            "speaker_diarization_failed",
                            fields: [
                                "request_id": .string(requestID.uuidString),
                                "error": .string(String(reflecting: error)),
                                "status": .string("failed")
                            ]
                        )
                    }
                    ContinuedAnalysisTaskCoordinator.shared.finish(
                        .speakerDiarization,
                        success: false
                    )
                }
            }
        }
        return true
    }

    func cancelSpeakerDiarization(reason: String) {
        guard speakerDiarizationTask != nil || speakerDiarizationRequestID != nil else { return }
        let requestID = speakerDiarizationRequestID
        speakerDiarizationTask?.cancel()
        speakerDiarizationTask = nil
        speakerDiarizationRequestID = nil
        speakerDiarizationProgress = nil
        statusMessage = AppUIStrings.speakerRecognitionCancelledMessage
        logAutomation(
            "speaker_diarization_cancelled",
            fields: [
                "request_id": .string(requestID?.uuidString ?? ""),
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
        ContinuedAnalysisTaskCoordinator.shared.finish(.speakerDiarization, success: false)
    }

    private func resolvedSpeakerDiarizationAsset() -> (asset: AVAsset, sourceName: String)? {
        if let runtimeOverrides = loadedMediaRuntimeOverrides,
           runtimeOverrides.prefersPlayerAssetWaveformReload,
           let asset = player?.currentItem?.asset,
           let sourceID = runtimeOverrides.waveformSourceID {
            return (asset, sourceID)
        }
        if let selectedVideoURL {
            return (
                AVURLAsset(url: selectedVideoURL),
                AutomationLogger.pathTail(selectedVideoURL)
            )
        }
        if let asset = player?.currentItem?.asset {
            return (
                asset,
                selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            )
        }
        return nil
    }

    private func speakerDiarizationSourceSubtitles() -> [SubtitleSegment] {
        subtitles.filter {
            !$0.isGap
                && $0.end > $0.start
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Merges this run's voices into the remembered library. Failure is reported
    /// but never fails the analysis: a memory that cannot be written is a lost
    /// convenience, not a lost result.
    private func persistLearnedSpeakerVoiceProfiles(
        from result: SpeakerDiarizationAnalysisResult
    ) {
        guard isSpeakerLearningEnabled,
              !result.learnedObservations.isEmpty else { return }
        let store = SpeakerVoiceProfileStore.shared
        let merged = store.loadLibrary().merging(result.learnedObservations)
        do {
            try store.saveLibrary(merged)
            logAutomation(
                "speaker_learning_updated",
                fields: [
                    "observed_speaker_count": .int(result.learnedObservations.count),
                    "stored_profile_count": .int(merged.profiles.count),
                    "reidentified_speaker_count": .int(result.reidentifiedSpeakerCount),
                    "on_device_only": .bool(true),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "speaker_learning_updated",
                fields: [
                    "error": .string(String(reflecting: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func applySpeakerDiarizationResult(
        _ result: SpeakerDiarizationAnalysisResult,
        sourceName: String,
        requestID: UUID
    ) {
        let before = subtitles
        let assembly = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: result.assignments,
            to: before
        )
        // The analysis ran either way, so the voices it heard are worth
        // remembering even when the subtitles happen to be unchanged.
        persistLearnedSpeakerVoiceProfiles(from: result)
        guard assembly.subtitles != before else {
            speakerDiarizationTask = nil
            speakerDiarizationRequestID = nil
            speakerDiarizationProgress = nil
            statusMessage = AppUIStrings.speakerRecognitionCompletedMessage(
                speakerCount: result.speakerCount,
                twoLineCount: assembly.twoLineDialogueCount
            )
            ContinuedAnalysisTaskCoordinator.shared.finish(.speakerDiarization, success: true)
            return
        }

        let removedByKept = Dictionary(grouping: assembly.removedSegmentToKeptSegment) {
            $0.value
        }
        for (keptID, entries) in removedByKept {
            syncVoiceScriptRecordingState(
                replacing: keptID,
                removing: entries.map { $0.key }
            )
        }
        if let selectedSubtitleID,
           let keptID = assembly.removedSegmentToKeptSegment[selectedSubtitleID] {
            self.selectedSubtitleID = keptID
        }
        subtitles = preservingSubtitlePersistentIndices(
            assembly.subtitles,
            basedOn: before
        )
        registerSubtitleEdit(before: before)
        speakerDiarizationTask = nil
        speakerDiarizationRequestID = nil
        speakerDiarizationProgress = nil
        statusMessage = AppUIStrings.speakerRecognitionCompletedMessage(
            speakerCount: result.speakerCount,
            twoLineCount: assembly.twoLineDialogueCount
        )
        logAutomation(
            "speaker_diarization_completed",
            fields: [
                "request_id": .string(requestID.uuidString),
                "source_name": .string(sourceName),
                "speaker_count": .int(result.speakerCount),
                "cluster_score": .double(result.clusterScore),
                "analyzed_subtitle_count": .int(result.analyzedSegmentCount),
                "two_line_dialogue_count": .int(assembly.twoLineDialogueCount),
                "subtitle_count_before": .int(before.count),
                "subtitle_count_after": .int(subtitles.count),
                "single_undo_commit": .bool(true),
                "status": .string("ok")
            ]
        )
        ContinuedAnalysisTaskCoordinator.shared.finish(.speakerDiarization, success: true)
    }

    private func finishStaleSpeakerDiarization(requestID: UUID) {
        guard speakerDiarizationRequestID == requestID else { return }
        speakerDiarizationTask = nil
        speakerDiarizationRequestID = nil
        speakerDiarizationProgress = nil
        logAutomation(
            "speaker_diarization_stale",
            fields: [
                "request_id": .string(requestID.uuidString),
                "status": .string("discarded")
            ]
        )
        ContinuedAnalysisTaskCoordinator.shared.finish(.speakerDiarization, success: false)
    }
}

private nonisolated struct SpeakerDiarizationAssetRequest: @unchecked Sendable {
    let asset: AVAsset
    let duration: TimeInterval
    let subtitles: [SubtitleSegment]
    let learnedProfiles: SpeakerVoiceProfileLibrary
}

private nonisolated final class WeakSpeakerDiarizationOwner: @unchecked Sendable {
    weak var value: ContentViewModel?

    init(_ value: ContentViewModel) {
        self.value = value
    }
}
