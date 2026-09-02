import AVFoundation
import Foundation
import TaptionCutAnalysisKit

extension ContentViewModel {
        func waitForWaveformReadinessForCutScan(
            requestID: UUID,
            sourceName: String,
            totalFrames: Int
        ) async {
            guard metadataRequestID == requestID,
                  videoState.sourceName == sourceName,
                  videoState.totalFrames == totalFrames,
                  waveformLoadState.isLoading,
                  waveformPartialReadyUptime == nil,
                  waveformCache.isEmpty else {
                return
            }
            let waiterID = UUID()
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    guard !Task.isCancelled,
                          metadataRequestID == requestID,
                          videoState.sourceName == sourceName,
                          videoState.totalFrames == totalFrames,
                          waveformLoadState.isLoading,
                          waveformPartialReadyUptime == nil,
                          waveformCache.isEmpty else {
                        continuation.resume()
                        return
                    }
                    resumePendingCutBoundaryWaveformReadinessWaiter()
                    cutBoundaryWaveformReadinessWaiter = (waiterID, continuation)
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    self?.resumePendingCutBoundaryWaveformReadinessWaiter(id: waiterID)
                }
            }
        }

        func resumePendingCutBoundaryWaveformReadinessWaiter(id: UUID? = nil) {
            guard let waiter = cutBoundaryWaveformReadinessWaiter,
                  id == nil || waiter.id == id else {
                return
            }
            cutBoundaryWaveformReadinessWaiter = nil
            waiter.continuation.resume()
        }

        func startBackgroundCutBoundaryDetectionIfPossible(
            asset: AVAsset?,
            requestID: UUID?,
            sourceName: String,
            fps: Double,
            totalFrames: Int,
            duration: TimeInterval
        ) {
            cancelBackgroundCutBoundaryDetection(reason: "new_scan_started")
            cutBoundaryDetectionLastStatus = "idle"
            cutBoundaryDetectionLastSampleCount = 0
            guard let asset, let requestID, totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "skipped"
                logAutomation(
                    "cut_boundary_background_scan_skipped",
                    fields: [
                        "source": .string("low_resolution_prescan"),
                        "status": .string("missing_asset_or_empty_timeline"),
                        "source_name": .string(sourceName),
                        "total_frames": .int(totalFrames),
                        "drag_time_analysis_count": .int(0)
                    ]
                )
                return
            }

            let detectionRequestID = UUID()
            cutBoundaryDetectionRequestID = detectionRequestID
            cutBoundaryDetectionLastStatus = "waiting_for_waveform"
            let dependencyWaitStartedAt = ProcessInfo.processInfo.systemUptime
            cutBoundaryDetectionTask = Task(
                priority: AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            ) { [weak self] in
                guard let self else { return }
                await self.waitForWaveformReadinessForCutScan(
                    requestID: requestID,
                    sourceName: sourceName,
                    totalFrames: totalFrames
                )
                guard !Task.isCancelled else { return }
                guard self.cutBoundaryDetectionRequestID == detectionRequestID else {
                    return
                }
                guard self.metadataRequestID == requestID,
                      self.videoState.sourceName == sourceName,
                      self.videoState.totalFrames == totalFrames else {
                    self.cutBoundaryDetectionLastStatus = "stale"
                    self.cutBoundaryDetectionRequestID = nil
                    self.cutBoundaryDetectionTask = nil
                    return
                }
                let scanStartUptime = ProcessInfo.processInfo.systemUptime
                let dependencyWaitElapsedMS = max(
                    0,
                    Int(((scanStartUptime - dependencyWaitStartedAt) * 1_000).rounded())
                )
                let postPartialStartDelayMS: Int
                if let partialReadyUptime = self.waveformPartialReadyUptime,
                   partialReadyUptime >= dependencyWaitStartedAt {
                    postPartialStartDelayMS = max(
                        0,
                        Int(((scanStartUptime - partialReadyUptime) * 1_000).rounded())
                    )
                } else {
                    postPartialStartDelayMS = 0
                }
                self.cutBoundaryDetectionLastStatus = "started"
                self.logAutomation(
                    "cut_boundary_background_scan_started",
                    fields: [
                        "source": .string("low_resolution_prescan"),
                        "source_name": .string(sourceName),
                        "total_frames": .int(totalFrames),
                        "fps": .double(fps),
                        "duration_sec": .double(duration),
                        "waited_for_waveform_ms": .int(dependencyWaitElapsedMS),
                        "waveform_dependency_wait_elapsed_ms": .int(dependencyWaitElapsedMS),
                        "post_partial_start_delay_ms": .int(postPartialStartDelayMS),
                        "waveform_readiness_source": .string(
                            self.waveformPartialReadyUptime == nil ? "final_or_existing" : "partial"
                        ),
                        "drag_time_analysis_count": .int(0)
                    ]
                )
                let result = await VideoCutBoundaryBackgroundDetector.detect(
                    in: asset,
                    fps: fps,
                    totalFrames: totalFrames,
                    duration: duration,
                    maximumSampleCount: VideoCutBoundaryBackgroundDetector.defaultMaximumSampleCount
                )
                await MainActor.run {
                    guard self.cutBoundaryDetectionRequestID == detectionRequestID else {
                        return
                    }
                    guard self.metadataRequestID == requestID,
                          self.videoState.sourceName == sourceName,
                          self.videoState.totalFrames == totalFrames
                    else {
                        self.logAutomation(
                            "cut_boundary_background_scan_stale",
                            fields: [
                                "source": .string("low_resolution_prescan"),
                                "source_name": .string(sourceName),
                                "detected_frame_count": .int(result.frames.count),
                                "sample_count": .int(result.sampleCount),
                                "drag_time_analysis_count": .int(0),
                                "status": .string("stale_result_ignored")
                            ]
                        )
                        self.cutBoundaryDetectionLastStatus = "stale"
                        self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                        self.cutBoundaryDetectionRequestID = nil
                        self.cutBoundaryDetectionTask = nil
                        return
                    }

                    let previousExactCount = self.timelineCutBoundaryCandidates.exactCount
                    let previousExactFrames = self.timelineCutBoundaryCandidates.exactFrames
                    let store = self.timelineCutBoundaryCandidates.mergingDetected(
                        frames: result.frames,
                        totalFrames: totalFrames
                    )
                    let preservedExistingExactFrames = previousExactFrames.isSubset(of: store.exactFrames)
                    self.timelineCutBoundaryCandidates = store
                    self.cutBoundaryDetectionLastStatus = store.isEmpty ? "empty_no_detected_cuts" : "ok"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "cut_boundary_background_scan_completed",
                        fields: [
                            "source": .string("low_resolution_prescan"),
                            "source_name": .string(sourceName),
                            "detected_frame_count": .int(result.frames.count),
                            "sample_count": .int(result.sampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string("ok"),
                            "drag_time_analysis_count": .int(0)
                        ]
                    )
                    self.logAutomation(
                        "cut_boundary_candidate_store_updated",
                        fields: [
                            "source": .string("low_resolution_prescan"),
                            "status": .string(store.isEmpty ? "empty_no_detected_cuts" : "ok"),
                            "total_frames": .int(totalFrames),
                            "candidate_count": .int(store.count),
                            "cut_exact_candidate_count": .int(store.exactCount),
                            "cut_detected_candidate_count": .int(store.detectedCount),
                            "sample_count": .int(result.sampleCount),
                            "preserved_existing_exact_candidates": .bool(store.exactCount >= previousExactCount),
                            "preserved_existing_exact_candidate_frames": .bool(preservedExistingExactFrames),
                            "immutable_candidate_array": .bool(true),
                            "drag_time_analysis_count": .int(0)
                        ]
                    )
                    self.cutBoundaryDetectionRequestID = nil
                    self.cutBoundaryDetectionTask = nil
                }
            }
        }

        func cancelBackgroundCutBoundaryDetection(
            reason: String,
            restoresProgressivePlayback: Bool = true
        ) {
            guard cutBoundaryDetectionTask != nil else { return }
            let wasClipAnalysis = cutBoundaryDetectionLastStatus == "clip_analysis_started"
                || clipAnalysisProgress != nil
            cutBoundaryDetectionRequestID = nil
            cutAnalysisCancellationToken?.cancel()
            cutAnalysisCancellationToken = nil
            cutBoundaryDetectionTask?.cancel()
            resumePendingCutBoundaryWaveformReadinessWaiter()
            cutBoundaryDetectionTask = nil
            clipAnalysisProgress = nil
            clipAnalysisProgressDetail = nil
            cutBoundaryDetectionLastStatus = "cancelled"
            logAutomation(
                "cut_boundary_background_scan_cancelled",
                fields: [
                    "source": .string(
                        wasClipAnalysis ? "clip_analysis_precise_detection" : "low_resolution_prescan"
                    ),
                    "reason": .string(reason),
                    "drag_time_analysis_count": .int(0),
                    "status": .string("cancelled")
                ]
            )
            // No-op when the cancelled task was an untracked low-resolution
            // prescan; closes both standalone clip analysis and the cut lane
            // paired with a manual VAD continued-analysis session.
            finishVideoCutContinuedAnalysis(success: false)
            if wasClipAnalysis {
                cancelProgressiveClipAnalysisEditBatch(
                    reason: reason,
                    restoresPlayback: restoresProgressivePlayback
                )
            }
        }
}
