import FinalierDecorKit
import Foundation

nonisolated struct EditorExitSaveFailurePrompt: Equatable, Sendable {
    let source: String
    let failureDetail: String
}

nonisolated enum EditorExitSaveFailureAction: Equatable, Sendable {
    case retry
    case homeWithoutSave
    case cancel
}
import Combine
import AVFoundation
import Photos
import QuartzCore
import UIKit

extension Notification.Name {
    /// Posted for every explicit playback intent, including a redundant play
    /// request whose published `isPlaying` value is already true. Transport
    /// holds consume this synchronously so a state-observer delay cannot leave
    /// a frame-step repeat task alive.
    static let taptionPlaybackInteractionRequested = Notification.Name(
        "taption.playback_interaction_requested"
    )
}

struct PlaybackBoundaryNavigationCache {
    let subtitleRevision: Int
    let cutBoundaryRevision: Int
    let fps: Double
    let totalFrames: Int
    let index: PlaybackBoundaryNavigationPolicy.BoundaryIndex

    func matches(
        subtitleRevision: Int,
        cutBoundaryRevision: Int,
        fps: Double,
        totalFrames: Int
    ) -> Bool {
        self.subtitleRevision == subtitleRevision
            && self.cutBoundaryRevision == cutBoundaryRevision
            && self.fps == fps
            && self.totalFrames == totalFrames
    }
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
        let recoveryBackupTask = subtitleAutosaveBackupWriteTask
        // Owner 2026-07-25: leaving the foreground is now the automatic durable
        // save point (mid-editing debounce saves are off). The FCPXML project
        // save measured 55–183 ms on device, but the app can be suspended the
        // moment this returns, so the write runs under a background-task
        // assertion — otherwise a suspend mid-write is exactly the lost-project
        // case this change must not introduce.
        //
        // REVFIX1128 #19: the assertion begins here, before this handler
        // returns, has an expiration handler, and ends only once the save
        // chain is idle — a save already in flight and the re-run this request
        // coalesced into stay covered too.
        let assertion = BackgroundAutosaveAssertion.begin(
            name: "FINALiER Project Autosave"
        )
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = Task { [weak self] in
            defer { assertion.finish() }
            guard let self else { return }
            await recoveryBackupTask?.value
            await self.runInstantDurableAutosave(
                reason: SubtitleAutosaveTrigger.background.rawValue
            )
            await self.instantAutosaveIdleSignal.wait(
                whileInFlight: self.instantAutosaveCoalescing.isInFlight
            )
        }
        // Owner (build 670): a playhead move is not an edit, so the durable
        // autosave above is a no-op after pure navigation — but the Home
        // thumbnail must still show the edit point after a force-quit. Commit
        // the poster pair (metadata + JPEG only, never project content) here
        // as well, so a cold start renders the edit point without the media.
        scheduleHomePosterCapture(reason: "app_background")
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

    /// UITSEAM019: launch-environment key a UI test sets so the restored Caption
    /// Queue does not preview its first job into the empty editor at launch
    /// (DEVUI017 d6: the owner's queue preview replaced the staged fixture).
    static let uiTestSkipQueuePreviewEnvironmentKey = "TAPTION_UI_TEST_SKIP_QUEUE_PREVIEW"

