import Foundation
import Combine
import AVFoundation
import UniformTypeIdentifiers
import UIKit

// MARK: - Export Related Structures



// MARK: - Export Extension
extension ContentViewModel {
    // The paid-upfront app has no ads: SRT save proceeds directly (in place /
    // into the project). There is no separate Save As affordance.
    func requestProjectSave() {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        guard explicitProjectSaveTask == nil else {
            logAutomation(
                "project_save_duplicate_ignored",
                fields: [
                    "reason": .string("save_already_in_progress"),
                    "status": .string("ignored")
                ]
            )
            return
        }
        pendingSRTSavePurpose = .regular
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

        // Imported desktop `.aissproj` sessions own only editable `final.srt`
        // on mobile. Route only that format through the guarded final-track
        // save even when media is attached. Native FCPXML projects still own
        // their complete package on every Save.
        if isImportedAISSProjectFinalTrackSession {
            routeConfirmedSRTSave(.save)
            return
        }

        // Native Taption Save owns the complete FCPXML project package when
        // media is loaded: FCPXML + canonical SRT + the assets directory.
        if isVideoLoaded {
            beginExplicitProjectSave(reason: "save_action")
            return
        }

        routeConfirmedSRTSave(.save)
    }

    /// Compatibility entry for the former SRT-named Save action. The visible
    /// Save button is a project save; subtitle-only sessions retain their
    /// existing direct-SRT fallback inside `performConfirmedSRTSave`.
    func requestSRTExport() {
        requestProjectSave()
    }

    /// Subtitle Style's explicit SRT export is not the project Save action.
    /// Always present a new subtitle-only destination even when a video/NLE
    /// project is loaded; this intentionally bypasses the FCPXML package path.
    func requestSubtitleSRTExport(requestSource: String = "subtitle_style") {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        pendingSRTSavePurpose = .regular
        srtExportStatusBeforeRequest = statusMessage
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        logAutomation(
            "srt_export_requested",
            fields: [
                "subtitle_count": .int(subtitles.count),
                "request_source": .string(requestSource),
                "status": .string("ready")
            ]
        )
        routeConfirmedSRTSave(
            .saveAs,
            suggestedFilename: exactLoadedMediaSRTFilename
        )
    }

    func requestWebVTTExport() {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        let sourceStem = exactLoadedMediaStem
            ?? activeSRTSaveURL?.deletingPathExtension().lastPathComponent
        webVTTExportFilename = sourceStem.map { "\($0).vtt" } ?? "edited_subtitles.vtt"
        isWebVTTExportPresented = true
        logAutomation(
            "webvtt_export_requested",
            fields: [
                "subtitle_count": .int(correctedSubtitlesForCurrentFPS().count),
                "filename": .string(webVTTExportFilename),
                "status": .string("ready")
            ]
        )
    }

    func handleWebVTTExportCompletion(_ result: Result<URL, Error>) {
        isWebVTTExportPresented = false
        switch result {
        case .success(let url):
            logAutomation(
                "webvtt_export_completed",
                fields: ["filename": .string(url.lastPathComponent), "status": .string("ok")]
            )
        case .failure(let error):
            logAutomation(
                "webvtt_export_completed",
                fields: ["reason": .string(error.localizedDescription), "status": .string("failed")]
            )
        }
    }

    var exactLoadedMediaStem: String? {
        guard isVideoLoaded else { return nil }
        return SRTExport.exactMediaStem(
            capturedDisplayName: primaryMediaDisplayName,
            selectedVideoURL: selectedVideoURL,
            primaryClipDisplayName: nleTimelineClips.first?.displayName,
            sourceName: videoState.sourceName
        )
    }

    var exactLoadedMediaSRTFilename: String? {
        exactLoadedMediaStem.map { "\($0).srt" }
    }

