@preconcurrency import AVFoundation
import Foundation

private final class AudioEnhancementSendableAsset: @unchecked Sendable {
    let asset: AVAsset

    init(_ asset: AVAsset) {
        self.asset = asset
    }
}

extension ContentViewModel {
    /// Stores the "Apply voice filter" intent. Processing starts only from
    /// Start VAD or Start All; turning the switch off selects the original.
    func setAudioEnhancementApplyFilter(_ isOn: Bool) {
        audioEnhancementSessionOwner.previewTask?.cancel()
        audioEnhancementSessionOwner.previewTask = nil
        let coordinator = audioEnhancementSessionOwner.featureCoordinator
        guard isOn else {
            coordinator.setApplyRequested(false)
            bypassAudioEnhancement(clearRequest: false)
            return
        }
        guard coordinator.state.pipeline.isRunnable else { return }
        coordinator.setApplyRequested(true)
    }

    func startFilteredWaveformSpeechRegionDetection() {
        audioEnhancementSessionOwner.vadStartTask?.cancel()
        audioEnhancementSessionOwner.vadStartTask = Task { @MainActor [weak self] in
            guard let self, await self.prepareAudioEnhancementForVAD(),
                  !Task.isCancelled else { return }
            self.startManualWaveformSpeechRegionDetection(reason: .settingsChange)
            guard self.silenceCutSplitEnabled,
                  case .loading = self.waveformSpeechRegionLoadState else { return }
            let requestID = self.waveformSpeechRegionSession.requestID
            if let deferredTask = self.waveformSpeechRegionSession.deferredStartTask {
                await deferredTask.value
            }
            guard let terminalTask = self.waveformSpeechRegionSession.terminalTask else {
                return
            }
            let terminalRequestID = await terminalTask.value
            guard terminalRequestID == requestID, !Task.isCancelled else { return }
            if case .loaded = self.waveformSpeechRegionLoadState {
                let applied = await self.applySilenceCutEditsAfterVAD()
                if !applied {
                    self.statusMessage = AppUIStrings.silenceCutApplyFailedMessage
                }
            }
        }
    }

    func prepareAudioEnhancementForVAD(apply: Bool = true) async -> Bool {
        let coordinator = audioEnhancementSessionOwner.featureCoordinator
        let pipeline = coordinator.state.pipeline
        guard !Task.isCancelled else { return false }
        guard pipeline.isRunnable else {
            if coordinator.state.isApplyRequested || coordinator.state.isEnabled {
                setAudioEnhancementApplyFilter(false)
            }
            return true
        }
        guard coordinator.state.isApplyRequested || !apply else { return true }
        let selectedFileURL = selectedVideoURL
        let selectedPhotoIdentifier = selectedPhotoLibraryVideoIdentifier
        let projectURL = loadedAISSProjectURL
        let settings = AudioEnhancementSettings(pipeline: pipeline)
        if coordinator.state.resultMetadata?.settings != settings {
            if audioEnhancementSessionOwner.task == nil {
                runAudioEnhancement(settings: settings)
            }
            // Project preparation may replace its task with the processing task.
            while let task = audioEnhancementSessionOwner.task {
                await task.value
                guard !Task.isCancelled,
                      selectedVideoURL == selectedFileURL,
                      selectedPhotoLibraryVideoIdentifier == selectedPhotoIdentifier,
                      projectURL == nil || loadedAISSProjectURL == projectURL,
                      coordinator.state.pipeline == pipeline else { return false }
            }
        }
        guard !Task.isCancelled,
              selectedVideoURL == selectedFileURL,
              selectedPhotoLibraryVideoIdentifier == selectedPhotoIdentifier,
              projectURL == nil || loadedAISSProjectURL == projectURL,
              coordinator.state.pipeline == pipeline,
              coordinator.state.resultMetadata?.settings == settings else { return false }
        switch coordinator.state.phase {
        case .ready, .applied:
            if apply {
                applyAudioEnhancement()
                if coordinator.state.isEnabled { setAudioEnhancementComparison(.enhanced) }
            }
            return !apply || coordinator.state.isEnabled
        default:
            return false
        }
    }

