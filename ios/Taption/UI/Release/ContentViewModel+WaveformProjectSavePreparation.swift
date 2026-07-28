import Foundation

/// Project waveform save identity and recovery preparation.
///
/// This owner resolves the exact media or NLE fingerprint and reconstructs a
/// saveable waveform from resident source domains when the surface is empty.
extension ContentViewModel {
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
}
