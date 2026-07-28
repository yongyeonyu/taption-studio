import Foundation
import AVFoundation

/// Waveform file and asset load scheduling.
///
/// This owner marks project-open readiness and defers extraction starts without
/// owning request initialization or cancellation.
extension ContentViewModel {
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
