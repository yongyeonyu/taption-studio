import Foundation

extension ContentViewModel {

        /// A queue retry may skip VAD only after its native checkpoint and
        /// source fingerprint were validated. Media attach intentionally hides
        /// stale VAD state, so republish the authenticated sidecar ranges after
        /// attach completes and before the resumed cut stage is planned.
        func restoreQueueCheckpointedSpeechRanges(_ ranges: [WaveformSpeechRange]) {
            guard let vadProvenance = transcriptStore.snapshot.provenances.first(where: {
                $0.purpose == "vad_silence_boundaries"
            }),
                  let savedFPS = vadProvenance.sourceFPS else { return }
            guard isVideoLoaded,
                  case .idle = waveformSpeechRegionLoadState,
                  videoState.totalFrames > 1,
                  videoState.normalizedFPS.isFinite,
                  videoState.normalizedFPS > 0,
                  abs(savedFPS - videoState.normalizedFPS) < 0.000_001,
                  !ranges.isEmpty else { return }
            let duration = Double(videoState.totalFrames) / videoState.normalizedFPS
            guard ranges.allSatisfy({
                $0.start.isFinite && $0.end.isFinite && $0.start >= 0
                    && $0.end > $0.start && $0.end <= duration + 1 / videoState.normalizedFPS
            }) else { return }
            waveformSpeechRanges = ranges
            let noiseSuppressionEnabled = vadProvenance.parameters.contains {
                $0.key == "apm_noise_suppression" && $0.value == "on"
            }
            waveformSpeechRegionLoadState = .loaded(
                requestID: UUID(), rangeCount: ranges.count,
                detectorLabel: AudioSpeechRegionExtractor.detectorLabel(
                    noiseSuppressionEnabled: noiseSuppressionEnabled
                )
            )
            logAutomation("caption_queue_vad_checkpoint_restored", fields: [
                "speech_range_count": .int(ranges.count),
                "total_frames": .int(videoState.totalFrames),
                "fps": .double(videoState.normalizedFPS)
            ])
        }

        /// Speech-analysis evidence is project-owned. A new media or project
        /// session must never inherit transcript/provenance state or the cache
        /// identity from the previously open project.
        func beginSpeechAnalysisProjectTransition(
            reason: String,
            clearsProgressiveDocumentState: Bool = true
        ) {
            // Project/media transitions invalidate audio enhancement work before
            // any previous task can publish a derivative into the new session.
            stopAudioEnhancement()
            // Invalidate the merged-run generation before replacing any
            // project-owned speech state. Existing stage callbacks may ignore
            // cancellation, but they must never advance a new project run.
            stopCombinedAutoCaptionMenuRun(reason: "speech_project_transition")
            if voiceInputSpeechSessionState != nil {
                let statusBeforeCancellation = statusMessage
                cancelVoiceInputSpeechSession()
                statusMessage = statusBeforeCancellation
            }
            // Every accepted document replacement invalidates any browser load
            // generation still running for the previous selection. The loader
            // may ignore task cancellation, so its request identity is cleared
            // before any new project-owned state is published.
            projectOpenLoadSession.cancel()
            let hadSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
                || waveformSpeechRegionSession.deferredStartTask != nil
                || waveformSpeechRegionCombinedLoadTask != nil
                || waveformSpeechRegionSession.continuedAnalysisLease != nil
            waveformSpeechRegionCombinedLoadTask?.cancel()
            waveformSpeechRegionCombinedLoadTask = nil
            waveformSpeechRegionSession.cancel(resetRequestID: true)
            resetWaveformSpeechRegionDisplayProgress()
            if hadSpeechRegionWork {
                finishWaveformVADContinuedAnalysis(success: false)
            }
            cancelWhisperRecognitionForProjectTransition(
                reason: reason,
                clearsProgressiveDocumentState: clearsProgressiveDocumentState
            )
            clearSpeechAnalysisProjectState()
        }

        func clearSpeechAnalysisProjectState() {
            transcriptStore.beginProjectGeneration()
            waveformVADProjectAssetResolvedCacheKey = nil
        }

