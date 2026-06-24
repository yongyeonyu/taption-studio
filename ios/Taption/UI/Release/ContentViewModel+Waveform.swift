import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        func reloadWaveformSpeechRegionsForCurrentMedia() {
            reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        }

        func reloadWaveformSpeechRegionsForCurrentMedia(reason: WaveformSpeechRegionReloadReason) {
            cancelPendingWaveformSpeechRegionApply()
            waveformSpeechRanges = []
            if !editorInterfaceSettings.waveformVADEnabled {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                waveformSpeechRegionLoadState = .idle
                resetWaveformSpeechRegionDisplayProgress()
                return
            }

            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
                scheduleWaveformSpeechRegionLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: runtimeOverrides.waveformCacheKey,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            if let selectedVideoURL {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
                scheduleWaveformSpeechRegionLoad(
                    from: selectedVideoURL,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            guard let asset = player?.currentItem?.asset else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                return
            }

            let requestID = waveformSpeechRegionSession.beginRequest()
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            let sourceID = selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            scheduleWaveformSpeechRegionLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: selectedPhotoLibraryVideoIdentifier,
                requestID: requestID,
                reason: reason
            )
        }

        func startWaveformLoad(from url: URL, requestID: UUID) {
            deferredWaveformStartTask?.cancel()
            let request = WaveformAsyncLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps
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
            let request = WaveformAsyncAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps
            )
            logAutomation(
                "waveform_load_started",
                fields: [
                    "filename": .string(sourceID),
                    "source": .string("photo_library"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            let task = WaveformAsyncLoader.load(request: request)
            waveformLoadTask = task
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformLoadResult(result, filename: sourceID)
                }
            }
        }

        func applyWaveformLoadResult(_ result: WaveformAsyncLoadResult, filename: String) {
            guard waveformRequestID == result.requestID else {
                return
            }
            waveformLoadTask = nil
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

            waveformPeaks = result.waveform.waveform
            waveformCache = result.cache.updatingDescriptor(
                duration: videoState.durationFrameTime > 0 ? videoState.durationFrameTime : result.cache.descriptor.duration,
                fps: videoState.fps,
                sourceID: result.cache.descriptor.sourceID
            )
            waveformLoadState = waveformPeaks.isEmpty
                ? .empty(requestID: result.requestID)
                : .loaded(
                    requestID: result.requestID,
                    peakCount: waveformPeaks.count,
                    cacheLevelCount: waveformCache.levels.count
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
                    "async": .bool(true),
                    "state": .string(waveformLoadState.accessibilityValue),
                    "status": .string(result.waveform.waveform.isEmpty ? "empty" : "ok")
                ]
            )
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
            startPendingWaveformSpeechRegionLoadAfterWaveform(requestID: result.requestID)
        }

        func startWaveformSpeechRegionLoad(from url: URL, requestID: UUID) {
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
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
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "filename": .string(sourceID),
                    "source": .string("photo_library"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            handleWaveformSpeechRegionLoadTask(
                speechRegionAssetLoader(request),
                filename: sourceID
            )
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
                commitWaveformSpeechRegionLoadResult(result, filename: filename)
                return
            }

            if shouldDeferWaveformSpeechRegionApplyDuringPlayback {
                deferWaveformSpeechRegionApply(result, filename: filename)
                return
            }

            commitWaveformSpeechRegionLoadResult(result, filename: filename)
        }

        private var shouldDeferWaveformSpeechRegionStartDuringPlayback: Bool {
            isPlaying && TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation
        }

        private var shouldDeferWaveformSpeechRegionApplyDuringPlayback: Bool {
            isPlaying && TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation
        }

        func deferWaveformSpeechRegionApply(
            _ result: WaveformSpeechRegionLoadResult,
            filename: String
        ) {
            pendingWaveformSpeechRegionApply = PendingWaveformSpeechRegionApply(
                result: result,
                filename: filename
            )
            logAutomation(
                "waveform_speech_region_apply_deferred",
                fields: [
                    "filename": .string(filename),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "is_playing": .bool(isPlaying),
                    "status": .string("waiting_for_playback_idle")
                ]
            )
            schedulePendingWaveformSpeechRegionApplyCheck()
        }

        func schedulePendingWaveformSpeechRegionApplyCheck() {
            pendingWaveformSpeechRegionApplyTask?.cancel()
            pendingWaveformSpeechRegionApplyTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 500_000_000)
                self?.applyPendingWaveformSpeechRegionResultIfPossible(reason: "idle_check")
            }
        }

        func applyPendingWaveformSpeechRegionResultIfPossible(reason: String) {
            guard let pending = pendingWaveformSpeechRegionApply else { return }
            guard waveformSpeechRegionSession.matches(pending.result.requestID) else {
                cancelPendingWaveformSpeechRegionApply()
                return
            }
            guard !shouldDeferWaveformSpeechRegionApplyDuringPlayback else {
                schedulePendingWaveformSpeechRegionApplyCheck()
                return
            }
            pendingWaveformSpeechRegionApply = nil
            pendingWaveformSpeechRegionApplyTask?.cancel()
            pendingWaveformSpeechRegionApplyTask = nil
            logAutomation(
                "waveform_speech_region_apply_released",
                fields: [
                    "filename": .string(pending.filename),
                    "reason": .string(reason),
                    "status": .string("applying")
                ]
            )
            commitWaveformSpeechRegionLoadResult(pending.result, filename: pending.filename)
        }

        func cancelPendingWaveformSpeechRegionApply() {
            pendingWaveformSpeechRegionApplyTask?.cancel()
            pendingWaveformSpeechRegionApplyTask = nil
            pendingWaveformSpeechRegionApply = nil
        }

        func commitWaveformSpeechRegionLoadResult(
            _ result: WaveformSpeechRegionLoadResult,
            filename: String
        ) {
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
            logAutomation(
                "waveform_speech_region_loaded",
                fields: [
                    "filename": .string(filename),
                    "range_count": .int(waveformSpeechRanges.count),
                    "duration": .double(result.extraction.duration),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "detector_label": .string(result.extraction.detectorLabel),
                    "detector_source": .string(result.extraction.detectorSource),
                    "state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                    "status": .string(waveformSpeechRanges.isEmpty ? "empty" : "ok")
                ]
            )
        }

        func cancelWaveformLoad(resetState: Bool) {
            deferredWaveformStartTask?.cancel()
            deferredWaveformStartTask = nil
            pendingWaveformSpeechRegionStart = nil
            cancelPendingWaveformSpeechRegionApply()
            waveformLoadTask?.cancel()
            waveformLoadTask = nil
            waveformSpeechRegionSession.cancel(resetRequestID: resetState)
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
            let speechRegionRequestID: UUID? = editorInterfaceSettings.waveformVADEnabled
                ? waveformSpeechRegionSession.beginRequest()
                : nil

            waveformPeaks = []
            waveformCache = .empty
            waveformLoadState = .loading(requestID: waveformRequestID)
            waveformSpeechRanges = []
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()

            return MediaLoadSessionContext(
                metadataRequestID: metadataRequestID,
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID
            )
        }

        func deferWaveformSpeechRegionStartUntilWaveformVisible(
            waveformRequestID: UUID,
            speechRegionRequestID: UUID,
            operation: @escaping @MainActor () -> Void
        ) {
            pendingWaveformSpeechRegionStart = PendingWaveformSpeechRegionStart(
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID,
                operation: operation
            )
            logAutomation(
                "waveform_speech_region_load_deferred",
                fields: [
                    "waveform_request_id": .string(waveformRequestID.uuidString),
                    "speech_region_request_id": .string(speechRegionRequestID.uuidString),
                    "status": .string("waiting_for_waveform")
                ]
            )
        }

        func startPendingWaveformSpeechRegionLoadAfterWaveform(requestID: UUID) {
            startPendingWaveformSpeechRegionLoadAfterWaveform(requestID: requestID, reason: "waveform_loaded")
        }

        func startPendingWaveformSpeechRegionLoadAfterWaveform(requestID: UUID, reason: String) {
            guard let pending = pendingWaveformSpeechRegionStart,
                  pending.waveformRequestID == requestID,
                  waveformSpeechRegionSession.matches(pending.speechRegionRequestID) else {
                return
            }
            if shouldDeferWaveformSpeechRegionStartDuringPlayback {
                schedulePendingWaveformSpeechRegionStartCheck(
                    waveformRequestID: requestID,
                    speechRegionRequestID: pending.speechRegionRequestID
                )
                return
            }
            waveformSpeechRegionSession.replaceDeferredStartTask(nil)
            pendingWaveformSpeechRegionStart = nil
            logAutomation(
                "waveform_speech_region_load_released",
                fields: [
                    "waveform_request_id": .string(requestID.uuidString),
                    "speech_region_request_id": .string(pending.speechRegionRequestID.uuidString),
                    "waveform_state": .string(waveformLoadState.accessibilityValue),
                    "status": .string("starting_after_waveform"),
                    "reason": .string(reason)
                ]
            )
            pending.operation()
        }

        func startPendingWaveformSpeechRegionLoadIfPossible(reason: String) {
            guard let pending = pendingWaveformSpeechRegionStart else { return }
            startPendingWaveformSpeechRegionLoadAfterWaveform(
                requestID: pending.waveformRequestID,
                reason: reason
            )
        }

        func schedulePendingWaveformSpeechRegionStartCheck(
            waveformRequestID: UUID,
            speechRegionRequestID: UUID
        ) {
            let shouldLog = waveformSpeechRegionSession.deferredStartTask == nil
            if shouldLog {
                logAutomation(
                    "waveform_speech_region_start_deferred_for_playback",
                    fields: [
                        "waveform_request_id": .string(waveformRequestID.uuidString),
                        "speech_region_request_id": .string(speechRegionRequestID.uuidString),
                        "is_playing": .bool(isPlaying),
                        "status": .string("waiting_for_playback_idle")
                    ]
                )
            }
            waveformSpeechRegionSession.replaceDeferredStartTask(Task { [weak self] in
                try? await Task.sleep(nanoseconds: 500_000_000)
                await MainActor.run {
                    self?.startPendingWaveformSpeechRegionLoadAfterWaveform(
                        requestID: waveformRequestID,
                        reason: "idle_check"
                    )
                }
            })
        }

        func scheduleWaveformLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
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
