import Foundation

/// Project waveform save recovery preparation.
///
/// This owner reconstructs a saveable waveform from resident source domains
/// when the presentation surface is empty.
extension ContentViewModel {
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
            // Drawn, not stored: both the peaks and the fingerprint have to
            // describe the composition. A reopen looks the asset up under the
            // composition's key, which is built from the drawn clips.
            let clips = nleWaveformTimelineClips
            let timelineFPS = nleTimelinePrimaryFPS
            switch NLEWaveformDerivedAssembly.assemble(
                clips: clips,
                timelineFPS: timelineFPS,
                minimumTimelineFrames: timelineFillerState.totalFrames,
                sourceKeyByClipID: nleWaveformSourceKeyByClipID(for: clips),
                domains: nleWaveformSourcePeakStore.domains
            ) {
            case .assembled(let waveform, _, _):
                return .recovered(
                    waveform: waveform,
                    fingerprint: Self.nleMultisourceWaveformCacheKey(
                        clips: clips,
                        timelineFPS: timelineFPS,
                        transitions: nleClipTransitions,
                        transitionDetails: nleClipTransitionDetails,
                        fillerState: timelineFillerState,
                        minimumTimelineFrames: nlePlaybackMinimumTimelineFrames()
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
