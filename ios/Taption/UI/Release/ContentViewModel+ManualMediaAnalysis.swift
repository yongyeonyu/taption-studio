import Foundation
import AVFoundation

extension ContentViewModel {
        func handleContinuedAnalysisExpiration() {
            if whisperUserRecognitionTask != nil {
                stopWhisperRecognition()
            }
            cancelBackgroundCutBoundaryDetection(reason: "continued_processing_expired")
            cancelSpeakerDiarization(reason: "continued_processing_expired")
            cancelWaveformLoad(resetState: false)
            logAutomation(
                "continued_analysis_runtime_cancelled_after_expiration",
                fields: ["status": .string("cancelled")]
            )
        }

        func reloadWaveformSpeechRegionsForCurrentMedia() {
            reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        }

        func reloadWaveformSpeechRegionsForCurrentMedia(reason: WaveformSpeechRegionReloadReason) {
            waveformSpeechRanges = []
            waveformSpeechRegionSession.cancel(resetRequestID: true)
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()
            logAutomation(
                "waveform_speech_region_manual_required",
                fields: [
                    "reason": .string("\(reason)"),
                    "status": .string("idle_until_explicit_vad")
                ]
            )
        }

        func startManualWaveformSpeechRegionDetection(reason: WaveformSpeechRegionReloadReason = .settingsChange) {
            waveformSpeechRanges = []
            guard editorInterfaceSettings.waveformVADEnabled else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                waveformSpeechRegionLoadState = .idle
                resetWaveformSpeechRegionDisplayProgress()
                return
            }

