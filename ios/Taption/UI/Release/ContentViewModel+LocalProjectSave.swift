import Foundation

extension ContentViewModel {
    @discardableResult
    func saveCurrentLocalProjectSnapshot(
        reason: String,
        updatesStatus: Bool,
        projectNameOverride: String? = nil
    ) -> LocalAISSProjectSaveResult? {
#if DEBUG
        // Legacy snapshot construction remains only as a DEBUG fixture seam for
        // older project-browser automation. Public Release can never create an
        // `.aissproj`; FCPXML + assets is the sole project save route.
        guard canSaveLocalProjectSnapshot else { return nil }
        do {
            let result = try localProjectStore.save(
                LocalAISSProjectSaveRequest(
                    projectName: projectNameOverride ?? localProjectNameCandidate,
                    subtitles: correctedSubtitlesForCurrentFPS(),
                    referenceTracks: projectReferenceTracks,
                    speakerColorMode: effectiveSRTSaveFormat,
                    styleSettings: subtitleStyleSettings.normalized,
                    videoState: videoState,
                    videoCanvasDisplaySettings: videoCanvasDisplaySettings,
                    selectedVideoURL: selectedVideoURL,
                    selectedPhotoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
                    selectedPhotoLibraryVideoDisplayName: videoState.sourceName,
                    existingProjectURL: localProjectStore.isManagedProjectURL(loadedAISSProjectURL)
                        ? loadedAISSProjectURL
                        : nil,
                    nleTimelineClips: nleTimelineClips,
                    selectedNLEClipID: selectedNLEClipID,
                    nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
                    cutBoundaries: currentProjectCutBoundariesForPersistence(),
                    markers: currentProjectMarkersForPersistence()
                )
            )
            replaceSelectedSrtURL(with: result.finalSRTURL)
            loadedAISSProjectURL = result.projectURL
            saveWaveformVADProjectAssetIfPossible(projectURL: result.projectURL)
            projectEditableFinalTrackURL = result.finalSRTURL
            syncSubtitleMetadataSidecarIfPossible(
                to: result.finalSRTURL,
                mode: "local_project"
            )
            recentProjects = recentProjectStore.recordProject(
                url: result.projectURL,
                autosaveContext: SubtitleAutosaveBackupStore.projectContext(for: result.projectURL)
            )
            if updatesStatus {
                statusMessage = AppUIStrings.localProjectSavedMessage(result.projectURL.lastPathComponent)
            }
            logAutomation(
                "local_project_saved",
                fields: [
                    "reason": .string(reason),
                    "project_filename": .string(AutomationLogger.pathTail(result.projectURL)),
                    "project_folder": .string(AutomationLogger.pathTail(localProjectStore.projectDirectoryURL)),
                    "final_srt": .string(AutomationLogger.pathTail(result.finalSRTURL)),
                    "subtitle_count": .int(result.subtitleCount),
                    "reference_track_count": .int(result.referenceTrackCount),
                    "status": .string("ok")
                ]
            )
            return result
        } catch {
            if updatesStatus {
                statusMessage = AppUIStrings.localProjectSaveFailed(error.localizedDescription)
            }
            logAutomation(
                "local_project_save_failed",
                fields: [
                    "reason": .string(reason),
                    "project_folder": .string(AutomationLogger.pathTail(localProjectStore.projectDirectoryURL)),
                    "status": .string("error"),
                    "error": .string(error.localizedDescription)
                ]
            )
            return nil
        }
#else
        _ = reason
        _ = updatesStatus
        _ = projectNameOverride
        return nil
#endif
    }

    @discardableResult
    func saveCurrentLocalProjectForSaveAction(reason: String) -> Bool {
        guard saveCurrentLocalProjectSnapshot(reason: reason, updatesStatus: true) != nil else {
            return false
        }
        isSRTExportPresented = false
        srtExportStatusBeforeRequest = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        removeAutosaveBackupIfPossible(reason: .explicitSave)
        resetSubtitleSaveBaseline()
        refreshPlaybackAfterExternalPresentation(reason: "local_project_save_success")
        return true
    }

    var canSaveLocalProjectSnapshot: Bool {
        !correctedSubtitlesForCurrentFPS().isEmpty
            || selectedVideoURL != nil
            || selectedPhotoLibraryVideoIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            || videoState.totalFrames > 0
    }

    var localProjectNameCandidate: String {
        // The captured primary media title (the VIDEO's name) is preferred so a
        // saved project is named after its video — including Photos-album videos,
        // whose `selectedVideoURL` is a `ph://` identifier URL that would
        // otherwise yield encoded gibberish (owner: album videos must save by
        // video name too). `selectedVideoURL` is only used as a name when it is a
        // real file URL, never a `ph://` source, and `videoState.sourceName` (the
        // "N clips" multiclip label) stays the last resort before "Untitled".
        let primaryMedia = primaryMediaDisplayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedVideoName = selectedVideoURL?.isFileURL == true
            ? (selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "")
            : ""
        let candidates = [
            loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
            primaryMedia,
            selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedVideoName,
            videoState.sourceName.isEmpty
                ? ""
                : URL(fileURLWithPath: videoState.sourceName).deletingPathExtension().lastPathComponent,
            "Untitled Project"
        ]
        return candidates
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Untitled Project"
    }
}
