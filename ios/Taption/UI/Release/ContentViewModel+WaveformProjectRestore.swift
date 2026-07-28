import Foundation

/// Exact project-bound synchronous waveform restoration.
///
/// This owner validates an already-resolved project waveform fingerprint and
/// loads the matching project-bundled asset. Direct file URL adaptation, result
/// application and large-bundle preparation stay in their dedicated owners.
extension ContentViewModel {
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
        return applyProjectBundledWaveformRestoreOutcome(
            outcome,
            projectURL: projectURL,
            fingerprint: fingerprint,
            sourceID: sourceID,
            requestID: requestID
        )
    }

}
