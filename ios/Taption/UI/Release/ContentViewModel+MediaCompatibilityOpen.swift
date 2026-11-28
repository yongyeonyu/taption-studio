import AVFoundation
import Foundation

extension ContentViewModel {
    /// The direct-file open's AV1 prompt gate; a DEBUG test can reach the
    /// compatibility path although XCTest normally bypasses it.
    static func shouldBypassAV1PromptForDirectOpen() -> Bool {
#if DEBUG
        if let forced = MediaCompatibilityOpenTestSeams.bypassesAV1Prompt { return forced }
#endif
        return shouldBypassAV1Prompt()
    }

    func loadVideoDirectlyIfAllowed(
        from url: URL,
        displayName: String,
        skipAV1Prompt: Bool,
        allowsInteractivePrompts: Bool = true
    ) {
        stopAudioEnhancement()
        let sourceAsset = Self.previewAsset(for: url)
        let openVideo: (URL, String, URL?) -> Void = { [weak self] playbackURL, playbackSource, proxyURL in
            guard let self else { return }
            var playbackAsset: AVAsset = Self.previewAsset(for: playbackURL)
            var effectivePlaybackSource = playbackSource
            if proxyURL == nil,
               playbackURL.standardizedFileURL == url.standardizedFileURL {
                let resolved = self.resolveAudioEnhancementPlaybackAsset(
                    originalURL: url,
                    originalAsset: sourceAsset,
                    directPlaybackAsset: playbackAsset
                )
                playbackAsset = resolved.asset
                if resolved.resolution == .enhanced {
                    effectivePlaybackSource = "file_direct_audio_enhanced"
                }
            }
                self.activePreviewProxyURL = proxyURL
                self.openLoadedMedia(
                    using: self.makeLoadedMediaOpenContext(
                        sourceName: displayName,
                        nleTimelineSource: .file(url),
                        resolved: ResolvedVideoPlaybackAsset(
                            playbackAsset: playbackAsset,
                            metadataAsset: sourceAsset,
                            playbackSource: effectivePlaybackSource,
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

            guard !skipAV1Prompt, !previewMode, !Self.shouldBypassAV1PromptForDirectOpen() else {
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
                async let playabilityProbe = MediaIngestAssetProbe.load(from: sourceAsset)
                async let detectedContainer = Task.detached(priority: .userInitiated) {
                    MediaContainerSniffer.container(at: url)
                }.value
                let (sourceMetadata, isAV1, inspection, playability, container) = await (
                    metadataLoad,
                    av1Detection,
                    compatibilityInspection,
                    playabilityProbe,
                    detectedContainer
                )
                guard !Task.isCancelled else { return }
                let inspectedCodec = inspection?.codec ?? .unknown
                // Keep a bounded CodecID fallback for damaged or unsupported
                // Matroska sources that the primary libwebm inspection cannot
                // identify.
                let matroskaCodec = inspectedCodec == .unknown
                    && MediaIngestCodecPolicy.isUnsupportedContainer(container)
                    ? await Task.detached(priority: .userInitiated) {
                        MatroskaCodecIDSniffer.codec(at: url)
                    }.value
                    : nil
                guard !Task.isCancelled else { return }
                let compatibilityCodec = inspectedCodec == .unknown
                    ? (matroskaCodec?.codec ?? .unknown)
                    : inspectedCodec
                let probe = MediaIngestCodecProbe(
                    container: container,
                    videoCodec: isAV1 ? .av1 : compatibilityCodec,
                    codecFourCC: nonEmptyFourCC(
                        playability.codecFourCC,
                        fallback: inspection?.codecFourCC
                            ?? matroskaCodec?.fourCC
                            ?? (isAV1 ? "av01" : "")
                    ),
                    isPlayable: playability.isPlayable,
                    hasVideoTrack: playability.hasVideoTrack,
                    hardwareDecodeSupported: MediaCodecCapabilityProbe.supportsHardwareDecode(
                        for: isAV1 ? .av1 : compatibilityCodec
                    )
                )
                let ingestPath = MediaIngestCodecPolicy.path(for: probe)
                self.logAutomation(
                    "media_ingest_codec_probe",
                    fields: MediaIngestCodecPolicy.automationFields(
                        for: probe,
                        path: ingestPath,
                        source: "file_direct",
                        filename: displayName
                    )
                )
                if ingestPath == .rejected {
                    // Never leave a silent black preview behind: AVFoundation
                    // cannot demux this container/codec pair at all.
                    self.presentUnsupportedMediaFormat(
                        codec: MediaVideoCodecNaming.canonicalName(fourCC: probe.codecFourCC),
                        container: probe.container.uppercased(),
                        allowsInteractivePrompts: allowsInteractivePrompts
                    )
                    return
                }
                if ingestPath == .conversionPrompt {
                    let sourceCodec: MediaCodecVideoCodec = isAV1 ? .av1 : compatibilityCodec
                    let sourceDuration = inspection?.durationSeconds ?? sourceMetadata.duration
                    let cacheLookup = await Task.detached(priority: .utility) {
                        AV1EncodedMediaCache.lookup(
                            sourceURL: url,
                            sourceDuration: sourceDuration,
                            sourceCodec: sourceCodec,
                            sourceContainer: probe.container,
                            outputCodec: .hevc,
                            outputContainer: .mp4,
                            conversionPolicyID: AV1EncodedMediaCachePolicy
                                .compatibilityPolicyID(
                                    sourceCodec: sourceCodec,
                                    sourceContainer: probe.container
                                )
                        )
                    }.value
#if DEBUG
                    MediaCompatibilityOpenTestSeams.cacheLookupDidFinish?(self)
#endif
                    // REVFIX1128 #12: the user may have picked another video
                    // or left the editor during the lookup.
                    guard !Task.isCancelled else { return }
                    switch cacheLookup {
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
                    guard allowsInteractivePrompts else {
                        self.statusMessage = AppUIStrings.subtitleVideoExportUnavailableMessage
                        return
                    }
                    self.presentAV1TranscodingPrompt(
                        sourceURL: url,
                        photoAsset: nil,
                        displayName: displayName,
                        sourceDuration: sourceDuration,
                        source: "file_direct",
                        sourceCodec: sourceCodec,
                        sourceContainer: probe.container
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
            skipAV1Prompt: Bool,
            allowsInteractivePrompts: Bool = true
        ) {
            let openDirectVideo = { [weak self] in
                guard let self else { return }
                self.stopAudioEnhancement()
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
                self.audioEnhancementSessionOwner.originalAsset = video.asset
            }

            self.mediaOpenPreparationTask?.cancel()
            self.mediaOpenPreparationTask = nil

            guard !skipAV1Prompt, !previewMode, !Self.shouldBypassAV1Prompt() else {
                openDirectVideo()
                return
            }

            let detectionTask = Task { [weak self] in
                guard let self else { return }
                async let av1Detection = self.detectAV1Codec(in: video.asset)
                async let playabilityProbe = MediaIngestAssetProbe.load(from: video.asset)
                let (isAV1, playability) = await (av1Detection, playabilityProbe)
                guard !Task.isCancelled else { return }
                let sourceCodec: MediaCodecVideoCodec = isAV1
                    ? .av1
                    : MediaCodecVideoCodec.from(label: playability.codecFourCC)
                let probe = MediaIngestCodecProbe(
                    container: (video.asset as? AVURLAsset)?.url.pathExtension ?? "",
                    videoCodec: sourceCodec,
                    codecFourCC: nonEmptyFourCC(
                        playability.codecFourCC,
                        fallback: isAV1 ? "av01" : ""
                    ),
                    isPlayable: playability.isPlayable,
                    hasVideoTrack: playability.hasVideoTrack,
                    hardwareDecodeSupported: MediaCodecCapabilityProbe.supportsHardwareDecode(
                        for: sourceCodec
                    )
                )
                let ingestPath = MediaIngestCodecPolicy.path(for: probe)
                self.logAutomation(
                    "media_ingest_codec_probe",
                    fields: MediaIngestCodecPolicy.automationFields(
                        for: probe,
                        path: ingestPath,
                        source: "photo_library",
                        filename: video.displayName
                    )
                )
                switch ingestPath {
                case .rejected:
                    self.presentUnsupportedMediaFormat(
                        codec: MediaVideoCodecNaming.canonicalName(fourCC: probe.codecFourCC),
                        container: probe.container.isEmpty
                            ? "PHOTOS"
                            : probe.container.uppercased(),
                        allowsInteractivePrompts: allowsInteractivePrompts
                    )
                case .conversionPrompt:
                    guard allowsInteractivePrompts else {
                        self.statusMessage = AppUIStrings.subtitleVideoExportUnavailableMessage
                        return
                    }
                    let sourceDuration = (try? await video.asset.load(.duration))
                        .map { FrameTimeQuantizer.seconds(from: $0) }
                        ?? 0
                    self.presentAV1TranscodingPrompt(
                        sourceURL: nil,
                        photoAsset: video,
                        displayName: video.displayName,
                        sourceDuration: sourceDuration,
                        source: "photo_library",
                        sourceCodec: sourceCodec == .unknown ? .av1 : sourceCodec,
                        sourceContainer: probe.container
                    )
                case .directEdit:
                    openDirectVideo()
                }
            }
            self.mediaOpenPreparationTask = detectionTask
        }

        /// Publishes the refusal to both the status log (iPad footer) and the
        /// modal alert (visible on Home and on the phone, which has no footer).
        private func presentUnsupportedMediaFormat(codec: String, container: String, allowsInteractivePrompts: Bool = true) {
            let prompt = UnsupportedMediaFormatPrompt(codec: codec, container: container)
            statusMessage = prompt.resolvedSourceText
            if allowsInteractivePrompts { unsupportedMediaFormatPrompt = prompt }
        }

        /// The measured four-character code wins; the container inspector (and
        /// finally the AV1 detector) only fill in when the platform could not
        /// read a format description at all.
        private nonisolated func nonEmptyFourCC(_ value: String, fallback: String) -> String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? fallback : trimmed
        }

        private func presentAV1TranscodingPrompt(
            sourceURL: URL?,
            photoAsset: PhotoLibraryVideoPlaybackAsset?,
            displayName: String,
            sourceDuration: TimeInterval,
            source: String,
            sourceCodec: MediaCodecVideoCodec,
            sourceContainer: String
        ) {
            av1TranscodingPrompt = AV1TranscodingAlertPromptState(
                sourceURL: sourceURL,
                photoAsset: photoAsset,
                displayName: displayName,
                sourceDuration: sourceDuration,
                sourceCodec: sourceCodec,
                sourceContainer: sourceContainer
            )
            statusMessage = AppUIStrings.transcodeRequired(codec: sourceCodec.displayName)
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

#if DEBUG
/// REVFIX1128 #12: test-only seams for the direct-file compatibility open.
@MainActor
enum MediaCompatibilityOpenTestSeams {
    /// Overrides the XCTest bypass of the AV1 prompt gate.
    static var bypassesAV1Prompt: Bool?
    /// Called on the main actor right after the conversion-cache lookup.
    static var cacheLookupDidFinish: ((ContentViewModel) -> Void)?
}
#endif
