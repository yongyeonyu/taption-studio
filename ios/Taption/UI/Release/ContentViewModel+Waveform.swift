import Foundation
import AVFoundation

// MARK: - Extension
extension ContentViewModel {

        func startWaveformLoad(from url: URL, requestID: UUID) {
            deferredWaveformStartTask?.cancel()
            waveformCachedPreviewTask?.cancel()
            waveformCachedPreviewTask = nil
            // Project bundles can contain hundreds of thousands of peaks.
            // Reading, hashing, decoding and building the render cache must not
            // occupy MainActor before the first timeline interaction.
            if scheduleProjectBundledWaveformRestoreIfPossible(
                from: url,
                requestID: requestID
            ) {
                return
            }
            startWaveformExtraction(from: url, requestID: requestID)
        }

        private func scheduleProjectBundledWaveformRestoreIfPossible(
            from url: URL,
            requestID: UUID
        ) -> Bool {
            guard let projectURL = loadedAISSProjectURL,
                  let fingerprint = WaveformAsyncLoader
                    .canonicalMediaCacheKey(for: url),
                  !fingerprint.isEmpty else {
                return false
            }
            let sourceID = AutomationLogger.pathTail(url)
            let durationHint = videoState.duration > 0
                ? videoState.duration
                : nil
            let fps = videoState.fps
            deferredWaveformStartTask = Task { @MainActor [weak self] in
                let preparation = await Self.prepareProjectBundledWaveformRestore(
                    projectURL: projectURL,
                    fingerprint: fingerprint,
                    sourceID: sourceID,
                    requestID: requestID,
                    durationHint: durationHint,
                    fps: fps
                )
                guard let self,
                      !Task.isCancelled,
                      self.waveformRequestID == requestID,
                      self.loadedAISSProjectURL?.standardizedFileURL
                        == projectURL.standardizedFileURL,
                      WaveformAsyncLoader.canonicalMediaCacheKey(for: url)
                        == fingerprint else {
                    return
                }
                self.deferredWaveformStartTask = nil
                switch preparation {
                case .restored(
                    let result,
                    let peakCount,
                    let elapsedMilliseconds
                ):
                    self.applyWaveformLoadResult(result, filename: sourceID)
                    self.logAutomation(
                        "project_waveform_peak_asset_restored",
                        fields: [
                            "project": .string(projectURL.lastPathComponent),
                            "filename": .string(sourceID),
                            "peak_count": .int(peakCount),
                            "restore_background_elapsed_ms":
                                .int(elapsedMilliseconds),
                            "extraction_scheduled": .bool(false),
                            "status": .string("ok")
                        ]
                    )
                case .miss(let reason, let elapsedMilliseconds):
                    if reason != "manifest_missing" {
                        self.logAutomation(
                            "project_waveform_peak_asset_fallback",
                            fields: [
                                "project": .string(projectURL.lastPathComponent),
                                "filename": .string(sourceID),
                                "reason": .string(reason),
                                "restore_background_elapsed_ms":
                                    .int(elapsedMilliseconds),
                                "status": .string("extraction_fallback")
                            ]
                        )
                    }
                    self.startWaveformExtraction(
                        from: url,
                        requestID: requestID
                    )
                }
            }
            return true
        }

        private func startWaveformExtraction(from url: URL, requestID: UUID) {
            let request = WaveformAsyncLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                publishesProgress: false,
                // The cache key includes canonical URL, file size and mtime.
                // An exact hit is current; refreshing it only decodes the same
                // media again and delays waveform availability.
                refreshesCachedResult: false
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
            waveformCachedPreviewTask?.cancel()
            waveformCachedPreviewTask = nil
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
                refreshesCachedResult: false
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

}
