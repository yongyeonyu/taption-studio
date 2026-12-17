import AVFoundation
import FinalierDecorKit
import Foundation

extension ContentViewModel {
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

        // Files and Photos can also append to an existing timeline or
        // attach media to a project. Those paths keep the current decoration.
        func resetDecorForNewMediaIfNeeded() {
            guard nleTimelineClips.isEmpty, loadedAISSProjectURL == nil,
                  projectEditableFinalTrackURL == nil, selectedSrtURL == nil,
                  subtitles.isEmpty, closedEditorRestorePoints.isEmpty else { return }
            decor.load(.init())
        }

        func openLoadedMedia(using context: LoadedMediaOpenContext) {
            cancelBackgroundCutBoundaryDetection(
                reason: "media_open_started",
                restoresProgressivePlayback: false
            )
            beginSpeechAnalysisProjectTransition(reason: "media_open")
            // A new media project uses the user's explicitly saved choices.
            // Existing project snapshots are restored by the project-open owner.
            let savedDefaults = editorInterfaceUserSettingsStore.load(defaultSettings: .factoryDefault)
            editorInterfaceSettings = editorInterfaceSettings
                .applyingAutoCaptionFeatureGates(from: savedDefaults)
            clearCombinedAutoCaptionMenuRunSummary(reason: "media_open")
            playbackController.clear()
            player = nil
            resetDecorForNewMediaIfNeeded()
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

        func prepareLoadedMediaPlayer(
            for asset: AVAsset,
            videoComposition: AVVideoComposition? = nil,
            audioMix: AVAudioMix? = nil
        ) {
            // Attaching media starts a new session, so a close snapshot from the
            // previous one can never be restored again (the restore itself
            // clears the snapshot before it reaches this call). Release its
            // security-scoped leases here instead of holding them for the
            // lifetime of the process.
            discardClosedEditorRestorePoint(reason: "media_attached", kind: .video)
            let sourceFPS = videoState.totalFrames > 0
                ? videoState.normalizedFPS
                : nil
            // Owner 668: the trackpad shuttle plays this same media through its
            // own audio-only player. Registering here (the single media-attach
            // choke point) keeps the shuttle from ever sounding the previous
            // project's asset; a nil registration simply means "silent".
            TrackpadShuttleAudioPlayer.shared.register(asset: asset)
            player = playbackController.preparePlayer(
                for: asset,
                disablePlayer: ProcessInfo.processInfo.environment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] == "1",
                sourceFPS: sourceFPS,
                videoComposition: videoComposition,
                audioMix: audioMix,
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
            let deferredDelayNanoseconds = VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds
            // Detached on purpose: with SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor
            // the previous inherited-context `Task` kept the whole serial
            // metadata sweep — every sequential AVFoundation await plus the
            // synchronous AVAssetReader timecode scan — resuming on the main
            // actor, where a busy media open queues each resumption behind UI
            // work (build-538 photos open: an 11.6 s log gap between
            // `photo_video_loaded` and `cut_boundary_candidate_store_updated`).
            // Two phases: the timeline-critical core (duration/fps/resolution —
            // exact, from the same AVFoundation properties as before) applies
            // as soon as it arrives; the display-only supplement (codec/audio/
            // camera/timecode details) lands afterwards without blocking the
            // timeline. Each phase logs `media_metadata_load_stage` rows so the
            // next device log names the dominant stage.
            metadataLoadTask = Task.detached(priority: .userInitiated) { [weak self] in
                try? await Task.sleep(nanoseconds: deferredDelayNanoseconds)
                guard !Task.isCancelled else { return }
                let coreStartedAt = ProcessInfo.processInfo.systemUptime
                let core = await VideoFileMetadata.loadCore(from: asset)
                let coreElapsedMilliseconds = Self.mediaMetadataElapsedMilliseconds(since: coreStartedAt)
                guard !Task.isCancelled else { return }
                let metadata = core.metadata
                await MainActor.run { [weak self] in
                    guard let self, self.metadataRequestID == requestID else { return }
                    self.logMediaMetadataLoadStages(
                        core.timings,
                        phase: "core",
                        phaseElapsedMilliseconds: coreElapsedMilliseconds,
                        deferredDelayMilliseconds: Int(deferredDelayNanoseconds / 1_000_000),
                        sourceName: sourceName
                    )
                    self.applyVideoMetadata(metadata, sourceName: sourceName)
                    // Owner directive (2026-07): do NOT auto-run cut-boundary
                    // ("클립 분석") detection on load. The low-resolution prescan is
                    // reached only through the explicit 클립 분석 run now; a media
                    // attach loads the waveform and keeps any persisted cut markers.
                    // (The prescan helper is retained for the explicit/device-test
                    // callers; it is simply no longer invoked from the load path.)
                }
                guard !Task.isCancelled else { return }
                let supplementStartedAt = ProcessInfo.processInfo.systemUptime
                let supplement = await VideoFileMetadata.loadSupplement(
                    from: asset,
                    fps: metadata.fps,
                    hasVideoTrack: core.hasVideoTrack
                )
                let supplementElapsedMilliseconds = Self.mediaMetadataElapsedMilliseconds(since: supplementStartedAt)
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self, self.metadataRequestID == requestID else { return }
                    self.logMediaMetadataLoadStages(
                        supplement.timings,
                        phase: "supplement",
                        phaseElapsedMilliseconds: supplementElapsedMilliseconds,
                        deferredDelayMilliseconds: 0,
                        sourceName: sourceName
                    )
                    self.applyVideoMetadataDetails(
                        supplement.details,
                        sourceTimecode: supplement.sourceTimecode,
                        sourceName: sourceName
                    )
                }
            }
        }
}
