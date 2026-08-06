import Foundation

/// Completed cached waveform preview presentation during a background refresh.
///
/// This owner publishes a validated cache immediately while the refresh remains
/// active, keeping partial-progress admission and diagnostics in their owner.
extension ContentViewModel {
    func applyCachedWaveformPreview(
        requestID: UUID,
        waveform: WaveformPeakResult,
        cache: WaveformLowResolutionCache,
        elapsedMilliseconds: Int,
        cacheSource: String = "loader_notification"
    ) {
        guard waveformRequestID == requestID,
              waveformLoadState.isLoading,
              !waveform.waveform.isEmpty,
              !cache.isEmpty else {
            return
        }
        let resolvedCache = cache.updatingDescriptor(
            duration: videoState.durationFrameTime > 0
                ? videoState.durationFrameTime
                : cache.descriptor.duration,
            fps: videoState.fps,
            sourceID: cache.descriptor.sourceID
        )
        waveformPresentationStore.replace(
            peaks: waveform.waveform,
            cache: resolvedCache,
            loadState: .loaded(
                requestID: requestID,
                peakCount: waveform.waveform.count,
                cacheLevelCount: resolvedCache.levels.count
            )
        )
        logAutomation(
            "waveform_cached_preview_presented",
            fields: [
                "filename": .string(videoState.sourceName),
                "peak_count": .int(waveform.waveform.count),
                "cache_level_count": .int(resolvedCache.levels.count),
                "elapsed_ms": .int(max(0, elapsedMilliseconds)),
                "cache_source": .string(cacheSource),
                "background_refresh_active": .bool(true),
                "status": .string("cache_presented")
            ]
        )
    }
}
