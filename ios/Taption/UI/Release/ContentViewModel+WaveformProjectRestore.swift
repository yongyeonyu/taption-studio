import Foundation

nonisolated enum ProjectBundledWaveformRestorePreparation: Sendable {
    case restored(
        result: WaveformAsyncLoadResult,
        peakCount: Int,
        elapsedMilliseconds: Int
    )
    case miss(reason: String, elapsedMilliseconds: Int)
}

/// Project-bound waveform restoration.
///
/// This owner validates project waveform identity, applies synchronous
/// zero-extraction restores and prepares large bundles away from MainActor.
extension ContentViewModel {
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
