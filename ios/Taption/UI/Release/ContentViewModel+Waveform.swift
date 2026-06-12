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
            waveformSpeechRanges = []
            if !editorInterfaceSettings.waveformVADEnabled {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                waveformSpeechRegionLoadState = .idle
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
                waveformSpeechRegionLoadState = .cancelled(requestID: result.requestID)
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
            waveformLoadTask?.cancel()
            waveformLoadTask = nil
            waveformSpeechRegionSession.cancel(resetRequestID: resetState)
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
            waveformSpeechRegionLoadState = speechRegionRequestID.map { .loading(requestID: $0, progress: 0.0) } ?? .idle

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
