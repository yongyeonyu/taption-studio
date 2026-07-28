import Foundation

nonisolated enum ProjectBundledWaveformRestorePreparation: Sendable {
    case restored(
        result: WaveformAsyncLoadResult,
        peakCount: Int,
        elapsedMilliseconds: Int
    )
    case miss(reason: String, elapsedMilliseconds: Int)
}

/// Project-bound waveform restore preparation.
///
/// This owner performs project-bundle reading, hashing, decoding and result
/// construction away from MainActor. Callers retain interaction and identity
/// admission before publishing the prepared result.
extension ContentViewModel {
    /// Performs every expensive project-bundle restore step away from
    /// MainActor. The caller owns interaction gating and exact request/project
    /// validation before publishing the prepared result.
    nonisolated static func prepareProjectBundledWaveformRestore(
        projectURL: URL,
        fingerprint: String,
        sourceID: String,
        requestID: UUID,
        durationHint: TimeInterval?,
        fps: Double
    ) async -> ProjectBundledWaveformRestorePreparation {
        let task = Task.detached(priority: .utility) {
            () -> ProjectBundledWaveformRestorePreparation in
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
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
