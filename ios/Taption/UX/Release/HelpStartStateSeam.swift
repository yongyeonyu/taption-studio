#if DEBUG
import Foundation

// MARK: - Help capture seam (DEBUG + internal channel only)
//
// Two launch-environment seams for the Help capture driver:
//
// 1. `AISS_HELP_START_STATE=<start-chN>` opens the chapter start state (a
//    `.finalier` package, built first when missing or when
//    `AISS_HELP_START_STATE_BUILD=1`) through the normal project open path.
// 2. A metrics reporter publishes the app's own state (clip count, subtitle
//    count, playhead frame, ...) as JSON through the existing 1x1
//    `status.beta_device_test` accessibility element and, when
//    `AISS_HELP_CAPTURE_STATE_PATH` is set, to that file. The capture driver
//    reads these numbers for the "what changed" chips; nothing is typed by hand.
//
// Every read goes through `HelpScreenshotForceState`, which refuses all seams
// unless the build is on the internal channel, and the whole file is compiled
// out of release builds.

extension ContentViewModel {
    /// Prefix of the accessibility value that carries the reported metrics JSON.
    static let helpCaptureStatePrefix = "help_capture_state:"

    private static var didStartHelpStartState = false

    /// Call once from the launch fixture hook.
    func runHelpStartStateIfRequested(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        guard !Self.didStartHelpStartState,
              let stateID = HelpScreenshotForceState.value(
                  HelpStartStateCatalog.launchStateKey, environment: environment
              ) else { return }
        Self.didStartHelpStartState = true
        let statePath = HelpScreenshotForceState.value(
            HelpStartStateCatalog.captureStatePathKey, environment: environment
        )
        // Earlier launches must not leave recents (with their file paths) on screen.
        recentProjects = recentProjectStore.clear()
        let reporter = HelpCaptureStateReporter.shared
        reporter.start(model: self, startStateID: stateID, filePath: statePath)

        guard let recipe = HelpStartStateCatalog.recipe(id: stateID) else {
            logAutomation(
                "help_start_state_rejected",
                fields: ["reason": .string("unknown_state"), "state": .string(stateID), "status": .string("rejected")]
            )
            reporter.markReady(error: "unknown_state")
            return
        }
        guard recipe.opensProject else {
            reporter.markReady()
            return
        }

        let directory = HelpScreenshotForceState.value(
            HelpStartStateCatalog.launchDirectoryKey, environment: environment
        ).map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Self.defaultHelpStartStateDirectory
        let packageURL = directory.appendingPathComponent(recipe.fileName, isDirectory: true)
        let rebuild = HelpScreenshotForceState.isEnabled(
            HelpStartStateCatalog.launchBuildKey, environment: environment
        )
        if rebuild || !FileManager.default.fileExists(atPath: packageURL.path) {
            do {
                _ = try HelpStartStateBuilder.build(recipe, into: directory)
            } catch {
                logAutomation(
                    "help_start_state_build_failed",
                    fields: [
                        "state": .string(stateID),
                        "error": .string(String(describing: error)),
                        "status": .string("error")
                    ]
                )
                reporter.markReady(error: "build_failed")
                return
            }
        }
        logAutomation(
            "help_start_state_opening",
            fields: ["state": .string(stateID), "status": .string("opening")]
        )
        handleImportedFiles([packageURL])
        Task { @MainActor [weak self] in
            await self?.finishHelpStartState(recipe)
        }
    }

    static var defaultHelpStartStateDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("HelpStartStates", isDirectory: true)
    }

    /// Waits for the opened project, applies what a package cannot store (the
    /// selected subtitle) and tells the driver the state is ready.
    private func finishHelpStartState(_ recipe: HelpStartStateRecipe) async {
        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline {
            let loaded = player != nil && videoState.totalFrames > 0 && loadedAISSProjectURL != nil
            let hasSubtitles = !recipe.hasSubtitles || subtitles.contains { !$0.isGap && !$0.isBlankSubtitle }
            if loaded && hasSubtitles { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        let ready = player != nil && videoState.totalFrames > 0
        if ready, let number = recipe.selectedSubtitleNumber {
            let rows = subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }
            if rows.indices.contains(number - 1) {
                selectedSubtitleID = rows[number - 1].id
            }
        }
        // Let the editor lay out and the first frame render before the driver looks.
        try? await Task.sleep(for: .milliseconds(1_200))
        logAutomation(
            "help_start_state_ready",
            fields: [
                "state": .string(recipe.id),
                "subtitle_count": .int(subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }.count),
                "total_frames": .int(videoState.totalFrames),
                "status": .string(ready ? "ok" : "timeout")
            ]
        )
        HelpCaptureStateReporter.shared.markReady(error: ready ? nil : "project_not_loaded")
    }
}

// MARK: - Reporter

