import Foundation

/// Direct-file project waveform restore adaptation.
///
/// This owner resolves a canonical media fingerprint from a file URL before
/// delegating exact bundle validation and result application to the project
/// restore owner.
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
}
