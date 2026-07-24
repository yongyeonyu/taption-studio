import AVFoundation
import Foundation

extension ContentViewModel {
        func loadVideoDirectlyIfAllowed(
            from url: URL,
            displayName: String,
            skipAV1Prompt: Bool
        ) {
            let sourceAsset = Self.previewAsset(for: url)
            let openVideo: (URL, String, URL?) -> Void = { [weak self] playbackURL, playbackSource, proxyURL in
                guard let self else { return }
                let playbackAsset = Self.previewAsset(for: playbackURL)
                self.activePreviewProxyURL = proxyURL
                self.openLoadedMedia(
                    using: self.makeLoadedMediaOpenContext(
                        sourceName: displayName,
                        nleTimelineSource: .file(url),
                        resolved: ResolvedVideoPlaybackAsset(
                            playbackAsset: playbackAsset,
                            metadataAsset: sourceAsset,
                            playbackSource: playbackSource,
                            runtimeOverrides: nil,
                            waveformSource: .url(url)
                        ),
                        replaceSelection: { [weak self] in
                            self?.replaceSelectedVideoURL(with: url)
                        },
                        playerLogContext: LoadedMediaPlayerLogContext(
                            event: "video_loaded",
                            filename: AutomationLogger.pathTail(url),
                            playbackSource: playbackSource
                        ),
                        statusMessage: AppUIStrings.videoLoadedMessage(displayName)
                    )
                )
            }

            self.mediaOpenPreparationTask?.cancel()
            self.mediaOpenPreparationTask = nil
            self.previewProxyGenerationTask?.cancel()
            self.previewProxyGenerationTask = nil

            guard !skipAV1Prompt, !previewMode, !Self.shouldBypassAV1Prompt() else {
                openVideo(url, "file_direct", nil)
                return
            }

            let detectionTask = Task { [weak self] in
                guard let self else { return }
                let isAccessing = url.startAccessingSecurityScopedResource()
                defer {
                    if isAccessing {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                async let metadataLoad = VideoFileMetadata.load(from: sourceAsset)
                async let av1Detection = self.detectAV1Codec(in: sourceAsset)
                async let compatibilityInspection: MediaCompatibilityInspection? = try? await MediaCompatibilityInspector.inspect(url: url)
                let (sourceMetadata, isAV1, inspection) = await (
                    metadataLoad,
                    av1Detection,
                    compatibilityInspection
                )
                guard !Task.isCancelled else { return }
                let compatibilityCodec = inspection?.codec ?? .unknown
                let requiresCompatibilityTranscode = isAV1
                    || compatibilityCodec == .vp8
                    || compatibilityCodec == .vp9
                if requiresCompatibilityTranscode {
                    let sourceCodec: MediaCodecVideoCodec = isAV1 ? .av1 : compatibilityCodec
                    let sourceDuration = inspection?.durationSeconds ?? sourceMetadata.duration
                    switch AV1EncodedMediaCache.lookup(
                        sourceURL: url,
                        sourceDuration: sourceDuration
                    ) {
                    case .hit(let cachedURL):
                        self.logAutomation(
                            "av1_transcode_cache_hit",
                            fields: [
                                "filename": .string(displayName),
                                "cached_filename": .string(cachedURL.lastPathComponent),
                                "status": .string("reused")
                            ]
                        )
                        self.loadVideoDirectlyIfAllowed(
                            from: cachedURL,
                            displayName: displayName,
                            skipAV1Prompt: true
                        )
                        return
                    case .miss(let reason):
                        self.logAutomation(
                            "av1_transcode_cache_miss",
                            fields: [
                                "filename": .string(displayName),
                                "reason": .string(reason.rawValue),
                                "status": .string("transcode_required")
                            ]
                        )
                    }
                    self.presentAV1TranscodingPrompt(
                        sourceURL: url,
                        photoAsset: nil,
                        displayName: displayName,
                        sourceDuration: sourceDuration,
                        source: "file_direct",
                        sourceCodec: sourceCodec
                    )
                } else {
                    let maximumResolution = VideoPreviewPerformancePolicy.proxyMaximumResolution
                    guard let plan = VideoPreviewProxyPolicy.plan(
                        sourceResolution: sourceMetadata.resolution,
                        maximumResolution: maximumResolution
                    ) else {
                        openVideo(url, "file_direct", nil)
                        return
                    }
                    switch VideoPreviewProxyCache.lookup(
                        sourceURL: url,
                        sourceDuration: sourceMetadata.duration,
                        plan: plan
                    ) {
                    case .hit(let proxyURL):
                        self.logAutomation(
                            "preview_proxy_cache_hit",
                            fields: [
                                "filename": .string(displayName),
                                "proxy_filename": .string(proxyURL.lastPathComponent),
                                "target_resolution": .string(plan.label),
                                "status": .string("reused")
                            ]
                        )
                        openVideo(proxyURL, "file_preview_proxy", proxyURL)
                    case .miss(let reason):
                        self.logAutomation(
                            "preview_proxy_cache_miss",
                            fields: [
                                "filename": .string(displayName),
                                "reason": .string(reason.rawValue),
                                "target_resolution": .string(plan.label),
                                "status": .string("generation_scheduled")
                            ]
                        )
                        openVideo(url, "file_direct_proxy_pending", nil)
                        self.schedulePreviewProxyGeneration(
                            sourceURL: url,
                            displayName: displayName,
                            sourceDuration: sourceMetadata.duration,
                            plan: plan
                        )
                    }
                }
            }
            self.mediaOpenPreparationTask = detectionTask
        }

        func openPhotoLibraryVideoDirectlyIfAllowed(
            _ video: PhotoLibraryVideoPlaybackAsset,
            skipAV1Prompt: Bool
        ) {
            let openDirectVideo = { [weak self] in
                guard let self else { return }
                self.openLoadedMedia(
                    using: self.makeLoadedMediaOpenContext(
                        sourceName: video.displayName,
                        nleTimelineSource: .photoLibrary(video.localIdentifier),
                        resolved: ResolvedVideoPlaybackAsset(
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
            }

            self.mediaOpenPreparationTask?.cancel()
            self.mediaOpenPreparationTask = nil

            guard !skipAV1Prompt, !previewMode, !Self.shouldBypassAV1Prompt() else {
                openDirectVideo()
                return
            }

            let detectionTask = Task { [weak self] in
                guard let self else { return }
                let isAV1 = await self.detectAV1Codec(in: video.asset)
                guard !Task.isCancelled else { return }
                if isAV1 {
                    let sourceDuration = (try? await video.asset.load(.duration))
                        .map { FrameTimeQuantizer.seconds(from: $0) }
                        ?? 0
                    self.presentAV1TranscodingPrompt(
                        sourceURL: nil,
                        photoAsset: video,
                        displayName: video.displayName,
                        sourceDuration: sourceDuration,
                        source: "photo_library",
                        sourceCodec: .av1
                    )
                } else {
                    openDirectVideo()
                }
            }
            self.mediaOpenPreparationTask = detectionTask
        }

        private func presentAV1TranscodingPrompt(
            sourceURL: URL?,
            photoAsset: PhotoLibraryVideoPlaybackAsset?,
            displayName: String,
            sourceDuration: TimeInterval,
            source: String,
            sourceCodec: MediaCodecVideoCodec
        ) {
            av1TranscodingPrompt = AV1TranscodingAlertPromptState(
                sourceURL: sourceURL,
                photoAsset: photoAsset,
                displayName: displayName,
                sourceDuration: sourceDuration,
                sourceCodec: sourceCodec
            )
            statusMessage = "\(sourceCodec.displayName) video detected. Transcode required before editing."
            logAutomation(
                "av1_transcode_prompt_presented",
                fields: Self.appendingCodecRouteAutomationFields(
                    to: [
                        "source": .string(source),
                        "filename": .string(displayName)
                    ],
                    sourceCodecLabel: sourceCodec.displayName
                )
            )
        }
}
