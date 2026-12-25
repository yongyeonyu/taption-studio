import Foundation

extension ContentViewModel {

        func updateSpeechRegionLoadProgress(requestID: UUID, progress: Double) {
            guard case .loading(let currentRequestID, let currentProgress) = waveformSpeechRegionLoadState,
                  currentRequestID == requestID else { return }
            let measuredProgress = max(currentProgress, min(1, max(0, progress)))
            waveformSpeechRegionLoadState = .loading(
                requestID: requestID,
                progress: measuredProgress
            )
            waveformSpeechRegionDisplayProgress = measuredProgress
            updateWaveformVADContinuedAnalysis(progress: measuredProgress)
            reportVADProgress(requestID: requestID, fraction: measuredProgress)
        }

        func beginWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = nil
            guard case .loading(let currentRequestID, let measuredProgress) = waveformSpeechRegionLoadState,
                  currentRequestID == requestID else {
                waveformSpeechRegionDisplayProgress = 0
                return
            }
            waveformSpeechRegionDisplayProgress = min(1, max(0, measuredProgress))
            reportVADStarted(requestID: requestID)
        }

        func finishWaveformSpeechRegionDisplayProgress() {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = nil
            waveformSpeechRegionDisplayProgress = 0
        }

        func resetWaveformSpeechRegionDisplayProgress() {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = nil
            waveformSpeechRegionDisplayProgress = 0
        }
}
