import Foundation
import Combine
import AVFoundation
import Photos
import QuartzCore

struct PlaybackActiveSubtitleVisualTransaction {
    let currentFrame: Int
    let sourceName: String
    let previousSubtitleID: UUID?
    let activeSubtitleID: UUID?
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    let isBoundaryTransaction: Bool
}

enum PlaybackActiveSubtitleVisualTransactionBus {
    static let publisher = PassthroughSubject<PlaybackActiveSubtitleVisualTransaction, Never>()

    static func publish(_ transaction: PlaybackActiveSubtitleVisualTransaction) {
        publisher.send(transaction)
    }
}

/// Which edge of the selected NLE clip a `<<` / `>>` transport press targets
/// while the timeline is in clip edit mode.
nonisolated enum NLEClipTransportJumpEdge: String, Sendable {
    case start
    case end
}

// MARK: - Playback Extension
extension ContentViewModel {
    static let playbackPositionPublishMinimumInterval: TimeInterval = 1.0 / 15.0
    static let postSTTPlaybackPositionPublishMinimumInterval: TimeInterval = 1.0 / 8.0
    static let postSTTPlaybackPublishThrottleWindow: TimeInterval = 2.5
    static let playbackBoundaryPositionPublishSuppressionWindow: TimeInterval = 1.0 / 12.0
    static let playbackActiveSubtitleSyncDiagnosticSampleStride = 4
    static let pausedSeekStaleObserverSuppressionWindow: TimeInterval = 0.35

    func prepareForBackgroundEnergySaving() {
        flushAutosaveBackupIfNeeded()
        pausePlaybackForEnergySavingIfNeeded(reason: "background")
    }

