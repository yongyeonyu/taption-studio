import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        func loadVideo(from url: URL) {
            let sourceName = url.lastPathComponent
            let directAsset = Self.previewAsset(for: url)
            mediaOpenPreparationTask?.cancel()
            openLoadedMedia(
                using: makeLoadedMediaOpenContext(
                    sourceName: sourceName,
                    resolved: ResolvedVideoCompatibilityPlaybackAsset(
                        playbackAsset: directAsset,
                        metadataAsset: directAsset,
                        playbackSource: "file_direct",
                        runtimeOverrides: nil,
                        waveformSource: .url(url)
                    ),
                    replaceSelection: { [weak self] in
                        self?.replaceSelectedVideoURL(with: url)
                    },
                    playerLogContext: LoadedMediaPlayerLogContext(
                        event: "video_loaded",
                        filename: AutomationLogger.pathTail(url),
                        playbackSource: "file_direct"
                    ),
                    statusMessage: AppUIStrings.videoLoadedMessage(sourceName)
                )
            )
            mediaOpenPreparationTask = Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.mediaOpenPreparationTask = nil }

                do {
                    let resolved = try await VideoCompatibilityPlaybackPipeline.resolveFileURL(
                        url,
                        sourceName: sourceName
                    )
                    guard !Task.isCancelled,
                          resolved.runtimeOverrides != nil,
                          self.selectedVideoURL == url,
                          self.selectedPhotoLibraryVideoIdentifier == nil else { return }
                    self.openLoadedMedia(
                        using: self.makeLoadedMediaOpenContext(
                            sourceName: sourceName,
                            resolved: resolved,
                            replaceSelection: { [weak self] in
                                self?.replaceSelectedVideoURL(with: url)
                            },
                            playerLogContext: LoadedMediaPlayerLogContext(
                                event: "video_loaded",
                                filename: AutomationLogger.pathTail(url),
                                playbackSource: resolved.playbackSource
                            ),
                            statusMessage: AppUIStrings.videoLoadedMessage(sourceName)
                        )
                    )
                } catch is CancellationError {
                    return
                } catch {
                    guard self.selectedVideoURL == url,
                          self.selectedPhotoLibraryVideoIdentifier == nil else { return }
                    self.statusMessage = AppUIStrings.fileOpenFailed(error.localizedDescription)
                }
            }
        }
    
        func loadPhotoLibraryVideo(_ video: PhotoLibraryVideoPlaybackAsset) {
            mediaOpenPreparationTask?.cancel()
            openLoadedMedia(
                using: makeLoadedMediaOpenContext(
                    sourceName: video.displayName,
                    resolved: ResolvedVideoCompatibilityPlaybackAsset(
                        playbackAsset: video.asset,
                        metadataAsset: video.asset,
                        playbackSource: "photos_direct",
                        runtimeOverrides: nil,
                        waveformSource: .asset(
                            video.asset,
                            sourceID: video.displayName,
                            cacheKey: "photo-library:\(video.localIdentifier)"
                        )
                    ),
                    replaceSelection: { [weak self] in
                        self?.replaceSelectedPhotoLibraryVideo(with: video.localIdentifier)
                    },
                    playerLogContext: LoadedMediaPlayerLogContext(
                        event: "photo_video_loaded",
                        filename: video.displayName,
                        playbackSource: "photos_direct",
                        source: "photo_library"
                    ),
                    statusMessage: AppUIStrings.photoVideoLoadedMessage(video.displayName)
                )
            )
            mediaOpenPreparationTask = Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.mediaOpenPreparationTask = nil }

                do {
                    let resolved = try await VideoCompatibilityPlaybackPipeline.resolvePhotoLibraryAsset(video)
                    guard !Task.isCancelled,
                          resolved.runtimeOverrides != nil,
                          self.selectedPhotoLibraryVideoIdentifier == video.localIdentifier else { return }
                    self.openLoadedMedia(
                        using: self.makeLoadedMediaOpenContext(
                            sourceName: video.displayName,
                            resolved: resolved,
                            replaceSelection: { [weak self] in
                                self?.replaceSelectedPhotoLibraryVideo(with: video.localIdentifier)
                            },
                            playerLogContext: LoadedMediaPlayerLogContext(
                                event: "photo_video_loaded",
                                filename: video.displayName,
                                playbackSource: resolved.playbackSource,
                                source: "photo_library"
                            ),
                            statusMessage: AppUIStrings.photoVideoLoadedMessage(video.displayName)
                        )
                    )
                } catch is CancellationError {
                    return
                } catch {
                    guard self.selectedPhotoLibraryVideoIdentifier == video.localIdentifier else { return }
                    self.statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
                }
            }
        }
    
        func replaceSelectedVideoURL(with url: URL) {
            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedPhotoLibraryVideoIdentifier = nil
            loadedMediaRuntimeOverrides = nil
            _ = url.startAccessingSecurityScopedResource()
            selectedVideoURL = url
        }
    
        func replaceSelectedPhotoLibraryVideo(with localIdentifier: String) {
            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedVideoURL = nil
            loadedMediaRuntimeOverrides = nil
            selectedPhotoLibraryVideoIdentifier = localIdentifier
        }
    
        func clearSelectedSrtURL() {
            selectedSrtURL?.stopAccessingSecurityScopedResource()
            selectedSrtURL = nil
        }
    
        func replaceSelectedSrtURL(with url: URL) {
            clearSelectedSrtURL()
            _ = url.startAccessingSecurityScopedResource()
            selectedSrtURL = url
        }
    
        func applyVideoMetadata(_ metadata: VideoFileMetadata, sourceName: String) {
            let fps = FrameClockSync.normalizeFPS(metadata.fps)
            let totalFrames = FrameClockSync.frameCount(duration: metadata.duration, fps: fps)
            let initialFrame: Int
            if let pending = pendingAutosaveRecoveryPlayheadFrame {
                initialFrame = pending
                pendingAutosaveRecoveryPlayheadFrame = nil
            } else {
                initialFrame = 0
            }
            videoState = VideoPresentationState(
                currentTime: FrameClockSync.time(for: initialFrame, fps: fps),
                duration: FrameClockSync.time(for: totalFrames, fps: fps),
                currentFrame: initialFrame,
                totalFrames: totalFrames,
                fps: fps,
                resolution: metadata.resolution,
                sourceName: sourceName,
                details: metadata.details,
                sourceTimecode: metadata.sourceTimecode
            )
            if initialFrame > 0 {
                seek(toFrame: initialFrame, exact: true, clearsSelection: false)
            }
            if needsPostMetadataImportedSubtitleNormalization {
                let quantized = quantizeSubtitleSegments(subtitles, fps: fps)
                subtitles = absorbingShortImportedSilenceGaps(in: quantized, fps: fps)
                needsPostMetadataImportedSubtitleNormalization = false
            }
            if !waveformCache.isEmpty {
                waveformCache = waveformCache.updatingDescriptor(
                    duration: videoState.durationFrameTime,
                    fps: videoState.fps,
                    sourceID: sourceName
                )
            }
            snapSpeechRangesToFPS(fps)
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: "video_metadata")
            autoRepairImportedSubtitleErrorsIfNeeded(context: "video_metadata")
            createPreloadedVoiceInputPlaceholderIfNeeded()
        }
    
        func applyProjectTimelineMetadata(_ mappedFields: AISSProjectMappedFields) {
            let fps = FrameClockSync.normalizeFPS(mappedFields.primaryFPS)
            let totalFrames = max(0, mappedFields.totalFrames)
            let initialFrame: Int
            if let pending = pendingAutosaveRecoveryPlayheadFrame {
                initialFrame = pending
                pendingAutosaveRecoveryPlayheadFrame = nil
            } else {
                initialFrame = mappedFields.lastPlayheadFrame
            }
            videoState = VideoPresentationState(
                currentTime: FrameClockSync.time(for: initialFrame, fps: fps),
                duration: mappedFields.totalDuration,
                currentFrame: initialFrame,
                totalFrames: totalFrames,
                fps: fps,
                resolution: mappedFields.mediaAsset?.sourceSize ?? .zero,
                sourceName: mappedFields.mediaAsset?.displayName ?? mappedFields.title
            )
            if initialFrame > 0 {
                seek(toFrame: initialFrame, exact: true, clearsSelection: false)
            }
            if !waveformCache.isEmpty {
                waveformCache = waveformCache.updatingDescriptor(
                    duration: videoState.durationFrameTime,
                    fps: videoState.fps,
                    sourceID: videoState.sourceName
                )
            }
            snapSpeechRangesToFPS(fps)
            createPreloadedVoiceInputPlaceholderIfNeeded()
        }
    
        struct LoadedMediaPlayerLogContext {
            let event: String
            let filename: String
            let playbackSource: String
            let source: String?
    
            init(
                event: String,
                filename: String,
                playbackSource: String,
                source: String? = nil
            ) {
                self.event = event
                self.filename = filename
                self.playbackSource = playbackSource
                self.source = source
            }
        }
    
        struct LoadedMediaOpenContext {
            let sourceName: String
            let playbackAsset: AVAsset
            let metadataAsset: AVAsset
            let runtimeOverrides: LoadedMediaRuntimeOverrides?
            let replaceSelection: () -> Void
            let playerLogContext: LoadedMediaPlayerLogContext
            let statusMessage: String
            let startWaveform: (UUID) -> Void
            let startSpeechRegions: (UUID) -> Void
        }

        func makeLoadedMediaOpenContext(
            sourceName: String,
            resolved: ResolvedVideoCompatibilityPlaybackAsset,
            replaceSelection: @escaping () -> Void,
            playerLogContext: LoadedMediaPlayerLogContext,
            statusMessage: String
        ) -> LoadedMediaOpenContext {
            LoadedMediaOpenContext(
                sourceName: sourceName,
                playbackAsset: resolved.playbackAsset,
                metadataAsset: resolved.metadataAsset,
                runtimeOverrides: resolved.runtimeOverrides,
                replaceSelection: replaceSelection,
                playerLogContext: playerLogContext,
                statusMessage: statusMessage,
                startWaveform: { [weak self] requestID in
                    guard let self else { return }
                    switch resolved.waveformSource {
                    case .url(let url):
                        self.scheduleWaveformLoad(from: url, requestID: requestID)
                    case .asset(let asset, let sourceID, let cacheKey):
                        self.scheduleWaveformLoad(
                            from: asset,
                            sourceID: sourceID,
                            cacheKey: cacheKey,
                            requestID: requestID
                        )
                    }
                },
                startSpeechRegions: { [weak self] requestID in
                    guard let self else { return }
                    switch resolved.waveformSource {
                    case .url(let url):
                        self.scheduleWaveformSpeechRegionLoad(from: url, requestID: requestID)
                    case .asset(let asset, let sourceID, let cacheKey):
                        self.scheduleWaveformSpeechRegionLoad(
                            from: asset,
                            sourceID: sourceID,
                            cacheKey: cacheKey,
                            requestID: requestID
                        )
                    }
                }
            )
        }
    
        func openLoadedMedia(using context: LoadedMediaOpenContext) {
            playbackController.clear()
            player = nil
            context.replaceSelection()
            loadedMediaRuntimeOverrides = context.runtimeOverrides
            setPlaybackActive(false)
            videoState = VideoPresentationState.empty
            videoState.sourceName = context.sourceName
    
            let loadSession = beginMediaLoadSession()
    
            prepareLoadedMediaPlayerIfNeeded(
                for: context.playbackAsset,
                requestID: loadSession.metadataRequestID,
                event: context.playerLogContext.event,
                filename: context.playerLogContext.filename,
                playbackSource: context.playerLogContext.playbackSource,
                source: context.playerLogContext.source
            )
    
            finalizeLoadedMediaOpen(
                statusMessage: context.statusMessage,
                metadataAsset: context.metadataAsset,
                metadataRequestID: loadSession.metadataRequestID,
                sourceName: context.sourceName,
                startWaveform: {
                    context.startWaveform(loadSession.waveformRequestID)
                },
                startSpeechRegions: {
                    if let speechRegionRequestID = loadSession.speechRegionRequestID {
                        context.startSpeechRegions(speechRegionRequestID)
                    }
                }
            )
        }
    
        func prepareLoadedMediaPlayer(for asset: AVAsset) {
            player = playbackController.preparePlayer(
                for: asset,
                disablePlayer: ProcessInfo.processInfo.environment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] == "1",
                onTimeUpdate: { [weak self] currentTime, playing in
                    Task { @MainActor in
                        guard let self else { return }
                        self.syncPlaybackState(currentTime: currentTime)
                        self.setPlaybackActive(playing)
                    }
                },
                onPlaybackEnded: { [weak self] in
                    Task { @MainActor in
                        guard let self else { return }
                        self.setPlaybackActive(false)
                        self.syncPlaybackState(currentTime: self.videoState.duration)
                    }
                }
            )
        }
    
        func logLoadedMedia(
            event: String,
            filename: String,
            playbackSource: String,
            source: String? = nil
        ) {
            var fields: [String: AutomationLogValue] = [
                "filename": .string(filename),
                "is_player_ready": .bool(player != nil),
                "playback_source": .string(playbackSource),
                "status": .string("ok")
            ]
            if let source {
                fields["source"] = .string(source)
            }
            logAutomation(event, fields: fields)
        }
    
        func prepareLoadedMediaPlayerIfNeeded(
            for asset: AVAsset,
            requestID: UUID,
            event: String,
            filename: String,
            playbackSource: String,
            source: String? = nil
        ) {
            let apply: @MainActor () -> Void = { [weak self] in
                guard let self else { return }
                self.prepareLoadedMediaPlayer(for: asset)
                self.logLoadedMedia(
                    event: event,
                    filename: filename,
                    playbackSource: playbackSource,
                    source: source
                )
            }
    
            guard metadataRequestID == requestID else { return }
            apply()
        }
    
        func finalizeLoadedMediaOpen(
            statusMessage: String,
            metadataAsset: AVAsset,
            metadataRequestID: UUID,
            sourceName: String,
            startWaveform: () -> Void,
            startSpeechRegions: () -> Void
        ) {
            self.statusMessage = statusMessage
            startMetadataLoad(
                from: metadataAsset,
                requestID: metadataRequestID,
                sourceName: sourceName
            )
            startWaveform()
            startSpeechRegions()
        }
    
        func startMetadataLoad(from asset: AVAsset, requestID: UUID, sourceName: String) {
            metadataLoadTask?.cancel()
            metadataLoadTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds)
                guard !Task.isCancelled else { return }
                let metadata = await VideoFileMetadata.load(from: asset)
                await MainActor.run {
                    guard let self, self.metadataRequestID == requestID else { return }
                    self.applyVideoMetadata(metadata, sourceName: sourceName)
                }
            }
        }
    
        static func previewAsset(for url: URL) -> AVURLAsset {
            AVURLAsset(
                url: url,
                options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
            )
        }
}
