import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        func loadVideo(from url: URL) {
            loadVideoDirectlyIfAllowed(
                from: url,
                displayName: url.lastPathComponent,
                skipAV1Prompt: false
            )
        }

        func loadPhotoLibraryVideo(_ video: PhotoLibraryVideoPlaybackAsset) {
            openPhotoLibraryVideoDirectlyIfAllowed(
                video,
                skipAV1Prompt: false
            )
        }

        func loadVideosAsNLEMulticlip(from urls: [URL]) {
            let videoURLs = urls.filter(PairedFileResolver.isVideoFile)
            guard videoURLs.count > 1 else {
                videoURLs.first.map(loadVideo(from:))
                return
            }

            mediaOpenPreparationTask?.cancel()
            statusMessage = AppUIStrings.loadedVideoMessage(videoURLs.count)
            let loadTask = Task { [weak self] in
                var drafts: [NLEBatchMediaOpenDraft] = []
                drafts.reserveCapacity(videoURLs.count)
                for url in videoURLs {
                    guard !Task.isCancelled else { return }
                    let asset = Self.previewAsset(for: url)
                    let metadata = await VideoFileMetadata.load(from: asset)
                    drafts.append(
                        NLEBatchMediaOpenDraft(
                            source: .file(url),
                            displayName: url.lastPathComponent,
                            metadata: metadata,
                            runtimeAsset: asset
                        )
                    )
                }
                await MainActor.run {
                    guard let self, !Task.isCancelled else { return }
                    _ = self.beginMediaLoadSession()
                    let didReplaceTimeline = self.replaceNLETimelineWithBatchMedia(
                        drafts,
                        reason: "file_picker_batch"
                    )
                    if didReplaceTimeline {
                        // Owner directive (2026-07): batch attach loads waveform only;
                        // no automatic VAD / cut-boundary analysis.
                        self.logMediaAttachAutoAnalysisSkipped(
                            entryPoint: "file_picker_batch",
                            waveformStarted: true
                        )
                    }
                    self.mediaOpenPreparationTask = nil
                }
            }
            mediaOpenPreparationTask = loadTask
        }

        func loadPhotoLibraryVideosAsNLEMulticlip(_ videos: [PhotoLibraryVideoPlaybackAsset]) {
            guard videos.count > 1 else {
                videos.first.map(loadPhotoLibraryVideo(_:))
                return
            }

            mediaOpenPreparationTask?.cancel()
            statusMessage = AppUIStrings.loadedVideoMessage(videos.count)
            let loadTask = Task { [weak self] in
                var drafts: [NLEBatchMediaOpenDraft] = []
                drafts.reserveCapacity(videos.count)
                for video in videos {
                    guard !Task.isCancelled else { return }
                    let metadata = await VideoFileMetadata.load(from: video.asset)
                    drafts.append(
                        NLEBatchMediaOpenDraft(
                            source: .photoLibrary(video.localIdentifier),
                            displayName: video.displayName,
                            metadata: metadata,
                            runtimeAsset: video.asset
                        )
                    )
                }
                await MainActor.run {
                    guard let self, !Task.isCancelled else { return }
                    _ = self.beginMediaLoadSession()
                    let didReplaceTimeline = self.replaceNLETimelineWithBatchMedia(
                        drafts,
                        reason: "photo_library_batch"
                    )
                    if didReplaceTimeline {
                        // Owner directive (2026-07): batch attach loads waveform only;
                        // no automatic VAD / cut-boundary analysis.
                        self.logMediaAttachAutoAnalysisSkipped(
                            entryPoint: "photo_library_batch",
                            waveformStarted: true
                        )
                    }
                    self.mediaOpenPreparationTask = nil
                }
            }
            mediaOpenPreparationTask = loadTask
        }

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
    
        func replaceSelectedVideoURL(with url: URL) {
            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedPhotoLibraryVideoIdentifier = nil
            loadedMediaRuntimeOverrides = nil
            _ = url.startAccessingSecurityScopedResource()
            selectedVideoURL = url
            recordBetaDeviceTestCurrentMediaReferenceIfNeeded(url: url)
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
            videoState = VideoPresentationState(
                currentTime: 0,
                duration: FrameClockSync.time(for: totalFrames, fps: fps),
                currentFrame: 0,
                totalFrames: totalFrames,
                fps: fps,
                resolution: metadata.resolution,
                sourceName: sourceName,
                details: metadata.details,
                sourceTimecode: metadata.sourceTimecode
            )
            playbackController.updateSourceFPS(fps)
            if needsPostMetadataImportedSubtitleNormalization {
                let quantized = quantizeSubtitleSegments(subtitles, fps: fps)
                let normalized = absorbingShortImportedSilenceGaps(in: quantized, fps: fps)
                subtitles = automaticallyAlignedImportedSubtitles(
                    normalized,
                    context: "video_metadata"
                )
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
            timelineCutBoundaryCandidates = .empty
            timelineMarkers = .empty
            logAutomation(
                "cut_boundary_candidate_store_updated",
                fields: [
                    "source": .string("plain_video"),
                    "status": .string("pending_low_resolution_prescan"),
                    "total_frames": .int(totalFrames),
                    "candidate_count": .int(0),
                    "cut_exact_candidate_count": .int(0),
                    "cut_detected_candidate_count": .int(0),
                    "immutable_candidate_array": .bool(true),
                    "drag_time_analysis_count": .int(0)
                ]
            )
            logAutomation(
                "media_codec_route_diagnostic",
                fields: Self.appendingCodecRouteAutomationFields(
                    to: [
                        "status": .string("ok"),
                        "source": .string("video_metadata"),
                        "source_codec": .string(metadata.details.codec ?? AppUIStrings.videoInfoUnknownValue),
                        "source_name": .string(sourceName)
                    ],
                    sourceCodecLabel: metadata.details.codec
                )
            )
            applyPendingNLETimelineMediaOpenIfNeeded(
                requestID: metadataRequestID,
                metadata: metadata,
                sourceName: sourceName
            )
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: "video_metadata")
            autoRepairImportedSubtitleErrorsIfNeeded(context: "video_metadata")
            createPreloadedVoiceInputPlaceholderIfNeeded()
            prewarmLoadedProjectEditingRuntime(source: "media_metadata_apply")
        }
    
        func applyProjectTimelineMetadata(_ mappedFields: AISSProjectMappedFields) {
            cancelBackgroundCutBoundaryDetection(reason: "project_timeline_metadata")
            let fps = FrameClockSync.normalizeFPS(mappedFields.primaryFPS)
            let totalFrames = max(0, mappedFields.totalFrames)
            let initialFrame = mappedFields.lastPlayheadFrame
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
            let cutBoundaryStore = TimelineCutBoundaryCandidateStore.projectMetadata(
                clips: mappedFields.clips,
                cutBoundaries: mappedFields.cutBoundaries,
                totalFrames: totalFrames
            )
            replaceNLETimeline(
                with: mappedFields.clips,
                selectedClipID: mappedFields.selectedNLEClipID ?? mappedFields.clips.first?.id,
                primaryFPS: fps
            )
            timelineCutBoundaryCandidates = cutBoundaryStore
            applyLoadedProjectMarkers(mappedFields.markers)
            logAutomation(
                "cut_boundary_candidate_store_updated",
                fields: [
                    "source": .string("project_clip_metadata"),
                    "status": .string(cutBoundaryStore.isEmpty ? "empty_no_stitched_clip_boundaries" : "ok"),
                    "clip_count": .int(mappedFields.clips.count),
                    "project_cut_boundary_count": .int(mappedFields.cutBoundaries.count),
                    "total_frames": .int(totalFrames),
                    "candidate_count": .int(cutBoundaryStore.count),
                    "cut_exact_candidate_count": .int(cutBoundaryStore.exactCount),
                    "cut_detected_candidate_count": .int(cutBoundaryStore.detectedCount),
                    "immutable_candidate_array": .bool(true),
                    "drag_time_analysis_count": .int(0)
                ]
            )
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
            let nleTimelineSource: NLELoadedMediaTimelineSource
            let playbackAsset: AVAsset
            let metadataAsset: AVAsset
            let runtimeOverrides: LoadedMediaRuntimeOverrides?
            let replaceSelection: () -> Void
            let playerLogContext: LoadedMediaPlayerLogContext
            let statusMessage: String
            let startWaveform: (UUID) -> Void
        }

        func makeLoadedMediaOpenContext(
            sourceName: String,
            nleTimelineSource: NLELoadedMediaTimelineSource,
            resolved: ResolvedVideoPlaybackAsset,
            replaceSelection: @escaping () -> Void,
            playerLogContext: LoadedMediaPlayerLogContext,
            statusMessage: String
        ) -> LoadedMediaOpenContext {
            LoadedMediaOpenContext(
                sourceName: sourceName,
                nleTimelineSource: nleTimelineSource,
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
            primaryMediaDisplayName = context.sourceName

            let loadSession = beginMediaLoadSession()
            beginPendingNLETimelineMediaOpen(
                requestID: loadSession.metadataRequestID,
                source: context.nleTimelineSource,
                sourceName: context.sourceName,
                runtimeAsset: context.playbackAsset
            )
    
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
                }
            )
            // Owner directive (2026-07): a media attach extracts the waveform only.
            // VAD (speech regions) and cut-boundary ("클립 분석") analysis no longer
            // start automatically on load — the user runs them explicitly from the
            // waveform VAD popup / 클립 분석 controls. Emit one skip row per attach so
            // the severed auto-analysis stays observable in the automation log.
            logMediaAttachAutoAnalysisSkipped(
                entryPoint: context.playerLogContext.playbackSource,
                waveformStarted: true
            )
            recordRecentMediaSessionIfPossible(reason: context.playerLogContext.event)
        }

        /// Owner directive (2026-07): a media attach only extracts the waveform;
        /// automatic VAD (speech-region) and cut-boundary ("클립 분석") analysis are
        /// severed for every load entry point. Emits one JSONL row per attach naming
        /// which auto-analyses were skipped so the change is observable and testable.
        /// `skipped` is comma-joined because `AutomationLogValue` has no array case
        /// (mirrors the `source_names` convention used elsewhere in the log).
        func logMediaAttachAutoAnalysisSkipped(entryPoint: String, waveformStarted: Bool) {
            logAutomation(
                "media_attach_auto_analysis_skipped",
                fields: [
                    "entry_point": .string(entryPoint),
                    "skipped": .string("vad,cut_boundary"),
                    "waveform_started": .bool(waveformStarted)
                ]
            )
        }

        func prepareLoadedMediaPlayer(for asset: AVAsset) {
            let sourceFPS = videoState.totalFrames > 0
                ? videoState.normalizedFPS
                : nil
            player = playbackController.preparePlayer(
                for: asset,
                disablePlayer: ProcessInfo.processInfo.environment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] == "1",
                sourceFPS: sourceFPS,
                onTimeUpdate: { [weak self] currentTime, _ in
                    guard let self else { return }
                    self.syncPlaybackState(currentTime: currentTime)
                    self.setPlaybackActive(self.playbackController.isPlaying)
                },
                onPlaybackDiagnostic: { [weak self] event in
                    Task { @MainActor in
                        self?.logPlaybackDiagnosticEvent(event)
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
            source: String? = nil,
            additionalFields: [String: AutomationLogValue] = [:]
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
            fields.merge(additionalFields) { _, new in new }
            logAutomation(event, fields: fields)
        }
    
        func prepareLoadedMediaPlayerIfNeeded(
            for asset: AVAsset,
            requestID: UUID,
            event: String,
            filename: String,
            playbackSource: String,
            source: String? = nil,
            additionalFields: [String: AutomationLogValue] = [:]
        ) {
            let apply: @MainActor () -> Void = { [weak self] in
                guard let self else { return }
                self.prepareLoadedMediaPlayer(for: asset)
                self.logLoadedMedia(
                    event: event,
                    filename: filename,
                    playbackSource: playbackSource,
                    source: source,
                    additionalFields: additionalFields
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
            startWaveform: () -> Void
        ) {
            self.statusMessage = statusMessage
            startMetadataLoad(
                from: metadataAsset,
                requestID: metadataRequestID,
                sourceName: sourceName
            )
            startWaveform()
        }
    
        func startMetadataLoad(from asset: AVAsset, requestID: UUID, sourceName: String) {
            metadataLoadTask?.cancel()
            cancelBackgroundCutBoundaryDetection(reason: "metadata_load_started")
            cancelSpeakerDiarization(reason: "metadata_load_started")
            metadataLoadTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds)
                guard !Task.isCancelled else { return }
                let metadata = await VideoFileMetadata.load(from: asset)
                await MainActor.run {
                    guard let self, self.metadataRequestID == requestID else { return }
                    self.applyVideoMetadata(metadata, sourceName: sourceName)
                    // Owner directive (2026-07): do NOT auto-run cut-boundary
                    // ("클립 분석") detection on load. The low-resolution prescan is
                    // reached only through the explicit 클립 분석 run now; a media
                    // attach loads the waveform and keeps any persisted cut markers.
                    // (The prescan helper is retained for the explicit/device-test
                    // callers; it is simply no longer invoked from the load path.)
                }
            }
        }

        func waitForWaveformReadinessForCutScan(
            requestID: UUID,
            sourceName: String,
            totalFrames: Int
        ) async {
            guard metadataRequestID == requestID,
                  videoState.sourceName == sourceName,
                  videoState.totalFrames == totalFrames,
                  waveformLoadState.isLoading,
                  waveformPartialReadyUptime == nil,
                  waveformCache.isEmpty else {
                return
            }
            let waiterID = UUID()
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    guard !Task.isCancelled,
                          metadataRequestID == requestID,
                          videoState.sourceName == sourceName,
                          videoState.totalFrames == totalFrames,
                          waveformLoadState.isLoading,
                          waveformPartialReadyUptime == nil,
                          waveformCache.isEmpty else {
                        continuation.resume()
                        return
                    }
                    resumePendingCutBoundaryWaveformReadinessWaiter()
                    cutBoundaryWaveformReadinessWaiter = (waiterID, continuation)
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    self?.resumePendingCutBoundaryWaveformReadinessWaiter(id: waiterID)
                }
            }
        }

        func resumePendingCutBoundaryWaveformReadinessWaiter(id: UUID? = nil) {
            guard let waiter = cutBoundaryWaveformReadinessWaiter,
                  id == nil || waiter.id == id else {
                return
            }
            cutBoundaryWaveformReadinessWaiter = nil
            waiter.continuation.resume()
        }

        func startBackgroundCutBoundaryDetectionIfPossible(
            asset: AVAsset?,
            requestID: UUID?,
            sourceName: String,
            fps: Double,
            totalFrames: Int,
            duration: TimeInterval
        ) {
            cancelBackgroundCutBoundaryDetection(reason: "new_scan_started")
            cutBoundaryDetectionLastStatus = "idle"
            cutBoundaryDetectionLastSampleCount = 0
            guard let asset, let requestID, totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "skipped"
                logAutomation(
                    "cut_boundary_background_scan_skipped",
                    fields: [
                        "source": .string("low_resolution_prescan"),
                        "status": .string("missing_asset_or_empty_timeline"),
                        "source_name": .string(sourceName),
                        "total_frames": .int(totalFrames),
                        "drag_time_analysis_count": .int(0)
                    ]
                )
                return
            }

            cutBoundaryDetectionLastStatus = "waiting_for_waveform"
            let dependencyWaitStartedAt = ProcessInfo.processInfo.systemUptime
            cutBoundaryDetectionTask = Task(
                priority: AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            ) { [weak self] in
                guard let self else { return }
                await self.waitForWaveformReadinessForCutScan(
                    requestID: requestID,
                    sourceName: sourceName,
                    totalFrames: totalFrames
                )
                guard !Task.isCancelled,
                      self.metadataRequestID == requestID,
                      self.videoState.sourceName == sourceName,
                      self.videoState.totalFrames == totalFrames else {
                    return
                }
                let scanStartUptime = ProcessInfo.processInfo.systemUptime
                let dependencyWaitElapsedMS = max(
                    0,
                    Int(((scanStartUptime - dependencyWaitStartedAt) * 1_000).rounded())
                )
                let postPartialStartDelayMS: Int
                if let partialReadyUptime = self.waveformPartialReadyUptime,
                   partialReadyUptime >= dependencyWaitStartedAt {
                    postPartialStartDelayMS = max(
                        0,
                        Int(((scanStartUptime - partialReadyUptime) * 1_000).rounded())
                    )
                } else {
                    postPartialStartDelayMS = 0
                }
                self.cutBoundaryDetectionLastStatus = "started"
                self.logAutomation(
                    "cut_boundary_background_scan_started",
                    fields: [
                        "source": .string("low_resolution_prescan"),
                        "source_name": .string(sourceName),
                        "total_frames": .int(totalFrames),
                        "fps": .double(fps),
                        "duration_sec": .double(duration),
                        "waited_for_waveform_ms": .int(dependencyWaitElapsedMS),
                        "waveform_dependency_wait_elapsed_ms": .int(dependencyWaitElapsedMS),
                        "post_partial_start_delay_ms": .int(postPartialStartDelayMS),
                        "waveform_readiness_source": .string(
                            self.waveformPartialReadyUptime == nil ? "final_or_existing" : "partial"
                        ),
                        "drag_time_analysis_count": .int(0)
                    ]
                )
                let result = await VideoCutBoundaryBackgroundDetector.detect(
                    in: asset,
                    fps: fps,
                    totalFrames: totalFrames,
                    duration: duration
                )
                await MainActor.run {
                    guard self.metadataRequestID == requestID,
                          self.videoState.sourceName == sourceName,
                          self.videoState.totalFrames == totalFrames
                    else {
                        self.logAutomation(
                            "cut_boundary_background_scan_stale",
                            fields: [
                                "source": .string("low_resolution_prescan"),
                                "source_name": .string(sourceName),
                                "detected_frame_count": .int(result.frames.count),
                                "sample_count": .int(result.sampleCount),
                                "drag_time_analysis_count": .int(0),
                                "status": .string("stale_result_ignored")
                            ]
                        )
                        self.cutBoundaryDetectionLastStatus = "stale"
                        self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                        return
                    }

                    let previousExactCount = self.timelineCutBoundaryCandidates.exactCount
                    let previousExactFrames = self.timelineCutBoundaryCandidates.exactFrames
                    let store = self.timelineCutBoundaryCandidates.mergingDetected(
                        frames: result.frames,
                        totalFrames: totalFrames
                    )
                    let preservedExistingExactFrames = previousExactFrames.isSubset(of: store.exactFrames)
                    self.timelineCutBoundaryCandidates = store
                    self.cutBoundaryDetectionLastStatus = store.isEmpty ? "empty_no_detected_cuts" : "ok"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "cut_boundary_background_scan_completed",
                        fields: [
                            "source": .string("low_resolution_prescan"),
                            "source_name": .string(sourceName),
                            "detected_frame_count": .int(result.frames.count),
                            "sample_count": .int(result.sampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string("ok"),
                            "drag_time_analysis_count": .int(0)
                        ]
                    )
                    self.logAutomation(
                        "cut_boundary_candidate_store_updated",
                        fields: [
                            "source": .string("low_resolution_prescan"),
                            "status": .string(store.isEmpty ? "empty_no_detected_cuts" : "ok"),
                            "total_frames": .int(totalFrames),
                            "candidate_count": .int(store.count),
                            "cut_exact_candidate_count": .int(store.exactCount),
                            "cut_detected_candidate_count": .int(store.detectedCount),
                            "sample_count": .int(result.sampleCount),
                            "preserved_existing_exact_candidates": .bool(store.exactCount >= previousExactCount),
                            "preserved_existing_exact_candidate_frames": .bool(preservedExistingExactFrames),
                            "immutable_candidate_array": .bool(true),
                            "drag_time_analysis_count": .int(0)
                        ]
                    )
                    self.cutBoundaryDetectionTask = nil
                }
            }
        }

        func cancelBackgroundCutBoundaryDetection(reason: String) {
            guard cutBoundaryDetectionTask != nil else { return }
            let wasClipAnalysis = cutBoundaryDetectionLastStatus == "clip_analysis_started"
                || clipAnalysisProgress != nil
            cutBoundaryDetectionTask?.cancel()
            resumePendingCutBoundaryWaveformReadinessWaiter()
            cutBoundaryDetectionTask = nil
            clipAnalysisProgress = nil
            cutBoundaryDetectionLastStatus = "cancelled"
            logAutomation(
                "cut_boundary_background_scan_cancelled",
                fields: [
                    "source": .string(
                        wasClipAnalysis ? "clip_analysis_precise_detection" : "low_resolution_prescan"
                    ),
                    "reason": .string(reason),
                    "drag_time_analysis_count": .int(0),
                    "status": .string("cancelled")
                ]
            )
            // No-op when the cancelled task was an untracked low-resolution
            // prescan; closes both standalone clip analysis and the cut lane
            // paired with a manual VAD continued-analysis session.
            ContinuedAnalysisTaskCoordinator.shared.finish(
                .videoCutAnalysis,
                success: false
            )
        }
    
        static func previewAsset(for url: URL) -> AVURLAsset {
            VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
            return AVURLAsset(
                url: url,
                options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
            )
        }
}
