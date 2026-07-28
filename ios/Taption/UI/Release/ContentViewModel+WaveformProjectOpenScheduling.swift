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
}
