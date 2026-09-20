@preconcurrency import AVFoundation
import CryptoKit
import Foundation

private final class AudioEnhancementSendableAsset: @unchecked Sendable {
    let asset: AVAsset

    init(_ asset: AVAsset) {
        self.asset = asset
    }
}

private struct DecodedAudioEnhancementSource {
    let trackID: CMPersistentTrackID
    let pcm: AudioEnhancementPCM
    let channelLayout: AudioEnhancementChannelLayout
}

extension ContentViewModel {
    /// On/Off entry point for the "음성 필터 적용" switch. On renders the
    /// enabled pipeline (if no matching derivative exists yet) and applies it so
    /// both recognition and export consume the filtered voice; Off selects the
    /// original again. The original media file is never mutated.
    func setAudioEnhancementApplyFilter(_ isOn: Bool) {
        audioEnhancementSessionOwner.previewTask?.cancel()
        guard isOn else {
            bypassAudioEnhancement()
            return
        }
        guard audioEnhancementSessionOwner.featureCoordinator.state.pipeline.isRunnable else {
            return
        }
        audioEnhancementSessionOwner.previewTask = Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.prepareAudioEnhancementForVAD(apply: true)
        }
    }

    func startFilteredWaveformSpeechRegionDetection() {
        audioEnhancementSessionOwner.vadStartTask?.cancel()
        audioEnhancementSessionOwner.vadStartTask = Task { @MainActor [weak self] in
            guard let self, await self.prepareAudioEnhancementForVAD(),
                  !Task.isCancelled else { return }
            self.startManualWaveformSpeechRegionDetection(reason: .settingsChange)
        }
    }

    func prepareAudioEnhancementForVAD(apply: Bool = true) async -> Bool {
        let coordinator = audioEnhancementSessionOwner.featureCoordinator
        let pipeline = coordinator.state.pipeline
        guard !Task.isCancelled else { return false }
        guard pipeline.isRunnable else {
            if apply { bypassAudioEnhancement() }
            return apply
        }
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
            bypassAudioEnhancement()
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

        audioEnhancementSessionOwner.task = Task.detached(priority: .userInitiated) { [weak self] in
            defer { try? FileManager.default.removeItem(at: destinationURL) }
            do {
                let processingMediaURL = persistsPhotoLibrarySource
                    ? try AudioEnhancementAssetStore.persistPhotoLibrarySource(
                        from: mediaURL,
                        projectURL: projectURL
                    )
                    : mediaURL
                let snapshot = try Self.makeAudioEnhancementSnapshot(mediaURL: processingMediaURL)
                let derivative = try AudioEnhancementALACDerivativeStore().render(
                    source: snapshot,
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
                    mediaIdentity: snapshot.mediaIdentity,
                    audioTrackIdentity: snapshot.audioTrackIdentity,
                    projectRevision: snapshot.projectRevision,
                    originalMediaSHA256: snapshot.originalMediaSHA256
                )
                _ = try AudioEnhancementAssetStore.install(
                    derivative: derivative,
                    source: sourceIdentity,
                    run: engineToken,
                    projectURL: projectURL,
                    initialSelection: .original
                )
                try engineToken.check()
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
                            "status": .string("error")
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
            let preparedURL = await Task.detached(priority: .userInitiated) { () -> URL? in
                do {
                    let decoded = try Self.decodeAudioEnhancementSource(
                        asset: sendableAsset.asset
                    )
                    try AudioEnhancementALACDerivativeStore.writeSourceAudio(
                        pcm: decoded.pcm,
                        channelLayout: decoded.channelLayout,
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
        let derivativeID = restored.manifest.selection == .enhanced
            ? restored.manifest.payloadFilename
            : nil
        audioEnhancementSessionOwner.featureCoordinator.restorePersistedSelection(
            engine: engine,
            selection: restored.manifest.selection,
            derivativeID: derivativeID,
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

    func bypassAudioEnhancement() {
        guard let projectURL = loadedAISSProjectURL,
              let source = audioEnhancementSessionOwner.sourceIdentity,
              let mediaURL = audioEnhancementSessionOwner.sourceMediaURL ?? selectedVideoURL else {
            audioEnhancementSessionOwner.featureCoordinator.bypass()
            return
        }
        _ = AudioEnhancementAssetStore.setSelection(
            .original,
            projectURL: projectURL,
            expectedSource: source,
            sourceMediaURL: mediaURL
        )
        audioEnhancementSessionOwner.featureCoordinator.bypass()
        audioEnhancementComparison = .original
        setAudioEnhancementComparison(.original)
    }

    func setAudioEnhancementComparison(_ comparison: AudioEnhancementComparison) {
        audioEnhancementComparison = comparison
        audioEnhancementSessionOwner.featureCoordinator.setComparison(comparison)
        guard let mediaURL = audioEnhancementSessionOwner.sourceMediaURL ?? selectedVideoURL,
              mediaURL.isFileURL,
              let player else { return }
        let originalAsset = audioEnhancementSessionOwner.originalAsset ?? AVURLAsset(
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
        let originalAsset = fallbackAsset ?? AVURLAsset(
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
        let derivativeID = restored.manifest.selection == .enhanced
            ? restored.manifest.payloadFilename
            : nil
        audioEnhancementSessionOwner.featureCoordinator.restorePersistedSelection(
            engine: engine,
            selection: restored.manifest.selection,
            derivativeID: derivativeID,
            metadata: restored.manifest.derivativeMetadata
        )
        audioEnhancementComparison = audioEnhancementSessionOwner.featureCoordinator.state.comparison
    }

    private func audioEnhancementSourceMediaURL() -> URL? {
        if let selectedVideoURL,
           selectedVideoURL.isFileURL {
            let asset = AVURLAsset(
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

    private nonisolated static func makeAudioEnhancementSnapshot(
        mediaURL: URL
    ) throws -> AudioEnhancementSourceSnapshot {
        guard FileManager.default.fileExists(atPath: mediaURL.path) else {
            throw AudioEnhancementError.sourceMediaMissing
        }
        let asset = AVURLAsset(
            url: mediaURL,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        let decoded = try decodeAudioEnhancementSource(asset: asset)
        return AudioEnhancementSourceSnapshot(
            mediaURL: mediaURL,
            mediaIdentity: mediaURL.standardizedFileURL.path,
            audioTrackIdentity: "track-\(decoded.trackID)",
            projectRevision: 0,
            originalMediaSHA256: try Self.sha256(fileAt: mediaURL),
            channelLayout: decoded.channelLayout,
            pcm: decoded.pcm
        )
    }

    private nonisolated static func decodeAudioEnhancementSource(
        asset: AVAsset
    ) throws -> DecodedAudioEnhancementSource {
        guard let track = asset.tracks(withMediaType: .audio).first else {
            throw AudioEnhancementError.sourceReadFailed
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: AudioWaveformExtractor.pcmOutputSettings()
        )
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw AudioEnhancementError.sourceReadFailed }
        reader.add(output)
        guard reader.startReading() else { throw AudioEnhancementError.sourceReadFailed }

        var sampleRate = 0
        var channelCount = 0
        var samples: [Int16] = []
        while reader.status == .reading,
              let sampleBuffer = output.copyNextSampleBuffer() {
            guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
                  let basicDescription = CMAudioFormatDescriptionGetStreamBasicDescription(
                      formatDescription
                  )?.pointee,
                  basicDescription.mFormatID == kAudioFormatLinearPCM else {
                reader.cancelReading()
                throw AudioEnhancementError.sourceReadFailed
            }
            sampleRate = Int(basicDescription.mSampleRate.rounded())
            channelCount = Int(basicDescription.mChannelsPerFrame)
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                continue
            }
            var length = 0
            var totalLength = 0
            var dataPointer: UnsafeMutablePointer<CChar>?
            guard CMBlockBufferGetDataPointer(
                blockBuffer,
                atOffset: 0,
                lengthAtOffsetOut: &length,
                totalLengthOut: &totalLength,
                dataPointerOut: &dataPointer
            ) == noErr,
            let dataPointer,
            totalLength.isMultiple(of: MemoryLayout<Int16>.size) else {
                reader.cancelReading()
                throw AudioEnhancementError.sourceReadFailed
            }
            dataPointer.withMemoryRebound(
                to: Int16.self,
                capacity: totalLength / MemoryLayout<Int16>.size
            ) { pointer in
                samples.append(contentsOf: UnsafeBufferPointer(
                    start: pointer,
                    count: totalLength / MemoryLayout<Int16>.size
                ))
            }
        }
        guard reader.status == .completed,
              sampleRate > 0,
              channelCount > 0 else {
            throw AudioEnhancementError.sourceReadFailed
        }
        let pcm = AudioEnhancementPCM(
            sampleRate: sampleRate,
            channelCount: channelCount,
            interleavedSamples: samples
        )
        try AudioEnhancementInputAdmission.validate(pcm)
        let sourceDuration = CMTimeGetSeconds(track.timeRange.duration)
        guard sourceDuration.isFinite,
              abs(Double(pcm.frameCount) / Double(sampleRate) - sourceDuration) < 0.05 else {
            throw AudioEnhancementError.invalidSampleCount
        }
        return DecodedAudioEnhancementSource(
            trackID: track.trackID,
            pcm: pcm,
            channelLayout: AudioEnhancementChannelLayout(
                channelCount: channelCount,
                layoutTag: 0,
                channelBitmap: 0,
                orderedChannelLabels: []
            )
        )
    }

    private nonisolated static func sha256(fileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
