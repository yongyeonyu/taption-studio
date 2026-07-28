import Foundation

/// Background project waveform-peak persistence scheduling.
///
/// This owner captures immutable save inputs after a completed load and keeps
/// encoding, hashing and atomic writes away from the interaction path.
extension ContentViewModel {
    /// Persists a completed cold decode without waiting for a later edit-driven
    /// autosave. The immutable peak snapshot and exact presentation fingerprint
    /// are captured on MainActor; encoding, hashing and atomic writes stay off
    /// the interaction path.
    func scheduleProjectBundledWaveformPeakSaveAfterLoad(
        peaks: [Float],
        duration: TimeInterval,
        filename: String
    ) {
        guard !peaks.isEmpty,
              duration > 0,
              let projectURL = loadedAISSProjectURL,
              let fingerprint = currentProjectWaveformFingerprint(),
              !fingerprint.isEmpty else {
            return
        }
        let projectName = projectURL.lastPathComponent
        Task.detached(priority: .utility) {
            let started = ProcessInfo.processInfo.systemUptime
            let saved = AISSProjectWaveformPeakAssetStore.save(
                peaks: peaks,
                duration: duration,
                canonicalMediaFingerprint: fingerprint,
                projectURL: projectURL
            )
            AutomationLogger.shared.log(
                "project_waveform_peak_asset_background_saved",
                fields: [
                    "saved": .bool(saved),
                    "project": .string(projectName),
                    "filename": .string(filename),
                    "peak_count": .int(peaks.count),
                    "fingerprint_digest": .string(
                        AISSProjectWaveformPeakAssetStore.fingerprintDigest(fingerprint)
                    ),
                    "fingerprint_length": .int(fingerprint.count),
                    "elapsed_ms": .double(
                        max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
                    ),
                    "status": .string(saved ? "ok" : "encode_or_write_failed")
                ]
            )
        }
    }
}
