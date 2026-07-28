import Foundation
import os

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

        func applyWaveformLoadResult(_ result: WaveformAsyncLoadResult, filename: String) {
            let applyStartedUptime = ProcessInfo.processInfo.systemUptime
            let applySignpost = PerfSignpost.waveformSignposter.beginAnimationInterval(
                PerfSignpost.WaveformPhase.loadApply.signpostName
            )
            defer {
                PerfSignpost.waveformSignposter.endInterval(
                    PerfSignpost.WaveformPhase.loadApply.signpostName,
                    applySignpost
                )
            }
            guard waveformRequestID == result.requestID else {
                return
            }
            waveformLoadTask = nil
            waveformProgressApplicationState.reset(for: result.requestID)
            if result.isCancelled {
                waveformLoadState = .cancelled(requestID: result.requestID)
                logAutomation(
                    "waveform_load_cancelled",
                    fields: [
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "status": .string("cancelled")
                    ]
                )
                return
            }

            let resolvedWaveformPeaks = result.waveform.waveform
            // FrameClockSync deliberately represents an unknown/zero-duration
            // media placeholder as one frame. Do not let that synthetic 1/fps
            // duration overwrite the extractor's real fallback duration.
            let hasResolvedVideoDuration = videoState.totalFrames > 1
            let resolvedWaveformCache = result.cache.updatingDescriptor(
                duration: hasResolvedVideoDuration
                    ? videoState.durationFrameTime
                    : result.cache.descriptor.duration,
                fps: videoState.fps,
                sourceID: result.cache.descriptor.sourceID
            )
            let resolvedWaveformLoadState: WaveformLoadState = resolvedWaveformPeaks.isEmpty
                ? .empty(requestID: result.requestID)
                : .loaded(
                    requestID: result.requestID,
                    peakCount: resolvedWaveformPeaks.count,
                    cacheLevelCount: resolvedWaveformCache.levels.count
                )
            waveformPresentationStore.replace(
                peaks: resolvedWaveformPeaks,
                cache: resolvedWaveformCache,
                loadState: resolvedWaveformLoadState
            )
            resumePendingCutBoundaryWaveformReadinessWaiter()
            let mainActorApplyElapsedMS = max(
                0,
                (ProcessInfo.processInfo.systemUptime - applyStartedUptime) * 1_000
            )
            WaveformTimelineCoverageDiagnostics.record(
                reason: "waveform_loaded",
                peaks: resolvedWaveformPeaks,
                cache: resolvedWaveformCache,
                totalFrames: videoState.totalFrames,
                fps: videoState.normalizedFPS,
                speechRanges: waveformSpeechRanges
            )
            logAutomation(
                "waveform_loaded",
                fields: [
                    "filename": .string(filename),
                    "peak_count": .int(waveformPeaks.count),
                    "source_peak_count": .int(result.waveform.waveform.count),
                    "cache_level_count": .int(waveformCache.levels.count),
                    "duration": .double(waveformCache.descriptor.duration),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "main_actor_apply_elapsed_ms": .double(
                        (mainActorApplyElapsedMS * 100).rounded() / 100
                    ),
                    "async": .bool(true),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "state": .string(waveformLoadState.accessibilityValue),
                    "status": .string(result.waveform.waveform.isEmpty ? "empty" : "ok")
                ]
            )
            // Promote the timeline waveform into source ("producer") domain so
            // the next trim re-slices instead of re-decoding.
            promoteWaveformPeaksToSourceDomainIfPossible(result: result, filename: filename)
            if !resolvedWaveformPeaks.isEmpty,
               result.cacheSource != "project_bundle" {
                scheduleProjectBundledWaveformPeakSaveAfterLoad(
                    peaks: resolvedWaveformPeaks,
                    duration: resolvedWaveformCache.descriptor.duration,
                    filename: filename
                )
            }
            if waveformLoadState.usesFallbackTimeline {
                logAutomation(
                    "waveform_fallback_enabled",
                    fields: [
                        "filename": .string(filename),
                        "duration": .double(waveformCache.descriptor.duration),
                        "total_frames": .int(videoState.totalFrames),
                        "fps": .double(videoState.fps),
                        "status": .string("active")
                    ]
                )
            }
        }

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
