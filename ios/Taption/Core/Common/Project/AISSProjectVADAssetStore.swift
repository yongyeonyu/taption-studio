import Foundation

/// Persists the combined waveform+VAD analysis (`TPWVAD01` binary) as a project
/// asset so reopening the project skips the full VAD re-analysis.
///
/// Layout inside `<project>.assets/`:
/// - `waveform-vad.tpwvad` — the exported disk-cache entry (self-validating:
///   magic + schema + embedded key).
/// - `waveform-vad.key` — the exact resolved cache key the entry was stored
///   under. The key encodes detector, sensitivity settings, noise-suppression
///   state, and duration, so restoring seeds the cache under that same key: if
///   the user's VAD settings changed since the save, the live resolved key no
///   longer matches and the loader correctly falls through to a fresh analysis.
nonisolated enum AISSProjectVADAssetStore {
    static let assetFilename = "waveform-vad.tpwvad"
    static let keySidecarFilename = "waveform-vad.key"

    static func assetURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent(assetFilename)
    }

    static func keySidecarURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent(keySidecarFilename)
    }

    /// Exports the current cache entry for `resolvedCacheKey` into the project
    /// assets directory. No-op (false) when the cache has no valid entry —
    /// e.g. VAD has not run for this source yet.
    @discardableResult
    static func saveAsset(resolvedCacheKey: String, projectURL: URL) -> Bool {
        guard !resolvedCacheKey.isEmpty else { return false }
        let assetURL = assetURL(projectURL: projectURL)
        guard WaveformSpeechRegionCombinedDiskCache.exportFile(
            for: resolvedCacheKey,
            to: assetURL
        ) else {
            return false
        }
        do {
            try Data(resolvedCacheKey.utf8).write(
                to: keySidecarURL(projectURL: projectURL),
                options: .atomic
            )
            return true
        } catch {
            try? FileManager.default.removeItem(at: assetURL)
            return false
        }
    }

    /// Seeds the VAD disk cache from the project asset (if present) so the
    /// next combined waveform/VAD load is a cache hit. Safe to call on every
    /// project open: missing asset, already-cached key, or a corrupt file all
    /// degrade to the normal fresh-analysis path.
    @discardableResult
    static func restoreAsset(projectURL: URL) -> Bool {
        let sidecarURL = keySidecarURL(projectURL: projectURL)
        guard let keyData = try? Data(contentsOf: sidecarURL),
              let key = String(data: keyData, encoding: .utf8),
              !key.isEmpty else {
            return false
        }
        return WaveformSpeechRegionCombinedDiskCache.importFileIfAbsent(
            from: assetURL(projectURL: projectURL),
            for: key
        )
    }
}
