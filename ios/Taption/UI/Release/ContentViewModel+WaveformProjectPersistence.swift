import Foundation

/// Project-bound waveform and VAD persistence writes.
///
/// Live waveform extraction, progress publication and speech-region analysis
/// remain in `ContentViewModel+Waveform.swift`; this owner performs only
/// durable project-asset writes and background persistence scheduling.
extension ContentViewModel {
    /// Exports the current combined waveform+VAD analysis into the project's
    /// assets directory (`AISSProjectVADAssetStore`) so reopening the project
    /// skips re-analysis. No-op when no analysis has run for this source or the
    /// cache entry is missing/invalid.
    func saveWaveformVADProjectAssetIfPossible(projectURL: URL) {
        guard let key = waveformVADProjectAssetResolvedCacheKey else { return }
        let saved = AISSProjectVADAssetStore.saveAsset(
            resolvedCacheKey: key,
            projectURL: projectURL
        )
        logAutomation(
            "project_vad_asset_saved",
            fields: [
                "saved": .bool(saved),
                "project": .string(projectURL.lastPathComponent),
                "cache_key_length": .int(key.count),
                "status": .string(saved ? "ok" : "no_cache_entry")
            ]
        )
    }

    /// Exports the resident canonical source waveform peaks into the project
    /// assets (rev430 atomic D) so a reopen restores the waveform without
    /// re-decoding. No-op when there are no resident peaks or no canonical single
    /// source (e.g. a genuine multi-source composition, which has no single
    /// original-media identity and keeps the extraction path).
    func saveProjectBundledWaveformPeaksIfPossible(projectURL: URL) {
        // Source-domain siblings first: every fully covered producer the bundle
        // does not hold yet is persisted alongside the timeline asset, so the
        // saved project can serve out-of-coverage edits after reopen without
        // ever decoding again.
        scheduleNLEFullCoverageSourcePeakAssetPersistIfNeeded(projectURL: projectURL)
        var peaks = waveformPeaks
        var duration = waveformCache.descriptor.duration > 0
            ? waveformCache.descriptor.duration
            : videoState.durationFrameTime
        var fingerprint = currentProjectWaveformFingerprint()
        var peakSource = "presented"
        var derivedReason = ""
        // A save that lands while the waveform surface is momentarily empty —
        // a rebuild placeholder, or an extraction still in flight — used to log
        // `peak_count:0 / no_canonical_source_or_peaks` and write nothing, so
        // the project kept a canonical asset fingerprinted to an older cut list
        // and the next open re-decoded. Rebuild the exact peaks for the current
        // timeline from resident source-domain peaks instead of skipping.
        if peaks.isEmpty || duration <= 0 {
            let recovery = recoveredProjectBundleWaveformForSaveWhenSurfaceEmpty()
            switch recovery {
            case .recovered(let waveform, let recoveredFingerprint, let source):
                peaks = waveform.waveform
                duration = waveform.duration
                fingerprint = recoveredFingerprint
                peakSource = source
            case .unavailable(let reason):
                derivedReason = reason
            }
        }
        guard !peaks.isEmpty, duration > 0, let fingerprint, !fingerprint.isEmpty else {
            logAutomation(
                "project_waveform_peak_asset_save_skipped",
                fields: [
                    "project": .string(projectURL.lastPathComponent),
                    "peak_count": .int(peaks.count),
                    "duration": .double(duration),
                    "has_canonical_source": .bool(fingerprint?.isEmpty == false),
                    "recovery_reason": .string(derivedReason),
                    "status": .string("no_canonical_source_or_peaks")
                ]
            )
            return
        }
        let saved = AISSProjectWaveformPeakAssetStore.save(
            peaks: peaks,
            duration: duration,
            canonicalMediaFingerprint: fingerprint,
            projectURL: projectURL
        )
        logAutomation(
            "project_waveform_peak_asset_saved",
            fields: [
                "saved": .bool(saved),
                "project": .string(projectURL.lastPathComponent),
                "peak_count": .int(peaks.count),
                "peak_source": .string(peakSource),
                // Digest + length instead of the raw (possibly huge) fingerprint.
                "fingerprint_digest": .string(
                    AISSProjectWaveformPeakAssetStore.fingerprintDigest(fingerprint)
                ),
                "fingerprint_length": .int(fingerprint.count),
                "status": .string(saved ? "ok" : "encode_or_write_failed")
            ]
        )
    }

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