    func selectAudioEnhancementEngine(_ engine: AudioEnhancementRequestedEngineID) {
        audioEnhancementSessionOwner.featureCoordinator.selectEngine(engine)
    }

    func runAudioEnhancement(
        engine: AudioEnhancementRequestedEngineID,
        suppressionLevel: Int32
    ) {
        runAudioEnhancement(
            engine: engine,
            noiseReductionLevel: suppressionLevel,
            speechEnhancementLevel: suppressionLevel
        )
    }

    func runAudioEnhancement(
        engine: AudioEnhancementRequestedEngineID,
        noiseReductionLevel: Int32,
        speechEnhancementLevel: Int32
    ) {
        runAudioEnhancement(settings: AudioEnhancementSettings(
            engine: engine.runtimeID,
            noiseReductionLevel: noiseReductionLevel,
            speechEnhancementLevel: speechEnhancementLevel
        ))
    }

    func runAudioEnhancement(settings: AudioEnhancementSettings) {
        if settings.pipeline != nil && !settings.isValid { return }
        let engine = AudioEnhancementRequestedEngineID(runtimeID: settings.engine)
        let engineRoute = settings.pipeline.map { pipeline in
            pipeline.enabledStages.map { $0.engine.rawValue }.joined(separator: " -> ")
        } ?? engine.rawValue
        guard let mediaURL = audioEnhancementSourceMediaURL(),
              FileManager.default.fileExists(atPath: mediaURL.path) else {
            if selectedPhotoLibraryVideoIdentifier != nil,
               audioEnhancementSessionOwner.originalAsset != nil {
                preparePhotoLibraryAudioSourceAndRun(settings: settings)
                return
            }
            statusMessage = localizedAudioEnhancementText(
                key: "audioEnhancementNeedsMediaDetail",
                source: "Open a local video before running Noise Filter."
            )
            logAutomation(
                "audio_enhancement_run_rejected",
                fields: [
                    "reason": .string("local_media_unavailable"),
                    "status": .string("blocked")
                ]
            )
            return
        }
        guard let projectURL = loadedAISSProjectURL else {
            prepareProjectAndRunAudioEnhancement(
                settings: settings
            )
            return
        }
        if audioEnhancementSessionOwner.featureCoordinator.state.isEnabled {
            bypassAudioEnhancement(clearRequest: false)
        } else {
            setAudioEnhancementComparison(.original)
        }
        audioEnhancementSessionOwner.task?.cancel()
        audioEnhancementSessionOwner.runToken?.cancel()
        audioEnhancementProgress = 0
        audioEnhancementSessionOwner.featureCoordinator.selectEngine(engine)

        let featureRun: AudioEnhancementFeatureRun
        do {
            featureRun = try audioEnhancementSessionOwner.featureCoordinator.beginRun(settings: settings)
        } catch {
            audioEnhancementProgress = nil
            statusMessage = localizedAudioEnhancementText(
                key: "audioEnhancementUnavailableDetail",
                source: "The selected audio engine is unavailable."
            )
            return
        }
        let engineToken = audioEnhancementSessionOwner.runCoordinator.begin()
        audioEnhancementSessionOwner.runToken = engineToken
        let persistsPhotoLibrarySource = selectedPhotoLibraryVideoIdentifier != nil
            && audioEnhancementSessionOwner.photoLibrarySourceAudioURL == mediaURL
        let destinationURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "TaptionAudioEnhancement-\(featureRun.generationID.uuidString).m4a"
            )

        logAutomation(
            "audio_enhancement_run_started",
            fields: [
                "engine": .string(engine.rawValue),
                "engine_route": .string(engineRoute),
                "project_filename": .string(AutomationLogger.pathTail(projectURL)),
                "status": .string("running")
            ]
        )

