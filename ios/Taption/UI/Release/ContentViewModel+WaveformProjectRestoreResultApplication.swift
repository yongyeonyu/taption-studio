import Foundation

/// Project-bundled waveform restore result application.
///
/// This owner converts a synchronous asset-store outcome into presentation
/// state and emits the corresponding restored or fail-closed fallback
/// diagnostics.
extension ContentViewModel {
    func applyProjectBundledWaveformRestoreOutcome(
        _ outcome: AISSProjectWaveformPeakAssetStore.RestoreOutcome,
        projectURL: URL,
        fingerprint: String,
        sourceID: String,
        requestID: UUID
    ) -> Bool {
        let digestFields: [String: AutomationLogValue] = [
            "project": .string(projectURL.lastPathComponent),
            "filename": .string(sourceID),
            "fingerprint_digest": .string(
                AISSProjectWaveformPeakAssetStore.fingerprintDigest(fingerprint)
            ),
            "fingerprint_length": .int(fingerprint.count)
        ]
        switch outcome {
        case .restored(let waveform):
            let result = WaveformAsyncLoader.makeResult(
                requestID: requestID,
                sourceID: sourceID,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                waveform: waveform,
                elapsedMilliseconds: 0,
                cacheHit: true,
                cacheSource: "project_bundle"
            )
            applyWaveformLoadResult(result, filename: sourceID)
            logAutomation(
                "project_waveform_peak_asset_restored",
                fields: digestFields.merging([
                    "peak_count": .int(waveform.waveform.count),
                    "extraction_scheduled": .bool(false),
                    "status": .string("ok")
                ]) { _, new in new }
            )
            return true
        case .miss(let reason):
            // A project with no bundle yet is the common case, not a fault; only
            // an actual mismatch/corruption is logged as a fail-closed fallback.
            if reason != "manifest_missing" {
                logAutomation(
                    "project_waveform_peak_asset_fallback",
                    fields: digestFields.merging([
                        "reason": .string(reason),
                        "status": .string("extraction_fallback")
                    ]) { _, new in new }
                )
            }
            return false
        }
    }
}
