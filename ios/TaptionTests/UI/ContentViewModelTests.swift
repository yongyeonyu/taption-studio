import AVFoundation
import Combine
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
struct ContentViewModelTests {
    init() {
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }

    private func withInternalAdminMode(_ body: () -> Void) {
        let previousAdminModeOverride = AppEnvironment.adminModeOverride
        let previousResetEnabled = ContentViewModel.adminModeOverrideResetEnabledInTests
        AppEnvironment.adminModeOverride = true
        ContentViewModel.adminModeOverrideResetEnabledInTests = false
        defer {
            AppEnvironment.adminModeOverride = previousAdminModeOverride
            ContentViewModel.adminModeOverrideResetEnabledInTests = previousResetEnabled
        }
        body()
    }

    private func createCompleteWhisperMenuModelFixture(
        at modelURL: URL,
        fileManager: FileManager = .default
    ) throws {
        for relativePath in ContentViewModel.completeWhisperMenuModelArtifactRelativePaths {
            let artifactURL = ContentViewModel.whisperMenuModelArtifactURL(
                modelURL: modelURL,
                relativePath: relativePath
            )
            try fileManager.createDirectory(
                at: artifactURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("fixture".utf8).write(to: artifactURL)
        }
    }

    @Test func previewModeUsesPreviewDefaults() {
        let model = ContentViewModel(previewMode: true)

        #expect(model.statusMessage == AppUIStrings.previewStatusMessage)
        #expect(model.displayedSubtitles == SubtitleSegment.examples)
        #expect(model.canvasVideoState == .preview)
        #expect(model.isVideoLoaded == false)
        #expect(model.waveformCache.isEmpty == false)
        #expect(model.waveformCache.descriptor.sourceID == VideoPresentationState.preview.sourceName)
    }

    @Test func emptyLaunchStateDoesNotSynthesizeInitialGapRow() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.subtitles.isEmpty)
        #expect(model.videoState.totalFrames == 0)
        #expect(model.editorSubtitles.isEmpty)
    }

    @Test func defaultModeStartsEmpty() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.statusMessage == AppUIStrings.defaultStatusMessage)
        #expect(model.displayedSubtitles.isEmpty)
        #expect(model.canvasVideoState == .empty)
        #expect(model.isVideoLoaded == false)
        #expect(model.isHomeScreen == true)
        #expect(model.waveformCache.isEmpty == true)
        #expect(model.waveformLoadState == .idle)
        #expect(model.monetizationState == .free)
        #expect(model.purchaseStateLabel == AppUIStrings.purchaseStateFreeTitle)
        #expect(model.srtExportAdDecision.format == .shortInterstitial)
    }

    @Test func postSTTPlaybackTimeUpdateDeferralStillPublishesPlayTimeForLightweightSurfaces() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "clip.mp4"
        )
        model.silentVideoState = model.videoState
        model.isPlaying = true
        model.postSTTPlaybackTimeUpdateDeferredUntilUptime = ProcessInfo.processInfo.systemUptime + 1
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 2)

        withExtendedLifetime(cancellable) {
            #expect(model.silentVideoState.currentTime == 2)
            #expect(model.videoState.currentFrame == 0)
            #expect(model.playbackPositionPublishCount == 1)
            #expect(publishedPositions.last?.currentFrame == 60)
        }
    }

    @Test func coalescedPlaybackPositionStillPublishesPlayTimeForGlobalCanvas() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "global-canvas-live-tick.mp4"
        )
        model.silentVideoState = model.videoState
        model.isPlaying = true
        model.postSTTPlaybackPublishThrottleUntilUptime = ProcessInfo.processInfo.systemUptime + 1
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 1.0 / 30.0)
        model.syncPlaybackState(currentTime: 2.0 / 30.0)

        withExtendedLifetime(cancellable) {
            #expect(model.playbackPositionPublishCount == 1)
            #expect(model.playbackPositionPublishCoalescedCount == 1)
            #expect(publishedPositions.map(\.currentFrame) == [1, 2])
        }
    }

    @Test func playbackActiveChangePublishesTimelineContextStateImmediately() {
        let model = ContentViewModel(previewMode: false)
        model.postSTTPlaybackPublishThrottleUntilUptime = ProcessInfo.processInfo.systemUptime + 1
        var publishCount = 0
        let cancellable = model.objectWillChange
            .sink { _ in publishCount += 1 }

        model.setPlaybackActive(true)

        withExtendedLifetime(cancellable) {
            #expect(model.isPlaying)
            #expect(publishCount > 0)
        }
    }

    @Test func postSTTPlaybackVisualStateActivatesImmediately() {
        var activationFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "post_stt_playback_visual_activation_deferred" {
                activationFields.append(fields)
            }
        })
        model.playbackController.syncPlaybackActive(true)
        model.postSTTPlaybackPublishThrottleUntilUptime = ProcessInfo.processInfo.systemUptime + 1

        model.setPlaybackActive(true)

        #expect(model.isPlaying)
        #expect(model.playbackVisualIsPlaying)
        #expect(activationFields.last?["status"] == .string("activated_immediately"))
        #expect(activationFields.last?["delay_ms"] == .double(0))
    }

    @Test func closeCurrentSubtitlesCreatesBlankSubtitleStateAndKeepsLoadedVideo() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let videoURL = URL(fileURLWithPath: "/tmp/paired-video.mp4")
        let subtitleURL = URL(fileURLWithPath: "/tmp/paired-video.srt")
        model.selectedVideoURL = videoURL
        model.selectedSrtURL = subtitleURL
        model.videoState = VideoPresentationState(
            currentTime: 12,
            duration: 60,
            currentFrame: 360,
            totalFrames: 1800,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "paired-video.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 3, text: "Loaded subtitle")
        ]
        model.loadedAISSProjectURL = URL(fileURLWithPath: "/tmp/paired-video.aissproj")
        model.projectEditableFinalTrackURL = URL(fileURLWithPath: "/tmp/final.srt")
        model.selectedSubtitleID = model.subtitles[0].id

        model.closeCurrentSubtitlesForRegeneration()

        #expect(model.subtitles.isEmpty)
        #expect(model.selectedSrtURL == nil)
        #expect(model.loadedAISSProjectURL == nil)
        #expect(model.projectEditableFinalTrackURL == nil)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.selectedVideoURL == videoURL)
        #expect(model.isVideoLoaded == true)
        #expect(model.videoState.sourceName == "paired-video.mp4")
        #expect(model.statusMessage == AppUIStrings.subtitlesClosedMessage)
        #expect(recorder.events.contains { event, fields in
            event == "subtitles_closed_for_regeneration"
                && fields["subtitle_count"] == .int(1)
                && fields["had_video"] == .bool(true)
                && fields["status"] == .string("blank_subtitle_state")
        })
    }

    @Test func autoCaptionStartsFromClosedSubtitleBlankStateWhileKeepingLoadedVideo() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let videoURL = URL(fileURLWithPath: "/tmp/design-kona.mp4")
        model.selectedVideoURL = videoURL
        model.selectedSrtURL = URL(fileURLWithPath: "/tmp/design-kona.srt")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 60,
            currentFrame: 0,
            totalFrames: 1_800,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "design-kona.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 3, text: "Old subtitle")
        ]
        model.selectedSubtitleID = model.subtitles[0].id

        model.closeCurrentSubtitlesForRegeneration()
        #expect(model.subtitles.isEmpty)
        #expect(model.selectedVideoURL == videoURL)
        #expect(model.isVideoLoaded)

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(model.statusMessage == "Auto Caption starting")
        #expect(startedFields.last?["media_filename"] == .string("design-kona.mp4"))
        #expect(startedFields.last?["subtitle_count_before_recognition"] == .int(0))
        #expect(startedFields.last?["blank_subtitle_state_before_recognition"] == .bool(true))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(startedFields.last?["selected_srt_present_before_recognition"] == .bool(false))
        #expect(startedFields.last?["progress_visible"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func closeCurrentVideoClearsVideoAndWaveformWhileKeepingSubtitles() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let subtitle = SubtitleSegment(index: 1, start: 1, end: 3, text: "Keep me")
        let srtURL = URL(fileURLWithPath: "/tmp/source.srt")
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/source.mov")
        model.selectedSrtURL = srtURL
        model.videoState = VideoPresentationState(
            currentTime: 10,
            duration: 20,
            currentFrame: 300,
            totalFrames: 600,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720),
            sourceName: "source.mov"
        )
        model.subtitles = [subtitle]
        model.waveformPeaks = [0.25, 0.5, 0.25]
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: model.waveformPeaks,
            duration: 20,
            fps: 30,
            sourceID: "source.mov"
        )
        model.waveformLoadState = .loaded(requestID: UUID(), peakCount: 3, cacheLevelCount: 1)
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 1, end: 2)]
        model.selectedSubtitleID = subtitle.id
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: .fileURL(URL(fileURLWithPath: "/tmp/runtime.mov")),
            waveformSourceID: "source.mov",
            waveformCacheKey: "runtime-override:source.mov"
        )

        model.closeCurrentVideo()

        #expect(model.selectedVideoURL == nil)
        #expect(model.selectedPhotoLibraryVideoIdentifier == nil)
        #expect(model.isVideoLoaded == false)
        #expect(model.loadedMediaRuntimeOverrides?.waveformSourceID == nil)
        #expect(model.player == nil)
        #expect(model.videoState == .empty)
        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.subtitles == [subtitle])
        #expect(model.selectedSrtURL == srtURL)
        #expect(model.selectedSubtitleID == subtitle.id)
        #expect(model.statusMessage == AppUIStrings.videoClosedMessage)
        #expect(recorder.events.contains { event, fields in
            event == "video_closed"
                && fields["source"] == .string("video_player_close_button")
                && fields["had_file_video"] == .bool(true)
                && fields["had_photo_video"] == .bool(false)
                && fields["had_player"] == .bool(false)
                && fields["had_runtime_overrides"] == .bool(true)
                && fields["is_video_loaded_after"] == .bool(false)
                && fields["selected_video_cleared"] == .bool(true)
                && fields["photo_video_cleared"] == .bool(true)
                && fields["player_cleared"] == .bool(true)
                && fields["runtime_overrides_cleared"] == .bool(true)
                && fields["video_state_empty"] == .bool(true)
                && fields["waveform_cleared"] == .bool(true)
                && fields["waveform_cache_empty"] == .bool(true)
                && fields["waveform_load_state_after"] == .string("idle")
                && fields["subtitle_count_before"] == .int(1)
                && fields["subtitle_count_after"] == .int(1)
                && fields["subtitles_preserved"] == .bool(true)
                && fields["selected_srt_preserved"] == .bool(true)
                && fields["selected_subtitle_preserved"] == .bool(true)
                && fields["waveform_peak_count_before"] == .int(3)
                && fields["waveform_peak_count_after"] == .int(0)
                && fields["speech_range_count_before"] == .int(1)
                && fields["speech_range_count_after"] == .int(0)
                && fields["status"] == .string("video_and_waveform_cleared")
        })
    }

    @Test func burnedSubtitleVideoExportSourcePrefersRuntimeOverride() {
        let model = ContentViewModel(previewMode: false)
        let originalURL = URL(fileURLWithPath: "/tmp/original.mp4")
        let preparedExportURL = URL(fileURLWithPath: "/tmp/original-prepared-export.mov")

        model.selectedVideoURL = originalURL
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: .fileURL(preparedExportURL),
            waveformSourceID: "original.mp4",
            waveformCacheKey: "runtime-override:original-prepared-export.mov"
        )

        #expect(model.subtitleVideoExportSourceDisplayName == "original.mp4")
        #expect(model.burnedSubtitleVideoExportSource == .fileURL(preparedExportURL))
    }

    @Test func whisperProgressiveSnapshotPublishesStableRowsAndHidesRecognizingRows() {
        var events: [String] = []
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let stableID = UUID()
        let recognizingID = UUID()
        let packet = makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: stableID,
                start: 0,
                end: 2,
                text: "stable row",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: recognizingID,
                start: 2,
                end: 4,
                text: "recognizing row",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ])

        model.applyWhisperProgressiveSnapshot(packet)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == stableID)
        #expect(model.subtitles[0].text == "stable row")
        #expect(model.subtitles.allSatisfy { $0.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel })
        #expect(model.statusMessage.contains("Auto Caption"))
        #expect(events.contains("whisper_progressive_review_snapshot"))
        #expect(reviewFields.last?["stable_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_hidden_for_accuracy"] == .int(1))
        #expect(reviewFields.last?["published_recognizing_row_count"] == .int(0))
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(false))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("stable_rows_only"))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(1))
    }

    @Test func whisperProgressiveSnapshotPublishesRecognizingRowsDuringPlayback() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        model.isPlaying = true

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognizing during playback",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "recognizing during playback")
        #expect(reviewFields.last?["recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_hidden_for_accuracy"] == .int(0))
        #expect(reviewFields.last?["published_recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(true))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("playback_visible_recognizing_rows"))
        #expect(reviewFields.last?["playback_active"] == .bool(true))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(1))
    }

    @Test func playbackStartReplaysLatestWhisperProgressiveSnapshotWithRecognizingRowsVisible() async {
        var replayFields: [[String: AutomationLogValue]] = []
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_snapshot_replayed_for_playback_start" {
                replayFields.append(fields)
            }
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(phase: .recognizing)

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "visible as soon as playback starts",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.isEmpty)
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(false))

        model.setPlaybackActive(true)

        #expect(model.isPlaying)
        #expect(replayFields.last?["status"] == .string("scheduled"))
        await waitForViewModelTasks(until: { model.subtitles.map(\.id) == [rowID] })
        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles.first?.text == "visible as soon as playback starts")
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(true))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("playback_visible_recognizing_rows"))
    }

    @Test func whisperProgressivePublishDuringPlaybackUsesLiveSilentFrameForSelectionAndProjection() {
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        var projectionFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_playback_live_projection_refreshed" {
                projectionFields.append(fields)
            }
        })
        let liveID = UUID()
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-live-frame.mp4"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-live-frame.mp4"
        )
        model.isPlaying = true
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: liveID,
                start: 2.0,
                end: 3.0,
                text: "live subtitle row",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        withExtendedLifetime(cancellable) {
            #expect(model.subtitles.map(\.id) == [liveID])
            #expect(model.selectedSubtitleID == liveID)
            #expect(model.activeSubtitleID == liveID)
            #expect(publishedPositions.last?.currentFrame == 75)
            #expect(projectionFields.last?["playhead_frame"] == .int(75))
            #expect(projectionFields.last?["inserted_subtitle_count"] == .int(1))
        }
    }

    @Test func whisperProgressivePublishDuringPlaybackRepublishesSameFrameForLiveSurfaces() {
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let model = ContentViewModel(previewMode: false)
        let liveID = UUID()
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-same-frame-live-refresh.mp4"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-same-frame-live-refresh.mp4"
        )
        model.isPlaying = true
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.publishLivePlaybackPosition(model.silentVideoState)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: liveID,
                start: 2.0,
                end: 3.0,
                text: "same frame live refresh",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        withExtendedLifetime(cancellable) {
            #expect(model.subtitles.map(\.id) == [liveID])
            #expect(model.selectedSubtitleID == liveID)
            #expect(publishedPositions.map(\.currentFrame) == [75, 75])
        }
    }

    @Test func livePlaybackPositionSelectsPlayheadSyncedNLEClipForGlobalCanvas() {
        var clipSyncFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "nle_playback_synced_clip_selected" {
                clipSyncFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.silentVideoState = model.videoState
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/second.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        ]
        model.selectedNLEClipID = "clip_0_first"
        model.isPlaying = true

        model.syncPlaybackState(currentTime: 2.5)

        #expect(model.silentVideoState.currentFrame == 75)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(clipSyncFields.last?["playhead_frame"] == .int(75))
        #expect(clipSyncFields.last?["selected_clip_id"] == .string("clip_1_second"))
    }

    @Test func livePlaybackPositionRepublishesSameFrameWhenClipSelectionChanges() {
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/second.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        ]
        model.selectedNLEClipID = "clip_0_first"
        model.isPlaying = true
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.publishLivePlaybackPosition(model.silentVideoState)
        model.selectedNLEClipID = "clip_0_first"
        model.publishLivePlaybackPosition(model.silentVideoState)

        withExtendedLifetime(cancellable) {
            #expect(model.selectedNLEClipID == "clip_1_second")
            #expect(publishedPositions.map(\.currentFrame) == [75, 75])
        }
    }

    @Test func whisperProgressiveStartInstallsFullDurationSilencePlaceholder() {
        var placeholderFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_placeholder_timeline_installed" {
                placeholderFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )

        model.installWhisperProgressivePlaceholderTimeline(
            duration: 10,
            reason: "test",
            startedUptime: ProcessInfo.processInfo.systemUptime
        )

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].isGap)
        #expect(model.subtitles[0].source == ContentViewModel.whisperProgressivePlaceholderSourceLabel)
        #expect(model.subtitles[0].start == 0)
        #expect(abs(model.subtitles[0].end - 10) < 0.0001)
        #expect(placeholderFields.last?["placeholder_gap_count"] == .int(1))
        #expect(placeholderFields.last?["placeholder_gap_coverage_sec"] == .double(10))
    }

    @Test func whisperProgressiveSnapshotFillsFromFrontAndKeepsTrailingPlaceholder() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.installWhisperProgressivePlaceholderTimeline(
            duration: 10,
            reason: "test",
            startedUptime: ProcessInfo.processInfo.systemUptime
        )
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognized front",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "recognized front")
        #expect(!model.subtitles[0].isGap)
        #expect(model.subtitles[1].isGap)
        #expect(model.subtitles[1].source == ContentViewModel.whisperProgressivePlaceholderSourceLabel)
        #expect(abs(model.subtitles[1].start - 2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 10) < 0.0001)
        #expect(reviewFields.last?["recognized_subtitle_count"] == .int(1))
        #expect(reviewFields.last?["placeholder_gap_count"] == .int(1))
        #expect(reviewFields.last?["placeholder_gap_coverage_sec"] == .double(8))
    }

    @Test func whisperProgressiveSnapshotMovesSelectionFromPlaceholderGapToGeneratedDraft() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.installWhisperProgressivePlaceholderTimeline(
            duration: 10,
            reason: "test",
            startedUptime: ProcessInfo.processInfo.systemUptime
        )
        let placeholderID = model.subtitles[0].id
        model.selectedSubtitleID = placeholderID
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognized front",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.selectedSubtitleID == rowID)
        #expect(model.subtitles.first(where: { $0.id == rowID })?.isGap == false)
        #expect(reviewFields.last?["selected_before"] == .string(placeholderID.uuidString))
        #expect(reviewFields.last?["selected_after"] == .string(rowID.uuidString))
        #expect(reviewFields.last?["selected_after_source"] == .string(ContentViewModel.whisperProgressiveRecognitionSourceLabel))
        #expect(reviewFields.last?["selected_after_is_gap"] == .bool(false))
        #expect(reviewFields.last?["selected_after_reason"] == .string("nearest_generated_subtitle"))
    }

    @Test func whisperProgressiveSnapshotSelectsNearestGeneratedDraftToPlayhead() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 10,
            duration: 30,
            currentFrame: 300,
            totalFrames: 900,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let firstID = UUID()
        let secondID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: firstID,
                start: 0,
                end: 2,
                text: "early draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: secondID,
                start: 8,
                end: 11,
                text: "near playhead draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.selectedSubtitleID == secondID)
        #expect(reviewFields.last?["selected_after"] == .string(secondID.uuidString))
        #expect(reviewFields.last?["selected_after_reason"] == .string("nearest_generated_subtitle"))
    }

    @Test func whisperProgressiveSnapshotHidesRecognizingDraftUntilStable() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognizing first row",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.isEmpty)
        #expect(reviewFields.last?["stable_row_count"] == .int(0))
        #expect(reviewFields.last?["recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_hidden_for_accuracy"] == .int(1))
        #expect(reviewFields.last?["published_recognizing_row_count"] == .int(0))
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(false))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("stable_rows_only"))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(0))
    }

    @Test func whisperProgressiveStableRowsPublishAsOneLineEditorSubtitles() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "first line\nsecond line",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles[0].text == "first line second line")
        #expect(model.subtitles.allSatisfy { !$0.text.contains("\n") && !$0.text.contains("\r") })
        #expect(reviewFields.last?["stable_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_row_count"] == .int(0))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(1))
        #expect(reviewFields.last?["one_line_violation_count"] == .int(0))
    }

    @Test func whisperProgressiveRepeatedSnapshotSkipsNoopSubtitlePublish() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        let packet = makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "stable row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ])

        model.applyWhisperProgressiveSnapshot(packet)
        model.applyWhisperProgressiveSnapshot(packet)

        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(reviewFields.count == 2)
        #expect(reviewFields.first?["subtitle_patch_inserted_count"] == .int(1))
        #expect(reviewFields.first?["subtitle_patch_applied"] == .bool(true))
        #expect(reviewFields.last?["subtitle_patch_reused_count"] == .int(1))
        #expect(reviewFields.last?["subtitle_patch_changed_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_inserted_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_removed_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_noop"] == .bool(true))
        #expect(reviewFields.last?["subtitle_patch_applied"] == .bool(false))
    }

    @Test func whisperProgressiveSnapshotPatchTracksChangedExistingSubtitle() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        let sourceWindowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "first stable row",
                state: .stableDraft,
                sourceWindowID: sourceWindowID
            )
        ]))
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "updated stable row",
                state: .stableDraft,
                sourceWindowID: sourceWindowID
            )
        ], sequence: 2))

        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles.first?.text == "updated stable row")
        #expect(reviewFields.last?["subtitle_patch_reused_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_changed_count"] == .int(1))
        #expect(reviewFields.last?["subtitle_patch_inserted_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_removed_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_noop"] == .bool(false))
        #expect(reviewFields.last?["subtitle_patch_applied"] == .bool(true))
    }

    @Test func whisperProgressiveStableRowsCanBeEditedBeforeFinalSnapshot() {
        let model = ContentViewModel(previewMode: false)
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "live draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.updateSubtitleText(for: rowID, to: "test입니다")
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.2,
                end: 1.8,
                text: "late machine overwrite",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "test입니다")
        #expect(model.whisperProgressiveProtectedRanges[rowID] == RecognitionTimeRange(start: 0, end: 2))
    }

    @Test func whisperProgressiveCleanupIgnoresHiddenRecognizingRows() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let stableID = UUID()
        let unprotectedID = UUID()
        let protectedID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: stableID,
                start: 0,
                end: 2,
                text: "stable draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: unprotectedID,
                start: 2,
                end: 4,
                text: "temporary recognizing",
                state: .recognizing,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: protectedID,
                start: 4,
                end: 6,
                text: "editable recognizing",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        let removedCount = model.cleanupWhisperProgressiveTemporaryRows(reason: "test_cancelled")

        #expect(removedCount == 0)
        #expect(model.subtitles.map(\.id) == [stableID])
        #expect(model.subtitles[0].text == "stable draft")
        #expect(model.whisperProgressiveProtectedRanges.isEmpty)
        let cleanup = recorder.events.last { $0.0 == "whisper_progressive_temp_rows_cleanup" }?.1
        #expect(cleanup?["reason"] == .string("test_cancelled"))
        #expect(cleanup?["candidate_recognizing_row_count"] == .int(0))
        #expect(cleanup?["removed_row_count"] == .int(0))
        #expect(cleanup?["preserved_protected_row_count"] == .int(0))
        #expect(cleanup?["status"] == .string("cleaned"))
    }

    @Test func whisperProgressiveCleanupDefersWhileBoundaryDragIsActive() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-cleanup-drag.mp4"
        )
        let rowID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "dragging stable row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        let removedCount = model.cleanupWhisperProgressiveTemporaryRows(reason: "test_cancelled_during_drag")

        #expect(removedCount == 0)
        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles[0].text == "dragging stable row")
        let cleanup = recorder.events.last { $0.0 == "whisper_progressive_temp_rows_cleanup" }?.1
        #expect(cleanup?["reason"] == .string("test_cancelled_during_drag"))
        #expect(cleanup?["candidate_recognizing_row_count"] == .int(0))
        #expect(cleanup?["removed_row_count"] == .int(0))
        #expect(cleanup?["active_drag_session"] == .string("boundary"))
        #expect(cleanup?["status"] == .string("deferred_for_drag"))
    }

    @Test func whisperProgressiveSnapshotDefersWhileBoundaryDragIsActive() {
        var events: [String] = []
        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            fieldsByEvent[event, default: []].append(fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-drag-conflict.mp4"
        )
        let rowID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "owner row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.1,
                end: 1.9,
                text: "late machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.pendingWhisperProgressiveSnapshot?.packet.sequence == 2)
        #expect(events.contains("whisper_progressive_snapshot_deferred_for_drag"))
    }

    @Test func finishingBoundaryDragFlushesDeferredWhisperSnapshotWithoutOverwritingDragEdit() {
        var events: [String] = []
        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            fieldsByEvent[event, default: []].append(fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-drag-conflict.mp4"
        )
        let rowID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "owner row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.1,
                end: 1.9,
                text: "late machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))
        model.finishSubtitleBoundaryDrag(
            segmentID: rowID,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 75
        )

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.subtitles[0].end == 2.5)
        #expect(model.whisperProgressiveProtectedRanges[rowID] == RecognitionTimeRange(start: 0, end: 2.5))
        #expect(events.contains("whisper_progressive_snapshot_deferred_applied"))
        #expect(events.filter { $0 == "whisper_progressive_review_snapshot" }.count == 2)
    }

    @Test func cancellingBoundaryDragFlushesLatestDeferredWhisperSnapshot() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-drag-cancel.mp4"
        )
        let rowID = UUID()
        let latestID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "before cancel",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2,
                text: "older pending",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: latestID,
                start: 0,
                end: 2,
                text: "latest pending",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 3))

        #expect(model.pendingWhisperProgressiveSnapshot?.packet.sequence == 3)
        model.cancelSubtitleBoundaryDrag()

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.map(\.id) == [latestID])
        #expect(model.subtitles[0].text == "latest pending")
    }

    @Test func progressiveSnapshotPublishesImmediatelyDuringPlayback() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-playback-hold.mp4"
        )
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 0,
                end: 2,
                text: "visible before playback",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        let latestID = UUID()
        model.isPlaying = true
        model.playbackController.syncPlaybackActive(true)
        _ = model.playbackTimelineStateForActiveSubtitleSync()
        #expect(model.playbackTimelineCacheSnapshot != nil)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2,
                text: "visible during playback",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: latestID,
                start: 0,
                end: 2,
                text: "latest visible during playback",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 3))

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.map(\.id) == [latestID])
        #expect(model.displayedSubtitles.map(\.id) == [latestID])
        #expect(model.playbackTimelineCacheSnapshot == nil)
        #expect(model.playbackHasDeferredTimelineCacheInvalidation == false)
        #expect(model.subtitles[0].text == "latest visible during playback")
        #expect(!events.contains("whisper_progressive_snapshot_coalesced_for_playback"))
        #expect(events.filter { $0 == "whisper_progressive_review_snapshot" }.count == 3)

        model.setPlaybackActive(false)

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.map(\.id) == [latestID])
        #expect(!events.contains("whisper_progressive_snapshot_coalesced_applied"))
    }

    @Test func playbackStartReplaysRecognizingProgressiveRowsWithoutWaitingForStop() async {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-playback-start-recognizing.mp4"
        )
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(phase: .recognizing)
        let liveID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: liveID,
                start: 0,
                end: 2,
                text: "visible as playback starts",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.isEmpty)

        model.setPlaybackActive(true)

        await waitForViewModelTasks(until: { model.subtitles.map(\.id) == [liveID] })

        #expect(model.subtitles.map(\.id) == [liveID])
        #expect(model.subtitles[0].text == "visible as playback starts")
        #expect(events.contains("whisper_progressive_snapshot_replayed_for_playback_start"))
        #expect(events.filter { $0 == "whisper_progressive_review_snapshot" }.count == 2)
    }

    @Test func speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-full-replacement-drag.mp4"
        )
        let rowID = UUID()
        model.subtitles = [
            SubtitleSegment(id: rowID, index: 1, start: 0, end: 2, text: "owner row")
        ]

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.1, end: 1.8, text: "full replacement")
        ], sourceLabel: "Full STT")

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.pendingSpeechAutoCaptionReplacement?.sourceLabel == "Full STT")
        #expect(model.pendingSpeechAutoCaptionReplacement?.segments.count == 1)
        #expect(events.contains("speech_auto_caption_deferred_for_drag"))
        #expect(!events.contains("speech_auto_caption_applied"))
    }

    @Test func finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-full-replacement-finish.mp4"
        )
        let rowID = UUID()
        model.subtitles = [
            SubtitleSegment(id: rowID, index: 1, start: 0, end: 2, text: "owner row")
        ]

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.1, end: 1.8, text: "older replacement")
        ], sourceLabel: "Older STT")
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.2, end: 1.9, text: "latest replacement")
        ], sourceLabel: "Latest STT")
        model.finishSubtitleBoundaryDrag(
            segmentID: rowID,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 75
        )

        #expect(model.pendingSpeechAutoCaptionReplacement == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.subtitles[0].end == 2.5)
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.subtitles[0].end == 2)
        #expect(events.filter { $0 == "speech_auto_caption_deferred_for_drag" }.count == 2)
        #expect(events.contains("speech_auto_caption_deferred_applied"))
        #expect(events.contains("speech_auto_caption_applied"))
    }

    @Test func cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-full-replacement-cancel.mp4"
        )
        let rowID = UUID()
        model.subtitles = [
            SubtitleSegment(id: rowID, index: 1, start: 0, end: 2, text: "owner row")
        ]

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.1, end: 2.1, text: "older replacement")
        ], sourceLabel: "Older Cancel STT")
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.5, end: 2.5, text: "replacement after cancel")
        ], sourceLabel: "Cancel STT")
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        model.cancelSubtitleBoundaryDrag()

        #expect(model.pendingSpeechAutoCaptionReplacement == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].text == "replacement after cancel")
        #expect(model.subtitles[0].source == "Cancel STT")
    }

    @Test func whisperProgressiveProofMetricPolicyCountsVisibleDraftProofFields() {
        let clean = SubtitleSegment(index: 1, start: 0, end: 1, text: "single line")
        let multiline = SubtitleSegment(index: 2, start: 1, end: 2, text: "two\nlines")
        let gap = SubtitleSegment(index: 3, start: 2, end: 3, text: "", isGap: true)
        let long = SubtitleSegment(index: 4, start: 3, end: 14, text: "long row")

        #expect(WhisperProgressiveProofMetricPolicy.oneLineViolationCount(in: [clean, multiline]) == 1)
        #expect(WhisperProgressiveProofMetricPolicy.progressIsVisible(fraction: 0.02))
        #expect(WhisperProgressiveProofMetricPolicy.progressIsVisible(fraction: 1))
        #expect(!WhisperProgressiveProofMetricPolicy.progressIsVisible(fraction: 1.2))
        #expect(WhisperProgressiveProofMetricPolicy.progressiveUpdateCount(visibleDraftSnapshotCount: 0) == 0)
        #expect(WhisperProgressiveProofMetricPolicy.progressiveUpdateCount(visibleDraftSnapshotCount: 3) == 2)
        let stats = WhisperProgressiveProofMetricPolicy.subtitleDurationStats(
            in: [clean, multiline, gap, long]
        )
        #expect(stats.rowCount == 3)
        #expect(stats.minimum == 1)
        #expect(stats.p50 == 1)
        #expect(stats.p95 == 11)
        #expect(stats.maximum == 11)
        #expect(stats.total == 13)
        #expect(stats.longRowCount == 1)
    }

    @Test func whisperProgressiveProofAuditPolicyHashesEditedTextWithoutLoggingText() {
        let editedText = "test입니다 owner edit"

        #expect(WhisperProgressiveProofAuditPolicy.editedTextHashAlgorithm == "sha256_utf8")
        #expect(WhisperProgressiveProofAuditPolicy.textHash(editedText).count == 64)
        #expect(WhisperProgressiveProofAuditPolicy.textHash(editedText) == "806c65e277a861d5a633807c9363b185ea53213bb2366f0017fc865a2f12d0a1")
        #expect(WhisperProgressiveProofAuditPolicy.utf8ByteCount(editedText) == Data(editedText.utf8).count)
    }

    @Test func whisperProgressiveProofAuditPolicyBuildsLocaleLanguageAndMediaIdentityFields() {
        let mediaURL = URL(fileURLWithPath: "/tmp/taption-english-proof.mp4")
        let fields = WhisperProgressiveProofAuditPolicy.identityFields(
            environment: [
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LANGUAGE_CODE": "en",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_SHA256": "abcdef",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_BYTE_COUNT": "123456",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_OWNERSHIP": "taption_owned",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_CLIP_ID": "english-smoke",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_RUN_ID": "run-en"
            ],
            mediaURL: mediaURL,
            localeIdentifier: "en-US"
        )

        #expect(WhisperProgressiveProofAuditPolicy.normalizedLocaleIdentifier(" ") == "ko-KR")
        #expect(WhisperProgressiveProofAuditPolicy.languageCode(localeIdentifier: "ko-KR") == "ko")
        #expect(WhisperProgressiveProofAuditPolicy.languageCode(localeIdentifier: "en-US") == "en")
        #expect(fields["locale"] == .string("en-US"))
        #expect(fields["language_code"] == .string("en"))
        #expect(fields["media_filename"] == .string("taption-english-proof.mp4"))
        #expect(fields["media_sha256"] == .string("abcdef"))
        #expect(fields["media_ownership"] == .string("taption_owned"))
        #expect(fields["media_byte_count"] == .int(123456))
        #expect(fields["clip_id"] == .string("english-smoke"))
        #expect(fields["proof_run_id"] == .string("run-en"))
    }

    @Test func whisperProgressiveRuntimeFieldsExposeFastProofBreakdown() {
        let metrics = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.4,
            clipAudioCacheElapsed: 0.7,
            usesClipAudioCache: true,
            transcriptionElapsed: 1.5,
            packagingElapsed: 0.03,
            windowElapsed: 1.95,
            batchWindowCount: 2
        )
        let fields = ContentViewModel.whisperProgressiveRuntimeFields(metrics)

        #expect(fields["runtime_audio_extraction_elapsed_sec"] == .double(0.4))
        #expect(fields["runtime_clip_audio_cache_elapsed_sec"] == .double(0.7))
        #expect(fields["runtime_clip_audio_cache_used"] == .bool(true))
        #expect(fields["runtime_vad_elapsed_sec"] == .double(0))
        #expect(fields["runtime_transcription_elapsed_sec"] == .double(1.5))
        #expect(fields["runtime_packaging_elapsed_sec"] == .double(0.03))
        #expect(fields["runtime_window_elapsed_sec"] == .double(1.95))
        #expect(fields["runtime_batch_window_count"] == .int(2))
        #expect(fields["resource_governor_policy"] == .string("standard"))
        #expect(fields["resource_governor_throttled"] == .bool(false))
        #expect(fields["real_time_factor"] == .double(0))
    }

    @Test func whisperProgressiveRuntimeFieldsExposeDynamicResourceGovernor() {
        let metrics = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.1,
            transcriptionElapsed: 0.8,
            packagingElapsed: 0.02,
            windowElapsed: 0.95,
            resourceGovernorPolicyID: "interactive_throttle",
            resourceGovernorThrottled: true,
            resourceGovernorWorkerCount: 1,
            resourceGovernorPublishMinimumInterval: 0.45,
            resourceGovernorPlaybackActive: true,
            resourceGovernorEditActive: false
        )
        let fields = ContentViewModel.whisperProgressiveRuntimeFields(metrics)

        #expect(fields["resource_governor_policy"] == .string("interactive_throttle"))
        #expect(fields["resource_governor_throttled"] == .bool(true))
        #expect(fields["resource_governor_worker_count"] == .int(1))
        #expect(fields["resource_governor_publish_interval_sec"] == .double(0.45))
        #expect(fields["resource_governor_playback_active"] == .bool(true))
        #expect(fields["resource_governor_edit_active"] == .bool(false))
    }

    @Test func whisperProgressiveRuntimeMetricMergePreservesObservedThrottle() {
        let throttled = ContentViewModel.whisperProgressiveRuntimeFields(
            WhisperRecognitionProgressiveRuntimeMetrics(
                audioExtractionElapsed: 0.1,
                transcriptionElapsed: 0.8,
                packagingElapsed: 0.02,
                windowElapsed: 0.95,
                resourceGovernorPolicyID: "interactive_throttle",
                resourceGovernorThrottled: true,
                resourceGovernorWorkerCount: 1,
                resourceGovernorPublishMinimumInterval: 0.45,
                resourceGovernorPlaybackActive: true,
                resourceGovernorEditActive: false
            )
        )
        let idle = ContentViewModel.whisperProgressiveRuntimeFields(
            WhisperRecognitionProgressiveRuntimeMetrics(
                audioExtractionElapsed: 0.1,
                transcriptionElapsed: 0.8,
                packagingElapsed: 0.02,
                windowElapsed: 0.95,
                resourceGovernorPolicyID: "standard",
                resourceGovernorThrottled: false,
                resourceGovernorWorkerCount: 2,
                resourceGovernorPublishMinimumInterval: 0.35,
                resourceGovernorPlaybackActive: false,
                resourceGovernorEditActive: false
            )
        )
        let observed = ContentViewModel.mergedWhisperProgressiveRuntimeMetricFields(
            previous: ContentViewModel.mergedWhisperProgressiveRuntimeMetricFields(
                previous: [:],
                current: throttled
            ),
            current: idle
        )

        #expect(observed["resource_governor_throttled"] == .bool(false))
        #expect(observed["resource_governor_throttled_during_recognition"] == .bool(true))
        #expect(
            observed["resource_governor_throttle_policy_during_recognition"]
                == .string("interactive_throttle")
        )
        #expect(observed["resource_governor_worker_count_during_recognition"] == .int(1))
        #expect(observed["resource_governor_playback_active_during_recognition"] == .bool(true))
    }

    @Test func whisperRecognitionBackgroundTaskPriorityProtectsInteractiveLanes() {
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: .smallMultilingual,
                playbackActive: false,
                editActive: false
            ) == "user_initiated_waiting"
        )
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: .smallMultilingual,
                playbackActive: true,
                editActive: false
            ) == "utility_interactive"
        )
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: .largeMultilingual,
                playbackActive: false,
                editActive: false
            ) == "utility_heavy_model"
        )
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriority(
                modelID: .largeMultilingual,
                playbackActive: false,
                editActive: false
            ) == .utility
        )
    }

    @Test func whisperProgressiveCompletionRuntimeFieldsPreserveObservedThrottleAggregate() {
        let latestAggregate = ContentViewModel.mergedWhisperProgressiveRuntimeMetricFields(
            previous: [:],
            current: ContentViewModel.whisperProgressiveRuntimeFields(
                WhisperRecognitionProgressiveRuntimeMetrics(
                    audioExtractionElapsed: 0.1,
                    transcriptionElapsed: 0.8,
                    packagingElapsed: 0.02,
                    windowElapsed: 0.95,
                    resourceGovernorPolicyID: "interactive_throttle",
                    resourceGovernorThrottled: true,
                    resourceGovernorWorkerCount: 1,
                    resourceGovernorPublishMinimumInterval: 0.45,
                    resourceGovernorPlaybackActive: true,
                    resourceGovernorEditActive: false
                )
            )
        )
        let finalIdle = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.1,
            transcriptionElapsed: 0.6,
            packagingElapsed: 0.02,
            windowElapsed: 0.75,
            resourceGovernorPolicyID: "standard",
            resourceGovernorThrottled: false,
            resourceGovernorWorkerCount: 4,
            resourceGovernorPublishMinimumInterval: 0.25,
            resourceGovernorPlaybackActive: false,
            resourceGovernorEditActive: false
        )

        let completion = ContentViewModel.whisperProgressiveCompletionRuntimeFields(
            finalIdle,
            latestRuntimeMetricFields: latestAggregate
        )

        #expect(completion["resource_governor_policy"] == .string("interactive_throttle"))
        #expect(completion["resource_governor_throttled"] == .bool(true))
        #expect(completion["resource_governor_worker_count"] == .int(1))
        #expect(completion["resource_governor_throttled_during_recognition"] == .bool(true))
        #expect(completion["resource_governor_playback_active_during_recognition"] == .bool(true))
    }

    @Test func whisperRecognitionVADSpeechRangesClampToRecognitionDuration() {
        let ranges = ContentViewModel.whisperRecognitionVADSpeechRanges(
            from: [
                WaveformSpeechRange(start: -2, end: 1),
                WaveformSpeechRange(start: 4, end: 8),
                WaveformSpeechRange(start: 10, end: 12)
            ],
            duration: 10
        )

        #expect(ranges == [
            RecognitionTimeRange(start: 0, end: 1),
            RecognitionTimeRange(start: 4, end: 8)
        ])
    }

    @Test func whisperProgressiveUserEditSuppressesLaterOverlappingNewIDRows() {
        let model = ContentViewModel(previewMode: false)
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 10,
                end: 14,
                text: "machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.updateSubtitleText(for: originalID, to: "owner edit")
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 11,
                end: 13,
                text: "late overwrite",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == originalID)
        #expect(model.subtitles[0].text == "owner edit")
        #expect(model.whisperProgressiveProtectedRanges[originalID] == RecognitionTimeRange(start: 10, end: 14))
    }

    @Test func whisperProgressiveTimingEditRefreshesProtectedRange() {
        let model = ContentViewModel(previewMode: false)
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 10,
                end: 14,
                text: "machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.updateSubtitleTiming(for: originalID, startText: "00:09.00", endText: "00:15.00")
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 14.2,
                end: 14.8,
                text: "late timing overwrite",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == originalID)
        #expect(model.subtitles[0].start == 9)
        #expect(model.subtitles[0].end == 15)
        #expect(model.whisperProgressiveProtectedRanges[originalID] == RecognitionTimeRange(start: 9, end: 15))
    }

    @Test func whisperProgressiveSplitProtectsDerivedRows() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 0,
                end: 6,
                text: "left right",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.splitSubtitleSegment(
            segmentID: originalID,
            splitFrame: 90,
            leftText: "left",
            rightText: "right"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.allSatisfy { $0.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel })
        #expect(model.whisperProgressiveProtectedRanges.count == 2)
        #expect(model.whisperProgressiveProtectedRanges[model.subtitles[0].id] == RecognitionTimeRange(start: 0, end: 3))
        #expect(model.whisperProgressiveProtectedRanges[model.subtitles[1].id] == RecognitionTimeRange(start: 3, end: 6))
    }

    @Test func whisperMenuSelectsThreeModelsAndStartRequiresVideo() throws {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })

        model.selectWhisperRecognitionModel(.mediumMultilingual)

        #expect(model.whisperRecognitionMenuState.selectedModelID == .mediumMultilingual)
        #expect(model.whisperRecognitionMenuState.phase == .idle)
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual selected")
        #expect(events.contains("whisper_menu_model_selected"))

        model.selectWhisperRecognitionModel(.largeMultilingual)

        #expect(model.whisperRecognitionMenuState.selectedModelID == .largeMultilingual)
        #expect(model.whisperRecognitionMenuState.detailText == "Large Multilingual selected")

        model.selectWhisperRecognitionModel(.smallMultilingual)
        model.startWhisperRecognition()

        #expect(model.whisperRecognitionMenuState.selectedModelID == .smallMultilingual)
        #expect(model.whisperRecognitionMenuState.phase == .failed)
        #expect(model.whisperRecognitionMenuState.detailText == "Open a video before Auto Caption")
        #expect(events.contains("whisper_menu_action_rejected"))
    }

    @Test func whisperMenuHydratesInstalledModelCacheAndVersionInfoFromDisk() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        let legacyModelURL = ContentViewModel.legacyWhisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: legacyModelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: legacyModelURL) }
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let checksum = try WhisperRecognitionModelChecksum.digest(for: modelURL)
        let installInfo = WhisperRecognitionModelInstallInfo(
            modelID: .smallMultilingual,
            runtimeVariant: "openai_whisper-small",
            modelRepository: "argmaxinc/whisperkit-coreml",
            installedVersion: "openai_whisper-small-previous",
            availableVersion: "openai_whisper-small-previous",
            checksum: checksum,
            installedAtISO8601: "2026-07-01T00:00:00Z",
            localPathTail: modelURL.lastPathComponent
        )
        let infoURL = modelURL.appendingPathComponent(
            ContentViewModel.whisperMenuModelInstallInfoFilename,
            isDirectory: false
        )
        try JSONEncoder().encode(installInfo).write(to: infoURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(reason: "unit_test")

        let restoredInfo = try #require(model.whisperRecognitionMenuState.modelInstallInfosByID[.smallMultilingual])
        let expectedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(restoredInfo.installedVersion == "openai_whisper-small-previous")
        #expect(restoredInfo.availableVersion == "openai_whisper-small")
        #expect(restoredInfo.isUpdateAvailable)
        #expect(restoredInfo.checksum == checksum)
        #expect(restoredInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(restoredInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(restoredInfo.installedByteCount == expectedByteCount)
        #expect(restoredInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.documentsWhisperMenu)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["restored_model_count"] == .int(1)
                && fields["checksum_verified_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuHydrateRepairsInstallInfoChecksumMismatchWithoutDeletingCompleteDirectory() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let actualChecksum = try WhisperRecognitionModelChecksum.digest(for: modelURL)
        let installInfo = WhisperRecognitionModelInstallInfo(
            modelID: .smallMultilingual,
            runtimeVariant: "openai_whisper-small",
            modelRepository: "argmaxinc/whisperkit-coreml",
            installedVersion: "openai_whisper-small",
            availableVersion: "openai_whisper-small",
            checksum: String(repeating: "0", count: 64),
            installedAtISO8601: "2026-07-01T00:00:00Z",
            localPathTail: modelURL.lastPathComponent
        )
        let infoURL = modelURL.appendingPathComponent(
            ContentViewModel.whisperMenuModelInstallInfoFilename,
            isDirectory: false
        )
        try JSONEncoder().encode(installInfo).write(to: infoURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(reason: "unit_test")

        let restoredInfo = try #require(model.whisperRecognitionMenuState.modelInstallInfosByID[.smallMultilingual])
        let expectedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(restoredInfo.checksum == actualChecksum)
        #expect(restoredInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(restoredInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(restoredInfo.installedByteCount == expectedByteCount)
        #expect(restoredInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.documentsWhisperMenu)
        #expect(fileManager.fileExists(atPath: modelURL.path))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["restored_model_count"] == .int(1)
                && fields["checksum_mismatch_model_count"] == .int(1)
                && fields["checksum_mismatch_model_ids"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue)
                && fields["checksum_mismatch_repaired_model_count"] == .int(1)
                && fields["checksum_mismatch_repaired_model_ids"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue)
                && fields["checksum_verified_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuInstallChecksumRefreshReusesCurrentInstallInfoOnly() throws {
        let modelURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("WhisperInstallChecksumRefresh", isDirectory: true)
            .appendingPathComponent("openai_whisper-small", isDirectory: true)
        let checksum = String(repeating: "a", count: 64)
        let installInfo = ContentViewModel.whisperMenuModelInstallInfo(
            for: .smallMultilingual,
            modelURL: modelURL,
            checksum: checksum,
            installedAtISO8601: "2026-07-04T00:00:00Z"
        )

        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: installInfo
        ) == checksum)

        let mismatchedPathInfo = WhisperRecognitionModelInstallInfo(
            modelID: installInfo.modelID,
            runtimeVariant: installInfo.runtimeVariant,
            modelRepository: installInfo.modelRepository,
            installedVersion: installInfo.installedVersion,
            availableVersion: installInfo.availableVersion,
            checksum: installInfo.checksum,
            installedAtISO8601: installInfo.installedAtISO8601,
            localPathTail: "other-folder"
        )
        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: mismatchedPathInfo
        ) == nil)

        let mismatchedChecksumSourceInfo = WhisperRecognitionModelInstallInfo(
            modelID: installInfo.modelID,
            runtimeVariant: installInfo.runtimeVariant,
            modelRepository: installInfo.modelRepository,
            installedVersion: installInfo.installedVersion,
            availableVersion: installInfo.availableVersion,
            checksum: installInfo.checksum,
            checksumAlgorithm: installInfo.checksumAlgorithm,
            checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
            installedByteCount: installInfo.installedByteCount,
            installedAtISO8601: installInfo.installedAtISO8601,
            localPathTail: installInfo.localPathTail,
            localPathCategory: installInfo.localPathCategory
        )
        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: mismatchedChecksumSourceInfo
        ) == nil)

        let emptyChecksumInfo = ContentViewModel.whisperMenuModelInstallInfo(
            for: .smallMultilingual,
            modelURL: modelURL,
            checksum: "",
            installedAtISO8601: "2026-07-04T00:00:00Z"
        )
        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: emptyChecksumInfo
        ) == nil)
    }

    @Test func whisperMenuHydratesLegacyModelCacheIntoUserVisibleDocumentsFolder() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        let legacyModelURL = ContentViewModel.legacyWhisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: legacyModelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: legacyModelURL) }
        try createCompleteWhisperMenuModelFixture(at: legacyModelURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(reason: "unit_test")

        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(fileManager.fileExists(
            atPath: modelURL
                .appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true)
                .path
        ))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["migrated_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        let downloadCacheURL = ContentViewModel.whisperMenuModelDownloadCacheDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: downloadCacheURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: downloadCacheURL) }
        try createCompleteWhisperMenuModelFixture(at: downloadCacheURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(reason: "unit_test")

        let restoredInfo = try #require(model.whisperRecognitionMenuState.modelInstallInfosByID[.smallMultilingual])
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(
            model.whisperMenuModelURLsByID[.smallMultilingual]?.standardizedFileURL.path
                == modelURL.standardizedFileURL.path
        )
        #expect(ContentViewModel.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager))
        #expect(!fileManager.fileExists(atPath: downloadCacheURL.path))
        #expect(restoredInfo.localPathTail == modelURL.lastPathComponent)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["migrated_model_count"] == .int(1)
                && fields["restored_model_count"] == .int(1)
                && fields["checksum_verified_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        let legacyModelURL = ContentViewModel.legacyWhisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: legacyModelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: legacyModelURL) }
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.downloadSelectedWhisperRecognitionModel()

        #expect(model.whisperRecognitionMenuState.phase == .installed)
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(model.whisperModelDownloadTask == nil)
        let installInfoURL = modelURL.appendingPathComponent(
            ContentViewModel.whisperMenuModelInstallInfoFilename,
            isDirectory: false
        )
        #expect(fileManager.fileExists(atPath: installInfoURL.path))
        let installInfo = try JSONDecoder().decode(
            WhisperRecognitionModelInstallInfo.self,
            from: Data(contentsOf: installInfoURL)
        )
        let expectedChecksum = try WhisperRecognitionModelChecksum.digest(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        let expectedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        #expect(installInfo.checksum == expectedChecksum)
        #expect(installInfo.checksum.count == 64)
        #expect(installInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(installInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(installInfo.installedByteCount == expectedByteCount)
        #expect(installInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.documentsWhisperMenu)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_download_skipped_local_cache"
                && fields["model_id"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue)
        })
    }

    @Test func mediumDownloadButtonUsesCompleteLocalCacheBeforeRuntimeGate() throws {
        let fileManager = FileManager.default
        let mediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: mediumURL)
        defer { try? fileManager.removeItem(at: mediumURL) }
        try createCompleteWhisperMenuModelFixture(at: mediumURL, fileManager: fileManager)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.selectWhisperRecognitionModel(.mediumMultilingual)

        model.downloadSelectedWhisperRecognitionModel()

        #expect(model.whisperRecognitionMenuState.phase == .installed)
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.mediumMultilingual))
        #expect(model.whisperModelDownloadTask == nil)
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual ready")
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_download_skipped_local_cache"
                && fields["model_id"] == .string(WhisperRecognitionModelID.mediumMultilingual.rawValue)
                && fields["model_gate_reason"] == .string("installed_usable")
                && fields["runtime_download_supported"] == .bool(false)
        })
    }

    @Test func whisperMenuPartialModelDirectoryDoesNotHydrateAsInstalled() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        try fileManager.createDirectory(at: modelURL, withIntermediateDirectories: true)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(reason: "unit_test")

        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(model.whisperRecognitionMenuState.modelInstallInfosByID[.smallMultilingual] == nil)
        #expect(!fileManager.fileExists(atPath: modelURL.path))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["restored_model_count"] == .int(0)
                && fields["partial_repaired_model_count"] == .int(1)
                && fields["partial_repaired_model_ids"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue)
        })
    }

    @Test func whisperMenuMelOnlyModelDirectoryDoesNotHydrateAsInstalled() throws {
        let fileManager = FileManager.default
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        try fileManager.createDirectory(
            at: modelURL.appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true),
            withIntermediateDirectories: true
        )
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(reason: "unit_test")

        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(model.whisperRecognitionMenuState.modelInstallInfosByID[.largeMultilingual] == nil)
        #expect(!fileManager.fileExists(atPath: modelURL.path))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["restored_model_count"] == .int(0)
                && fields["partial_repaired_model_count"] == .int(1)
                && fields["partial_repaired_model_ids"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue)
        })
    }

    @Test func whisperMenuRecognitionDurationUsesFullVideoOutsideProofMode() {
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 420, proofClipLimit: 60) == 420.0)
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 60, proofClipLimit: 60) == 60.0)
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 0, proofClipLimit: 60) == 60.0)
    }

    @Test func whisperMenuDefaultShowsAutomaticVADOnInsteadOfOff() {
        let state = WhisperRecognitionMenuState()

        #expect(state.compactEnsembleStatusText == "STT1 off · STT2 off · VAD on")
        #expect(!state.usesSTT2Candidate)
        #expect(state.ensembleIndicators.contains {
            $0.lane == .vad && $0.status == .on
        })
    }

    @Test func whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime() {
        withInternalAdminMode {
            var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"]),
                automationLogger: { event, fields in
                    fieldsByEvent[event, default: []].append(fields)
                }
            )

            model.setWhisperRecognitionSTT2CandidateEnabled(true)

            #expect(model.whisperRecognitionMenuState.usesSTT2Candidate)
            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 off · STT2 queued · VAD on")
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_enabled"] == .bool(true))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_model_id"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_source_model_card_url"] == .string("https://huggingface.co/openai/whisper-large-v3-turbo"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_model_repository"] == .string("argmaxinc/whisperkit-coreml"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_release_gate"] == .string("candidate_metadata_only"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_runtime_status"] == .string("gated_not_run"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_count"] == .int(1))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_coverage_ratio"] == .double(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_selected_source_ratio"] == .double(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_latency_sec"] == .double(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_memory_bytes_peak"] == .int(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_cancellation_status"] == .string("not_started"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_prepare_mitigation_policy"] == .string("explicit_queued_ui"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_prepare_mitigation_status"] == .string("source_ui_queue_only_no_public_exposure"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["vad_candidate_enabled"] == .bool(true))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["vad_runtime_status"] == .string("not_run"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["thermal_state"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["battery_level"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["battery_level_status"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["battery_state"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["model_id"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["reason"] == .string("model_missing"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["stt2_prepare_mitigation_policy"] == .string("deferred_dedicated_runtime_prewarm"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["stt2_prepare_mitigation_status"] == .string("source_internal_stt2_prewarm_skipped"))

            model.setWhisperRecognitionSTT2CandidateEnabled(false)

            #expect(!model.whisperRecognitionMenuState.usesSTT2Candidate)
            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 off · STT2 off · VAD on")
        }
    }

    @Test func whisperMenuRejectsSTT2CandidateOutsideInternalBuild() {
        var ignoredFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"]),
            automationLogger: { event, fields in
                if event == "whisper_menu_stt2_candidate_toggle_ignored" {
                    ignoredFields.append(fields)
                }
            }
        )

        model.setWhisperRecognitionSTT2CandidateEnabled(true)

        #expect(!model.whisperRecognitionMenuState.usesSTT2Candidate)
        #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 off · STT2 off · VAD on")
        #expect(ignoredFields.last?["requested_stt2_candidate_enabled"] == .bool(true))
        #expect(ignoredFields.last?["current_stt2_candidate_enabled"] == .bool(false))
        #expect(ignoredFields.last?["stt2_candidate_enabled"] == .bool(false))
        #expect(ignoredFields.last?["stt2_runtime_status"] == .string("not_run"))
        #expect(ignoredFields.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
        #expect(ignoredFields.last?["reason"] == .string("internal_only"))
    }

    @Test func whisperMenuStartShowsProgressAndVADOnImmediately() {
        var startedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
        })
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/recognition-source.mp4")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 420,
            currentFrame: 0,
            totalFrames: 12_600,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "recognition-source.mp4"
        )

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(model.whisperRecognitionMenuState.progressFraction >= 0.08)
        #expect(model.statusMessage == "Auto Caption starting")
        #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 running · STT2 off · VAD running")
        #expect(startedFields.last?["progress_visible"] == .bool(true))
        #expect(startedFields.last?["duration_sec"] == .double(420))
        #expect(startedFields.last?["duration_policy"] == .string("full_video"))
        #expect(startedFields.last?["recognition_media_source"] == .string("file_url"))
        #expect(startedFields.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
        #expect(startedFields.last?["whisper_compute_mel"] == .string("cpu_and_gpu"))
        #expect(startedFields.last?["whisper_compute_audio_encoder"] == .string("cpu_and_neural_engine"))
        #expect(startedFields.last?["whisper_compute_text_decoder"] == .string("cpu_and_neural_engine"))
        #expect(startedFields.last?["whisper_parallel_worker_count"] != nil)
        #expect(startedFields.last?["whisper_compute_policy_status"] == .string("coreml_accelerated_requested"))
        #expect(startedFields.last?["stt2_candidate_enabled"] == .bool(false))
        #expect(startedFields.last?["stt2_runtime_status"] == .string("not_run"))
        #expect(startedFields.last?["vad_status"] == .string("running"))
        #expect(startedFields.last?["vad_runtime_status"] == .string("not_run"))
        #expect(startedFields.last?["battery_level"] != nil)
        #expect(startedFields.last?["battery_level_status"] != nil)
        #expect(startedFields.last?["battery_state"] != nil)
    }

    @Test func autoCaptionStartsWaveformVADPreflightWhenRangesAreMissing() async throws {
        let mediaURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("auto_caption_vad_preflight.mp4")
        try Data([0, 1, 2, 3]).write(to: mediaURL, options: .atomic)
        defer { try? FileManager.default.removeItem(at: mediaURL) }

        let speechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.5, end: 2.0),
        ]
        var startedFields: [[String: AutomationLogValue]] = []
        var preflightFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            speechRegionLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 3,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 5,
                        isCancelled: false
                    )
                }
            },
            automationLogger: { event, fields in
                if event == "whisper_menu_recognition_started" {
                    startedFields.append(fields)
                }
                if event == "whisper_menu_vad_preflight_requested" {
                    preflightFields.append(fields)
                }
            }
        )
        model.selectedVideoURL = mediaURL
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: mediaURL.lastPathComponent
        )

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        await waitForViewModelTasks {
            model.waveformSpeechRanges == speechRanges
        }

        #expect(model.waveformSpeechRanges == speechRanges)
        #expect(preflightFields.last?["vad_preflight_status"] == .string("started"))
        #expect(preflightFields.last?["recognition_media_source"] == .string("file_url"))
        #expect(startedFields.last?["vad_preflight_status"] == .string("started"))
        if case .loaded(_, let rangeCount, let detectorLabel) = model.waveformSpeechRegionLoadState {
            #expect(rangeCount == speechRanges.count)
            #expect(detectorLabel == "WebRTC VAD (BSD)")
        } else {
            Issue.record("Expected Auto Caption VAD preflight to load waveform speech ranges.")
        }
    }

    @Test func whisperVADPlanPrefersLoadedWaveformRangesOverSharedAudioCache() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform_vad_plan_cache_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let mediaURL = root.appendingPathComponent("source.mp4")
        let rawURL = root.appendingPathComponent("raw.caf")
        let processedURL = root.appendingPathComponent("processed.caf")
        try Data([1, 2, 3]).write(to: mediaURL)
        try Data([4, 5, 6]).write(to: rawURL)
        try Data([7, 8, 9]).write(to: processedURL)

        let model = ContentViewModel(previewMode: false)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.5, end: 2.0),
        ]
        let sharedClipAudioCache = WhisperRecognitionSharedClipAudioCache(
            audioResult: WhisperRecognitionAudioExtractionResult(
                sourceMediaURL: mediaURL,
                rawAudioURL: rawURL,
                audioURL: processedURL,
                sourceStartTime: 0,
                requestedDuration: 3,
                outputFileType: "caf",
                outputSampleRate: 16_000,
                channelCount: 1,
                preprocessingMetrics: WhisperRecognitionAudioProcessingMetrics(
                    mode: .denoisePlusClearVoice,
                    denoiseApplied: true,
                    clearVoiceApplied: true,
                    inputRMSDBFS: -30,
                    outputRMSDBFS: -21,
                    inputPeakDBFS: -8,
                    outputPeakDBFS: -4,
                    targetSpeechRMSDBFS: -21,
                    peakCeilingDBFS: -1,
                    noiseGateThresholdDBFS: -45,
                    appliedGainDB: 3,
                    limiterGuardApplied: false,
                    processedAudioChanged: true
                )
            ),
            elapsed: 0.25
        )

        let plan = await model.prepareWhisperRecognitionVADWindowPlan(
            mediaURL: mediaURL,
            duration: 3,
            sharedClipAudioCache: sharedClipAudioCache
        )

        #expect(plan.source == "waveform_loaded_ranges")
        #expect(plan.detectorSource == "waveform_cache")
        #expect(!plan.usesSharedClipAudioCache)
        #expect(plan.sharedClipAudioCacheElapsed == 0)
        #expect(plan.speechRanges == [
            RecognitionTimeRange(start: 0.5, end: 1.0),
            RecognitionTimeRange(start: 1.5, end: 2.0),
        ])
    }

    @Test func photoLibraryAutoCaptionStartUsesPlayerAssetWhenSelectedVideoURLNil() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.selectedPhotoLibraryVideoIdentifier = "photos-local-id/L0/001"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 360,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Camera Roll Clip.mov"
        )

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL == nil)
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["media_filename"] == .string("Camera Roll Clip.mov"))
        #expect(startedFields.last?["recognition_media_source"] == .string("photo_library_player_asset"))
        #expect(startedFields.last?["duration_sec"] == .double(12))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func nleMultisourceAutoCaptionStartUsesPlayerCompositionWhenSelectedVideoURLNil() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 48,
                sourceMediaFrameCount: 48,
                fps: 24
            )
        ]
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: model.nleTimelineClips,
                timelineFPS: model.nleTimelinePrimaryFPS
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL == nil)
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["media_filename"] == .string("2 clips"))
        #expect(startedFields.last?["recognition_media_source"] == .string("nle_player_asset"))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func nleMultisourceAutoCaptionStartPrefersPlayerCompositionOverSelectedVideoURL() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/First.mov")
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 48,
                sourceMediaFrameCount: 48,
                fps: 24
            )
        ]
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: model.nleTimelineClips,
                timelineFPS: model.nleTimelinePrimaryFPS
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL?.lastPathComponent == "First.mov")
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["media_filename"] == .string("2 clips"))
        #expect(startedFields.last?["recognition_media_source"] == .string("nle_player_asset"))
        #expect(startedFields.last?["duration_sec"] == .double(5))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func whisperMenuStartLogsFixedSTT2CandidateWhenEnabled() {
        withInternalAdminMode {
            var startedFields: [[String: AutomationLogValue]] = []
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"]),
                automationLogger: { event, fields in
                    if event == "whisper_menu_recognition_started" {
                        startedFields.append(fields)
                    }
                }
            )
            model.selectedVideoURL = URL(fileURLWithPath: "/tmp/recognition-source.mp4")
            model.videoState = VideoPresentationState(
                currentTime: 0,
                duration: 90,
                currentFrame: 0,
                totalFrames: 2_700,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "recognition-source.mp4"
            )

            model.setWhisperRecognitionSTT2CandidateEnabled(true)
            model.startWhisperRecognition()
            defer { model.stopWhisperRecognition() }

            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 running · STT2 queued · VAD running")
            #expect(startedFields.last?["stt2_candidate_enabled"] == .bool(true))
            #expect(startedFields.last?["stt2_candidate_source_model_id"] == .string("openai/whisper-large-v3-turbo"))
            #expect(startedFields.last?["stt2_candidate_source_license"] == .string("mit"))
            #expect(startedFields.last?["stt2_candidate_model_id"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue))
            #expect(startedFields.last?["stt2_candidate_runtime_variant"] == .string("openai_whisper-large-v3-v20240930_626MB"))
            #expect(startedFields.last?["stt2_license_metadata_status"] == .string("source_license_mit_checked_2026-06-28_release_review_required"))
            #expect(startedFields.last?["stt2_runtime_status"] == .string("not_run"))
            #expect(startedFields.last?["stt2_candidate_count"] == .int(1))
            #expect(startedFields.last?["stt2_coverage_ratio"] == .double(0))
            #expect(startedFields.last?["stt2_selected_source_ratio"] == .double(0))
            #expect(startedFields.last?["stt2_latency_sec"] == .double(0))
            #expect(startedFields.last?["stt2_memory_bytes_peak"] == .int(0))
            #expect(startedFields.last?["stt2_cancellation_status"] == .string("not_started"))
            #expect(startedFields.last?["stt2_prepare_mitigation_policy"] == .string("explicit_queued_ui"))
            #expect(startedFields.last?["stt2_prepare_mitigation_status"] == .string("source_ui_queue_only_no_public_exposure"))
            #expect(startedFields.last?["vad_status"] == .string("running"))
            #expect(startedFields.last?["thermal_state"] != nil)
            #expect(startedFields.last?["battery_level"] != nil)
            #expect(startedFields.last?["battery_level_status"] != nil)
            #expect(startedFields.last?["battery_state"] != nil)
        }
    }

    @Test func whisperMenuIgnoresBusySTT2ToggleWithNotRunDiagnostics() {
        withInternalAdminMode {
            var ignoredFields: [[String: AutomationLogValue]] = []
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"]),
                automationLogger: { event, fields in
                    if event == "whisper_menu_stt2_candidate_toggle_ignored" {
                        ignoredFields.append(fields)
                    }
                }
            )
            model.selectedVideoURL = URL(fileURLWithPath: "/tmp/recognition-source.mp4")
            model.videoState = VideoPresentationState(
                currentTime: 0,
                duration: 90,
                currentFrame: 0,
                totalFrames: 2_700,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "recognition-source.mp4"
            )

            model.startWhisperRecognition()
            defer { model.stopWhisperRecognition() }
            model.setWhisperRecognitionSTT2CandidateEnabled(true)

            #expect(!model.whisperRecognitionMenuState.usesSTT2Candidate)
            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 running · STT2 off · VAD running")
            #expect(ignoredFields.last?["requested_stt2_candidate_enabled"] == .bool(true))
            #expect(ignoredFields.last?["current_stt2_candidate_enabled"] == .bool(false))
            #expect(ignoredFields.last?["stt2_candidate_enabled"] == .bool(false))
            #expect(ignoredFields.last?["stt2_candidate_model_id"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue))
            #expect(ignoredFields.last?["stt2_runtime_status"] == .string("not_run"))
            #expect(ignoredFields.last?["stt2_candidate_count"] == .int(0))
            #expect(ignoredFields.last?["stt2_cancellation_status"] == .string("not_started"))
            #expect(ignoredFields.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
            #expect(ignoredFields.last?["vad_candidate_enabled"] == .bool(true))
            #expect(ignoredFields.last?["vad_runtime_status"] == .string("not_run"))
            #expect(ignoredFields.last?["phase"] == .string("recognizing"))
            #expect(ignoredFields.last?["reason"] == .string("busy"))
            #expect(ignoredFields.last?["thermal_state"] != nil)
            #expect(ignoredFields.last?["battery_level"] != nil)
            #expect(ignoredFields.last?["battery_level_status"] != nil)
            #expect(ignoredFields.last?["battery_state"] != nil)
        }
    }

    @Test func whisperProgressiveDraftSegmentsUseRecognizedTranscriptPolicy() {
        let whisperSegment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "recognized",
            source: VoiceInputPlaceholderPolicy.whisperRecognizedTranscriptSource
        )
        let manualSegment = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "manual"
        )

        #expect(VoiceInputPlaceholderPolicy.isRecognizedTranscript(whisperSegment))
        #expect(!VoiceInputPlaceholderPolicy.isRecognizedTranscript(manualSegment))
    }

    @Test func whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu() {
        let state = WhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: 0.42,
            detailText: "Auto Caption 42% · 12 draft rows",
            ensembleIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .running),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .queued),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: .queued)
            ]
        )

        #expect(state.isRecognitionRunning)
        #expect(state.progressFraction == 0.42)
        #expect(state.compactEnsembleStatusText == "STT1 running · STT2 queued · VAD queued")
    }

    @Test func whisperMenuCancelDownloadUpdatesStateAndKeepsRecognitionTaskSeparate() throws {
        let fileManager = FileManager.default
        let partialLargeURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialLargeURL)
        try fileManager.createDirectory(at: partialLargeURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialLargeURL) }

        var events: [String] = []
        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            fieldsByEvent[event, default: []].append(fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .largeMultilingual,
            phase: .downloading,
            progressFraction: 0.42,
            detailText: "Downloading Large Multilingual"
        )
        model.whisperModelDownloadTask = Task { try? await Task.sleep(nanoseconds: 5_000_000_000) }

        model.cancelWhisperRecognitionModelDownload()

        #expect(!fileManager.fileExists(atPath: partialLargeURL.path))
        #expect(model.whisperRecognitionMenuState.phase == .cancelled)
        #expect(model.whisperRecognitionMenuState.progressFraction == 0.42)
        #expect(model.whisperRecognitionMenuState.detailText == "Model download cancelled")
        #expect(model.whisperModelDownloadTask == nil)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(events.contains("whisper_menu_model_download_cancelled"))
        #expect(events.contains("whisper_menu_model_partial_download_removed"))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["reason"] == .string("cancelled"))
    }

    @Test func whisperMenuStoragePressureCleanupRemovesPartialModelArtifacts() throws {
        let fileManager = FileManager.default
        let partialLargeURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialLargeURL)
        try fileManager.createDirectory(at: partialLargeURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialLargeURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })

        let removedCount = model.cleanupWhisperMenuPartialDownload(
            modelID: .largeMultilingual,
            reason: "storage_pressure"
        )

        #expect(removedCount == 1)
        #expect(!fileManager.fileExists(atPath: partialLargeURL.path))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["reason"] == .string("storage_pressure"))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["deleted_artifact_count"] == .int(1))
    }

    @Test func whisperMenuDownloadFailureRollbackRemovesPartialModelArtifacts() throws {
        let fileManager = FileManager.default
        let partialSmallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialSmallURL)
        try fileManager.createDirectory(at: partialSmallURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialSmallURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })

        let removedCount = model.rollbackWhisperMenuModelDownloadFailure(modelID: .smallMultilingual)

        #expect(removedCount == 1)
        #expect(!fileManager.fileExists(atPath: partialSmallURL.path))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["reason"] == .string("download_failed"))
        #expect(fieldsByEvent["whisper_menu_model_download_rollback_completed"]?.last?["removed_artifact_count"] == .int(1))
        #expect(fieldsByEvent["whisper_menu_model_download_rollback_completed"]?.last?["reason"] == .string("download_failed"))
    }

    @Test func whisperMenuDeleteRemovesSelectedModelDirectoryOnly() async throws {
        let fileManager = FileManager.default
        let menuBaseURL = ContentViewModel.whisperMenuModelBaseURL(fileManager: fileManager)
        let smallURL = menuBaseURL.appendingPathComponent("openai_whisper-small", isDirectory: true)
        let mediumURL = menuBaseURL.appendingPathComponent("openai_whisper-medium", isDirectory: true)

        try? fileManager.removeItem(at: menuBaseURL)
        try fileManager.createDirectory(at: smallURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: mediumURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: menuBaseURL) }

        let model = ContentViewModel(previewMode: false)
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Small Multilingual downloaded"
        )

        model.deleteSelectedWhisperRecognitionModel()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(!fileManager.fileExists(atPath: smallURL.path))
        #expect(fileManager.fileExists(atPath: mediumURL.path))
        #expect(fileManager.fileExists(atPath: menuBaseURL.path))
        #expect(model.whisperRecognitionMenuState.installedModelIDs.isEmpty)
    }

    @Test func whisperMenuPrewarmIgnoresPartialModelDirectory() throws {
        let fileManager = FileManager.default
        let partialSmallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialSmallURL)
        try fileManager.createDirectory(at: partialSmallURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialSmallURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Small Multilingual downloaded"
        )

        model.prewarmSelectedWhisperRecognitionModelForMenu()

        #expect(model.whisperModelPrewarmTask == nil)
        #expect(fieldsByEvent["whisper_menu_model_prewarm_skipped"]?.last?["model_id"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue))
        #expect(fieldsByEvent["whisper_menu_model_prewarm_skipped"]?.last?["reason"] == .string("model_missing"))
        #expect(fieldsByEvent["whisper_menu_model_prewarm_started"] == nil)
    }

    @Test func whisperMenuEditorReadySkipsAutomaticPrewarmDuringProofLaunches() throws {
        let fileManager = FileManager.default
        let smallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: smallURL)
        try createCompleteWhisperMenuModelFixture(at: smallURL, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: smallURL) }

        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            phase: .idle,
            progressFraction: 1,
            detailText: "Small Multilingual ready"
        )

        model.prewarmSelectedWhisperRecognitionModelForEditorReady(
            environment: ["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF": "1"]
        )

        #expect(model.whisperModelPrewarmTask == nil)
        #expect(!events.contains("whisper_menu_model_prewarm_started"))
    }

    @Test func whisperMenuDeleteCleansMediumRuntimeArtifacts() async throws {
        let fileManager = FileManager.default
        let menuBaseURL = ContentViewModel.whisperMenuModelBaseURL(fileManager: fileManager)
        let smallURL = menuBaseURL.appendingPathComponent("openai_whisper-small", isDirectory: true)
        let largeURL = menuBaseURL.appendingPathComponent("openai_whisper-large-v3-v20240930_626MB", isDirectory: true)
        let nestedMediumCacheURL = menuBaseURL
            .appendingPathComponent("models", isDirectory: true)
            .appendingPathComponent("argmaxinc", isDirectory: true)
            .appendingPathComponent("whisperkit-coreml", isDirectory: true)
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent("huggingface", isDirectory: true)
            .appendingPathComponent("download", isDirectory: true)
            .appendingPathComponent("openai_whisper-medium", isDirectory: true)
        let mediumURLs = [
            menuBaseURL.appendingPathComponent("openai_whisper-medium", isDirectory: true),
            menuBaseURL.appendingPathComponent("Medium Multilingual", isDirectory: true),
            menuBaseURL.appendingPathComponent("medium_multilingual", isDirectory: true),
            menuBaseURL.appendingPathComponent("openai-whisper-medium-partial", isDirectory: true),
            menuBaseURL
                .appendingPathComponent("openai", isDirectory: true)
                .appendingPathComponent("whisper-medium", isDirectory: true),
            menuBaseURL
                .appendingPathComponent("argmaxinc", isDirectory: true)
                .appendingPathComponent("whisperkit-coreml", isDirectory: true)
                .appendingPathComponent("openai_whisper-medium", isDirectory: true),
            menuBaseURL
                .appendingPathComponent("models", isDirectory: true)
                .appendingPathComponent("argmaxinc", isDirectory: true)
                .appendingPathComponent("whisperkit-coreml", isDirectory: true)
                .appendingPathComponent("openai_whisper-medium", isDirectory: true),
            nestedMediumCacheURL,
            menuBaseURL
                .appendingPathComponent("models--argmaxinc--whisperkit-coreml", isDirectory: true)
                .appendingPathComponent("snapshots", isDirectory: true)
                .appendingPathComponent("openai_whisper-medium", isDirectory: true),
            menuBaseURL.appendingPathComponent("medium.download")
        ]

        try? fileManager.removeItem(at: menuBaseURL)
        try fileManager.createDirectory(at: smallURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: largeURL, withIntermediateDirectories: true)
        for mediumURL in mediumURLs {
            if mediumURL.pathExtension == "download" {
                try fileManager.createDirectory(at: mediumURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                fileManager.createFile(atPath: mediumURL.path, contents: Data("medium".utf8))
            } else {
                try fileManager.createDirectory(at: mediumURL, withIntermediateDirectories: true)
            }
        }
        defer { try? fileManager.removeItem(at: menuBaseURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            phase: .failed,
            progressFraction: 0,
            detailText: "Medium Multilingual ready"
        )

        model.deleteSelectedWhisperRecognitionModel()
        try await Task.sleep(nanoseconds: 50_000_000)

        for mediumURL in mediumURLs {
            #expect(!fileManager.fileExists(atPath: mediumURL.path))
        }
        #expect(fileManager.fileExists(atPath: smallURL.path))
        #expect(fileManager.fileExists(atPath: largeURL.path))
        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.mediumMultilingual))
        #expect(model.whisperRecognitionMenuState.phase == .idle)
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual deleted")
        #expect(fieldsByEvent["whisper_menu_model_delete_started"]?.last?["runtime_download_supported"] == .bool(false))
        if case let .int(deletedArtifactCount) = fieldsByEvent["whisper_menu_model_delete_completed"]?.last?["deleted_artifact_count"] {
            #expect(deletedArtifactCount >= mediumURLs.count)
        } else {
            #expect(Bool(false))
        }
        #expect(fieldsByEvent["whisper_menu_model_delete_completed"]?.last?["pruned_parent_directory_count"] != .int(0))
        #expect(!fileManager.fileExists(atPath: nestedMediumCacheURL.deletingLastPathComponent().path))
    }

    @Test func whisperMenuDownloadBlocksMediumUntilManifestProof() {
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        model.selectWhisperRecognitionModel(.mediumMultilingual)

        model.downloadSelectedWhisperRecognitionModel()

        #expect(model.whisperRecognitionMenuState.phase == .failed)
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual is not enabled yet · manifest/checksum proof required")
        #expect(model.whisperModelDownloadTask == nil)
        #expect(rejectedFields.last?["action"] == .string("download_model"))
        #expect(rejectedFields.last?["model_id"] == .string(WhisperRecognitionModelID.mediumMultilingual.rawValue))
        #expect(rejectedFields.last?["runtime_variant"] == .string("openai_whisper-medium"))
        #expect(rejectedFields.last?["model_gate_reason"] == .string("medium_manifest_missing"))
        #expect(rejectedFields.last?["manifest_gate_reason"] == .string("medium_manifest_missing"))
        #expect(rejectedFields.last?["manifest_gate_blocks_current_operation"] == .bool(true))
        #expect(rejectedFields.last?["runtime_download_supported"] == .bool(false))
        #expect(rejectedFields.last?["status"] == .string("rejected"))
    }

    @Test func mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate() throws {
        let fileManager = FileManager.default
        let mediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: mediumURL)
        try createCompleteWhisperMenuModelFixture(at: mediumURL, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: mediumURL) }

        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Medium Multilingual ready"
        )
        model.whisperMenuModelURLsByID[.mediumMultilingual] = mediumURL

        model.startWhisperRecognition()

        #expect(rejectedFields.last?["reason"] == .string("missing_video"))
        #expect(rejectedFields.last?["model_gate_reason"] == .string("installed_usable"))
        #expect(rejectedFields.last?["model_installed_usable"] == .bool(true))
        #expect(rejectedFields.last?["manifest_gate_reason"] == .string("local_model_installed_manifest_not_required"))
        #expect(rejectedFields.last?["manifest_gate_original_reason"] == .string("medium_manifest_missing"))
        #expect(rejectedFields.last?["manifest_gate_blocks_current_operation"] == .bool(false))
    }

    @Test func mediumPartialDirectoryReportsArtifactMissingInsteadOfUsable() throws {
        let fileManager = FileManager.default
        let mediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: mediumURL)
        try fileManager.createDirectory(at: mediumURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: mediumURL) }

        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Medium Multilingual ready"
        )
        model.whisperMenuModelURLsByID[.mediumMultilingual] = mediumURL

        model.startWhisperRecognition()

        #expect(rejectedFields.last?["reason"] == .string("model_gate"))
        #expect(rejectedFields.last?["model_gate_reason"] == .string("installed_artifact_missing"))
        #expect(rejectedFields.last?["model_installed_usable"] == .bool(false))
        #expect(rejectedFields.last?["manifest_gate_reason"] == .string("medium_manifest_missing"))
        #expect(rejectedFields.last?["manifest_gate_blocks_current_operation"] == .bool(true))
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual installed model is incomplete · delete it and install again")
    }

    private func makeNLERecognitionClip(
        id: String,
        order: Int,
        sourcePath: String,
        startFrame: Int,
        endFrame: Int,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        sourceMediaFrameCount: Int,
        fps: Double = 30
    ) -> AISSProjectMappedClip {
        let timelineFPS = 30.0
        let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: order,
            kind: .video,
            sourceURL: URL(fileURLWithPath: sourcePath),
            displayName: URL(fileURLWithPath: sourcePath).lastPathComponent,
            timelineStartFrame: startFrame,
            timelineEndFrame: endFrame,
            timelineStart: FrameClockSync.time(for: startFrame, fps: timelineFPS),
            timelineEnd: FrameClockSync.time(for: endFrame, fps: timelineFPS),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount,
            sourceMediaDuration: FrameClockSync.time(for: sourceMediaFrameCount, fps: fps),
            fps: fps,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }

    private func makeWhisperProgressiveSnapshotPacket(
        rows: [WhisperRecognitionDraftRow],
        sequence: Int = 1
    ) -> WhisperRecognitionProgressiveSnapshotPacket {
        let windowID = UUID()
        return WhisperRecognitionProgressiveSnapshotPacket(
            jobID: UUID(),
            windowID: windowID,
            windowRange: RecognitionTimeRange(start: 0, end: 30),
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: rows,
                dirtyRanges: [WhisperRecognitionDirtyRange(start: 0, end: 30)],
                generatedThrough: 30
            ),
            progress: WhisperRecognitionProgressState(
                stage: .recognizing,
                fraction: 0.5,
                isComplete: false
            ),
            sequence: sequence,
            isFinal: false
        )
    }
}
