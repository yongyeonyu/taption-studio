import Foundation
import AVFoundation

extension ContentViewModel {

        func scheduleWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason = .mediaOpen
        ) {
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
            scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
                self?.startWaveformSpeechRegionLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }

        func scheduleWaveformSpeechRegionLoad(
            from url: URL,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason = .mediaOpen
        ) {
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
            scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
                self?.startWaveformSpeechRegionLoad(from: url, requestID: requestID)
            }
        }

        func scheduleDeferredWaveformSpeechRegionStart(
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason,
            operation: @escaping @MainActor () -> Void
        ) {
            waveformSpeechRegionSession.replaceDeferredStartTask(nil)
            let delay: UInt64
            switch reason {
            case .mediaOpen:
                delay = VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds
            case .settingsChange:
                delay = 80_000_000
            case .recognitionPreflight:
                delay = 0
            }
            if delay == 0 {
                operation()
                return
            }
            waveformSpeechRegionSession.replaceDeferredStartTask(Task { [weak self] in
                do {
                    try await Task.sleep(nanoseconds: delay)
                } catch {
                    // A cancel keeps the request ID, so the match below cannot
                    // block a cancelled start (VADCAN1128).
                    return
                }
                await MainActor.run {
                    guard let self, self.waveformSpeechRegionSession.matches(requestID) else { return }
                    operation()
                }
            })
        }
}
