import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import FinalierProjectFormatKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
extension ContentViewModelTests {
    @Test func vadSilenceAutoDeleteBuildsTrimmedRecognitionAssetAndOneUndo() async throws {
        let url = temporaryNLEVideoURL(filename: "vad-silence-one-survivor.mov")
        try await makeTinyNLEVideo(at: url, frameCount: 60)
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = url
        model.videoState = VideoPresentationState(
            currentTime: 1.5, duration: 2, currentFrame: 45,
            totalFrames: 60, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: url.lastPathComponent
        )
        model.nleTimelinePrimaryFPS = 30
        let clip = makeNLESaveClip(
            id: "vad-source", order: 0, sourcePath: url.path,
            startFrame: 0, endFrame: 60, sourceStartFrame: 0,
            sourceEndFrame: 60, sourceMediaFrameCount: 60, fps: 30
        )
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: url)]
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.5, end: 1.5)]
        model.waveformSpeechRegionLoadState = .loaded(
            requestID: UUID(), rangeCount: 1, detectorLabel: "fixture"
        )
        model.silenceCutSplitEnabled = true
        model.silenceCutAutoDeleteEnabled = true
        model.silenceCutMinimumSeconds = 0.3
        model.silenceCutSpeechGuardSeconds = 0.1
        let undoCount = model.subtitleEditHistory.undoCount

        #expect(await model.applySilenceCutEditsAfterVAD())
        #expect(model.nleTimelineClips.count == 1)
        #expect(model.nleTimelineClips[0].sourceStartFrame == 12)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 48)
        #expect(model.videoState.totalFrames == 36)
        #expect(model.videoState.currentFrame == 33)
        #expect(model.subtitleEditHistory.undoCount == undoCount + 1)
        #expect(model.currentWhisperMenuRecognitionSource()?.recognitionMediaSource == "nle_player_asset")
        let duration = try await model.player?.currentItem?.asset.load(.duration)
        #expect(duration.map { abs(CMTimeGetSeconds($0) - 1.2) < 0.000001 } == true)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.sourceFrameCount) == [60])
        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.sourceFrameCount) == [36])
        model.exitEditorSession()
    }

    @Test func vadSilenceSplitKeepsSourceDurationAndExcludesNewEdgesFromAutoSnap() async throws {
        let url = temporaryNLEVideoURL(filename: "vad-silence-split-only.mov")
        try await makeTinyNLEVideo(at: url, frameCount: 120)
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = url
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 4, currentFrame: 0,
            totalFrames: 120, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: url.lastPathComponent
        )
        model.nleTimelinePrimaryFPS = 30
        let clip = makeNLESaveClip(
            id: "vad-source", order: 0, sourcePath: url.path,
            startFrame: 0, endFrame: 120, sourceStartFrame: 0,
            sourceEndFrame: 120, sourceMediaFrameCount: 120, fps: 30
        )
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: url)]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0, end: 1),
            WaveformSpeechRange(start: 2, end: 4)
        ]
        model.waveformSpeechRegionLoadState = .loaded(
            requestID: UUID(), rangeCount: 2, detectorLabel: "fixture"
        )
        model.silenceCutSplitEnabled = true
        model.silenceCutAutoDeleteEnabled = false

        #expect(await model.applySilenceCutEditsAfterVAD())
        #expect(model.nleTimelineClips.map { $0.timelineEndFrame - $0.timelineStartFrame }
            == [36, 18, 66])
        #expect(model.videoState.totalFrames == 120)
        #expect(model.timelineCutBoundaryCandidates.exactFrames == Set([36, 54]))
        #expect(model.timelineCutBoundaryCandidates.subtitleAutoSnapFrames.isEmpty)
        let duration = try await model.player?.currentItem?.asset.load(.duration)
        #expect(duration.map { abs(CMTimeGetSeconds($0) - 4) < 0.000001 } == true)
        model.exitEditorSession()
    }

    @Test func editedQueueSingleTrimUsesCompositionRecognitionSource() async throws {
        let url = temporaryNLEVideoURL(filename: "queue-single-trim.mov")
        try await makeTinyNLEVideo(at: url, frameCount: 30)
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 0.5, currentFrame: 0,
            totalFrames: 15, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: url.lastPathComponent
        )
        model.nleTimelinePrimaryFPS = 30
        let clip = makeNLESaveClip(
            id: "queue-trim", order: 0, sourcePath: url.path,
            startFrame: 0, endFrame: 15, sourceStartFrame: 6,
            sourceEndFrame: 21, sourceMediaFrameCount: 30, fps: 30
        )
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: url)]
        model.scheduleNLEMultisourcePlayerRebuild(reason: "unit_single_default")
        #expect(model.nleMultisourceCompositionTask == nil)
        model.scheduleNLEMultisourcePlayerRebuild(
            reason: "unit_queue_single_trim", forcesEditedQueueComposition: true
        )
        if let task = model.nleMultisourceCompositionTask { await task.value }
        #expect(model.currentWhisperMenuRecognitionSource()?.recognitionMediaSource == "nle_player_asset")
        let duration = try await model.player?.currentItem?.asset.load(.duration)
        #expect(duration.map { abs(CMTimeGetSeconds($0) - 0.5) < 0.000001 } == true)
        model.exitEditorSession()
    }

    @Test func nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = await MainActor.run {
            ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
        }

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let event = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("media_open")
        }
        #expect(event?.1["clip_count"] == .int(2))
        #expect(event?.1["timeline_track_count"] == .int(1))
        #expect(event?.1["composition_video_track_count"] == .int(1))
        #expect(event?.1["composition_video_segment_count"] == .int(2))
        #expect(event?.1["is_player_ready"] == .bool(true))
        #expect(hasNonnegativeIntegerField("composition_rebuild_elapsed_ms", in: event?.1 ?? [:]))
        let waveformReloadEvent = recorder.events.last { event, fields in
            event == "nle_multisource_waveform_reload_requested" &&
                fields["reason"] == .string("media_open")
        }
        #expect(waveformReloadEvent?.1["source_id"] == .string("nle_multisource_composition"))
        guard case .string(let waveformCacheKey)? = waveformReloadEvent?.1["cache_key"] else {
            Issue.record("Expected NLE waveform cache key.")
            return
        }
        #expect(waveformCacheKey.hasPrefix("nle|v4|timeline_fps=30000|"))
        #expect(waveformCacheKey.contains("id=clip_0_first"))
        #expect(waveformCacheKey.contains("id=clip_1_second"))
        #expect(waveformCacheKey.contains("timeline=0-30"))
        #expect(waveformCacheKey.contains("timeline=30-60"))
        #expect(waveformReloadEvent?.1["status"] == .string("starting_on_composition"))

        await MainActor.run {
            let playerAsset = model.player?.currentItem?.asset
            #expect(playerAsset is AVMutableComposition)
            if case .runtimeAsset(let runtimeAsset)? = model.burnedSubtitleVideoExportSource {
                if let playerAsset {
                    #expect(runtimeAsset.asset === playerAsset)
                } else {
                    Issue.record("Expected prepared player asset for NLE export source.")
                }
                #expect(runtimeAsset.asset is AVMutableComposition)
                #expect(runtimeAsset.displayName == "2 clips")
                #expect(runtimeAsset.sourceID.contains("clip_0_first"))
                #expect(runtimeAsset.sourceID.contains("clip_1_second"))
            } else {
                Issue.record("Expected NLE runtime asset export source after composition rebuild.")
            }
            #expect(model.videoState.totalFrames == 60)
            #expect(model.videoState.currentFrame == 30)

            model.selectedVideoURL = firstURL
            model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
                exportSource: nil,
                waveformSourceID: "nle_multisource_composition",
                waveformCacheKey: waveformCacheKey
            )
            #expect(model.burnedSubtitleVideoExportSource == nil)
        }
    }

    @Test func nleSeekPreviewResolutionDeduplicatesSharedPhotoSource() {
        let model = ContentViewModel(previewMode: false)
        let identifier = "preview-dedupe-\(UUID().uuidString)/L0/001"
        let first = makeNLEPhotoClip(
            id: "preview_dedupe_first",
            order: 0,
            identifier: identifier,
            startFrame: 0,
            endFrame: 30,
            sourceEndFrame: 30,
            sourceMediaFrameCount: 60
        )
        let second = makeNLEPhotoClip(
            id: "preview_dedupe_second",
            order: 1,
            identifier: identifier,
            startFrame: 30,
            endFrame: 60,
            sourceStartFrame: 30,
            sourceEndFrame: 60,
            sourceMediaFrameCount: 60
        )
        let sharedAsset = AVMutableComposition()
        let resolution = model.resolveNLESeekOptimizedPreviews(
            clips: [first, second],
            runtimeAssets: [
                first.id: sharedAsset,
                second.id: sharedAsset
            ],
            runtimeSourceURLs: [:]
        )
        #expect(resolution.eligibleSourceCount == 1)
        #expect(resolution.cachedSourceCount == 0)
        #expect(resolution.cachedAssetsByClipID.isEmpty)
        #expect(resolution.generationRequests.count == 1)
    }

    @Test func nleSeekPreviewCacheReplacesOnlyPlayerComposition()
        async throws
    {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "original-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "original-second.mov")
        let firstPreviewURL = temporaryNLEVideoURL(
            filename: "preview-first.mp4"
        )
        let secondPreviewURL = temporaryNLEVideoURL(
            filename: "preview-second.mp4"
        )
        defer {
            try? FileManager.default.removeItem(
                at: firstURL.deletingLastPathComponent()
            )
            try? FileManager.default.removeItem(
                at: secondURL.deletingLastPathComponent()
            )
            try? FileManager.default.removeItem(
                at: firstPreviewURL.deletingLastPathComponent()
            )
            try? FileManager.default.removeItem(
                at: secondPreviewURL.deletingLastPathComponent()
            )
        }
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)
        try await makeTinyNLEVideo(
            at: firstPreviewURL,
            width: 80,
            height: 46,
            frameCount: 30
        )
        try await makeTinyNLEVideo(
            at: secondPreviewURL,
            width: 80,
            height: 46,
            frameCount: 30
        )

        let clips = [
            makeNLESaveClip(
                id: "preview_first",
                order: 0,
                sourcePath: firstURL.path,
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            ),
            makeNLESaveClip(
                id: "preview_second",
                order: 1,
                sourcePath: secondURL.path,
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 30
            )
        )
        let firstKey = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: ContentViewModel.nleRuntimeSourceKey(for: firstURL),
                sourceURL: firstURL,
                sourceDuration: 1
            )
        )
        let secondKey = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: ContentViewModel.nleRuntimeSourceKey(for: secondURL),
                sourceURL: secondURL,
                sourceDuration: 1
            )
        )
        let firstCachedURL = try NLESeekOptimizedPreviewCache.store(
            generatedURL: firstPreviewURL,
            sourceKey: firstKey,
            sourceFPS: 30,
            sourceTotalFrames: 30,
            plan: plan
        )
        let secondCachedURL = try NLESeekOptimizedPreviewCache.store(
            generatedURL: secondPreviewURL,
            sourceKey: secondKey,
            sourceFPS: 30,
            sourceTotalFrames: 30,
            plan: plan
        )
        defer {
            try? FileManager.default.removeItem(
                at: firstCachedURL.deletingLastPathComponent()
            )
            try? FileManager.default.removeItem(
                at: secondCachedURL.deletingLastPathComponent()
            )
        }

        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.nleRuntimeAssetByClipID = [
            clips[0].id: AVURLAsset(url: firstURL),
            clips[1].id: AVURLAsset(url: secondURL)
        ]
        model.scheduleNLEMultisourcePlayerRebuild(
            reason: "unit_seek_preview_player_only"
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"]
                        == .string("unit_seek_preview_player_only")
            }
        ))
        let completed = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed"
                && fields["reason"]
                    == .string("unit_seek_preview_player_only")
        }
        #expect(
            completed?.1["nle_seek_preview_playback_active"] == .bool(true)
        )
        #expect(
            completed?.1["nle_seek_preview_cached_source_count"] == .int(2)
        )
        #expect(
            completed?.1["nle_seek_preview_cached_clip_count"] == .int(2)
        )
        #expect(
            completed?.1["nle_seek_preview_generation_request_count"]
                == .int(0)
        )
        #expect(model.nleSeekOptimizedPreviewRuntimeState.playbackUsesCache)
        #expect(
            model.nleSeekOptimizedPreviewRuntimeState.generationStatus
                == "cache_hit"
        )

        let playerAsset = try #require(model.player?.currentItem?.asset)
        guard case .runtimeAsset(let exportRuntimeAsset)? =
            model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected original NLE export runtime asset.")
            return
        }
        #expect(playerAsset !== exportRuntimeAsset.asset)
        #expect(
            model.loadedMediaRuntimeOverrides?.waveformSourceID
                == "nle_multisource_composition"
        )
        let playerTrack = try #require(
            try await playerAsset.loadTracks(withMediaType: .video).first
        )
        let exportTrack = try #require(
            try await exportRuntimeAsset.asset.loadTracks(
                withMediaType: .video
            ).first
        )
        let playerNaturalSize = try await playerTrack.load(.naturalSize)
        let exportNaturalSize = try await exportTrack.load(.naturalSize)
        let playerSegments = try await playerTrack.load(.segments)
        let exportSegments = try await exportTrack.load(.segments)
        #expect(playerNaturalSize == CGSize(width: 80, height: 46))
        #expect(exportNaturalSize == CGSize(width: 160, height: 90))
        #expect(playerSegments.count == 2)
        #expect(exportSegments.count == 2)
    }

    @Test func nleEnhancedPlaybackKeepsFilteredAudioWhenPreviewCacheHits()
        async throws
    {
        let recorder = AutomationEventRecorder()
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("nle-audio-export-contract-\(UUID().uuidString)", isDirectory: true)
        let videoOnlyURL = rootURL.appendingPathComponent("video-only.mov")
        let originalAudioURL = rootURL.appendingPathComponent("original-audio.caf")
        let sourceURL = rootURL.appendingPathComponent("source.mov")
        let previewURL = rootURL.appendingPathComponent("preview.mp4")
        let derivativeURL = rootURL.appendingPathComponent("derived-audio.m4a")
        let projectURL = rootURL.appendingPathComponent("Project.finalier")
        try FileManager.default.createDirectory(
            at: rootURL,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try await makeTinyNLEVideo(at: videoOnlyURL, frameCount: 30)
        try makeNLEOriginalAudio(at: originalAudioURL)
        try await makeNLEAudioVideoSource(
            videoURL: videoOnlyURL,
            audioURL: originalAudioURL,
            outputURL: sourceURL
        )
        try await makeTinyNLEVideo(
            at: previewURL,
            width: 80,
            height: 46,
            frameCount: 30
        )

        let run = AudioEnhancementRunCoordinator().begin()
        let derivative = try AudioEnhancementALACDerivativeStore().render(
            mediaURL: sourceURL,
            settings: AudioEnhancementSettings(
                engine: .taptionClearVoice,
                noiseReductionLevel: 10,
                speechEnhancementLevel: 5
            ),
            destinationURL: derivativeURL,
            run: run
        )
        let source = AudioEnhancementAssetStore.SourceIdentity(
            mediaIdentity: sourceURL.standardizedFileURL.path,
            audioTrackIdentity: derivative.metadata.audioTrackIdentity,
            projectRevision: derivative.metadata.projectRevision,
            originalMediaSHA256: derivative.metadata.originalMediaSHA256
        )
        let installed = try AudioEnhancementAssetStore.install(
            derivative: derivative,
            source: source,
            run: run,
            projectURL: projectURL
        )
        let derivedPayloadURL = AudioEnhancementAssetStore.payloadURL(
            projectURL: projectURL,
            source: source,
            filename: installed.manifest.payloadFilename
        )
        #expect(derivative.metadata.changedSampleCount > 0)

        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 30
            )
        )
        let cacheKey = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: ContentViewModel.nleRuntimeSourceKey(for: sourceURL),
                sourceURL: sourceURL,
                sourceDuration: 1
            )
        )
        let cachedPreviewURL = try NLESeekOptimizedPreviewCache.store(
            generatedURL: previewURL,
            sourceKey: cacheKey,
            sourceFPS: 30,
            sourceTotalFrames: 30,
            plan: plan
        )
        defer {
            try? FileManager.default.removeItem(
                at: cachedPreviewURL.deletingLastPathComponent()
            )
        }

        let clips = [
            makeNLESaveClip(
                id: "audio_contract_first",
                order: 0,
                sourcePath: sourceURL.path,
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            ),
            makeNLESaveClip(
                id: "audio_contract_second",
                order: 1,
                sourcePath: sourceURL.path,
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.loadedAISSProjectURL = projectURL
        model.selectedVideoURL = sourceURL
        model.restoreAudioEnhancementOnProjectOpen(
            projectURL: projectURL,
            sourceMediaURL: sourceURL
        )
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "enhanced audio contract"
        )
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.nleRuntimeAssetByClipID = clips.reduce(into: [:]) { assets, clip in
            assets[clip.id] = AVURLAsset(url: sourceURL)
        }
        model.scheduleNLEMultisourcePlayerRebuild(
            reason: "unit_enhanced_audio_export_contract"
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"]
                        == .string("unit_enhanced_audio_export_contract")
            }
        ))
        #expect(model.nleSeekOptimizedPreviewRuntimeState.playbackUsesCache)

        let playerAsset = try #require(model.player?.currentItem?.asset)
        guard case .runtimeAsset(let exportRuntimeAsset)? =
                model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected original NLE export runtime asset.")
            return
        }
        let exportAudioURLs = try await nleTrackSourceURLs(
            in: exportRuntimeAsset.asset,
            mediaType: .audio
        )
        let playbackAudioURLs = try await nleTrackSourceURLs(
            in: playerAsset,
            mediaType: .audio
        )
        let playbackVideoURLs = try await nleTrackSourceURLs(
            in: playerAsset,
            mediaType: .video
        )
        #expect(exportAudioURLs.contains(sourceURL.standardizedFileURL))
        #expect(playbackAudioURLs.contains(derivedPayloadURL.standardizedFileURL))
        #expect(!playbackAudioURLs.contains(sourceURL.standardizedFileURL))
        #expect(playbackVideoURLs.contains(cachedPreviewURL.standardizedFileURL))
    }

    @Test func projectOpenNLEWaveformWaitsForPlayerReadyBeforeBackgroundDecode() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "project-open-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "project-open-second.mov")
        defer {
            try? FileManager.default.removeItem(at: firstURL.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: secondURL.deletingLastPathComponent())
        }
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 160, height: 90),
            sourceName: "Project open"
        )
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_project_open_first",
                order: 0,
                sourcePath: firstURL.path,
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            ),
            makeNLESaveClip(
                id: "clip_1_project_open_second",
                order: 1,
                sourcePath: secondURL.path,
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        model.nleRuntimeAssetByClipID = [
            "clip_0_project_open_first": AVURLAsset(url: firstURL),
            "clip_1_project_open_second": AVURLAsset(url: secondURL)
        ]

        model.scheduleNLEMultisourcePlayerRebuild(
            reason: "unit_project_open_player_first",
            defersWaveformUntilPlayerReady: true
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("unit_project_open_player_first")
            }
        ))
        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed"
                && fields["reason"] == .string("unit_project_open_player_first")
        }
        #expect(rebuildEvent?.1["waveform_reload_deferred"] == .bool(true))
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_deferred"
                && fields["reason"] == .string("unit_project_open_player_first")
                && fields["status"] == .string("waiting_for_player_ready_and_interaction_idle")
        })
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_requested"
                && fields["reason"] == .string("unit_project_open_player_first")
        })

        // `ProjectOpenWaveformGatePolicy` holds this reload on purpose: it polls the
        // player for up to `maximumWaitNanoseconds`, sleeps
        // `postPlayerReadySettleNanoseconds` once the player is ready, then requires
        // `interactionIdleSettleNanoseconds` of continuous idle. The earliest release
        // is therefore 2.25s and the ceiling is the sum of all three, both above the
        // default 80-attempt (2.0s) budget this wait used to expire on. Size the wait
        // from the policy so tightening the owner's launch grace cannot silently
        // reintroduce the same expiry.
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_waveform_reload_requested"
                    && fields["reason"] == .string("unit_project_open_player_first")
            },
            attempts: automationEventAttempts(
                coveringNanoseconds: ProjectOpenWaveformGatePolicy.maximumWaitNanoseconds
                    + ProjectOpenWaveformGatePolicy.postPlayerReadySettleNanoseconds
                    + ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
            )
        ))
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_background_gate_released"
                && fields["reason"] == .string("unit_project_open_player_first")
                && fields["interaction_active"] == .bool(false)
        })
    }

    @Test func nleMultisourceCompositionSkipsRebuildWhenCurrentSignatureIsReady() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "ready-signature-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "ready-signature-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))

        let rebuildStartCountBefore = recorder.events.filter { event, _ in
            event == "nle_multisource_composition_rebuild_started"
        }.count
        let snapshot = model.currentNLETimelineEditSnapshot()
        model.restoreNLETimelineEditSnapshot(snapshot, reason: "unit_same_signature_restore")

        let skippedEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["reason"] == .string("unit_same_signature_restore") &&
                fields["status"] == .string("current_signature_ready")
        }
        #expect(skippedEvent?.1["clip_count"] == .int(2))
        #expect(skippedEvent?.1["is_player_ready"] == .bool(true))
        #expect(skippedEvent?.1["target_frame"] == .int(model.videoState.currentFrame))
        #expect(skippedEvent?.1["preserves_existing_speech_ranges"] == .bool(true))
        if case .string(let cacheKey)? = skippedEvent?.1["cache_key"] {
            #expect(cacheKey.hasPrefix("nle|v4|timeline_fps=30000|"))
            #expect(cacheKey.contains("id=clip_0_ready_signature_first"))
            #expect(cacheKey.contains("id=clip_1_ready_signature_second"))
        } else {
            Issue.record("Expected ready-signature skip cache key.")
        }
        let rebuildStartCountAfter = recorder.events.filter { event, _ in
            event == "nle_multisource_composition_rebuild_started"
        }.count
        #expect(rebuildStartCountAfter == rebuildStartCountBefore)
        #expect(model.player != nil)
    }

    @Test func nlePlaybackToggleRebuildsMissingMultisourcePlayerAndStartsPlayback() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "playback-rebuild-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "playback-rebuild-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = await MainActor.run {
            ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
        }

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))

        await MainActor.run {
            #expect(model.player != nil)
            model.playbackController.clear()
            model.player = nil
            model.setPlaybackActive(false)
            #expect(model.isVideoLoaded)
            model.togglePlayback()
            model.seek(toFrame: 12, exact: true, clearsSelection: false)
            model.togglePlayback()
        }

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_playback_request_reused" &&
                    fields["reason"] == .string("playback_toggle_missing_player") &&
                    fields["status"] == .string("pending")
            }
        ))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("playback_toggle_missing_player") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["target_frame"] == .int(12) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "video_playback_toggled" &&
                    fields["deferred_nle_player_rebuild"] == .bool(true) &&
                    fields["is_playing"] == .bool(true)
            }
        ))
        await MainActor.run {
            #expect(model.player != nil)
            #expect(model.isPlaying)
        }
        let playbackRebuildStartCount = recorder.events.filter { event, fields in
            event == "nle_multisource_composition_rebuild_started" &&
                fields["reason"] == .string("playback_toggle_missing_player")
        }.count
        #expect(playbackRebuildStartCount == 1)
    }

    @Test func nlePlaybackRequestCoalescesWithInFlightMediaOpenRebuild() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "inflight-coalesce-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "inflight-coalesce-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(model.scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded(
            preservingSelectionForEditing: true
        ))
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_request_coalesced" &&
                fields["reason"] == .string("playback_toggle_missing_player") &&
                fields["coalesced_into_reason"] == .string("media_open") &&
                fields["starts_playback_when_ready"] == .bool(true) &&
                fields["preserves_selection"] == .bool(true) &&
                fields["status"] == .string("pending")
        })

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        #expect(recorder.events.filter { event, _ in
            event == "nle_multisource_composition_rebuild_started"
        }.count == 1)
        #expect(recorder.events.filter { event, _ in
            event == "nle_multisource_composition_rebuild_completed"
        }.count == 1)
        #expect(model.player != nil)
        #expect(model.isPlaying)
    }

    @Test func nlePlaybackToggleRebuildsMissingMultisourcePlayerWhenVideoStateIsEmpty() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "playback-rebuild-empty-state-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "playback-rebuild-empty-state-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = await MainActor.run {
            ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
        }

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))

        await MainActor.run {
            model.playbackController.clear()
            model.player = nil
            model.videoState = .empty
            model.setPlaybackActive(false)
            #expect(model.isVideoLoaded)
            model.togglePlayback()
        }

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("playback_toggle_missing_player") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        await MainActor.run {
            #expect(model.player != nil)
            #expect(model.isPlaying)
            #expect(model.videoState.totalFrames == 60)
            #expect(model.silentVideoState.totalFrames == 60)
            #expect(model.timelineTotalFrames == 60)
        }
    }

    @Test func replaceNLETimelineRestoresPresentationBeforeProjectMetadataRebuild() {
        let model = ContentViewModel(previewMode: false)
        let firstClip = AISSProjectMappedClip(
            id: "clip_restore_first",
            order: 0,
            kind: .video,
            sourceURL: nil,
            displayName: "Restore First.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            timelineStart: 0,
            timelineEnd: 1,
            sourceFrameCount: 30,
            sourceDuration: 1,
            fps: 30,
            sourceSize: CGSize(width: 1280, height: 720)
        )
        let secondClip = AISSProjectMappedClip(
            id: "clip_restore_second",
            order: 1,
            kind: .video,
            sourceURL: nil,
            displayName: "Restore Second.mov",
            timelineStartFrame: 30,
            timelineEndFrame: 75,
            timelineStart: 1,
            timelineEnd: 2.5,
            sourceFrameCount: 45,
            sourceDuration: 1.5,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080)
        )

        model.videoState = .empty
        model.replaceNLETimeline(
            with: [firstClip, secondClip],
            selectedClipID: secondClip.id,
            primaryFPS: 30
        )

        #expect(model.selectedNLEClipID == secondClip.id)
        #expect(model.videoState.totalFrames == 75)
        #expect(model.videoState.currentFrame == secondClip.timelineStartFrame)
        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.videoState.resolution == CGSize(width: 1920, height: 1080))
        #expect(model.silentVideoState.totalFrames == 75)
        #expect(model.isVideoLoaded)
    }

    @Test func photoLibraryNLEMetadataOpenPersistsClipSourceIdentity() throws {
        let model = ContentViewModel(previewMode: false)
        let requestID = UUID()
        model.metadataRequestID = requestID
        model.beginPendingNLETimelineMediaOpen(
            requestID: requestID,
            source: .photoLibrary("C44AF739-127D-572D-AD83-417C7E879045/L0/001"),
            sourceName: "Camera Roll.mov",
            runtimeAsset: AVMutableComposition()
        )
        model.applyVideoMetadata(
            VideoFileMetadata(
                duration: 2,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                details: .empty,
                sourceTimecode: nil
            ),
            sourceName: "Camera Roll.mov"
        )

        let clip = try #require(model.nleTimelineClips.first)
        #expect(model.nleTimelineClips.count == 1)
        #expect(clip.sourceURL?.scheme?.lowercased() == "ph")
        // DEX-184: the case-sensitive uppercase UUID identifier must survive the
        // ph:// URL round-trip byte-for-byte (an earlier host-based encoding
        // case-folded it to lowercase, breaking PHAsset fetch on reopen).
        #expect(ContentViewModel.photoLibraryIdentifier(from: try #require(clip.sourceURL)) == "C44AF739-127D-572D-AD83-417C7E879045/L0/001")
        #expect(model.nleRuntimeAssetByClipID[clip.id] != nil)
    }

    @Test func photoLibraryIdentifierRoundTripsCaseSensitiveUUIDs() throws {
        // DEX-184 regression: real Photos localIdentifiers are case-sensitive
        // uppercase UUIDs with an embedded `/L0/001` suffix. The pre-fix encoder
        // stuffed them into the URL host, which iOS 16+ case-folds, so
        // decode(encode(id)) came back lowercased and PHAsset fetch failed on
        // reopen. Every identifier below must survive the encoder (site 1) /
        // decoder round-trip byte-for-byte, including uppercase and slashes.
        let identifiers = [
            "C44AF739-127D-572D-AD83-417C7E879045/L0/001",
            "9F8E7D6C-5B4A-3928-1706-5F4E3D2C1B0A/L0/001",
            "AABBCCDD-EEFF-0011-2233-445566778899/L1/002"
        ]
        for identifier in identifiers {
            let model = ContentViewModel(previewMode: false)
            let requestID = UUID()
            model.metadataRequestID = requestID
            model.beginPendingNLETimelineMediaOpen(
                requestID: requestID,
                source: .photoLibrary(identifier),
                sourceName: "Camera Roll.mov",
                runtimeAsset: AVMutableComposition()
            )
            model.applyVideoMetadata(
                VideoFileMetadata(
                    duration: 2,
                    fps: 30,
                    resolution: CGSize(width: 1920, height: 1080),
                    details: .empty,
                    sourceTimecode: nil
                ),
                sourceName: "Camera Roll.mov"
            )
            let clip = try #require(model.nleTimelineClips.first)
            let sourceURL = try #require(clip.sourceURL)
            #expect(ContentViewModel.photoLibraryIdentifier(from: sourceURL) == identifier)
        }
    }

    @Test func projectPhotoRuntimeFanoutDoesNotAttachUnrelatedFileBackedClips() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_001",
                order: 0,
                sourcePath: "/tmp/project-local/clip_0_001.mov",
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 90
            ),
            makeNLESaveClip(
                id: "clip_0_001_cut_3269",
                order: 1,
                sourcePath: "/tmp/project-local/clip_0_001_cut_3269.mov",
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 30,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 90
            ),
            makeNLESaveClip(
                id: "clip_9_unrelated_file",
                order: 2,
                sourcePath: "/tmp/project-local/unrelated_file.mov",
                startFrame: 60,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]

        let attachedCount = model.attachNLEPhotoLibraryRuntimeAsset(
            AVMutableComposition(),
            requestedIdentifier: "C44AF739-127D-572D-AD83-417C7E879045/L0/001",
            reason: "unit_project_photo_fanout",
            attachesUnidentifiedPhotoClips: true,
            unidentifiedPhotoClipIDRoots: ["clip_0_001"]
        )

        #expect(attachedCount == 2)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_9_unrelated_file"] == nil)
        #expect(model.nleTimelineClips[0].sourceURL?.scheme?.lowercased() == "ph")
        #expect(model.nleTimelineClips[1].sourceURL?.scheme?.lowercased() == "ph")
        #expect(model.nleTimelineClips[2].sourceURL?.isFileURL == true)
        let attachedEvent = recorder.events.last { event, fields in
            event == "nle_photo_library_runtime_asset_attached" &&
                fields["reason"] == .string("unit_project_photo_fanout")
        }
        #expect(attachedEvent?.1["attached_clip_count"] == .int(2))
        #expect(attachedEvent?.1["attached_clip_ids"] == .string("clip_0_001,clip_0_001_cut_3269"))
        #expect(attachedEvent?.1["attached_unidentified_photo_clips"] == .bool(true))
        #expect(attachedEvent?.1["unidentified_photo_clip_id_root_count"] == .int(1))
        #expect(attachedEvent?.1["healed_source_identifier_clip_count"] == .int(2))
    }

    @Test func nleClipIDDiagnosticSummaryBoundsDeepCutLineageLogs() {
        let ids = [
            "clip_0_001",
            "clip_0_001_cut_3269",
            "clip_0_001_cut_3269_cut_3589_cut_3862_cut_4154_cut_5160",
            "clip_0_001_cut_3269_cut_3589_cut_3862_cut_4154_cut_5570"
        ]

        let summary = ContentViewModel.nleClipIDDiagnosticSummary(
            ids,
            sampleLimit: 3,
            maxIDLength: 32
        )

        #expect(summary.contains("clip_0_001"))
        #expect(summary.contains("cut_5160"))
        #expect(summary.contains("+1_more"))
        #expect(summary.count < ids.joined(separator: ",").count)
    }

    @Test func restoredFileBackedNLETimelineReattachesRuntimeAssetsForComposition() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "restored-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "restored-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstURL.path,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                ),
                makeNLESaveClip(
                    id: "clip_1_second",
                    order: 1,
                    sourcePath: secondURL.path,
                    startFrame: 30,
                    endFrame: 60,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
            ],
            selectedClipID: "clip_0_first",
            primaryFPS: 30
        )

        #expect(model.nleRuntimeAssetByClipID["clip_0_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_second"] != nil)
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })
        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let event = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(event?.1["clip_count"] == .int(2))
        #expect(event?.1["is_player_ready"] == .bool(true))
    }

    @Test func restoredParallelTrackNLETimelineRebuildsSeparateCompositionTracks() async throws {
        let recorder = AutomationEventRecorder()
        let baseURL = temporaryNLEVideoURL(filename: "parallel-base.mov")
        let overlayURL = temporaryNLEVideoURL(filename: "parallel-overlay.mov")
        try await makeTinyNLEVideo(at: baseURL, frameCount: 30)
        try await makeTinyNLEVideo(at: overlayURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_base",
                    order: 0,
                    sourcePath: baseURL.path,
                    timelineTrackID: "video_track_0",
                    timelineTrackOrder: 0,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                ),
                makeNLESaveClip(
                    id: "clip_overlay",
                    order: 1,
                    sourcePath: overlayURL.path,
                    timelineTrackID: "video_track_1",
                    timelineTrackOrder: 1,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
            ],
            selectedClipID: "clip_overlay",
            primaryFPS: 30
        )

        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let event = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(event?.1["clip_count"] == .int(2))
        #expect(event?.1["timeline_track_count"] == .int(2))
        #expect(event?.1["composition_video_track_count"] == .int(2))
        #expect(event?.1["composition_video_segment_count"] == .int(2))
        #expect(event?.1["is_player_ready"] == .bool(true))
    }

    @Test func fileMediaOpenRecordsNLESourceAccess() throws {
        let suiteName = "ContentViewModelNLESourceAccessTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sourceAccessStore = NLESourceAccessStore(defaults: defaults)
        let sourceURL = temporaryNLEVideoURL(filename: "source-access-open.mov")
        try FileManager.default.createDirectory(
            at: sourceURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("source-access-open".utf8).write(to: sourceURL)

        let model = ContentViewModel(
            previewMode: false,
            nleSourceAccessStore: sourceAccessStore
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: sourceURL.lastPathComponent,
            sourceURL: sourceURL,
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        let sourceKey = NLESourceAccessStore.sourceKey(for: sourceURL)
        #expect(sourceAccessStore.entry(forSourceKey: sourceKey)?.path == sourceURL.standardizedFileURL.path)
        #expect(model.nleClipSourceKeyByID.values.contains(sourceKey))
        #expect(model.nleResolvedSourceURLByKey[sourceKey]?.standardizedFileURL.path == sourceURL.standardizedFileURL.path)
    }

    @Test func staleFileBackedNLETimelineUsesStoredSourceAccess() async throws {
        let suiteName = "ContentViewModelNLESourceAccessTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sourceAccessStore = NLESourceAccessStore(defaults: defaults)
        let recorder = AutomationEventRecorder()
        let firstLiveURL = temporaryNLEVideoURL(filename: "live-first.mov")
        let secondLiveURL = temporaryNLEVideoURL(filename: "live-second.mov")
        try await makeTinyNLEVideo(at: firstLiveURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondLiveURL, frameCount: 30)
        let firstStaleURL = firstLiveURL.deletingLastPathComponent().appendingPathComponent("stale-first.mov")
        let secondStaleURL = secondLiveURL.deletingLastPathComponent().appendingPathComponent("stale-second.mov")
        let firstSourceKey = NLESourceAccessStore.sourceKey(for: firstStaleURL)
        let secondSourceKey = NLESourceAccessStore.sourceKey(for: secondStaleURL)
        _ = sourceAccessStore.recordSource(url: firstLiveURL, sourceKey: firstSourceKey)
        _ = sourceAccessStore.recordSource(url: secondLiveURL, sourceKey: secondSourceKey)

        let model = ContentViewModel(
            previewMode: false,
            nleSourceAccessStore: sourceAccessStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstStaleURL.path,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                ),
                makeNLESaveClip(
                    id: "clip_1_second",
                    order: 1,
                    sourcePath: secondStaleURL.path,
                    startFrame: 30,
                    endFrame: 60,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
            ],
            selectedClipID: "clip_0_first",
            primaryFPS: 30
        )

        #expect(model.nleRuntimeAssetByClipID["clip_0_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_second"] != nil)
        #expect(model.nleResolvedSourceURLByKey[firstSourceKey]?.standardizedFileURL.path == firstLiveURL.standardizedFileURL.path)
        #expect(model.nleResolvedSourceURLByKey[secondSourceKey]?.standardizedFileURL.path == secondLiveURL.standardizedFileURL.path)
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })
        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
    }

    @Test func openingRecentMediaSessionRestoresStaleFileBackedNLETimelineUsingStoredSourceAccess() async throws {
        let recentSuiteName = "ContentViewModelRecentMediaNLESourceAccessTests.\(UUID().uuidString)"
        let recentDefaults = try #require(UserDefaults(suiteName: recentSuiteName))
        defer { recentDefaults.removePersistentDomain(forName: recentSuiteName) }
        let sourceSuiteName = "ContentViewModelRecentMediaNLESourceAccessSources.\(UUID().uuidString)"
        let sourceDefaults = try #require(UserDefaults(suiteName: sourceSuiteName))
        defer { sourceDefaults.removePersistentDomain(forName: sourceSuiteName) }
        let recentStore = RecentProjectStore(defaults: recentDefaults)
        let sourceAccessStore = NLESourceAccessStore(defaults: sourceDefaults)
        let autosaveStore = SubtitleAutosaveBackupStore(baseDirectoryURL: makeAutosaveDirectory())
        let recorder = AutomationEventRecorder()
        let srtFixture = try makePairedFixture(stem: "recent_media_nle_source_access")
        let firstLiveURL = temporaryNLEVideoURL(filename: "recent-live-first.mov")
        let secondLiveURL = temporaryNLEVideoURL(filename: "recent-live-second.mov")
        try await makeTinyNLEVideo(at: firstLiveURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondLiveURL, frameCount: 30)
        let firstStaleURL = firstLiveURL.deletingLastPathComponent().appendingPathComponent("recent-stale-first.mov")
        let secondStaleURL = secondLiveURL.deletingLastPathComponent().appendingPathComponent("recent-stale-second.mov")
        let firstSourceKey = NLESourceAccessStore.sourceKey(for: firstStaleURL)
        let secondSourceKey = NLESourceAccessStore.sourceKey(for: secondStaleURL)
        _ = sourceAccessStore.recordSource(url: firstLiveURL, sourceKey: firstSourceKey)
        _ = sourceAccessStore.recordSource(url: secondLiveURL, sourceKey: secondSourceKey)

        let context = SubtitleAutosaveBackupContext(
            displayStem: "Recent NLE Source Access",
            rawIdentity: "recent-nle-source-access-\(UUID().uuidString)"
        )
        let autosavedClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: firstStaleURL.path,
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            ),
            makeNLESaveClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: secondStaleURL.path,
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        let savedAt = Date(timeIntervalSince1970: 1_987_654_321)
        _ = try autosaveStore.writeBackup(
            for: context,
            metadata: SubtitleAutosaveBackupMetadata(
                savedAt: savedAt,
                trigger: "recent_media_nle_source_access_test",
                sourceDisplayName: "Recent NLE Source Access",
                subtitleCount: 1,
                changedSegmentCount: 0,
                projectPath: nil,
                subtitlePath: srtFixture.srtURL.standardizedFileURL.path,
                videoPath: firstLiveURL.standardizedFileURL.path,
                photoLibraryVideoIdentifier: nil,
                subtitleMetadata: nil
            ),
            srtContent: "",
            env: SubtitleAutosaveBackupEnvironment(
                playheadFrame: 30,
                zoomScale: 1,
                editHistory: nil,
                nleTimelineClips: autosavedClips,
                selectedNLEClipID: "clip_1_second",
                nleTimelinePrimaryFPS: 30
            )
        )
        _ = recentStore.recordMediaSession(
            subtitleURL: srtFixture.srtURL,
            videoURL: firstLiveURL,
            photoLibraryVideoIdentifier: nil,
            displayName: "Recent NLE Source Access",
            autosaveContext: context,
            lastTemporarySaveAt: savedAt,
            now: Date(timeIntervalSince1970: 1_987_654_322)
        )

        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            nleSourceAccessStore: sourceAccessStore,
            subtitleAutosaveBackupStore: autosaveStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let entry = try #require(model.recentProjects.first)
        #expect(entry.sourceKind == RecentProjectSourceKind.mediaSession)

        model.openRecentProject(entry)
        await waitForViewModelTasks(until: {
            recorder.events.contains { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("project_metadata")
            }
        })
        await waitForViewModelTasks()

        #expect(model.loadedAISSProjectURL == nil)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtFixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == firstLiveURL.standardizedFileURL.path)
        #expect(model.nleTimelineClips.map { $0.id } == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map { $0.timelineStartFrame } == [0, 30])
        #expect(model.nleTimelineClips.map { $0.timelineEndFrame } == [30, 60])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.nleRuntimeAssetByClipID["clip_0_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_second"] != nil)
        #expect(model.nleResolvedSourceURLByKey[firstSourceKey]?.standardizedFileURL.path == firstLiveURL.standardizedFileURL.path)
        #expect(model.nleResolvedSourceURLByKey[secondSourceKey]?.standardizedFileURL.path == secondLiveURL.standardizedFileURL.path)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multiclip_autosave_restored"
                && fields["source_kind"] == .string(RecentProjectSourceKind.mediaSession.rawValue)
                && fields["clip_count"] == .int(2)
                && fields["selected_clip_id"] == .string("clip_1_second")
                && hasNonnegativeIntegerField("nle_multiclip_autosave_restore_elapsed_ms", in: fields)
        })
        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(2))
        #expect(rebuildEvent?.1["timeline_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_segment_count"] == .int(2))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated" &&
                fields["source"] == .string("media_open")
        })
        #expect(!recorder.events.contains { event, _ in
            event == "video_loaded"
        })
    }

    @Test func photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "photo-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "photo-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLEPhotoClip(
                    id: "clip_photo_first",
                    order: 0,
                    identifier: "photo-local-first",
                    startFrame: 0,
                    endFrame: 30
                ),
                makeNLEPhotoClip(
                    id: "clip_photo_second",
                    order: 1,
                    identifier: "photo-local-second",
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedClipID: "clip_photo_first",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "unit_test"
        ) { identifier in
            let assetURL = identifier == "photo-local-first" ? firstURL : secondURL
            return PhotoLibraryVideoPlaybackAsset(
                localIdentifier: identifier,
                displayName: "\(identifier).mov",
                asset: AVURLAsset(url: assetURL)
            )
        }

        #expect(reattachedCount == 2)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_photo_first", "clip_photo_second"])
        #expect(model.nleRuntimeAssetByClipID["clip_photo_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_photo_second"] != nil)
        let reattachEvent = recorder.events.last { $0.0 == "nle_photo_library_runtime_reattachment_completed" }
        #expect(reattachEvent?.1["reason"] == .string("unit_test"))
        #expect(reattachEvent?.1["requested_clip_count"] == .int(2))
        #expect(reattachEvent?.1["reattached_clip_count"] == .int(2))
        #expect(reattachEvent?.1["failed_clip_count"] == .int(0))
        #expect(reattachEvent?.1["status"] == .string("ok"))
        #expect(hasNonnegativeIntegerField("photo_library_reattach_elapsed_ms", in: reattachEvent?.1 ?? [:]))

        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("photo_library_runtime_reattached")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(2))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))
    }

    @Test func photoLibraryRuntimeReattachmentDeduplicatesSharedIdentifierAcross178Clips() async throws {
        let sharedURL = temporaryNLEVideoURL(filename: "shared-photo-178.mov")
        try await makeTinyNLEVideo(at: sharedURL, frameCount: 30)
        defer { try? FileManager.default.removeItem(at: sharedURL) }
        let sharedIdentifier = "SHARED-PHOTO-UUID/L0/001"
        let clipCount = 178
        let clips = (0..<clipCount).map { idx in
            makeNLEPhotoClip(
                id: "clip_shared_\(idx)",
                order: idx,
                identifier: sharedIdentifier,
                startFrame: idx * 30,
                endFrame: (idx + 1) * 30
            )
        }
        let model = ContentViewModel(previewMode: false)
        model.replaceNLETimeline(
            with: clips,
            selectedClipID: "clip_shared_0",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        var loadCallCount = 0
        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "perf_w1_dedupe_test"
        ) { identifier in
            loadCallCount += 1
            return PhotoLibraryVideoPlaybackAsset(
                localIdentifier: identifier,
                displayName: "shared.mov",
                asset: AVURLAsset(url: sharedURL)
            )
        }

        #expect(reattachedCount == clipCount)
        #expect(loadCallCount == 1)
        #expect(model.nleRuntimeAssetByClipID.count == clipCount)
    }

    @Test func photoLibraryRuntimeReattachmentReportsMissingAssetFailureWithoutFalseOK() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLEPhotoClip(
                    id: "clip_photo_first",
                    order: 0,
                    identifier: "photo-local-first",
                    startFrame: 0,
                    endFrame: 30
                ),
                makeNLEPhotoClip(
                    id: "clip_photo_second",
                    order: 1,
                    identifier: "photo-local-second",
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedClipID: "clip_photo_first",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "unit_test_missing_asset"
        ) { _ in
            throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
        }

        #expect(reattachedCount == 0)
        #expect(model.nleRuntimeAssetByClipID.isEmpty)
        let reattachEvent = recorder.events.last { $0.0 == "nle_photo_library_runtime_reattachment_completed" }
        #expect(reattachEvent?.1["reason"] == .string("unit_test_missing_asset"))
        #expect(reattachEvent?.1["requested_clip_count"] == .int(2))
        #expect(reattachEvent?.1["reattached_clip_count"] == .int(0))
        #expect(reattachEvent?.1["failed_clip_count"] == .int(2))
        #expect(reattachEvent?.1["status"] == .string("failed"))
        guard case .string(let reasons)? = reattachEvent?.1["failure_reasons"] else {
            Issue.record("Expected asset-not-found failure reasons.")
            return
        }
        #expect(reasons.split(separator: ",").allSatisfy { $0 == "asset_not_found" })
        #expect(recorder.events.contains { event, fields in
            event == "nle_photo_library_runtime_reattachment_recovery_needed" &&
                fields["status"] == .string("missing_photo_asset") &&
                fields["failure_reasons"] == .string("asset_not_found,asset_not_found")
        })
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("photo_library_runtime_reattached")
        })
        #expect(model.statusMessage == AppUIStrings.photoVideoOpenFailed(
            PhotoLibraryVideoPlaybackPipelineError.assetNotFound.localizedDescription
        ))
    }

    @Test func photoLibraryRuntimeReattachmentUsesProjectLevelFallbackForStaleSplitClipIdentifiers() async throws {
        let recorder = AutomationEventRecorder()
        let projectIdentifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let projectURL = temporaryNLEVideoURL(filename: "photo-project-level-fallback.mov")
        try await makeTinyNLEVideo(at: projectURL, frameCount: 60)
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.selectedPhotoLibraryVideoIdentifier = projectIdentifier
        model.replaceNLETimeline(
            with: [
                makeNLEPhotoClip(
                    id: "clip_0_001",
                    order: 0,
                    identifier: "stale-project-slice-1/L0/001",
                    startFrame: 0,
                    endFrame: 30
                ),
                makeNLEPhotoClip(
                    id: "clip_0_001_cut_3269",
                    order: 1,
                    identifier: "stale-project-slice-2/L0/001",
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedClipID: "clip_0_001",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "unit_test_project_level_fallback"
        ) { identifier in
            guard ContentViewModel.photoLibraryIdentifiersMatch(identifier, projectIdentifier) else {
                throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
            }
            return PhotoLibraryVideoPlaybackAsset(
                localIdentifier: identifier,
                displayName: "Project Level Fallback.mov",
                asset: AVURLAsset(url: projectURL)
            )
        }

        #expect(reattachedCount == 2)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleTimelineClips.compactMap { clip in
            clip.sourceURL.flatMap(ContentViewModel.photoLibraryIdentifier(from:))
        } == [projectIdentifier, projectIdentifier])
        let attachedEvent = recorder.events.last { event, fields in
            event == "nle_photo_library_runtime_asset_attached" &&
                fields["reason"] == .string("photo_library_project_level_reattach_fallback")
        }
        #expect(attachedEvent?.1["attached_clip_count"] == .int(2))
        #expect(attachedEvent?.1["unidentified_photo_clip_id_root_count"] == .int(1))
        #expect(attachedEvent?.1["healed_source_identifier_clip_count"] == .int(2))
        let healedEvent = recorder.events.last { event, _ in
            event == "nle_photo_clip_source_identifier_healed"
        }
        #expect(healedEvent?.1["healed_clip_count"] == .int(2))
        let reattachEvent = recorder.events.last { $0.0 == "nle_photo_library_runtime_reattachment_completed" }
        #expect(reattachEvent?.1["reason"] == .string("unit_test_project_level_fallback"))
        #expect(reattachEvent?.1["reattached_clip_count"] == .int(0))
        #expect(reattachEvent?.1["failed_clip_count"] == .int(2))
        #expect(reattachEvent?.1["project_level_fallback_attached_clip_count"] == .int(2))
        #expect(reattachEvent?.1["status"] == .string("recovered_project_level_fallback"))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_runtime_reattached") &&
                    fields["clip_count"] == .int(2) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        #expect(!recorder.events.contains { event, _ in
            event == "nle_photo_library_runtime_reattachment_recovery_needed"
        })
        // Persistence self-heal: the stale per-clip sources must be rewritten
        // to the project-level identifier that actually restored.
        let encodedProjectIdentifier = projectIdentifier
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? projectIdentifier
        let healedURL = URL(string: "ph:///\(encodedProjectIdentifier)")
        #expect(model.nleTimelineClips.allSatisfy { $0.sourceURL == healedURL })
    }

    @Test func photoLibraryRuntimeReattachmentHonorsPendingPlaybackTap() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "photo-pending-playback-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "photo-pending-playback-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLEPhotoClip(
                    id: "clip_photo_first",
                    order: 0,
                    identifier: "photo-local-first",
                    startFrame: 0,
                    endFrame: 30
                ),
                makeNLEPhotoClip(
                    id: "clip_photo_second",
                    order: 1,
                    identifier: "photo-local-second",
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedClipID: "clip_photo_first",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        #expect(model.isVideoLoaded)
        model.togglePlayback()

        let skippedEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["reason"] == .string("playback_toggle_missing_player")
        }
        #expect(skippedEvent?.1["pending_playback_after_runtime_reattach"] == .bool(true))

        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "unit_test"
        ) { identifier in
            let assetURL = identifier == "photo-local-first" ? firstURL : secondURL
            return PhotoLibraryVideoPlaybackAsset(
                localIdentifier: identifier,
                displayName: "\(identifier).mov",
                asset: AVURLAsset(url: assetURL)
            )
        }

        #expect(reattachedCount == 2)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_runtime_reattached") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "video_playback_toggled" &&
                    fields["deferred_nle_player_rebuild"] == .bool(true) &&
                    fields["is_playing"] == .bool(true)
            }
        ))
        #expect(model.isPlaying)
    }

    @Test func nleMultisourceWaveformCacheKeyTracksSourceAndTimelineFingerprint() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NLEWaveformCacheKeyTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let firstURL = root.appendingPathComponent("first.mov")
        let secondURL = root.appendingPathComponent("second.mov")
        try Data("first-video".utf8).write(to: firstURL)
        try Data("second-video".utf8).write(to: secondURL)

        let firstClip = makeNLESaveClip(
            id: "clip_0_first",
            order: 0,
            sourcePath: firstURL.path,
            startFrame: 0,
            endFrame: 90,
            sourceStartFrame: 0,
            sourceEndFrame: 90,
            sourceMediaFrameCount: 120
        )
        let secondClip = makeNLESaveClip(
            id: "clip_1_second",
            order: 1,
            sourcePath: secondURL.path,
            startFrame: 90,
            endFrame: 150,
            sourceStartFrame: 0,
            sourceEndFrame: 60,
            sourceMediaFrameCount: 120,
            fps: 24
        )
        let clips = [firstClip, secondClip]
        let baseKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: 30
        )

        #expect(baseKey == ContentViewModel.nleMultisourceWaveformCacheKey(clips: clips, timelineFPS: 30))
        #expect(baseKey.hasPrefix("nle|v4|timeline_fps=30000|"))
        #expect(baseKey.contains("id=clip_0_first"))
        #expect(baseKey.contains("timeline=0-90"))
        #expect(baseKey.contains("source=0-90-120"))
        #expect(baseKey.contains("source_fps=30000"))
        #expect(baseKey.contains("first.mov"))

        let sourceTrimmedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstURL.path,
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 10,
                    sourceEndFrame: 100,
                    sourceMediaFrameCount: 120
                ),
                secondClip
            ],
            timelineFPS: 30
        )
        let timelineMovedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstURL.path,
                    startFrame: 15,
                    endFrame: 105,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 120
                ),
                secondClip
            ],
            timelineFPS: 30
        )
        let fileChangedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: secondURL.path,
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 120
                ),
                secondClip
            ],
            timelineFPS: 30
        )
        let timelineFPSChangedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: 24
        )

        #expect(sourceTrimmedKey != baseKey)
        #expect(timelineMovedKey != baseKey)
        #expect(fileChangedKey != baseKey)
        #expect(timelineFPSChangedKey != baseKey)
    }

    @Test func selectedNLEClipJoinHealsAdjacentSplitPiecesOnly() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))
        #expect(model.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(model.timelineCutBoundaryCandidates.candidates.first {
            $0.frame == 120
        }?.origin == .manual)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.2, end: 4.6)
        ]
        #expect(model.joinSelectedNLEClip(.previous))
        #expect(!model.timelineCutBoundaryCandidates.exactFrames.contains(120))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.nleTimelineClips.map(\.order) == [0, 1])
        #expect(model.nleTimelineClips[1].sourceFrameCount == 48)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 48)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.totalFrames == 150)
        #expect(model.videoState.currentFrame == 120)
        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.2, end: 4.6)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_joined"
                && fields["kept_clip_id"] == .string("clip_1_second")
                && fields["removed_clip_id"] == .string("clip_1_second_cut_120")
                && fields["direction"] == .string("previous")
                && fields["timeline_total_frames"] == .int(150)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_join_elapsed_ms", in: fields)
        })

        #expect(model.joinSelectedNLEClip(.previous) == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_join_ignored"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["direction"] == .string("previous")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_join_elapsed_ms", in: fields)
        })
    }

    @Test func clipBoundaryJoinNearPlayheadHealsNearestCutAndLogsWrapper() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))
        model.seek(toFrame: 124, exact: true, clearsSelection: false)

        #expect(
            model.joinNLEClipBoundaryNearFrame(
                124,
                toleranceFrames: 6,
                source: "timeline_trackpad_two_finger_upward"
            )
        )

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.currentFrame == 124)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_boundary_joined"
                && fields["source"] == .string("timeline_trackpad_two_finger_upward")
                && fields["playhead_frame"] == .int(124)
                && fields["boundary_frame"] == .int(120)
                && fields["boundary_distance_frames"] == .int(4)
                && fields["tolerance_frames"] == .int(6)
                && fields["selected_clip_id"] == .string("clip_1_second")
                && fields["left_clip_id"] == .string("clip_1_second")
                && fields["right_clip_id"] == .string("clip_1_second_cut_120")
                && fields["join_direction"] == .string("next")
                && fields["status"] == .string("ok")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_boundary_join_elapsed_ms", in: fields)
        })

        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        // Since 6f7955d1f Undo focuses the restored edit
        // (SubtitleEditHistoryFocusResolver): playhead 124 lies outside the
        // restored selected clip `clip_1_second` (90..<120), so the playhead
        // moves to its start and selection and playhead agree on that clip.
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.currentFrame == 90)
        #expect(model.canRedoSubtitleEdit)
        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.selectedNLEClipID == "clip_1_second")
    }

    @Test func localProjectSavePersistsCurrentNLETimelineManifest() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.5, text: "Saved multiclip")
        ]
        model.videoState = VideoPresentationState(
            currentTime: 4,
            duration: 5,
            currentFrame: 120,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLESaveClip(
                id: "clip_1_second_cut_120",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 120,
                sourceStartFrame: 24,
                sourceEndFrame: 54,
                sourceMediaFrameCount: 120,
                fps: 24
            )
        ]
        model.selectedNLEClipID = "clip_1_second_cut_120"
        model.updateVideoCanvasDisplaySettings(
            VideoCanvasDisplaySettings(
                resolutionPreset: .socialVertical1080x1920,
                aspectRatioPreset: .ratio9x16,
                fitMethod: .custom,
                linkedScale: 1.1,
                scaleX: 0.95,
                scaleY: 1.05,
                positionX: 0.18,
                positionY: -0.06
            )
        )

        let savedProjectURL = localProject.directory.appendingPathComponent(
            "MultiClip.finalier", isDirectory: true
        )
        #expect(await model.saveProjectAsFCPXML(
            to: savedProjectURL, reason: "nle_multiclip_test", silent: true
        ))
        let loaded = try FinalierProjectStore.open(url: savedProjectURL).decoded

        #expect(loaded.timeline.clips.count == 2)
        #expect(loaded.timeline.clips.map(\.id) == ["clip_0_first", "clip_1_second_cut_120"])
        #expect(loaded.timeline.clips.map(\.timelineStartFrame) == [0, 90])
        #expect(loaded.timeline.clips.map(\.timelineEndFrame) == [90, 120])
        #expect(loaded.timeline.clips.map(\.sourceStartFrame) == [0, 24])
        #expect(loaded.timeline.clips.map(\.sourceEndFrame) == [90, 54])
        #expect(loaded.settings.editEnvironment.editor?.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(loaded.settings.videoCanvasDisplaySettings.resolutionPreset == .socialVertical1080x1920)
        #expect(loaded.settings.videoCanvasDisplaySettings.aspectRatioPreset == .ratio9x16)
        #expect(loaded.settings.videoCanvasDisplaySettings.fitMethod == .custom)
        #expect(loaded.settings.videoCanvasDisplaySettings.linkedScale == 1.1)
        #expect(loaded.settings.videoCanvasDisplaySettings.positionX == 0.18)
        #expect(loaded.settings.videoCanvasDisplaySettings.positionY == -0.06)

        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        reopened.loadFinalierProject(from: savedProjectURL)
        #expect(reopened.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second_cut_120"])
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(reopened.nleTimelineClips.map(\.sourceStartFrame) == [0, 24])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [90, 54])
        #expect(reopened.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(reopened.videoCanvasDisplaySettings == loaded.settings.videoCanvasDisplaySettings)
    }

    @Test func localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let firstURL = temporaryNLEVideoURL(filename: "first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 60)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 60)

        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.5, text: "Round trip subtitle")
        ]
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.splitNLEClip("clip_0_first", atFrame: 30))
        #expect(model.selectedNLEClipID == "clip_0_first_cut_30")
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 5,
                minimumFrameCount: 2
            )
        )

        let expectedIDs = ["clip_0_first", "clip_0_first_cut_30", "clip_1_second"]
        #expect(model.nleTimelineClips.map(\.id) == expectedIDs)
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 30, 55])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 55, 115])
        #expect(model.nleTimelineClips.map(\.sourceStartFrame) == [0, 30, 0])
        #expect(model.nleTimelineClips.map(\.sourceEndFrame) == [30, 55, 60])

        let savedProjectURL = localProject.directory.appendingPathComponent(
            "RoundTrip.finalier", isDirectory: true
        )
        #expect(await model.saveProjectAsFCPXML(
            to: savedProjectURL, reason: "nle_roundtrip_test", silent: true
        ))
        let loaded = try FinalierProjectStore.open(url: savedProjectURL).decoded
        #expect(loaded.timeline.clips.map(\.id) == expectedIDs)
        #expect(loaded.timeline.clips.map(\.timelineStartFrame) == [0, 30, 55])
        #expect(loaded.timeline.clips.map(\.timelineEndFrame) == [30, 55, 115])
        #expect(loaded.settings.editEnvironment.editor?.selectedNLEClipID == "clip_0_first_cut_30")

        let reopenedRecorder = AutomationEventRecorder()
        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                reopenedRecorder.append(event, fields: fields)
            }
        )
        reopened.loadFinalierProject(from: savedProjectURL)

        #expect(reopened.nleTimelineClips.map(\.id) == expectedIDs)
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 30, 55])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [30, 55, 115])
        #expect(reopened.nleTimelineClips.map(\.sourceStartFrame) == [0, 30, 0])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [30, 55, 60])
        #expect(reopened.selectedNLEClipID == "clip_0_first_cut_30")
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamClipIDs(
                in: reopened.nleTimelineClips
            ) == ["clip_0_first"]
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(
                in: reopened.nleTimelineClips
            ) == [30]
        )
        #expect(reopened.selectedVideoURL?.standardizedFileURL == firstURL.standardizedFileURL)
        #expect(reopened.nleRuntimeAssetByClipID.keys.sorted() == expectedIDs)
        #expect(reopenedRecorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["source"] == .string("project_metadata")
                && fields["mode"] == .string("replace_project_timeline")
                && fields["clip_count"] == .int(3)
                && fields["selected_clip_id"] == .string("clip_0_first_cut_30")
        })
        #expect(!reopenedRecorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["source"] == .string("media_open")
        })
        #expect(!reopenedRecorder.events.contains { event, _ in
            event == "video_loaded"
        })
        #expect(!reopenedRecorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })

        let completed = await waitForAutomationEvent(
            reopenedRecorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let rebuildEvent = reopenedRecorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(3))
        #expect(rebuildEvent?.1["timeline_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_track_count"] == .int(1))
        // AVFoundation coalesces the two contiguous same-source inserts. The
        // second source follows immediately after the ripple trim, so there is
        // no empty segment between the two media segments.
        #expect(rebuildEvent?.1["composition_video_segment_count"] == .int(2))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))
        #expect(hasNonnegativeIntegerField("composition_rebuild_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(hasNonnegativeIntegerField("composition_build_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(hasNonnegativeIntegerField("main_actor_apply_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(hasNonnegativeIntegerField("player_apply_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(hasNonnegativeIntegerField("seek_apply_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(hasNonnegativeIntegerField("waveform_reload_schedule_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(!reopenedRecorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("media_open")
        })

        let waveformReloadEvent = reopenedRecorder.events.last { event, fields in
            event == "nle_multisource_waveform_reload_requested" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(waveformReloadEvent?.1["source_id"] == .string("nle_multisource_composition"))
    }

    @Test func autosaveEnvironmentDecodesLegacyPayloadWithoutNLEFields() throws {
        let data = Data(
            """
            {
              "playheadFrame" : 42,
              "zoomScale" : 1.5
            }
            """.utf8
        )
        let env = try JSONDecoder().decode(SubtitleAutosaveBackupEnvironment.self, from: data)

        #expect(env.playheadFrame == 42)
        #expect(env.zoomScale == 1.5)
        #expect(env.editHistory == nil)
        #expect(env.nleTimelineClips.isEmpty)
        #expect(env.selectedNLEClipID == nil)
        #expect(env.nleTimelinePrimaryFPS == nil)
        #expect(env.cutBoundaries.isEmpty)
        #expect(!env.hasCutBoundaryPayload)
        #expect(env.videoCanvasDisplaySettings == .default)
        #expect(!env.hasVideoCanvasDisplaySettingsPayload)
    }

}