@MainActor
final class HelpCaptureStateReporter {
    static let shared = HelpCaptureStateReporter()

    private weak var model: ContentViewModel?
    private var startStateID = ""
    private var filePath: String?
    private var isReady = false
    private var errorCode: String?
    private var sequence = 0
    private var lastPayload = ""
    private var task: Task<Void, Never>?

    func start(model: ContentViewModel, startStateID: String, filePath: String?) {
        self.model = model
        self.startStateID = startStateID
        self.filePath = filePath
        task?.cancel()
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.publish()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    func markReady(error: String? = nil) {
        isReady = error == nil
        errorCode = error
        publish()
    }

    /// Publishes only when the payload changed, so an idle editor is not
    /// re-evaluated by the reporter.
    private func publish() {
        guard let model else { return }
        let metrics = model.helpCaptureMetrics()
        let body: [String: Any] = [
            "schema": 1,
            "startState": startStateID,
            "ready": isReady,
            "error": errorCode ?? "",
            "metrics": metrics.mapValues { value -> Any in
                switch value {
                case .int(let number): return number
                case .string(let text): return text
                }
            }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8), json != lastPayload else { return }
        lastPayload = json
        sequence += 1
        model.betaDeviceTestAccessibilityStatus = ContentViewModel.helpCaptureStatePrefix + json
        if let filePath {
            let sequenced = json.dropLast() + ",\"sequence\":\(sequence)}"
            try? Data(sequenced.utf8).write(to: URL(fileURLWithPath: filePath), options: .atomic)
        }
    }
}

// MARK: - Metrics

extension ContentViewModel {
    /// Every metric the app can report today. A manifest step whose
    /// `metricsToCapture` names a metric missing from this set cannot be captured
    /// yet (the driver lists it instead of inventing a value).
    static let helpCaptureReportedMetricNames: Set<String> = [
        "clipCount", "subtitleCount", "silenceRowCount", "playheadFrame", "isPlaying",
        "selectedSubtitleIndex", "subtitleText", "subtitleStartFrame", "subtitleEndFrame",
        "undoDepth", "redoDepth", "cutCount", "speechRegionCount", "speakerCount",
        "markerCount", "transitionCount", "selectedClipIndex", "clipDurationFrames",
        "clipOrder", "loopActive", "analysisProgress", "recentProjectCount", "modelInstalled",
        "toolTarget", "searchMode", "selectedSubtitleCount", "translationTrackCount", "overrideCount",
        "chapterCount", "styleFontName", "styleFontSize", "styleBorderOn", "styleShadowOn",
        "styleBackgroundOn", "styleBackgroundOpacity", "speakerStyleCount", "avatarCount",
        "exportedFileKind", "exportedFileCount", "projectSaved", "correctionRuleCount",
        "voiceRecordingCount", "voiceRecordingState", "noiseFilterOn", "themeId"
    ]

