import Foundation
import AVFoundation

extension ContentViewModel {

        func startWaveformSpeechRegionLoad(from url: URL, requestID: UUID) {
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let resolvedAsset = audioEnhancementPlaybackAsset(for: url)
            let cacheKey = audioEnhancementRecognitionCacheKey(
                for: "waveform|\(url.standardizedFileURL.path)"
            )
            let request = WaveformSpeechRegionAssetLoadRequest(
                requestID: requestID,
                asset: resolvedAsset,
                sourceID: url.lastPathComponent,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "request_id": .string(requestID.uuidString),
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "source": .string("file_url"),
                    "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            handleWaveformSpeechRegionLoadTask(
                speechRegionAssetLoader(request),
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
                fps: videoState.fps,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "request_id": .string(requestID.uuidString),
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
        func handleWaveformSpeechRegionLoadTask(
            _ task: Task<WaveformSpeechRegionLoadResult, Never>,
            filename: String
        ) {
            waveformSpeechRegionSession.replaceLoadTask(task)
            let terminalTask: Task<UUID?, Never> = Task { @MainActor [weak self] in
                let result = await task.value
                guard !Task.isCancelled else { return nil }
                self?.applyWaveformSpeechRegionLoadResult(result, filename: filename)
                return result.requestID
            }
            waveformSpeechRegionSession.replaceTerminalTask(terminalTask)
        }
}