    /// Test-only seam: true only when `TAPTION_UI_TEST_SKIP_QUEUE_PREVIEW=1` is
    /// accompanied by an XCTest configuration or one of the existing fixture
    /// flags (`AISS_PRELOAD_LOCAL_FIXTURE`, `TAPTION_XCUI_STAGED_FIXTURE`, the
    /// beta-device-test request) in a Debug build. The flag alone, a Release
    /// build, or a normal launch never changes queue behavior.
    nonisolated static func shouldSkipQueuePreviewForUITests(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        buildConfiguration: AppBuildConfiguration = .current
    ) -> Bool {
        guard buildConfiguration == .debug,
              environment[uiTestSkipQueuePreviewEnvironmentKey] == "1" else { return false }
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["AISS_PRELOAD_LOCAL_FIXTURE"] == "1"
            || environment["TAPTION_XCUI_STAGED_FIXTURE"] == "1"
            // The beta-device-test runner is compiled only into the Taption Tests
            // app, so its request keys are matched here directly.
            || ["TAPTION_BETA_DEVICE_TEST", "TAPTION_DEVICE_TEST", "TAPTION_NLE_PLAYBACK_DEVICE_PROOF"]
                .contains { environment[$0] == "1" }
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
        // A requested UI-test snapshot must not be replaced by persisted
        // user presets after initialEditorInterfaceSettings decoded it.
        if let forced = forcedEditorInterfaceSettingsFromEnvironment() {
            return forced
        }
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

    static func forcedEditorInterfaceSettingsFromEnvironment() -> EditorInterfaceSettings? {
        guard let json = ProcessInfo.processInfo.environment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"],
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(EditorInterfaceSettings.self, from: data) else {
            return nil
        }
        return decoded.normalized
    }

    func handleExitRequest(source: String = "unspecified") {
        handleExitRequest(source: source, appExitRequester: SystemAppExitRequester())
    }

    func handleExitRequest(
        source: String = "unspecified",
        appExitRequester: AppExitRequesting
    ) {
        // Owner log 20260708: an editor session exited ~5s after a trackpad
        // drag with nothing recording WHICH control routed the exit. Stamp the
        // UI source and the time since the last explicit timeline seek so the
        // next occurrence classifies as mis-touch (real exit control fired
        // moments after a drag) vs routing bug (unexpected source).
        pendingExitRequestSource = source
        var routedFields: [String: AutomationLogValue] = [
            "source": .string(source),
            "is_home_screen": .bool(isHomeScreen),
            "is_video_loaded": .bool(isVideoLoaded),
            "status": .string("ok")
        ]
        if let lastExplicitSeekUptime {
            let sinceSeek = ProcessInfo.processInfo.systemUptime - lastExplicitSeekUptime
            routedFields["seconds_since_last_explicit_seek"] = .double((sinceSeek * 100).rounded() / 100)
        }
        logAutomation("exit_request_routed", fields: routedFields)
        if isHomeScreen {
            logAutomation(
                "home_exit_requested",
                fields: [
                    "status": .string("requested"),
                    "source": .string(source)
                ]
            )
            appExitRequester.requestAppExit()
            pendingExitRequestSource = nil
            return
        }

        // The paid-upfront app shows no session-exit ad; exit routes straight to
        // the durable project save.
        savePendingProjectAndExitEditorSession()
    }

    /// A normal editor Exit is a durability boundary. Recovery autosave is not
    /// the project of record, so a video project must finish its native
    /// FCPXML save before the editor state is cleared and Home is shown.
    ///
    /// Owner (build 670): "홈을 나갈때 전부 저장해야 함" — leaving to Home runs
    /// the FULL durable project save (identical to the explicit Save action),
    /// dirty-flagged or not. The dirty set deliberately excludes playhead /
    /// selection / viewport moves, so a "clean" exit previously skipped the
    /// save and the persisted edit point (`last_playhead_frame`, and with it
    /// the Home thumbnail) stayed stale. A session with a saved project bundle
    /// therefore always saves on exit.
    ///
    /// Owner (2026-08-04): a live media session with NO saved project no longer
    /// keeps only the temporary autosave on Home exit — it AUTO-CREATES the
    /// project ("자동 프로젝트 생성") through the same canonical save path as
    /// the explicit Save action, so it is named after the media file
    /// (`localProjectNameCandidate`) and lands in the managed project folder.
    /// The creates/skips choice is the pure `editorHomeExitSaveDecision` seam
    /// below; a successful auto-create logs one bounded
    /// `home_exit_project_auto_created` row.
    func savePendingProjectAndExitEditorSession() {
        // The Help tutorial's sample is never minted into a project, however Home is reached.
        let decision = Self.editorHomeExitSaveDecision(
            isVideoLoaded: isVideoLoaded && !isHelpPracticeSession,
            hasSavedProject: loadedAISSProjectURL != nil
        )
        guard decision != .exitWithoutSave else {
            exitEditorSession()
            return
        }
        guard editorSessionExitSaveTask == nil else {
            logAutomation(
                "editor_session_exit_save_coalesced",
                fields: [
                    "source": .string(pendingExitRequestSource ?? "unspecified"),
                    "status": .string("pending")
                ]
            )
            return
        }

        let source = pendingExitRequestSource ?? "unspecified"
        editorSessionExitSaveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let saved = await self.saveCurrentProjectAsFCPXMLForSaveAction(reason: "exit_session")
            self.editorSessionExitSaveTask = nil
            guard !Task.isCancelled else { return }
            guard saved else {
                self.logAutomation(
                    "editor_session_exit_save_failed",
                    fields: [
                        "source": .string(source),
                        "status": .string("blocked")
                    ]
                )
                self.editorExitSaveFailurePrompt = EditorExitSaveFailurePrompt(
                    source: source,
                    failureDetail: self.statusMessage
                )
                self.pendingExitRequestSource = nil
                return
            }
            if decision == .autoCreateProject, let projectURL = self.loadedAISSProjectURL {
                self.logAutomation(
                    "home_exit_project_auto_created",
                    fields: [
                        "source": .string(source),
                        "project_filename": .string(AutomationLogger.pathTail(projectURL)),
                        "status": .string("ok")
                    ]
                )
            }
            self.pendingExitRequestSource = source
            self.exitEditorSession()
        }
    }

    func resolveEditorExitSaveFailure(_ action: EditorExitSaveFailureAction) {
        guard let prompt = editorExitSaveFailurePrompt else { return }
        editorExitSaveFailurePrompt = nil
        switch action {
        case .retry:
            pendingExitRequestSource = prompt.source
            logAutomation(
                "editor_session_exit_save_retry_requested",
                fields: ["source": .string(prompt.source), "status": .string("requested")]
            )
            savePendingProjectAndExitEditorSession()
        case .homeWithoutSave:
            pendingExitRequestSource = prompt.source
            logAutomation(
                "editor_session_exit_without_save",
                fields: [
                    "source": .string(prompt.source),
                    "recovery_copy_preserved": .bool(true),
                    "existing_project_preserved": .bool(true),
                    "status": .string("confirmed")
                ]
            )
            exitEditorSession()
        case .cancel:
            pendingExitRequestSource = nil
            logAutomation(
                "editor_session_exit_save_failure_cancelled",
                fields: ["source": .string(prompt.source), "status": .string("cancelled")]
            )
        }
    }

    /// Pure Home-exit save policy (owner 2026-08-04). Given only the session
    /// state, decides whether leaving the editor exits directly, re-saves the
    /// existing project bundle, or auto-creates a project for a raw media
    /// session. Dirty state is deliberately NOT an input: a project session
    /// always saves (build 670) and a media session always mints its project.
    nonisolated enum EditorHomeExitSaveDecision: String {
        case exitWithoutSave = "exit_without_save"
        case saveExistingProject = "save_existing_project"
        case autoCreateProject = "auto_create_project"
    }

    nonisolated static func editorHomeExitSaveDecision(
        isVideoLoaded: Bool,
        hasSavedProject: Bool
    ) -> EditorHomeExitSaveDecision {
        guard isVideoLoaded else { return .exitWithoutSave }
        return hasSavedProject ? .saveExistingProject : .autoCreateProject
    }