    func pausePlaybackForEnergySavingIfNeeded(reason: String) {
        guard isPlaying else { return }
        playbackController.pause()
        setPlaybackActive(playbackController.isPlaying)
        logAutomation(
            "video_playback_paused_for_energy_saving",
            fields: [
                "reason": .string(reason),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS())
            ]
        )
    }

    static func isRunningTests() -> Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil ||
               env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" ||
               env["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil
    }

    static func shouldBypassAV1Prompt(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        environment["XCTestConfigurationFilePath"] != nil ||
        environment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil ||
        environment["AISS_SKIP_AV1_TRANSCODE_PROMPT"] == "1"
    }

    static func isKoreanLocaleForTest() -> Bool {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-AppleLanguages"), idx + 1 < args.count {
            return args[idx + 1].contains("ko")
        }
        for arg in args {
            if arg.hasPrefix("-AppleLanguages=") {
                return arg.contains("ko")
            }
        }
        let preferredLang = Locale.preferredLanguages.first ?? "en"
        return preferredLang.hasPrefix("ko")
    }

    #if DEBUG
    nonisolated static func shouldRunDebugAVOnlyCPUProbe(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        environment["TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE"] == "1"
    }
    #endif

    static func initialEditorInterfaceSettings(
        using store: EditorInterfaceSettingsStore
    ) -> EditorInterfaceSettings {
        if let forced = forcedEditorInterfaceSettingsFromEnvironment() {
            return forced
        }
        if isRunningTests() {
            let isKorean = isKoreanLocaleForTest()
            return EditorInterfaceSettings(voiceInputLocaleIdentifier: isKorean ? "ko-KR" : "en-US")
        }
        return store.loadOrCreate(defaultSettings: .deviceLanguageDefault())
    }

    static func initialEditorInterfaceUserSettings(
        defaultSettings: EditorInterfaceSettings,
        using store: EditorInterfaceUserSettingsStore,
        shouldLoadFromStore: Bool
    ) -> EditorInterfaceSettings {
        var settings = shouldLoadFromStore ? store.load(defaultSettings: defaultSettings) : defaultSettings.normalized
        if isRunningTests() {
            let isKorean = isKoreanLocaleForTest()
            settings.voiceInputLocaleIdentifier = isKorean ? "ko-KR" : "en-US"
        }
        return settings
    }

    static func initialSubtitleStyleSettings(
        defaultSettings: SubtitleStyleSettings,
        using store: SubtitleStyleUserSettingsStore,
        shouldLoadFromStore: Bool
    ) -> SubtitleStyleSettings {
        guard shouldLoadFromStore else {
            return defaultSettings.normalized
        }
        return store.load(defaultSettings: defaultSettings)
    }

    nonisolated static func defaultAdMobAdServing() -> any AdMobAdServing {
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil ||
           env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" ||
           env["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil {
            return PlaceholderAdMobAdapter()
        }
        return DefaultAdMobAdapter()
    }

    static func forcedEditorInterfaceSettingsFromEnvironment() -> EditorInterfaceSettings? {
        guard let json = ProcessInfo.processInfo.environment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"],
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(EditorInterfaceSettings.self, from: data) else {
            return nil
        }
        return decoded.normalized
    }

    func exitEditorSession() {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.exitSession.rawValue)
        mediaOpenPreparationTask?.cancel()
        mediaOpenPreparationTask = nil
        subtitleVideoExportTask?.cancel()
        subtitleVideoExportTask = nil
        lumaProjectPreparationTask?.cancel()
        lumaProjectPreparationTask = nil
        lumaProjectPreparationID = nil
        metadataLoadTask?.cancel()
        metadataLoadTask = nil
        cancelBackgroundCutBoundaryDetection(reason: "exit_editor_session")
        clearPreparedSubtitleVideoExport(removeFile: true)
        if let lumaPreparedDirectoryURL {
            try? FileManager.default.removeItem(at: lumaPreparedDirectoryURL)
        }
        if let lumaPreparedPrimaryURL,
           lumaPreparedDirectoryURL == nil || !lumaPreparedPrimaryURL.path.hasPrefix(lumaPreparedDirectoryURL!.path) {
            try? FileManager.default.removeItem(at: lumaPreparedPrimaryURL)
        }
        lumaPreparedPrimaryURL = nil
        lumaPreparedExportURLs = []
        lumaPreparedDirectoryURL = nil
        lumaTrackPrompt = nil
        isLumaExportPickerPresented = false
        cancelWaveformLoad(resetState: true)
        playbackController.clear()
        clearActiveImportSecurityScopes()
        clearActiveCompanionFolderSecurityScopes()
        importAccessBridgeURLByFileKey = [:]
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedSrtURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = nil
        loadedMediaRuntimeOverrides = nil
        clearNLETimeline()
        selectedSrtURL = nil
        player = nil
        subtitles = []
        projectReferenceTracks = []
        loadedAISSProjectURL = nil
        projectEditableFinalTrackURL = nil
        selectedSubtitleID = nil
        waveformPeaks = []
        waveformSpeechRanges = []
        waveformCache = .empty
        videoState = .empty
        lastPlaybackActiveSubtitleID = nil
        pendingPlaybackSelectionSyncID = nil
        playbackBoundaryTransactionIndex = 0
        metadataRequestID = UUID()
        waveformRequestID = UUID()
        isImportPickerPresented = false
        clearCompanionFolderImportState(resetImportPickerMode: true)
        isSRTExportPresented = false
        isSubtitleVideoExportPickerPresented = false
        srtExportFilename = SRTExport.defaultFilename(for: nil)
        srtExportAdGatePresentation = nil
        subtitleSpeakerSavePrompt = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        pendingSRTExportAdRequest = nil
        srtExportStatusBeforeRequest = nil
        timelineDragSession = nil
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        setPlaybackActive(false)
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        voiceScriptState = VoiceScriptAuthoringState()
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        statusMessage = AppUIStrings.editorExitedMessage
        logAutomation(
            "editor_session_exited",
            fields: [
                "status": .string("ok"),
                "source": .string(pendingExitRequestSource ?? "unspecified")
            ]
        )
        pendingExitRequestSource = nil
    }

    func closeCurrentSubtitlesForRegeneration(source: String = "subtitle_editor_close_button") {
        let subtitleCount = subtitles.count
        let hadSubtitleFile = selectedSrtURL != nil
        let hadProject = loadedAISSProjectURL != nil || projectEditableFinalTrackURL != nil
        let hadVideo = isVideoLoaded

        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        voiceInputSpeechSessionState = nil
        voiceScriptState = VoiceScriptAuthoringState()
        clearSelectedSrtURL()
        subtitles = []
        projectReferenceTracks = []
        loadedAISSProjectURL = nil
        projectEditableFinalTrackURL = nil
        selectedSubtitleID = nil
        lastPlaybackActiveSubtitleID = nil
        pendingPlaybackSelectionOverride = nil
        pendingPlaybackSelectionSyncID = nil
        playbackBoundaryTransactionIndex = 0
        timelineDragSession = nil
        whisperProgressiveProtectedRanges = [:]
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        statusMessage = AppUIStrings.subtitlesClosedMessage
        logAutomation(
            "subtitles_closed_for_regeneration",
            fields: [
                "source": .string(source),
                "subtitle_count": .int(subtitleCount),
                "had_subtitle_file": .bool(hadSubtitleFile),
                "had_project": .bool(hadProject),
                "had_video": .bool(hadVideo),
                "status": .string("blank_subtitle_state")
            ]
        )
    }

    func closeCurrentVideo(source: String = "video_player_close_button") {
        let hadFileVideo = selectedVideoURL != nil
        let hadPhotoVideo = selectedPhotoLibraryVideoIdentifier != nil
        let hadPlayer = player != nil
        let selectedSrtURLBeforeClose = selectedSrtURL
        let selectedSubtitleIDBeforeClose = selectedSubtitleID
        let hadRuntimeOverrides = loadedMediaRuntimeOverrides != nil
        let subtitleCount = subtitles.count
        let waveformPeakCount = waveformPeaks.count
        let speechRangeCount = waveformSpeechRanges.count

        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        mediaOpenPreparationTask?.cancel()
        mediaOpenPreparationTask = nil
        metadataLoadTask?.cancel()
        metadataLoadTask = nil
        cancelBackgroundCutBoundaryDetection(reason: "close_current_video")
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        cancelWaveformLoad(resetState: true)
        playbackController.clear()
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = nil
        loadedMediaRuntimeOverrides = nil
        clearNLETimeline()
        player = nil
        waveformPeaks = []
        waveformSpeechRanges = []
        waveformCache = .empty
        timelineCutBoundaryCandidates = .empty
        timelineMarkers = .empty
        videoState = .empty
        metadataRequestID = UUID()
        waveformRequestID = UUID()
        activeTimelineScrubPreviewFrame = nil
        pendingPlaybackSelectionOverride = nil
        lastPlaybackActiveSubtitleID = nil
        pendingPlaybackSelectionSyncID = nil
        playbackBoundaryTransactionIndex = 0
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        setPlaybackActive(false)
        statusMessage = AppUIStrings.videoClosedMessage
        let selectedVideoCleared = selectedVideoURL == nil && selectedPhotoLibraryVideoIdentifier == nil
        let photoVideoCleared = selectedPhotoLibraryVideoIdentifier == nil
        let playerCleared = player == nil
        let runtimeOverridesCleared = loadedMediaRuntimeOverrides == nil
        let videoStateEmpty = videoState == .empty
        let waveformCleared = waveformPeaks.isEmpty
            && waveformSpeechRanges.isEmpty
            && waveformCache.isEmpty
            && waveformLoadState == .idle
        let subtitlesPreserved = subtitles.count == subtitleCount
        let selectedSrtPreserved = selectedSrtURL == selectedSrtURLBeforeClose
        let selectedSubtitlePreserved = selectedSubtitleID == selectedSubtitleIDBeforeClose
        logAutomation(
            "video_closed",
            fields: [
                "source": .string(source),
                "had_file_video": .bool(hadFileVideo),
                "had_photo_video": .bool(hadPhotoVideo),
                "had_player": .bool(hadPlayer),
                "had_runtime_overrides": .bool(hadRuntimeOverrides),
                "is_video_loaded_after": .bool(isVideoLoaded),
                "selected_video_cleared": .bool(selectedVideoCleared),
                "photo_video_cleared": .bool(photoVideoCleared),
                "player_cleared": .bool(playerCleared),
                "runtime_overrides_cleared": .bool(runtimeOverridesCleared),
                "video_state_empty": .bool(videoStateEmpty),
                "waveform_cleared": .bool(waveformCleared),
                "waveform_cache_empty": .bool(waveformCache.isEmpty),
                "waveform_load_state_after": .string(waveformLoadState.accessibilityValue),
                "subtitle_count_before": .int(subtitleCount),
                "subtitle_count_after": .int(subtitles.count),
                "subtitles_preserved": .bool(subtitlesPreserved),
                "selected_srt_preserved": .bool(selectedSrtPreserved),
                "selected_subtitle_preserved": .bool(selectedSubtitlePreserved),
                "waveform_peak_count_before": .int(waveformPeakCount),
                "waveform_peak_count_after": .int(waveformPeaks.count),
                "speech_range_count_before": .int(speechRangeCount),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "status": .string("video_and_waveform_cleared")
            ]
        )
    }

    func requestForcedSeekToFirstSubtitleIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_SEEK_TO_FIRST_SUBTITLE"] == "1",
              !didForceSeekToFirstSubtitle else {
            return
        }

        guard let firstSubtitle = correctedSubtitlesForCurrentFPS().first(where: { !$0.isGap }) else {
            guard attempt < 20 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.requestForcedSeekToFirstSubtitleIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceSeekToFirstSubtitle = true
        let frame = FrameClockSync.frame(for: firstSubtitle.start, fps: videoState.normalizedFPS, mode: .floor)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.selectedSubtitleID = firstSubtitle.id
            self.seek(toFrame: frame, exact: true, clearsSelection: false)
            self.logAutomation(
                "first_subtitle_seek_forced",
                fields: [
                    "status": .string("ok"),
                    "target_frame": .int(frame)
                ]
            )
        }
    }

    func tearDownPlaybackObservers() {
        playbackController.tearDownObservers()
        playbackController.syncPlaybackActive(false)
        setPlaybackActive(false)
    }

    func stepFrame(_ direction: Int) {
        seek(toFrame: videoState.currentFrame + direction, exact: true)
        logAutomation("video_frame_step", fields: ["direction": .int(direction)])
    }

    func jumpToFrame(_ frame: Int) {
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        seek(toFrame: targetFrame, exact: true)
        statusMessage = AppUIStrings.videoFrameJumpedMessage(targetFrame)
        logAutomation("video_frame_jump", fields: ["target_frame": .int(targetFrame)])
    }

    func previewFrameJump(to frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard targetFrame != videoState.currentFrame else { return }
        seek(toFrame: targetFrame, clearsSelection: false)
        logAutomation("video_frame_jump_previewed", fields: ["target_frame": .int(targetFrame)])
    }

    func rollbackPreviewedFrameJump(to frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let restoreFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard restoreFrame != videoState.currentFrame else { return }
        seek(toFrame: restoreFrame, exact: true, clearsSelection: false)
        logAutomation("video_frame_jump_cancelled", fields: ["restored_frame": .int(restoreFrame)])
    }

    func jumpToPreviousBoundary() {
        let fps = videoState.normalizedFPS
        let clipBoundaryFrames = nleTimelineClips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .flatMap { [$0.timelineStartFrame, $0.timelineEndFrame] }
        let targetFrame = PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: .backward,
            currentFrame: videoState.currentFrame,
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            fps: fps,
            totalFrames: editableTimelineTotalFrames
        )
        seek(toFrame: targetFrame, exact: true, clearsSelection: false)
        syncEditorSelectionAfterBoundaryJump()
        logAutomation(
            "video_jump_previous_boundary",
            fields: [
                "target_frame": .int(targetFrame),
                "selection_independent": .bool(true),
                "boundary_kind": .string("subtitle_or_clip")
            ]
        )
    }

    func jumpToNextBoundary() {
        let fps = videoState.normalizedFPS
        let clipBoundaryFrames = nleTimelineClips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .flatMap { [$0.timelineStartFrame, $0.timelineEndFrame] }
        let targetFrame = PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: .forward,
            currentFrame: videoState.currentFrame,
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            fps: fps,
            totalFrames: editableTimelineTotalFrames
        )
        seek(toFrame: targetFrame, exact: true, clearsSelection: false)
        syncEditorSelectionAfterBoundaryJump()
        logAutomation(
            "video_jump_next_boundary",
            fields: [
                "target_frame": .int(targetFrame),
                "selection_independent": .bool(true),
                "boundary_kind": .string("subtitle_or_clip")
            ]
        )
    }

    /// Explicit selected-clip navigation retained for internal/device workflow
    /// probes. The visible main `<<` / `>>` controls no longer call this path;
    /// they use the selection-independent unified boundary policy above.
    func jumpToSelectedNLEClipEdge(_ edge: NLEClipTransportJumpEdge) {
        guard let selectedNLEClipID,
              let clip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) else { return }
        let clipStart = max(0, clip.timelineStartFrame)
        var targetClipID = clip.id
        let targetFrame: Int
        switch edge {
        case .end:
            let nextID = NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: clip.id,
                direction: .next,
                in: nleTimelineClips
            )
            if let nextID, nextID != clip.id, focusNLEClip(nextID) {
                targetClipID = nextID
                targetFrame = videoState.currentFrame
            } else {
                // Last clip: land on its final frame (half-open [start, end)).
                targetFrame = max(clipStart, clip.timelineEndFrame - 1)
                seek(toFrame: targetFrame, exact: true, clearsSelection: false)
            }
        case .start:
            let previousID = NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: clip.id,
                direction: .previous,
                in: nleTimelineClips
            )
            if videoState.currentFrame <= clipStart,
               let previousID, previousID != clip.id, focusNLEClip(previousID) {
                targetClipID = previousID
                targetFrame = videoState.currentFrame
            } else {
                targetFrame = clipStart
                seek(toFrame: targetFrame, exact: true, clearsSelection: false)
            }
        }
        syncEditorSelectionAfterBoundaryJump()
        logAutomation(
            "video_jump_selected_clip_edge",
            fields: [
                "edge": .string(edge.rawValue),
                "target_frame": .int(targetFrame),
                "target_clip_id": .string(targetClipID)
            ]
        )
    }

    /// Clip frames are half-open `[start, end)`, so the last frame inside
    /// the selected clip is `end - 1`.
    var selectedNLEClipTransportJumpFrameRange: ClosedRange<Int>? {
        guard let selectedNLEClipID,
              let clip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) else {
            return nil
        }
        let start = max(0, clip.timelineStartFrame)
        let end = max(start, clip.timelineEndFrame - 1)
        return start...end
    }

    /// Pull the editor selection onto the active subtitle after a `<<` / `>>`
    /// transport boundary jump so the selected-row highlight and the
    /// active-subtitle highlight never render on two adjacent segments at once
    /// (boundary double highlight). The jump lands the playhead exactly on a
    /// boundary and, under the half-open `[start, end)` rule, the active
    /// subtitle there is the segment on the RIGHT — that is the one we select.
    /// This runs immediately (not deferred) because a transport jump is a
    /// discrete user intent, and clears any pending playback selection
    /// override/deferral so a stale selection cannot linger on the left.
    func syncEditorSelectionAfterBoundaryJump() {
        let selectionID = PlaybackSubtitleSync.boundaryJumpSelectionID(
            in: displayedSubtitleFrameIndex,
            currentFrame: videoState.currentFrame
        )
        pendingPlaybackSelectionOverride = nil
        pendingPlaybackSelectionSyncID = nil
        guard selectedSubtitleID != selectionID else { return }
        selectedSubtitleID = selectionID
        playbackSelectedSubtitlePublishCount += 1
    }

    func syncPlaybackState(currentTime: TimeInterval) {
        recordPlaybackFrameIntervalSample()
        if isPlayheadSnapped {
            isPlayheadSnapped = false
        }
        if isPlaying && isPostSTTPlaybackTimeUpdateDeferralActive {
            let deferredState = TimelinePlayerSync.synchronizedState(
                from: silentVideoState,
                currentTime: currentTime,
                preservingScrubPreviewFrame: activeTimelineScrubPreviewFrame
            )
            let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: deferredState.currentFrame)
            silentVideoState = deferredState
            publishPlaybackPositionIfNeeded(deferredState, activeSubtitleChanged: activeSubtitleChanged)
            playbackLastSyncWasBoundaryTransaction = false
            return
        }
        if let pinnedFrame = pendingMediaAttachPlayheadRestoreFrame {
            if isPlaying || activeTimelineScrubPreviewFrame != nil || timelineDragSession != nil {
                pendingMediaAttachPlayheadRestoreFrame = nil
            } else if abs(FrameClockSync.frame(for: currentTime, fps: videoState.normalizedFPS) - pinnedFrame) <= 1 {
                pendingMediaAttachPlayheadRestoreFrame = nil
            } else {
                return
            }
        }
        if shouldSuppressPausedSeekTimeObserverUpdate(currentTime: currentTime) {
            return
        }
        if let previewFrame = activeTimelineScrubPreviewFrame {
            let previewState = TimelinePlayerSync.synchronizedTimelineState(
                from: silentVideoState,
                targetFrame: previewFrame
            )
            let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: previewState.currentFrame)
            samplePlaybackPerformanceIfNeeded(
                for: previewState,
                activeSubtitleChanged: activeSubtitleChanged
            )
            silentVideoState = previewState
            if isPlaying {
                let localizesBoundaryVisualTransaction = shouldLocalizePlaybackBoundaryVisualTransaction(
                    activeSubtitleChanged: activeSubtitleChanged
                )
                let isBoundaryTransaction = playbackLastSyncWasBoundaryTransaction
                publishPlaybackPositionIfNeeded(previewState, activeSubtitleChanged: activeSubtitleChanged)
                if activeSubtitleChanged {
                    publishPlaybackVideoStateIfNeeded(
                        previewState,
                        activeSubtitleChanged: activeSubtitleChanged,
                        isBoundaryTransaction: isBoundaryTransaction,
                        localizesBoundaryVisualTransaction: localizesBoundaryVisualTransaction
                    )
                }
            } else {
                videoState = previewState
            }
            return
        }

        if let adjustedLoopTime = applySelectedSubtitleLoopIfNeeded(currentTime: currentTime) {
            let loopState = TimelinePlayerSync.synchronizedState(
                from: silentVideoState,
                currentTime: adjustedLoopTime
            )
            let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: loopState.currentFrame)
            samplePlaybackPerformanceIfNeeded(
                for: loopState,
                activeSubtitleChanged: activeSubtitleChanged
            )
            silentVideoState = loopState
            if isPlaying {
                let localizesBoundaryVisualTransaction = shouldLocalizePlaybackBoundaryVisualTransaction(
                    activeSubtitleChanged: activeSubtitleChanged
                )
                let isBoundaryTransaction = playbackLastSyncWasBoundaryTransaction
                publishPlaybackPositionIfNeeded(loopState, activeSubtitleChanged: activeSubtitleChanged)
                if activeSubtitleChanged {
                    publishPlaybackVideoStateIfNeeded(
                        loopState,
                        activeSubtitleChanged: activeSubtitleChanged,
                        isBoundaryTransaction: isBoundaryTransaction,
                        localizesBoundaryVisualTransaction: localizesBoundaryVisualTransaction
                    )
                }
            } else {
                videoState = loopState
            }
            return
        }

        let nextState = TimelinePlayerSync.synchronizedState(
            from: silentVideoState,
            currentTime: currentTime,
            preservingScrubPreviewFrame: activeTimelineScrubPreviewFrame
        )
        #if DEBUG
        if Self.shouldRunDebugAVOnlyCPUProbe() {
            playbackDebugAVOnlyCPUProbeTickCount += 1
            samplePlaybackPerformanceIfNeeded(
                for: nextState,
                activeSubtitleChanged: false
            )
            silentVideoState = nextState
            return
        }
        #endif
        let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: nextState.currentFrame)
        samplePlaybackPerformanceIfNeeded(
            for: nextState,
            activeSubtitleChanged: activeSubtitleChanged
        )
        silentVideoState = nextState
        if isPlaying {
            let localizesBoundaryVisualTransaction = shouldLocalizePlaybackBoundaryVisualTransaction(
                activeSubtitleChanged: activeSubtitleChanged
            )
            let isBoundaryTransaction = playbackLastSyncWasBoundaryTransaction
            publishPlaybackPositionIfNeeded(nextState, activeSubtitleChanged: activeSubtitleChanged)
            if activeSubtitleChanged {
                publishPlaybackVideoStateIfNeeded(
                    nextState,
                    activeSubtitleChanged: activeSubtitleChanged,
                    isBoundaryTransaction: isBoundaryTransaction,
                    localizesBoundaryVisualTransaction: localizesBoundaryVisualTransaction
                )
            }
        } else {
            videoState = nextState
        }
    }

    func publishPlaybackVideoState(
        _ state: VideoPresentationState,
        activeSubtitleChanged: Bool
    ) {
        if isPlaying && !activeSubtitleChanged {
            playbackSwiftUIPublishEventCount += 1
        }
        videoState = state
    }

    func publishPlaybackVideoStateIfNeeded(
        _ state: VideoPresentationState,
        activeSubtitleChanged: Bool,
        isBoundaryTransaction: Bool,
        localizesBoundaryVisualTransaction: Bool
    ) {
        if localizesBoundaryVisualTransaction {
            playbackBoundaryVideoStatePublishElidedCount += 1
            return
        }
        if activeSubtitleChanged && isBoundaryTransaction {
            playbackBoundaryVideoStatePublishCount += 1
        }
        publishPlaybackVideoState(state, activeSubtitleChanged: activeSubtitleChanged)
    }

    func shouldLocalizePlaybackBoundaryVisualTransaction(activeSubtitleChanged: Bool) -> Bool {
        guard activeSubtitleChanged,
              playbackLastSyncWasBoundaryTransaction,
              isPlaying,
              activeTimelineScrubPreviewFrame == nil,
              timelineDragSession == nil,
              !isSelectedSubtitleLoopPlaybackActive else {
            return false
        }
        return true
    }

    func publishPlaybackPositionIfNeeded(
        _ state: VideoPresentationState,
        activeSubtitleChanged: Bool = false
    ) {
        let frame = max(0, state.currentFrame)
        guard lastPlaybackPositionPublishFrame != frame else {
            playbackPositionPublishSkipCount += 1
            playbackLastSyncWasBoundaryTransaction = false
            return
        }
        let isBoundaryTransaction = playbackLastSyncWasBoundaryTransaction
        if isBoundaryTransaction {
            playbackBoundaryPositionPublishAttemptCount += 1
        }
        if shouldSuppressBoundaryPlaybackPositionPublish(
            activeSubtitleChanged: activeSubtitleChanged,
            isBoundaryTransaction: isBoundaryTransaction
        ) {
            publishLivePlaybackPosition(state)
            playbackPositionPublishCoalescedCount += 1
            playbackBoundaryPositionPublishCoalescedCount += 1
            playbackBoundaryPositionPublishSuppressedCount += 1
            if state.currentTime.isFinite {
                lastPlaybackBoundaryPositionSuppressionTime = state.currentTime
            }
            playbackLastSyncWasBoundaryTransaction = false
            return
        }
        if shouldCoalescePlaybackPositionPublish(
            state,
            activeSubtitleChanged: activeSubtitleChanged,
            isBoundaryTransaction: isBoundaryTransaction
        ) {
            publishLivePlaybackPosition(state)
            playbackPositionPublishCoalescedCount += 1
            if isBoundaryTransaction {
                playbackBoundaryPositionPublishCoalescedCount += 1
                playbackBoundaryPositionPublishSuppressedCount += 1
                if state.currentTime.isFinite {
                    lastPlaybackBoundaryPositionSuppressionTime = state.currentTime
                }
            }
            playbackLastSyncWasBoundaryTransaction = false
            return
        }
        if shouldSuppressPlaybackPositionPublishAfterBoundary(state) {
            publishLivePlaybackPosition(state)
            playbackPositionPublishCoalescedCount += 1
            playbackBoundaryPositionPublishSuppressedCount += 1
            playbackBoundaryPositionPublishWindowHitCount += 1
            playbackLastSyncWasBoundaryTransaction = false
            return
        }
        lastPlaybackPositionPublishFrame = frame
        lastPlaybackPositionPublishTime = state.currentTime
        playbackLastSyncWasBoundaryTransaction = false
        playbackPositionPublishCount += 1
        if isBoundaryTransaction {
            playbackBoundaryPositionPublishSentCount += 1
        }
        publishLivePlaybackPosition(state)
    }

    func shouldSuppressBoundaryPlaybackPositionPublish(
        activeSubtitleChanged: Bool,
        isBoundaryTransaction: Bool
    ) -> Bool {
        guard activeSubtitleChanged,
              isBoundaryTransaction,
              isPlaying,
              activeTimelineScrubPreviewFrame == nil,
              timelineDragSession == nil,
              !isSelectedSubtitleLoopPlaybackActive else {
            return false
        }
        return true
    }

    func publishLivePlaybackPosition(
        _ state: VideoPresentationState,
        force: Bool = false,
        reason: String = "playback_live_position"
    ) {
        let frame = max(0, state.currentFrame)
        let didSyncClip = syncSelectedNLEClipWithPlaybackFrame(frame, reason: reason)
        guard force || didSyncClip || lastLivePlaybackPositionPublishFrame != frame else {
            return
        }
        lastLivePlaybackPositionPublishFrame = frame
        playTimePublisher.send((
            currentTime: state.currentTime,
            currentFrame: frame
        ))
    }

    @discardableResult
    func syncSelectedNLEClipWithPlaybackFrame(_ frame: Int, reason: String) -> Bool {
        guard isPlaying || playbackController.isPlaying,
              nleTimelineClips.count > 1,
              let syncedClipID = syncedNLEClipID(at: frame),
              syncedClipID != selectedNLEClipID else {
            return false
        }
        let previousClipID = selectedNLEClipID
        selectedNLEClipID = syncedClipID
        logAutomation(
            "nle_playback_synced_clip_selected",
            fields: [
                "reason": .string(reason),
                "playhead_frame": .int(frame),
                "previous_clip_id": .string(previousClipID ?? ""),
                "selected_clip_id": .string(syncedClipID),
                "status": .string("selected")
            ]
        )
        return true
    }

    func syncedNLEClipID(at frame: Int) -> String? {
        guard nleTimelineClips.count > 1 else { return nil }
        if let index = nleSyncedClipIndex,
           index.matches(clips: nleTimelineClips) {
            return index.syncedClipID(at: frame)
        }
        let index = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: nleTimelineClips)
        nleSyncedClipIndex = index
        return index.syncedClipID(at: frame)
    }

    func shouldCoalescePlaybackPositionPublish(
        _ state: VideoPresentationState,
        activeSubtitleChanged: Bool,
        isBoundaryTransaction: Bool
    ) -> Bool {
        guard isPlaying,
              activeTimelineScrubPreviewFrame == nil,
              timelineDragSession == nil,
              !isSelectedSubtitleLoopPlaybackActive else {
            return false
        }
        guard let lastPlaybackPositionPublishTime,
              state.currentTime.isFinite else {
            return false
        }
        return abs(state.currentTime - lastPlaybackPositionPublishTime) <
            playbackPositionPublishMinimumIntervalForCurrentState()
    }

    func playbackPositionPublishMinimumIntervalForCurrentState(
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> TimeInterval {
        if let throttleUntil = postSTTPlaybackPublishThrottleUntilUptime,
           now < throttleUntil {
            return Self.postSTTPlaybackPositionPublishMinimumInterval
        }
        return Self.playbackPositionPublishMinimumInterval
    }

    var isPostSTTPlaybackPublishThrottleActive: Bool {
        guard let throttleUntil = postSTTPlaybackPublishThrottleUntilUptime else { return false }
        return ProcessInfo.processInfo.systemUptime < throttleUntil
    }

    var isPostSTTPlaybackTimeUpdateDeferralActive: Bool {
        guard let deferredUntil = postSTTPlaybackTimeUpdateDeferredUntilUptime else { return false }
        return ProcessInfo.processInfo.systemUptime < deferredUntil
    }

    func shouldSuppressPlaybackPositionPublishAfterBoundary(
        _ state: VideoPresentationState
    ) -> Bool {
        guard isPlaying,
              activeTimelineScrubPreviewFrame == nil,
              timelineDragSession == nil,
              !isSelectedSubtitleLoopPlaybackActive,
              state.currentTime.isFinite,
              let lastPlaybackBoundaryPositionSuppressionTime else {
            return false
        }
        let elapsed = state.currentTime - lastPlaybackBoundaryPositionSuppressionTime
        guard elapsed >= 0 else { return false }
        if elapsed <= Self.playbackBoundaryPositionPublishSuppressionWindow {
            return true
        }
        self.lastPlaybackBoundaryPositionSuppressionTime = nil
        return false
    }

    func resetPlaybackPositionPublisher() {
        lastPlaybackPositionPublishFrame = nil
        lastLivePlaybackPositionPublishFrame = nil
        lastPlaybackPositionPublishTime = nil
        playbackLastSyncWasBoundaryTransaction = false
        lastPlaybackBoundaryPositionSuppressionTime = nil
    }

    func shouldSuppressPausedSeekTimeObserverUpdate(currentTime: TimeInterval) -> Bool {
        guard !isPlaying,
              activeTimelineScrubPreviewFrame == nil,
              timelineDragSession == nil,
              let lastExplicitSeekUptime,
              let lastExplicitSeekFrame else {
            return false
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - lastExplicitSeekUptime
        guard elapsed >= 0 else {
            self.lastExplicitSeekUptime = nil
            self.lastExplicitSeekFrame = nil
            return false
        }
        guard elapsed <= Self.pausedSeekStaleObserverSuppressionWindow else {
            self.lastExplicitSeekUptime = nil
            self.lastExplicitSeekFrame = nil
            return false
        }
        let observerFrame = FrameClockSync.frame(for: currentTime, fps: videoState.normalizedFPS)
        guard abs(observerFrame - lastExplicitSeekFrame) > 1 else {
            self.lastExplicitSeekUptime = nil
            self.lastExplicitSeekFrame = nil
            return false
        }
        logAutomation(
            "paused_seek_stale_time_update_suppressed",
            fields: [
                "observer_frame": .int(observerFrame),
                "explicit_seek_frame": .int(lastExplicitSeekFrame),
                "current_frame": .int(videoState.currentFrame),
                "elapsed_ms": .int(Int((elapsed * 1_000).rounded())),
                "status": .string("suppressed")
            ]
        )
        return true
    }

    func resetPlaybackVisualActiveSubtitleState() {
        hasPlaybackVisualActiveSubtitleState = false
        if playbackVisualActiveSubtitleID != nil {
            playbackVisualActiveSubtitleID = nil
        }
    }

    @discardableResult
    func publishPlaybackVisualActiveSubtitleIfNeeded(
        _ nextID: UUID?,
        previousID: UUID?,
        projection: FrameClockSegmentProjection?,
        currentFrame: Int,
        isBoundaryTransaction: Bool,
        localizesBoundaryVisualTransaction: Bool
    ) -> Bool {
        let shouldNotifyPlaybackPresentation = !hasPlaybackVisualActiveSubtitleState
            || playbackVisualActiveSubtitleID != nextID
        hasPlaybackVisualActiveSubtitleState = true
        if localizesBoundaryVisualTransaction {
            if shouldNotifyPlaybackPresentation {
                objectWillChange.send()
            }
            playbackVisualActiveSubtitleID = nextID
            let activeSegment = playbackLocalizedActiveSubtitleSegment(
                nextID: nextID,
                projection: projection
            )
            PlaybackActiveSubtitleVisualTransactionBus.publish(
                PlaybackActiveSubtitleVisualTransaction(
                    currentFrame: currentFrame,
                    sourceName: silentVideoState.sourceName,
                    previousSubtitleID: previousID,
                    activeSubtitleID: nextID,
                    activeSubtitleText: playbackLocalizedActiveSubtitleText(activeSegment),
                    activeSubtitleSegment: activeSegment,
                    isBoundaryTransaction: isBoundaryTransaction
                )
            )
            playbackVisualActiveSubtitlePublishCount += 1
            playbackVisualActiveSubtitleRootPublishSuppressedCount += 1
            playbackVisualActiveSubtitleBusPublishCount += 1
            return true
        }
        guard playbackVisualActiveSubtitleID != nextID else { return false }
        playbackVisualActiveSubtitleID = nextID
        playbackVisualActiveSubtitlePublishCount += 1
        return true
    }

    func playbackLocalizedActiveSubtitleSegment(
        nextID: UUID?,
        projection: FrameClockSegmentProjection?
    ) -> SubtitleSegment? {
        guard let nextID else { return nil }
        if projection?.id == nextID {
            return projection?.segment
        }
        return timelineSubtitleFrameIndex.segment(id: nextID)
    }

    func playbackLocalizedActiveSubtitleText(_ activeSegment: SubtitleSegment?) -> String {
        guard let activeSegment,
              !activeSegment.isGap else {
            return ""
        }
        return SubtitleLineDisplayPolicy.activeSubtitleText(for: activeSegment)
    }

    @discardableResult
    func syncPlaybackActiveSubtitleIfNeeded(currentFrame: Int) -> Bool {
        let previousProjection = lastPlaybackActiveSubtitleProjection
        if let projection = previousProjection,
           timelineDragSession == nil,
           pendingPlaybackSelectionOverride == nil,
           projection.contains(frame: currentFrame),
           playbackSelectionSyncReferenceID == projection.id,
           lastPlaybackActiveSubtitleID == projection.id {
            playbackActiveSubtitleProjectionReuseCount += 1
            playbackLastSyncWasBoundaryTransaction = false
            return false
        }

        let timelineState = playbackTimelineStateForActiveSubtitleSync()
        let selectionIndex = timelineState.timelineSubtitleFrameIndex
        let playbackBoundarySnapshot = timelineState.playbackBoundarySnapshot
        let lookup = playbackActiveSubtitleProjection(
            currentFrame: currentFrame,
            boundarySnapshot: playbackBoundarySnapshot,
            fallbackIndex: selectionIndex
        )
        let projection = lookup.projection
        let projectionLookupElapsedMS = lookup.lookupElapsedMS
        let nextID = projection?.id
        let previousID = lastPlaybackActiveSubtitleID
        guard nextID != lastPlaybackActiveSubtitleID else {
            lastPlaybackActiveSubtitleProjection = projection
            playbackLastSyncWasBoundaryTransaction = false
            _ = syncPlaybackSelectionForActiveSubtitleIfNeeded(
                nextID: nextID,
                projection: projection,
                currentFrame: currentFrame
            )
            return false
        }
        let selectedSubtitleIDBeforeSelectionSync = selectedSubtitleID
        let selectionSyncPolicy = syncPlaybackSelectionForActiveSubtitleIfNeeded(
            nextID: nextID,
            projection: projection,
            currentFrame: currentFrame
        )
        lastPlaybackActiveSubtitleID = nextID
        lastPlaybackActiveSubtitleProjection = projection
        let isBoundaryTransaction = previousID != nil && previousID != nextID
        playbackLastSyncWasBoundaryTransaction = isBoundaryTransaction
        let localizesBoundaryVisualTransaction = shouldLocalizePlaybackBoundaryVisualTransaction(
            activeSubtitleChanged: true
        )
        let visualActiveSubtitlePublished = isPlaying
            ? publishPlaybackVisualActiveSubtitleIfNeeded(
                nextID,
                previousID: previousID,
                projection: projection,
                currentFrame: currentFrame,
                isBoundaryTransaction: isBoundaryTransaction,
                localizesBoundaryVisualTransaction: localizesBoundaryVisualTransaction
            )
            : false
        let localizedBoundarySegmentCount = Set([previousID, nextID].compactMap { $0 }).count
        if isBoundaryTransaction {
            playbackBoundaryTransactionIndex += 1
            playbackActiveSubtitleBoundaryCrossingCount += 1
            logEditModeHighlightHandoffIfNeeded(
                previousSelectedID: selectedSubtitleIDBeforeSelectionSync,
                nextActiveID: nextID,
                projection: projection,
                currentFrame: currentFrame,
                selectionSyncPolicy: selectionSyncPolicy
            )
        }
        let boundaryTransactionOrdinal = isBoundaryTransaction
            ? playbackBoundaryTransactionIndex
            : playbackBoundaryTransactionIndex
        let boundaryTransactionID = "\(boundaryTransactionOrdinal):\(previousID?.uuidString ?? "none"):\(nextID?.uuidString ?? "none")"
        let boundaryTransactionKind = c108BoundaryTransitionKind(
            previous: previousProjection,
            next: projection
        )
        if localizesBoundaryVisualTransaction {
            playbackLocalizedBoundaryVisualTransactionCount += 1
            playbackLocalizedBoundarySegmentCountMax = max(
                playbackLocalizedBoundarySegmentCountMax,
                localizedBoundarySegmentCount
            )
        }
        guard shouldLogPlaybackActiveSubtitleSync(
            isBoundaryTransaction: isBoundaryTransaction,
            selectionSyncPolicy: selectionSyncPolicy
        ) else {
            return true
        }
        playbackActiveSubtitleSyncDiagnosticTotalCount += 1
        let syncDiagnosticOrdinal = playbackActiveSubtitleSyncDiagnosticTotalCount
        let shouldLogActiveSubtitleSyncDiagnostic = shouldLogPlaybackActiveSubtitleSyncDiagnostic(
            ordinal: syncDiagnosticOrdinal,
            isBoundaryTransaction: isBoundaryTransaction
        )
        if shouldLogActiveSubtitleSyncDiagnostic {
            playbackActiveSubtitleSyncDiagnosticFullPayloadCount += 1
        } else {
            playbackActiveSubtitleSyncDiagnosticCompactPayloadCount += 1
        }
        logPlaybackActiveSubtitleSyncDiagnostic(
            currentFrame: currentFrame,
            nextID: nextID,
            previousID: previousID,
            projection: projection,
            previousProjection: previousProjection,
            selectionSyncPolicy: selectionSyncPolicy,
            localizesBoundaryVisualTransaction: localizesBoundaryVisualTransaction,
            visualActiveSubtitlePublished: visualActiveSubtitlePublished,
            localizedBoundarySegmentCount: localizedBoundarySegmentCount,
            isBoundaryTransaction: isBoundaryTransaction,
            includesFullDiagnosticPayload: shouldLogActiveSubtitleSyncDiagnostic,
            boundaryTransactionID: boundaryTransactionID,
            boundaryTransactionKind: boundaryTransactionKind,
            projectionLookupElapsedMS: projectionLookupElapsedMS
        )
        return true
    }

    func playbackTimelineStateForActiveSubtitleSync() -> TimelineCache {
        guard isPlaying else {
            return timelineDerivedState()
        }
        guard timelineDragSession == nil,
              pendingPlaybackSelectionOverride == nil else {
            playbackTimelineCacheSnapshot = nil
            return timelineDerivedState()
        }
        if let snapshot = playbackTimelineCacheSnapshot {
            return snapshot
        }
        let snapshot = timelineDerivedState()
        playbackTimelineCacheSnapshot = snapshot
        return snapshot
    }

    func playbackActiveSubtitleProjection(
        currentFrame: Int,
        boundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot,
        fallbackIndex: FrameClockSegmentIndex
    ) -> (projection: FrameClockSegmentProjection?, lookupElapsedMS: Double) {
        let lookupStart = CACurrentMediaTime()
        let shouldUseBoundarySnapshot = isPlaying
            && timelineDragSession == nil
            && pendingPlaybackSelectionOverride == nil
            && !boundarySnapshot.isEmpty
        let projection: FrameClockSegmentProjection?
        playbackBoundarySnapshotBoundaryCount = max(
            playbackBoundarySnapshotBoundaryCount,
            boundarySnapshot.boundaryCount
        )
        if shouldUseBoundarySnapshot {
            projection = PlaybackSubtitleSync.activeSubtitleProjection(
                in: boundarySnapshot,
                currentFrame: currentFrame
            )
            playbackBoundarySnapshotHitCount += 1
        } else {
            projection = PlaybackSubtitleSync.activeSubtitleProjection(
                in: fallbackIndex,
                currentFrame: currentFrame
            )
            if isPlaying {
                playbackBoundarySnapshotMissCount += 1
            }
        }
        let lookupElapsedMS = max(0, (CACurrentMediaTime() - lookupStart) * 1_000)
        playbackBoundarySnapshotLookupMSMax = max(
            playbackBoundarySnapshotLookupMSMax,
            lookupElapsedMS
        )
        return (projection, lookupElapsedMS)
    }

    func shouldLogPlaybackActiveSubtitleSyncDiagnostic(
        ordinal: Int,
        isBoundaryTransaction: Bool
    ) -> Bool {
        guard isPlaying, isBoundaryTransaction else { return true }
        let stride = max(1, Self.playbackActiveSubtitleSyncDiagnosticSampleStride)
        return ordinal == 1 || ordinal.isMultiple(of: stride)
    }

    func logPlaybackActiveSubtitleSyncDiagnostic(
        currentFrame: Int,
        nextID: UUID?,
        previousID: UUID?,
        projection: FrameClockSegmentProjection?,
        previousProjection: FrameClockSegmentProjection?,
        selectionSyncPolicy: String,
        localizesBoundaryVisualTransaction: Bool,
        visualActiveSubtitlePublished: Bool,
        localizedBoundarySegmentCount: Int,
        isBoundaryTransaction: Bool,
        includesFullDiagnosticPayload: Bool,
        boundaryTransactionID: String,
        boundaryTransactionKind: String,
        projectionLookupElapsedMS: Double
    ) {
        var fields: [String: AutomationLogValue] = [
            "current_frame": .int(currentFrame),
            "is_playing": .bool(isPlaying),
            "effective_enable_magnet_snapping": .bool(editorInterfaceSettings.enableMagnetSnapping),
            "c127_active_subtitle_sync_diagnostic_payload": .string(
                includesFullDiagnosticPayload ? "full" : "compact"
            ),
            "c107b_selection_sync_policy": .string(selectionSyncPolicy),
            "c107b_selected_subtitle_publish_deferred": .bool(selectionSyncPolicy == "deferred_playback"),
            "is_c110_localized_boundary_visual_transaction_active": .bool(localizesBoundaryVisualTransaction),
            "c110_visual_active_subtitle_published": .bool(visualActiveSubtitlePublished),
            "c110_localized_boundary_segment_count": .int(localizesBoundaryVisualTransaction ? localizedBoundarySegmentCount : 0),
            "c110_boundary_video_state_publish_elided": .bool(localizesBoundaryVisualTransaction),
            "c110_video_state_whole_surface_invalidation_count": .int(localizesBoundaryVisualTransaction ? 0 : (isBoundaryTransaction ? 1 : 0)),
            "is_c111_playback_visual_active_subtitle_publish_suppressed": .bool(localizesBoundaryVisualTransaction),
            "c111_root_active_subtitle_publish_count": .int(0),
            "c111_root_active_subtitle_publish_suppressed_count": .int(localizesBoundaryVisualTransaction ? 1 : 0),
            "c111_visual_transaction_bus_publish_count": .int(localizesBoundaryVisualTransaction && visualActiveSubtitlePublished ? 1 : 0),
            "c111_snap_state": .string(editorInterfaceSettings.enableMagnetSnapping ? "on" : "off"),
            "c111_snap_tick_budget_ms": .double(projectionLookupElapsedMS),
            "c111_boundary_near_visual_transaction_count": .int(localizesBoundaryVisualTransaction ? 1 : 0),
            "is_c117_boundary_position_publish_reducer_active": .bool(isPlaying),
            "c117_boundary_position_publish_attempt_count": .int(isBoundaryTransaction ? 1 : 0),
            "c117_boundary_position_publish_suppression_window_ms": .double(
                Self.playbackBoundaryPositionPublishSuppressionWindow * 1_000
            ),
            "c117_boundary_position_publish_owner_candidate": .string(
                isBoundaryTransaction ? "boundary_publish_fanout" : "none"
            ),
            "status": .string(nextID == nil ? "none" : "ok")
        ]
        if localizesBoundaryVisualTransaction {
            fields["c110_boundary_visual_transaction_id"] = .string(boundaryTransactionID)
            fields["c110_boundary_visual_transaction_kind"] = .string(boundaryTransactionKind)
            fields["c110_boundary_visual_transaction_cell_update_count"] = .int(localizedBoundarySegmentCount)
            fields["c110_active_highlight_localized_update_count"] = .int(localizedBoundarySegmentCount)
            fields["c110_active_highlight_previous_subtitle_id"] = .string(previousID?.uuidString ?? "")
            fields["c110_active_highlight_next_subtitle_id"] = .string(nextID?.uuidString ?? "")
        }
        if let previousID {
            fields["previous_segment_id"] = .string(previousID.uuidString)
        }
        if let nextID {
            fields["next_segment_id"] = .string(nextID.uuidString)
        }
        if includesFullDiagnosticPayload {
            fields["effective_magnet_snapping_strength_step"] = .int(
                editorInterfaceSettings.magnetSnappingStrengthStep
            )
        }
        if includesFullDiagnosticPayload,
           let nextID,
           let projection {
            fields["segment_id"] = .string(nextID.uuidString)
            fields["index"] = .int(projection.segment.index)
            fields["start_frame"] = .int(projection.lowerBound)
            fields["end_frame"] = .int(projection.upperBound)
        }
        if isBoundaryTransaction {
            fields["c108_boundary_crossing_index"] = .int(playbackBoundaryTransactionIndex)
            fields["c108_boundary_transaction_id"] = .string(boundaryTransactionID)
            fields["c108_boundary_frame"] = .int(projection?.lowerBound ?? currentFrame)
            if let lowerBound = projection?.lowerBound {
                fields["c108_boundary_delta_frames"] = .int(currentFrame - lowerBound)
            }
            if let previousProjection {
                fields["c108_previous_index"] = .int(previousProjection.segment.index)
                fields["c108_previous_start_frame"] = .int(previousProjection.lowerBound)
                fields["c108_previous_end_frame"] = .int(previousProjection.upperBound)
                fields["c108_previous_is_gap"] = .bool(previousProjection.segment.isGap)
            }
            if let projection {
                fields["c108_next_index"] = .int(projection.segment.index)
                fields["c108_next_start_frame"] = .int(projection.lowerBound)
                fields["c108_next_end_frame"] = .int(projection.upperBound)
                fields["c108_next_is_gap"] = .bool(projection.segment.isGap)
            }
            fields["c108_transition_kind"] = .string(boundaryTransactionKind)
        }
        logAutomation("playback_active_subtitle_synced", fields: fields)
    }

    func c108BoundaryTransitionKind(
        previous: FrameClockSegmentProjection?,
        next: FrameClockSegmentProjection?
    ) -> String {
        switch (previous?.segment.isGap, next?.segment.isGap) {
        case (.some(true), .some(true)):
            return "gap_to_gap"
        case (.some(true), .some(false)):
            return "gap_to_subtitle"
        case (.some(false), .some(true)):
            return "subtitle_to_gap"
        case (.some(false), .some(false)):
            return "subtitle_to_subtitle"
        case (.some(_), .none):
            return "segment_to_none"
        case (.none, .some(true)):
            return "none_to_gap"
        case (.none, .some(false)):
            return "none_to_subtitle"
        case (.none, .none):
            return "none_to_none"
        }
    }

    var playbackSelectionSyncReferenceID: UUID? {
        pendingPlaybackSelectionSyncID ?? selectedSubtitleID
    }

    var shouldDeferPlaybackSelectionSync: Bool {
        isPlaying
            && pendingPlaybackSelectionOverride == nil
            && !isSelectedSubtitleLoopPlaybackActive
            && !playbackEditingSessionSelectionFollowActive
    }

    func shouldLogPlaybackActiveSubtitleSync(
        isBoundaryTransaction: Bool,
        selectionSyncPolicy: String
    ) -> Bool {
        if isBoundaryTransaction { return true }
        if !isPlaying { return true }
        return selectionSyncPolicy != "unchanged"
    }

    @discardableResult
    func syncPlaybackSelectionForActiveSubtitleIfNeeded(
        nextID: UUID?,
        projection: FrameClockSegmentProjection?,
        currentFrame: Int
    ) -> String {
        let playbackSelectionID = selectionIDForPlaybackSync(nextID: nextID, currentFrame: currentFrame)
        let selectionID = projection?.segment.isGap == true ? nil : playbackSelectionID
        guard shouldDeferPlaybackSelectionSync else {
            return applyPlaybackSelectionSyncIfNeeded(selectionID)
        }

        return deferPlaybackSelectionSyncIfNeeded(selectionID)
    }

    /// Edit-mode playback highlight-handoff diagnostics (owner directive):
    /// one automation row per playback boundary crossing while an edit-session
    /// playback is active, so device sessions can prove whether the
    /// strip/editor highlight handed off (`moved`/`cleared`) or wrongly held
    /// on the edit-cursor segment (`held`). Boundary transitions only — never
    /// per-tick.
    func logEditModeHighlightHandoffIfNeeded(
        previousSelectedID: UUID?,
        nextActiveID: UUID?,
        projection: FrameClockSegmentProjection?,
        currentFrame: Int,
        selectionSyncPolicy: String
    ) {
        guard playbackEditingSessionSelectionFollowActive, isPlaying else { return }
        let selectedAfterHandoff = selectedSubtitleID
        let handoffAction: String
        if selectedAfterHandoff == previousSelectedID {
            handoffAction = "held"
        } else if selectedAfterHandoff == nil {
            handoffAction = "cleared"
        } else {
            handoffAction = "moved"
        }
        let fps = max(videoState.normalizedFPS, 1)
        let boundaryFrame = projection?.lowerBound ?? currentFrame
        let elapsedMS = Double(max(0, currentFrame - boundaryFrame)) / fps * 1_000
        logAutomation(
            "edit_mode_highlight_handoff",
            fields: [
                "previous_selected_id_present": .bool(previousSelectedID != nil),
                "previous_selected_id": .string(previousSelectedID?.uuidString ?? ""),
                "next_active_id_present": .bool(nextActiveID != nil),
                "next_active_id": .string(nextActiveID?.uuidString ?? ""),
                "selected_after_handoff_id": .string(selectedAfterHandoff?.uuidString ?? ""),
                "handoff_action": .string(handoffAction),
                // The model cannot observe UIKit keyboard frames. While the
                // edit-session playback flag is armed, the keyboard is retained
                // by contract: this playback route is only taken from a live
                // editing session and the view's playback selection handler
                // keeps keyboard retention active without moving the typing
                // target.
                "keyboard_visible": .bool(true),
                "keyboard_visible_source": .string("editing_session_retention_contract"),
                "elapsed_ms": .double((elapsedMS * 100).rounded() / 100),
                "boundary_frame": .int(boundaryFrame),
                "current_frame": .int(currentFrame),
                "selection_sync_policy": .string(selectionSyncPolicy),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func deferPlaybackSelectionSyncIfNeeded(_ selectionID: UUID?) -> String {
        guard selectedSubtitleID != selectionID else {
            pendingPlaybackSelectionSyncID = nil
            return "unchanged"
        }
        guard pendingPlaybackSelectionSyncID != selectionID else {
            return "deferred_playback"
        }
        pendingPlaybackSelectionSyncID = selectionID
        playbackDeferredSelectedSubtitleChangeCount += 1
        return "deferred_playback"
    }

    @discardableResult
    func applyPlaybackSelectionSyncIfNeeded(_ selectionID: UUID?) -> String {
        guard selectedSubtitleID != selectionID else {
            pendingPlaybackSelectionSyncID = nil
            return "unchanged"
        }
        guard shouldDeferPlaybackSelectionSync else {
            selectedSubtitleID = selectionID
            pendingPlaybackSelectionSyncID = nil
            playbackSelectedSubtitlePublishCount += 1
            return "immediate"
        }
        return deferPlaybackSelectionSyncIfNeeded(selectionID)
    }

    func flushDeferredPlaybackSelectionSyncIfNeeded(reason: String) {
        guard pendingPlaybackSelectionSyncID != nil else { return }
        let projection = PlaybackSubtitleSync.activeSubtitleProjection(
            in: timelineSubtitleFrameIndex,
            currentFrame: silentVideoState.currentFrame
        )
        let selectionID = selectionIDForPlaybackSync(
            nextID: projection?.id,
            currentFrame: silentVideoState.currentFrame
        )
        pendingPlaybackSelectionSyncID = nil
        if selectedSubtitleID != selectionID {
            selectedSubtitleID = selectionID
            playbackSelectedSubtitlePublishCount += 1
        }
        logAutomation(
            "playback_deferred_selected_subtitle_sync_flushed",
            fields: [
                "reason": .string(reason),
                "current_frame": .int(silentVideoState.currentFrame),
                "selected_subtitle_id": .string(selectionID?.uuidString ?? ""),
                "status": .string("ok")
            ]
        )
    }

    func armPlaybackSelectionOverride(
        for segmentID: UUID,
        expectedFrameRange: ClosedRange<Int>
    ) {
        pendingPlaybackSelectionOverride = PendingPlaybackSelectionOverride(
            segmentID: segmentID,
            expectedFrameRange: expectedFrameRange,
            expiresUptime: ProcessInfo.processInfo.systemUptime + 0.9
        )
    }

    private func selectionIDForPlaybackSync(
        nextID: UUID?,
        currentFrame: Int
    ) -> UUID? {
        guard let override = pendingPlaybackSelectionOverride else {
            return nextID
        }

        let now = ProcessInfo.processInfo.systemUptime
        let overrideExpired = now > override.expiresUptime
        let playbackReachedOverride = nextID == override.segmentID && override.contains(frame: currentFrame)
        let viewModelStateAlreadyReachedOverride = override.contains(frame: videoState.currentFrame)

        if selectedSubtitleID != override.segmentID || overrideExpired {
            pendingPlaybackSelectionOverride = nil
            return nextID
        }

        if playbackReachedOverride && viewModelStateAlreadyReachedOverride {
            pendingPlaybackSelectionOverride = nil
            return nextID
        }

        return override.segmentID
    }

    func seek(to time: TimeInterval, exact: Bool = false) {
        let targetFrame = FrameClockSync.frame(for: time, fps: videoState.fps)
        seek(toFrame: targetFrame, exact: exact)
    }

    func seek(
        toFrame frame: Int,
        exact: Bool = false,
        clearsSelection: Bool = true,
        usesScrubCoalescing: Bool = false
    ) {
        // Any explicit seek supersedes a pending media-attach playhead pin
        // (the attach path re-sets the pin after its own restore seek).
        pendingMediaAttachPlayheadRestoreFrame = nil
        if clearsSelection {
            selectedSubtitleID = nil
            pendingPlaybackSelectionOverride = nil
            pendingPlaybackSelectionSyncID = nil
        }
        isPlayheadSnapped = false
        let targetState = TimelinePlayerSync.synchronizedTimelineState(
            from: videoState,
            targetFrame: frame
        )
        let cmTime = FrameClockSync.cmTime(for: targetState.currentFrame, fps: targetState.fps)
        let tolerance = PlaybackSeekPolicy.tolerance(exact: exact, fps: videoState.fps)
        lastExplicitSeekUptime = ProcessInfo.processInfo.systemUptime
        lastExplicitSeekFrame = targetState.currentFrame
        silentVideoState = targetState
        if usesScrubCoalescing {
            // Mid-scrub: completion-coalesced tolerance seek keeps the video
            // preview tracking the finger at device decode speed.
            playbackController.scrubSeek(to: cmTime, tolerance: tolerance)
        } else {
            playbackController.seek(to: cmTime, tolerance: tolerance, cancelsPendingSeeks: true)
        }
        resetPlaybackPositionPublisher()
        setPlaybackActive(playbackController.isPlaying)
        _ = syncPlaybackActiveSubtitleIfNeeded(currentFrame: targetState.currentFrame)
        videoState = targetState
    }

    func syncTimelineNavigationSelection(targetFrame: Int, allowEdgeFallback: Bool = true) {
        let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: timelineSubtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS,
            allowEdgeFallback: allowEdgeFallback
        )
        guard selectedSubtitleID != focusedSubtitleID || isSelectedSubtitleLoopPlaybackActive else {
            return
        }
        selectedSubtitleID = focusedSubtitleID
    }

    func previewTimelinePosition(toFrame frame: Int) {
        let targetState = TimelinePlayerSync.synchronizedTimelineState(
            from: videoState,
            targetFrame: frame
        )
        _ = syncPlaybackActiveSubtitleIfNeeded(currentFrame: targetState.currentFrame)
        guard targetState != videoState else { return }
        videoState = targetState
    }

    func setPlaybackActive(_ playing: Bool) {
        playbackController.syncPlaybackActive(playing)
        guard isPlaying != playing else { return }
        if playing {
            PerformanceInteractionIntervalRecorder.shared.begin(.playback)
        } else {
            PerformanceInteractionIntervalRecorder.shared.end(.playback)
        }
        // Playback is interaction-critical: the adaptive governor narrows the
        // background-analysis core budget while frames must hit every vsync.
        AdaptiveResourceGovernor.shared.noteInteractionCritical(playing)
        let now = ProcessInfo.processInfo.systemUptime
        let context = playbackPerformanceContext(for: videoState)
        let resource = playbackResourceSampleForCurrentState()
        let event = playing
            ? playbackPerformanceMonitor.start(now: now, context: context, resource: resource)
            : playbackPerformanceMonitor.stop(now: now, context: context, resource: resource)
        resetPlaybackPositionPublisher()
        if playing {
            resetPlaybackDeferralDiagnostics()
        }
        isPlaying = playing
        if playing {
            publishLivePlaybackPosition(videoState, force: true, reason: "playback_started")
            replayLatestWhisperProgressiveSnapshotForPlaybackStartIfNeeded()
        }
        updatePlaybackVisualPresentationAfterPlaybackStateChange(playing: playing)
        if !playing {
            flushPendingWhisperProgressiveSnapshotAfterPlayback(reason: "playback_stopped")
            resetPlaybackVisualActiveSubtitleState()
            videoState = silentVideoState
            flushDeferredPlaybackSelectionSyncIfNeeded(reason: "playback_stopped")
            playbackEditingSessionSelectionFollowActive = false
            let flushedTimelineCache = flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "playback_stopped")
            flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "playback_stopped")
            if !flushedTimelineCache {
                playbackTimelineCacheSnapshot = nil
            }
        }
        logPlaybackPerformanceEvent(event)
    }

    func updatePlaybackVisualPresentationAfterPlaybackStateChange(playing: Bool) {
        playbackVisualActivationTask?.cancel()
        playbackVisualActivationTask = nil
        guard playing else {
            if playbackVisualIsPlaying {
                playbackVisualIsPlaying = false
            }
            return
        }

        guard isPostSTTPlaybackPublishThrottleActive else {
            if !playbackVisualIsPlaying {
                playbackVisualIsPlaying = true
            }
            return
        }

        let delay = TimelineRenderPerformanceTuning.postSTTPlaybackVisualActivationDelay
        guard delay > 0 else {
            if !playbackVisualIsPlaying {
                playbackVisualIsPlaying = true
            }
            logAutomation(
                "post_stt_playback_visual_activation_deferred",
                fields: [
                    "status": .string("activated_immediately"),
                    "delay_ms": .double(0),
                    "post_stt_playback_publish_throttle_active": .bool(true)
                ]
            )
            return
        }

        if playbackVisualIsPlaying {
            playbackVisualIsPlaying = false
        }
        logAutomation(
            "post_stt_playback_visual_activation_deferred",
            fields: [
                "status": .string("scheduled"),
                "delay_ms": .double(delay * 1_000),
                "post_stt_playback_publish_throttle_active": .bool(true)
            ]
        )
        playbackVisualActivationTask = Task { @MainActor [weak self] in
            let nanoseconds = UInt64(max(0, delay) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled,
                  let self,
                  self.isPlaying,
                  self.playbackController.isPlaying else {
                return
            }
            if !self.playbackVisualIsPlaying {
                self.playbackVisualIsPlaying = true
            }
            self.logAutomation(
                "post_stt_playback_visual_activation_deferred",
                fields: [
                    "status": .string("activated"),
                    "delay_ms": .double(delay * 1_000)
                ]
            )
        }
    }

    func refreshPlaybackAfterExternalPresentation(reason: String) {
        guard player != nil || playbackController.player != nil else { return }
        let scrubPreviewWasActive = activeTimelineScrubPreviewFrame != nil
        activeTimelineScrubPreviewFrame = nil
        let recoveredPlaying = playbackController.refreshPlaybackObservationAfterExternalPresentation()
        setPlaybackActive(recoveredPlaying)
        logAutomation(
            "playback_external_presentation_recovered",
            fields: [
                "reason": .string(reason),
                "is_playing": .bool(isPlaying),
                "controller_is_playing": .bool(playbackController.isPlaying),
                "cleared_stale_scrub_preview": .bool(scrubPreviewWasActive),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS())
            ]
        )
    }

    var selectedSubtitleLoopTargetSegment: SubtitleSegment? {
        if let segmentID = selectedSubtitleID ?? voiceScriptState.selectedSegmentID,
           let segment = displayedSubtitles.first(where: { $0.id == segmentID }) {
            return segment
        }
        let currentTime = Double(videoState.currentFrame) / videoState.normalizedFPS
        return displayedSubtitles.first(where: { currentTime >= $0.start && currentTime <= $0.end })
    }

    @discardableResult
    func applySelectedSubtitleLoopIfNeeded(currentTime: TimeInterval) -> TimeInterval? {
        guard isSelectedSubtitleLoopPlaybackActive else { return nil }

        guard let segmentID = selectedSubtitleLoopSegmentID,
              let loopRange = selectedSubtitleLoopTimeRange,
              displayedSubtitles.contains(where: { $0.id == segmentID }) else {
            clearSelectedSubtitleLoopPlayback(pausePlayback: false, logReason: "segment_missing")
            return nil
        }

        guard isPlaying else { return nil }
        guard currentTime >= loopRange.upperBound - Self.selectedSubtitleLoopRestartEpsilon else {
            return nil
        }

        let loopStart = loopRange.lowerBound
        let cmTime = CMTime(seconds: loopStart, preferredTimescale: 600)
        let tolerance = PlaybackSeekPolicy.tolerance(exact: true, fps: videoState.fps)
        playbackController.seekForLoop(to: cmTime, tolerance: tolerance, cancelsPendingSeeks: true)
        logAutomation(
            "selected_subtitle_loop_restarted",
            fields: [
                "status": .string("ok"),
                "segment_id": .string(segmentID.uuidString),
                "loop_start_sec": .double(loopStart),
                "loop_end_sec": .double(loopRange.upperBound)
            ]
        )
        return loopStart
    }

    func clearSelectedSubtitleLoopPlayback(
        pausePlayback: Bool,
        logReason: String?
    ) {
        guard isSelectedSubtitleLoopPlaybackActive else { return }
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false

        if pausePlayback {
            playbackController.pause()
            setPlaybackActive(playbackController.isPlaying)
        }

        statusMessage = AppUIStrings.timelineTrackpadSegmentLoopStoppedMessage
        var fields: [String: AutomationLogValue] = [
            "status": .string("stopped")
        ]
        if let logReason {
            fields["reason"] = .string(logReason)
        }
        logAutomation("selected_subtitle_loop_toggled", fields: fields)
    }

    func samplePlaybackPerformanceIfNeeded(
        for state: VideoPresentationState,
        activeSubtitleChanged: Bool = false
    ) {
        guard PlaybackPerformanceSamplingPolicy.shouldSampleInterval(
            isPlaying: isPlaying,
            activeSubtitleChanged: activeSubtitleChanged
        ) else {
            return
        }
        let event = playbackPerformanceMonitor.sampleIfNeeded(
            now: ProcessInfo.processInfo.systemUptime,
            context: playbackPerformanceContext(for: state),
            resource: playbackResourceSampleForCurrentState()
        )
        logPlaybackPerformanceEvent(event)
    }

    func playbackResourceSampleForCurrentState() -> PlaybackResourceSample {
        if isPostSTTPlaybackPublishThrottleActive {
            return PlaybackResourceSampler.memoryOnlySample()
        }
        return playbackResourceSampler()
    }

    func logPlaybackPerformanceEvent(_ event: PlaybackPerformanceEvent?) {
        guard let event else { return }
        logAutomation("playback_performance_sample", fields: event.fields)
        logPlaybackSwiftUIPublishBudgetSample()
    }

    func recordPlaybackFrameIntervalSample(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard isPlaying || playbackController.isPlaying else {
            playbackLastFrameIntervalSampleUptime = nil
            return
        }
        defer {
            playbackLastFrameIntervalSampleUptime = now
        }
        guard let previousUptime = playbackLastFrameIntervalSampleUptime else { return }
        let elapsedMS = (now - previousUptime) * 1_000
        guard elapsedMS.isFinite, elapsedMS >= 0 else { return }
        playbackFrameIntervalSamplesMS.append(elapsedMS)
        let sampleLimit = 240
        if playbackFrameIntervalSamplesMS.count > sampleLimit {
            playbackFrameIntervalSamplesMS.removeFirst(playbackFrameIntervalSamplesMS.count - sampleLimit)
        }
    }

    func playbackFrameIntervalP95Milliseconds() -> Double {
        let samples = playbackFrameIntervalSamplesMS.filter { $0.isFinite && $0 >= 0 }
        guard !samples.isEmpty else { return 0 }
        let ordered = samples.sorted()
        let index = max(0, min(ordered.count - 1, Int(ceil(Double(ordered.count) * 0.95)) - 1))
        return (ordered[index] * 100).rounded() / 100
    }

    func playbackFrameIntervalMaxMilliseconds() -> Double {
        let samples = playbackFrameIntervalSamplesMS.filter { $0.isFinite && $0 >= 0 }
        guard let maxValue = samples.max() else { return 0 }
        return (maxValue * 100).rounded() / 100
    }

    func appendInteractionFrameBudgetFields(to fields: inout [String: AutomationLogValue]) {
        let frameIntervalSampleCount = playbackFrameIntervalSamplesMS.count
        let frameIntervalP95MS = playbackFrameIntervalP95Milliseconds()
        let frameIntervalMaxMS = playbackFrameIntervalMaxMilliseconds()
        let frameTimeSource = frameIntervalSampleCount > 0
            ? "playback_time_observer_callback_interval"
            : "not_sampled"
        let droppedFrameSource = hasLatestPlaybackDroppedVideoFrames
            ? "avplayer_access_log_latest"
            : "not_sampled"
        fields["interaction_kind"] = .string(isPlaying || playbackController.isPlaying ? "playback" : "idle")
        fields["frame_time_p95_ms"] = .double(frameIntervalP95MS)
        fields["frame_time_max_ms"] = .double(frameIntervalMaxMS)
        fields["frame_sample_count"] = .int(max(0, frameIntervalSampleCount))
        fields["frame_time_source"] = .string(frameTimeSource)
        let sourceFPS = silentVideoState.normalizedFPS
        fields["source_fps"] = .double((sourceFPS * 100).rounded() / 100)
        fields["observer_fps"] = .int(
            PlaybackRefreshClock.observerFPS(
                forSourceFPS: sourceFPS
            )
        )
        fields["display_fps"] = .int(PlaybackRefreshClock.supportedDisplayFPS())
        fields["dropped_video_frames"] = .int(max(0, latestPlaybackDroppedVideoFrames))
        fields["frame_drop_counter_source"] = .string(droppedFrameSource)
        fields["layout_count"] = .int(max(0, playbackSwiftUIPublishEventCount))
        fields["layout_count_source"] = .string("swiftui_publish_pass_proxy")
        fields["avplayer_item_rebuild_count"] = .int(max(0, playbackController.consumePlayerItemRebuildCount()))
        fields["avplayer_item_rebuild_count_source"] = .string("video_playback_ux_controller")
        playbackFrameIntervalSamplesMS.removeAll(keepingCapacity: true)
        playbackLastFrameIntervalSampleUptime = nil
        latestPlaybackDroppedVideoFrames = 0
        hasLatestPlaybackDroppedVideoFrames = false
    }

    func logPlaybackSwiftUIPublishBudgetSample() {
        let activeSubtitleProjectionReuseCount = max(0, playbackActiveSubtitleProjectionReuseCount)
        var fields: [String: AutomationLogValue] = [
            "current_frame": .int(silentVideoState.currentFrame),
            "swiftui_publish_event_count": .int(max(0, playbackSwiftUIPublishEventCount)),
            "active_subtitle_projection_reuse_count": .int(activeSubtitleProjectionReuseCount),
            "playback_position_publish_count": .int(max(0, playbackPositionPublishCount)),
            "playback_position_publish_skip_count": .int(max(0, playbackPositionPublishSkipCount)),
            "is_c109_playback_position_coalescing_active": .bool(true),
            "c109_playback_position_publish_interval_ms": .double(
                playbackPositionPublishMinimumIntervalForCurrentState() * 1_000
            ),
            "post_stt_playback_publish_throttle_active": .bool(isPostSTTPlaybackPublishThrottleActive),
            "post_stt_playback_time_update_deferral_active": .bool(isPostSTTPlaybackTimeUpdateDeferralActive),
            "post_stt_playback_publish_throttle_interval_ms": .double(
                Self.postSTTPlaybackPositionPublishMinimumInterval * 1_000
            ),
            "c109_playback_position_publish_coalesced_count": .int(max(0, playbackPositionPublishCoalescedCount)),
            "c109_boundary_position_publish_coalesced_count": .int(max(0, playbackBoundaryPositionPublishCoalescedCount)),
            "is_c117_boundary_position_publish_reducer_active": .bool(true),
            "c117_playback_position_publish_count": .int(max(0, playbackPositionPublishCount)),
            "c117_boundary_position_publish_attempt_count": .int(max(0, playbackBoundaryPositionPublishAttemptCount)),
            "c117_boundary_position_publish_suppressed_count": .int(max(0, playbackBoundaryPositionPublishSuppressedCount)),
            "c117_boundary_position_publish_window_hit_count": .int(max(0, playbackBoundaryPositionPublishWindowHitCount)),
            "c117_boundary_position_publish_sent_count": .int(max(0, playbackBoundaryPositionPublishSentCount)),
            "c117_boundary_position_publish_suppression_window_ms": .double(
                Self.playbackBoundaryPositionPublishSuppressionWindow * 1_000
            ),
            "c117_boundary_position_publish_owner_candidate": .string(
                playbackBoundaryPositionPublishAttemptCount > 0 || playbackBoundaryPositionPublishSuppressedCount > 0
                    ? "boundary_publish_fanout_reduced"
                    : "none"
            ),
            "is_c110_localized_boundary_visual_transaction_active": .bool(true),
            "is_c127_active_subtitle_sync_diagnostic_coalescing_active": .bool(true),
            "c127_active_subtitle_sync_diagnostic_sample_stride": .int(Self.playbackActiveSubtitleSyncDiagnosticSampleStride),
            "c127_active_subtitle_sync_diagnostic_total_count": .int(max(0, playbackActiveSubtitleSyncDiagnosticTotalCount)),
            "c127_active_subtitle_sync_diagnostic_full_payload_count": .int(max(0, playbackActiveSubtitleSyncDiagnosticFullPayloadCount)),
            "c127_active_subtitle_sync_diagnostic_compact_payload_count": .int(max(0, playbackActiveSubtitleSyncDiagnosticCompactPayloadCount)),
            "c127_active_subtitle_boundary_crossing_count": .int(max(0, playbackActiveSubtitleBoundaryCrossingCount)),
            "is_c128_playback_boundary_snapshot_active": .bool(
                playbackBoundarySnapshotHitCount > 0 || playbackBoundarySnapshotBoundaryCount > 0
            ),
            "c128_playback_boundary_snapshot_hit_count": .int(max(0, playbackBoundarySnapshotHitCount)),
            "c128_playback_boundary_snapshot_miss_count": .int(max(0, playbackBoundarySnapshotMissCount)),
            "c128_playback_boundary_snapshot_steady_reuse_count": .int(activeSubtitleProjectionReuseCount),
            "c128_playback_boundary_snapshot_boundary_count": .int(max(0, playbackBoundarySnapshotBoundaryCount)),
            "c128_playback_boundary_snapshot_lookup_ms_max": .double(max(0, playbackBoundarySnapshotLookupMSMax)),
            "is_c129_playback_deferral_active": .bool(true),
            "c129_playback_snap_candidate_refresh_deferred_count": .int(
                max(0, playbackDeferredPlayheadSnapCandidateRefreshCount)
            ),
            "c129_playback_cache_invalidation_deferred_count": .int(
                max(0, playbackDeferredTimelineCacheInvalidationCount)
            ),
            "c129_playback_boundary_analysis_deferred_count": .int(
                max(0, playbackDeferredTimelineCacheInvalidationCount)
            ),
            "c129_deferred_snapping_refresh_count": .int(
                max(0, playbackDeferredPlayheadSnapCandidateRefreshCount)
            ),
            "c129_deferred_boundary_analysis_count": .int(max(0, playbackDeferredTimelineCacheInvalidationCount)),
            "c129_deferred_cache_rebuild_count": .int(max(0, playbackDeferredTimelineCacheInvalidationCount)),
            "c129_has_pending_deferred_snap_candidate_refresh": .bool(playbackHasDeferredPlayheadSnapCandidateRefresh),
            "c129_has_pending_deferred_cache_rebuild": .bool(playbackHasDeferredTimelineCacheInvalidation),
            "c110_visual_active_subtitle_publish_count": .int(max(0, playbackVisualActiveSubtitlePublishCount)),
            "c110_localized_boundary_visual_transaction_count": .int(max(0, playbackLocalizedBoundaryVisualTransactionCount)),
            "c110_boundary_video_state_publish_count": .int(max(0, playbackBoundaryVideoStatePublishCount)),
            "c110_boundary_video_state_publish_elided_count": .int(max(0, playbackBoundaryVideoStatePublishElidedCount)),
            "c110_localized_boundary_segment_count_max": .int(max(0, playbackLocalizedBoundarySegmentCountMax)),
            "is_c111_root_active_subtitle_publish_suppression_active": .bool(true),
            "c111_budget_root_active_subtitle_publish_count": .int(max(0, playbackVisualActiveSubtitleRootPublishCount)),
            "c111_budget_root_active_subtitle_publish_suppressed_count": .int(max(0, playbackVisualActiveSubtitleRootPublishSuppressedCount)),
            "c111_budget_visual_transaction_bus_publish_count": .int(max(0, playbackVisualActiveSubtitleBusPublishCount)),
            "c107b_deferred_selected_subtitle_change_count": .int(max(0, playbackDeferredSelectedSubtitleChangeCount)),
            "c107b_selected_subtitle_publish_count": .int(max(0, playbackSelectedSubtitlePublishCount)),
            "c107b_has_pending_deferred_selected_subtitle": .bool(pendingPlaybackSelectionSyncID != nil),
            "is_playing": .bool(isPlaying),
            "status": .string("ok")
        ]
        #if DEBUG
        fields["debug_av_only_cpu_probe_tick_count"] = .int(max(0, playbackDebugAVOnlyCPUProbeTickCount))
        #endif
        appendInteractionFrameBudgetFields(to: &fields)
        logAutomation("swiftui_playback_publish_budget", fields: fields)
        playbackSwiftUIPublishEventCount = 0
        playbackActiveSubtitleProjectionReuseCount = 0
        resetPlaybackActiveSubtitleSyncDiagnostics()
        resetPlaybackBoundarySnapshotDiagnostics()
        playbackPositionPublishCount = 0
        playbackPositionPublishSkipCount = 0
        playbackPositionPublishCoalescedCount = 0
        playbackBoundaryPositionPublishCoalescedCount = 0
        playbackBoundaryPositionPublishAttemptCount = 0
        playbackBoundaryPositionPublishSuppressedCount = 0
        playbackBoundaryPositionPublishWindowHitCount = 0
        playbackBoundaryPositionPublishSentCount = 0
        playbackVisualActiveSubtitlePublishCount = 0
        playbackLocalizedBoundaryVisualTransactionCount = 0
        playbackVisualActiveSubtitleRootPublishCount = 0
        playbackVisualActiveSubtitleRootPublishSuppressedCount = 0
        playbackVisualActiveSubtitleBusPublishCount = 0
        playbackBoundaryVideoStatePublishCount = 0
        playbackBoundaryVideoStatePublishElidedCount = 0
        playbackLocalizedBoundarySegmentCountMax = 0
        playbackDeferredSelectedSubtitleChangeCount = 0
        playbackSelectedSubtitlePublishCount = 0
        #if DEBUG
        playbackDebugAVOnlyCPUProbeTickCount = 0
        #endif
    }

    func resetPlaybackActiveSubtitleSyncDiagnostics() {
        playbackActiveSubtitleSyncDiagnosticTotalCount = 0
        playbackActiveSubtitleSyncDiagnosticFullPayloadCount = 0
        playbackActiveSubtitleSyncDiagnosticCompactPayloadCount = 0
        playbackActiveSubtitleBoundaryCrossingCount = 0
    }

    func resetPlaybackBoundarySnapshotDiagnostics() {
        playbackBoundarySnapshotHitCount = 0
        playbackBoundarySnapshotMissCount = 0
        playbackBoundarySnapshotBoundaryCount = 0
        playbackBoundarySnapshotLookupMSMax = 0
    }

    func logPlaybackDiagnosticEvent(_ event: VideoPlaybackDiagnosticEvent) {
        var fields: [String: AutomationLogValue] = [
            "reason": .string(event.reason),
            "time_control_status": .string(event.timeControlStatus),
            "reason_for_waiting": .string(event.reasonForWaitingToPlay),
            "is_buffer_empty": .bool(event.isPlaybackBufferEmpty),
            "is_likely_to_keep_up": .bool(event.isPlaybackLikelyToKeepUp),
            "is_buffer_full": .bool(event.isPlaybackBufferFull),
            "observer_fps": .int(event.observerFPS),
            "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
            "status": .string("ok")
        ]
        if let sourceFPS = event.sourceFPS {
            fields["source_fps"] = .double(sourceFPS)
        }
        if let droppedVideoFrames = event.droppedVideoFrames {
            latestPlaybackDroppedVideoFrames = max(0, droppedVideoFrames)
            hasLatestPlaybackDroppedVideoFrames = true
            fields["dropped_video_frames"] = .int(droppedVideoFrames)
        }
        if let stallCount = event.stallCount {
            fields["stall_count"] = .int(stallCount)
        }
        if let observedBitrate = event.observedBitrate {
            fields["observed_bitrate"] = .double(observedBitrate)
        }
        logAutomation("video_playback_diagnostic", fields: fields)
    }

    func playbackPerformanceContext(for state: VideoPresentationState) -> PlaybackPerformanceContext {
        let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        return PlaybackPerformanceContext(
            currentFrame: state.currentFrame,
            totalFrames: state.totalFrames,
            fps: state.normalizedFPS,
            displayFPS: displayFPS,
            observerFPS: PlaybackRefreshClock.observerFPS(
                forSourceFPS: state.normalizedFPS,
                displayFPS: displayFPS
            )
        )
    }
}
