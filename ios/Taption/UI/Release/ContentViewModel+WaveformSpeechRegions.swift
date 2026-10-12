import Foundation
import AVFoundation

nonisolated enum VADDisplayAnalysisPolicy {
    static func shouldStart(
        isVisible: Bool,
        hasRuntimeMedia: Bool,
        speechRangeCount: Int,
        hasSavedResult: Bool,
        loadState: WaveformSpeechRegionLoadState,
        retriesCancelled: Bool = false
    ) -> Bool {
        guard isVisible, hasRuntimeMedia, speechRangeCount == 0,
              !hasSavedResult else { return false }
        switch loadState {
        case .idle: return true
        case .cancelled: return retriesCancelled
        case .loading, .loaded, .empty: return false
        }
    }
}

extension ContentViewModel {

        /// Turning on the visual layer may need a one-time VAD result. Existing
        /// speech ranges and completed empty results remain project truth; the
        /// display switch never clears or recomputes either one.
        func ensureVADDisplayAnalysisIfNeeded(
            reason: String,
            ignoresSavedResult: Bool = false,
            retriesCancelled: Bool = false
        ) {
            let hasRuntimeMedia = selectedVideoURL != nil
                || player?.currentItem?.asset != nil
            let hasSavedResult = !ignoresSavedResult
                && transcriptStore.snapshot.provenances.contains {
                    $0.purpose == "vad_silence_boundaries"
                }
            guard VADDisplayAnalysisPolicy.shouldStart(
                isVisible: editorInterfaceSettings.showsVADRegions,
                hasRuntimeMedia: hasRuntimeMedia,
                speechRangeCount: waveformSpeechRanges.count,
                hasSavedResult: hasSavedResult,
                loadState: waveformSpeechRegionLoadState,
                retriesCancelled: retriesCancelled
            ) else { return }
            logAutomation("vad_display_analysis_requested", fields: [
                "reason": .string(reason),
                "vad_feature_enabled": .bool(editorInterfaceSettings.waveformVADEnabled),
                "vad_preset_level": .int(editorInterfaceSettings.waveformVADPresetLevel),
                "speech_range_count": .int(waveformSpeechRanges.count)
            ])
            startManualWaveformSpeechRegionDetection(
                reason: .settingsChange,
                allowsDisplayOnlyRun: true
            )
        }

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
                noiseSuppressionEnabled: waveformVADWebRTCNoiseSuppressionEnabled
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
                noiseSuppressionEnabled: waveformVADWebRTCNoiseSuppressionEnabled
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
