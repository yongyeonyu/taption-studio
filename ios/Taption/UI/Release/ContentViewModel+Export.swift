import Foundation
import Combine
import AVFoundation
import UniformTypeIdentifiers
import UIKit

// MARK: - Export Related Structures



// MARK: - Export Extension
extension ContentViewModel {
    static let srtSaveAdProbability: Double = 0.20
    static let pendingSRTSaveAdRequirementDefaultsKey = "taption_pending_srt_save_ad_requirement"

    func requestSRTExport() {
        pendingSRTSavePurpose = .regular
        let adDecision = requestSRTSaveAdDecision()
        setPendingSRTSaveAdRequirement(adDecision.shouldShowAd)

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
                "decision_reason": .string(adDecision.reason),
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
            // Native FCPXML is the default project format: a loaded video / NLE
            // project saves as `.fcpxml` (+ sidecar + `.srt`). Subtitle-only work
            // (no video) falls through to the unchanged SRT save chain.
            if isVideoLoaded {
                Task { [weak self] in
                    await self?.saveCurrentProjectAsFCPXMLForSaveAction(reason: "save_action")
                }
                return
            }
            if saveLoadedAISSProjectFinalTrackIfNeeded() {
                return
            }
            if saveSelectedSRTIfNeeded() {
                return
            }
            if saveCurrentLocalProjectForSaveAction(reason: "save_action") {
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

        var purchaseStateLabel: String {
            switch monetizationState.plan {
            case .free:
                return AppUIStrings.purchaseStateFreeTitle
            case .removeAds:
                return AppUIStrings.purchaseStateRemoveAdsTitle
            }
        }

        var srtExportAdDecision: MonetizationAdDecision {
            MonetizationPolicy.decision(for: .srtExport, state: monetizationState)
        }

        func requestSRTSaveAdDecision() -> MonetizationAdDecision {
            let baseDecision = srtExportAdDecision
            guard baseDecision.shouldShowAd else {
                setPendingSRTSaveAdRequirement(false)
                return baseDecision
            }

            if hasPendingSRTSaveAdRequirement {
                return MonetizationAdDecision(
                    placement: baseDecision.placement,
                    purchaseState: baseDecision.purchaseState,
                    shouldShowAd: true,
                    format: baseDecision.format,
                    requiredWatchSeconds: baseDecision.requiredWatchSeconds,
                    reason: "save_requirement_pending"
                )
            }

            let shouldShowAd: Bool
            let reason: String

            if let srtSaveAdGateOverride {
                shouldShowAd = srtSaveAdGateOverride
                reason = shouldShowAd ? "save_probability_override_hit" : "save_probability_override_skip"
            } else if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil && !srtSaveAdIgnoreTestDefault {
                shouldShowAd = true
                reason = "save_probability_test_default"
            } else {
                shouldShowAd = srtSaveAdRandomValueProvider() < Self.srtSaveAdProbability
                reason = shouldShowAd ? "save_probability_hit_20_percent" : "save_probability_skip_20_percent"
            }

            return MonetizationAdDecision(
                placement: baseDecision.placement,
                purchaseState: baseDecision.purchaseState,
                shouldShowAd: shouldShowAd,
                format: shouldShowAd ? baseDecision.format : .none,
                requiredWatchSeconds: shouldShowAd ? baseDecision.requiredWatchSeconds : nil,
                reason: reason
            )
        }

        func setPendingSRTSaveAdRequirement(_ isRequired: Bool) {
            hasPendingSRTSaveAdRequirement = isRequired
            guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
                return
            }
            UserDefaults.standard.set(isRequired, forKey: Self.pendingSRTSaveAdRequirementDefaultsKey)
        }

        var homeBannerAdPresentation: HomeBannerAdPresentation {
            HomeBannerAdPresentation.presentation(for: monetizationState)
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
                resetSubtitleSaveBaseline()
                refreshPlaybackAfterExternalPresentation(reason: "aiss_project_final_track_save_success")
                statusMessage = AppUIStrings.projectFinalTrackSavedMessage(result.trackURL.lastPathComponent)
                _ = saveCurrentLocalProjectSnapshot(reason: "project_final_track_save", updatesStatus: true)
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
                refreshPlaybackAfterExternalPresentation(reason: "aiss_project_final_track_save_failed")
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
            // Capture before the project snapshot below repoints selectedSrtURL
            // at the managed "final.srt" (the voice folder would inherit the
            // basename "final" instead of the user's file name).
            let voiceScriptExportBaseName = voiceScriptSaveBaseName
            statusMessage = AppUIStrings.srtExportCompletedMessage(url.lastPathComponent)
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            removeAutosaveBackupIfPossible(reason: .explicitSave)
            resetSubtitleSaveBaseline()
            refreshPlaybackAfterExternalPresentation(reason: "srt_save_success")
            _ = saveCurrentLocalProjectSnapshot(
                reason: "srt_save_success",
                updatesStatus: saveAction == .save
            )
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
