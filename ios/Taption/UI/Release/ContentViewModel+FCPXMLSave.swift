import Foundation
import TaptionProjectFormatKit

extension ContentViewModel {
    /// Saves the current project as a native FCPXML — the `.fcpxml` spine
    /// (clips/cuts/titles) plus a paired `.taption.json` edit-environment sidecar
    /// (app-only edit status) and a `.srt`. This is the SAVE half of
    /// `native-project-format-migrate-to-fcpxml`, added as a coexistence path: it
    /// does not touch the `.aissproj` store, so the existing save format keeps
    /// working until this path is promoted to the default after device proof.
    @discardableResult
    func saveProjectAsFCPXML(to requestedURL: URL, reason: String, silent: Bool = false) async -> Bool {
        let deletionGeneration = projectDeletionGeneration
        if shouldSkipUneditedQueueProjectSave() { return true }
        let groupSession = batchCaptionQueueEditorSession.flatMap { $0.owns(loadedAISSProjectURL) ? $0 : nil }
        // A tap on Save is an explicit request to publish this queue item as
        // both an individual project and a child of its collection. The dirty
        // checks below only suppress automatic/navigation saves; otherwise a
        // clean edit session silently acknowledges Save without writing either.
        let explicitlySavesQueueItem = groupSession != nil && reason == "save_action" && !silent
        if let groupSession, !explicitlySavesQueueItem,
           groupSession.savedURL == nil, !hasUnsavedQueueIndividualContentChanges { return true }
        if let groupSession, !explicitlySavesQueueItem, !hasUnsavedPersistenceMetadataChanges {
            do {
                if groupSession.pendingPublication, let saved = groupSession.savedURL {
                    try await groupSession.finishPublication(at: saved)
                }
                return true
            } catch {
                statusMessage = AppUIStrings.localProjectSaveFailed(error.localizedDescription)
                return false
            }
        }
        let fcpxmlURL = groupSession?.individualURL ?? requestedURL
        var groupAccess: URL?
        if let groupSession {
            do {
                let folder = try groupSession.collection.resolve()
                if folder.startAccessingSecurityScopedResource() { groupAccess = folder }
            } catch {
                statusMessage = AppUIStrings.localProjectSaveFailed(error.localizedDescription)
                return false
            }
        }
        defer { groupAccess?.stopAccessingSecurityScopedResource() }
        guard !blocksPersistenceForNLEClipReorder(silent: silent) else {
            return false
        }
        guard let video = await resolveFinalCutProjectExportVideo() else {
            // Owner B3: the instant autosave stays invisible — a project with no
            // resolvable video simply has nothing durable to write yet.
            if !silent {
                statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
            }
            return false
        }
        // `resolveFinalCutProjectExportVideo` suspends. A reorder session can
        // begin while that media lookup is in flight, so validate again before
        // capturing any cancelable clip/subtitle preview for the durable write.
        guard !blocksPersistenceForNLEClipReorder(silent: silent) else {
            return false
        }
        guard deletionGeneration == projectDeletionGeneration else { return false }
        if let groupSession, !groupSession.owns(loadedAISSProjectURL) { return false }
        let correctedSubtitles = correctedSubtitlesForCurrentFPS()
        let createdVideoOnlyBlankSubtitle = correctedSubtitles.isEmpty
        let subtitles = Self.projectSubtitlesForFCPXMLSave(
            correctedSubtitles,
            videoDuration: video.duration
        )
        let clips = FinalCutProjectExport.exportClips(
            from: nleTimelineClips,
            video: video,
            confirmedCutFrames: timelineCutBoundaryCandidates.candidates.map(\.frame)
        )
        let nleCacheClips = nleTimelineClips
        let nleCacheTransitions = nleClipTransitions
        let nleCacheTransitionDetails = nleClipTransitionDetails

        // Include the media reference (so our own reopen restores the video) when
        // either the resolved fallback or an exported NLE clip has a file URL.
        // Photo-library clips have no durable filesystem URL, so their FCPXML
        // omits the media reference and the sidecar's Photos ID + clip map owns
        // reopen.
        let videoMode: FinalCutProjectExportVideoMode =
            video.fileURL?.isFileURL == true || clips.contains(where: { $0.fileURL?.isFileURL == true })
                ? .ipad
                : .excludeVideo

        let srtName = TaptionFCPXMLProjectWriter.srtSidecarURL(for: fcpxmlURL).lastPathComponent
        let selectedSubtitle = selectedSubtitleID.flatMap { selectedID in
            subtitles.first { !$0.isGap && $0.id == selectedID }
        }
        let selectedSubtitleAnchorFrame = selectedSubtitle.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        }
        let environment = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: videoState.currentFrame,
                selectedNLEClipID: selectedNLEClipID,
                subtitleStorage: "external_srt",
                subtitleSRTPath: srtName,
                subtitleSegmentCount: subtitles.count,
                canvasDisplay: TaptionEditEnvironment.CanvasDisplay(
                    resolutionPreset: videoCanvasDisplaySettings.resolutionPreset.rawValue,
                    aspectRatioPreset: videoCanvasDisplaySettings.aspectRatioPreset.rawValue,
                    fitMethod: videoCanvasDisplaySettings.fitMethod.rawValue,
                    customWidth: videoCanvasDisplaySettings.customWidth,
                    customHeight: videoCanvasDisplaySettings.customHeight,
                    customAspectWidth: videoCanvasDisplaySettings.customAspectWidth,
                    customAspectHeight: videoCanvasDisplaySettings.customAspectHeight
                ),
                workspace: TaptionEditEnvironment.WorkspaceState(
                    selectedSubtitleID: selectedSubtitle?.id.uuidString,
                    selectedSubtitleAnchorFrame: selectedSubtitleAnchorFrame,
                    subtitleListAnchorID: selectedSubtitle?.id.uuidString,
                    subtitleListAnchorFrame: selectedSubtitleAnchorFrame,
                    timelineZoomScale: TimelineZoomState.clampedScale(timelineZoomScale),
                    timelineViewportContentOffsetX: timelineViewportContentOffsetX.isFinite
                        ? timelineViewportContentOffsetX
                        : 0,
                    lastEditingTarget: persistedTimelineSliceEditTarget.rawValue
                )
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: (selectedPhotoLibraryVideoIdentifier?.isEmpty == false) ? "photo_library" : "file",
                photoLibraryIdentifier: selectedPhotoLibraryVideoIdentifier,
                securityScopedBookmarkBase64: nil
            ),
            sttTracks: projectReferenceTracks.map {
                TaptionEditEnvironment.STTTrack(
                    id: $0.track.key,
                    provider: $0.track.source,
                    signature: $0.track.signature
                )
            },
            vad: TaptionEditEnvironment.VADSettings(
                enabled: editorInterfaceSettings.waveformVADEnabled,
                threshold: Double(editorInterfaceSettings.effectiveWaveformVADSettings.energyThreshold),
                minSilenceSeconds: editorInterfaceSettings.effectiveWaveformVADSettings.silenceHoldDuration,
                waveformDownsample: nil
            )
        )

        // Source-subtitle structure: captured BEFORE `loadedAISSProjectURL` is
        // repointed below. A save that mints a bundle at a NEW location is a
        // newly created project, which is exactly the population the owner's
        // structure gate admits; an in-place resave keeps whatever structure
        // the bundle already has (legacy bundles stay legacy forever).
        let createsNewProjectBundle =
            loadedAISSProjectURL?.standardizedFileURL != fcpxmlURL.standardizedFileURL
        let previousAudioEnhancementProjectURL = loadedAISSProjectURL
        let transcriptSnapshot = transcriptStore.snapshot
        do {
            let stagedSpeakerAvatarAssets = try SpeakerAvatarProjectAssetStore.stage(
                configuration: subtitleStyleSettings
                    .speakerAvatarProjectConfiguration,
                projectURL: fcpxmlURL
            )
            let saveSnapshot = TaptionFCPXMLProjectSaveSnapshot(
                destinationURL: fcpxmlURL,
                video: video,
                subtitles: subtitles,
                clips: clips,
                clipTransitions: nleClipTransitions,
                clipTransitionDetails: nleClipTransitionDetails,
                environment: environment,
                styleSettings: subtitleStyleSettings,
                projectUserSettings: currentProjectUserSettingsAsset,
                markers: currentProjectMarkersForPersistence(),
                timelineFillerState: timelineFillerState,
                cutCandidates: timelineCutBoundaryCandidates,
                speechRanges: waveformSpeechRanges,
                videoCanvasDisplaySettings: videoCanvasDisplaySettings,
                waveformVADSettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                waveformVADEnabled: editorInterfaceSettings.waveformVADEnabled,
                waveformVADNoiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled,
                speechAnalysisProvenances: transcriptSnapshot.provenances,
                speechTimelineAnalysis: transcriptSnapshot.analysis,
                wordCorrectionRecognitionBaseline: wordCorrectionLearning.baseline,
                referenceTracks: projectReferenceTracks.map {
                    TaptionFCPXMLProjectAssetState.ReferenceTrackState(
                        key: $0.track.key,
                        source: $0.track.source,
                        role: $0.track.role.rawValue,
                        format: $0.track.format,
                        segmentCount: $0.preservedSegmentCount,
                        signature: $0.track.signature,
                        originalText: $0.rawContent
                    )
                },
                subtitleTranslationState: subtitleTranslationState,
                videoMode: videoMode,
                createsSubtitleBackup: !silent,
                stagedSpeakerAvatarAssets: stagedSpeakerAvatarAssets
            )
            let result = try TaptionFCPXMLProjectWriter().write(snapshot: saveSnapshot)
            replaceSelectedSrtURL(with: result.srtSidecarURL)
            loadedAISSProjectURL = result.projectURL
            reapAudioEnhancementPartials(projectURL: result.projectURL)
            if createsNewProjectBundle,
               let previousProjectURL = previousAudioEnhancementProjectURL,
               let source = audioEnhancementSessionOwner.sourceIdentity,
               let mediaURL = audioEnhancementSessionOwner.sourceMediaURL ?? selectedVideoURL {
                let copied = AudioEnhancementAssetStore.copyToProject(
                    from: previousProjectURL,
                    to: result.projectURL,
                    source: source,
                    sourceMediaURL: mediaURL
                )
                if !copied, audioEnhancementSessionOwner.featureCoordinator.state.isEnabled {
                    audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
                }
                logAutomation(
                    "audio_enhancement_project_save_copy",
                    fields: [
                        "source_project": .string(AutomationLogger.pathTail(previousProjectURL)),
                        "destination_project": .string(AutomationLogger.pathTail(result.projectURL)),
                        "status": .string(copied ? "ok" : "unavailable")
                    ]
                )
            }
            // The Release app saves FCPXML, not the legacy DEBUG `.aissproj`
            // snapshot. Export the current combined waveform/VAD cache here so
            // explicit Save and the single edit-mode Exit save both persist it.
            saveWaveformVADProjectAssetIfPossible(projectURL: result.projectURL)
            // rev430 atomic D: also bundle the canonical source waveform peaks so
            // a reopen restores the timeline waveform without re-decoding (long
            // media exceeds the global display cache cap and is never persisted
            // there). Independent of VAD, keyed by original media identity.
            saveProjectBundledWaveformPeaksIfPossible(projectURL: result.projectURL)
            // rev430 atomic E: bundle the timeline subtitle + clip FRAME sidecars
            // (sorted half-open ranges keyed by stable id) at the next monotonic
            // generation, bound to the exact canonical FCPXML + SRT just written,
            // so a valid reopen hydrates the frame arrays and prewarms the
            // subtitle/clip indexes instead of re-projecting every segment/clip.
            saveProjectTimelineFrameSidecarsIfPossible(
                result: result,
                savedSubtitles: subtitles,
                fps: videoState.normalizedFPS
            )
            let nleCacheTotalFrames = max(
                nleCacheClips.map(\.timelineEndFrame).max() ?? 0,
                FrameClockSync.maxUpperFrame(
                    for: subtitles,
                    fps: videoState.normalizedFPS
                )
            )
            let nleCacheFPS = videoState.normalizedFPS
            // Source-subtitle structure: a newly minted bundle opts in; the
            // marker plus every resident raw-caption domain and revision
            // overlay are persisted beside the other sidecar assets (each
            // asset commits payload first, manifest last). Gated no-op for
            // legacy in-place resaves.
            if createsNewProjectBundle {
                markSourceSubtitleStructureForNewProjectSession(
                    reason: "new_project_bundle_saved"
                )
            }
            persistSourceSubtitleStructureAssetsIfEnabled(projectURL: result.projectURL)
            projectEditableFinalTrackURL = result.srtSidecarURL
            if createdVideoOnlyBlankSubtitle, let blankSubtitle = subtitles.first {
                self.subtitles = subtitles
                selectedSubtitleID = blankSubtitle.id
            }
            // fcpxml-recent-routing: tag the recent entry as an FCPXML project so
            // reopening from Recent routes to loadFCPXMLProject instead of the
            // `.aissproj` reader (which failed with AISSProjectReaderError).
            // Owner B3 (07-18): the recent card shows the PROJECT FILE display name
            // (basename, extension stripped), NOT the linked video filename, so it
            // matches the Projects browser identity (which also strips the
            // extension of the project URL).
            recentProjects = recentProjectStore.recordProject(
                url: result.projectURL,
                autosaveContext: SubtitleAutosaveBackupStore.projectContext(for: result.projectURL),
                sourceKind: groupSession == nil ? .fcpxmlProject : .collectionChildProject,
                displayName: groupSession?.displayName ?? result.projectURL.deletingPathExtension().lastPathComponent,
                projectIdentity: groupSession?.projectIdentity
            )
            // Owner (build 670): commit the edit-point poster JPEG beside the
            // sidecar so the Home thumbnail shows this exact frame even on a
            // cold start with the media not yet restored (Photos-backed
            // projects). Fire-and-forget; never delays the save path.
            scheduleHomePosterCapture(reason: "project_saved:\(reason)")
            // Owner B3: instant autosave is invisible; only explicit saves post
            // the "saved" confirmation.
            if !silent {
                statusMessage = AppUIStrings.localProjectSavedMessage(result.projectURL.lastPathComponent)
            }
            resetSubtitleSaveBaseline()
            logAutomation(
                "fcpxml_project_saved",
                fields: [
                    "reason": .string(reason),
                    "project_filename": .string(AutomationLogger.pathTail(result.projectURL)),
                    "sidecar": .string(AutomationLogger.pathTail(result.sidecarURL)),
                    "srt": .string(AutomationLogger.pathTail(result.srtSidecarURL)),
                    "project_user_settings": .string(
                        AutomationLogger.pathTail(result.projectUserSettingsURL)
                    ),
                    "assets": .string(AutomationLogger.pathTail(result.assetsDirectoryURL)),
                    "manifest": .string(AutomationLogger.pathTail(result.manifestURL)),
                    "clip_count": .int(result.clipCount),
                    "subtitle_count": .int(result.subtitleCount),
                    "created_video_only_blank_subtitle": .bool(createdVideoOnlyBlankSubtitle),
                    "video_mode": .string(videoMode.rawValue),
                    "status": .string("ok")
                ]
            )
            // Publish the saved snapshot and its baseline before suspending.
            // Edits made while the optional cache writes must remain dirty.
            if let groupSession { try await groupSession.finishPublication(at: result.projectURL) }
            await persistProjectNLEClipEditCache(
                projectURL: result.projectURL,
                canonicalSRTURL: result.srtSidecarURL,
                savedClips: nleCacheClips,
                savedSubtitles: subtitles,
                savedTransitions: nleCacheTransitions,
                savedTransitionDetails: nleCacheTransitionDetails,
                fps: nleCacheFPS,
                totalFrames: nleCacheTotalFrames
            )
            return true
        } catch {
            statusMessage = AppUIStrings.localProjectSaveFailed(error.localizedDescription)
            logAutomation(
                "fcpxml_project_save_failed",
                fields: [
                    "reason": .string(reason),
                    "status": .string("error"),
                    "error": .string(error.localizedDescription)
                ]
            )
            return false
        }
    }

    nonisolated static func projectSubtitlesForFCPXMLSave(
        _ subtitles: [SubtitleSegment],
        videoDuration: TimeInterval
    ) -> [SubtitleSegment] {
        guard subtitles.isEmpty else { return subtitles }
        return [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: max(0.1, videoDuration),
                text: "",
                source: "video_only_project_placeholder"
            )
        ]
    }

    /// The name shown for the saved project in the Project menu / Recent list.
    /// Prefers the captured primary media title (`primaryMediaDisplayName`), then
    /// the primary clip's file name, and only then the plain `videoState.sourceName`.
    /// A multiclip timeline sets `videoState.sourceName` to the "N clips" timeline
    /// SOURCE label, which must NEVER become the project's name — the owner reported
    /// a saved multiclip whose Project menu showed the clip count instead of the
    /// file name (owner P1). Mirrors the FCPXML open path's recent-name resolution
    /// (`ContentViewModel+ProjectImports`), keeping open and save consistent.
    var savedProjectDisplayName: String {
        let primary = primaryMediaDisplayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !primary.isEmpty { return primary }
        let primaryClipName = (nleTimelineClips.first?.displayName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !primaryClipName.isEmpty { return primaryClipName }
        return videoState.sourceName
    }

    /// The managed `.fcpxml` destination for a Save action. Re-saves in place when
    /// the loaded project is already a managed `.fcpxml`; otherwise mints a new
    /// managed `<name>/<name>.fcpxml` lightweight folder in the app's project
    /// directory. Generated assets stay inside that folder while source media
    /// remains externally referenced.
    func fcpxmlProjectSaveURL() -> URL {
        if let groupSession = batchCaptionQueueEditorSession, groupSession.owns(loadedAISSProjectURL) {
            return groupSession.individualURL
        }
        if localProjectStore.isManagedProjectURL(loadedAISSProjectURL),
           let existing = loadedAISSProjectURL,
           existing.pathExtension.lowercased() == "fcpxml" {
            return existing.standardizedFileURL
        }
        let stem = exactLoadedMediaStem ?? localProjectNameCandidate
        return localProjectStore.newFCPXMLProjectURL(projectName: stem)
    }

    /// Save-action entry that saves the current video/NLE project as the native
    /// FCPXML (the default project format). Applies the common post-save cleanup;
    /// `saveProjectAsFCPXML` already resets the save baseline.
    @discardableResult
    func saveCurrentProjectAsFCPXMLForSaveAction(reason: String) async -> Bool {
        guard await saveProjectAsFCPXML(to: fcpxmlProjectSaveURL(), reason: reason) else {
            return false
        }
        isSRTExportPresented = false
        srtExportStatusBeforeRequest = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        removeAutosaveBackupIfPossible(reason: .explicitSave)
        await subtitleAutosaveBackupWriteTask?.value
        establishExplicitSaveHistoryCheckpoint()
        refreshPlaybackAfterExternalPresentation(reason: "fcpxml_project_save_success")
        return true
    }
}
