import Foundation

/// Project waveform identity resolution.
///
/// This owner resolves the exact media or NLE fingerprint that binds resident
/// and project-bundled peaks to the timeline they represent.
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
        guard nleWaveformTimelineClips.contains(where: {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }) else {
            return nil
        }
        // Photos-backed projects have no selectedVideoURL. During project
        // teardown the runtime override can already be cleared even though the
        // resident peaks still describe the exact NLE timeline. Persist them
        // with the same cut-list key project-open will request, rather than
        // dropping a valid 160k+ peak surface and forcing another full decode.
        // Drawn, because the resident peaks describe the composition, and the
        // composition's key is built from the drawn clips.
        return Self.nleMultisourceWaveformCacheKey(
            clips: nleWaveformTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS,
            transitions: nleClipTransitions,
            transitionDetails: nleClipTransitionDetails,
            fillerState: timelineFillerState,
            minimumTimelineFrames: nlePlaybackMinimumTimelineFrames()
        )
    }
}
