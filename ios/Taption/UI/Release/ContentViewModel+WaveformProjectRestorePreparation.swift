import Foundation

nonisolated enum ProjectBundledWaveformRestorePreparation: Sendable {
    case restored(
        result: WaveformAsyncLoadResult,
        peakCount: Int,
        elapsedMilliseconds: Int
    )
    case miss(reason: String, elapsedMilliseconds: Int)
}

/// Project-bound waveform restore preparation scheduling.
///
/// This owner schedules project-bundle preparation away from MainActor and
/// bridges caller cancellation into the detached work owner.
extension ContentViewModel {
    /// Schedules every expensive project-bundle restore step away from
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
            Self.buildProjectBundledWaveformRestorePreparation(
                projectURL: projectURL,
                fingerprint: fingerprint,
                sourceID: sourceID,
                requestID: requestID,
                durationHint: durationHint,
                fps: fps
            )
        }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
