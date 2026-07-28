import Foundation
import AVFoundation

extension ContentViewModel {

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
