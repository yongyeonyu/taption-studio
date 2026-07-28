import Foundation
import AVFoundation

extension ContentViewModel {

        func cancelWaveformLoad(resetState: Bool) {
            let cancelledSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
                || waveformSpeechRegionCombinedLoadTask != nil
            deferredWaveformStartTask?.cancel()
            deferredWaveformStartTask = nil
            waveformLoadTask?.cancel()
            waveformLoadTask = nil
            waveformSpeechRegionCombinedLoadTask?.cancel()
            waveformSpeechRegionCombinedLoadTask = nil
            waveformProgressApplicationState.reset()
            waveformPartialReadyUptime = nil
            waveformSpeechRegionSession.cancel(resetRequestID: resetState)
            if cancelledSpeechRegionWork {
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
            }
            resetWaveformSpeechRegionDisplayProgress()
            if resetState {
                waveformLoadState = .idle
                waveformSpeechRegionLoadState = .idle
            }
        }


        func beginMediaLoadSession() -> MediaLoadSessionContext {
            let metadataRequestID = UUID()
            self.metadataRequestID = metadataRequestID
            metadataLoadTask?.cancel()
            cancelWaveformLoad(resetState: false)

            let waveformRequestID = UUID()
            self.waveformRequestID = waveformRequestID
            waveformProgressApplicationState.reset(for: waveformRequestID)
            waveformPartialReadyUptime = nil
            let speechRegionRequestID: UUID? = nil

            let priorWaveformPeakCount = waveformPeaks.count
            let priorWaveformCacheLevelCount = waveformCache.levels.count
            let priorSpeechRangeCount = waveformSpeechRanges.count
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: waveformRequestID)
            )
            waveformSpeechRanges = []
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()
            if priorWaveformPeakCount > 0
                || priorWaveformCacheLevelCount > 0
                || priorSpeechRangeCount > 0 {
                logAutomation(
                    "project_open_waveform_surface_cleared",
                    fields: fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(waveformRequestID.uuidString),
                        "prior_waveform_peak_count": .int(priorWaveformPeakCount),
                        "prior_waveform_cache_level_count": .int(priorWaveformCacheLevelCount),
                        "prior_speech_range_count": .int(priorSpeechRangeCount),
                        "status": .string("hidden_until_complete")
                    ], context: currentProjectOpenTraceContext())
                )
            }

            markProjectOpenMediaAttachStartedIfNeeded(
                source: "media_load_session",
                requestID: metadataRequestID
            )
            return MediaLoadSessionContext(
                metadataRequestID: metadataRequestID,
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID
            )
        }

        func scheduleWaveformLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "asset_waveform_schedule",
                requestID: metadataRequestID
            )
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }

        func scheduleProjectOpenWaveformLoadAfterPlayerReady(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID,
            playerItem: AVPlayerItem?
        ) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "project_player_ready_waveform_gate",
                requestID: metadataRequestID
            )
            deferredWaveformStartTask?.cancel()
            markProjectOpenWaveformDeferredStartedIfNeeded(
                requestID: requestID,
                status: "waiting_for_player_ready"
            )
            let gateStartedAt = DispatchTime.now().uptimeNanoseconds
            deferredWaveformStartTask = Task { @MainActor [weak self, weak playerItem] in
                guard let self else { return }
                var releaseReason: String?
                while !Task.isCancelled, self.waveformRequestID == requestID {
                    let status: ProjectOpenWaveformGateStatus
                    if let playerItem {
                        switch playerItem.status {
                        case .readyToPlay:
                            status = .playerReady
                        case .failed:
                            status = .playerFailed
                        case .unknown:
                            status = .waitingForPlayer
                        @unknown default:
                            status = .waitingForPlayer
                        }
                    } else {
                        status = .playerUnavailable
                    }
                    let elapsed = DispatchTime.now().uptimeNanoseconds - gateStartedAt
                    if let reason = ProjectOpenWaveformGatePolicy.releaseReason(
                        status: status,
                        elapsedNanoseconds: elapsed
                    ) {
                        releaseReason = reason
                        break
                    }
                    try? await Task.sleep(
                        nanoseconds: ProjectOpenWaveformGatePolicy.pollIntervalNanoseconds
                    )
                }
                guard !Task.isCancelled,
                      self.waveformRequestID == requestID,
                      let releaseReason else {
                    return
                }
                if releaseReason == "player_ready" {
                    try? await Task.sleep(
                        nanoseconds: ProjectOpenWaveformGatePolicy.postPlayerReadySettleNanoseconds
                    )
                }
                await BackgroundAnalysisInteractionGate.shared
                    .waitUntilInteractionHasBeenIdle(
                        forNanoseconds:
                            ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
                    )
                guard !Task.isCancelled, self.waveformRequestID == requestID else { return }
                let elapsedMS = Int(
                    (DispatchTime.now().uptimeNanoseconds - gateStartedAt) / 1_000_000
                )
                self.deferredWaveformStartTask = nil
                self.logAutomation(
                    "project_open_waveform_background_gate_released",
                    fields: self.fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(requestID.uuidString),
                        "release_reason": .string(releaseReason),
                        "wait_elapsed_ms": .int(elapsedMS),
                        "task_priority": .string("utility"),
                        "status": .string("background_start")
                    ], context: self.currentProjectOpenTraceContext())
                )
                self.startWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }


        func scheduleWaveformLoad(from url: URL, requestID: UUID) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "file_waveform_schedule",
                requestID: metadataRequestID
            )
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(from: url, requestID: requestID)
            }
        }

        func scheduleDeferredWaveformStart(
            requestID: UUID,
            operation: @escaping @MainActor () -> Void
        ) {
            deferredWaveformStartTask?.cancel()
            let delay = VideoPreviewPerformancePolicy.deferredWaveformLoadDelayNanoseconds
            markProjectOpenWaveformDeferredStartedIfNeeded(
                requestID: requestID,
                delayNanoseconds: delay
            )
            if delay == 0 {
                operation()
                return
            }
            deferredWaveformStartTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                await MainActor.run {
                    guard let self, self.waveformRequestID == requestID else { return }
                    operation()
                }
            }
        }
}
