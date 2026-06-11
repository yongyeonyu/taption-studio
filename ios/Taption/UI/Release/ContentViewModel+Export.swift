import Foundation
import Combine
import AVFoundation
import UniformTypeIdentifiers
import UIKit

// MARK: - Export Related Structures



// MARK: - Export Extension
extension ContentViewModel {
    func requestSRTExport() {
        pendingSRTSavePurpose = .regular
        
        if !monetizationState.removesAds && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            let defaults = UserDefaults.standard
            let currentCount = defaults.integer(forKey: "taption_cumulative_save_count") + 1
            defaults.set(currentCount, forKey: "taption_cumulative_save_count")
            
            let nextTarget = defaults.integer(forKey: "taption_next_ad_save_target")
            if nextTarget == 0 {
                let firstTarget = Int.random(in: 4...6)
                defaults.set(firstTarget, forKey: "taption_next_ad_save_target")
            }
        }
        
        let adDecision = srtExportAdDecision
        
        if adDecision.shouldShowAd && !monetizationState.removesAds && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            let defaults = UserDefaults.standard
            let currentCount = defaults.integer(forKey: "taption_cumulative_save_count")
            let interval = Int.random(in: 4...6)
            defaults.set(currentCount + interval, forKey: "taption_next_ad_save_target")
        }
        
        let adRequest = AdMobAdUnitCatalog.request(for: adDecision, context: "srt_export")
        let currentFilename = activeSRTSaveFilename
        let saveAsFilename = SRTExport.nextSaveAsFilename(for: activeSRTSaveURL)
        let voiceScriptExportItems = voiceScriptState.recordingExportItems(
            for: subtitles,
            baseName: voiceScriptSaveBaseName
        )
        srtExportStatusBeforeRequest = statusMessage
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        logAutomation(
            "srt_export_requested",
            fields: [
                "subtitle_count": .int(subtitles.count),
                "ad_placement": .string(adDecision.placement.rawValue),
                "purchase_state": .string(adDecision.purchaseState),
                "ad_required": .bool(adDecision.shouldShowAd),
                "ad_format": .string(adDecision.format.rawValue),
                "required_watch_seconds": .int(adDecision.requiredWatchSeconds ?? 0),
                "voice_script_recording_count": .int(voiceScriptExportItems.count),
                "status": .string("ready")
            ]
        )
        if !voiceScriptExportItems.isEmpty {
            logAutomation(
                "voice_script_export_plan_ready",
                fields: [
                    "recording_count": .int(voiceScriptExportItems.count),
                    "base_name": .string(voiceScriptSaveBaseName),
                    "first_output_filename": .string(voiceScriptExportItems.first?.outputFileName ?? ""),
                    "last_output_filename": .string(voiceScriptExportItems.last?.outputFileName ?? ""),
                    "status": .string("ok")
                ]
            )
        }

        pendingSRTExportAdRequest = adRequest
        guard adRequest.shouldShowAd else {
            routeConfirmedSRTSave(.save)
            return
        }

        srtExportAdGatePresentation = ExportAdGatePresentation.presentation(
            for: adRequest,
            changedSubtitleCount: unsavedSubtitleChanges.changedSegmentCount,
            textChangeCount: unsavedSubtitleChanges.textChangedIDs.count,
            timingChangeCount: unsavedSubtitleChanges.timingChangedIDs.count,
            currentFilename: currentFilename,
            saveAsFilename: saveAsFilename
        )
        statusMessage = AppUIStrings.srtExportAdGateReadyMessage

        preloadAdIfNeeded(adRequest)
    }



    func routeConfirmedSRTSave(_ action: SRTSaveAction) {
        pendingSRTSaveAction = action
        if shouldPromptForSpeakerTaggedSRTSave {
            subtitleSpeakerSavePrompt = SubtitleSpeakerSavePromptState(
                suggestedMode: configuredSRTSaveFormat,
                targetFilename: action == .save
                    ? activeSRTSaveFilename
                    : SRTExport.nextSaveAsFilename(for: activeSRTSaveURL)
            )
            return
        }

        performConfirmedSRTSave(
            action,
            saveFormat: canUseSpeakerColorTaggedSRT ? configuredSRTSaveFormat : .plain
        )
    }

    private var shouldPromptForSpeakerTaggedSRTSave: Bool {
        canUseSpeakerColorTaggedSRT && hasSpeakerAssignedSubtitles
    }

    func confirmSpeakerTaggedSRTSave(useSpeakerColors: Bool) {
        guard let action = pendingSRTSaveAction else { return }
        let selectedFormat: SRTSpeakerColorMode = useSpeakerColors ? .speakerColorTags : .plain
        subtitleSpeakerSavePrompt = nil
        performConfirmedSRTSave(action, saveFormat: selectedFormat)
    }

    func cancelSpeakerTaggedSRTSavePrompt() {
        subtitleSpeakerSavePrompt = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        if let previousStatus = srtExportStatusBeforeRequest {
            statusMessage = previousStatus
        } else {
            statusMessage = AppUIStrings.srtExportAdGateCancelledMessage
        }
    }

    private func performConfirmedSRTSave(
        _ action: SRTSaveAction,
        saveFormat: SRTSpeakerColorMode
    ) {
        pendingSRTSaveFormat = saveFormat
        switch action {
        case .save:
            if saveLoadedAISSProjectFinalTrackIfNeeded() {
                return
            }
            if saveSelectedSRTIfNeeded() {
                return
            }
            presentSRTExporter(
                defaultFilename: SRTExport.defaultFilename(for: activeSRTSaveURL),
                action: action
            )
        case .saveAs:
            presentSRTExporter(
                defaultFilename: SRTExport.nextSaveAsFilename(for: activeSRTSaveURL),
                action: action
            )
        }
    }

    private func presentSRTExporter(defaultFilename: String, action: SRTSaveAction) {
        pendingSRTSaveAction = action
        srtExportFilename = defaultFilename
        statusMessage = AppUIStrings.srtExportRequestedMessage
        isSRTExportPresented = true
    }


    func handleSRTExportCompletion(_ result: Result<URL, Error>) {
        if pendingSRTSavePurpose == .finalCutProjectSidecar {
            handleFCPXMLSidecarSRTCompletion(result)
            return
        }

        switch result {
        case .success(let url):
            syncSubtitleMetadataSidecarIfPossible(
                to: url,
                mode: "file_exporter"
            )
            completeSRTSaveSuccess(to: url, mode: "file_exporter")
        case .failure(let error):
            completeSRTSaveFailure(error, mode: "file_exporter")
        }
    }



    func togglePlayback() {
        guard player != nil else { return }
        if isPlaying {
            playbackController.pause()
        } else {
            selectedSubtitleID = nil
            playbackController.play()
        }
        setPlaybackActive(playbackController.isPlaying)
        logAutomation("video_playback_toggled", fields: ["is_playing": .bool(isPlaying)])
    }

    func toggleSelectedSubtitleLoopPlayback() {
        guard player != nil else { return }
        guard let segment = selectedSubtitleLoopTargetSegment else {
            statusMessage = AppUIStrings.timelineTrackpadSegmentLoopUnavailableMessage
            logAutomation(
                "selected_subtitle_loop_toggled",
                fields: [
                    "status": .string("unavailable"),
                    "reason": .string("no_selected_subtitle")
                ]
            )
            return
        }

        if isSelectedSubtitleLoopPlaybackActive,
           selectedSubtitleLoopSegmentID == segment.id {
            clearSelectedSubtitleLoopPlayback(pausePlayback: false, logReason: "manual_stop")
            return
        }

        selectedSubtitleID = segment.id
        selectedSubtitleLoopSegmentID = segment.id
        selectedSubtitleLoopTimeRange = segment.start...segment.end
        isSelectedSubtitleLoopPlaybackActive = true
        seek(
            toFrame: FrameClockSync.frame(for: segment.start, fps: videoState.fps),
            exact: true,
            clearsSelection: false
        )
        playbackController.play()
        setPlaybackActive(playbackController.isPlaying)
        statusMessage = AppUIStrings.timelineTrackpadSegmentLoopStartedMessage
        logAutomation(
            "selected_subtitle_loop_toggled",
            fields: [
                "status": .string("started"),
                "segment_id": .string(segment.id.uuidString),
                "index": .int(segment.index),
                "start_sec": .double(segment.start),
                "end_sec": .double(segment.end)
            ]
        )
    }

    func pausePlaybackForTimelineInteraction() {
        guard isPlaying else { return }
        playbackController.pause()
        setPlaybackActive(playbackController.isPlaying)
        logAutomation(
            "video_playback_paused_for_timeline_interaction",
            fields: ["display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS())]
        )
    }

    func seekZero() {
        seek(to: 0, exact: true)
        logAutomation("video_seek_zero", fields: ["target_sec": .double(0)])
    }

    func scrubWaveform(toFrame frame: Int, finished: Bool, timelineIsExpanded: Bool = false) {
        guard editableTimelineTotalFrames > 0 else { return }
        let rawFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        let targetFrame = snapPlayheadFrameToVAD(rawFrame, timelineIsExpanded: timelineIsExpanded)
        guard targetFrame != videoState.currentFrame || finished else { return }
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        selectedSubtitleID = nil
        previewTimelinePosition(toFrame: targetFrame)
        let now = ProcessInfo.processInfo.systemUptime
        let interval = timelineIsExpanded
            ? TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
                videoDuration: videoState.durationFrameTime,
                isTimelineExpanded: timelineIsExpanded
            )
            : 0
        guard waveformSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval
        ) else {
            return
        }
        seek(toFrame: targetFrame, exact: finished)
        if finished {
            logAutomation(
                "timeline_waveform_scrubbed",
                fields: ["target_frame": .int(targetFrame)]
            )
        }
    }

    func focusTimelineNavigation(atFrame frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            return
        }

        guard let focusedSubtitle = subtitles.first(where: { $0.id == focusedSubtitleID && !$0.isGap }) else {
            selectedSubtitleID = focusedSubtitleID
            return
        }

        let segmentStartFrame = FrameClockSync.segmentFrameRange(
            for: focusedSubtitle,
            fps: videoState.normalizedFPS
        ).lowerBound

        if selectedSubtitleID != focusedSubtitleID || videoState.currentFrame != segmentStartFrame {
            selectSubtitleAndSyncPlayback(focusedSubtitleID)
            return
        }

        selectedSubtitleID = focusedSubtitleID
    }

    // 삭제 금지: 터치위젯 자막 스크롤에서는 선택 상태만 갱신하고 재생 프레임은 유지해
    // 플레이해드를 가운데 기준으로 고정한다.
    func focusTimelineNavigationWithSelectionOnly(atFrame frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            if voiceScriptState.isActive {
                voiceScriptState.selectedSegmentID = nil
            }
            return
        }

        selectedSubtitleID = focusedSubtitleID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = focusedSubtitleID
        }
    }

    func scrubTimelineNavigation(
        toFrame frame: Int,
        finished: Bool,
        timelineIsExpanded: Bool = false,
        avoidEdgeSubtitleSelection: Bool = false,
        isTrackpadPlayheadScrub: Bool = false
    ) {
        guard editableTimelineTotalFrames > 0 else { return }
        let rawFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        if isTrackpadPlayheadScrub {
            isPlayheadSnapped = false
        }
        let targetFrame = isTrackpadPlayheadScrub ? rawFrame : snapPlayheadFrameToVAD(rawFrame, timelineIsExpanded: timelineIsExpanded)
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        previewTimelinePosition(toFrame: targetFrame)

        let now = ProcessInfo.processInfo.systemUptime
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: videoState.durationFrameTime,
            isTimelineExpanded: timelineIsExpanded
        )
        let shouldSeek = timelineNavigationSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval
        )
        if shouldSeek {
            seek(toFrame: targetFrame, exact: finished, clearsSelection: false)
        }
        syncTimelineNavigationSelection(
            targetFrame: targetFrame,
            allowEdgeFallback: !avoidEdgeSubtitleSelection
        )
        if finished {
            logAutomation(
                "timeline_navigation_scrubbed",
                fields: ["target_frame": .int(targetFrame)]
            )
        }
    }

    func preloadLocalFixturesIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" else { return }

        var preloadURLs: [URL] = []
        if selectedVideoURL == nil, let path = env["AISS_PRELOAD_VIDEO_PATH"], !path.isEmpty {
            preloadURLs.append(URL(fileURLWithPath: path))
        }
        if selectedSrtURL == nil, let path = env["AISS_PRELOAD_SRT_PATH"], !path.isEmpty {
            preloadURLs.append(URL(fileURLWithPath: path))
        }
        guard !preloadURLs.isEmpty else { return }

        let expandedURLs = PairedFileResolver.expandedImportURLs(for: preloadURLs)
        logAutomation(
            "fixture_preload_resolved",
            fields: [
                "selected_count": .int(preloadURLs.count),
                "resolved_count": .int(expandedURLs.count)
            ]
        )
        handleImportedFiles(expandedURLs)
        applyForcedGlobalCanvasOverlapIfNeeded()
        applyForcedUnsavedChangeMarkersForSnapshotIfNeeded()
        createPreloadedVoiceInputPlaceholderIfNeeded()
        requestForcedSeekToFirstSubtitleIfNeeded()
        requestForcedVideoWithSubtitlesExportIfNeeded()
        requestForcedFCPXMLExportIfNeeded()
    }


    func requestForcedSRTExportAdGateIfNeeded() {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SRT_EXPORT_AD_GATE"] == "1",
              !didForceSRTExportAdGate else {
            return
        }
        didForceSRTExportAdGate = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.requestSRTExport()
            self.requestForcedSRTExportAdActionIfNeeded()
        }
    }

    private func requestForcedSRTExportAdActionIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard let action = env["AISS_FORCE_SRT_EXPORT_AD_ACTION"]?.lowercased(),
              !didForceSRTExportAdAction else {
            return
        }

        guard srtExportAdGatePresentation != nil else {
            guard attempt < 20 else {
                logAutomation(
                    "srt_export_ad_gate_forced_action",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "action": .string(action)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.requestForcedSRTExportAdActionIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceSRTExportAdAction = true
        logAutomation(
            "srt_export_ad_gate_forced_action",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt),
                "action": .string(action)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            switch action {
            case "save":
                self.continueSRTExportAfterAdGate()
            case "save_as", "saveas":
                self.continueSRTSaveAsAfterAdGate()
            case "cancel":
                self.cancelSRTExportAdGate()
            default:
                self.didForceSRTExportAdAction = false
                self.logAutomation(
                    "srt_export_ad_gate_forced_action",
                    fields: [
                        "status": .string("unsupported"),
                        "attempt": .int(attempt),
                        "action": .string(action)
                    ]
                )
            }
        }
    }

    private func requestForcedVideoWithSubtitlesExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT"] == "1",
              !didForceVideoWithSubtitlesExport else {
            return
        }

        let canExport = burnedSubtitleVideoExportSource != nil &&
            correctedSubtitlesForCurrentFPS().contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        guard canExport else {
            guard attempt < 20 else {
                logAutomation(
                    "video_with_subtitles_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedVideoWithSubtitlesExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceVideoWithSubtitlesExport = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.requestVideoWithSubtitlesExport(styleSettings: self.subtitleStyleSettings)
        }
    }

    private func requestForcedFCPXMLExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard let rawMode = env["AISS_FORCE_FCPXML_EXPORT"]?.lowercased(),
              !rawMode.isEmpty,
              !didForceFCPXMLExport else {
            return
        }

        let videoMode: FinalCutProjectExportVideoMode
        switch rawMode {
        case "1", "include_video", "includevideo", "video":
            videoMode = .ipad
        case "exclude_video", "excludevideo", "subtitle_only", "subtitles_only":
            videoMode = .excludeVideo
        default:
            logAutomation(
                "fcpxml_export_forced",
                fields: [
                    "status": .string("unsupported"),
                    "mode": .string(rawMode)
                ]
            )
            return
        }

        let hasExportableVideo = selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil
        let hasExportableSubtitle = correctedSubtitlesForCurrentFPS().contains {
            !$0.isGap && !$0.text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty
        }
        guard hasExportableVideo, hasExportableSubtitle else {
            guard attempt < 20 else {
                logAutomation(
                    "fcpxml_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "mode": .string(rawMode)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedFCPXMLExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceFCPXMLExport = true
        logAutomation(
            "fcpxml_export_forced",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt),
                "mode": .string(videoMode.rawValue)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.requestFCPXMLExport(videoMode: videoMode)
        }
    }

    func copyForcedPreparedExportIfNeeded(sourceURL: URL, operation: SubtitleVideoExportProgressOperation) {
        guard let rawPath = ProcessInfo.processInfo.environment["AISS_FORCE_EXPORT_COPY_PATH"],
              !rawPath.isEmpty else {
            return
        }

        let destinationURL = URL(fileURLWithPath: rawPath)
        do {
            let parentURL = destinationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            logAutomation(
                "forced_export_copied",
                fields: [
                    "status": .string("ok"),
                    "operation": .string(exportProgressOperationName(operation)),
                    "filename": .string(destinationURL.lastPathComponent)
                ]
            )
        } catch {
            logAutomation(
                "forced_export_copied",
                fields: [
                    "status": .string("error"),
                    "operation": .string(exportProgressOperationName(operation)),
                    "filename": .string(destinationURL.lastPathComponent),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func exportProgressOperationName(_ operation: SubtitleVideoExportProgressOperation?) -> String {
        switch operation {
        case .subtitleOnly:
            return "subtitle_only"
        case .videoWithSubtitles:
            return "video_with_subtitles"
        case .fcpxmlIncludeVideo:
            return "fcpxml_include_video"
        case .none:
            return "unknown"
        }
    }


        func resolveFinalCutProjectExportVideo() async -> FinalCutProjectExportVideo? {
            guard let fallbackVideo = fallbackFinalCutProjectExportVideo else {
                return nil
            }
            guard let selectedVideoURL = fallbackVideo.fileURL else {
                return fallbackVideo
            }
    
            return await FinalCutProjectExport.resolvedVideo(
                fileURL: selectedVideoURL,
                displayName: subtitleVideoExportSourceDisplayName,
                fallbackDuration: fallbackVideo.duration,
                fallbackFPS: fallbackVideo.fps,
                fallbackWidth: fallbackVideo.width,
                fallbackHeight: fallbackVideo.height,
                fallbackSourceTimecode: fallbackVideo.sourceTimecode
            )
        }
    
        var subtitleVideoExportBaseName: String {
            let candidates: [String] = [
                selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
                videoState.sourceName.isEmpty
                    ? ""
                    : URL(fileURLWithPath: videoState.sourceName).deletingPathExtension().lastPathComponent,
                selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
                projectEditableFinalTrackURL?.deletingPathExtension().lastPathComponent ?? "",
                loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
                "subtitle_video"
            ]
            for candidate in candidates {
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
            return "subtitle_video"
        }
    
        var activeSRTSaveFilename: String {
            let filename = activeSRTSaveURL?.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return filename.isEmpty ? AppUIStrings.exportAdGateCurrentFileFallback : filename
        }
    
        var effectiveSRTSaveFormat: SRTSpeakerColorMode {
            pendingSRTSaveFormat ?? configuredSRTSaveFormat
        }
    
        var configuredSRTSaveFormat: SRTSpeakerColorMode {
            switch editorInterfaceSettings.subtitleSaveFormat {
            case .plain:
                return .plain
            case .speakerColorTags:
                return .speakerColorTags
            }
        }
    
        var hasSpeakerAssignedSubtitles: Bool {
            correctedSubtitlesForCurrentFPS().contains { segment in
                if SpeakerPresentation.normalizedID(segment.speaker) != nil {
                    return true
                }
                return segment.speakerLineAssignments?.contains(where: {
                    SpeakerPresentation.normalizedID($0) != nil
                }) == true
            }
        }
    
        var canUseSpeakerColorTaggedSRT: Bool {
            monetizationState.removesAds
        }
    
        func srtExportContent(for saveFormat: SRTSpeakerColorMode) -> String {
            SRTExport.contents(
                for: correctedSubtitlesForCurrentFPS(),
                speakerColorMode: saveFormat,
                styleSettings: subtitleStyleSettings.normalized
            )
        }
    
        var voiceScriptSaveBaseName: String {
            let candidates: [String] = [
                selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
                selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
                projectEditableFinalTrackURL?.deletingPathExtension().lastPathComponent ?? "",
                "voice"
            ]
            for candidate in candidates {
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
            return "voice"
        }
    
        private var subtitleAutosaveDisplayStem: String {
            let candidates: [String] = [
                loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
                projectEditableFinalTrackURL?.deletingPathExtension().lastPathComponent ?? "",
                selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
                selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
                videoState.sourceName.isEmpty ? "" : URL(fileURLWithPath: videoState.sourceName).deletingPathExtension().lastPathComponent,
                "untitled"
            ]
            for candidate in candidates {
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
            return "untitled"
        }
    
        var subtitleAutosaveSourceDisplayName: String {
            if let override = subtitleAutosaveRecoverySourceDisplayNameOverride {
                return override
            }
            if let projectURL = loadedAISSProjectURL {
                return projectURL.lastPathComponent
            }
            if let srtURL = activeSRTSaveURL {
                return srtURL.lastPathComponent
            }
            if let videoURL = selectedVideoURL {
                return videoURL.lastPathComponent
            }
            if !videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return videoState.sourceName
            }
            return "Untitled subtitles"
        }
    
        var subtitleAutosaveContext: SubtitleAutosaveBackupContext {
            if let override = subtitleAutosaveRecoveryContextOverride {
                return override
            }
            let photoLibraryIdentity = selectedPhotoLibraryVideoIdentifier.map { "photo_library:\($0)" }
            let rawIdentity = loadedAISSProjectURL?.standardizedFileURL.path
                ?? projectEditableFinalTrackURL?.standardizedFileURL.path
                ?? selectedSrtURL?.standardizedFileURL.path
                ?? selectedVideoURL?.standardizedFileURL.path
                ?? photoLibraryIdentity
                ?? "untitled"
            return SubtitleAutosaveBackupContext(
                displayStem: subtitleAutosaveDisplayStem,
                rawIdentity: rawIdentity
            )
        }
    
        var purchaseStateLabel: String {
            switch monetizationState.plan {
            case .free:
                return AppUIStrings.purchaseStateFreeTitle
            case .removeAds:
                return AppUIStrings.purchaseStateRemoveAdsTitle
            }
        }
    
        var srtExportAdDecision: MonetizationAdDecision {
            let baseDecision = MonetizationPolicy.decision(for: .srtExport, state: monetizationState)
            if monetizationState.removesAds || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                return baseDecision
            }
            
            let defaults = UserDefaults.standard
            let saveCount = defaults.integer(forKey: "taption_cumulative_save_count")
            let nextTarget = defaults.integer(forKey: "taption_next_ad_save_target")
            
            if nextTarget == 0 {
                return MonetizationAdDecision(
                    placement: .srtExport,
                    purchaseState: monetizationState.purchaseStateForLogging,
                    shouldShowAd: false,
                    format: .none,
                    requiredWatchSeconds: nil,
                    reason: "random_ad_target_uninitialized"
                )
            }
            
            let shouldShow = saveCount >= nextTarget
            return MonetizationAdDecision(
                placement: .srtExport,
                purchaseState: monetizationState.purchaseStateForLogging,
                shouldShowAd: shouldShow,
                format: shouldShow ? .shortInterstitial : .none,
                requiredWatchSeconds: shouldShow ? MonetizationAdFormat.shortInterstitial.requiredWatchSeconds : nil,
                reason: shouldShow ? "random_ad_target_reached" : "random_ad_target_not_reached"
            )
        }
    
        var homeBannerAdPresentation: HomeBannerAdPresentation {
            HomeBannerAdPresentation.presentation(for: monetizationState)
        }
    
        var importPickerAllowedContentTypes: [UTType] {
            switch importPickerMode {
            case .files:
                return openFileTypes
            case .companionFolder:
                return companionAccessFileTypes
            case .lumaProject:
                return LumaProjectExport.supportedImportTypes
            }
        }
    
        var importPickerAllowsMultipleSelection: Bool {
            importPickerMode == .files
        }
    
        var isCompanionFolderPickerPresented: Bool {
            isCompanionAccessPickerPresented
        }
    
        var companionAccessInitialDirectoryURL: URL? {
            companionImportSession.companionAccessInitialDirectoryURL
        }
    

        func saveLoadedAISSProjectFinalTrackIfNeeded() -> Bool {
            guard loadedAISSProjectURL != nil || projectEditableFinalTrackURL != nil else {
                return false
            }
    
            let trackURL = projectEditableFinalTrackURL ?? selectedSrtURL
            let didAccess = trackURL?.startAccessingSecurityScopedResource() ?? false
            defer {
                if didAccess {
                    trackURL?.stopAccessingSecurityScopedResource()
                }
            }
    
            do {
                let result = try AISSProjectFinalTrackSaver.saveFinalTrack(
                    subtitles: subtitles,
                    to: trackURL,
                    speakerColorMode: effectiveSRTSaveFormat,
                    styleSettings: subtitleStyleSettings.normalized,
                    preserving: projectReferenceTracks
                )
                syncSubtitleMetadataSidecarIfPossible(
                    to: result.trackURL,
                    mode: "project_final_track"
                )
                isSRTExportPresented = false
                srtExportStatusBeforeRequest = nil
                pendingSRTSaveAction = nil
                pendingSRTSaveFormat = nil
                subtitleSpeakerSavePrompt = nil
                removeAutosaveBackupIfPossible(reason: .explicitSave)
                clearSubtitleAutosaveRecoveryOverride()
                resetSubtitleSaveBaseline()
                statusMessage = AppUIStrings.projectFinalTrackSavedMessage(result.trackURL.lastPathComponent)
                let saveAction = SRTSaveAction.save
                logAutomation(
                    "aiss_project_final_srt_saved",
                    fields: [
                        "project_filename": .string(loadedAISSProjectURL.map(AutomationLogger.pathTail) ?? ""),
                        "filename": .string(AutomationLogger.pathTail(result.trackURL)),
                        "subtitle_count": .int(result.subtitleCount),
                        "reference_track_count": .int(result.referenceTrackCount),
                        "save_action": .string(saveAction.rawValue),
                        "status": .string("ok")
                    ]
                )
                exportVoiceScriptRecordingsIfNeeded(
                    afterSavingSRTTo: result.trackURL,
                    saveAction: saveAction,
                    saveMode: "project_final_track"
                )
            } catch {
                isSRTExportPresented = false
                srtExportStatusBeforeRequest = nil
                pendingSRTSaveAction = nil
                pendingSRTSaveFormat = nil
                subtitleSpeakerSavePrompt = nil
                statusMessage = AppUIStrings.projectFinalTrackSaveFailed(error.localizedDescription)
                logAutomation(
                    "aiss_project_final_srt_save_failed",
                    fields: [
                        "project_filename": .string(loadedAISSProjectURL.map(AutomationLogger.pathTail) ?? ""),
                        "filename": .string(trackURL.map(AutomationLogger.pathTail) ?? ""),
                        "subtitle_count": .int(subtitles.count),
                        "reference_track_count": .int(projectReferenceTracks.count),
                        "save_action": .string(SRTSaveAction.save.rawValue),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
            return true
        }
    
        @discardableResult
        func saveSelectedSRTIfNeeded() -> Bool {
            guard loadedAISSProjectURL == nil,
                  projectEditableFinalTrackURL == nil,
                  let selectedSrtURL else {
                return false
            }
    
            let didAccess = selectedSrtURL.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    selectedSrtURL.stopAccessingSecurityScopedResource()
                }
            }
    
            do {
                try srtExportContent(for: effectiveSRTSaveFormat).write(to: selectedSrtURL, atomically: true, encoding: .utf8)
                syncSubtitleMetadataSidecarIfPossible(
                    to: selectedSrtURL,
                    mode: "direct"
                )
                isSRTExportPresented = false
                completeSRTSaveSuccess(to: selectedSrtURL, mode: "direct")
            } catch {
                isSRTExportPresented = false
                completeSRTSaveFailure(error, mode: "direct")
            }
            return true
        }
    
        func completeSRTSaveSuccess(to url: URL, mode: String) {
            let saveAction = pendingSRTSaveAction ?? .save
            statusMessage = AppUIStrings.srtExportCompletedMessage(url.lastPathComponent)
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            removeAutosaveBackupIfPossible(reason: .explicitSave)
            clearSubtitleAutosaveRecoveryOverride()
            resetSubtitleSaveBaseline()
            logAutomation(
                "srt_export_completed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "subtitle_count": .int(subtitles.count),
                    "save_action": .string(saveAction.rawValue),
                    "save_mode": .string(mode),
                    "status": .string("ok")
                ]
            )
            exportVoiceScriptRecordingsIfNeeded(
                afterSavingSRTTo: url,
                saveAction: saveAction,
                saveMode: mode
            )
        }
    
        private func exportVoiceScriptRecordingsIfNeeded(
            afterSavingSRTTo srtURL: URL,
            saveAction: SRTSaveAction,
            saveMode: String
        ) {
            let plannedItems = voiceScriptState.recordingExportItems(
                for: subtitles,
                baseName: voiceScriptSaveBaseName
            )
            guard !plannedItems.isEmpty else { return }
    
            let parentDirectoryURL = srtURL.deletingLastPathComponent()
            let state = voiceScriptState
            let currentSubtitles = subtitles
            let baseName = voiceScriptSaveBaseName
            let recordedPlannedCount = plannedItems.count
            let saveActionValue = saveAction.rawValue
            let saveModeValue = saveMode
            let shouldLog = !previewMode
            let logger = automationLogger
    
            Task.detached(priority: .utility) {
                do {
                    let result = try await state.exportRecordings(
                        for: currentSubtitles,
                        baseName: baseName,
                        to: parentDirectoryURL
                    )
                    await MainActor.run {
                        if shouldLog {
                            logger(
                                "voice_script_recordings_exported",
                                [
                                    "save_action": .string(saveActionValue),
                                    "save_mode": .string(saveModeValue),
                                    "recording_count": .int(result.files.count),
                                    "skipped_missing_file_count": .int(result.skippedMissingFileCount),
                                    "output_directory": .string(AutomationLogger.pathTail(result.outputDirectoryURL)),
                                    "first_output_filename": .string(result.files.first?.outputURL.lastPathComponent ?? ""),
                                    "last_output_filename": .string(result.files.last?.outputURL.lastPathComponent ?? ""),
                                    "mixdown_output_filename": .string(result.mixdownOutputURL?.lastPathComponent ?? ""),
                                    "mixdown_exported": .bool(result.mixdownOutputURL != nil),
                                    "status": .string("ok")
                                ]
                            )
                        }
                    }
                } catch VoiceScriptRecordingExportError.noRecordings {
                    await MainActor.run {
                        if shouldLog {
                            logger(
                                "voice_script_recordings_export_skipped",
                                [
                                    "save_action": .string(saveActionValue),
                                    "save_mode": .string(saveModeValue),
                                    "reason": .string("no_recordings"),
                                    "status": .string("skipped")
                                ]
                            )
                        }
                    }
                } catch VoiceScriptRecordingExportError.emptyExport {
                    await MainActor.run {
                        if shouldLog {
                            logger(
                                "voice_script_recordings_export_skipped",
                                [
                                    "save_action": .string(saveActionValue),
                                    "save_mode": .string(saveModeValue),
                                    "planned_count": .int(recordedPlannedCount),
                                    "reason": .string("all_missing_temp_files"),
                                    "status": .string("skipped")
                                ]
                            )
                        }
                    }
                } catch {
                    await MainActor.run {
                        if shouldLog {
                            logger(
                                "voice_script_recordings_export_failed",
                                [
                                    "save_action": .string(saveActionValue),
                                    "save_mode": .string(saveModeValue),
                                    "planned_count": .int(recordedPlannedCount),
                                    "reason": .string(error.localizedDescription),
                                    "status": .string("error")
                                ]
                            )
                        }
                    }
                }
            }
        }
    
        func completeSRTSaveFailure(_ error: Error, mode: String) {
            let saveAction = pendingSRTSaveAction?.rawValue ?? SRTSaveAction.save.rawValue
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                if let previousStatus = srtExportStatusBeforeRequest {
                    statusMessage = previousStatus
                }
                srtExportStatusBeforeRequest = nil
                pendingSRTSaveAction = nil
                pendingSRTSaveFormat = nil
                subtitleSpeakerSavePrompt = nil
                logAutomation(
                    "srt_export_cancelled",
                    fields: [
                        "subtitle_count": .int(subtitles.count),
                        "save_action": .string(saveAction),
                        "save_mode": .string(mode),
                        "status": .string("cancelled")
                    ]
                )
                return
            }
    
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            statusMessage = AppUIStrings.srtExportFailed(error.localizedDescription)
            logAutomation(
                "srt_export_failed",
                fields: [
                    "subtitle_count": .int(subtitles.count),
                    "save_action": .string(saveAction),
                    "save_mode": .string(mode),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    
        private func snapPlayheadFrameToVAD(_ frame: Int, timelineIsExpanded: Bool) -> Int {
            guard editorInterfaceSettings.enableMagnetSnapping else {
                isPlayheadSnapped = false
                return frame
            }
            let fps = videoState.totalFrames > 0 ? videoState.normalizedFPS : 30
            let baseThreshold: Int
            if timelineIsExpanded {
                baseThreshold = max(6, Int((FrameClockSync.normalizeFPS(fps) * 0.098).rounded()))
            } else {
                let totalFrames = Double(max(editableTimelineTotalFrames, 1))
                baseThreshold = max(6, min(30, Int((totalFrames / 100.0).rounded())))
            }
            let threshold = max(1, Int((Double(baseThreshold) * 1.1 / 3.0).rounded()))
            
            var bestSnapFrame = frame
            var bestDistance = Int.max
            
            for range in waveformSpeechRanges {
                let startFrame = FrameClockSync.frame(for: range.start, fps: fps, mode: .nearest)
                let endFrame = FrameClockSync.frame(for: range.end, fps: fps, mode: .nearest)
                
                let distToStart = abs(frame - startFrame)
                if distToStart <= threshold && distToStart < bestDistance {
                    bestSnapFrame = startFrame
                    bestDistance = distToStart
                }
                
                let distToEnd = abs(frame - endFrame)
                if distToEnd <= threshold && distToEnd < bestDistance {
                    bestSnapFrame = endFrame
                    bestDistance = distToEnd
                }
            }
            
            for sub in subtitles {
                let startFrame = FrameClockSync.frame(for: sub.start, fps: fps, mode: .nearest)
                let endFrame = FrameClockSync.frame(for: sub.end, fps: fps, mode: .nearest)
                
                let distToStart = abs(frame - startFrame)
                if distToStart <= threshold && distToStart < bestDistance {
                    bestSnapFrame = startFrame
                    bestDistance = distToStart
                }
                
                let distToEnd = abs(frame - endFrame)
                if distToEnd <= threshold && distToEnd < bestDistance {
                    bestSnapFrame = endFrame
                    bestDistance = distToEnd
                }
            }
            
            if bestSnapFrame != frame && bestSnapFrame != videoState.currentFrame {
                DispatchQueue.main.async {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                }
            }
            
            isPlayheadSnapped = (bestSnapFrame != frame)
            return bestSnapFrame
        }

}