        func applyWaveformSpeechRegionLoadResult(_ result: WaveformSpeechRegionLoadResult, filename: String) {
            // Same 660 attribution reason as the waveform apply: this path
            // writes a ROOT `@Published` (`waveformSpeechRanges`), so when it
            // lands inside a gesture it invalidates the editor root, not a
            // leaf. It must never come back as `unattributed` again.
            MainActorStallProbe.shared.beginScope("waveform_speech_region_apply")
            defer {
                MainActorStallProbe.shared.endScope("waveform_speech_region_apply")
            }
            guard waveformSpeechRegionSession.finishRequest(result.requestID) else {
                return
            }
            if result.isCancelled {
                waveformSpeechRegionLoadState = .cancelled(requestID: result.requestID)
                resetWaveformSpeechRegionDisplayProgress()
                logAutomation(
                    "waveform_speech_region_load_cancelled",
                    fields: [
                        "request_id": .string(result.requestID.uuidString),
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "status": .string("cancelled")
                    ]
                )
                finishWaveformVADContinuedAnalysis(success: false)
                return
            }
            if let failureCategory = result.extraction.failureDescription {
                waveformSpeechRanges = []
                waveformSpeechRegionLoadState = .idle
                waveformVADProjectAssetResolvedCacheKey = nil
                transcriptStore.removeProvenances(
                    forPurposes: ["vad_silence_boundaries"],
                    clearingAnalysis: true
                )
                resetWaveformSpeechRegionDisplayProgress()
                logAutomation(
                    "waveform_speech_region_load_failed",
                    fields: [
                        "request_id": .string(result.requestID.uuidString),
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "detector_source": .string(result.extraction.detectorSource),
                        "failure_category": .string(failureCategory),
                        "status": .string("failed")
                    ]
                )
                finishWaveformVADContinuedAnalysis(success: false)
                reportVADFailed()
                return
            }

            let rawRanges = result.extraction.speechRanges
            transcriptStore.registerProvenances(
                [result.extraction.provenance],
                clearingAnalysis: true
            )
            let snappedRanges = snapAndMergeSpeechRanges(from: rawRanges, fps: videoState.normalizedFPS)
            if let vadResumeAnchor = analysisResumeCoordinator.consumeVADResumeStartTime(),
               vadResumeAnchor > 0,
               !waveformSpeechRanges.isEmpty {
                waveformSpeechRanges = AnalysisSegmentRollbackPolicy.mergeVADRanges(
                    existing: waveformSpeechRanges,
                    freshTail: snappedRanges,
                    anchorTime: vadResumeAnchor
                )
            } else {
                waveformSpeechRanges = snappedRanges
            }
            waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
                ? .empty(requestID: result.requestID, detectorLabel: result.extraction.detectorLabel)
                : .loaded(
                    requestID: result.requestID,
                    rangeCount: waveformSpeechRanges.count,
                    detectorLabel: result.extraction.detectorLabel
                )
            // The VAD result is now authoritative. Refresh automatic avatar
            // metadata once at analysis completion so preview, reopen and
            // export all use the same source-frame speech/silence decisions.
            analyzeCurrentSpeakerAvatarPerformancesIfNeeded(
                refreshesVoiceEnvelope: true
            )
            finishWaveformSpeechRegionDisplayProgress()
            WaveformTimelineCoverageDiagnostics.record(
                reason: "vad_loaded",
                peaks: waveformPeaks,
                cache: waveformCache,
                totalFrames: videoState.totalFrames,
                fps: videoState.normalizedFPS,
                speechRanges: waveformSpeechRanges
            )
            var fields: [String: AutomationLogValue] = [
                    "request_id": .string(result.requestID.uuidString),
                    "filename": .string(filename),
                    "range_count": .int(waveformSpeechRanges.count),
                    "duration": .double(result.extraction.duration),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "detector_label": .string(result.extraction.detectorLabel),
                    "detector_source": .string(result.extraction.detectorSource),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                    "status": .string(waveformSpeechRanges.isEmpty ? "empty" : "ok")
                ]
            fields.merge(
                result.extraction.provenance.automationFields(prefix: "vad"),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation("waveform_speech_region_loaded", fields: fields)
            reportVADCompleted(speechRangeCount: waveformSpeechRanges.count)
            if !autoCaptionMenuRunState.isRunning {
                clearActiveAnalysisResumeCheckpoint(reason: "vad_completed")
            }
            finishWaveformVADContinuedAnalysis(success: true)
        }

        func applyCombinedWaveformSpeechRegionLoadResult(
            _ result: WaveformSpeechRegionCombinedLoadResult,
            filename: String
        ) {
            let currentWaveform = waveformRequestID == result.waveform.requestID
            let currentSpeechRegion = waveformSpeechRegionSession.matches(result.speechRegion.requestID)
            guard currentWaveform || currentSpeechRegion else {
                return
            }
            waveformSpeechRegionCombinedLoadTask = nil
            if currentWaveform {
                applyWaveformLoadResult(result.waveform, filename: filename)
            }
            if currentSpeechRegion {
                applyWaveformSpeechRegionLoadResult(result.speechRegion, filename: filename)
            }
            logAutomation(
                "nle_multisource_waveform_vad_combined_load_completed",
                fields: [
                    "filename": .string(filename),
                    "source": .string("nle_multisource_composition"),
                    "load_mode": .string("combined_waveform_speech_region"),
                    "waveform_request_id": .string(result.waveform.requestID.uuidString),
                    "speech_region_request_id": .string(result.speechRegion.requestID.uuidString),
                    "waveform_elapsed_ms": .int(result.waveform.elapsedMilliseconds),
                    "speech_region_elapsed_ms": .int(result.speechRegion.elapsedMilliseconds),
                    "peak_count": .int(result.waveform.waveform.waveform.count),
                    "range_count": .int(result.speechRegion.extraction.speechRanges.count),
                    "detector_source": .string(result.speechRegion.extraction.detectorSource),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "waveform_cache_hit": .bool(result.waveform.cacheHit),
                    "waveform_cache_source": .string(result.waveform.cacheSource),
                    "speech_region_cache_hit": .bool(result.speechRegion.cacheHit),
                    "speech_region_cache_source": .string(result.speechRegion.cacheSource),
                    "used_combined_reader": .bool(result.usedCombinedReader),
                    "cancelled_waveform": .bool(result.waveform.isCancelled),
                    "cancelled_speech_region": .bool(result.speechRegion.isCancelled),
                    "failure_category": .string(
                        result.speechRegion.extraction.failureDescription ?? ""
                    ),
                    "status": .string(
                        result.waveform.isCancelled || result.speechRegion.isCancelled
                            ? "cancelled"
                            : (result.speechRegion.extraction.failureDescription == nil
                                ? "ok"
                                : "failed")
                    )
                ]
            )
        }
}