    func exitEditorSession() {
        editorSessionGeneration = UUID()
        wordCorrectionLearning.restore(nil)
        editorExitSaveFailurePrompt = nil
        editorSessionExitSaveTask?.cancel()
        editorSessionExitSaveTask = nil
        // Owner (build 670): "그냥 나오면 안바뀜" — a clean exit (no content
        // edits) never runs the durable save, so the sidecar's
        // `last_playhead_frame` keeps the OLD edit point and the Home
        // thumbnail never moves. Commit the edit-point poster (JPEG + frame
        // metadata ONLY — exiting without saving must not persist project
        // content) before the teardown below clears the player. The capture
        // task retains the asset; exit itself is not delayed.
        scheduleHomePosterCapture(reason: "exit_editor_session")
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.exitSession.rawValue)
        // Open-scoped work must die with the session. A surviving
        // project-open load session / browser prefetch kept running after Home —
        // holding a security scope on the OLD project's URL — and raced the
        // next open. Reopening the SAME project dodged this through the
        // synchronous prefetch fast path, which is why only switching to a
        // DIFFERENT project failed to enter the editor (owner, device v333).
        projectOpenLoadSession.cancel()
        projectOpenTimingTrace = nil
        clearCombinedAutoCaptionMenuRunSummary(reason: "exit_editor_session")
        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        mediaOpenPreparationTask?.cancel()
        mediaOpenPreparationTask = nil
        subtitleVideoExportTask?.cancel()
        subtitleVideoExportTask = nil
        subtitleStyleFooterExportWaitTask?.cancel()
        subtitleStyleFooterExportWaitTask = nil
        taptionProjectExportTask?.cancel()
        taptionProjectExportTask = nil
        lumaProjectPreparationTask?.cancel()
        lumaProjectPreparationTask = nil
        lumaProjectPreparationID = nil
        metadataLoadTask?.cancel()
        metadataLoadTask = nil
        cancelBackgroundCutBoundaryDetection(reason: "exit_editor_session")
        cancelSpeakerDiarization(reason: "exit_editor_session")
        clearPreparedSubtitleVideoExport(removeFile: true)
        clearPreparedTaptionProjectExport(removeFiles: true)
        beginSpeechAnalysisProjectTransition(reason: "exit_editor_session")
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
        // Source-subtitle structure: full teardown — cancel any background
        // recognition and drop the resident source captions with the session.
        resetSourceSubtitleDomainSession(reason: "exit_editor_session")
        selectedSrtURL = nil
        player = nil
        subtitles = []
        clearSubtitleTranslationTracks()
        decor.load(.init())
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
        subtitleSpeakerSavePrompt = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        srtExportStatusBeforeRequest = nil
        timelineDragSession = nil
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        setPlaybackActive(false)
        resetSubtitleEditHistory()
        // A full unload ends the session the snapshot belongs to, so it can
        // never be restored again — release its leases here rather than leak
        // them for the lifetime of the process.
        discardClosedEditorRestorePoint(reason: "exit_editor_session")
        resetSubtitleSaveBaseline()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        voiceInputSpeechRequestID = nil
        voiceInputSpeechOriginalSegmentID = nil
        voiceInputSpeechOriginalText = nil
        voiceInputSpeechInactivityDeadline = nil
        voiceInputSpeechInactivityTask?.cancel()
        voiceInputSpeechInactivityTask = nil
        voiceScriptState.releaseRecordingStorageLeases()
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
        scheduleAutomaticCacheCleanup(reason: "home")
    }

    func closeCurrentSubtitlesForRegeneration(source: String = "subtitle_editor_close_button") {
        let subtitleCount = subtitles.count
        let hadSubtitleFile = selectedSrtURL != nil
        let hadProject = loadedAISSProjectURL != nil || projectEditableFinalTrackURL != nil
        let hadVideo = isVideoLoaded

        // Owner directive: the close must be reversible, so everything the
        // teardown below drops is captured first. The snapshot also takes over
        // the subtitle-file security scope, which is why `clearSelectedSrtURL()`
        // is bypassed when a snapshot exists.
        let restorePoint = captureSubtitleCloseRestorePoint()

        clearCombinedAutoCaptionMenuRunSummary(reason: source)
        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        beginSpeechAnalysisProjectTransition(reason: source)
        voiceInputSpeechSessionState = nil
        voiceScriptState.releaseRecordingStorageLeases()
        voiceScriptState = VoiceScriptAuthoringState()
        if restorePoint == nil {
            clearSelectedSrtURL()
        } else {
            selectedSrtURL = nil
        }
        // Source-subtitle structure: closing the subtitles closes their raw
        // source layer too (the imported file is gone), and the structure gate
        // re-opens for whatever is authored next in this same project.
        resetSourceSubtitleDomainSession(reason: source)
        markSourceSubtitleStructureForNewProjectSession(reason: source)
        subtitles = []
        projectReferenceTracks = []
        // Closing only the subtitle layer must not detach the open editor from
        // its project. Save and Home both use these URLs to update the existing
        // project after the blank/regenerated subtitle state is published.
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
        installClosedEditorRestorePoint(restorePoint, source: source)
        statusMessage = restorePoint == nil
            ? AppUIStrings.subtitlesClosedMessage
            : AppUIStrings.subtitlesClosedUndoHintMessage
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

        // Owner directive: the close must be reversible. Capturing first also
        // moves the file-video and per-source security-scoped leases into the
        // snapshot, so the teardown below releases none of them and a restore
        // never has to re-acquire access (re-acquisition can fail, which would
        // turn the restore into a partial restore).
        let restorePoint = captureVideoCloseRestorePoint()

        clearCombinedAutoCaptionMenuRunSummary(reason: source)
        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        beginSpeechAnalysisProjectTransition(
            reason: source,
            clearsProgressiveDocumentState: false
        )
        mediaOpenPreparationTask?.cancel()
        mediaOpenPreparationTask = nil
        metadataLoadTask?.cancel()
        metadataLoadTask = nil
        cancelBackgroundCutBoundaryDetection(reason: "close_current_video")
        cancelSpeakerDiarization(reason: "close_current_video")
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        cancelWaveformLoad(resetState: true)
        playbackController.clear()
        if restorePoint == nil {
            selectedVideoURL?.stopAccessingSecurityScopedResource()
        }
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
        installClosedEditorRestorePoint(restorePoint, source: source)
        statusMessage = restorePoint == nil
            ? AppUIStrings.videoClosedMessage
            : AppUIStrings.videoClosedUndoHintMessage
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
        let target = videoState.currentFrame + direction
        let totalFrames = editableTimelineTotalFrames
        seek(
            toFrame: totalFrames > 0
                ? FrameClockSync.clampedFrame(target, totalFrames: totalFrames)
                : target,
            exact: true,
            seekSettleReason: "frame_step"
        )
        logAutomation("video_frame_step", fields: ["direction": .int(direction)])
    }

    func jumpToFrame(_ frame: Int) {
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        seek(
            toFrame: targetFrame,
            exact: true,
            seekSettleReason: "transport_frame_jump"
        )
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
        let targetFrame = playbackBoundaryNavigationIndex().targetFrame(
            direction: .backward,
            currentFrame: videoState.currentFrame,
            totalFrames: editableTimelineTotalFrames
        )
        seek(
            toFrame: targetFrame,
            exact: true,
            clearsSelection: false,
            seekSettleReason: "transport_previous_boundary"
        )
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
        let targetFrame = playbackBoundaryNavigationIndex().targetFrame(
            direction: .forward,
            currentFrame: videoState.currentFrame,
            totalFrames: editableTimelineTotalFrames
        )
        seek(
            toFrame: targetFrame,
            exact: true,
            clearsSelection: false,
            seekSettleReason: "transport_next_boundary"
        )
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

    func playbackBoundaryNavigationIndex() -> PlaybackBoundaryNavigationPolicy.BoundaryIndex {
        let fps = videoState.normalizedFPS
        let totalFrames = editableTimelineTotalFrames
        if let cache = playbackBoundaryNavigationCache,
           cache.matches(
               subtitleRevision: subtitleSourceRevision,
               cutBoundaryRevision: timelineCutBoundaryCandidatesRevision,
               fps: fps,
               totalFrames: totalFrames
           ) {
            return cache.index
        }

        var clipBoundaryFrames: [Int] = []
        clipBoundaryFrames.reserveCapacity(nleTimelineClips.count * 2)
        for clip in nleTimelineClips
        where clip.kind == .video || clip.timelineTrackType == "video" {
            clipBoundaryFrames.append(clip.timelineStartFrame)
            clipBoundaryFrames.append(clip.timelineEndFrame)
        }
        let index = PlaybackBoundaryNavigationPolicy.BoundaryIndex(
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            cutBoundaryFrames: timelineCutBoundaryCandidates.candidates.map(\.frame),
            markerFrames: timelineMarkers.markers.map(\.frame),
            fps: fps,
            totalFrames: totalFrames
        )
        playbackBoundaryNavigationCache = PlaybackBoundaryNavigationCache(
            subtitleRevision: subtitleSourceRevision,
            cutBoundaryRevision: timelineCutBoundaryCandidatesRevision,
            fps: fps,
            totalFrames: totalFrames,
            index: index
        )
        return index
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
        let frameIndex = nleTimelineDisplay.isCompressed
            ? timelineSubtitleFrameIndexOnDrawnTimeline
            : timelineSubtitleFrameIndex
        let selectionID = PlaybackSubtitleSync.boundaryJumpSelectionID(
            in: frameIndex,
            currentFrame: videoState.currentFrame
        )
        pendingPlaybackSelectionOverride = nil
        pendingPlaybackSelectionSyncID = nil
        guard selectedSubtitleID != selectionID else { return }
        selectedSubtitleID = selectionID
        playbackSyncDiagnostics.selectedSubtitlePublishCount += 1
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
            applyPlaybackTickState(
                deferredState,
                samplesPerformance: false,
                publishesBoundaryVideoState: false
            )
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
            applyPlaybackTickState(
                previewState,
                pausedLivePositionReason: "timeline_scrub_tick"
            )
            return
        }

        if let adjustedLoopTime = applySelectedSubtitleLoopIfNeeded(currentTime: currentTime) {
            let loopState = TimelinePlayerSync.synchronizedState(
                from: silentVideoState,
                currentTime: adjustedLoopTime
            )
            applyPlaybackTickState(loopState)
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
        applyPlaybackTickState(nextState)
    }

    /// One playback-tick sink shared by normal playback, loop playback,
    /// timeline preview and the post-STT deferral route. Keeping subtitle
    /// projection, performance sampling, silent-state assignment and publish
    /// ordering in one place prevents branch-specific duplicate work from
    /// returning as these routes evolve independently.
    func applyPlaybackTickState(
        _ state: VideoPresentationState,
        samplesPerformance: Bool = true,
        pausedLivePositionReason: String? = nil,
        publishesBoundaryVideoState: Bool = true
    ) {
        let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(
            currentFrame: state.currentFrame
        )
        if samplesPerformance {
            samplePlaybackPerformanceIfNeeded(
                for: state,
                activeSubtitleChanged: activeSubtitleChanged
            )
        }
        silentVideoState = state
        if isPlaying {
            // A-2 contract 3, video-lane honesty. While playing, no seek is
            // issued, so the video-preview LANE is stale by construction and is
            // excluded from the comparison. This is the AVPlayer timebase frame
            // this very tick observed — the only video-side number that exists
            // on the playing arm. Two stores here; the cross-lane delta reuses
            // the ledger's existing 4 Hz playback budget.
            TimelineRetainedLaneFrameSyncLedger.shared
                .notePlaybackObservedPlayerFrame(
                    state.currentFrame,
                    isPlaying: true
                )
        }
        guard isPlaying else {
            if let pausedLivePositionReason {
                // Mid-scrub ticks stay on the narrow position publisher. Root
                // videoState publication here would invalidate ContentView per
                // coalesced seek.
                publishLivePlaybackPosition(
                    state,
                    reason: pausedLivePositionReason
                )
            } else if state != videoState {
                // D3: after a scrub release, the settled paused-seek time
                // observer re-reports the exact frame the release already
                // committed. `@Published` fires objectWillChange with no
                // equality check, so an unguarded same-frame write here is a
                // second redundant root publish per release (device
                // root_publish_count == 2 for a single committed release).
                // Elide the same-value write — silentVideoState is already
                // updated above and the exact final seek/selection is unchanged.
                // This matches the equality guard in previewTimelinePosition and
                // seek; a genuinely new paused position still publishes.
                videoState = state
            }
            return
        }

        let localizesBoundaryVisualTransaction = shouldLocalizePlaybackBoundaryVisualTransaction(
            activeSubtitleChanged: activeSubtitleChanged
        )
        let isBoundaryTransaction = playbackLastSyncWasBoundaryTransaction
        publishPlaybackPositionIfNeeded(
            state,
            activeSubtitleChanged: activeSubtitleChanged
        )
        guard publishesBoundaryVideoState,
              activeSubtitleChanged else {
            return
        }
        publishPlaybackVideoStateIfNeeded(
            state,
            activeSubtitleChanged: activeSubtitleChanged,
            isBoundaryTransaction: isBoundaryTransaction,
            localizesBoundaryVisualTransaction: localizesBoundaryVisualTransaction
        )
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
            playbackSyncDiagnostics.boundaryVideoStatePublishElidedCount += 1
            return
        }
        if activeSubtitleChanged && isBoundaryTransaction {
            playbackSyncDiagnostics.boundaryVideoStatePublishCount += 1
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
            playbackSyncDiagnostics.positionPublishSkipCount += 1
            playbackLastSyncWasBoundaryTransaction = false
            return
        }
        let isBoundaryTransaction = playbackLastSyncWasBoundaryTransaction
        if isBoundaryTransaction {
            playbackSyncDiagnostics.boundaryPositionPublishAttemptCount += 1
        }
        if shouldSuppressBoundaryPlaybackPositionPublish(
            activeSubtitleChanged: activeSubtitleChanged,
            isBoundaryTransaction: isBoundaryTransaction
        ) {
            playbackSyncDiagnostics.positionPublishCoalescedCount += 1
            playbackSyncDiagnostics.boundaryPositionPublishCoalescedCount += 1
            playbackSyncDiagnostics.boundaryPositionPublishSuppressedCount += 1
            if state.currentTime.isFinite {
                lastPlaybackBoundaryPositionSuppressionTime = state.currentTime
            }
        } else if shouldCoalescePlaybackPositionPublish(
            state
        ) {
            playbackSyncDiagnostics.positionPublishCoalescedCount += 1
            if isBoundaryTransaction {
                playbackSyncDiagnostics.boundaryPositionPublishCoalescedCount += 1
                playbackSyncDiagnostics.boundaryPositionPublishSuppressedCount += 1
                if state.currentTime.isFinite {
                    lastPlaybackBoundaryPositionSuppressionTime = state.currentTime
                }
            }
        } else if shouldSuppressPlaybackPositionPublishAfterBoundary(state) {
            playbackSyncDiagnostics.positionPublishCoalescedCount += 1
            playbackSyncDiagnostics.boundaryPositionPublishSuppressedCount += 1
            playbackSyncDiagnostics.boundaryPositionPublishWindowHitCount += 1
        } else {
            lastPlaybackPositionPublishFrame = frame
            lastPlaybackPositionPublishTime = state.currentTime
            playbackSyncDiagnostics.positionPublishCount += 1
            if isBoundaryTransaction {
                playbackSyncDiagnostics.boundaryPositionPublishSentCount += 1
            }
        }
        playbackLastSyncWasBoundaryTransaction = false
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
        reason _: String = "playback_live_position"
    ) {
        // Every synchronized surface consumes this narrow publisher, so a slow
        // subscriber charges the playback tick. Name the send so a stalled tick
        // separates "publish fan-out" from "root SwiftUI evaluation".
        MainActorStallProbe.shared.beginScope("playback_live_position_publish")
        defer { MainActorStallProbe.shared.endScope("playback_live_position_publish") }
        let frame = max(0, state.currentFrame)
        _ = syncSelectedNLEClipWithPlayhead(frame)
        recordNLEPlaybackSourceCrossingIfNeeded(frame: frame)
        if isPlaying {
            DecorHandwritingSoundPlayer.shared.syncPlayback(
                isPlaying: true,
                frame: frame,
                fps: decorFPS,
                items: decor.presentedDocument.items
            )
        }
        guard force || lastLivePlaybackPositionPublishFrame != frame else {
            return
        }
        lastLivePlaybackPositionPublishFrame = frame
        // Normal mode owns the waveform/clip lane and subtitle lane in
        // separate canvases. Their synchronous subscribers may keep separate
        // snapshots and clocks, but every retained CALayer mutation for this
        // one input frame must reach Core Animation in one atomic submission.
        TimelineInputFramePresentationTransaction.shared.perform {
            playTimePublisher.send((
                currentTime: state.currentTime,
                currentFrame: frame
            ))
        }
    }

    private func recordNLEPlaybackSourceCrossingIfNeeded(frame: Int) {
        guard activeTimelineScrubPreviewFrame == nil,
              nleTimelineClips.count > 1,
              let clipID = syncedNLEClipID(at: frame),
              clipID != nleLastPlaybackClipDiagnosticID,
              let clip = nleTimelineClips.first(where: { $0.id == clipID }) else {
            return
        }
        let previousClipID = nleLastPlaybackClipDiagnosticID
        nleLastPlaybackClipDiagnosticID = clipID
        let sourceFrame = Self.sourceFrame(
            forTimelineFrame: frame,
            clip: clip,
            timelineRate: FrameTimeQuantizer.rate(for: nleTimelinePrimaryFPS)
        )
        logAutomation(
            "nle_playback_source_crossing",
            fields: [
                "previous_clip_id": .string(previousClipID ?? ""),
                "clip_id": .string(clipID),
                "source_id": .string(clip.sourceInstanceID),
                "project_frame": .int(frame),
                "source_frame": .int(sourceFrame),
                "composition_generation": .int(
                    nleMultisourceCompositionGeneration
                ),
                "player_item_time_seconds": .double(
                    player?.currentTime().seconds ?? -1
                ),
                "is_playing": .bool(isPlaying),
                "status": .string("published")
            ]
        )
    }

    /// Clip interaction chrome follows explicit stopped-position and scrub
    /// changes, but remains stable during playback. Publishing a new global
    /// selection at every clip crossing invalidates the clip-strip block cache,
    /// trim/move availability, and the parent timeline context at the exact
    /// frame where uninterrupted playback is most important. Playback stop
    /// performs one final synchronization through
    /// `syncSelectedNLEClipAfterPlaybackStop`.
    @discardableResult
    func syncSelectedNLEClipWithPlayhead(_ frame: Int) -> Bool {
        guard !isPlaying,
              !playbackController.isPlaying,
              nleTimelineClips.count > 1 else {
            return false
        }
        // Every timeline scrub keeps the root clip selection stable between
        // touch samples. The retained vector host derives the highlighted clip
        // directly from the shared project frame, so visual selection and trim
        // arrows still move synchronously while the O(document) SwiftUI clip
        // presentation stays resident. Release clears the preview frame before
        // this path runs and commits the final root selection exactly once.
        // Keep the older overview flag as a fail-safe for delayed callbacks.
        if activeTimelineScrubPreviewFrame != nil
            || shouldDeferGlobalCanvasOverviewSelectionPublication {
            #if DEBUG
            if shouldDeferGlobalCanvasOverviewSelectionPublication {
                editingLatencyOverviewDeferredSelectionSuppressedCount += 1
            }
            #endif
            return false
        }
        guard let syncedClipID = syncedNLEClipID(at: frame),
              syncedClipID != selectedNLEClipID else {
            return false
        }
        selectedNLEClipID = syncedClipID
        return true
    }

    @discardableResult
    func syncSelectedNLEClipAfterPlaybackStop(_ frame: Int, reason: String) -> Bool {
        guard !isPlaying,
              !playbackController.isPlaying,
              nleTimelineClips.count > 1,
              let syncedClipID = syncedNLEClipID(at: frame),
              syncedClipID != selectedNLEClipID else {
            return false
        }
        let previousClipID = selectedNLEClipID
        selectedNLEClipID = syncedClipID
        logAutomation(
            "nle_playback_stopped_clip_selected",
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
        if let index = nleSyncedClipIndex {
            return index.syncedClipID(at: frame)
        }
        let index = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: nleTimelineDrawnClips)
        nleSyncedClipIndex = index
        return index.syncedClipID(at: frame)
    }

    func shouldCoalescePlaybackPositionPublish(
        _ state: VideoPresentationState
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

    func seek(to time: TimeInterval, exact: Bool = false) {
        let targetFrame = FrameClockSync.frame(for: time, fps: videoState.fps)
        seek(toFrame: targetFrame, exact: exact)
    }

    func seek(
        toFrame frame: Int,
        exact: Bool = false,
        clearsSelection: Bool = true,
        usesScrubCoalescing: Bool = false,
        finishesScrubCoalescing: Bool = false,
        primesTerminalScrubSeek: Bool = false,
        preparedTargetState: VideoPresentationState? = nil,
        seekSettleReason: String = "discrete_seek",
        completionHandler: (@Sendable (Bool) -> Void)? = nil
    ) {
        // Any explicit seek supersedes a pending media-attach playhead pin
        // (the attach path re-sets the pin after its own restore seek).
        pendingMediaAttachPlayheadRestoreFrame = nil
        if clearsSelection {
            selectedSubtitleID = nil
            pendingPlaybackSelectionOverride = nil
            pendingPlaybackSelectionSyncID = nil
        }
        if isPlayheadSnapped {
            isPlayheadSnapped = false
        }
        // Timeline scrub already derived and synchronously presented this exact
        // state before it reaches the decoder queue. Reuse that value instead
        // of repeating frame/time/envelope normalization in the same input
        // callback. Discrete seeks keep the original derivation path.
        let reusedPreparedTargetState =
            preparedTargetState?.currentFrame == max(0, frame)
        let targetState: VideoPresentationState
        if reusedPreparedTargetState, let preparedTargetState {
            targetState = preparedTargetState
        } else {
            targetState = TimelinePlayerSync.synchronizedTimelineState(
                from: videoState,
                targetFrame: frame
            )
        }
        let cmTime = FrameClockSync.cmTime(for: targetState.currentFrame, fps: targetState.fps)
        let tolerance = PlaybackSeekPolicy.tolerance(exact: exact, fps: videoState.fps)
        lastExplicitSeekUptime = ProcessInfo.processInfo.systemUptime
        lastExplicitSeekFrame = targetState.currentFrame
        let frameWasAlreadyPresented =
            lastLivePlaybackPositionPublishFrame == targetState.currentFrame
        if silentVideoState != targetState {
            silentVideoState = targetState
        }
        if !usesScrubCoalescing {
            // A-2 contract 4: a discrete seek (timeline tap, transport jump,
            // `<<`/`>>`, scrub release) opens exactly one settle window, which
            // emits exactly one `timeline_seek_settle_frame_sync` record.
            // Intermediate coalesced scrub ticks are the drag arm and never
            // open one.
            TimelineRetainedLaneFrameSyncLedger.shared.beginSeekSettle(
                targetFrame: targetState.currentFrame,
                reason: finishesScrubCoalescing
                    ? "scrub_release"
                    : seekSettleReason,
                exact: exact,
                isPlaying: playbackController.isPlaying
            )
        }
        if usesScrubCoalescing {
            // IMPORTANT!! The same target frame has already reached every
            // retained timeline surface through previewTimelinePosition in the
            // current input callback. Hand that exact frame to AVPlayer's
            // latest-only decoder queue now. Do not reset/re-publish the narrow
            // position bus here: doing so moved every timeline CALayer twice
            // for one finger sample and consumed the 240 Hz input budget.
            // `primesTerminalScrubSeek` reuses this exact same target/tolerance
            // derivation, which is what lets the release recognize the primed
            // decode by exact CMTime equality instead of an approximation.
            playbackController.scrubSeek(
                to: cmTime,
                tolerance: tolerance,
                primesTerminalSeek: primesTerminalScrubSeek
            )
            // Contract 3 (A-2): the video preview joins the per-lane frame
            // comparison here, where the drag's exact target frame reaches the
            // player. One dictionary store; the comparison is deferred.
            TimelineRetainedLaneFrameSyncLedger.shared
                .recordVideoPreviewSeekRequest(
                    frame: targetState.currentFrame,
                    isPlaying: playbackController.isPlaying
                )
            completionHandler?(false)
            if isPlaying != playbackController.isPlaying {
                setPlaybackActive(playbackController.isPlaying)
            }
            if !frameWasAlreadyPresented {
                _ = syncPlaybackActiveSubtitleIfNeeded(
                    currentFrame: targetState.currentFrame
                )
                publishLivePlaybackPosition(
                    targetState,
                    reason: "timeline_scrub_seek"
                )
            }
            return
        }
        TimelineRetainedLaneFrameSyncLedger.shared
            .recordVideoPreviewSeekRequest(
                frame: targetState.currentFrame,
                isPlaying: playbackController.isPlaying
            )
        if finishesScrubCoalescing {
            // This arm already forces a non-nil handler, so instrumenting it
            // cannot change which AVPlayer seek overload runs. The plain-seek
            // arm below is deliberately left alone for that reason: passing a
            // handler where the caller passed none would switch overloads.
            let releaseCompletion = completionHandler ?? { _ in }
            let requestedFrame = targetState.currentFrame
            playbackController.finishScrubSeek(
                to: cmTime,
                tolerance: tolerance,
                completionHandler: { completed in
                    releaseCompletion(completed)
                    Task { @MainActor in
                        TimelineRetainedLaneFrameSyncLedger.shared
                            .noteVideoPreviewSeekCompleted(
                                frame: requestedFrame,
                                completed: completed
                            )
                    }
                }
            )
        } else {
            playbackController.seek(
                to: cmTime,
                tolerance: tolerance,
                cancelsPendingSeeks: true,
                completionHandler: completionHandler
            )
        }
        resetPlaybackPositionPublisher()
        setPlaybackActive(playbackController.isPlaying)
        if !reusedPreparedTargetState {
            _ = syncPlaybackActiveSubtitleIfNeeded(currentFrame: targetState.currentFrame)
        }
        if targetState != videoState {
            // Scrub release: the caller ran previewTimelinePosition(toFrame:) first,
            // which committed this exact target via the same
            // synchronizedTimelineState(from: videoState, targetFrame:). Skip the
            // duplicate root publish so a scrub release commits videoState once.
            videoState = targetState
        }
        // IMPORTANT!! A discrete seek must reach the SAME narrow live-position
        // bus every drag input uses. That bus is the retained render clock's
        // only paused time anchor, so without this publish the video jumps to
        // the target while ruler, waveform, clips and subtitle lanes keep
        // presenting the pre-seek frame until an unrelated SwiftUI relayout
        // re-anchors them. 664 device evidence (`timeline_seek_settle_frame_sync`,
        // which never reads the video lane): `transport_next_boundary` 267 ms,
        // `transport_previous_boundary` 260 ms, `transport_frame_jump` 418 ms
        // and a 1033 ms timeout with every lane still on the pre-seek frame,
        // plus a project-open restore that left the lanes on frame 0 while the
        // player held the restored frame.
        //
        // Exactly one publish per discrete seek — never per input frame. The
        // coalesced drag arm returned above, and a scrub release already
        // published this identical frame through previewTimelinePosition.
        if PlaybackSeekPolicy.discreteSeekPublishesLivePosition(
            usesScrubCoalescing: usesScrubCoalescing,
            finishesScrubCoalescing: finishesScrubCoalescing
        ) {
            publishLivePlaybackPosition(
                targetState,
                force: true,
                reason: "discrete_seek_commit"
            )
        }
    }

    func syncTimelineNavigationSelection(targetFrame: Int, allowEdgeFallback: Bool = true) {
        let frameIndex = nleTimelineDisplay.isCompressed
            ? timelineSubtitleFrameIndexOnDrawnTimeline
            : timelineSubtitleFrameIndex
        let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: frameIndex,
            frame: targetFrame,
            allowEdgeFallback: allowEdgeFallback
        )
        guard selectedSubtitleID != focusedSubtitleID || isSelectedSubtitleLoopPlaybackActive else {
            return
        }
        selectedSubtitleID = focusedSubtitleID
    }

    @discardableResult
    func previewTimelinePosition(toFrame frame: Int) -> VideoPresentationState {
        let targetState = TimelinePlayerSync.synchronizedTimelineState(
            from: videoState,
            targetFrame: frame
        )
        _ = syncPlaybackActiveSubtitleIfNeeded(currentFrame: targetState.currentFrame)
        if activeTimelineScrubPreviewFrame != nil {
            guard targetState != silentVideoState else { return targetState }
            silentVideoState = targetState
            publishLivePlaybackPosition(
                targetState,
                reason: "timeline_scrub_preview"
            )
            return targetState
        }
        guard targetState != videoState else { return targetState }
        videoState = targetState
        // IMPORTANT!! A committed/release frame must reach the same narrow
        // position publisher used by every in-progress drag input. Several
        // leaf surfaces intentionally ignore root videoState churn; omitting
        // this publish left the time/frame widget on the previous release for
        // the first input of the next drag while ruler, waveform, clips,
        // subtitles, editor and selection had already moved to the new frame.
        publishLivePlaybackPosition(
            targetState,
            reason: "timeline_scrub_commit"
        )
        return targetState
    }

    func setPlaybackActive(_ playing: Bool) {
        // The play/pause transition writes root state that every surface
        // observes. 658 measured 178 ms of main-actor busy time in the first
        // pass after a 730-subtitle recognition; this scope names that pass
        // instead of leaving it `unattributed`. Free while the probe is
        // disarmed.
        MainActorStallProbe.shared.beginScope("playback_state_transition")
        defer { MainActorStallProbe.shared.endScope("playback_state_transition") }
        // `onChange(of: playbackState)` is intentionally a state observer and
        // does not run for a redundant play request. Publish the intent before
        // the controller/state work so an active transport hold is cancelled
        // even when the requested state equals the current state. Paused frame
        // stepping calls this sink with `false` and must not cancel its own
        // repeat; a live playback request always ends frame stepping.
        if playing || isPlaying != playing {
            NotificationCenter.default.post(
                name: .taptionPlaybackInteractionRequested,
                object: nil
            )
        }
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
        if !playing {
            // PLY921A001: playback just stopped — safe to apply any cut-analysis
            // player rebuild that was deferred to keep playback alive during the run.
            flushPendingCutAnalysisPlayerRebuild(reason: "playback_stopped")
            // Commit the final display-link position and any deferred subtitle
            // selection before publishing the playback-stop transition.
            // `EditorCanvasView.onChange(of: isPlaying)` restores the caret
            // synchronously from these values; publishing `false` first leaves
            // a window where it can still observe the segment playback started
            // from and snap the caret back there.
            videoState = silentVideoState
            flushDeferredPlaybackSelectionSyncIfNeeded(reason: "playback_stopped")
        }
        isPlaying = playing
        if playing {
            publishLivePlaybackPosition(videoState, force: true, reason: "playback_started")
            replayLatestWhisperProgressiveSnapshotForPlaybackStartIfNeeded()
        } else {
            DecorHandwritingSoundPlayer.shared.stopPlayback()
        }
        updatePlaybackVisualPresentationAfterPlaybackStateChange(playing: playing)
        if !playing {
            flushPendingWhisperProgressiveSnapshotAfterPlayback(reason: "playback_stopped")
            resetPlaybackVisualActiveSubtitleState()
            _ = syncSelectedNLEClipAfterPlaybackStop(
                videoState.currentFrame,
                reason: "playback_stopped"
            )
            // IMPORTANT!! Playback stop has one final frame truth. The ruler,
            // waveform, clip/subtitle vector scenes and editor leaf clocks
            // subscribe to this narrow publisher instead of root model churn,
            // so force the committed silent-player frame through before any
            // following touch can observe a half-stopped presentation.
            publishLivePlaybackPosition(
                videoState,
                force: true,
                reason: "playback_stopped"
            )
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
        let currentTime = FrameTimeQuantizer.time(
            for: videoState.currentFrame,
            fps: videoState.normalizedFPS
        )
        return displayedSubtitles.first(where: { currentTime >= $0.start && currentTime <= $0.end })
    }

    @discardableResult
    func applySelectedSubtitleLoopIfNeeded(currentTime: TimeInterval) -> TimeInterval? {
        if let loopRange = nleClipTransitionPreviewLoopRange,
           isPlaying,
           currentTime >= loopRange.upperBound - Self.selectedSubtitleLoopRestartEpsilon {
            let loopStart = loopRange.lowerBound
            let cmTime = FrameTimeQuantizer.cmTime(
                for: loopStart,
                fps: videoState.normalizedFPS,
                mode: .nearest
            )
            let tolerance = PlaybackSeekPolicy.tolerance(exact: true, fps: videoState.fps)
            playbackController.seekForLoop(
                to: cmTime,
                tolerance: tolerance,
                cancelsPendingSeeks: true
            )
            return loopStart
        }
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
        let cmTime = FrameTimeQuantizer.cmTime(
            for: loopStart,
            fps: videoState.normalizedFPS,
            mode: .nearest
        )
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

}
