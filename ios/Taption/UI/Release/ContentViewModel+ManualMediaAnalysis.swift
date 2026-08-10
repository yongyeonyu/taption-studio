import Foundation
import AVFoundation

extension ContentViewModel {
        func handleContinuedAnalysisExpiration() {
            clearCombinedAutoCaptionMenuRunSummary(reason: "continued_processing_expired")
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
            ContinuedAnalysisTaskCoordinator.shared
                .cancelSessionAfterExpiredBackgroundContinuation()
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
                components: [.vad]
            )

            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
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
                return
            }

            let requestID = waveformSpeechRegionSession.beginRequest()
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            let sourceID = selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            scheduleWaveformSpeechRegionLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: selectedPhotoLibraryVideoIdentifier,
                requestID: requestID,
                reason: reason
            )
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

            // clip-analysis-fresh-rerun: re-running is a "detect from scratch" action,
            // so collapse any existing cut splits first. Resolve the source before
            // mutating the timeline so a missing asset cannot erase valid splits.
            beginProgressiveClipAnalysisEditBatch()
            let didResetSplits = resetsExistingSplits
                ? resetNLETimelineToSingleClipForFreshVAD(defersEditCommit: true)
                : false
            let asset = resolved.asset
            let sourceName = resolved.sourceName
            let fps = videoState.normalizedFPS
            let speechRanges = waveformSpeechRanges
            let mediaRequestID = metadataRequestID
            let detectionRequestID = UUID()
            cutBoundaryDetectionRequestID = detectionRequestID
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
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            self.clipAnalysisProgress = min(1, max(0, fraction))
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
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID,
                                  self.videoState.totalFrames == totalFrames
                            else { return }
                            self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                                [TimelineCutBoundaryCandidate(frame: frame, kind: .exact)],
                                totalFrames: totalFrames
                            )
                            self.refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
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
                    guard let self = owner.value,
                          self.cutBoundaryDetectionRequestID == detectionRequestID else { return }
                    self.clipAnalysisProgress = nil
                    guard !Task.isCancelled,
                          self.metadataRequestID == mediaRequestID,
                          self.videoState.totalFrames == totalFrames else {
                        self.cancelProgressiveClipAnalysisEditBatch(reason: "stale_video")
                        self.cutBoundaryDetectionLastStatus = "clip_analysis_stale"
                        self.cutBoundaryDetectionRequestID = nil
                        self.cutBoundaryDetectionTask = nil
                        ContinuedAnalysisTaskCoordinator.shared.finish(
                            .videoCutAnalysis,
                            success: false
                        )
                        return
                    }
                    let confirmedFrames = result.frames
                    let verifiedCandidates = confirmedFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                    }
                    self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                        verifiedCandidates,
                        totalFrames: totalFrames
                    )
                    self.refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
                    // Progressive callbacks normally applied every split already;
                    // this final pass only reconciles a callback skipped by
                    // cancellation/stale-state timing and is duplicate-safe.
                    _ = self.autoSplitNLETimelineAtConfirmedCutBoundaries(
                        confirmedFrames,
                        defersExpensiveMediaRefresh: true
                    )
                    self.completeProgressiveClipAnalysisEditBatch(
                        focusFrame: confirmedFrames.last
                    )
                    let splitCount = max(0, self.nleTimelineClips.count - initialClipCount)
                    for (index, frame) in confirmedFrames.enumerated() {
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
                    let status = confirmedFrames.isEmpty ? "empty_no_cuts" : "ok"
                    self.cutBoundaryDetectionLastStatus = "clip_analysis_\(status)"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "clip_analysis_scan_completed",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "candidate_frame_count": .int(result.verificationResults.count),
                            "confirmed_frame_count": .int(confirmedFrames.count),
                            "rejected_frame_count": .int(result.rejectedResults.count),
                            "refine_pending_frame_count": .int(result.refinePendingFrames.count),
                            "refined_frame_count": .int(confirmedFrames.count),
                            "applied_split_count": .int(splitCount),
                            "coarse_sample_count": .int(result.sampleCount),
                            "fine_sample_count": .int(result.verificationSampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string(status)
                        ]
                    )
                    self.cutBoundaryDetectionRequestID = nil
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