            ContinuedAnalysisTaskCoordinator.shared.begin(
                components: [.vad, .videoCutAnalysis]
            )

            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
                startManualVADCutBoundaryDetectionIfPossible(
                    asset: asset,
                    sourceName: sourceID,
                    requestID: requestID,
                    reason: reason
                )
                scheduleWaveformSpeechRegionLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: runtimeOverrides.waveformCacheKey,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            if let selectedVideoURL {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
                startManualVADCutBoundaryDetectionIfPossible(
                    asset: AVURLAsset(url: selectedVideoURL),
                    sourceName: AutomationLogger.pathTail(selectedVideoURL),
                    requestID: requestID,
                    reason: reason
                )
                scheduleWaveformSpeechRegionLoad(
                    from: selectedVideoURL,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            guard let asset = player?.currentItem?.asset else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
                ContinuedAnalysisTaskCoordinator.shared.finish(.videoCutAnalysis, success: false)
                return
            }

            let requestID = waveformSpeechRegionSession.beginRequest()
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            let sourceID = selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            startManualVADCutBoundaryDetectionIfPossible(
                asset: asset,
                sourceName: sourceID,
                requestID: requestID,
                reason: reason
            )
            scheduleWaveformSpeechRegionLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: selectedPhotoLibraryVideoIdentifier,
                requestID: requestID,
                reason: reason
            )
        }

        func startManualVADCutBoundaryDetectionIfPossible(
            asset: AVAsset?,
            sourceName: String,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason
        ) {
            cancelBackgroundCutBoundaryDetection(reason: "manual_vad_scan_started")
            let detectionSource = "manual_vad_provisional_detection"
            let totalFrames = max(0, videoState.totalFrames)
            let duration = videoState.durationFrameTime
            guard let asset, totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "manual_vad_skipped"
                cutBoundaryDetectionLastSampleCount = 0
                logAutomation(
                    "cut_boundary_manual_vad_scan_skipped",
                    fields: [
                        "source": .string(detectionSource),
                        "source_name": .string(sourceName),
                        "reason": .string("\(reason)"),
                        "total_frames": .int(totalFrames),
                        "status": .string("missing_asset_or_empty_timeline")
                    ]
                )
                ContinuedAnalysisTaskCoordinator.shared.finish(.videoCutAnalysis, success: false)
                return
            }

            cutBoundaryDetectionLastStatus = "manual_vad_started"
            cutBoundaryDetectionLastSampleCount = 0
            let fps = videoState.normalizedFPS
            // Manual-VAD ran, so the speech regions are available: pass them so a
            // real cut on a pause survives the visual same-scene veto.
            let speechRanges = waveformSpeechRanges
            cutBoundaryDetectionTask = Task(
                priority: AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            ) { [weak self] in
                await MainActor.run { [weak self] in
                    guard let self,
                          self.waveformSpeechRegionSession.matches(requestID)
                    else { return }
                    self.logAutomation(
                        "cut_boundary_manual_vad_scan_started",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "reason": .string("\(reason)"),
                            "total_frames": .int(totalFrames),
                            "fps": .double(fps),
                            "duration_sec": .double(duration)
                        ]
                    )
                }
                guard !Task.isCancelled else { return }
                let result = await VideoCutBoundaryBackgroundDetector.detect(
                    in: asset,
                    fps: fps,
                    totalFrames: totalFrames,
                    duration: duration,
                    speechRanges: speechRanges
                )
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    guard self.waveformSpeechRegionSession.matches(requestID),
                          self.videoState.totalFrames == totalFrames
                    else {
                        self.cutBoundaryDetectionLastStatus = "manual_vad_stale"
                        self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                        self.cutBoundaryDetectionTask = nil
                        self.logAutomation(
                            "cut_boundary_manual_vad_scan_stale",
                            fields: [
                                "source": .string(detectionSource),
                                "source_name": .string(sourceName),
                                "detected_frame_count": .int(result.frames.count),
                                "sample_count": .int(result.sampleCount),
                                "status": .string("stale_result_ignored")
                            ]
                        )
                        ContinuedAnalysisTaskCoordinator.shared.finish(
                            .videoCutAnalysis,
                            success: false
                        )
                        return
                    }

                    let previousExactCount = self.timelineCutBoundaryCandidates.exactCount
                    let previousExactFrames = self.timelineCutBoundaryCandidates.exactFrames
                    let confirmedFrames = result.confirmedFrames
                    let refinePendingFrames = result.refinePendingFrames
                    let rejectedResults = result.rejectedResults
                    for verification in result.verificationResults {
                        var fields: [String: AutomationLogValue] = [
                            "source": .string("manual_vad_precise_detection"),
                            "detector_stage": .string("follower"),
                            "source_name": .string(sourceName),
                            "status": .string(verification.status.rawValue),
                            "timeline_frame": .int(verification.frame),
                            "provisional_frame": .int(verification.provisionalFrame),
                            "timeline_sec": .double(verification.timelineSeconds),
                            "source_fps": .double(fps),
                            "total_frames": .int(totalFrames)
                        ]
                        if let rejectionReason = verification.rejectionReason {
                            fields["rejection_reason"] = .string(rejectionReason.rawValue)
                        }
                        self.logAutomation("cut_boundary_manual_vad_candidate_verified", fields: fields)
                    }
                    let verifiedCandidates = confirmedFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                    } + refinePendingFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .detected)
                    }
                    let store = self.timelineCutBoundaryCandidates.merging(
                        verifiedCandidates,
                        totalFrames: totalFrames
                    )
                    let preservedExistingExactFrames = previousExactFrames.isSubset(of: store.exactFrames)
                    self.timelineCutBoundaryCandidates = store
                    self.refreshCutBoundaryUnsavedChanges()
                    // vad-auto-split-clips (owner "vad 진행시 클립 컷 경계 자동 생성"):
                    // split at every DETECTED cut boundary, not only the audio-
                    // confirmed ones. On same-scene / talking-head footage the visual
                    // same-scene veto rejects every detected cut (confirmed=0), so
                    // gating on confirmedFrames produced no splits at all. The owner
                    // wants the detected cuts as clip boundaries and can merge any
                    // unwanted one with clip-join. Frames already on a boundary are
                    // skipped, so a re-scan does not duplicate splits.
                    // auto-cut toggle (VAD 하단 "자동 컷 경계"): only split clips at
                    // detected cuts during a VAD run when the owner has opted in;
                    // otherwise VAD only produces speech regions.
                    let autoSplitFrames = result.frames.isEmpty ? confirmedFrames : result.frames
                    if self.autoCutBoundaryDuringVADEnabled, !autoSplitFrames.isEmpty {
                        self.autoSplitNLETimelineAtConfirmedCutBoundaries(autoSplitFrames)
                    }
                    let detectedFramesWereFound = !result.frames.isEmpty
                    let verifiedFramesWereMerged = !verifiedCandidates.isEmpty
                    let completionStatus: String
                    if !detectedFramesWereFound {
                        completionStatus = "empty_no_detected_cuts"
                    } else if verifiedFramesWereMerged {
                        completionStatus = "ok"
                    } else {
                        completionStatus = "rejected_no_confirmed_cuts"
                    }
                    self.cutBoundaryDetectionLastStatus = "manual_vad_\(completionStatus)"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "cut_boundary_manual_vad_scan_completed",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "reason": .string("\(reason)"),
                            "detected_frame_count": .int(result.frames.count),
                            "confirmed_frame_count": .int(confirmedFrames.count),
                            "refine_pending_frame_count": .int(refinePendingFrames.count),
                            "rejected_frame_count": .int(rejectedResults.count),
                            "sample_count": .int(result.sampleCount),
                            "verification_sample_count": .int(result.verificationSampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string(completionStatus)
                        ]
                    )
                    self.logAutomation(
                        "cut_boundary_candidate_store_updated",
                        fields: [
                            "source": .string(detectionSource),
                            "status": .string(completionStatus),
                            "total_frames": .int(totalFrames),
                            "candidate_count": .int(store.count),
                            "cut_exact_candidate_count": .int(store.exactCount),
                            "cut_detected_candidate_count": .int(store.detectedCount),
                            "confirmed_frame_count": .int(confirmedFrames.count),
                            "refine_pending_frame_count": .int(refinePendingFrames.count),
                            "rejected_frame_count": .int(rejectedResults.count),
                            "sample_count": .int(result.sampleCount),
                            "verification_sample_count": .int(result.verificationSampleCount),
                            "preserved_existing_exact_candidates": .bool(store.exactCount >= previousExactCount),
                            "preserved_existing_exact_candidate_frames": .bool(preservedExistingExactFrames),
                            "immutable_candidate_array": .bool(true)
                        ]
                    )
                    self.cutBoundaryDetectionTask = nil
                    ContinuedAnalysisTaskCoordinator.shared.finish(
                        .videoCutAnalysis,
                        success: true
                    )
                }
            }
        }

        /// Resolves the primary source asset for analysis the same way manual VAD
        /// does (player-override → file URL → player item), returning it with a
        /// display name for logging.
        private func resolvedPrimaryAnalysisAsset() -> (asset: AVAsset, sourceName: String)? {
            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                return (asset, sourceID)
            }
            if let selectedVideoURL {
                return (AVURLAsset(url: selectedVideoURL), AutomationLogger.pathTail(selectedVideoURL))
            }
            if let asset = player?.currentItem?.asset {
                return (asset, selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName)
            }
            return nil
        }

        /// Standalone "클립 분석" (clip analysis): frame-precise video-cut detection
        /// decoupled from speech VAD (owner V1). Runs the precise detector, then
        /// splits the NLE timeline at every refined cut boundary.
        @discardableResult
        func startVideoClipAnalysisDetection(
            prefersMaximumPerformance: Bool = false,
            resetsExistingSplits: Bool = true
        ) -> Bool {
            let thermalState = ProcessInfo.processInfo.thermalState
            let memoryStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            let allowsMaximumPerformance = prefersMaximumPerformance
                && thermalState != .serious
                && thermalState != .critical
                && memoryStage.lowercased() != "critical"
            if cutBoundaryDetectionTask != nil,
               cutBoundaryDetectionLastStatus == "clip_analysis_started" {
                logAutomation(
                    "clip_analysis_scan_reused",
                    fields: [
                        "source": .string("clip_analysis_precise_detection"),
                        "performance_mode": .string(
                            allowsMaximumPerformance ? "concurrent_max" : "adaptive_safe"
                        ),
                        "status": .string("already_running")
                    ]
                )
                return true
            }
            cancelBackgroundCutBoundaryDetection(reason: "clip_analysis_started")
            // clip-analysis-fresh-rerun: re-running is a "detect from scratch" action,
            // so collapse any existing cut splits first. Otherwise every refined frame
            // already sits on a boundary and the min-distance guard skips them all —
            // a re-run appeared to do nothing (owner V-3: "재실행 해도 뭐 변화 없음").
            let didResetSplits = resetsExistingSplits
                ? resetNLETimelineToSingleClipForFreshVAD()
                : false
            let detectionSource = "clip_analysis_precise_detection"
            let totalFrames = max(0, videoState.totalFrames)
            let duration = videoState.durationFrameTime
            guard let resolved = resolvedPrimaryAnalysisAsset(), totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "clip_analysis_skipped"
                cutBoundaryDetectionLastSampleCount = 0
                logAutomation(
                    "clip_analysis_scan_skipped",
                    fields: [
                        "source": .string(detectionSource),
                        "total_frames": .int(totalFrames),
                        "status": .string("missing_asset_or_empty_timeline")
                    ]
                )
                return false
            }

            let asset = resolved.asset
            let sourceName = resolved.sourceName
            let fps = videoState.normalizedFPS
            let speechRanges = waveformSpeechRanges
            cutBoundaryDetectionLastStatus = "clip_analysis_started"
            cutBoundaryDetectionLastSampleCount = 0
            logAutomation(
                "clip_analysis_scan_started",
                fields: [
                    "source": .string(detectionSource),
                    "source_name": .string(sourceName),
                    "total_frames": .int(totalFrames),
                    "fps": .double(fps),
                    "duration_sec": .double(duration),
                    "did_reset_existing_splits": .bool(didResetSplits),
                    "precision_step": .int(clipAnalysisPrecisionStep),
                    "performance_mode": .string(
                        allowsMaximumPerformance ? "concurrent_max" : "adaptive_safe"
                    ),
                    "concurrent_auto_caption": .bool(prefersMaximumPerformance),
                    "thermal_state": .int(Int(thermalState.rawValue)),
                    "memory_pressure_stage": .string(memoryStage)
                ]
            )
            ContinuedAnalysisTaskCoordinator.shared.begin(components: [.videoCutAnalysis])
            clipAnalysisProgress = 0
            beginProgressiveClipAnalysisEditBatch()
            let precisionStep = clipAnalysisPrecisionStep
            let analysisPriority: TaskPriority = allowsMaximumPerformance
                ? .userInitiated
                : AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            let initialClipCount = nleTimelineClips.count
            let owner = WeakCutAnalysisOwner(self)
            cutBoundaryDetectionTask = Task(
                priority: analysisPriority
            ) {
                guard !Task.isCancelled else { return }
                let result = await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
                    in: asset,
                    fps: fps,
                    totalFrames: totalFrames,
                    duration: duration,
                    precisionStep: precisionStep,
                    speechRanges: speechRanges,
                    taskPriority: analysisPriority,
                    onProgress: { fraction in
                        Task { @MainActor in
                            owner.value?.clipAnalysisProgress = min(1, max(0, fraction))
                            ContinuedAnalysisTaskCoordinator.shared.update(
                                .videoCutAnalysis,
                                progress: fraction
                            )
                        }
                    },
                    onResolvedBoundary: { frame, boundaryIndex in
                        await MainActor.run {
                            guard let self = owner.value,
                                  !Task.isCancelled,
                                  self.videoState.totalFrames == totalFrames
                            else { return }
                            self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                                [TimelineCutBoundaryCandidate(frame: frame, kind: .exact)],
                                totalFrames: totalFrames
                            )
                            self.refreshCutBoundaryUnsavedChanges()
                            let boundaryApplication = self.applyProgressiveClipAnalysisBoundary(frame)
                            self.logAutomation(
                                "clip_analysis_boundary_applied_progressively",
                                fields: [
                                    "source": .string(detectionSource),
                                    "source_name": .string(sourceName),
                                    "boundary_index": .int(boundaryIndex),
                                    "timeline_frame": .int(frame),
                                    "timeline_sec": .double(
                                        FrameTimeQuantizer.time(for: frame, fps: fps)
                                    ),
                                    "split_applied": .bool(boundaryApplication.splitCount > 0),
                                    "clip_count_after": .int(self.nleTimelineClips.count),
                                    "subtitle_alignment_published": .bool(
                                        boundaryApplication.didPublishSubtitleAlignment
                                    ),
                                    "subtitle_source_revision_after": .int(
                                        boundaryApplication.subtitleSourceRevisionAfter
                                    ),
                                    "reconciled_existing_clip_boundary": .bool(
                                        boundaryApplication.reconciledExistingClipBoundary
                                    ),
                                    "status": .string("displayed")
                                ]
                            )
                        }
                    }
                )
                await MainActor.run {
                    guard let self = owner.value else { return }
                    self.clipAnalysisProgress = nil
                    guard self.videoState.totalFrames == totalFrames else {
                        self.cancelProgressiveClipAnalysisEditBatch(reason: "stale_video")
                        self.cutBoundaryDetectionLastStatus = "clip_analysis_stale"
                        self.cutBoundaryDetectionTask = nil
                        ContinuedAnalysisTaskCoordinator.shared.finish(
                            .videoCutAnalysis,
                            success: false
                        )
                        return
                    }
                    let refinedFrames = result.frames
                    let verifiedCandidates = refinedFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                    }
                    self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                        verifiedCandidates,
                        totalFrames: totalFrames
                    )
                    self.refreshCutBoundaryUnsavedChanges()
                    // Progressive callbacks normally applied every split already;
                    // this final pass only reconciles a callback skipped by
                    // cancellation/stale-state timing and is duplicate-safe.
                    _ = self.autoSplitNLETimelineAtConfirmedCutBoundaries(
                        refinedFrames,
                        defersExpensiveMediaRefresh: true
                    )
                    self.completeProgressiveClipAnalysisEditBatch(
                        focusFrame: refinedFrames.last
                    )
                    let splitCount = max(0, self.nleTimelineClips.count - initialClipCount)
                    for (index, frame) in refinedFrames.enumerated() {
                        self.logAutomation(
                            "clip_analysis_boundary_detected",
                            fields: [
                                "source": .string(detectionSource),
                                "source_name": .string(sourceName),
                                "source_fps": .double(fps),
                                "precision_step": .int(precisionStep),
                                "boundary_index": .int(index),
                                "timeline_frame": .int(frame),
                                "timeline_sec": .double(
                                    FrameTimeQuantizer.time(for: frame, fps: fps)
                                ),
                                "status": .string("confirmed")
                            ]
                        )
                    }
                    let status = refinedFrames.isEmpty ? "empty_no_cuts" : "ok"
                    self.cutBoundaryDetectionLastStatus = "clip_analysis_\(status)"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "clip_analysis_scan_completed",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "refined_frame_count": .int(refinedFrames.count),
                            "applied_split_count": .int(splitCount),
                            "coarse_sample_count": .int(result.sampleCount),
                            "fine_sample_count": .int(result.verificationSampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string(status)
                        ]
                    )
                    self.cutBoundaryDetectionTask = nil
                    ContinuedAnalysisTaskCoordinator.shared.finish(
                        .videoCutAnalysis,
                        success: true
                    )
                }
            }
            return true
        }
}

/// Weak references are runtime-synchronized by Swift. This wrapper lets the
/// detached detector callbacks retain the reference container, not the model.
private nonisolated final class WeakCutAnalysisOwner: @unchecked Sendable {
    weak var value: ContentViewModel?

    init(_ value: ContentViewModel) {
        self.value = value
    }
}
