import Foundation

nonisolated enum ProjectBundledWaveformRestorePreparation: Sendable {
    case restored(
        result: WaveformAsyncLoadResult,
        peakCount: Int,
        elapsedMilliseconds: Int
    )
    case miss(reason: String, elapsedMilliseconds: Int)
}

/// Project-bound waveform and VAD persistence.
///
/// Live waveform extraction, progress publication and speech-region analysis
/// remain in `ContentViewModel+Waveform.swift`; this owner handles only durable
/// project assets and their fail-closed restore path.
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

    /// The canonical original-media identity used to fingerprint the
    /// project-bundled waveform. It is the file identity only (path + size +
    /// mtime), never the NLE cut list, so a pure split/reorder/trim of the one
    /// source keeps the same fingerprint. File sources only for now — the owner's
    /// reported latency is on file projects; photo-library sources fall through to
    /// a fresh extraction.
    func canonicalMediaWaveformFingerprint() -> String? {
        guard let url = selectedVideoURL else { return nil }
        return WaveformAsyncLoader.canonicalMediaCacheKey(for: url)
    }

    /// The fingerprint must describe the peaks currently presented. A restored
    /// NLE composition uses the exact clip/source/timeline cache key, while a
    /// direct single-source project keeps the canonical file identity.
    func currentProjectWaveformFingerprint() -> String? {
        if loadedMediaRuntimeOverrides?.waveformSourceID == "nle_multisource_composition",
           let cacheKey = loadedMediaRuntimeOverrides?.waveformCacheKey,
           !cacheKey.isEmpty {
            return cacheKey
        }
        if let canonicalFingerprint = canonicalMediaWaveformFingerprint() {
            return canonicalFingerprint
        }
        guard nleTimelineClips.contains(where: {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }) else {
            return nil
        }
        // Photos-backed projects have no selectedVideoURL. During project
        // teardown the runtime override can already be cleared even though the
        // resident peaks still describe the exact NLE timeline. Persist them
        // with the same cut-list key project-open will request, rather than
        // dropping a valid 160k+ peak surface and forcing another full decode.
        return Self.nleMultisourceWaveformCacheKey(
            clips: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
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

    enum ProjectBundleWaveformSaveRecovery {
        case recovered(waveform: WaveformPeakResult, fingerprint: String, source: String)
        case unavailable(reason: String)
    }

    /// Rebuilds the peaks a save needs when the presentation surface is empty.
    /// Fingerprints the recovered waveform against the CURRENT clip list rather
    /// than the possibly-stale runtime override, so the saved asset always
    /// matches what a reopen will look up. Fails closed with a logged reason.
    func recoveredProjectBundleWaveformForSaveWhenSurfaceEmpty()
        -> ProjectBundleWaveformSaveRecovery {
        if loadedMediaRuntimeOverrides?.waveformSourceID == "nle_multisource_composition" {
            let clips = nleTimelineClips
            let timelineFPS = nleTimelinePrimaryFPS
            switch NLEWaveformDerivedAssembly.assemble(
                clips: clips,
                timelineFPS: timelineFPS,
                sourceKeyByClipID: nleWaveformSourceKeyByClipID(for: clips),
                domains: nleWaveformSourcePeakStore.domains
            ) {
            case .assembled(let waveform, _, _):
                return .recovered(
                    waveform: waveform,
                    fingerprint: Self.nleMultisourceWaveformCacheKey(
                        clips: clips,
                        timelineFPS: timelineFPS
                    ),
                    source: "derived_assembly"
                )
            case .unavailable(let reason):
                return .unavailable(reason: reason)
            }
        }
        guard let fingerprint = canonicalMediaWaveformFingerprint(),
              !fingerprint.isEmpty else {
            return .unavailable(reason: "no_canonical_source")
        }
        guard let domain = nleWaveformSourcePeakStore.domain(for: fingerprint),
              domain.isFullyCovered else {
            return .unavailable(reason: "no_resident_source_peaks")
        }
        return .recovered(
            waveform: WaveformPeakResult(
                waveform: domain.peaks,
                duration: domain.duration
            ),
            fingerprint: fingerprint,
            source: "source_domain"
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

    /// Restores the project-bundled canonical waveform (if valid) directly into
    /// the presentation, proving a zero-extraction fast path on reopen. Returns
    /// `false` — leaving the normal extraction path to run — when no project is
    /// loaded, the media has no canonical identity, or the bundle is missing /
    /// stale / corrupt (fail-closed).
    @discardableResult
    func restoreProjectBundledWaveformPeaksIfPossible(url: URL, requestID: UUID) -> Bool {
        guard let fingerprint = WaveformAsyncLoader.canonicalMediaCacheKey(for: url),
              !fingerprint.isEmpty else {
            return false
        }
        return restoreProjectBundledWaveformPeaksIfPossible(
            fingerprint: fingerprint,
            sourceID: AutomationLogger.pathTail(url),
            requestID: requestID
        )
    }

    /// Restores an exact project waveform for either a canonical file or an NLE
    /// composition signature. A clip/source/timeline mismatch fails closed and
    /// leaves the caller on the existing extraction path.
    @discardableResult
    func restoreProjectBundledWaveformPeaksIfPossible(
        fingerprint: String,
        sourceID: String,
        requestID: UUID
    ) -> Bool {
        guard let projectURL = loadedAISSProjectURL,
              !fingerprint.isEmpty else {
            return false
        }
        let outcome = AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            expectedFingerprint: fingerprint
        )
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
