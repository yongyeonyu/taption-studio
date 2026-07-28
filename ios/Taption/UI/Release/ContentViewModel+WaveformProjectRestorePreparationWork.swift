import Foundation

/// Project-bound waveform restore preparation work.
///
/// This owner performs project-bundle reading, hashing, decoding, timing and
/// result construction inside the detached task scheduled by the preparation
/// owner.
extension ContentViewModel {
    nonisolated static func buildProjectBundledWaveformRestorePreparation(
        projectURL: URL,
        fingerprint: String,
        sourceID: String,
        requestID: UUID,
        durationHint: TimeInterval?,
        fps: Double
    ) -> ProjectBundledWaveformRestorePreparation {
        let startedAt = ProcessInfo.processInfo.systemUptime
        guard !Task.isCancelled else {
            return .miss(reason: "cancelled", elapsedMilliseconds: 0)
        }
        let outcome = AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            expectedFingerprint: fingerprint
        )
        let elapsedMilliseconds: () -> Int = {
            Int(
                max(
                    0,
                    ProcessInfo.processInfo.systemUptime - startedAt
                ) * 1_000
            )
        }
        guard !Task.isCancelled else {
            return .miss(
                reason: "cancelled",
                elapsedMilliseconds: elapsedMilliseconds()
            )
        }
        switch outcome {
        case .restored(let waveform):
            let result = WaveformAsyncLoader.makeResult(
                requestID: requestID,
                sourceID: sourceID,
                durationHint: durationHint,
                fps: fps,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(),
                cacheHit: true,
                cacheSource: "project_bundle"
            )
            guard !Task.isCancelled else {
                return .miss(
                    reason: "cancelled",
                    elapsedMilliseconds: elapsedMilliseconds()
                )
            }
            return .restored(
                result: result,
                peakCount: waveform.waveform.count,
                elapsedMilliseconds: elapsedMilliseconds()
            )
        case .miss(let reason):
            return .miss(
                reason: reason,
                elapsedMilliseconds: elapsedMilliseconds()
            )
        }
    }
}