        audioEnhancementSessionOwner.task = Task.detached(priority: .utility) { [weak self] in
            defer { try? FileManager.default.removeItem(at: destinationURL) }
            do {
                let processingMediaURL = persistsPhotoLibrarySource
                    ? try AudioEnhancementAssetStore.persistPhotoLibrarySource(
                        from: mediaURL,
                        projectURL: projectURL
                    )
                    : mediaURL
                let derivative = try AudioEnhancementALACDerivativeStore().render(
                    mediaURL: processingMediaURL,
                    settings: settings,
                    destinationURL: destinationURL,
                    run: engineToken,
                    onProgress: { progress in
                        Task { @MainActor [weak self] in
                            guard let self,
                                  self.audioEnhancementSessionOwner.runToken?.generation == engineToken.generation else {
                                return
                            }
                            self.audioEnhancementProgress = progress.fractionComplete
                        }
                    }
                )
                let sourceIdentity = AudioEnhancementAssetStore.SourceIdentity(
                    mediaIdentity: derivative.metadata.mediaIdentity,
                    audioTrackIdentity: derivative.metadata.audioTrackIdentity,
                    projectRevision: derivative.metadata.projectRevision,
                    originalMediaSHA256: derivative.metadata.originalMediaSHA256
                )
                AudioEnhancementPCMFile.phase("asset_install_started", run: engineToken)
                _ = try AudioEnhancementAssetStore.install(
                    derivative: derivative,
                    source: sourceIdentity,
                    run: engineToken,
                    projectURL: projectURL,
                    initialSelection: .original
                )
                try engineToken.check()
                AudioEnhancementPCMFile.phase("asset_install_finished", run: engineToken)
                let adoptedResult = await MainActor.run { () -> Bool in
                    guard let self,
                          self.audioEnhancementSessionOwner.runToken?.generation == engineToken.generation else {
                        return false
                    }
                    self.audioEnhancementSessionOwner.sourceIdentity = sourceIdentity
                    if persistsPhotoLibrarySource {
                        self.audioEnhancementSessionOwner.sourceMediaURL = processingMediaURL
                        self.audioEnhancementSessionOwner.photoLibrarySourceAudioURL = nil
                    }
                    self.audioEnhancementProgress = nil
                    self.audioEnhancementComparison = .original
                    do {
                        try self.audioEnhancementSessionOwner.featureCoordinator.finishRun(
                            featureRun,
                            derivativeID: derivative.metadata.derivativeSHA256,
                            metadata: derivative.metadata
                        )
                        self.hasUnpublishedAudioEnhancementAsset = true
                        self.statusMessage = self.localizedAudioEnhancementText(
                            key: "audioEnhancementReadyDetail",
                            source: "Filtered audio is ready to apply."
                        )
                        self.logAutomation(
                            "audio_enhancement_run_finished",
                            fields: [
                                "engine": .string(engine.rawValue),
                                "engine_route": .string(engineRoute),
                                "status": .string("ready")
                            ]
                        )
                    } catch {
                        self.audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
                    }
                    self.audioEnhancementSessionOwner.runToken = nil
                    self.audioEnhancementSessionOwner.task = nil
                    return true
                }
                if adoptedResult, persistsPhotoLibrarySource {
                    try? FileManager.default.removeItem(at: mediaURL)
                }
            } catch {
                await MainActor.run {
                    guard let self,
                          self.audioEnhancementSessionOwner.runToken?.generation == engineToken.generation else {
                        return
                    }
                    self.audioEnhancementProgress = nil
                    self.audioEnhancementSessionOwner.runToken = nil
                    self.audioEnhancementSessionOwner.task = nil
                    self.audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
                    self.statusMessage = self.localizedAudioEnhancementText(
                        key: "audioEnhancementFailedDetail",
                        source: "Noise Filter could not create a validated audio derivative."
                    )
                    self.logAutomation(
                        "audio_enhancement_run_finished",
                        fields: [
                            "engine": .string(engine.rawValue),
                            "engine_route": .string(engineRoute),
                            "status": .string("error"),
                            "error_domain": .string((error as NSError).domain),
                            "error_code": .int((error as NSError).code),
                            "failure_reason": .string(
                                (error as? AudioEnhancementError).map { String(describing: $0) }
                                    ?? (error as? WebRTCAPMNoiseSuppressorError).map { String(describing: $0) }
                                    ?? "native_audio_error"
                            )
                        ]
                    )
                }
            }
        }
    }

    private func preparePhotoLibraryAudioSourceAndRun(
        settings: AudioEnhancementSettings
    ) {
        guard let photoIdentifier = selectedPhotoLibraryVideoIdentifier,
              let originalAsset = audioEnhancementSessionOwner.originalAsset else {
            return
        }
        audioEnhancementSessionOwner.task?.cancel()
        audioEnhancementSessionOwner.runToken?.cancel()
        if let oldURL = audioEnhancementSessionOwner.photoLibrarySourceAudioURL {
            try? FileManager.default.removeItem(at: oldURL)
        }
        audioEnhancementProgress = 0
        let runToken = audioEnhancementSessionOwner.runCoordinator.begin()
        audioEnhancementSessionOwner.runToken = runToken
        let sourceURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionPhotoAudio-\(UUID().uuidString).m4a")
        let sendableAsset = AudioEnhancementSendableAsset(originalAsset)

        audioEnhancementSessionOwner.task = Task { @MainActor [weak self] in
            let preparedURL = await Task.detached(priority: .utility) { () -> URL? in
                do {
                    try AudioEnhancementALACDerivativeStore.writeSourceAudio(
                        asset: sendableAsset.asset,
                        destinationURL: sourceURL,
                        run: runToken
                    )
                    return sourceURL
                } catch {
                    return nil
                }
            }.value

            guard let self,
                  self.selectedPhotoLibraryVideoIdentifier == photoIdentifier,
                  self.audioEnhancementSessionOwner.runToken?.generation
                    == runToken.generation else {
                try? FileManager.default.removeItem(at: sourceURL)
                return
            }
            self.audioEnhancementSessionOwner.task = nil
            self.audioEnhancementSessionOwner.runToken = nil
            self.audioEnhancementProgress = nil
            guard let preparedURL else {
                self.statusMessage = self.localizedAudioEnhancementText(
                    key: "audioEnhancementFailedDetail",
                    source: "Noise Filter could not create a validated audio derivative."
                )
                self.logAutomation(
                    "audio_enhancement_photo_audio_prepare_finished",
                    fields: ["status": .string("error")]
                )
                return
            }
            self.audioEnhancementSessionOwner.sourceMediaURL = preparedURL
            self.audioEnhancementSessionOwner.photoLibrarySourceAudioURL = preparedURL
            self.audioEnhancementSessionOwner.originalAsset = originalAsset
            self.logAutomation(
                "audio_enhancement_photo_audio_prepare_finished",
                fields: ["status": .string("ready")]
            )
            if let projectURL = self.loadedAISSProjectURL,
               self.restorePreparedPhotoLibraryAudioEnhancement(
                    projectURL: projectURL,
                    sourceMediaURL: preparedURL,
                    matching: settings
               ) {
                return
            }
            self.runAudioEnhancement(settings: settings)
        }
    }

    private func restorePreparedPhotoLibraryAudioEnhancement(
        projectURL: URL,
        sourceMediaURL: URL,
        matching settings: AudioEnhancementSettings
    ) -> Bool {
        guard case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
            projectURL: projectURL,
            sourceMediaURL: sourceMediaURL
        ), restored.manifest.derivativeMetadata.settings == settings else {
            return false
        }
        audioEnhancementSessionOwner.sourceIdentity = restored.manifest.source
        let engine = AudioEnhancementRequestedEngineID(
            runtimeID: restored.manifest.derivativeMetadata.engineID
        )
        audioEnhancementSessionOwner.featureCoordinator.restorePersistedSelection(
            engine: engine,
            selection: restored.manifest.selection,
            derivativeID: restored.manifest.payloadFilename,
            metadata: restored.manifest.derivativeMetadata
        )
        audioEnhancementComparison = audioEnhancementSessionOwner
            .featureCoordinator.state.comparison
        return true
    }

    private func prepareProjectAndRunAudioEnhancement(
        settings: AudioEnhancementSettings
    ) {
        let engine = AudioEnhancementRequestedEngineID(runtimeID: settings.engine)
        audioEnhancementSessionOwner.task?.cancel()
        audioEnhancementSessionOwner.runToken?.cancel()
        audioEnhancementProgress = 0
        let preparationToken = audioEnhancementSessionOwner.runCoordinator.begin()
        audioEnhancementSessionOwner.runToken = preparationToken
        statusMessage = AppUIStrings.localProjectSavingMessage
        logAutomation(
            "audio_enhancement_project_prepare_started",
            fields: [
                "engine": .string(engine.rawValue),
                "status": .string("saving")
            ]
        )

        let projectSaveTask: Task<Void, Never>
        if let activeSaveTask = explicitProjectSaveTask {
            projectSaveTask = activeSaveTask
        } else {
            projectSaveTask = Task { @MainActor [weak self] in
                guard let self else { return }
                _ = await self.saveCurrentProjectAsFCPXMLForSaveAction(
                    reason: "audio_enhancement_run"
                )
                self.explicitProjectSaveTask = nil
            }
            explicitProjectSaveTask = projectSaveTask
        }

        audioEnhancementSessionOwner.task = Task { @MainActor [weak self] in
            await projectSaveTask.value
            guard let self,
                  self.audioEnhancementSessionOwner.runToken?.generation
                    == preparationToken.generation else {
                return
            }
            do {
                try preparationToken.check()
            } catch {
                return
            }

            self.audioEnhancementSessionOwner.task = nil
            self.audioEnhancementSessionOwner.runToken = nil
            self.audioEnhancementProgress = nil
            guard self.loadedAISSProjectURL != nil else {
                self.logAutomation(
                    "audio_enhancement_project_prepare_finished",
                    fields: ["status": .string("error")]
                )
                return
            }
            self.logAutomation(
                "audio_enhancement_project_prepare_finished",
                fields: ["status": .string("ready")]
            )
            self.runAudioEnhancement(
                settings: settings
            )
        }
    }

    func applyAudioEnhancement() {
        guard let projectURL = loadedAISSProjectURL,
              let source = audioEnhancementSessionOwner.sourceIdentity,
              let mediaURL = audioEnhancementSessionOwner.sourceMediaURL ?? selectedVideoURL,
              !audioEnhancementSessionOwner.featureCoordinator.state.isEnabled,
              audioEnhancementSessionOwner.featureCoordinator.state.resultMatchesPipeline,
              case .ready(let run, _) = audioEnhancementSessionOwner.featureCoordinator.state.phase
        else { return }
        guard AudioEnhancementAssetStore.setSelection(
                  .enhanced,
                  projectURL: projectURL,
                  expectedSource: source,
                  sourceMediaURL: mediaURL
              ) else {
            audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
            return
        }
        do {
            try audioEnhancementSessionOwner.featureCoordinator.apply(generationID: run.generationID)
            audioEnhancementComparison = .enhanced
            setAudioEnhancementComparison(.enhanced)
        } catch {
            audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
        }
    }

    func bypassAudioEnhancement(clearRequest: Bool = true) {
        guard let projectURL = loadedAISSProjectURL,
              let source = audioEnhancementSessionOwner.sourceIdentity,
              let mediaURL = audioEnhancementSessionOwner.sourceMediaURL ?? selectedVideoURL else {
            audioEnhancementSessionOwner.featureCoordinator.bypass(clearRequest: clearRequest)
            return
        }
        _ = AudioEnhancementAssetStore.setSelection(
            .original,
            projectURL: projectURL,
            expectedSource: source,
            sourceMediaURL: mediaURL
        )
        audioEnhancementSessionOwner.featureCoordinator.bypass(clearRequest: clearRequest)
        audioEnhancementComparison = .original
        setAudioEnhancementComparison(.original)
    }

    var waveformVADWebRTCNoiseSuppressionEnabled: Bool {
        let state = audioEnhancementSessionOwner.featureCoordinator.state
        return state.pipeline.isWebRTCNoiseReductionEnabled && !state.isEnabled
    }

    func setAudioEnhancementComparison(_ comparison: AudioEnhancementComparison) {
        audioEnhancementComparison = comparison
        audioEnhancementSessionOwner.featureCoordinator.setComparison(comparison)
        guard let mediaURL = audioEnhancementSessionOwner.sourceMediaURL ?? selectedVideoURL,
              mediaURL.isFileURL,
              let player else { return }
        let originalAsset = audioEnhancementSessionOwner.originalAsset ?? CameraProxyVideoAsset.make(
            url: mediaURL,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        let previewTime = player.currentTime()
        let previewRate = player.rate
        switch comparison {
        case .original:
            player.replaceCurrentItem(with: AVPlayerItem(asset: originalAsset))
        case .enhanced:
            guard let projectURL = loadedAISSProjectURL,
                  case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
                      projectURL: projectURL,
                      sourceMediaURL: mediaURL
                  ) else {
                audioEnhancementComparison = .original
                audioEnhancementSessionOwner.featureCoordinator.setComparison(.original)
                return
            }
            var previewAsset: AVAsset?
            _ = try? restored.consumeValidatedPayloadURL { payloadURL in
                previewAsset = AudioEnhancementPlaybackComposition.make(
                    originalAsset: originalAsset,
                    enhancedAudioURL: payloadURL
                )
            }
            guard let previewAsset else {
                audioEnhancementComparison = .original
                audioEnhancementSessionOwner.featureCoordinator.setComparison(.original)
                return
            }
            player.replaceCurrentItem(with: AVPlayerItem(asset: previewAsset))
        }
        if previewTime.isNumeric {
            player.seek(to: previewTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.rate = previewRate
    }

    func stopAudioEnhancement() {
        audioEnhancementSessionOwner.previewTask?.cancel()
        audioEnhancementSessionOwner.previewTask = nil
        audioEnhancementSessionOwner.vadStartTask?.cancel()
        audioEnhancementSessionOwner.vadStartTask = nil
        audioEnhancementSessionOwner.runToken?.cancel()
        audioEnhancementSessionOwner.task?.cancel()
        audioEnhancementSessionOwner.runToken = nil
        audioEnhancementSessionOwner.task = nil
        audioEnhancementProgress = nil
        audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
        if let sourceURL = audioEnhancementSessionOwner.photoLibrarySourceAudioURL {
            try? FileManager.default.removeItem(at: sourceURL)
        }
        audioEnhancementSessionOwner.sourceIdentity = nil
        audioEnhancementSessionOwner.sourceMediaURL = nil
        audioEnhancementSessionOwner.originalAsset = nil
        audioEnhancementSessionOwner.photoLibrarySourceAudioURL = nil
    }

    func audioEnhancementPlaybackAsset(
        for originalURL: URL,
        fallbackAsset: AVAsset? = nil
    ) -> AVAsset {
        audioEnhancementSessionOwner.sourceMediaURL = originalURL
        let originalAsset = fallbackAsset ?? CameraProxyVideoAsset.make(
            url: originalURL,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        audioEnhancementSessionOwner.originalAsset = originalAsset
        if audioEnhancementSessionOwner.sourceIdentity == nil,
           let projectURL = loadedAISSProjectURL,
           case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
               projectURL: projectURL,
               sourceMediaURL: originalURL
           ) {
            audioEnhancementSessionOwner.sourceIdentity = restored.manifest.source
        }
        return resolveAudioEnhancementPlaybackAsset(
            originalURL: originalURL,
            originalAsset: originalAsset,
            directPlaybackAsset: originalAsset
        ).asset
    }

    func audioEnhancementPhotoLibraryPlaybackAsset(
        originalAsset: AVAsset
    ) -> AVAsset {
        audioEnhancementSessionOwner.originalAsset = originalAsset
        guard let projectURL = loadedAISSProjectURL else {
            return originalAsset
        }
        let sourceURL = AudioEnhancementAssetStore.photoLibrarySourceURL(
            projectURL: projectURL
        )
        guard sourceURL.isFileURL,
              FileManager.default.fileExists(atPath: sourceURL.path) else {
            return originalAsset
        }
        audioEnhancementSessionOwner.photoLibrarySourceAudioURL = nil
        let playbackAsset = audioEnhancementPlaybackAsset(
            for: sourceURL,
            fallbackAsset: originalAsset
        )
        audioEnhancementComparison = audioEnhancementSessionOwner.featureCoordinator.state.comparison
        return playbackAsset
    }

    func audioEnhancementRecognitionCacheKey(
        for sourceKey: String
    ) -> String {
        guard let derivativeID = audioEnhancementSessionOwner.featureCoordinator.state.activeDerivativeID,
              !derivativeID.isEmpty else {
            return sourceKey
        }
        return "\(sourceKey)|audio_enhancement=\(derivativeID)"
    }

    func restoreAudioEnhancementOnProjectOpen(
        projectURL: URL,
        sourceMediaURL: URL? = nil
    ) {
        stopAudioEnhancement()
        reapAudioEnhancementPartials(projectURL: projectURL)
        audioEnhancementSessionOwner.sourceIdentity = nil
        audioEnhancementSessionOwner.sourceMediaURL = nil
        audioEnhancementSessionOwner.originalAsset = nil
        audioEnhancementSessionOwner.photoLibrarySourceAudioURL = nil
        audioEnhancementComparison = .original
        audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
        guard let sourceMediaURL,
              sourceMediaURL.isFileURL,
              case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
                  projectURL: projectURL,
                  sourceMediaURL: sourceMediaURL
              ) else {
            return
        }
        audioEnhancementSessionOwner.sourceIdentity = restored.manifest.source
        let engine = AudioEnhancementRequestedEngineID(
            runtimeID: restored.manifest.derivativeMetadata.engineID
        )
        audioEnhancementSessionOwner.featureCoordinator.restorePersistedSelection(
            engine: engine,
            selection: restored.manifest.selection,
            derivativeID: restored.manifest.payloadFilename,
            metadata: restored.manifest.derivativeMetadata
        )
        audioEnhancementComparison = audioEnhancementSessionOwner.featureCoordinator.state.comparison
    }

    private func audioEnhancementSourceMediaURL() -> URL? {
        if let selectedVideoURL,
           selectedVideoURL.isFileURL {
            let asset = CameraProxyVideoAsset.make(
                url: selectedVideoURL,
                options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
            )
            audioEnhancementSessionOwner.sourceMediaURL = selectedVideoURL
            audioEnhancementSessionOwner.originalAsset = asset
            return selectedVideoURL
        }
        guard selectedPhotoLibraryVideoIdentifier != nil else { return nil }
        if let sourceURL = audioEnhancementSessionOwner.sourceMediaURL,
           audioEnhancementSessionOwner.originalAsset != nil,
           FileManager.default.fileExists(atPath: sourceURL.path) {
            return sourceURL
        }
        guard let originalAsset = player?.currentItem?.asset,
              let sourceURL = (originalAsset as? AVURLAsset)?.url,
              sourceURL.isFileURL,
              FileManager.default.fileExists(atPath: sourceURL.path) else {
            return nil
        }
        audioEnhancementSessionOwner.sourceMediaURL = sourceURL
        audioEnhancementSessionOwner.originalAsset = originalAsset
        return sourceURL
    }

    func reapAudioEnhancementPartials(projectURL: URL) {
        AudioEnhancementALACDerivativeStore.reapStalePartials(
            in: AudioEnhancementAssetStore.rootDirectoryURL(projectURL: projectURL)
        )
    }

    private func localizedAudioEnhancementText(key: String, source: String) -> String {
        AppUILocalization.english.text(key: key, source: source)
    }

}
