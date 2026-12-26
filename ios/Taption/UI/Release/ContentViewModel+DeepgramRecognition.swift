@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechPolicy
import TaptionSpeechRuntimeKit
import TaptionSubtitlePolicy

/// Deepgram Auto Caption route through FINALiER's relay.
///
/// The structure mirrors `ContentViewModel+AppleSpeechTranscriberRecognition`
/// so both engines end on the same publication path, the same editable subtitle
/// track and the same combined-run terminal signal. What differs is only the
/// middle: extracted audio goes to the relay instead of a local analyzer, and
/// the send is preceded by the policy's per-send confirmation.
extension ContentViewModel {
    /// `off` when the user picked no second lane. This engine has no STT2
    /// post-pass, so a chosen STT2 is reported `blocked` rather than `off`.
    var deepgramSTT1LaneSTT2Status: WhisperRecognitionEnsembleLaneStatus {
        whisperRecognitionMenuState.stt2ModelID == nil ? .off : .blocked
    }

    func startDeepgramRecognition(
        powerAuthorization: AutoCaptionPowerRunAuthorization? = nil
    ) {
        guard STTEngineRelayConfiguration.isDeepgramAvailable else {
            // No relay in this build. Fail closed here; the router already
            // decided whether the on-device engine should run instead.
            logAutomation(
                "deepgram_recognition_rejected",
                fields: [
                    "reason": .string("relay_not_configured"),
                    "status": .string("rejected")
                ]
            )
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: AppUIStrings.sttEngineUnavailableTitle
            )
            return
        }
        guard canRunWhisperMenuModelOperation else { return }
        let powerAuthorization = powerAuthorization ?? AutoCaptionPowerRunPolicy.authorization(
            route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
            requestedCutPrecisionStep: clipAnalysisPrecisionStep
        )
        guard let recognitionSource = currentWhisperMenuRecognitionSource() else {
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: AppUIStrings.sttEngineMissingVideoMessage
            )
            return
        }

        cancelSourceSubtitleRecognition()
        let combinedMenuOwnsSequence = combinedAutoCaptionMenuOwnsAutoCaptionStage
        let cutAnalysisRequested = editorInterfaceSettings.clipAnalysisEnabled
        let shouldRunConcurrentCutAnalysis = cutAnalysisRequested
        let requestedCutAnalysisRoute = cutAnalysisRequested
            ? "automatic_concurrent"
            : "not_requested"
        let mediaSourceRevision = metadataRequestID
        let sourceRevision = mediaSourceRevision.uuidString
        beginAutoCaptionContinuedAnalysis(
            components: combinedMenuOwnsSequence
                ? [.autoCaption]
                : [.autoCaption, .vad]
        )
        let concurrentCutAnalysisActive = shouldRunConcurrentCutAnalysis
            && startVideoClipAnalysisDetection(
                intent: .automaticConcurrent,
                restartActiveScan: true,
                precisionStepOverride: powerAuthorization.effectiveCutPrecisionStep,
                powerRoute: nil
            )
        let concurrentCutAnalysisTask = concurrentCutAnalysisActive
            ? cutBoundaryDetectionTask
            : nil
        let concurrentCutAnalysisRequestID = concurrentCutAnalysisActive
            ? cutBoundaryDetectionRequestID
            : nil
        autoCaptionRunAlignsCutsAndGaps = autoCaptionAlignsCutsAndGapsOnStart
        autoCaptionDefersCutAlignmentUntilBothComplete = concurrentCutAnalysisActive
        autoCaptionDeferredCutAnalysisRequestID = concurrentCutAnalysisRequestID
        if cutAnalysisRequested && !concurrentCutAnalysisActive {
            autoCaptionRunAlignsCutsAndGaps = false
        }

        let duration = Self.whisperMenuRecognitionDuration(
            videoDuration: videoState.duration,
            proofClipLimit: WhisperRecognitionPerformanceProfile
                .firstProof(for: DeviceResourceManager.currentProfile())
                .firstProofClipLimit
        )
        let startedUptime = ProcessInfo.processInfo.systemUptime
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: AppUIStrings.sttEngineDeepgramStartingMessage,
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: .running,
                stt2: deepgramSTT1LaneSTT2Status,
                vad: .running
            )
        )
        statusMessage = AppUIStrings.sttEngineDeepgramStartingMessage
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        whisperProgressivePlaceholderSegmentIDs.removeAll()
        whisperProgressiveRecognitionDuration = duration
        whisperProgressiveRecognitionStartUptime = startedUptime
        whisperProgressivePlaceholderInstalledUptime = nil
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveLatestVADMetricFields = [:]
        pendingSpeechAutoCaptionReplacement = nil
        installWhisperProgressivePlaceholderTimeline(
            duration: duration,
            reason: "deepgram_recognition_started",
            startedUptime: startedUptime
        )

        logAutomation(
            "deepgram_recognition_started",
            fields: [
                "engine": .string(STTEngineRoute.deepgram.rawValue),
                "media_filename": .string(recognitionSource.displayName),
                "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                "duration_sec": .double(duration),
                "concurrent_cut_analysis_active": .bool(concurrentCutAnalysisActive),
                "cut_analysis_requested_route": .string(requestedCutAnalysisRoute),
                "cut_analysis_source_revision": .string(sourceRevision),
                "preference": .string(editorInterfaceSettings.speechRecognitionEngine.rawValue),
                "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
                "cut_gap_alignment_enabled": .bool(autoCaptionRunAlignsCutsAndGaps),
                "status": .string("started")
            ]
        )

        let requestID = beginWhisperRecognitionRequest()
        whisperUserRecognitionTask = Task(
            priority: .userInitiated
        ) { @MainActor [weak self] in
            await self?.performDeepgramRecognition(
                recognitionSource: recognitionSource,
                duration: duration,
                requestID: requestID,
                concurrentCutAnalysisTask: concurrentCutAnalysisTask,
                concurrentCutAnalysisRequestID: concurrentCutAnalysisRequestID,
                mediaSourceRevision: mediaSourceRevision
            )
        }
    }

    private func performDeepgramRecognition(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        duration: TimeInterval,
        requestID: UUID,
        concurrentCutAnalysisTask: Task<Void, Never>?,
        concurrentCutAnalysisRequestID: UUID?,
        mediaSourceRevision: UUID
    ) async {
        guard isCurrentWhisperRecognitionRequest(requestID) else { return }
        defer { finishWhisperRecognitionRequest(requestID) }
        var temporaryAudioURLs: [URL] = []
        defer {
            for url in temporaryAudioURLs {
                try? FileManager.default.removeItem(at: url)
            }
        }

        do {
            try checkWhisperRecognitionRequest(requestID)
            let vadTask = Task { @MainActor in
                await prepareWhisperRecognitionVADWindowPlan(
                    mediaURL: recognitionSource.mediaURL,
                    duration: duration,
                    requestID: requestID
                )
            }
            defer { vadTask.cancel() }
            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: 0.12,
                detailText: AppUIStrings.sttEnginePreparingAudioMessage,
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .running,
                    stt2: deepgramSTT1LaneSTT2Status,
                    vad: .running
                )
            )
            updateAutoCaptionContinuedAnalysis(.autoCaption, progress: 0.12)

            // Same extractor as every on-device engine: 16 kHz mono PCM, video
            // never leaves the file.
            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent("DeepgramRecognition", isDirectory: true)
            let extractor = WhisperRecognitionMediaAudioExtractor()
            let extractionResult: WhisperRecognitionAudioExtractionResult
            if let sourceAsset = recognitionSource.playerAsset {
                extractionResult = try await extractor.extractAudio(
                    request: WhisperRecognitionAudioAssetExtractionRequest(
                        sourceAsset: sourceAsset,
                        sourceMediaURL: recognitionSource.mediaURL,
                        outputDirectory: scratchURL,
                        maximumDuration: duration,
                        preprocessingMode: .filterOff
                    )
                )
            } else {
                extractionResult = try await extractor.extractAudio(
                    request: WhisperRecognitionAudioExtractionRequest(
                        sourceMediaURL: recognitionSource.mediaURL,
                        outputDirectory: scratchURL,
                        maximumDuration: duration,
                        preprocessingMode: .filterOff
                    )
                )
            }
            temporaryAudioURLs = extractionResult.temporaryAudioURLs
            try checkWhisperRecognitionRequest(requestID)

            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: 0.18,
                detailText: AppUIStrings.sttEnginePreparingUploadMessage
            )
            updateAutoCaptionContinuedAnalysis(.autoCaption, progress: 0.18)

            let waveURL = try DeepgramSTTAudioPreparer.waveFile(
                from: extractionResult.audioURL,
                in: scratchURL
            )
            temporaryAudioURLs.append(waveURL)
            let byteCount = DeepgramSTTAudioPreparer.byteCount(of: waveURL)
            try checkWhisperRecognitionRequest(requestID)

            // Policy: extracted audio leaves the device only after the user's
            // per-send summary confirmation.
            let approved = await requestSTTEngineSendConsent(
                STTEngineConsentRequest(
                    durationSeconds: duration,
                    byteCount: byteCount,
                    audioFileDescription: recognitionSource.displayName
                )
            )
            guard approved else {
                try? FileManager.default.removeItem(at: waveURL)
                updateWhisperRecognitionMenuState(
                    phase: .failed,
                    progressFraction: whisperRecognitionMenuState.progressFraction,
                    detailText: AppUIStrings.sttEngineSendDeclinedMessage,
                    ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                        stt1: .failed,
                        stt2: deepgramSTT1LaneSTT2Status,
                        vad: .off
                    )
                )
                statusMessage = AppUIStrings.sttEngineSendDeclinedMessage
                logAutomation(
                    "deepgram_recognition_send_declined",
                    fields: [
                        "audio_bytes": .int(byteCount),
                        "duration_sec": .double(duration),
                        "status": .string("declined")
                    ]
                )
                // A declined send is a final answer for this run: no automatic
                // fallback runs behind the user's back after they said no.
                finishSTTEngineRunWithoutContinuation(reason: "send_declined")
                return
            }
            try checkWhisperRecognitionRequest(requestID)
            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: 0.2,
                detailText: AppUIStrings.sttEngineDeepgramTranscribingMessage
            )
            updateAutoCaptionContinuedAnalysis(.autoCaption, progress: 0.2)

            let startedAt = ProcessInfo.processInfo.systemUptime
            let client = DeepgramSTTRelayClient()
            let transcription = try await client.transcribe(
                audioFileURL: waveURL,
                request: DeepgramSTTRequest()
            )
            try checkWhisperRecognitionRequest(requestID)
            try? FileManager.default.removeItem(at: waveURL)
            let elapsed = ProcessInfo.processInfo.systemUptime - startedAt

            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: 0.86,
                detailText: AppUIStrings.sttEngineBuildingSubtitlesMessage
            )
            updateAutoCaptionContinuedAnalysis(.autoCaption, progress: 0.86)

            let resolvedLocaleIdentifier = transcription.detectedLanguages.first
                ?? whisperRecognitionResolvedLocaleIdentifier()
            let segments = SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments(
                from: transcription.chunks,
                minimumDuration: max(0.1, 1 / max(1, videoState.normalizedFPS)),
                // A-1: no 30fps substitution — an unknown rate skips quantization.
                framesPerSecond: nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : nil,
                jobID: requestID,
                usesLanguagePackagingPolicy: true,
                usesLearnedDLTiming: false,
                usesWordVADRefinement: true,
                packagesWhenTimingPolicyDisabled: true,
                recordsProbe: false
            )
            let vadPlan = await vadTask.value
            try checkWhisperRecognitionRequest(requestID)
            finishAutoCaptionContinuedAnalysisComponent(
                .vad,
                success: vadPlan.runtimeStatus == "complete"
                    || vadPlan.runtimeStatus == "empty"
            )
            await awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
                task: concurrentCutAnalysisTask,
                cutRequestID: concurrentCutAnalysisRequestID,
                recognitionRequestID: requestID,
                sourceRevision: mediaSourceRevision
            )
            try checkWhisperRecognitionRequest(requestID)
            let packet = Self.deepgramFinalPacket(
                segments: segments,
                duration: duration,
                resolvedLocaleIdentifier: resolvedLocaleIdentifier,
                audioPreprocessingMetrics: extractionResult.preprocessingMetrics,
                timelineFramesPerSecond: nleTimelinePrimaryFPS > 0
                    ? nleTimelinePrimaryFPS
                    : nil,
                vadSpeechRanges: vadPlan.speechRanges,
                vadAnalysisStatus: vadPlan.runtimeStatus,
                vadProvenance: vadPlan.provenance,
                transcription: transcription,
                requestQuery: DeepgramSTTRequest()
            )
            await applyWhisperProgressiveSnapshotPreparingOffMain(
                packet,
                sourceLabel: STTEngineRoute.deepgram.displayName,
                bypassPlaybackCoalescing: true,
                recognitionRequestID: requestID
            )
            try checkWhisperRecognitionRequest(requestID)
            _ = consumeAutoCaptionCutBoundaryMagnetArm()
            signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: requestID)
            await Task.yield()
            updateWhisperRecognitionMenuState(
                phase: .installed,
                progressFraction: 1,
                detailText: AppUIStrings.sttEngineCompleteMessage,
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .complete,
                    stt2: deepgramSTT1LaneSTT2Status,
                    vad: Self.whisperRecognitionVADLaneStatus(vadPlan.runtimeStatus)
                )
            )
            statusMessage = AppUIStrings.autoCaptionComplete(rowCount: packet.snapshot.rows.count)
            refreshSubtitleLintForCurrentDocument(includeSemanticReview: true)
            logAutomation(
                "deepgram_recognition_completed",
                fields: [
                    "engine": .string(STTEngineRoute.deepgram.rawValue),
                    "preference": .string(editorInterfaceSettings.speechRecognitionEngine.rawValue),
                    "provider_request_id": .string(transcription.requestID ?? ""),
                    "recognition_elapsed_sec": .double(elapsed),
                    "audio_bytes": .int(byteCount),
                    "analyzed_duration_sec": .double(duration),
                    "provider_media_duration_sec": .double(transcription.mediaDuration),
                    "provider_word_count": .int(transcription.wordCount),
                    "detected_languages": .string(transcription.detectedLanguages.joined(separator: ",")),
                    "subtitle_count": .int(packet.snapshot.rows.count),
                    "stt2_lane_status": .string(deepgramSTT1LaneSTT2Status.rawValue),
                    "combined_run_speaker_started": .bool(false),
                    "status": .string("ok")
                ]
            )
            finishAutoCaptionContinuedAnalysisComponent(.autoCaption, success: true)
            autoCaptionContinuedAnalysisLease = nil
            promoteAutoCaptionResultToSourceSubtitleDomainIfPossible(
                reason: "deepgram_auto_caption_completed"
            )
            sttEngineRunPlan = nil
            sttEngineFallbackStarted = false
        } catch is CancellationError {
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            finishAutoCaptionContinuedAnalysis(success: false)
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(
                reason: "deepgram_cancelled"
            )
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: AppUIStrings.autoCaptionStoppedMessage,
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .off,
                    stt2: .off,
                    vad: .failed
                )
            )
            logAutomation(
                "deepgram_recognition_cancelled",
                fields: [
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "status": .string("cancelled")
                ]
            )
        } catch {
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            finishAutoCaptionContinuedAnalysis(success: false)
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(
                reason: "deepgram_failed"
            )
            // `.failed` (not `.cancelled`) is what lets the router announce the
            // automatic fallback and continue on the on-device engine.
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: Self.deepgramFailureDetail(error),
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .failed,
                    stt2: .off,
                    vad: .failed
                )
            )
            statusMessage = Self.deepgramFailureDetail(error)
            logAutomation(
                "deepgram_recognition_failed",
                fields: [
                    "engine": .string(STTEngineRoute.deepgram.rawValue),
                    "error": .string(String(describing: error)),
                    "error_category": .string(Self.deepgramErrorCategory(error)),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "status": .string("failed")
                ]
            )
        }
    }

    // MARK: Failure copy

    nonisolated static func deepgramFailureDetail(_ error: Error) -> String {
        guard let error = error as? DeepgramSTTError else {
            return AppUIStrings.sttEngineDeepgramFailedMessage
        }
        switch error {
        case .budgetPaused:
            return AppUIStrings.sttEngineDeepgramBudgetPausedMessage
        case .rateLimited:
            return AppUIStrings.sttEngineDeepgramRateLimitedMessage
        case .notAuthorized:
            return AppUIStrings.sttEngineDeepgramNotAuthorizedMessage
        case .relayNotConfigured:
            return AppUIStrings.sttEngineUnavailableTitle
        default:
            return AppUIStrings.sttEngineDeepgramFailedMessage
        }
    }

    nonisolated static func deepgramErrorCategory(_ error: Error) -> String {
        guard let error = error as? DeepgramSTTError else { return "unexpected" }
        switch error {
        case .relayNotConfigured: return "relay_not_configured"
        case .audioPreparationFailed: return "audio_preparation"
        case .notAuthorized: return "not_authorized"
        case .budgetPaused: return "budget_paused"
        case .rateLimited: return "rate_limited"
        case .recordingTooLong: return "recording_too_long"
        case .service: return "service"
        case .transport: return "transport"
        case .invalidResponse: return "invalid_response"
        case .emptyTranscript: return "empty_transcript"
        }
    }

    /// One whole-file window, like the Apple path: Deepgram does its own long
    /// segmentation inside the single upload.
    nonisolated static func deepgramFinalPacket(
        segments: [SubtitleSegment],
        duration: TimeInterval,
        resolvedLocaleIdentifier: String,
        audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?,
        timelineFramesPerSecond: Double? = nil,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unknown",
        vadProvenance: SpeechAnalysisProvenance? = nil,
        transcription: DeepgramSTTTranscription,
        requestQuery: DeepgramSTTRequest
    ) -> WhisperRecognitionProgressiveSnapshotPacket {
        let jobID = UUID()
        let windowID = UUID()
        let clampedDuration = max(1, max(duration, segments.map(\.end).max() ?? 0))
        let rows = segments.map { segment in
            WhisperRecognitionDraftRow(
                id: segment.id,
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speakerID: segment.speaker,
                confidence: nil,
                state: .stableDraft,
                sourceWindowID: windowID
            )
        }
        let engineProvenance = SpeechAnalysisProvenance(
            purpose: "speech_recognition",
            strategyID: "deepgram_relay_prerecorded",
            strategyVersion: requestQuery.model,
            generatedByCommitSHA: BuildInfo.commitSHA,
            sourceFPS: timelineFramesPerSecond,
            components: [],
            parameters: [
                SpeechAnalysisParameter(key: "engine", value: STTEngineRoute.deepgram.rawValue),
                SpeechAnalysisParameter(key: "model", value: requestQuery.model),
                SpeechAnalysisParameter(key: "language_mode", value: requestQuery.languageMode),
                SpeechAnalysisParameter(
                    key: "language_hints",
                    value: requestQuery.languageHints.joined(separator: ",")
                ),
                SpeechAnalysisParameter(
                    key: "detected_languages",
                    value: transcription.detectedLanguages.joined(separator: ",")
                ),
                SpeechAnalysisParameter(
                    key: "provider_media_duration_sec",
                    value: String(format: "%.3f", transcription.mediaDuration)
                ),
                SpeechAnalysisParameter(
                    key: "word_count",
                    value: String(transcription.wordCount)
                )
            ]
        )
        return WhisperRecognitionProgressiveSnapshotPacket(
            jobID: jobID,
            windowID: windowID,
            windowRange: RecognitionTimeRange(start: 0, end: clampedDuration),
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: SubtitleDocumentDeduplicationPolicy.deduplicated(rows).rows,
                dirtyRanges: [
                    WhisperRecognitionDirtyRange(start: 0, end: clampedDuration)
                ],
                generatedThrough: clampedDuration
            ),
            progress: WhisperRecognitionProgressState(
                stage: .completed,
                fraction: 1,
                isComplete: true
            ),
            sequence: 1,
            isFinal: true,
            windowStrategyID: .wholeFile,
            vadWindowPolicy: .productionDefault,
            plannedWindowCount: 1,
            effectiveWindowDuration: clampedDuration,
            resolvedLocaleIdentifier: resolvedLocaleIdentifier,
            dlTimingProfile: SubtitleDLTimingProfile.forLanguageTag(resolvedLocaleIdentifier),
            vadSpeechRanges: vadSpeechRanges,
            vadAnalysisStatus: vadAnalysisStatus,
            speechAnalysisProvenances: [
                engineProvenance,
                vadProvenance
            ].compactMap { $0 },
            audioPreprocessingMetrics: audioPreprocessingMetrics
        )
    }
}