    func helpCaptureMetrics() -> [String: HelpGuideMetricValue] {
        let rows = subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }
        let fps = videoState.normalizedFPS
        var metrics: [String: HelpGuideMetricValue] = [
            "clipCount": .int(nleTimelineClips.count),
            "subtitleCount": .int(rows.count),
            "silenceRowCount": .int(displayedSubtitles.filter(\.isGap).count),
            "playheadFrame": .int(videoState.currentFrame),
            "isPlaying": .int(isPlaying ? 1 : 0),
            "undoDepth": .int(subtitleUndoCount),
            "redoDepth": .int(subtitleRedoCount),
            "cutCount": .int(timelineCutBoundaryCandidates.count),
            "speechRegionCount": .int(waveformSpeechRanges.count),
            "speakerCount": .int(Set(rows.compactMap(\.speaker)).count),
            "markerCount": .int(timelineMarkers.count),
            "transitionCount": .int(nleClipTransitions.count),
            "loopActive": .int(isSelectedSubtitleLoopPlaybackActive ? 1 : 0),
            "analysisProgress": .int(Int(((clipAnalysisProgress ?? 0) * 100).rounded())),
            "recentProjectCount": .int(recentProjects.count),
            "modelInstalled": .int(whisperRecognitionMenuState.installedModelIDs.isEmpty ? 0 : 1),
            "clipOrder": .string(nleTimelineClips.map(\.id).joined(separator: ","))
        ]
        if let selectedID = selectedSubtitleID,
           let offset = rows.firstIndex(where: { $0.id == selectedID }) {
            let selected = rows[offset]
            let range = FrameClockSync.segmentFrameRange(for: selected, fps: fps)
            metrics["selectedSubtitleIndex"] = .int(offset + 1)
            metrics["subtitleText"] = .string(selected.text)
            metrics["subtitleStartFrame"] = .int(range.lowerBound)
            metrics["subtitleEndFrame"] = .int(range.upperBound)
        } else {
            metrics["selectedSubtitleIndex"] = .int(0)
            metrics["subtitleText"] = .string("")
        }
        // What the scissors cut (`performPlayheadSlice`) and the long press
        // toggles, not the canvas selection's `persistedTimelineSliceEditTarget`.
        metrics["toolTarget"] = .string(editorInterfaceSettings.playheadSliceAction.rawValue)
        metrics["searchMode"] = .string(TimelinePlayheadKnobModeStore.shared.playbackSearchMode.rawValue)
        metrics["selectedSubtitleCount"] = .int(selectedSubtitleID == nil ? 0 : 1)
        metrics["translationTrackCount"] = .int(subtitleTranslationState.tracks.count)
        metrics["overrideCount"] = .int(keyboardShortcutOverrides.count)
        metrics["chapterCount"] = .int(timelineMarkers.markers.filter { !$0.chapterTitle.isEmpty }.count)
        let style = subtitleStyleSettings
        metrics["styleFontName"] = .string(style.fontFamily)
        metrics["styleFontSize"] = .int(style.fontSize)
        metrics["styleBorderOn"] = .int(style.borderWidth > 0 ? 1 : 0)
        metrics["styleShadowOn"] = .int(style.isShadowEnabled ? 1 : 0)
        metrics["styleBackgroundOn"] = .int(style.isBackgroundEnabled ? 1 : 0)
        metrics["styleBackgroundOpacity"] = .int(style.backgroundOpacityPercent)
        let prefixes = [style.speakerS1Prefix, style.speakerS2Prefix, style.speakerS3Prefix, style.speakerS4Prefix]
        metrics["speakerStyleCount"] = .int(style.isSpeakerEnabled ? prefixes.filter { !$0.isEmpty }.count : 0)
        let images = [style.speakerS1Image, style.speakerS2Image, style.speakerS3Image, style.speakerS4Image]
        metrics["avatarCount"] = .int(images.filter { !$0.isEmpty }.count)
        let (exportKind, exportCount) = helpCaptureExportState()
        metrics["exportedFileKind"] = .string(exportKind)
        metrics["exportedFileCount"] = .int(exportCount)
        let saved = loadedAISSProjectURL != nil && unsavedSubtitleChanges.isEmpty
            && !hasUnsavedSubtitleStyleChanges && !hasUnsavedNLETimelineChanges
            && !hasUnsavedCutBoundaryChanges && !hasUnsavedMarkerChanges
        metrics["projectSaved"] = .int(saved ? 1 : 0)
        metrics["correctionRuleCount"] = .int(wordCorrectionNoteStore.load().rules.count)
        metrics["voiceRecordingCount"] = .int(voiceScriptState.recordedSegmentIDs.count)
        metrics["voiceRecordingState"] = .string(
            voiceScriptState.recordingSegmentID != nil ? "recording"
                : (voiceInputSpeechSessionState != nil || voiceScriptState.isActive) ? "listening" : "idle"
        )
        metrics["noiseFilterOn"] = .int(waveformVADWebRTCNoiseSuppressionEnabled ? 1 : 0)
        metrics["themeId"] = .string(editorInterfaceSettings.accentTheme.rawValue)
        if let clipID = selectedNLEClipID,
           let offset = nleTimelineClips.firstIndex(where: { $0.id == clipID }) {
            metrics["selectedClipIndex"] = .int(offset + 1)
            let clip = nleTimelineClips[offset]
            metrics["clipDurationFrames"] = .int(clip.timelineEndFrame - clip.timelineStartFrame)
        } else {
            metrics["selectedClipIndex"] = .int(0)
        }
        return metrics
    }

    /// Which export the app is presenting or has prepared, and how many prepared
    /// files exist on disk. Exports finish in the system Files picker, so this is
    /// the last app-side state before the hand-off.
    private func helpCaptureExportState() -> (String, Int) {
        let exists = { (url: URL?) -> Bool in url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
        var kind = ""
        var count = 0
        if isSRTExportPresented { kind = "srt" }
        if isWebVTTExportPresented { kind = "vtt" }
        if isSubtitleVideoExportPickerPresented || isSubtitleVideoExportInProgress { kind = "mov" }
        if exists(subtitleVideoExportPreparedURL) { kind = "mov"; count += 1 }
        if isFCPXMLExportPickerPresented || !fcpxmlExportPreparedExportURLs.isEmpty { kind = "fcpxml" }
        count += fcpxmlExportPreparedExportURLs.filter(exists).count
        if isLumaExportPickerPresented || !lumaPreparedExportURLs.isEmpty { kind = "luma" }
        count += lumaPreparedExportURLs.filter(exists).count
        if isTaptionProjectExportPickerPresented || exists(taptionProjectExportPreparedURL) { kind = "finalier" }
        if exists(taptionProjectExportPreparedURL) { count += 1 }
        return (kind, count)
    }
}
#endif
