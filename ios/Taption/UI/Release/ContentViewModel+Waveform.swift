import Foundation
import AVFoundation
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

// MARK: - Extension
extension ContentViewModel {

        func startWaveformLoad(from url: URL, requestID: UUID) {
            deferredWaveformStartTask?.cancel()
            // rev430 atomic D: restore the project-bundled canonical waveform
            // directly BEFORE scheduling any extraction. A valid bundle presents
            // the peaks with zero extractor invocations; a missing/stale/corrupt
            // bundle falls closed to the normal extraction path below.
            if restoreProjectBundledWaveformPeaksIfPossible(url: url, requestID: requestID) {
                return
            }
            let request = WaveformAsyncLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                publishesProgress: false,
                refreshesCachedResult: true
            )
            logAutomation(
                "waveform_load_started",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            let task = waveformLoader(request)
            waveformLoadTask = task
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformLoadResult(result, filename: AutomationLogger.pathTail(url))
                }
            }
        }

        func startWaveformLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            deferredWaveformStartTask?.cancel()
            let resourceBudget = AdaptiveResourceGovernor.shared.currentBudget
            let request = WaveformAsyncAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                // A priority window performs a second decode pass solely to
                // publish a partial waveform. Project load presents only the
                // completed waveform, so one full pass is both faster and stable.
                priorityFrameWindow: nil,
                publishesProgress: false,
                refreshesCachedResult: true
            )
            logAutomation(
                "waveform_load_started",
                fields: [
                    "filename": .string(sourceID),
                    "source": .string("photo_library"),
                    "priority_start_frame": .int(-1),
                    "priority_end_frame": .int(-1),
                    "timeline_total_frames": .int(
                        max(videoState.totalFrames, nleTimelineTotalFrames)
                    ),
                    "analysis_worker_limit": .int(resourceBudget.analysisWorkerCount),
                    "decode_qos": .string(
                        WaveformParallelDecodeResponsivenessPolicy.queueQoSLabel(
                            for: resourceBudget.analysisTaskPriority
                        )
                    ),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            let task = waveformAssetLoader(request)
            waveformLoadTask = task
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformLoadResult(result, filename: sourceID)
                }
            }
        }

        func resolvedWaveformPriorityFrameWindow(
            minimumVisibleSeconds: TimeInterval = 8
        ) -> AudioWaveformExtractor.PriorityFrameWindow? {
            let totalFrames = max(videoState.totalFrames, nleTimelineTotalFrames)
            let fps = videoState.normalizedFPS
            let priorityDuration = max(
                minimumVisibleSeconds,
                editorInterfaceSettings.zoomWindowDurationSeconds * 2
            )
            let priorityFrameCount = FrameTimeQuantizer.frameCount(
                duration: priorityDuration,
                fps: fps
            )
            return AudioWaveformExtractor.priorityFrameWindow(
                centerFrame: videoState.currentFrame,
                totalFrames: totalFrames,
                framesPerSecond: fps,
                windowFrameCount: priorityFrameCount
            )
        }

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

        func cancelWaveformLoad(resetState: Bool) {
            let cancelledSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
                || waveformSpeechRegionCombinedLoadTask != nil
            deferredWaveformStartTask?.cancel()
            deferredWaveformStartTask = nil
            waveformLoadTask?.cancel()
            waveformLoadTask = nil
            waveformSpeechRegionCombinedLoadTask?.cancel()
            waveformSpeechRegionCombinedLoadTask = nil
            waveformProgressApplicationState.reset()
            waveformPartialReadyUptime = nil
            waveformSpeechRegionSession.cancel(resetRequestID: resetState)
            if cancelledSpeechRegionWork {
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
            }
            resetWaveformSpeechRegionDisplayProgress()
            if resetState {
                waveformLoadState = .idle
                waveformSpeechRegionLoadState = .idle
            }
        }


        func beginMediaLoadSession() -> MediaLoadSessionContext {
            let metadataRequestID = UUID()
            self.metadataRequestID = metadataRequestID
            metadataLoadTask?.cancel()
            cancelWaveformLoad(resetState: false)

            let waveformRequestID = UUID()
            self.waveformRequestID = waveformRequestID
            waveformProgressApplicationState.reset(for: waveformRequestID)
            waveformPartialReadyUptime = nil
            let speechRegionRequestID: UUID? = nil

            let priorWaveformPeakCount = waveformPeaks.count
            let priorWaveformCacheLevelCount = waveformCache.levels.count
            let priorSpeechRangeCount = waveformSpeechRanges.count
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: waveformRequestID)
            )
            waveformSpeechRanges = []
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()
            if priorWaveformPeakCount > 0
                || priorWaveformCacheLevelCount > 0
                || priorSpeechRangeCount > 0 {
                logAutomation(
                    "project_open_waveform_surface_cleared",
                    fields: fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(waveformRequestID.uuidString),
                        "prior_waveform_peak_count": .int(priorWaveformPeakCount),
                        "prior_waveform_cache_level_count": .int(priorWaveformCacheLevelCount),
                        "prior_speech_range_count": .int(priorSpeechRangeCount),
                        "status": .string("hidden_until_complete")
                    ], context: currentProjectOpenTraceContext())
                )
            }

            markProjectOpenMediaAttachStartedIfNeeded(
                source: "media_load_session",
                requestID: metadataRequestID
            )
            return MediaLoadSessionContext(
                metadataRequestID: metadataRequestID,
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID
            )
        }

        func scheduleWaveformLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "asset_waveform_schedule",
                requestID: metadataRequestID
            )
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }

        func scheduleProjectOpenWaveformLoadAfterPlayerReady(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID,
            playerItem: AVPlayerItem?
        ) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "project_player_ready_waveform_gate",
                requestID: metadataRequestID
            )
            deferredWaveformStartTask?.cancel()
            markProjectOpenWaveformDeferredStartedIfNeeded(
                requestID: requestID,
                status: "waiting_for_player_ready"
            )
            let gateStartedAt = DispatchTime.now().uptimeNanoseconds
            deferredWaveformStartTask = Task { @MainActor [weak self, weak playerItem] in
                guard let self else { return }
                var releaseReason: String?
                while !Task.isCancelled, self.waveformRequestID == requestID {
                    let status: ProjectOpenWaveformGateStatus
                    if let playerItem {
                        switch playerItem.status {
                        case .readyToPlay:
                            status = .playerReady
                        case .failed:
                            status = .playerFailed
                        case .unknown:
                            status = .waitingForPlayer
                        @unknown default:
                            status = .waitingForPlayer
                        }
                    } else {
                        status = .playerUnavailable
                    }
                    let elapsed = DispatchTime.now().uptimeNanoseconds - gateStartedAt
                    if let reason = ProjectOpenWaveformGatePolicy.releaseReason(
                        status: status,
                        elapsedNanoseconds: elapsed
                    ) {
                        releaseReason = reason
                        break
                    }
                    try? await Task.sleep(
                        nanoseconds: ProjectOpenWaveformGatePolicy.pollIntervalNanoseconds
                    )
                }
                guard !Task.isCancelled,
                      self.waveformRequestID == requestID,
                      let releaseReason else {
                    return
                }
                if releaseReason == "player_ready" {
                    try? await Task.sleep(
                        nanoseconds: ProjectOpenWaveformGatePolicy.postPlayerReadySettleNanoseconds
                    )
                }
                await BackgroundAnalysisInteractionGate.shared
                    .waitUntilInteractionHasBeenIdle(
                        forNanoseconds:
                            ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
                    )
                guard !Task.isCancelled, self.waveformRequestID == requestID else { return }
                let elapsedMS = Int(
                    (DispatchTime.now().uptimeNanoseconds - gateStartedAt) / 1_000_000
                )
                self.deferredWaveformStartTask = nil
                self.logAutomation(
                    "project_open_waveform_background_gate_released",
                    fields: self.fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(requestID.uuidString),
                        "release_reason": .string(releaseReason),
                        "wait_elapsed_ms": .int(elapsedMS),
                        "task_priority": .string("utility"),
                        "status": .string("background_start")
                    ], context: self.currentProjectOpenTraceContext())
                )
                self.startWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }


        func scheduleWaveformLoad(from url: URL, requestID: UUID) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "file_waveform_schedule",
                requestID: metadataRequestID
            )
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(from: url, requestID: requestID)
            }
        }

        func scheduleDeferredWaveformStart(
            requestID: UUID,
            operation: @escaping @MainActor () -> Void
        ) {
            deferredWaveformStartTask?.cancel()
            let delay = VideoPreviewPerformancePolicy.deferredWaveformLoadDelayNanoseconds
            markProjectOpenWaveformDeferredStartedIfNeeded(
                requestID: requestID,
                delayNanoseconds: delay
            )
            if delay == 0 {
                operation()
                return
            }
            deferredWaveformStartTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                await MainActor.run {
                    guard let self, self.waveformRequestID == requestID else { return }
                    operation()
                }
            }
        }

}
