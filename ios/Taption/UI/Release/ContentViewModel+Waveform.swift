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

        func startWaveformSpeechRegionLoad(from url: URL, requestID: UUID) {
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            handleWaveformSpeechRegionLoadTask(
                speechRegionLoader(request),
                filename: AutomationLogger.pathTail(url)
            )
        }

        func startWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "filename": .string(sourceID),
                    "source": .string("photo_library"),
                    "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            handleWaveformSpeechRegionLoadTask(
                speechRegionAssetLoader(request),
                filename: sourceID
            )
        }

        func startCombinedWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            waveformRequestID: UUID,
            speechRegionRequestID: UUID
        ) {
            deferredWaveformStartTask?.cancel()
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionCombinedAssetLoadRequest(
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            // Remember the exact resolved cache key so a later project save can
            // export this analysis as a project VAD asset (restored on open).
            waveformVADProjectAssetResolvedCacheKey =
                WaveformSpeechRegionCombinedAsyncLoader.resolvedCacheKey(for: request)
            // Ordering-safe restore chokepoint: seed the disk cache from the
            // project VAD asset (if any) BEFORE the combined loader consults it,
            // regardless of where the open flow set `loadedAISSProjectURL`.
            if let projectURL = loadedAISSProjectURL {
                AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL)
            }
            let commonFields: [String: AutomationLogValue] = [
                "filename": .string(sourceID),
                "source": .string("nle_multisource_composition"),
                "load_mode": .string("combined_waveform_speech_region"),
                "cache_key": .string(cacheKey ?? ""),
                "cache_key_length": .int(cacheKey?.count ?? 0),
                "waveform_request_id": .string(waveformRequestID.uuidString),
                "speech_region_request_id": .string(speechRegionRequestID.uuidString),
                "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                "status": .string("loading"),
                "async": .bool(true)
            ]
            logAutomation("waveform_load_started", fields: commonFields)
            logAutomation("waveform_speech_region_load_started", fields: commonFields)
            let task = waveformSpeechRegionCombinedAssetLoader(request)
            waveformSpeechRegionCombinedLoadTask = task
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyCombinedWaveformSpeechRegionLoadResult(result, filename: sourceID)
                }
            }
        }

        func handleWaveformSpeechRegionLoadTask(
            _ task: Task<WaveformSpeechRegionLoadResult, Never>,
            filename: String
        ) {
            waveformSpeechRegionSession.replaceLoadTask(task)
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformSpeechRegionLoadResult(result, filename: filename)
                }
            }
        }

        func applyWaveformSpeechRegionLoadResult(_ result: WaveformSpeechRegionLoadResult, filename: String) {
            guard waveformSpeechRegionSession.finishRequest(result.requestID) else {
                return
            }
            if result.isCancelled {
                waveformSpeechRegionLoadState = .cancelled(requestID: result.requestID)
                resetWaveformSpeechRegionDisplayProgress()
                logAutomation(
                    "waveform_speech_region_load_cancelled",
                    fields: [
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "status": .string("cancelled")
                    ]
                )
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
                return
            }

            let rawRanges = result.extraction.speechRanges
            waveformSpeechRanges = snapAndMergeSpeechRanges(from: rawRanges, fps: videoState.normalizedFPS)
            waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
                ? .empty(requestID: result.requestID, detectorLabel: result.extraction.detectorLabel)
                : .loaded(
                    requestID: result.requestID,
                    rangeCount: waveformSpeechRanges.count,
                    detectorLabel: result.extraction.detectorLabel
                )
            finishWaveformSpeechRegionDisplayProgress(requestID: result.requestID)
            WaveformTimelineCoverageDiagnostics.record(
                reason: "vad_loaded",
                peaks: waveformPeaks,
                cache: waveformCache,
                totalFrames: videoState.totalFrames,
                fps: videoState.normalizedFPS,
                speechRanges: waveformSpeechRanges
            )
            logAutomation(
                "waveform_speech_region_loaded",
                fields: [
                    "filename": .string(filename),
                    "range_count": .int(waveformSpeechRanges.count),
                    "duration": .double(result.extraction.duration),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "detector_label": .string(result.extraction.detectorLabel),
                    "detector_source": .string(result.extraction.detectorSource),
                    "failure": .string(result.extraction.failureDescription ?? ""),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                    "status": .string(waveformSpeechRanges.isEmpty ? "empty" : "ok")
                ]
            )
            ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: true)
        }

        func applyCombinedWaveformSpeechRegionLoadResult(
            _ result: WaveformSpeechRegionCombinedLoadResult,
            filename: String
        ) {
            let currentWaveform = waveformRequestID == result.waveform.requestID
            let currentSpeechRegion = waveformSpeechRegionSession.matches(result.speechRegion.requestID)
            guard currentWaveform || currentSpeechRegion else {
                waveformSpeechRegionCombinedLoadTask = nil
                return
            }
            waveformSpeechRegionCombinedLoadTask = nil
            if currentWaveform {
                applyWaveformLoadResult(result.waveform, filename: filename)
            }
            if currentSpeechRegion {
                applyWaveformSpeechRegionLoadResult(result.speechRegion, filename: filename)
            }
            logAutomation(
                "nle_multisource_waveform_vad_combined_load_completed",
                fields: [
                    "filename": .string(filename),
                    "source": .string("nle_multisource_composition"),
                    "load_mode": .string("combined_waveform_speech_region"),
                    "waveform_request_id": .string(result.waveform.requestID.uuidString),
                    "speech_region_request_id": .string(result.speechRegion.requestID.uuidString),
                    "waveform_elapsed_ms": .int(result.waveform.elapsedMilliseconds),
                    "speech_region_elapsed_ms": .int(result.speechRegion.elapsedMilliseconds),
                    "peak_count": .int(result.waveform.waveform.waveform.count),
                    "range_count": .int(result.speechRegion.extraction.speechRanges.count),
                    "detector_source": .string(result.speechRegion.extraction.detectorSource),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "waveform_cache_hit": .bool(result.waveform.cacheHit),
                    "waveform_cache_source": .string(result.waveform.cacheSource),
                    "speech_region_cache_hit": .bool(result.speechRegion.cacheHit),
                    "speech_region_cache_source": .string(result.speechRegion.cacheSource),
                    "used_combined_reader": .bool(result.usedCombinedReader),
                    "cancelled_waveform": .bool(result.waveform.isCancelled),
                    "cancelled_speech_region": .bool(result.speechRegion.isCancelled),
                    "status": .string(result.waveform.isCancelled || result.speechRegion.isCancelled ? "cancelled" : "ok")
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

        func beginNLEMultisourceWaveformPlaceholder(
            reason: String,
            clipCount: Int,
            preservesExistingWaveform: Bool = false
        ) {
            cancelWaveformLoad(resetState: false)
            if preservesExistingWaveform,
               !waveformPresentationStore.state.peaks.isEmpty,
               case .loaded = waveformPresentationStore.state.loadState {
                logAutomation(
                    "nle_multisource_waveform_placeholder_skipped",
                    fields: [
                        "reason": .string(reason),
                        "clip_count": .int(clipCount),
                        "peak_count": .int(waveformPresentationStore.state.peaks.count),
                        "status": .string("reused_existing_peaks")
                    ]
                )
                return
            }
            let requestID = UUID()
            waveformRequestID = requestID
            waveformProgressApplicationState.reset(for: requestID)
            waveformPartialReadyUptime = nil
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: requestID)
            )
            resetWaveformSpeechRegionDisplayProgress()
            logAutomation(
                "nle_multisource_waveform_placeholder_started",
                fields: [
                    "reason": .string(reason),
                    "clip_count": .int(clipCount),
                    "waveform_request_id": .string(requestID.uuidString),
                    "timeline_total_frames": .int(max(videoState.totalFrames, nleTimelineTotalFrames)),
                    "status": .string("fallback_visible")
                ]
            )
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

        /// A restored multi-clip project first prepares the exact composition
        /// used for playback. Keep its full-media waveform decode behind the
        /// player-ready and interaction gates so the compact subtitle/clip
        /// indexes already resident in memory own the first drag.
        func scheduleNLEMultisourceWaveformReloadAfterPlayerReady(
            reason: String,
            cacheKey: String?,
            asset: AVAsset,
            preservesExistingSpeechRanges: Bool,
            preservesExistingWaveform: Bool,
            generation: Int,
            projectOpenTraceContext: ProjectOpenTraceContext?
        ) {
            deferredWaveformStartTask?.cancel()
            let placeholderRequestID = waveformRequestID
            let playerItem = player?.currentItem
            let gateStartedAt = DispatchTime.now().uptimeNanoseconds
            logAutomation(
                "nle_multisource_waveform_reload_deferred",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "waveform_request_id": .string(placeholderRequestID.uuidString),
                    "cache_key": .string(cacheKey ?? ""),
                    "task_priority": .string("utility"),
                    "status": .string("waiting_for_player_ready_and_interaction_idle")
                ], context: projectOpenTraceContext)
            )

            deferredWaveformStartTask = Task { @MainActor [weak self, weak playerItem] in
                guard let self else { return }
                var releaseReason: String?
                while !Task.isCancelled,
                      self.waveformRequestID == placeholderRequestID,
                      self.nleMultisourceCompositionGeneration == generation {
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
                      self.waveformRequestID == placeholderRequestID,
                      self.nleMultisourceCompositionGeneration == generation,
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
                guard !Task.isCancelled,
                      self.waveformRequestID == placeholderRequestID,
                      self.nleMultisourceCompositionGeneration == generation,
                      self.player?.currentItem === playerItem else {
                    return
                }

                let elapsedMS = Int(
                    (DispatchTime.now().uptimeNanoseconds - gateStartedAt) / 1_000_000
                )
                self.logAutomation(
                    "nle_multisource_waveform_background_gate_released",
                    fields: self.fieldsWithProjectOpenTrace([
                        "reason": .string(reason),
                        "generation": .int(generation),
                        "release_reason": .string(releaseReason),
                        "wait_elapsed_ms": .int(elapsedMS),
                        "interaction_active": .bool(
                            BackgroundAnalysisInteractionGate.shared.isInteractionActive
                        ),
                        "status": .string("project_cache_restore_or_extraction_start")
                    ], context: projectOpenTraceContext)
                )

                // The exact project cache can contain more than 160k peaks.
                // Reading, hashing, decoding and building its multi-resolution
                // render cache used to happen synchronously during project open,
                // blocking UIKit before the owner's first drag. Do every costly
                // step on a detached utility executor, then re-check interaction
                // idleness and request identity before the sub-millisecond apply.
                if let projectURL = self.loadedAISSProjectURL,
                   let cacheKey,
                   !cacheKey.isEmpty {
                    let sourceID = self.loadedMediaRuntimeOverrides?.waveformSourceID
                        ?? "nle_multisource_composition"
                    let durationHint = self.videoState.duration > 0
                        ? self.videoState.duration
                        : nil
                    let fps = self.videoState.fps
                    self.logAutomation(
                        "project_waveform_peak_asset_restore_started",
                        fields: self.fieldsWithProjectOpenTrace([
                            "project": .string(projectURL.lastPathComponent),
                            "filename": .string(sourceID),
                            "fingerprint_digest": .string(
                                AISSProjectWaveformPeakAssetStore.fingerprintDigest(cacheKey)
                            ),
                            "fingerprint_length": .int(cacheKey.count),
                            "task_priority": .string("utility"),
                            "status": .string("background_prepare")
                        ], context: projectOpenTraceContext)
                    )
                    let preparation = await Self.prepareProjectBundledWaveformRestore(
                        projectURL: projectURL,
                        fingerprint: cacheKey,
                        sourceID: sourceID,
                        requestID: placeholderRequestID,
                        durationHint: durationHint,
                        fps: fps
                    )
                    await BackgroundAnalysisInteractionGate.shared
                        .waitUntilInteractionHasBeenIdle(
                            forNanoseconds:
                                ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
                        )
                    guard !Task.isCancelled,
                          self.waveformRequestID == placeholderRequestID,
                          self.nleMultisourceCompositionGeneration == generation,
                          self.player?.currentItem === playerItem,
                          self.loadedAISSProjectURL?.standardizedFileURL
                            == projectURL.standardizedFileURL,
                          self.loadedMediaRuntimeOverrides?.waveformCacheKey == cacheKey else {
                        return
                    }

                    let commonFields: [String: AutomationLogValue] = [
                        "project": .string(projectURL.lastPathComponent),
                        "filename": .string(sourceID),
                        "fingerprint_digest": .string(
                            AISSProjectWaveformPeakAssetStore.fingerprintDigest(cacheKey)
                        ),
                        "fingerprint_length": .int(cacheKey.count)
                    ]
                    switch preparation {
                    case .restored(
                        let result,
                        let peakCount,
                        let restoreElapsedMilliseconds
                    ):
                        let applyStartedAt = ProcessInfo.processInfo.systemUptime
                        self.applyWaveformLoadResult(result, filename: sourceID)
                        // Timeline presentation can complete immediately. The
                        // producer assets are only needed by a later trim, so
                        // hydrate them without extending project-open latency.
                        self.scheduleProjectBundledSourceWaveformPeakRestore(
                            projectURL: projectURL
                        )
                        let applyElapsedMilliseconds = Int(
                            max(
                                0,
                                ProcessInfo.processInfo.systemUptime - applyStartedAt
                            ) * 1_000
                        )
                        self.deferredWaveformStartTask = nil
                        self.logAutomation(
                            "project_waveform_peak_asset_restored",
                            fields: self.fieldsWithProjectOpenTrace(
                                commonFields.merging([
                                    "peak_count": .int(peakCount),
                                    "restore_background_elapsed_ms":
                                        .int(restoreElapsedMilliseconds),
                                    "main_actor_apply_elapsed_ms":
                                        .int(applyElapsedMilliseconds),
                                    "extraction_scheduled": .bool(false),
                                    "status": .string("ok")
                                ]) { _, new in new },
                                context: projectOpenTraceContext
                            )
                        )
                        return
                    case .miss(let reason, let restoreElapsedMilliseconds):
                        if reason == "cancelled" {
                            return
                        }
                        // A missing/stale timeline asset can still be assembled
                        // entirely from the project's full-source peak assets.
                        // The old fire-and-forget restore raced the extraction
                        // fallback: source hydration finished seconds later,
                        // after a redundant 24 s composition decode had already
                        // started. Await detached I/O here, then let the normal
                        // reload path try its in-memory derived assembly first.
                        await self.restoreProjectBundledSourceWaveformPeaksIfAvailable(
                            projectURL: projectURL
                        )
                        guard !Task.isCancelled,
                              self.waveformRequestID == placeholderRequestID,
                              self.nleMultisourceCompositionGeneration == generation,
                              self.player?.currentItem === playerItem,
                              self.loadedAISSProjectURL?.standardizedFileURL
                                == projectURL.standardizedFileURL,
                              self.loadedMediaRuntimeOverrides?.waveformCacheKey
                                == cacheKey else {
                            return
                        }
                        if reason != "manifest_missing" {
                            self.logAutomation(
                                "project_waveform_peak_asset_fallback",
                                fields: self.fieldsWithProjectOpenTrace(
                                    commonFields.merging([
                                        "reason": .string(reason),
                                        "restore_background_elapsed_ms":
                                            .int(restoreElapsedMilliseconds),
                                        "status": .string(
                                            "source_restore_then_derived_assembly"
                                        )
                                    ]) { _, new in new },
                                    context: projectOpenTraceContext
                                )
                            )
                        }
                    }
                }

                self.deferredWaveformStartTask = nil
                self.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
                    reason: reason,
                    cacheKey: cacheKey,
                    assetOverride: asset,
                    preservesExistingSpeechRanges: preservesExistingSpeechRanges,
                    preservesExistingWaveform: preservesExistingWaveform
                )
            }
        }

        func scheduleWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason = .mediaOpen
        ) {
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
            scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
                self?.startWaveformSpeechRegionLoad(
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

        func scheduleWaveformSpeechRegionLoad(
            from url: URL,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason = .mediaOpen
        ) {
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
            scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
                self?.startWaveformSpeechRegionLoad(from: url, requestID: requestID)
            }
        }

        func scheduleDeferredWaveformSpeechRegionStart(
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason,
            operation: @escaping @MainActor () -> Void
        ) {
            waveformSpeechRegionSession.replaceDeferredStartTask(nil)
            let delay: UInt64
            switch reason {
            case .mediaOpen:
                delay = VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds
            case .settingsChange:
                delay = 80_000_000
            case .recognitionPreflight:
                delay = 0
            }
            if delay == 0 {
                operation()
                return
            }
            waveformSpeechRegionSession.replaceDeferredStartTask(Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                await MainActor.run {
                    guard let self, self.waveformSpeechRegionSession.matches(requestID) else { return }
                    operation()
                }
            })
        }

        func reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: String,
            cacheKey: String?,
            assetOverride: AVAsset? = nil,
            preservesExistingSpeechRanges: Bool = false,
            preservesExistingWaveform: Bool = false,
            allowsFullSourceRecovery: Bool = true
        ) {
            guard let runtimeOverrides = loadedMediaRuntimeOverrides,
                  runtimeOverrides.prefersPlayerAssetWaveformReload,
                  let asset = assetOverride ?? player?.currentItem?.asset,
                  let sourceID = runtimeOverrides.waveformSourceID else {
                logAutomation(
                    "nle_multisource_waveform_reload_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("missing_player_asset_or_runtime_override")
                    ]
                )
                return
            }

            // Same-source edits (clip split) do NOT change the audio at any timeline
            // position — the timeline duration and every sample stay byte-identical,
            // only a cut point is inserted. When peaks are already resident we reuse
            // them instead of dropping to `[]` and re-decoding the full asset (~11.5s
            // on a 28-min clip). Only splitNLEClip passes preservesExistingWaveform;
            // any topology change that alters audio (trim/ripple/reorder/multi-source
            // append) leaves it false and forces the full reload below.
            if preservesExistingWaveform,
               !waveformPresentationStore.state.peaks.isEmpty,
               case .loaded = waveformPresentationStore.state.loadState {
                // `loadedMediaRuntimeOverrides.waveformCacheKey` was already set to
                // the new composition key by the rebuild completion before this call,
                // so the resident peaks are correctly re-keyed — we just keep them.
                logAutomation(
                    "nle_multisource_waveform_reload_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("reused_existing_peaks"),
                        "source_id": .string(sourceID),
                        "cache_key": .string(cacheKey ?? ""),
                        "peak_count": .int(waveformPresentationStore.state.peaks.count)
                    ]
                )
                return
            }

            // Producer model: peaks belong to the source, the timeline only
            // holds in/out. Before paying for another full composition decode,
            // try to re-slice the resident source peaks. Pure array work — the
            // trim that used to cost ~33 s becomes a few milliseconds.
            if applyDerivedNLEWaveformFromSourcePeaksIfPossible(
                reason: reason,
                cacheKey: cacheKey,
                sourceID: sourceID,
                preservesExistingSpeechRanges: preservesExistingSpeechRanges
            ) {
                return
            }

            // A coverage-shaped assembly failure (an extend into source media
            // the producer store has never observed) is served by filling the
            // producer — bundle restore or ONE whole-source decode — instead of
            // re-decoding the composition on every such edit. Non-coverage
            // failures return false here and keep the extraction below.
            if allowsFullSourceRecovery,
               attemptNLEFullSourceWaveformRecovery(
                   reason: reason,
                   cacheKey: cacheKey,
                   sourceID: sourceID,
                   preservesExistingSpeechRanges: preservesExistingSpeechRanges
               ) {
                return
            }

            let preservedSpeechRanges = waveformSpeechRanges
            cancelWaveformLoad(resetState: false)
            let waveformRequestID = UUID()
            self.waveformRequestID = waveformRequestID
            waveformProgressApplicationState.reset(for: waveformRequestID)
            waveformPartialReadyUptime = nil
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: waveformRequestID)
            )
            let speechRegionRequestID: UUID? = nil
            if preservesExistingSpeechRanges {
                waveformSpeechRanges = preservedSpeechRanges
                waveformSpeechRegionLoadState = preservedSpeechRanges.isEmpty
                    ? .idle
                    : .loaded(
                        requestID: UUID(),
                        rangeCount: preservedSpeechRanges.count,
                        detectorLabel: "Reused VAD"
                    )
            } else {
                waveformSpeechRanges = []
                waveformSpeechRegionLoadState = speechRegionRequestID.map { .loading(requestID: $0, progress: 0.0) } ?? .idle
            }
            resetWaveformSpeechRegionDisplayProgress()

            logAutomation(
                "nle_multisource_waveform_reload_requested",
                fields: [
                    "reason": .string(reason),
                    "waveform_request_id": .string(waveformRequestID.uuidString),
                    "speech_region_request_id": .string(speechRegionRequestID?.uuidString ?? ""),
                    "source_id": .string(sourceID),
                    "cache_key": .string(cacheKey ?? ""),
                    "cache_key_length": .int(cacheKey?.count ?? 0),
                    "vad_enabled": .bool(speechRegionRequestID != nil),
                    "vad_reused": .bool(preservesExistingSpeechRanges),
                    "speech_range_count": .int(waveformSpeechRanges.count),
                    "load_mode": .string(
                        preservesExistingSpeechRanges
                            ? "waveform_only_preserving_speech_region"
                            : (speechRegionRequestID == nil ? "waveform_only" : "combined_waveform_speech_region")
                    ),
                    "status": .string("starting_on_composition")
                ]
            )
            if let speechRegionRequestID {
                waveformSpeechRegionLoadState = .loading(requestID: speechRegionRequestID, progress: 0.0)
                beginWaveformSpeechRegionDisplayProgress(requestID: speechRegionRequestID)
                scheduleDeferredWaveformStart(requestID: waveformRequestID) { [weak self] in
                    self?.startCombinedWaveformSpeechRegionLoad(
                        from: asset,
                        sourceID: sourceID,
                        cacheKey: cacheKey,
                        waveformRequestID: waveformRequestID,
                        speechRegionRequestID: speechRegionRequestID
                    )
                }
            } else {
                scheduleWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: waveformRequestID
                )
            }
        }

        func updateSpeechRegionLoadProgress(requestID: UUID, progress: Double) {
            guard case .loading(let currentRequestID, _) = waveformSpeechRegionLoadState,
                  currentRequestID == requestID else { return }
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: progress)
            ContinuedAnalysisTaskCoordinator.shared.update(.vad, progress: progress)
        }

        func beginWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgress = 0
            waveformSpeechRegionDisplayProgressTask = Task { @MainActor [weak self] in
                guard let self else { return }
                var displayed = 0.0
                while !Task.isCancelled {
                    guard case .loading(let currentRequestID, let realProgress) = self.waveformSpeechRegionLoadState,
                          currentRequestID == requestID else {
                        return
                    }
                    let clampedRealProgress = min(0.95, max(0, realProgress))
                    let syntheticProgress = min(0.95, displayed + 0.008)
                    let targetProgress = max(0.02, clampedRealProgress, syntheticProgress)
                    let easedProgress = displayed + max(0.003, (targetProgress - displayed) * 0.32)
                    displayed = min(0.95, max(displayed, easedProgress))
                    self.waveformSpeechRegionDisplayProgress = displayed
                    try? await Task.sleep(nanoseconds: 80_000_000)
                }
            }
        }

        func finishWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let startProgress = min(1, max(0, self.waveformSpeechRegionDisplayProgress))
                for step in 1...6 {
                    guard !Task.isCancelled else { return }
                    let fraction = Double(step) / 6.0
                    self.waveformSpeechRegionDisplayProgress = startProgress + ((1 - startProgress) * fraction)
                    try? await Task.sleep(nanoseconds: 45_000_000)
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled else { return }
                self.waveformSpeechRegionDisplayProgress = 0
                self.waveformSpeechRegionDisplayProgressTask = nil
            }
        }

        func resetWaveformSpeechRegionDisplayProgress() {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = nil
            waveformSpeechRegionDisplayProgress = 0
        }

        func snapAndMergeSpeechRanges(from rawRanges: [WaveformSpeechRange], fps: Double) -> [WaveformSpeechRange] {
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            let snapped = rawRanges.map { range -> WaveformSpeechRange in
                let startFrame = FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest)
                let endFrame = max(startFrame + 1, FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest))
                return WaveformSpeechRange(
                    start: FrameClockSync.time(for: startFrame, fps: normalizedFPS),
                    end: FrameClockSync.time(for: endFrame, fps: normalizedFPS)
                )
            }

            let sorted = snapped.sorted { $0.start < $1.start }
            guard var current = sorted.first else {
                return []
            }

            var merged: [WaveformSpeechRange] = []
            merged.reserveCapacity(sorted.count)

            for range in sorted.dropFirst() {
                if range.start <= current.end {
                    current = WaveformSpeechRange(start: current.start, end: max(current.end, range.end))
                } else {
                    merged.append(current)
                    current = range
                }
            }
            merged.append(current)
            return merged
        }

        func snapSpeechRangesToFPS(_ fps: Double) {
            waveformSpeechRanges = snapAndMergeSpeechRanges(from: waveformSpeechRanges, fps: fps)
        }
}
