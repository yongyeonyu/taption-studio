import Foundation
import AVFoundation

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

}
