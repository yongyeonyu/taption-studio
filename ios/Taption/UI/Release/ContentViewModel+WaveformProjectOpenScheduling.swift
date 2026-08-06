import Foundation
import AVFoundation

extension ContentViewModel {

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
            startProjectOpenCachedWaveformPreview(
                from: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                requestID: requestID
            )
            deferredWaveformStartTask?.cancel()
            markProjectOpenWaveformDeferredStartedIfNeeded(
                requestID: requestID,
                status: "waiting_for_player_ready"
            )
            // D-4: same monotonic base as every other logged duration, and the
            // start sample ships with the release record so `wait_elapsed_ms`
            // can be re-derived instead of trusted.
            let gateStartedAt = DiagnosticsClock.now()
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
                    let elapsed = DiagnosticsClock.elapsedNanoseconds(since: gateStartedAt)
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
                let elapsedMS = DiagnosticsClock.elapsedMillisecondsInt(since: gateStartedAt)
                self.deferredWaveformStartTask = nil
                self.logAutomation(
                    "project_open_waveform_background_gate_released",
                    fields: self.fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(requestID.uuidString),
                        "release_reason": .string(releaseReason),
                        "started_at_ms": .double(
                            DiagnosticsClock.startedAtMilliseconds(gateStartedAt)
                        ),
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

        /// Restores a valid disk/memory waveform before the player-ready gate
        /// releases the heavier extraction refresh. This task never decodes
        /// media, so it cannot compete with the player's first frame.
        func startProjectOpenCachedWaveformPreview(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String?,
            requestID: UUID
        ) {
            waveformCachedPreviewTask?.cancel()
            let request = WaveformAsyncAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                priorityFrameWindow: nil,
                publishesProgress: false,
                refreshesCachedResult: false
            )
            let task = waveformAssetCachedPreviewLoader(request)
            waveformCachedPreviewTask = task
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    guard let self,
                          self.waveformRequestID == requestID else {
                        return
                    }
                    self.waveformCachedPreviewTask = nil
                    guard let result,
                          result.cacheHit,
                          !result.waveform.waveform.isEmpty,
                          !result.cache.isEmpty else {
                        return
                    }
                    self.applyCachedWaveformPreview(
                        requestID: requestID,
                        waveform: result.waveform,
                        cache: result.cache,
                        elapsedMilliseconds: result.elapsedMilliseconds,
                        cacheSource: "project_open_eager_\(result.cacheSource)"
                    )
                }
            }
        }
}
