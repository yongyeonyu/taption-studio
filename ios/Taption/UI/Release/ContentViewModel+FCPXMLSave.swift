import Foundation
import FinalierDecorKit
import TaptionCoreEngine
import FinalierProjectFormatKit

extension ContentViewModel {
    /// Saves the current project as ONE complete `.finalier` generation. The
    /// immutable snapshot is captured on the main actor, the sidecar stores are
    /// brought up to date in the project's working set first, and the package
    /// then publishes everything with a single atomic commit; a failure leaves
    /// the previous generation readable. SRT/WebVTT/FCPXML are never written
    /// here (export derivatives only).
    @discardableResult
    func saveProjectAsFCPXML(to requestedURL: URL, reason: String, silent: Bool = false) async -> Bool {
        let deletionGeneration = projectDeletionGeneration
        let sessionGeneration = editorSessionGeneration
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
        let projectURL = FinalierProjectPaths.canonicalPackageURL(groupSession?.individualURL ?? requestedURL)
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
        #if DEBUG
        FCPXMLSaveTestSeams.videoDidResolve?(self)
        #endif
        guard !blocksPersistenceForNLEClipReorder(silent: silent) else {
            return false
        }
        guard deletionGeneration == projectDeletionGeneration,
              sessionGeneration == editorSessionGeneration else { return false }
        if let groupSession, !groupSession.owns(loadedAISSProjectURL) { return false }

        // A save that mints a package at a NEW location is a newly created
        // project: it adopts the previous working set and opts the source
        // subtitle structure in. An in-place resave keeps what it has.
        let createsNewProjectBundle =
            loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL) != projectURL
        let previousProjectURL = loadedAISSProjectURL
        if createsNewProjectBundle {
            if let previousProjectURL, FinalierProjectPaths.isPackageURL(previousProjectURL),
               !(await FinalierProjectStore.adoptWorkingSetOffMain(from: previousProjectURL, to: projectURL)) {
                // Without the previous working set the new package would be
                // published missing its blob-class assets (audio enhancement,
                // avatar packs). Stop before anything is written.
                let failure = CocoaError(.fileWriteUnknown).localizedDescription
                statusMessage = AppUIStrings.localProjectSaveFailed(failure)
                logAutomation(
                    "fcpxml_project_save_failed",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("error"),
                        "error": .string("working_set_adoption_failed")
                    ]
                )
                return false
            }
            // The adoption copy ran off the main actor; re-validate before
            // marking the new session.
            guard deletionGeneration == projectDeletionGeneration,
                  sessionGeneration == editorSessionGeneration else { return false }
            if let groupSession, !groupSession.owns(loadedAISSProjectURL) { return false }
            markSourceSubtitleStructureForNewProjectSession(
                reason: "new_project_bundle_saved"
            )
        }
        // Bring every blob-class sidecar up to date inside the working set BEFORE
        // the snapshot is captured. Nothing suspends between the capture below
        // and the baseline reset after publication, so edits made during these
        // awaits are part of the snapshot and edits after it stay dirty.
        saveWaveformVADProjectAssetIfPossible(projectURL: projectURL)
        await persistSourceSubtitleStructureAssetsAndWait(projectURL: projectURL)
        guard !blocksPersistenceForNLEClipReorder(silent: silent) else {
            return false
        }
        guard deletionGeneration == projectDeletionGeneration,
              sessionGeneration == editorSessionGeneration else { return false }
        if let groupSession, !groupSession.owns(loadedAISSProjectURL) { return false }

        // The stored list: this snapshot is written beside the stored clips,
        // hidden ones included, so projecting onto the drawn timeline would drop
        // a hidden clip's rows and slide the rest under the wrong footage.
        let correctedSubtitles = correctedStoredSubtitlesForCurrentFPS()
        let createdVideoOnlyBlankSubtitle = correctedSubtitles.isEmpty
        let subtitles = Self.projectSubtitlesForFCPXMLSave(
            correctedSubtitles,
            videoDuration: video.duration
        )
        let clips = nleTimelineClips
        let nleCacheTransitions = nleClipTransitions
        let nleCacheTransitionDetails = nleClipTransitionDetails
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
                subtitleStorage: "finalier_generation",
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

        let normalizedFPS = videoState.normalizedFPS
        let nleCacheTotalFrames = max(
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        )
        let transcriptSnapshot = transcriptStore.snapshot
        do {
            let stagedSpeakerAvatarAssets = try SpeakerAvatarProjectAssetStore.stage(
                configuration: subtitleStyleSettings
                    .speakerAvatarProjectConfiguration,
                projectURL: projectURL
            )
            let saveSnapshot = TaptionFinalierSaveSnapshot(
                destinationURL: projectURL,
                subtitles: subtitles,
                clips: clips,
                fps: normalizedFPS,
                totalFrames: max(
                    max(videoState.totalFrames, nleTimelineTotalFrames),
                    nleCacheTotalFrames
                ),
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
                subtitleTypingEffect: subtitleTypingEffect.pruned(to: subtitles),
                subtitleEmphasis: subtitleEmphasis.pruned(to: subtitles),
                decorDocument: decor.document,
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
                stagedSpeakerAvatarAssets: stagedSpeakerAvatarAssets,
                packageExistedAtCapture: FileManager.default.fileExists(
                    atPath: projectURL.appendingPathComponent(
                        TaptionFinalierPackageLayout.manifestFileName
                    ).path
                )
            )
            // The snapshot is immutable, so blob hashing, copies and fsync run
            // off the main actor, in capture order per package (an overlapping
            // autosave never commits over a newer save). The baseline is captured
            // HERE (the state the snapshot holds); edits made while publishing
            // stay dirty.
            var baseline = captureSaveBaseline()
            let outcome = try await FinalierProjectStore.publishInCaptureOrder(snapshot: saveSnapshot)
            // The generation is durable either way; only this session's state
            // is left alone when the project was deleted or swapped meanwhile.
            guard deletionGeneration == projectDeletionGeneration else { return false }
            guard sessionGeneration == editorSessionGeneration,
                  loadedAISSProjectURL == previousProjectURL else { return true }
            if let groupSession, !groupSession.owns(loadedAISSProjectURL) { return true }
            loadedAISSProjectURL = outcome.projectURL
            // The package has no SRT sidecar to point the SRT session at.
            selectedSrtURL = nil
            projectEditableFinalTrackURL = nil
            reapAudioEnhancementPartials(projectURL: outcome.projectURL)
            if createsNewProjectBundle {
                logAutomation(
                    "audio_enhancement_project_save_copy",
                    fields: [
                        "source_project": .string(
                            previousProjectURL.map(AutomationLogger.pathTail) ?? ""
                        ),
                        "destination_project": .string(AutomationLogger.pathTail(outcome.projectURL)),
                        "status": .string("working_set_adopted")
                    ]
                )
            }
            if createdVideoOnlyBlankSubtitle, self.subtitles.isEmpty, let blankSubtitle = subtitles.first {
                self.subtitles = subtitles
                selectedSubtitleID = blankSubtitle.id
                // The placeholder IS the saved subtitle state.
                baseline.subtitles = self.subtitles
                baseline.subtitleBaseline = SubtitleSavedChangeBaseline(timelineSubtitles)
            }
            // Owner B3 (07-18): the recent card shows the PROJECT display name
            // (basename, extension stripped), NOT the linked video filename, so it
            // matches the Projects browser identity.
            recentProjects = recentProjectStore.recordProject(
                url: outcome.projectURL,
                autosaveContext: SubtitleAutosaveBackupStore.projectContext(for: outcome.projectURL),
                sourceKind: groupSession == nil ? .finalierProject : .collectionChildProject,
                displayName: groupSession?.displayName
                    ?? outcome.projectURL.deletingPathExtension().lastPathComponent,
                projectIdentity: groupSession?.projectIdentity
            )
            // Owner (build 670): commit the edit-point poster JPEG so the Home
            // thumbnail shows this exact frame even on a cold start with the media
            // not yet restored (Photos-backed projects). Fire-and-forget; the
            // poster is a derived cache and never delays the save path.
            scheduleHomePosterCapture(reason: "project_saved:\(reason)")
            // Owner B3: instant autosave is invisible; only explicit saves post
            // the "saved" confirmation.
            if !silent {
                statusMessage = AppUIStrings.localProjectSavedMessage(outcome.projectURL.lastPathComponent)
            }
            // Publish the saved snapshot and its baseline before any further
            // suspension. Edits made while the optional cache writes run remain dirty.
            resetSubtitleSaveBaseline(to: baseline)
            // The published generation supersedes the recovery copy, silent
            // saves included; a stale copy must not outlive the head it was
            // captured on.
            // REVFIX1128 #5: an edit made while this save was publishing is
            // not in the generation. Its recovery copy must stay, re-bound to
            // the new head, until a later save holds it.
            if hasAutosaveEligibleEditChanges {
                performAutosaveBackup(reason: reason)
            } else {
                removeAutosaveBackup(
                    for: SubtitleAutosaveBackupStore.projectContext(for: outcome.projectURL),
                    reason: reason
                )
            }
            logAutomation(
                "fcpxml_project_saved",
                fields: [
                    "reason": .string(reason),
                    "project_filename": .string(AutomationLogger.pathTail(outcome.projectURL)),
                    "generation_sequence": .int(outcome.generation.sequence),
                    "generation_id": .string(outcome.generation.generationID.uuidString),
                    "clip_count": .int(outcome.clipCount),
                    "subtitle_count": .int(outcome.subtitleCount),
                    "conflict_head_count": .int(outcome.conflictHeadCount),
                    "created_video_only_blank_subtitle": .bool(createdVideoOnlyBlankSubtitle),
                    "status": .string("ok")
                ]
            )
            // Derived caches live in Caches and never block or invalidate the save.
            saveProjectBundledWaveformPeaksIfPossible(projectURL: outcome.projectURL)
            if let groupSession { try await groupSession.finishPublication(at: outcome.projectURL) }
            await persistProjectNLEClipEditCache(
                projectURL: outcome.projectURL,
                generationID: outcome.generation.generationID,
                savedClips: clips,
                savedSubtitles: subtitles,
                savedTransitions: nleCacheTransitions,
                savedTransitionDetails: nleCacheTransitionDetails,
                fps: normalizedFPS,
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

    /// The editor state a save snapshot was captured from. Restoring the
    /// baseline from it (not from the live state) keeps edits made while the
    /// publish ran off the main actor dirty.
    struct SaveBaselineCapture {
        var subtitles: [SubtitleSegment]
        var subtitleBaseline: SubtitleSavedChangeBaseline
        let styleBaseline: SubtitleStyleSettings
        let translationState: SubtitleTranslationProjectState
        let clips: [AISSProjectMappedClip]
        let fillerState: TaptionTimelineFillerState
        let transitions: [NLEClipTransition]
        let transitionDetails: [NLEClipTransitionDetails]
        let selectedNLEClipID: String?
        let primaryFPS: Double
        let cutBoundaries: [AISSProjectCutBoundary]
        let markers: [TaptionProjectMarkerRecord]
        let canvas: VideoCanvasDisplaySettings
        var typingEffect: SubtitleTypingEffectSettings = .empty
        var emphasis: SubtitleEmphasis = .empty
        var decorDocument = DecorDocument()
        let userSettings: TaptionProjectUserSettingsAsset
    }

    func captureSaveBaseline() -> SaveBaselineCapture {
        SaveBaselineCapture(
            subtitles: subtitles,
            subtitleBaseline: SubtitleSavedChangeBaseline(timelineSubtitles),
            styleBaseline: subtitleStyleSettings.normalized,
            translationState: subtitleTranslationState,
            clips: nleTimelineClips,
            fillerState: timelineFillerState,
            transitions: nleClipTransitions,
            transitionDetails: nleClipTransitionDetails,
            selectedNLEClipID: selectedNLEClipID,
            primaryFPS: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS),
            cutBoundaries: currentProjectCutBoundariesForPersistence(),
            markers: currentProjectMarkersForPersistence(),
            canvas: videoCanvasDisplaySettings,
            typingEffect: subtitleTypingEffect,
            emphasis: subtitleEmphasis,
            decorDocument: decor.document,
            userSettings: currentProjectUserSettingsAsset
        )
    }

    /// `resetSubtitleSaveBaseline()` against a captured state: the saved
    /// baseline is what was published; dirtiness is recomputed from the live
    /// state only where it differs from the capture.
    func resetSubtitleSaveBaseline(to capture: SaveBaselineCapture) {
        savedSubtitleBaseline = capture.subtitleBaseline
        savedSubtitleStyleBaseline = capture.styleBaseline
        savedSubtitleTranslationState = capture.translationState
        savedNLETimelineClips = capture.clips
        savedTimelineFillerState = capture.fillerState
        savedNLEClipTransitions = capture.transitions
        savedNLEClipTransitionDetails = capture.transitionDetails
        savedSelectedNLEClipID = capture.selectedNLEClipID
        savedNLETimelinePrimaryFPS = capture.primaryFPS
        savedCutBoundaries = capture.cutBoundaries
        savedMarkers = capture.markers
        savedVideoCanvasDisplaySettings = capture.canvas
        savedSubtitleTypingEffect = capture.typingEffect
        savedSubtitleEmphasis = capture.emphasis
        decor.markSaved(capture.decorDocument)
        savedProjectUserSettings = capture.userSettings
        // The published snapshot was built from the working set.
        hasUnpublishedAudioEnhancementAsset = false
        if subtitles == capture.subtitles,
           subtitleStyleSettings.normalized == capture.styleBaseline,
           subtitleTranslationState == capture.translationState {
            // Unchanged since capture: no full-document rescan is needed.
            unsavedSubtitleChanges = .empty
            hasUnsavedSubtitleStyleChanges = false
            hasUnsavedSubtitleTranslationChanges = false
        } else {
            unsavedSubtitleChanges = savedSubtitleBaseline.changes(in: subtitles)
            hasUnsavedSubtitleStyleChanges = subtitleStyleSettings.normalized != savedSubtitleStyleBaseline
            hasUnsavedSubtitleTranslationChanges = subtitleTranslationState != savedSubtitleTranslationState
        }
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        refreshMarkerUnsavedChanges(scheduleAutosave: false)
        refreshVideoCanvasDisplaySettingsUnsavedChanges(scheduleAutosave: false)
        refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
        refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        refreshNLETimelineUnsavedChanges(scheduleAutosave: false)
        refreshProjectUserSettingsUnsavedChanges(scheduleAutosave: false)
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

    /// The managed `.finalier` destination for a Save action. Re-saves in place
    /// when the loaded project is already a managed package; otherwise mints a
    /// new `<name>.finalier` package in the app's project directory. Source media
    /// stays an external, bookmarked reference.
    func fcpxmlProjectSaveURL() -> URL {
        if let groupSession = batchCaptionQueueEditorSession, groupSession.owns(loadedAISSProjectURL) {
            return groupSession.individualURL
        }
        if localProjectStore.isManagedProjectURL(loadedAISSProjectURL),
           let existing = loadedAISSProjectURL {
            return existing.standardizedFileURL
        }
        let stem = exactLoadedMediaStem ?? localProjectNameCandidate
        return localProjectStore.newFinalierProjectURL(projectName: stem)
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

#if DEBUG
/// REVFIX1128 #6 test seam: runs right after the save's first await
/// (the video lookup) returns.
@MainActor
enum FCPXMLSaveTestSeams {
    static var videoDidResolve: ((ContentViewModel) -> Void)?
}
#endif