private func makeNLEOriginalAudio(at url: URL) throws {
    let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48_000.0,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsNonInterleaved: false
    ]
    let file = try AVAudioFile(forWriting: url, settings: settings)
    let sampleRate = 48_000.0
    let frameCount = AVAudioFrameCount(sampleRate)
    let format = try #require(
        AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
    )
    let buffer = try #require(
        AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
    )
    buffer.frameLength = frameCount
    if let samples = buffer.floatChannelData?[0] {
        for frame in 0..<Int(frameCount) {
            let phase = 2 * Double.pi * 440 * Double(frame) / sampleRate
            let noiseState = UInt32(frame) &* 1_664_525 &+ 1_013_904_223
            let normalizedNoise = Double(noiseState >> 16) / Double(UInt16.max) * 2 - 1
            samples[frame] = Float(sin(phase) * 0.05 + normalizedNoise * 0.01)
        }
    }
    try file.write(from: buffer)
}

private func makeNLEAudioVideoSource(
    videoURL: URL,
    audioURL: URL,
    outputURL: URL
) async throws {
    let videoAsset = AVURLAsset(url: videoURL)
    let audioAsset = AVURLAsset(url: audioURL)
    let videoTrack = try #require(
        try await videoAsset.loadTracks(withMediaType: .video).first
    )
    let audioTrack = try #require(
        try await audioAsset.loadTracks(withMediaType: .audio).first
    )
    let duration = try await videoAsset.load(.duration)
    let composition = AVMutableComposition()
    let compositionVideoTrack = try #require(
        composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        )
    )
    try compositionVideoTrack.insertTimeRange(
        CMTimeRange(start: .zero, duration: duration),
        of: videoTrack,
        at: .zero
    )
    compositionVideoTrack.preferredTransform = try await videoTrack.load(
        .preferredTransform
    )
    let compositionAudioTrack = try #require(
        composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        )
    )
    try compositionAudioTrack.insertTimeRange(
        CMTimeRange(start: .zero, duration: duration),
        of: audioTrack,
        at: .zero
    )
    let exportSession = try #require(
        AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetPassthrough
        )
    )
    try await exportSession.export(to: outputURL, as: .mov)
}

private func nleTrackSourceURLs(
    in asset: AVAsset,
    mediaType: AVMediaType
) async throws -> [URL] {
    var urls: [URL] = []
    for track in try await asset.loadTracks(withMediaType: mediaType) {
        let segments = try await track.load(.segments)
        urls.append(contentsOf: segments.compactMap { segment in
            (segment as? AVCompositionTrackSegment)?.sourceURL?.standardizedFileURL
        })
    }
    return urls
}