    func routeConfirmedSRTSave(
        _ action: SRTSaveAction,
        suggestedFilename: String? = nil
    ) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else {
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            return
        }
        pendingSRTSaveAction = action
        if shouldPromptForSpeakerTaggedSRTSave {
            subtitleSpeakerSavePrompt = SubtitleSpeakerSavePromptState(
                suggestedMode: configuredSRTSaveFormat,
                targetFilename: action == .save
                    ? activeSRTSaveFilename
                    : suggestedFilename
                        ?? SRTExport.nextSaveAsFilename(for: activeSRTSaveURL)
            )
            return
        }

        performConfirmedSRTSave(
            action,
            saveFormat: canUseSpeakerColorTaggedSRT ? configuredSRTSaveFormat : .plain,
            suggestedFilename: suggestedFilename
        )
    }

    private var shouldPromptForSpeakerTaggedSRTSave: Bool {
        canUseSpeakerColorTaggedSRT && hasSpeakerAssignedSubtitles
    }

    func confirmSpeakerTaggedSRTSave(useSpeakerColors: Bool) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else {
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            return
        }
        guard let action = pendingSRTSaveAction else { return }
        let selectedFormat: SRTSpeakerColorMode = useSpeakerColors ? .speakerColorTags : .plain
        let suggestedFilename = action == .saveAs
            ? subtitleSpeakerSavePrompt?.targetFilename
            : nil
        subtitleSpeakerSavePrompt = nil
        performConfirmedSRTSave(
            action,
            saveFormat: selectedFormat,
            suggestedFilename: suggestedFilename
        )
    }

    func cancelSpeakerTaggedSRTSavePrompt() {
        subtitleSpeakerSavePrompt = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        if let previousStatus = srtExportStatusBeforeRequest {
            statusMessage = previousStatus
        } else {
            statusMessage = AppUIStrings.srtExportCancelledMessage
        }
    }

    private func performConfirmedSRTSave(
        _ action: SRTSaveAction,
        saveFormat: SRTSpeakerColorMode,
        suggestedFilename: String? = nil
    ) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else {
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            return
        }
        pendingSRTSaveFormat = saveFormat
        switch action {
        case .save:
            if isImportedAISSProjectFinalTrackSession,
               saveLoadedAISSProjectFinalTrackIfNeeded() {
                return
            }
            // Native FCPXML is the default project format: a loaded video / NLE
            // project saves as `.fcpxml` (+ sidecar + `.srt`). Subtitle-only work
            // (no video) falls through to the unchanged SRT save chain.
            if isVideoLoaded {
                beginExplicitProjectSave(reason: "save_action")
                return
            }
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
                defaultFilename: suggestedFilename
                    ?? SRTExport.nextSaveAsFilename(for: activeSRTSaveURL),
                action: action
            )
        }
    }

    private var isImportedAISSProjectFinalTrackSession: Bool {
        loadedAISSProjectURL?.pathExtension.lowercased() == "aissproj"
    }

    private func beginExplicitProjectSave(reason: String) {
        guard explicitProjectSaveTask == nil else {
            logAutomation(
                "project_save_duplicate_ignored",
                fields: [
                    "reason": .string("save_already_in_progress"),
                    "status": .string("ignored")
                ]
            )
            return
        }
        statusMessage = AppUIStrings.localProjectSavingMessage
        refreshSubtitleLintForCurrentDocument(includeSemanticReview: true)
        explicitProjectSaveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.saveCurrentProjectAsFCPXMLForSaveAction(reason: reason)
            self.explicitProjectSaveTask = nil
        }
    }

    private func presentSRTExporter(defaultFilename: String, action: SRTSaveAction) {
        pendingSRTSaveAction = action
        srtExportFilename = defaultFilename
        statusMessage = AppUIStrings.srtExportRequestedMessage
        isSRTExportPresented = true
    }


    func handleSRTExportCompletion(_ result: Result<URL, Error>) {
        if case .success = result,
           blocksPersistenceForNLEClipReorder(silent: false) {
            isSRTExportPresented = false
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            return
        }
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
            return filename.isEmpty ? AppUIStrings.exportCurrentFileFallback : filename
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
            true
        }

        func srtExportContent(for saveFormat: SRTSpeakerColorMode) -> String {
            let corrected = correctedSubtitlesForCurrentFPS()
            if saveFormat == .plain, let bilingual = preparedBilingualSRT(for: corrected) {
                return bilingual
            }
            return SRTExport.contents(
                for: subtitlesApplyingPreparedBilingualTrack(corrected),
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
            // Recent-project / autosave display name = the PROJECT name, not the
            // raw video/SRT file name. Strip the extension so a media session
            // reads as "MyClip" instead of "MyClip.mp4"/"MyClip.srt" (owner 349),
            // matching how managed projects already display.
            if let projectURL = loadedAISSProjectURL {
                return projectURL.deletingPathExtension().lastPathComponent
            }
            if let srtURL = activeSRTSaveURL {
                return srtURL.deletingPathExtension().lastPathComponent
            }
            if let videoURL = selectedVideoURL {
                return videoURL.deletingPathExtension().lastPathComponent
            }
            if !videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return videoState.sourceName
            }
            return "Untitled subtitles"
        }

        var subtitleAutosaveContext: SubtitleAutosaveBackupContext {
            let photoLibraryIdentity = selectedPhotoLibraryVideoIdentifier.map { "photo_library:\($0)" }
            let mediaIdentity = selectedVideoURL?.standardizedFileURL.path ?? photoLibraryIdentity
            let subtitleIdentity = projectEditableFinalTrackURL?.standardizedFileURL.path
                ?? selectedSrtURL?.standardizedFileURL.path
            let rawIdentity: String
            if let projectPath = loadedAISSProjectURL?.standardizedFileURL.path {
                rawIdentity = projectPath
            } else if let subtitleIdentity, let mediaIdentity {
                rawIdentity = "subtitle:\(subtitleIdentity)|media:\(mediaIdentity)"
            } else {
                rawIdentity = subtitleIdentity
                    ?? mediaIdentity
                    ?? "untitled"
            }
            return SubtitleAutosaveBackupContext(
                displayStem: subtitleAutosaveDisplayStem,
                rawIdentity: rawIdentity
            )
        }

        var importPickerAllowedContentTypes: [UTType] {
            switch importPickerMode {
            case .files:
                return openFileTypes
            case .project:
                return projectFileTypes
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
            guard !blocksPersistenceForNLEClipReorder(silent: false) else {
                return true
            }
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
                    subtitles: subtitlesApplyingPreparedBilingualTrack(subtitles),
                    to: trackURL,
                    projectURL: loadedAISSProjectURL,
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
                resetSubtitleSaveBaseline()
                refreshPlaybackAfterExternalPresentation(reason: "aiss_project_final_track_save_success")
                statusMessage = AppUIStrings.projectFinalTrackSavedMessage(result.trackURL.lastPathComponent)
                let saveAction = SRTSaveAction.save
                logAutomation(
                    "aiss_project_final_srt_saved",
                    fields: [
                        "project_filename": .string(loadedAISSProjectURL.map(AutomationLogger.pathTail) ?? ""),
                        "filename": .string(AutomationLogger.pathTail(result.trackURL)),
                        "backup_filename": .string(result.backupURL.lastPathComponent),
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
                refreshPlaybackAfterExternalPresentation(reason: "aiss_project_final_track_save_failed")
                let saveError = error as? AISSProjectFinalTrackSaveError
                let recoveryAction = saveError.map(
                    AISSProjectFinalTrackSaver.recoveryAction(for:)
                ) ?? .fallbackToSRTExport
                let backupFilename: String = {
                    switch saveError {
                    case .some(.writeFailedRestored(_, let backupFilename)),
                         .some(.writeFailedAndRestoreFailed(_, let backupFilename)):
                        return backupFilename
                    case .some(.missingEditableFinalTrack),
                         .some(.backupFailed),
                         .none:
                        return ""
                    }
                }()
                // L-5: the reason was logged for machines only. The user saw
                // "backup restored" with no idea what went wrong. Interpolate
                // the short cause, never `localizedDescription`: that is the
                // full sentence these templates wrap, so it printed the whole
                // message twice with a doubled period.
                let statusReason = saveError?.statusReason ?? error.localizedDescription
                switch recoveryAction {
                case .reportRestoredBackup:
                    statusMessage = AppUIStrings.projectSubtitleBackupRestored(statusReason)
                case .fallbackToSRTExport:
                    presentSRTExporter(
                        defaultFilename: SRTExport.nextSaveAsFilename(for: trackURL),
                        action: .saveAs
                    )
                    statusMessage = saveError.map {
                        if case .backupFailed = $0 {
                            return AppUIStrings.projectSubtitleBackupFailed(statusReason)
                        }
                        return AppUIStrings.projectSubtitleSaveFailedExport(statusReason)
                    } ?? AppUIStrings.projectSubtitleSaveFailedExport(statusReason)
                }
                logAutomation(
                    "aiss_project_final_srt_save_failed",
                    fields: [
                        "project_filename": .string(loadedAISSProjectURL.map(AutomationLogger.pathTail) ?? ""),
                        "filename": .string(trackURL.map(AutomationLogger.pathTail) ?? ""),
                        "backup_filename": .string(backupFilename),
                        "subtitle_count": .int(subtitles.count),
                        "reference_track_count": .int(projectReferenceTracks.count),
                        "save_action": .string(SRTSaveAction.save.rawValue),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription),
                        "recovery_action": .string(
                            recoveryAction == .fallbackToSRTExport
                                ? "fallback_to_srt_export"
                                : "backup_restored"
                        )
                    ]
                )
            }
            return true
        }

        @discardableResult
        func saveSelectedSRTIfNeeded() -> Bool {
            guard !blocksPersistenceForNLEClipReorder(silent: false) else {
                return true
            }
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
            let savedSRTBaseName = url.deletingPathExtension().lastPathComponent
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let voiceScriptExportBaseName = savedSRTBaseName.isEmpty
                ? voiceScriptSaveBaseName
                : savedSRTBaseName
            statusMessage = AppUIStrings.srtExportCompletedMessage(url.lastPathComponent)
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            removeAutosaveBackupIfPossible(reason: .explicitSave)
            resetSubtitleSaveBaseline()
            refreshPlaybackAfterExternalPresentation(reason: "srt_save_success")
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
                saveMode: mode,
                baseName: voiceScriptExportBaseName
            )
        }

        private func exportVoiceScriptRecordingsIfNeeded(
            afterSavingSRTTo srtURL: URL,
            saveAction: SRTSaveAction,
            saveMode: String,
            baseName baseNameOverride: String? = nil
        ) {
            let baseName = baseNameOverride ?? voiceScriptSaveBaseName
            let plannedItems = voiceScriptState.recordingExportItems(
                for: subtitles,
                baseName: baseName
            )
            guard !plannedItems.isEmpty else { return }

            let parentDirectoryURL = srtURL.deletingLastPathComponent()
            let state = voiceScriptState
            let currentSubtitles = subtitles
            let recordedPlannedCount = plannedItems.count
            let saveActionValue = saveAction.rawValue
            let saveModeValue = saveMode
            let shouldLog = !previewMode
            let logger = automationLogger

            voiceScriptRecordingExportTask?.cancel()
            voiceScriptRecordingExportTask = Task(priority: .utility) {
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
                } catch is CancellationError {
                    // A newer save or model teardown owns cancellation. Do not log a
                    // failed export for intentionally abandoned background file work.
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
                refreshPlaybackAfterExternalPresentation(reason: "srt_save_cancelled")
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
            refreshPlaybackAfterExternalPresentation(reason: "srt_save_failed")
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

}
