import Foundation

/// Project-bound combined waveform/VAD asset persistence.
///
/// This owner writes the completed combined-analysis cache into the project
/// bundle without owning waveform-peak persistence or analysis execution.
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
}
