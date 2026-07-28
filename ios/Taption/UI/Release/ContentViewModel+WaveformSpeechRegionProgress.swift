import Foundation

extension ContentViewModel {

        func updateSpeechRegionLoadProgress(requestID: UUID, progress: Double) {
            guard case .loading(let currentRequestID, _) = waveformSpeechRegionLoadState,
                  currentRequestID == requestID else { return }
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: progress)
            ContinuedAnalysisTaskCoordinator.shared.update(.vad, progress: progress)
        }

        func beginWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgress = 0
            waveformSpeechRegionDisplayProgressTask = Task { @MainActor [weak self] in
                guard let self else { return }
                var displayed = 0.0
                while !Task.isCancelled {
                    guard case .loading(let currentRequestID, let realProgress) = self.waveformSpeechRegionLoadState,
                          currentRequestID == requestID else {
                        return
                    }
                    let clampedRealProgress = min(0.95, max(0, realProgress))
                    let syntheticProgress = min(0.95, displayed + 0.008)
                    let targetProgress = max(0.02, clampedRealProgress, syntheticProgress)
                    let easedProgress = displayed + max(0.003, (targetProgress - displayed) * 0.32)
                    displayed = min(0.95, max(displayed, easedProgress))
                    self.waveformSpeechRegionDisplayProgress = displayed
                    try? await Task.sleep(nanoseconds: 80_000_000)
                }
            }
        }

        func finishWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let startProgress = min(1, max(0, self.waveformSpeechRegionDisplayProgress))
                for step in 1...6 {
                    guard !Task.isCancelled else { return }
                    let fraction = Double(step) / 6.0
                    self.waveformSpeechRegionDisplayProgress = startProgress + ((1 - startProgress) * fraction)
                    try? await Task.sleep(nanoseconds: 45_000_000)
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled else { return }
                self.waveformSpeechRegionDisplayProgress = 0
                self.waveformSpeechRegionDisplayProgressTask = nil
            }
        }

        func resetWaveformSpeechRegionDisplayProgress() {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = nil
            waveformSpeechRegionDisplayProgress = 0
        }
}
