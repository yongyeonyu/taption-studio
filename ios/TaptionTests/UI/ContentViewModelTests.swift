import AVFoundation
import Combine
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

final class WhisperMenuTestFileManager: FileManager {
    let rootURL: URL

    init(rootURL: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent("WhisperMenuTests-\(UUID().uuidString)", isDirectory: true)) {
        self.rootURL = rootURL
        super.init()
    }

    override func urls(
        for directory: FileManager.SearchPathDirectory,
        in domainMask: FileManager.SearchPathDomainMask
    ) -> [URL] {
        switch directory {
        case .documentDirectory:
            return [rootURL.appendingPathComponent("Documents", isDirectory: true)]
        case .applicationSupportDirectory:
            return [rootURL.appendingPathComponent("Application Support", isDirectory: true)]
        case .cachesDirectory:
            return [rootURL.appendingPathComponent("Caches", isDirectory: true)]
        default:
            return super.urls(for: directory, in: domainMask)
        }
    }

    override var temporaryDirectory: URL {
        rootURL.appendingPathComponent("tmp", isDirectory: true)
    }
}

@Suite(.serialized)
@MainActor
struct ContentViewModelTests {
    init() {
#if targetEnvironment(simulator)
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
#else
        // A physical test host shares the owner's app data. Never clear its
        // preferences. Restore a supplied baseline through UserDefaults so
        // cfprefsd and the file readback agree after a recovery or test run.
        if let relativePath = ProcessInfo.processInfo.environment["AISS_PHYSICAL_TEST_PREFERENCES_BACKUP"],
           let bundleID = Bundle.main.bundleIdentifier {
            let backup = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent(relativePath)
            if let data = try? Data(contentsOf: backup),
               let domain = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                UserDefaults.standard.setPersistentDomain(domain, forName: bundleID)
                print("physical_test_preferences_baseline_restored keys=\(domain.count)")
            }
        }
#endif
    }

    @Test func projectShortcutTemporarilyOwnsItsChordWithoutErasingTheAppPreference() {
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: .factoryDefault.updatingSpecialButtonKeyBindings([])
        )
        let chord = SpecialButtonKeyChord(keyInput: "q", modifiers: [.command])
        let saved = KeyboardShortcutCatalog.Override(actionID: "play_pause", chord: chord)
        model.keyboardShortcutOverrides = [saved]
        let projectA = model.editorInterfaceSettings
        #expect(model.effectiveKeyboardShortcutOverrides == [saved])

        model.editorInterfaceSettings = projectA.updatingSpecialButtonKeyBinding(.playPause, chord: chord)
        #expect(model.keyboardShortcutOverrides == [saved])
        #expect(model.effectiveKeyboardShortcutOverrides.isEmpty)

        model.editorInterfaceSettings = projectA
        #expect(model.effectiveKeyboardShortcutOverrides == [saved])
    }

    @Test func waveformSnapshotPublishesOnlyToLeafStore() {
        let model = ContentViewModel(previewMode: false)
        let peaks: [Float] = [0, 0.5, 1, 0.5, 0]
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 5,
            fps: 60,
            sourceID: "leaf-store-proof"
        )
        let requestID = UUID()
        var modelPublishCount = 0
        var leafPublishCount = 0
        let modelToken = model.objectWillChange.sink { _ in
            modelPublishCount += 1
        }
        let leafToken = model.waveformPresentationStore.objectWillChange.sink { _ in
            leafPublishCount += 1
        }

        model.waveformPresentationStore.replace(
            peaks: peaks,
            cache: cache,
            loadState: .loaded(
                requestID: requestID,
                peakCount: peaks.count,
                cacheLevelCount: cache.levels.count
            )
        )

        #expect(model.waveformPeaks == peaks)
        #expect(model.waveformCache == cache)
        #expect(model.waveformLoadState == .loaded(
            requestID: requestID,
            peakCount: peaks.count,
            cacheLevelCount: cache.levels.count
        ))
        #expect(modelPublishCount == 0)
        #expect(leafPublishCount == 1)
        withExtendedLifetime((modelToken, leafToken)) {}
    }

    /// Admin mode was removed wholesale (owner 2026-07-29). The internal/dev
    /// surface is now keyed off the compile-time build channel alone, so there is
    /// no runtime state to install or restore — this is a plain pass-through kept
    /// so the internal-surface call sites still read intentionally.
    func withInternalAdminMode(_ body: () -> Void) {
        body()
    }

    func createCompleteWhisperMenuModelFixture(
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
    }

    // The paid-upfront app saves directly with no ad gate and no Save As chooser.
    @Test func requestSRTExportRoutesToSaveActionWithoutAdGate() {
        let model = ContentViewModel(previewMode: false)
        model.requestSRTExport()
        #expect(model.pendingSRTSaveAction == .save)
        #expect(model.isSRTExportPresented == true)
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
            #expect(model.playbackSyncDiagnostics.positionPublishCount == 1)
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
            #expect(model.playbackSyncDiagnostics.positionPublishCount == 1)
            #expect(model.playbackSyncDiagnostics.positionPublishCoalescedCount == 1)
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
        #expect(model.loadedAISSProjectURL == URL(fileURLWithPath: "/tmp/paired-video.aissproj"))
        #expect(model.projectEditableFinalTrackURL == URL(fileURLWithPath: "/tmp/final.srt"))
        #expect(model.selectedSubtitleID == nil)
        #expect(model.selectedVideoURL == videoURL)
        #expect(model.isVideoLoaded == true)
        #expect(model.videoState.sourceName == "paired-video.mp4")
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: model.isVideoLoaded,
            hasSavedProject: model.loadedAISSProjectURL != nil
        ) == .saveExistingProject)
        // A restorable close now says so; the plain message is the no-snapshot case.
        #expect(model.statusMessage == AppUIStrings.subtitlesClosedUndoHintMessage)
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

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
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
        #expect(model.statusMessage == AppUIStrings.videoClosedUndoHintMessage)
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

    func makeNLERecognitionClip(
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

    func makeWhisperProgressiveSnapshotPacket(
        rows: [WhisperRecognitionDraftRow],
        sequence: Int = 1,
        isFinal: Bool = false,
        dlTimingProfile: SubtitleDLTimingProfile? = nil,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unknown"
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
            isFinal: isFinal,
            dlTimingProfile: dlTimingProfile,
            vadSpeechRanges: vadSpeechRanges,
            vadAnalysisStatus: vadAnalysisStatus
        )
    }
}
