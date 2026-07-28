import Foundation

struct WaveformProgressApplicationState: Equatable {
    // Relaxed with WaveformProgressPublishPolicy: partial waveforms apply
    // early and often so the track fills in visibly instead of appearing
    // only when extraction completes.
    // Matches WaveformProgressPublishPolicy (24 publishes / >=0.5s spacing):
    // an apply cap below the publish cap burned full low-res cache builds on
    // publishes the main actor then dropped, and the equal 500ms spacing lost
    // boundary races.
    static let maximumProgressLogCount = WaveformProgressPublishPolicy.maximumPublishCount
    static let minimumElapsedDeltaMilliseconds = 400

    private(set) var requestID: UUID?
    private(set) var loggedProgressCount = 0
    private(set) var lastLoggedElapsedMilliseconds = -2_000

    mutating func reset(for requestID: UUID? = nil) {
        self.requestID = requestID
        loggedProgressCount = 0
        lastLoggedElapsedMilliseconds = -Self.minimumElapsedDeltaMilliseconds
    }

    mutating func shouldRecordProgress(requestID incomingRequestID: UUID, elapsedMilliseconds: Int) -> Bool {
        if requestID != incomingRequestID {
            reset(for: incomingRequestID)
        }
        guard loggedProgressCount < Self.maximumProgressLogCount else {
            return false
        }
        let elapsed = max(0, elapsedMilliseconds)
        guard loggedProgressCount == 0 ||
                elapsed - lastLoggedElapsedMilliseconds >= Self.minimumElapsedDeltaMilliseconds else {
            return false
        }
        loggedProgressCount += 1
        lastLoggedElapsedMilliseconds = elapsed
        return true
    }
}

extension ContentViewModel {

        func applyWaveformLoadProgress(
            requestID: UUID,
            waveform: WaveformPeakResult,
            preparedCache: WaveformLowResolutionCache? = nil,
            elapsedMilliseconds: Int
        ) {
            guard waveformRequestID == requestID,
                  waveformLoadState.isLoading,
                  !waveform.waveform.isEmpty,
                  waveformProgressApplicationState.shouldRecordProgress(
                    requestID: requestID,
                    elapsedMilliseconds: elapsedMilliseconds
                  ) else {
                return
            }
            if waveformPartialReadyUptime == nil {
                waveformPartialReadyUptime = ProcessInfo.processInfo.systemUptime
            }
            resumePendingCutBoundaryWaveformReadinessWaiter()
            logAutomation(
                "waveform_partial_loaded",
                fields: [
                    "filename": .string(videoState.sourceName),
                    "source": .string(videoState.sourceName),
                    "peak_count": .int(waveform.waveform.count),
                    "cache_level_count": .int(preparedCache?.levels.count ?? 0),
                    "duration": .double(waveform.duration),
                    "elapsed_ms": .int(max(0, elapsedMilliseconds)),
                    "state": .string(waveformLoadState.accessibilityValue),
                    "render_applied": .bool(false),
                    "cache_prepared_off_main": .bool(preparedCache != nil),
                    "status": .string("buffered_until_complete")
                ]
            )
        }

        func applyCachedWaveformPreview(
            requestID: UUID,
            waveform: WaveformPeakResult,
            cache: WaveformLowResolutionCache,
            elapsedMilliseconds: Int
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
                    "background_refresh_active": .bool(true),
                    "status": .string("cache_presented")
                ]
            )
        }
}
