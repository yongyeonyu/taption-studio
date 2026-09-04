import Foundation
import Combine
import AVFoundation
import TaptionCoreEngine

private enum NLETransitionFlatteningError: LocalizedError {
    case missingRuntimeAsset(String)

    var errorDescription: String? {
        AppUIStrings.videoWithSubtitlesExportUnavailableMessage
    }
}

// MARK: - Export Third Party Extension (FCPXML & LumaFusion)
extension ContentViewModel {
    func requestFCPXMLExport(videoMode: FinalCutProjectExportVideoMode = .ipad) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        pendingFCPXMLVideoMode = videoMode
        guard featureAccessSnapshot.finalCutProjectExport.isVisible else {
            statusMessage = AppUIStrings.fcpxmlExportUnavailableMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("hidden_in_current_surface")
                ]
            )
            return
        }

        if isSubtitleVideoExportInProgress {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("already_running"),
                    "active_operation": .string(exportProgressOperationName(subtitleVideoExportOperation))
                ]
            )
            return
        }

        if videoMode.includesVideoReference, selectedVideoURL == nil, selectedPhotoLibraryVideoIdentifier != nil {
            statusMessage = AppUIStrings.fcpxmlExportPhotosUnsupportedMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("photos_media_reference")
                ]
            )
            return
        }

        guard let video = fallbackFinalCutProjectExportVideo else {
            statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("missing_files_video")
                ]
            )
            return
        }

        if videoMode.includesVideoReference, video.fileURL == nil {
            statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("missing_files_video_reference")
                ]
            )
            return
        }

        let exportSubtitles = subtitlesApplyingPreparedBilingualTrack(
            correctedSubtitlesForCurrentFPS()
        )
        guard exportSubtitles.contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            statusMessage = AppUIStrings.fcpxmlExportNoSubtitleMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("no_subtitles")
                ]
            )
            return
        }

        clearPreparedFCPXMLExport(removeFile: true)
        let sessionID = beginSubtitleVideoExportSession()
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .fcpxmlIncludeVideo
        subtitleVideoExportProgress = 0
        pendingSRTSavePurpose = .regular
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = .plain
        subtitleSpeakerSavePrompt = nil
        isSRTExportPresented = false
        statusMessage = AppUIStrings.fcpxmlExportPreparingMessage

        do {
            let exportDirectoryURL = try FinalCutProjectExport.makeTemporaryExportDirectory()
            fcpxmlExportPreparedDirectoryURL = exportDirectoryURL
            let srtURL = try writeTemporaryFCPXMLSidecar(
                subtitles: exportSubtitles,
                video: video,
                directoryURL: exportDirectoryURL
            )
            fcpxmlExportPreparedSidecarURL = srtURL
            logAutomation(
                "fcpxml_sidecar_auto_saved",
                fields: [
                    "status": .string("ok"),
                    "video_mode": .string(videoMode.rawValue),
                    "subtitle_count": .int(exportSubtitles.filter { !$0.isGap }.count),
                    "srt_filename": .string(AutomationLogger.pathTail(srtURL))
                ]
            )
            prepareFCPXMLExport(
                afterSavingSRTTo: srtURL,
                videoMode: videoMode,
                exportDirectoryURL: exportDirectoryURL,
                subtitles: exportSubtitles,
                sessionID: sessionID
            )
        } catch {
            guard ownsSubtitleVideoExportSession(sessionID) else { return }
            finishFCPXMLExportSession(sessionID)
            pendingSRTSaveFormat = nil
            clearPreparedFCPXMLExport(removeFile: true)
            statusMessage = AppUIStrings.fcpxmlExportFailed(error.localizedDescription)
            logAutomation(
                "fcpxml_export_failed",
                fields: [
                    "status": .string("error"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func requestLumaExport(action: LumaProjectAction) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        guard featureAccessSnapshot.lumaTools.isVisible else {
            statusMessage = AppUIStrings.lumaProjectUnavailableMessage
            EditorStatusEventCenter.post(AppUIStrings.lumaProjectUnavailableMessage)
            logAutomation(
                "luma_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "action": .string(action.rawValue),
                    "reason": .string("hidden_in_current_surface")
                ]
            )
            return
        }

        guard !isSubtitleVideoExportInProgress else {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "luma_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "action": .string(action.rawValue),
                    "reason": .string("already_running"),
                    "active_operation": .string(exportProgressOperationName(subtitleVideoExportOperation))
                ]
            )
            return
        }

        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        guard exportSubtitles.contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            statusMessage = AppUIStrings.lumaProjectNoSubtitleMessage
            EditorStatusEventCenter.post(AppUIStrings.lumaProjectNoSubtitleMessage)
            logAutomation(
                "luma_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "action": .string(action.rawValue),
                    "reason": .string("no_subtitles")
                ]
            )
            return
        }

        clearPreparedLumaExport(removeFiles: true)
        switch action {
        case .addToProject:
            importPickerMode = .lumaProject
            isImportPickerPresented = true
            statusMessage = AppUIStrings.lumaProjectPreparingMessage
        case .newProject:
            prepareLumaNewProjectExport(subtitles: exportSubtitles)
        }
    }

    func handleLumaProjectPickerResult(_ result: Result<[URL], Error>) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        importPickerMode = .files
        switch result {
        case .success(let urls):
            guard let selectedURL = urls.first else {
                statusMessage = AppUIStrings.lumaProjectUnsupportedMessage
                return
            }
            statusMessage = AppUIStrings.lumaProjectPreparingMessage
            let preparationID = beginLumaProjectPreparation()
            lumaProjectPreparationTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let inspectedProject = try await Self.inspectSelectedLumaProject(selectedURL)
                    guard self.lumaProjectPreparationID == preparationID else { return }
                    self.lumaPreparedDirectoryURL = inspectedProject.workingDirectoryURL
                    let prompt = self.makeLumaTrackPrompt(
                        summary: inspectedProject.summary,
                        workingProjectURL: inspectedProject.workingProjectURL,
                        workingDirectoryURL: inspectedProject.workingDirectoryURL
                    )
                    self.logAutomation(
                        "luma_project_inspected",
                        fields: [
                            "status": .string("ok"),
                            "project_title": .string(
                                DiagnosticsUserContentMask.displayName(inspectedProject.summary.projectTitle)
                            ),
                            "empty_overlay_count": .int(inspectedProject.summary.emptyOverlayTrackOffsets.count),
                            "occupied_overlay_count": .int(inspectedProject.summary.occupiedOverlayTrackOffsets.count)
                        ]
                    )
                    if prompt.options.count == 1, let onlyOption = prompt.options.first, !onlyOption.createsNewTrack {
                        await self.applyLumaTrackPrompt(
                            prompt,
                            option: onlyOption,
                            preparationID: preparationID
                        )
                        self.finishLumaProjectPreparation(preparationID)
                    } else {
                        self.lumaTrackPrompt = prompt
                        self.statusMessage = AppUIStrings.lumaProjectPreparingMessage
                        self.finishLumaProjectPreparation(preparationID)
                    }
                } catch {
                    guard self.lumaProjectPreparationID == preparationID else { return }
                    self.clearPreparedLumaExport(removeFiles: true)
                    self.statusMessage = (error as? LocalizedError)?.errorDescription ?? AppUIStrings.lumaProjectFailed(error.localizedDescription)
                    self.logAutomation(
                        "luma_project_inspected",
                        fields: [
                            "status": .string("error"),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        case .failure(let error):
            clearPreparedLumaExport(removeFiles: true)
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
            } else {
                statusMessage = AppUIStrings.lumaProjectFailed(error.localizedDescription)
            }
        }
    }

    func cancelLumaTrackPrompt() {
        lumaTrackPrompt = nil
        clearPreparedLumaExport(removeFiles: true)
        statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
    }

    func confirmLumaTrackPrompt(optionID: String) {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else {
            lumaTrackPrompt = nil
            return
        }
        guard let prompt = lumaTrackPrompt,
              let option = prompt.options.first(where: { $0.id == optionID }) else {
            return
        }
        lumaTrackPrompt = nil
        let preparationID = beginLumaProjectPreparation()
        lumaProjectPreparationTask = Task { [weak self] in
            guard let self else { return }
            await self.applyLumaTrackPrompt(
                prompt,
                option: option,
                preparationID: preparationID
            )
            self.finishLumaProjectPreparation(preparationID)
        }
    }

    private func applyLumaTrackPrompt(
        _ prompt: LumaProjectTrackPromptState,
        option: LumaProjectTrackOption,
        preparationID: UUID
    ) async {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        let styleSettings = subtitleStyleSettings
        do {
            try await Self.injectLumaSubtitles(
                prompt: prompt,
                option: option,
                subtitles: exportSubtitles,
                styleSettings: styleSettings
            )
            guard lumaProjectPreparationID == preparationID else { return }
            completePreparedLumaExport(
                primaryURL: prompt.workingProjectURL,
                exportURLs: [prompt.workingProjectURL]
            )
            statusMessage = AppUIStrings.lumaProjectInjectedMessage
            logAutomation(
                "luma_project_injected",
                fields: [
                    "status": .string("ok"),
                    "project_title": .string(prompt.projectTitle),
                    "target_track_offset": .int(option.targetTrackOffset ?? -1),
                    "created_track": .bool(option.createsNewTrack),
                    "cue_count": .int(prompt.cueCount)
                ]
            )
        } catch {
            guard lumaProjectPreparationID == preparationID else { return }
            clearPreparedLumaExport(removeFiles: true)
            statusMessage = (error as? LocalizedError)?.errorDescription ?? AppUIStrings.lumaProjectFailed(error.localizedDescription)
            logAutomation(
                "luma_project_injected",
                fields: [
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func handleLumaExportPickerCompletion(
        _ result: Result<[URL], Error>,
        preparedURL expectedPreparedURL: URL? = nil
    ) {
        if let expectedPreparedURL,
           expectedPreparedURL != lumaPreparedPrimaryURL {
            return
        }
        let preparedURL = expectedPreparedURL ?? lumaPreparedPrimaryURL
        isLumaExportPickerPresented = false
        switch result {
        case .success(let urls):
            statusMessage = AppUIStrings.lumaProjectExportCompletedMessage
            logAutomation(
                "luma_export_completed",
                fields: [
                    "status": .string("ok"),
                    "output_filenames": .string(urls.map { AutomationLogger.pathTail($0) }.joined(separator: ","))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
                logAutomation("luma_export_completed", fields: ["status": .string("cancelled")])
            } else {
                statusMessage = AppUIStrings.lumaProjectFailed(error.localizedDescription)
                logAutomation(
                    "luma_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        if preparedURL == lumaPreparedPrimaryURL {
            clearPreparedLumaExport(removeFiles: true)
        }
    }

    func handleFCPXMLSidecarSRTCompletion(_ result: Result<URL, Error>) {
        pendingSRTSavePurpose = .regular
        switch result {
        case .success(let url):
            syncSubtitleMetadataSidecarIfPossible(
                to: url,
                mode: "fcpxml_sidecar"
            )
            completeSRTSaveSuccess(to: url, mode: "fcpxml_sidecar")
            let sessionID = beginSubtitleVideoExportSession()
            isSubtitleVideoExportInProgress = true
            subtitleVideoExportOperation = .fcpxmlIncludeVideo
            subtitleVideoExportProgress = 0
            prepareFCPXMLExport(
                afterSavingSRTTo: url,
                videoMode: pendingFCPXMLVideoMode ?? .ipad,
                exportDirectoryURL: fcpxmlExportPreparedDirectoryURL,
                sessionID: sessionID
            )
        case .failure(let error):
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            completeSRTSaveFailure(error, mode: "fcpxml_sidecar")
        }
    }

    private func writeTemporaryFCPXMLSidecar(
        subtitles: [SubtitleSegment],
        video: FinalCutProjectExportVideo,
        directoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws -> URL {
        let filename = FinalCutProjectExport.defaultSidecarFilename(
            videoURL: video.fileURL,
            srtURL: activeSRTSaveURL
        )
        let outputDirectoryURL = directoryURL ?? fileManager.temporaryDirectory
        let outputURL = outputDirectoryURL.appendingPathComponent(filename)
        do {
            try fileManager.createDirectory(
                at: outputDirectoryURL,
                withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: outputURL.path) {
                try fileManager.removeItem(at: outputURL)
            }
            let content = SRTExport.contents(
                for: subtitles,
                speakerColorMode: .plain,
                styleSettings: subtitleStyleSettings.normalized
            )
            try content.write(to: outputURL, atomically: true, encoding: .utf8)
            return outputURL
        } catch {
            throw FinalCutProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    private func resolvedFCPXMLExportSubtitles(
        _ sourceSubtitles: [SubtitleSegment]? = nil,
        fps: Double
    ) -> [SubtitleSegment] {
        let baseSubtitles = sourceSubtitles ?? subtitles
        let corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: baseSubtitles,
            fps: fps
        )
        return absorbingShortImportedSilenceGaps(in: corrected, fps: fps)
    }

    var requiresFlattenedFCPXMLVideo: Bool {
        guard !nleClipTransitions.isEmpty || !timelineFillerState.isEmpty else {
            return false
        }
        if !timelineFillerState.isEmpty { return true }
        return nleClipTransitions.contains { transition in
            guard transition.kind == .dissolve else { return true }
            let resolution = NLEClipTransitionDetailsResolver.resolve(
                nleClipTransitionDetailsByPair[transition.pair],
                for: transition
            )
            guard resolution.isExecutable else { return true }
            let legacy = NLEClipTransitionDetails.legacyCentered(
                for: transition
            )
            let parameters = NLETransitionEffectDispatch.resolvedParameters(
                for: transition,
                details: resolution.details
            )
            let defaults = NLETransitionEffectDispatch.effectDescriptor(
                for: transition.kind
            )?.defaultParameters
            return resolution.details.framesBeforeEditPoint
                    != legacy.framesBeforeEditPoint
                || resolution.details.framesAfterEditPoint
                    != legacy.framesAfterEditPoint
                || parameters == nil
                || parameters != defaults
        }
    }

    func makeNLETransitionFlatteningInput()
        throws -> NLEMultisourceDetachedBuildInput {
        let clips = nleTimelineClips
        var runtimeAssets = nleRuntimeAssetByClipID
        if audioEnhancementSessionOwner.featureCoordinator.state.isEnabled {
            var resolvedBySource: [URL: AVAsset] = [:]
            for clip in clips {
                guard let sourceURL = clip.sourceURL, sourceURL.isFileURL else { continue }
                let key = sourceURL.standardizedFileURL
                if let resolvedAsset = resolvedBySource[key] {
                    runtimeAssets[clip.id] = resolvedAsset
                    continue
                }
                let resolvedAsset = audioEnhancementPlaybackAsset(
                    for: sourceURL,
                    fallbackAsset: runtimeAssets[clip.id]
                )
                resolvedBySource[key] = resolvedAsset
                runtimeAssets[clip.id] = resolvedAsset
            }
        }
        let runtimeSourceURLs = Dictionary(
            uniqueKeysWithValues: clips.compactMap {
                clip -> (String, URL)? in
                guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip)
                else {
                    return nil
                }
                return (clip.id, sourceURL)
            }
        )
        if let missingClipID = clips.first(where: {
            runtimeAssets[$0.id] == nil && runtimeSourceURLs[$0.id] == nil
        })?.id {
            throw NLETransitionFlatteningError.missingRuntimeAsset(
                missingClipID
            )
        }
        let minimumTimelineFrames = nlePlaybackMinimumTimelineFrames()
        let projectionSnapshot =
            NLEClipTransitionProjectionSnapshotResolver.resolve(
                clips: clips,
                transitions: nleClipTransitions,
                detailsByPair: nleClipTransitionDetailsByPair,
                topologyRevision: nleTimelineClipsRevision,
                transitionRevision: nleClipTransitionsRevision,
                cached: nleClipTransitionProjectionSnapshot
            )
        let renderPlan = NLEMultisourceTransitionRenderPlanner.makePlan(
            clips: clips,
            timelineFillerState: timelineFillerState,
            transitions: nleClipTransitions,
            transitionDetails: nleClipTransitionDetails,
            timelineFPS: nleTimelinePrimaryFPS,
            minimumTimelineFrames: minimumTimelineFrames,
            projection: projectionSnapshot.projection
        )
        return NLEMultisourceDetachedBuildInput(
            clips: clips,
            fillerState: timelineFillerState,
            transitions: nleClipTransitions,
            transitionDetails: nleClipTransitionDetails,
            runtimeAssets: runtimeAssets,
            runtimeSourceURLs: runtimeSourceURLs,
            seekPreviewAssetsByClipID: [:],
            timelineFPS: nleTimelinePrimaryFPS,
            minimumTimelineFrames: minimumTimelineFrames,
            renderPlan: renderPlan
        )
    }

    private func prepareFCPXMLExport(
        afterSavingSRTTo srtURL: URL,
        videoMode: FinalCutProjectExportVideoMode,
        exportDirectoryURL: URL? = nil,
        subtitles: [SubtitleSegment]? = nil,
        sessionID: UUID
    ) {
        statusMessage = AppUIStrings.fcpxmlExportPreparingMessage
        subtitleVideoExportTask = Task { [weak self] in
            guard let self else { return }
            let resolvedVideo = await self.resolveFinalCutProjectExportVideo()
            await MainActor.run {
                guard self.ownsSubtitleVideoExportSession(sessionID) else { return }
                guard let resolvedVideo else {
                    self.finishFCPXMLExportSession(sessionID)
                    self.statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
                    self.clearPreparedFCPXMLExport(removeFile: true)
                    self.logAutomation(
                        "fcpxml_export_failed",
                        fields: [
                            "status": .string("validation_failed"),
                            "video_mode": .string(videoMode.rawValue),
                            "reason": .string("missing_files_video")
                        ]
                    )
                    return
                }

                do {
                    // Emit the edited spine (cuts/trims) — empty timeline yields
                    // the single-clip path, so this is safe when no NLE edit exists.
                    let exportClips = FinalCutProjectExport.exportClips(from: self.nleTimelineClips)
                    let exportTransitions = self.nleClipTransitions
                    let exportTransitionDetails = self.nleClipTransitionDetails
                    let resolvedExportSubtitles = self.resolvedFCPXMLExportSubtitles(
                        subtitles,
                        fps: resolvedVideo.fps
                    )
                    let content = SRTExport.contents(
                        for: resolvedExportSubtitles,
                        speakerColorMode: .plain,
                        styleSettings: self.subtitleStyleSettings.normalized
                    )
                    try content.write(to: srtURL, atomically: true, encoding: .utf8)

                    let directoryURL: URL
                    if let exportDirectoryURL {
                        directoryURL = exportDirectoryURL
                    } else {
                        directoryURL = try FinalCutProjectExport.makeTemporaryExportDirectory()
                        self.fcpxmlExportPreparedDirectoryURL = directoryURL
                    }

                    if videoMode.includesVideoReference,
                       self.requiresFlattenedFCPXMLVideo {
                        let flatteningInput = try self
                            .makeNLETransitionFlatteningInput()
                        let outputFormat = self.editorInterfaceSettings
                            .videoExportFormat
                        let canvasSettings = self.videoCanvasDisplaySettings
                        let capturedStyleSettings = self.subtitleStyleSettings
                        let referenceMode:
                            FinalCutProjectExportMediaReferenceMode =
                                videoMode == .macbook
                                ? .absolute
                                : .relativeToFCPXML
                        self.subtitleVideoExportTask = Task { [weak self] in
                            var flattenedDirectoryURL: URL?
                            defer {
                                if let flattenedDirectoryURL,
                                   flattenedDirectoryURL != directoryURL {
                                    try? FileManager.default.removeItem(
                                        at: flattenedDirectoryURL
                                    )
                                }
                            }
                            do {
                                let flattened = try await Self
                                    .prepareFlattenedNLETransitionVideo(
                                        input: flatteningInput,
                                        fallbackVideo: resolvedVideo,
                                        outputFormat: outputFormat,
                                        canvasSettings: canvasSettings,
                                        reportProgress: { progress in
                                            Task { @MainActor [weak self] in
                                                guard let self,
                                                      self.ownsSubtitleVideoExportSession(
                                                        sessionID
                                                      ) else { return }
                                                self.subtitleVideoExportProgress =
                                                    max(
                                                        self.subtitleVideoExportProgress,
                                                        progress * 0.8
                                                    )
                                            }
                                        }
                                    )
                                flattenedDirectoryURL = flattened.outputURL
                                    .deletingLastPathComponent()
                                let progressRelay =
                                    SubtitleVideoExportProgressRelay {
                                        [weak self] progress in
                                        guard let self,
                                              self.ownsSubtitleVideoExportSession(
                                                sessionID
                                              ) else { return }
                                        self.subtitleVideoExportProgress = max(
                                            self.subtitleVideoExportProgress,
                                            0.8 + progress * 0.2
                                        )
                                    }
                                let packagedExport = try await Self
                                    .prepareRelativeFCPXMLExport(
                                        sourceVideoURL: flattened.outputURL,
                                        destinationDirectoryURL: directoryURL,
                                        resolvedVideo: flattened.video,
                                        subtitles: resolvedExportSubtitles,
                                        srtSidecarURL: srtURL,
                                        videoMode: videoMode,
                                        mediaReferenceMode: referenceMode,
                                        styleSettings: capturedStyleSettings,
                                        clips: [],
                                        clipTransitions: [],
                                        clipTransitionDetails: [],
                                        progressRelay: progressRelay
                                    )
                                await MainActor.run {
                                    guard let self,
                                          self.ownsSubtitleVideoExportSession(
                                            sessionID
                                          ) else { return }
                                    self.completePreparedFCPXMLExport(
                                        outputURL: packagedExport.0,
                                        srtURL: srtURL,
                                        packagedVideoURL: packagedExport.1,
                                        videoMode: videoMode,
                                        video: flattened.video,
                                        sessionID: sessionID
                                    )
                                }
                            } catch {
                                await MainActor.run {
                                    guard let self,
                                          self.ownsSubtitleVideoExportSession(
                                            sessionID
                                          ) else { return }
                                    self.failPreparedFCPXMLExport(
                                        videoMode: videoMode,
                                        error: error,
                                        sessionID: sessionID
                                    )
                                }
                            }
                        }
                        return
                    }

                    if videoMode == .macbook {
                        let outputURL = try FinalCutProjectExport.writeTemporaryXML(
                            video: resolvedVideo,
                            subtitles: resolvedExportSubtitles,
                            srtSidecarURL: srtURL,
                            outputDirectoryURL: directoryURL,
                            videoMode: videoMode,
                            mediaReferenceMode: .absolute,
                            styleSettings: self.subtitleStyleSettings,
                            clips: exportClips,
                            clipTransitions: exportTransitions,
                            clipTransitionDetails: exportTransitionDetails,
                            subtitleRepresentation: .caption(format: .itt, languageCode: "ko")
                        )
                        self.completePreparedFCPXMLExport(
                            outputURL: outputURL,
                            srtURL: srtURL,
                            packagedVideoURL: nil,
                            videoMode: videoMode,
                            video: resolvedVideo,
                            sessionID: sessionID
                        )
                        return
                    }

                    guard videoMode.includesVideoReference else {
                        let outputURL = try FinalCutProjectExport.writeTemporaryXML(
                            video: resolvedVideo,
                            subtitles: resolvedExportSubtitles,
                            srtSidecarURL: srtURL,
                            outputDirectoryURL: directoryURL,
                            videoMode: videoMode,
                            mediaReferenceMode: .absolute,
                            styleSettings: self.subtitleStyleSettings,
                            clips: exportClips,
                            clipTransitions: exportTransitions,
                            clipTransitionDetails: exportTransitionDetails,
                            subtitleRepresentation: .caption(format: .itt, languageCode: "ko")
                        )
                        self.completePreparedFCPXMLExport(
                            outputURL: outputURL,
                            srtURL: srtURL,
                            packagedVideoURL: nil,
                            videoMode: videoMode,
                            video: resolvedVideo,
                            sessionID: sessionID
                        )
                        return
                    }

                    guard let sourceVideoURL = resolvedVideo.fileURL else {
                        self.finishFCPXMLExportSession(sessionID)
                        self.statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
                        self.clearPreparedFCPXMLExport(removeFile: true)
                        self.logAutomation(
                            "fcpxml_export_failed",
                            fields: [
                                "status": .string("validation_failed"),
                                "video_mode": .string(videoMode.rawValue),
                                "reason": .string("missing_files_video_reference")
                            ]
                        )
                        return
                    }

                    let didAccess = sourceVideoURL.startAccessingSecurityScopedResource()
                    guard FileManager.default.fileExists(atPath: sourceVideoURL.path) else {
                        self.finishFCPXMLExportSession(sessionID)
                        self.statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
                        self.clearPreparedFCPXMLExport(removeFile: true)
                        self.logAutomation(
                            "fcpxml_export_failed",
                            fields: [
                                "status": .string("validation_failed"),
                                "video_mode": .string(videoMode.rawValue),
                                "reason": .string("missing_video_file"),
                                "video_filename": .string(AutomationLogger.pathTail(sourceVideoURL))
                            ]
                        )
                        if didAccess {
                            sourceVideoURL.stopAccessingSecurityScopedResource()
                        }
                        return
                    }

                    let capturedStyleSettings = self.subtitleStyleSettings
                    self.subtitleVideoExportTask = Task { [weak self] in
                        defer {
                            if didAccess {
                                sourceVideoURL.stopAccessingSecurityScopedResource()
                            }
                        }

                        do {
                            let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                                guard let self,
                                      self.ownsSubtitleVideoExportSession(sessionID) else { return }
                                self.subtitleVideoExportProgress = progress
                            }
                            let packagedExport = try await Self.prepareRelativeFCPXMLExport(
                                sourceVideoURL: sourceVideoURL,
                                destinationDirectoryURL: directoryURL,
                                resolvedVideo: resolvedVideo,
                                subtitles: resolvedExportSubtitles,
                                srtSidecarURL: srtURL,
                                videoMode: videoMode,
                                styleSettings: capturedStyleSettings,
                                clips: exportClips,
                                clipTransitions: exportTransitions,
                                clipTransitionDetails: exportTransitionDetails,
                                progressRelay: progressRelay
                            )

                            await MainActor.run {
                                guard let self,
                                      self.ownsSubtitleVideoExportSession(sessionID) else { return }
                                self.completePreparedFCPXMLExport(
                                    outputURL: packagedExport.0,
                                    srtURL: srtURL,
                                    packagedVideoURL: packagedExport.1,
                                    videoMode: videoMode,
                                    video: resolvedVideo,
                                    sessionID: sessionID
                                )
                            }
                        } catch {
                            await MainActor.run {
                                guard let self,
                                      self.ownsSubtitleVideoExportSession(sessionID) else { return }
                                self.failPreparedFCPXMLExport(
                                    videoMode: videoMode,
                                    error: error,
                                    sessionID: sessionID
                                )
                            }
                        }
                    }
                } catch {
                    self.failPreparedFCPXMLExport(
                        videoMode: videoMode,
                        error: error,
                        sessionID: sessionID
                    )
                }
            }
        }
    }

    func handleFCPXMLExportPickerCompletion(
        _ result: Result<[URL], Error>,
        preparedURL expectedPreparedURL: URL? = nil
    ) {
        if let expectedPreparedURL,
           expectedPreparedURL != fcpxmlExportPreparedURL {
            return
        }
        let preparedURL = expectedPreparedURL ?? fcpxmlExportPreparedURL
        isFCPXMLExportPickerPresented = false

        switch result {
        case .success(let urls):
            let primaryURL = urls.first { $0.pathExtension.lowercased() == FinalCutProjectExport.fileExtension }
                ?? urls.first
                ?? preparedURL
            statusMessage = AppUIStrings.fcpxmlExportCompletedMessage(primaryURL?.lastPathComponent ?? "FCPXML")
            logAutomation(
                "fcpxml_export_completed",
                fields: [
                    "status": .string("ok"),
                    "output_filename": .string(primaryURL.map(AutomationLogger.pathTail) ?? "unknown"),
                    "output_filenames": .string(urls.map { AutomationLogger.pathTail($0) }.joined(separator: ","))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.fcpxmlExportCancelledMessage
                logAutomation(
                    "fcpxml_export_completed",
                    fields: [
                        "status": .string("cancelled")
                    ]
                )
            } else {
                statusMessage = AppUIStrings.fcpxmlExportFailed(error.localizedDescription)
                logAutomation(
                    "fcpxml_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        if let preparedURL, preparedURL == fcpxmlExportPreparedURL {
            clearPreparedFCPXMLExport(removeFile: true)
        }
    }

    private func prepareLumaNewProjectExport(subtitles: [SubtitleSegment]) {
        // Clip ids + their AS-STORED source URLs, in the same order the spine
        // uses. These, not the primary selection, decide whether the timeline is
        // packageable, and they name the offending clip when it is not.
        let clipSources = lumaExportClipSources
        let primaryVideoURL = selectedVideoURL
        let originTrace = LumaProjectExportSourcePolicy.originDiagnostics(
            clipSources: clipSources,
            primaryVideoURL: primaryVideoURL
        )

        guard let video = fallbackFinalCutProjectExportVideo else {
            failLumaNewProjectExport(
                reason: "missing_video",
                message: AppUIStrings.lumaProjectNoVideoMessage,
                originTrace: originTrace,
                clipCount: clipSources.count
            )
            return
        }

        let transitionFlatteningInput: NLEMultisourceDetachedBuildInput?
        let packageVideo: FinalCutProjectExportVideo
        let packageClips: [FinalCutProjectExportClip]
        let packageMediaSources: [LumaProjectExportMediaSource]
        let scopeCarryingURLs: [URL]

        if nleClipTransitions.isEmpty, timelineFillerState.isEmpty {
            // Resolve the media the package must embed from the LIVE timeline,
            // not from a standardized copy. The original URL object carries the
            // Files sandbox grant.
            let resolution = LumaProjectExportSourcePolicy.resolve(
                primaryVideoURL: primaryVideoURL ?? video.fileURL,
                photoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
                clipSources: clipSources,
                scopeCarryingURLs: lumaExportScopeCarryingURLs
            )
            guard case .sources(let mediaSources) = resolution else {
                guard case .blocked(let block) = resolution else { return }
                failLumaNewProjectExport(
                    reason: lumaExportBlockReason(block),
                    message: lumaExportBlockMessage(block),
                    originTrace: originTrace,
                    clipCount: clipSources.count,
                    blockedClipID: lumaExportBlockedClipID(block)
                )
                return
            }
            transitionFlatteningInput = nil
            packageVideo = lumaExportPackageVideo(video, mediaSources: mediaSources)
            packageClips = FinalCutProjectExport.exportClips(from: nleTimelineClips)
            packageMediaSources = mediaSources
            scopeCarryingURLs = mediaSources.map(\.url)
        } else {
            // LumaFusion has no lossless representation for Taption's native
            // transition graph. Snapshot the exact A/B inputs now and flatten
            // only the video; the existing subtitle list remains a separate,
            // editable package track.
            let clips = nleTimelineClips
            var runtimeAssets = nleRuntimeAssetByClipID
            if audioEnhancementSessionOwner.featureCoordinator.state.isEnabled {
                var resolvedBySource: [URL: AVAsset] = [:]
                for clip in clips {
                    guard let sourceURL = clip.sourceURL, sourceURL.isFileURL else { continue }
                    let key = sourceURL.standardizedFileURL
                    if let resolvedAsset = resolvedBySource[key] {
                        runtimeAssets[clip.id] = resolvedAsset
                        continue
                    }
                    let resolvedAsset = audioEnhancementPlaybackAsset(
                        for: sourceURL,
                        fallbackAsset: runtimeAssets[clip.id]
                    )
                    resolvedBySource[key] = resolvedAsset
                    runtimeAssets[clip.id] = resolvedAsset
                }
            }
            let runtimeSourceURLs = Dictionary(
                uniqueKeysWithValues: clips.compactMap { clip -> (String, URL)? in
                    guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip) else {
                        return nil
                    }
                    return (clip.id, sourceURL)
                }
            )
            let missingClipIDs = clips.compactMap { clip -> String? in
                runtimeAssets[clip.id] == nil && runtimeSourceURLs[clip.id] == nil
                    ? clip.id
                    : nil
            }
            guard missingClipIDs.isEmpty else {
                failLumaNewProjectExport(
                    reason: "transition_runtime_media_missing",
                    message: AppUIStrings.videoWithSubtitlesExportUnavailableMessage,
                    originTrace: originTrace,
                    clipCount: clipSources.count,
                    blockedClipID: missingClipIDs.first
                )
                return
            }
            let minimumTimelineFrames = nlePlaybackMinimumTimelineFrames()
            let projectionSnapshot = NLEClipTransitionProjectionSnapshotResolver.resolve(
                clips: clips,
                transitions: nleClipTransitions,
                detailsByPair: nleClipTransitionDetailsByPair,
                topologyRevision: nleTimelineClipsRevision,
                transitionRevision: nleClipTransitionsRevision,
                cached: nleClipTransitionProjectionSnapshot
            )
            let renderPlan = NLEMultisourceTransitionRenderPlanner.makePlan(
                clips: clips,
                timelineFillerState: timelineFillerState,
                transitions: nleClipTransitions,
                transitionDetails: nleClipTransitionDetails,
                timelineFPS: nleTimelinePrimaryFPS,
                minimumTimelineFrames: minimumTimelineFrames,
                projection: projectionSnapshot.projection
            )
            transitionFlatteningInput = NLEMultisourceDetachedBuildInput(
                clips: clips,
                fillerState: timelineFillerState,
                transitions: nleClipTransitions,
                transitionDetails: nleClipTransitionDetails,
                runtimeAssets: runtimeAssets,
                runtimeSourceURLs: runtimeSourceURLs,
                seekPreviewAssetsByClipID: [:],
                timelineFPS: nleTimelinePrimaryFPS,
                minimumTimelineFrames: minimumTimelineFrames,
                renderPlan: renderPlan
            )
            packageVideo = video
            packageClips = []
            packageMediaSources = []
            scopeCarryingURLs = Array(Set(runtimeSourceURLs.values))
        }

        let accessedURLs = scopeCarryingURLs
            .filter { $0.startAccessingSecurityScopedResource() }
        if transitionFlatteningInput == nil,
           let failure = LumaProjectExportPreflight.evaluate(
            sources: packageMediaSources,
            byteCount: { LumaProjectExportPreflight.readableByteCount(at: $0) },
            availableByteCount: Self.lumaExportAvailableByteCount()
        ) {
            accessedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
            failLumaNewProjectExport(
                reason: lumaExportPreflightReason(failure),
                message: lumaExportPreflightMessage(failure),
                originTrace: originTrace,
                clipCount: clipSources.count
            )
            return
        }

        let styleSettings = subtitleStyleSettings
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let canvasSettings = videoCanvasDisplaySettings
        statusMessage = AppUIStrings.lumaProjectPreparingMessage
        let preparationID = beginLumaProjectPreparation()
        beginLumaExportProgress()
        let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
            guard let self,
                  self.lumaProjectPreparationID == preparationID,
                  self.subtitleVideoExportOperation == .lumaProjectPackage else { return }
            // Independent report hops may arrive out of order; the bar only advances.
            self.subtitleVideoExportProgress = max(self.subtitleVideoExportProgress, progress)
        }
        let reportProgress: @Sendable (Double) -> Void = { progress in
            Task { await progressRelay.report(progress) }
        }
        let preparationTask = Task { [weak self] in
            var flattenedOutputDirectory: URL?
            defer {
                accessedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
                if let flattenedOutputDirectory {
                    try? FileManager.default.removeItem(at: flattenedOutputDirectory)
                }
            }
            guard let self else { return }
            do {
                let resolvedPackageVideo: FinalCutProjectExportVideo
                let resolvedPackageClips: [FinalCutProjectExportClip]
                let resolvedMediaSources: [LumaProjectExportMediaSource]
                let packageProgress: @Sendable (Double) -> Void
                if let transitionFlatteningInput {
                    let flattened = try await Self.prepareFlattenedNLETransitionVideo(
                        input: transitionFlatteningInput,
                        fallbackVideo: packageVideo,
                        outputFormat: outputFormat,
                        canvasSettings: canvasSettings,
                        reportProgress: { progress in
                            reportProgress(progress * 0.8)
                        }
                    )
                    flattenedOutputDirectory = flattened.outputURL.deletingLastPathComponent()
                    resolvedPackageVideo = flattened.video
                    resolvedPackageClips = []
                    resolvedMediaSources = [flattened.mediaSource]
                    packageProgress = { progress in
                        reportProgress(0.8 + (progress * 0.2))
                    }
                } else {
                    resolvedPackageVideo = packageVideo
                    resolvedPackageClips = packageClips
                    resolvedMediaSources = packageMediaSources
                    packageProgress = reportProgress
                }
                let preparedPackage = try await Self.prepareNewLumaProjectPackage(
                    video: resolvedPackageVideo,
                    subtitles: subtitles,
                    styleSettings: styleSettings,
                    clips: resolvedPackageClips,
                    mediaSources: resolvedMediaSources,
                    reportProgress: packageProgress
                )
                await MainActor.run {
                    guard self.lumaProjectPreparationID == preparationID else { return }
                    self.finishLumaExportProgress()
                    self.lumaPreparedDirectoryURL = preparedPackage.directoryURL
                    self.completePreparedLumaExport(
                        primaryURL: preparedPackage.exportURLs.first,
                        exportURLs: preparedPackage.exportURLs
                    )
                    self.statusMessage = AppUIStrings.lumaProjectReadyMessage
                    self.logAutomation(
                        "luma_project_prepared",
                        fields: [
                            "status": .string("ok"),
                            "action": .string(LumaProjectAction.newProject.rawValue),
                            "media_source_count": .int(resolvedMediaSources.count),
                            "media_filenames": .string(
                                resolvedMediaSources.map(\.packagedFilename).joined(separator: ",")
                            ),
                            "transition_video_flattened": .bool(transitionFlatteningInput != nil),
                            "clip_origins": .string(originTrace),
                            "export_file_count": .int(preparedPackage.exportURLs.count),
                            "output_filenames": .string(preparedPackage.exportURLs.map { AutomationLogger.pathTail($0) }.joined(separator: ","))
                        ]
                    )
                    self.finishLumaProjectPreparation(preparationID)
                }
            } catch {
                await MainActor.run {
                    guard self.lumaProjectPreparationID == preparationID else { return }
                    self.finishLumaExportProgress()
                    self.clearPreparedLumaExport(removeFiles: true)
                    if error is CancellationError {
                        self.statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
                        self.logAutomation(
                            "luma_project_prepared",
                            fields: [
                                "status": .string("cancelled"),
                                "action": .string(LumaProjectAction.newProject.rawValue)
                            ]
                        )
                        return
                    }
                    let failureMessage = (error as? LocalizedError)?.errorDescription
                        ?? AppUIStrings.lumaProjectFailed(error.localizedDescription)
                    self.statusMessage = failureMessage
                    // Same reason as the validation refusals: a repeat of the
                    // identical message must still be presented.
                    EditorStatusEventCenter.post(failureMessage)
                    self.logAutomation(
                        "luma_project_prepared",
                        fields: [
                            "status": .string("error"),
                            "action": .string(LumaProjectAction.newProject.rawValue),
                            "clip_origins": .string(originTrace),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
        lumaProjectPreparationTask = preparationTask
        // The shared export progress popup cancels through this task.
        subtitleVideoExportTask = preparationTask
    }

    nonisolated static func prepareFlattenedNLETransitionVideo(
        input: NLEMultisourceDetachedBuildInput,
        fallbackVideo: FinalCutProjectExportVideo,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        canvasSettings: VideoCanvasDisplaySettings,
        reportProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> (
        outputURL: URL,
        video: FinalCutProjectExportVideo,
        mediaSource: LumaProjectExportMediaSource
    ) {
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: input.clips,
            fillerClips: input.fillerState.clips,
            transitions: input.transitions,
            transitionDetails: input.transitionDetails,
            assetForClip: { clip in
                if let asset = input.runtimeAssets[clip.id] {
                    return asset
                }
                guard let sourceURL = input.runtimeSourceURLs[clip.id] else {
                    throw NLETransitionFlatteningError.missingRuntimeAsset(clip.id)
                }
                return AVURLAsset(url: sourceURL)
            },
            timelineFPS: input.timelineFPS,
            minimumTimelineFrames: input.minimumTimelineFrames,
            renderPlan: input.renderPlan
        )
        let sourceID = "luma_transition_flatten:" + nleMultisourceWaveformCacheKey(
            clips: input.clips,
            timelineFPS: input.timelineFPS,
            transitions: input.transitions,
            transitionDetails: input.transitionDetails,
            fillerState: input.fillerState,
            minimumTimelineFrames: input.minimumTimelineFrames
        )
        let runtimeSource = BurnedSubtitleVideoExportSource.runtimeAsset(
            BurnedSubtitleVideoExportRuntimeAsset(
                sourceID: sourceID,
                displayName: fallbackVideo.displayName,
                asset: product.composition,
                videoComposition: product.videoComposition,
                audioMix: product.audioMix
            )
        )
        let rendered = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo(
            source: runtimeSource,
            outputFormat: outputFormat,
            fallbackBaseName: fallbackVideo.displayName,
            fps: input.timelineFPS,
            canvasSettings: canvasSettings,
            reportProgress: { progress in
                reportProgress(progress)
            }
        )
        let outputURL = rendered.0
        let plan = rendered.1
        let video = FinalCutProjectExportVideo(
            fileURL: outputURL,
            displayName: outputURL.lastPathComponent,
            duration: plan.duration,
            fps: plan.fps,
            width: plan.renderWidth,
            height: plan.renderHeight,
            sourceTimecode: fallbackVideo.sourceTimecode
        )
        return (
            outputURL,
            video,
            LumaProjectExportMediaSource(
                packagedFilename: outputURL.lastPathComponent,
                url: outputURL
            )
        )
    }

    /// Cancels an in-flight Luma package build from the shared export progress
    /// popup, keeping the Luma prepared state and cancelled message.
    func cancelActiveLumaProjectPackaging() {
        finishLumaExportProgress()
        clearPreparedLumaExport(removeFiles: true)
        statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
        logAutomation(
            "luma_project_prepared",
            fields: [
                "status": .string("cancelled"),
                "action": .string(LumaProjectAction.newProject.rawValue),
                "reason": .string("user_cancelled")
            ]
        )
    }

    private func beginLumaExportProgress() {
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .lumaProjectPackage
        subtitleVideoExportProgress = 0
    }

    private func finishLumaExportProgress() {
        subtitleVideoExportTask = nil
        isSubtitleVideoExportInProgress = false
        subtitleVideoExportOperation = nil
        subtitleVideoExportProgress = 0
    }

    /// URL objects that still carry a live sandbox grant for the loaded media.
    private var lumaExportScopeCarryingURLs: [URL] {
        var urls: [URL] = []
        if let selectedVideoURL {
            urls.append(selectedVideoURL)
        }
        urls.append(contentsOf: activeImportSecurityScopedURLs)
        urls.append(contentsOf: nleTimelineClips.compactMap(\.sourceURL))
        return urls
    }

    /// Export video for the package writer. Keeps the loaded geometry (fps,
    /// resolution, duration, timecode) and only supplies a file reference when
    /// the primary selection has none but the timeline's clips do.
    private func lumaExportPackageVideo(
        _ video: FinalCutProjectExportVideo,
        mediaSources: [LumaProjectExportMediaSource]
    ) -> FinalCutProjectExportVideo {
        guard video.fileURL == nil, let primarySource = mediaSources.first else {
            return video
        }
        return FinalCutProjectExportVideo(
            fileURL: primarySource.url,
            displayName: primarySource.packagedFilename,
            duration: video.duration,
            fps: video.fps,
            width: video.width,
            height: video.height,
            sourceTimecode: video.sourceTimecode
        )
    }

    /// Primary-storyline clips in spine order, paired with their clip ids. Same
    /// filter and order as `FinalCutProjectExport.exportClips(from:)`, so entry
    /// `i` here is the spine's clip `i`.
    private var lumaExportClipSources: [LumaProjectExportClipSource] {
        nleTimelineClips
            .filter { $0.timelineTrackType == FinalCutProjectExport.primaryStorylineTrackType }
            .sorted { $0.order < $1.order }
            .map { LumaProjectExportClipSource(clipID: $0.id, sourceURL: $0.sourceURL) }
    }

    /// Every refusal must reach the owner on EVERY attempt. `statusMessage` is
    /// compared by value on the status lane, so a repeated identical refusal
    /// publishes no change and the retry looks like nothing happened; the
    /// notification lane presents once per post.
    private func failLumaNewProjectExport(
        reason: String,
        message: String,
        originTrace: String,
        clipCount: Int,
        blockedClipID: String? = nil
    ) {
        statusMessage = message
        EditorStatusEventCenter.post(message)
        var fields: [String: AutomationLogValue] = [
            "status": .string("validation_failed"),
            "action": .string(LumaProjectAction.newProject.rawValue),
            "reason": .string(reason),
            "clip_count": .int(clipCount),
            "clip_origins": .string(originTrace),
            "has_selected_video_url": .bool(selectedVideoURL != nil),
            "has_photo_library_identifier": .bool(selectedPhotoLibraryVideoIdentifier != nil)
        ]
        if let blockedClipID {
            fields["blocked_clip_id"] = .string(blockedClipID)
        }
        logAutomation("luma_project_prepared", fields: fields)
    }

    private func lumaExportBlockMessage(_ block: LumaProjectExportSourceBlock) -> String {
        switch block {
        case .noVideoLoaded:
            return AppUIStrings.lumaProjectNoVideoMessage
        case .photoLibraryOnly:
            return AppUIStrings.lumaProjectPhotosUnsupportedMessage
        case .unpackageableClip(let clipID, _):
            return AppUIStrings.lumaProjectPhotosClipUnsupportedMessage(clipID)
        }
    }

    private func lumaExportBlockReason(_ block: LumaProjectExportSourceBlock) -> String {
        switch block {
        case .noVideoLoaded:
            return "missing_files_video"
        case .photoLibraryOnly:
            return "photos_media_reference"
        case .unpackageableClip(_, let origin):
            return "unpackageable_clip_\(origin.rawValue)"
        }
    }

    private func lumaExportBlockedClipID(_ block: LumaProjectExportSourceBlock) -> String? {
        switch block {
        case .noVideoLoaded, .photoLibraryOnly:
            return nil
        case .unpackageableClip(let clipID, _):
            return clipID
        }
    }

    private func lumaExportPreflightMessage(
        _ failure: LumaProjectExportPreflightFailure
    ) -> String {
        switch failure {
        case .unreadableSource(let filename):
            return AppUIStrings.lumaProjectSourceUnreadableMessage(filename)
        case .mediaTooLarge(let filename):
            return AppUIStrings.lumaProjectMediaTooLargeMessage(filename)
        case .packageTooLarge:
            // Every entry fits, but the store-ZIP's 32-bit offsets cannot address
            // the combined package.
            return AppUIStrings.lumaProjectPackageTooLargeMessage
        case .insufficientFreeSpace(let requiredByteCount, let availableByteCount):
            return AppUIStrings.lumaProjectNeedsFreeSpaceMessage(
                requiredSize: ByteCountFormatter.string(
                    fromByteCount: requiredByteCount,
                    countStyle: .file
                ),
                availableSize: ByteCountFormatter.string(
                    fromByteCount: availableByteCount,
                    countStyle: .file
                )
            )
        }
    }

    private func lumaExportPreflightReason(
        _ failure: LumaProjectExportPreflightFailure
    ) -> String {
        switch failure {
        case .unreadableSource:
            return "source_unreadable"
        case .mediaTooLarge:
            return "media_too_large"
        case .packageTooLarge:
            return "package_too_large"
        case .insufficientFreeSpace:
            return "insufficient_free_space"
        }
    }

    /// Free bytes on the volume that receives the package; `nil` means the sample
    /// is unavailable and the write proceeds.
    private nonisolated static func lumaExportAvailableByteCount(
        fileManager: FileManager = .default
    ) -> Int64? {
        let values = try? fileManager.temporaryDirectory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )
        return values?.volumeAvailableCapacityForImportantUsage
    }

    private func beginLumaProjectPreparation() -> UUID {
        lumaProjectPreparationTask?.cancel()
        let preparationID = UUID()
        lumaProjectPreparationID = preparationID
        return preparationID
    }

    private func finishLumaProjectPreparation(_ preparationID: UUID) {
        guard lumaProjectPreparationID == preparationID else { return }
        lumaProjectPreparationTask = nil
        lumaProjectPreparationID = nil
    }

    // Luma package IO can stream large media payloads, so keep it off the view-model actor.
    private nonisolated static func inspectSelectedLumaProject(
        _ selectedURL: URL
    ) async throws -> (
        workingDirectoryURL: URL,
        workingProjectURL: URL,
        summary: LumaProjectInspectionSummary
    ) {
        try Task.checkCancellation()
        let workingDirectoryURL = try LumaProjectExport.makeTemporaryExportDirectory()
        let workingProjectURL = try LumaProjectExport.duplicateSelectedProject(
            from: selectedURL,
            into: workingDirectoryURL
        )
        try Task.checkCancellation()
        let summary = try LumaProjectExport.inspectProject(at: workingProjectURL)
        try Task.checkCancellation()
        return (workingDirectoryURL, workingProjectURL, summary)
    }

    private nonisolated static func injectLumaSubtitles(
        prompt: LumaProjectTrackPromptState,
        option: LumaProjectTrackOption,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings
    ) async throws {
        try Task.checkCancellation()
        try LumaProjectExport.injectSubtitles(
            into: prompt.workingProjectURL,
            targetTrackOffset: option.targetTrackOffset,
            createNewTrackIfNeeded: option.createsNewTrack,
            subtitles: subtitles,
            styleSettings: styleSettings
        )
        try Task.checkCancellation()
    }

    private nonisolated static func prepareNewLumaProjectPackage(
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        clips: [FinalCutProjectExportClip],
        mediaSources: [LumaProjectExportMediaSource] = [],
        reportProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> (directoryURL: URL, exportURLs: [URL]) {
        try Task.checkCancellation()
        let directoryURL = try LumaProjectExport.makeTemporaryExportDirectory()
        do {
            let exportURLs = try LumaProjectExport.createNewProjectPackage(
                video: video,
                subtitles: subtitles,
                styleSettings: styleSettings,
                outputDirectoryURL: directoryURL,
                clips: clips,
                mediaSources: mediaSources,
                reportProgress: reportProgress
            )
            try Task.checkCancellation()
            return (directoryURL, exportURLs)
        } catch {
            try? FileManager.default.removeItem(at: directoryURL)
            throw error
        }
    }

    private func makeLumaTrackPrompt(
        summary: LumaProjectInspectionSummary,
        workingProjectURL: URL,
        workingDirectoryURL: URL
    ) -> LumaProjectTrackPromptState {
        let cueCount = correctedSubtitlesForCurrentFPS().filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        if summary.emptyOverlayTrackOffsets.isEmpty {
            return LumaProjectTrackPromptState(
                projectTitle: summary.projectTitle,
                workingProjectURL: workingProjectURL,
                workingDirectoryURL: workingDirectoryURL,
                fileKind: summary.fileKind,
                cueCount: cueCount,
                options: [
                    LumaProjectTrackOption(
                        id: "create_track",
                        title: AppUIStrings.lumaProjectCreateRowOptionTitle,
                        detail: AppUIStrings.lumaProjectCreateRowOptionDetail,
                        targetTrackOffset: nil,
                        createsNewTrack: true
                    )
                ],
                suggestedOptionID: "create_track"
            )
        }

        let options = summary.emptyOverlayTrackOffsets.map { offset in
            LumaProjectTrackOption(
                id: "track_\(offset)",
                title: AppUIStrings.lumaProjectRowOptionTitle(offset),
                detail: AppUIStrings.lumaProjectRowOptionDetail(cueCount),
                targetTrackOffset: offset,
                createsNewTrack: false
            )
        }
        return LumaProjectTrackPromptState(
            projectTitle: summary.projectTitle,
            workingProjectURL: workingProjectURL,
            workingDirectoryURL: workingDirectoryURL,
            fileKind: summary.fileKind,
            cueCount: cueCount,
            options: options,
            suggestedOptionID: options.count == 1 ? options[0].id : nil
        )
    }

    private func completePreparedLumaExport(
        primaryURL: URL?,
        exportURLs: [URL]
    ) {
        lumaPreparedPrimaryURL = primaryURL
        lumaPreparedExportURLs = exportURLs
        isLumaExportPickerPresented = true
    }

    private func clearPreparedLumaExport(removeFiles: Bool) {
        lumaProjectPreparationTask?.cancel()
        lumaProjectPreparationTask = nil
        lumaProjectPreparationID = nil
        lumaTrackPrompt = nil
        if removeFiles {
            if let lumaPreparedDirectoryURL {
                try? FileManager.default.removeItem(at: lumaPreparedDirectoryURL)
            }
            if let lumaPreparedPrimaryURL,
               lumaPreparedDirectoryURL == nil || !lumaPreparedPrimaryURL.path.hasPrefix(lumaPreparedDirectoryURL!.path) {
                try? FileManager.default.removeItem(at: lumaPreparedPrimaryURL)
            }
        }
        lumaPreparedPrimaryURL = nil
        lumaPreparedExportURLs = []
        lumaPreparedDirectoryURL = nil
        isLumaExportPickerPresented = false
    }

    func clearPreparedFCPXMLExport(removeFile: Bool) {
        if removeFile {
            if let fcpxmlExportPreparedDirectoryURL {
                try? FileManager.default.removeItem(at: fcpxmlExportPreparedDirectoryURL)
            }
            if let fcpxmlExportPreparedURL {
                if fcpxmlExportPreparedDirectoryURL == nil
                    || !fcpxmlExportPreparedURL.path.hasPrefix(fcpxmlExportPreparedDirectoryURL!.path) {
                    try? FileManager.default.removeItem(at: fcpxmlExportPreparedURL)
                }
            }
            if let fcpxmlExportPreparedSidecarURL {
                if fcpxmlExportPreparedDirectoryURL == nil
                    || !fcpxmlExportPreparedSidecarURL.path.hasPrefix(fcpxmlExportPreparedDirectoryURL!.path) {
                    try? FileManager.default.removeItem(at: fcpxmlExportPreparedSidecarURL)
                }
            }
        }
        fcpxmlExportPreparedURL = nil
        fcpxmlExportPreparedSidecarURL = nil
        fcpxmlExportPreparedDirectoryURL = nil
        fcpxmlExportPreparedExportURLs = []
    }

    private func completePreparedFCPXMLExport(
        outputURL: URL,
        srtURL: URL,
        packagedVideoURL: URL?,
        videoMode: FinalCutProjectExportVideoMode,
        video: FinalCutProjectExportVideo,
        sessionID: UUID
    ) {
        guard ownsSubtitleVideoExportSession(sessionID) else { return }
        finishFCPXMLExportSession(sessionID)
        fcpxmlExportPreparedURL = outputURL
        fcpxmlExportPreparedExportURLs = [
            outputURL,
            srtURL,
            packagedVideoURL
        ].compactMap { $0 }
        isFCPXMLExportPickerPresented = true
        statusMessage = AppUIStrings.fcpxmlExportReadyMessage(outputURL.lastPathComponent)
        logAutomation(
            "fcpxml_export_prepared",
            fields: [
                "status": .string("ok"),
                "video_mode": .string(videoMode.rawValue),
                "includes_video_reference": .bool(videoMode.includesVideoReference),
                "export_file_count": .int(fcpxmlExportPreparedExportURLs.count),
                "media_reference_mode": .string(videoMode.includesVideoReference ? "relative_to_fcpxml" : "none"),
                "output_filename": .string(outputURL.lastPathComponent),
                "video_filename": .string(packagedVideoURL.map(AutomationLogger.pathTail) ?? video.fileURL.map(AutomationLogger.pathTail) ?? video.displayName),
                "srt_filename": .string(AutomationLogger.pathTail(srtURL)),
                "fps": .double(video.fps)
            ]
        )
    }

    private nonisolated static func prepareRelativeFCPXMLExport(
        sourceVideoURL: URL,
        destinationDirectoryURL: URL,
        resolvedVideo: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        srtSidecarURL: URL,
        videoMode: FinalCutProjectExportVideoMode,
        mediaReferenceMode: FinalCutProjectExportMediaReferenceMode =
            .relativeToFCPXML,
        styleSettings: SubtitleStyleSettings,
        clips: [FinalCutProjectExportClip],
        clipTransitions: [NLEClipTransition],
        clipTransitionDetails: [NLEClipTransitionDetails],
        progressRelay: SubtitleVideoExportProgressRelay
    ) async throws -> (outputURL: URL, packagedVideoURL: URL) {
        try Task.checkCancellation()
        let packagedVideoURL = try await FinalCutProjectExport.copyVideoForRelativeExport(
            from: sourceVideoURL,
            to: destinationDirectoryURL,
            reportProgress: { progress in
                await progressRelay.report(progress * 0.94)
            }
        )
        try Task.checkCancellation()
        await progressRelay.report(0.97)

        let exportVideo = FinalCutProjectExportVideo(
            fileURL: packagedVideoURL,
            displayName: resolvedVideo.displayName,
            duration: resolvedVideo.duration,
            fps: resolvedVideo.fps,
            width: resolvedVideo.width,
            height: resolvedVideo.height,
            sourceTimecode: resolvedVideo.sourceTimecode
        )
        let outputURL = try FinalCutProjectExport.writeTemporaryXML(
            video: exportVideo,
            subtitles: subtitles,
            srtSidecarURL: srtSidecarURL,
            outputDirectoryURL: destinationDirectoryURL,
            videoMode: videoMode,
            mediaReferenceMode: mediaReferenceMode,
            styleSettings: styleSettings,
            clips: clips,
            clipTransitions: clipTransitions,
            clipTransitionDetails: clipTransitionDetails,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko")
        )
        try Task.checkCancellation()
        await progressRelay.report(1)
        return (outputURL, packagedVideoURL)
    }

    private func failPreparedFCPXMLExport(
        videoMode: FinalCutProjectExportVideoMode,
        error: Error,
        sessionID: UUID
    ) {
        guard ownsSubtitleVideoExportSession(sessionID) else { return }
        finishFCPXMLExportSession(sessionID)
        clearPreparedFCPXMLExport(removeFile: true)
        if error is CancellationError {
            statusMessage = AppUIStrings.fcpxmlExportCancelledMessage
            logAutomation(
                "fcpxml_export_failed",
                fields: [
                    "status": .string("cancelled"),
                    "video_mode": .string(videoMode.rawValue)
                ]
            )
            return
        }

        statusMessage = error.localizedDescription.isEmpty
            ? AppUIStrings.fcpxmlExportFailed("Unknown error")
            : AppUIStrings.fcpxmlExportFailed(error.localizedDescription)
        logAutomation(
            "fcpxml_export_failed",
            fields: [
                "status": .string("error"),
                "video_mode": .string(videoMode.rawValue),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    private func finishFCPXMLExportSession(_ sessionID: UUID) {
        guard ownsSubtitleVideoExportSession(sessionID) else { return }
        subtitleVideoExportTask = nil
        invalidateSubtitleVideoExportSession()
        isSubtitleVideoExportInProgress = false
        subtitleVideoExportOperation = nil
        subtitleVideoExportProgress = 0
    }
}
