import Foundation
import TaptionCoreEngine
import TaptionProjectFormatKit

extension ContentViewModel {
    /// Installs the fully resolved FCPXML project state — the tail shared by the
    /// canonical parse slow path and the rev430 atomic E2 validated-frame-sidecar
    /// fast path. Both produce identical user-visible state (clips, subtitle
    /// text/timing/order, selection, playhead, markers, settings); the ONLY
    /// difference is the source of `plan.clips` / `plan.importedSubtitles` and
    /// that the fast path skips import normalization + overlap repair because the
    /// sidecar already stores the final, clean, stable-id arrays.
    func applyOpenedFCPXMLProject(_ plan: FCPXMLProjectOpenPlan) {
        clearCombinedAutoCaptionMenuRunSummary(reason: "project_open")
        beginSpeechAnalysisProjectTransition(reason: "fcpxml_project_open")
        let applyStartedUptime = ProcessInfo.processInfo.systemUptime
        let projectOpenTraceContext = currentProjectOpenTraceContext()
        var phaseStartedUptime = applyStartedUptime
        let url = plan.url
        let fps = plan.fps
        // rev431 atomic G: before deriving the primary media / building the player,
        // relocate any stale app-container `/Documents/` clip source (a reinstall
        // mints a new container UUID) onto the current Documents file. The primary
        // media below is derived from `clips.first`, and `replaceNLETimeline` leases
        // every clip source, so healing the whole array here keeps the primary and
        // all matching clip URLs coherent (a same-source split stays one identity).
        let clips = healingStaleApplicationContainerDocumentsClips(plan.clips)
        let assetState = plan.assetState
        let restoredFillerState = assetState?.timelineFillerState ?? .empty
        let clipTransitions = assetState?.clipTransitions ?? plan.clipTransitions
        let clipTransitionDetails = assetState?.clipTransitionDetails ?? []
        guard let clipTransitionDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                clipTransitionDetails,
                matching: clipTransitions
            ) else {
            logAutomation(
                "fcpxml_project_apply_refused",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "reason": .string("invalid_transition_details"),
                    "status": .string("refused")
                ]
            )
            return
        }
        let projectUserSettings = plan.projectUserSettings
        let persistedSubtitleStyle = projectUserSettings?.subtitleStyle
            ?? assetState?.subtitleStyle
        let unavailableSubtitleFontName: String? = {
            guard let persistedSubtitleStyle else { return nil }
            let registeredFonts = CustomFontLibraryCatalog.registeredSnapshot()
            return SubtitleStyleFontCatalog.firstUnavailableFontName(
                in: persistedSubtitleStyle,
                customSnapshot: registeredFonts
            )
        }()
        let activeEditorInterfaceSettings = editorInterfaceSettings.normalized
        let totalFrames = max(
            NLEClipTransitionEngineAdapter.projection(
                clips: clips,
                transitions: clipTransitions,
                detailsByPair: clipTransitionDetailsByPair
            ).totalFrames,
            restoredFillerState.totalFrames
        )
        let editEnvironment = assetState?.editEnvironment
        let restoredWorkspace = editEnvironment?.editor?.workspace
        let restoredPlayheadFrame: Int? = editEnvironment?.editor?.lastPlayheadFrame.flatMap { frame in
            guard frame >= 0, frame <= totalFrames else { return nil }
            return frame
        }
        let canonicalSRTURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: url)
        // Restore the saved selected clip only when its id still exists in the
        // reconstructed spine; otherwise select the first clip.
        let restoredSelectedClipID = editEnvironment?.editor?.selectedNLEClipID
            .flatMap { savedID in clips.contains(where: { $0.id == savedID }) ? savedID : nil }
            ?? clips.first?.id

        let primaryURL = clips.first?.sourceURL
        let mediaExists = primaryURL.map {
            $0.isFileURL && FileManager.default.fileExists(atPath: $0.path)
        } ?? false
        if !mediaExists {
            // A missing file or pending Photos restore must never display or
            // export the previous project's player and waveform. Clear only
            // transient media before installing this project's saved state.
            mediaOpenPreparationTask?.cancel()
            mediaOpenPreparationTask = nil
            photoLibraryVideoLoadRequestID = UUID()
            nleMultisourceCompositionGeneration += 1
            directProjectOpenPlayerPreparationTask?.cancel()
            directProjectOpenPlayerPreparationTask = nil
            nleMultisourceCompositionTask?.cancel()
            nleMultisourceCompositionTask = nil
            nleMultisourceCompositionInFlightRequest = nil
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
            pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
            pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
            playbackController.clear()
            player = nil
            setPlaybackActive(false)
            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedVideoURL = nil
            selectedPhotoLibraryVideoIdentifier = nil
            loadedMediaRuntimeOverrides = nil
            pendingNLETimelineMediaOpen = nil
            _ = beginMediaLoadSession()
            metadataLoadTask = nil
            waveformLoadState = .idle
            waveformVADProjectAssetResolvedCacheKey = nil
            activeTimelineScrubPreviewFrame = nil
            logAutomation(
                "project_open_unresolved_media_preview_cleared",
                fields: fieldsWithProjectOpenTrace([
                    "project": .string(AutomationLogger.pathTail(url)),
                    "status": .string("awaiting_project_source")
                ], context: projectOpenTraceContext)
            )
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "apply_plan_and_source_healing",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "fast_path": .bool(plan.isFastPath),
                "clip_count": .int(clips.count),
                "segment_count": .int(plan.importedSubtitles.count),
                "media_exists": .bool(mediaExists)
            ]
        )

        // Hydrate the saved audio selection before `replaceNLETimeline` chooses
        // its direct-source or composition route. A valid derivative is reused;
        // a missing/tampered derivative leaves the canonical source selected.
        loadedAISSProjectURL = plan.persistsSourceProject ? url : nil
        if plan.persistsSourceProject, mediaExists, let primaryURL {
            restoreAudioEnhancementOnProjectOpen(
                projectURL: url,
                sourceMediaURL: primaryURL
            )
        }

        // `replaceNLETimeline` reconciles per-clip runtime assets and rebuilds
        // the multisource player, but does not set `videoState` — set it first
        // (mirrors `applyProjectTimelineMetadata`).
        // Player preparation captures the presentation position. Seed the saved
        // frame before scheduling it so async readiness cannot restore frame 0
        // over the synchronous workspace seek below.
        videoState = VideoPresentationState(
            currentTime: FrameClockSync.time(for: restoredPlayheadFrame ?? 0, fps: fps),
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: restoredPlayheadFrame ?? 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: clips.first?.sourceSize ?? .zero,
            sourceName: clips.first?.displayName ?? url.deletingPathExtension().lastPathComponent
        )

        // Record the primary source (persistence + security scope) only when it
        // exists on disk; `replaceNLETimeline` leases each clip source itself.
        if mediaExists, let primaryURL {
            replaceSelectedVideoURL(with: primaryURL)
        }

        guard replaceNLETimeline(
            with: clips,
            selectedClipID: restoredSelectedClipID,
            primaryFPS: fps,
            transitions: clipTransitions,
            transitionDetails: clipTransitionDetails,
            fillerState: restoredFillerState,
            preservesExistingSpeechRanges: true
        ) else {
            return
        }
        // The title belongs to this successfully installed project, just like
        // its clip spine. Keeping the previous media title makes both the
        // header and Recent entry describe the project that was closed.
        primaryMediaDisplayName = clips.first?.displayName
            ?? url.deletingPathExtension().lastPathComponent
        wordCorrectionLearning.restore(plan.recognitionBaseline)
        unsupportedTransitionImportLocations = plan.unsupportedTransitionLocations
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: clips,
            cutBoundaries: [],
            totalFrames: totalFrames
        ).merging((assetState?.cutEvidence ?? []).compactMap { evidence in
            guard let kind = TimelineCutBoundaryCandidate.Kind(rawValue: evidence.kind) else {
                return nil
            }
            return TimelineCutBoundaryCandidate(
                frame: evidence.frame,
                kind: kind,
                origin: evidence.origin.flatMap(TimelineCutBoundaryCandidate.Origin.init(rawValue:))
                    ?? .legacy
            )
        })
        // Marker state belongs to the opened project. A standalone FCPXML has
        // no Taption sidecar and must clear markers from the previous project.
        applyLoadedProjectMarkers(assetState?.markers ?? [])
        let loadedTranscriptAnalysis = plan.persistsSourceProject && !plan.projectAssetStateWasReset
            ? try? TaptionFCPXMLProjectAssetsReader.validatedSpeechTimelineAnalysis(for: url)
            : nil
        transcriptStore.replace(
            analysis: loadedTranscriptAnalysis,
            provenances: assetState?.speechAnalysisProvenances ?? []
        )
        applyDefaultProjectUserSettingsForProjectOpen()
        // The asynchronous composition waveform reload must retain this
        // project's saved VAD, including an empty result. A project without
        // speech metadata must not inherit ranges from the previous document.
        waveformSpeechRanges = assetState?.speechRanges ?? []
        // Direct-source playback reloads only peaks, so it cannot repair the
        // previous project's completed VAD state later. Publish this project's
        // state now; saved empty results remain authoritative via provenance.
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        var missingSpeakerAvatarPackCount = 0
        if let assetState {
            if let projectUserSettings {
                subtitleStyleSettings = projectUserSettings.subtitleStyle.normalized
                videoCanvasDisplaySettings = projectUserSettings.videoCanvasDisplaySettings
                clipAnalysisPrecisionStep = projectUserSettings.clipAnalysisPrecisionStep
                autoCutBoundaryDuringVADEnabled =
                    projectUserSettings.autoCutBoundaryDuringVADEnabled
                subtitleAutoSnapToCutEnabled =
                    projectUserSettings.subtitleAutoSnapToCutEnabled
                silenceCutSplitEnabled = projectUserSettings.silenceCutSplitEnabled
                silenceCutAutoDeleteEnabled = projectUserSettings.silenceCutAutoDeleteEnabled
                silenceCutMinimumSeconds = projectUserSettings.silenceCutMinimumSeconds
                silenceCutSpeechGuardSeconds = projectUserSettings.silenceCutSpeechGuardSeconds
                autoCaptionAlignsCutsAndGapsOnStart =
                    projectUserSettings.autoCaptionAlignsCutsAndGapsOnStart
                if !isBatchCaptionQueueWorker {
                    AutoCaptionSettingsStore.saveCutGapAlignmentEnabled(
                        projectUserSettings.autoCaptionAlignsCutsAndGapsOnStart
                    )
                    TrackpadPreciseScrubRatePolicy.setConfiguredRate(
                        CGFloat(projectUserSettings.trackpadDetailSearchRate)
                    )
                    SpeakerDiarizationEngineSelectionStore.saveSelectedEngine(
                        SpeakerDiarizationEngineID.normalized(
                            projectUserSettings.speakerDiarizationEngineID
                        ) ?? .fallback
                    )
                }
            } else {
                // Backward compatibility for projects saved before the dedicated
                // project-settings asset existed.
                subtitleStyleSettings = assetState.subtitleStyle.normalized
                videoCanvasDisplaySettings = assetState.videoCanvasDisplaySettings
            }
            missingSpeakerAvatarPackCount = restoreProjectSpeakerAvatarPacks(
                projectURL: plan.persistsSourceProject ? url : nil
            )
        }
        let resolvedEditorInterfaceSettings =
            projectUserSettings?.editorInterfaceSettings.normalized
            ?? activeEditorInterfaceSettings
        if editorInterfaceSettings != resolvedEditorInterfaceSettings {
            editorInterfaceSettings = resolvedEditorInterfaceSettings
        }
        var settingsResolutionFields = editorInterfaceSettingsAutomationFields(
            for: editorInterfaceSettings,
            status: "ok"
        )
        settingsResolutionFields["source"] =
            .string(projectUserSettings == nil ? "active_application_settings" : "project_settings")
        settingsResolutionFields["settings_preserved"] =
            .bool(editorInterfaceSettings == resolvedEditorInterfaceSettings)
        settingsResolutionFields["project_settings_present"] =
            .bool(projectUserSettings != nil)
        settingsResolutionFields["project_accent_theme"] = .string(
            projectUserSettings?.editorInterfaceSettings.accentTheme.rawValue
                ?? ""
        )
        logAutomation(
            "editor_settings_project_open_resolved",
            fields: settingsResolutionFields
        )
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "apply_timeline_and_settings",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "timeline_clip_count": .int(nleTimelineClips.count),
                "total_frames": .int(totalFrames)
            ]
        )

        // Fast path: the sidecar already stores the final, overlap-repaired,
        // renumbered subtitles with their stable UUIDs — install them verbatim.
        // Slow path: normalize the freshly parsed import (quantization/silence/
        // renumber) exactly as before.
        pendingSubtitleTimelineEditScript = .unsupported
        pendingPreparedProjectOpenTimelinePresentation =
            plan.preparedTimelinePresentation
        subtitles = plan.isFastPath
            ? plan.importedSubtitles
            : normalizedImportedSubtitles(
                plan.importedSubtitles,
                fps: currentImportedSubtitleNormalizationFPS
            )
        // `subtitles.didSet` consumes this typed one-shot synchronously. Clear
        // it as a fail-safe if an observer/equality change ever skips didSet.
        pendingPreparedProjectOpenTimelinePresentation = nil
        selectedSubtitleID = TaptionProjectWorkspaceRestorePolicy.selectedSubtitleID(
            workspace: restoredWorkspace,
            subtitles: subtitles,
            fps: fps,
            fallbackPlayheadFrame: restoredPlayheadFrame
        )
        // Owner B5 (07-18): every project open starts at the triangle zoom preset
        // (the minimum editable zoom = one zoom-window duration visible),
        // regardless of the prior session's saved viewport zoom. Zoom is pure
        // viewport state and does not touch subtitle/media timing, so the saved
        // `timelineZoomScale` is intentionally discarded on open.
        let triangleTotalDuration = FrameTimeQuantizer.time(
            for: totalFrames,
            fps: fps
        )
        timelineZoomScale = TimelineZoomState.triangleZoomScale(
            totalDuration: triangleTotalDuration,
            visibleSeconds: editorInterfaceSettings.zoomWindowDurationSeconds
        )
        #if DEBUG
        // Exact 0/50/100 physical-device benchmark seam. This runs after the
        // owner-defined triangle default so the real project-open path, rather
        // than a synthetic fixture, owns the measured timeline.
        if let benchmarkZoomPercent = TimelineZoomState
            .requestedPhysicalBenchmarkDisplayPercent() {
            timelineZoomScale = TimelineZoomState.scale(
                forDisplayPercent: benchmarkZoomPercent
            )
        }
        #endif
        timelineViewportContentOffsetX = TaptionProjectWorkspaceRestorePolicy.viewportContentOffsetX(
            workspace: restoredWorkspace
        )
        persistedTimelineSliceEditTarget = TaptionProjectWorkspaceRestorePolicy.editTarget(
            workspace: restoredWorkspace
        )
        lastPlaybackActiveSubtitleID = nil
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "apply_subtitles_workspace_and_history",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "segment_count": .int(subtitles.count),
                "selected_subtitle_present": .bool(selectedSubtitleID != nil)
            ]
        )

        // fcpxml-reopen-video-reconnect: `asset src` only carries a best-effort
        // file URL, so a saved project whose real source is a Photos-library video
        // reopened as "No video loaded" (and subtitles then rendered without an
        // fps/duration anchor). The sidecar records the true media identity — when
        // the raw file path did not resolve, restore the Photos-library source so
        // reopening reconnects the video exactly like the `.aissproj` path does.
        let projectPhotoLibraryIdentifier =
            editEnvironment?.media?.photoLibraryIdentifier?.nilIfEmpty
        if !mediaExists,
           let photoIdentifier = projectPhotoLibraryIdentifier {
            // Select the identifier first (as the `.aissproj` path does) so the
            // async restore's identity guard matches and the video actually attaches.
            replaceSelectedPhotoLibraryVideo(with: photoIdentifier)
            restorePhotoLibraryVideoForProjectLoad(
                localIdentifier: photoIdentifier,
                projectURL: url,
                projectDisplayName: url.deletingPathExtension().lastPathComponent
            )
        }

        // fcpxml-reopen-subtitle-overlap: FCPXML round-trips subtitle times through
        // rational frame values, which can reintroduce 1-frame overlaps that render
        // every affected row red ("자막 전부 오류"). The `.aissproj` path already runs
        // the overlap auto-repair on load (`project_load`); FCPXML did not, so the
        // overlaps only cleared once the video attached (`video_metadata` context).
        // Run the same repair here so reopening a saved FCPXML project shows clean
        // subtitles immediately, with or without the video reconnected. The fast
        // path skips it — the sidecar frames are already the post-repair truth (no
        // rational round-trip happened), so repair would be a guaranteed no-op.
        if !plan.isFastPath {
            _ = autoRepairImportedSubtitleErrorsIfNeeded(context: "fcpxml_load")
        }

        // Restore the saved playhead (edit status) when it lands inside the
        // timeline; frame 0 / out-of-range leaves the default start position.
        if let playheadFrame = restoredPlayheadFrame, playheadFrame > 0 {
            seek(toFrame: playheadFrame, exact: true, clearsSelection: false)
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "apply_runtime_media_and_playhead",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "media_exists": .bool(mediaExists),
                "photos_restore_requested": .bool(
                    !mediaExists && projectPhotoLibraryIdentifier != nil
                ),
                "restored_playhead_frame": .int(restoredPlayheadFrame ?? 0)
            ]
        )

        if plan.persistsSourceProject {
            restoreAudioEnhancementOnProjectOpen(
                projectURL: url,
                sourceMediaURL: primaryURL
            )
            // Source-subtitle structure: reset the previous session's captions
            // synchronously, then adopt the structure ONLY when this bundle
            // carries the explicit marker (in which case the persisted raw
            // domain + revision overlay hydrate in the background). A legacy
            // bundle has no marker and keeps the classic pipeline untouched.
            adoptSourceSubtitleStructureFromProjectMarker(projectURL: url)
            AISSProjectVADAssetStore.restoreAsset(projectURL: url)
            restoreProjectSpeakerRecognitionIfAvailable(projectURL: url)
            restoreSubtitleTranslationTracksIfAvailable(projectURL: url)
            if FileManager.default.fileExists(atPath: canonicalSRTURL.path) {
                replaceSelectedSrtURL(with: canonicalSRTURL)
                projectEditableFinalTrackURL = canonicalSRTURL
            }
        } else {
            clearSubtitleTranslationTracks()
            // Non-persisting open (imported foreign content): no bundle, no
            // marker — the structure stays off until a first save mints a new
            // project bundle.
            resetSourceSubtitleDomainSession(reason: "fcpxml_open_unpersisted")
            selectedSrtURL = nil
            projectEditableFinalTrackURL = nil
        }
        // fcpxml-recent-routing: record the opened FCPXML in Recent tagged as an
        // FCPXML project (so a later Recent tap routes to loadFCPXMLProject, not the
        // `.aissproj` reader) with the video title rather than the `.fcpxml` filename.
        let recentDisplayName: String = {
            let primary = primaryMediaDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !primary.isEmpty { return primary }
            return clips.first?.displayName ?? videoState.sourceName
        }()
        if plan.persistsSourceProject {
            recentProjects = recentProjectStore.recordProject(
                url: url,
                autosaveContext: SubtitleAutosaveBackupStore.projectContext(for: url),
                sourceKind: .fcpxmlProject,
                displayName: recentDisplayName
            )
            logAutomation(
                "recent_project_recorded_on_open",
                fields: [
                    "source": .string("fcpxml_load"),
                    "display_name": .string(recentDisplayName),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("ok")
                ]
            )
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "apply_persistence_and_recent_project",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "persists_source_project": .bool(plan.persistsSourceProject),
                "recent_count": .int(recentProjects.count)
            ]
        )

        let displayTitle = url.deletingPathExtension().lastPathComponent
        // rev430 atomic E/E2: on a valid reopen, hydrate the frame arrays and
        // prewarm the in-memory indexes directly from the persisted subtitle/clip
        // frame sidecars. The fast path already hydrated the arrays before this
        // applicator ran, so it only (re)installs the synced-clip index eagerly; the
        // slow path validates the sidecar against the freshly parsed canonical
        // arrays (no partial trust) before eagerly installing. Either way the
        // FrameClockSegmentIndex + TimelineCache are installed by the prewarm below,
        // which reuses the just-installed subtitles/clips (no re-projection parse).
        let frameSidecarHydrated: Bool
        if plan.isFastPath {
            if nleTimelineClips.count > 1 {
                nleSyncedClipIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: nleTimelineClips)
            }
            frameSidecarHydrated = true
        } else if plan.persistsSourceProject {
            frameSidecarHydrated = hydrateProjectTimelineFrameSidecarsIfPossible(
                url: url,
                canonicalSubtitles: subtitles,
                canonicalClips: nleTimelineClips,
                expectedFillerState: restoredFillerState,
                fps: fps
            )
        } else {
            frameSidecarHydrated = false
        }
        if plan.persistsSourceProject {
            let cacheTotalFrames = max(
                nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
                restoredFillerState.totalFrames,
                FrameClockSync.maxUpperFrame(for: subtitles, fps: fps)
            )
            scheduleProjectNLEClipEditCacheHydration(
                projectURL: url,
                canonicalSubtitles: subtitles,
                canonicalClips: nleTimelineClips,
                transitions: nleClipTransitions,
                transitionDetails: nleClipTransitionDetails,
                fps: fps,
                totalFrames: cacheTotalFrames
            )
        } else {
            nleClipEditProjectionCacheHydrationTask?.cancel()
            nleClipEditProjectionCacheHydrationTask = nil
            nleClipEditProjectionCache = nil
        }
        // The degraded-open notice must survive to the end of the load —
        // stamping it at validation time got overwritten by this loaded
        // message before the user could read it (Dex device run).
        prewarmLoadedProjectEditingRuntime(
            source: frameSidecarHydrated
                ? "fcpxml_project_load_frame_sidecar"
                : "fcpxml_project_load"
        )
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "apply_frame_indexes_and_editing_prewarm",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "frame_sidecar_hydrated": .bool(frameSidecarHydrated),
                "timeline_cache_ready": .bool(timelineCache != nil),
                "clip_index_ready": .bool(
                    nleTimelineClips.count <= 1 || nleSyncedClipIndex != nil
                )
            ]
        )
        if missingSpeakerAvatarPackCount > 0 {
            statusMessage = AppUIStrings.speakerAvatarPackMissingWarning(
                missingSpeakerAvatarPackCount
            )
        } else {
            if assetState == nil && plan.projectAssetStateWasReset {
                statusMessage = AppUIStrings.projectAssetStateResetMessage
            } else if unavailableSubtitleFontName != nil {
                statusMessage = AppUIStrings.subtitleStyleFontUnavailableMessage
            } else {
                statusMessage = AppUIStrings.projectLoadedMessage(
                    displayTitle,
                    subtitleCount: subtitles.count
                )
            }
        }
        markProjectShellInteractiveIfNeeded(
            projectURL: url,
            subtitleCount: subtitles.count
        )
        markProjectSubtitlesFirstPaintedIfNeeded(
            projectURL: url,
            subtitleCount: subtitles.count
        )
        if !mediaExists, projectPhotoLibraryIdentifier == nil {
            markProjectOpenNoRuntimeMediaIfNeeded(reason: "fcpxml_project_without_runtime_media")
        }
        logAutomation(
            "fcpxml_project_loaded",
            fields: [
                "filename": .string(AutomationLogger.pathTail(url)),
                "clip_count": .int(clips.count),
                "segment_count": .int(subtitles.count),
                "subtitle_source": .string(plan.subtitleSource),
                "fast_path": .bool(plan.isFastPath),
                "total_frames": .int(totalFrames),
                "media_attached": .bool(mediaExists),
                "edit_environment": .bool(editEnvironment != nil),
                "asset_manifest_validated": .bool(assetState != nil),
                "workspace_restored": .bool(restoredWorkspace != nil),
                "workspace_selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "workspace_zoom_scale": .double(timelineZoomScale),
                "workspace_viewport_offset_x": .double(timelineViewportContentOffsetX),
                "workspace_edit_target": .string(persistedTimelineSliceEditTarget.rawValue),
                "subtitle_font_fallback": .string(unavailableSubtitleFontName ?? ""),
                "status": .string("ok")
            ]
        )
        _ = logProjectOpenMainActorPhase(
            "apply_visible_shell_published",
            source: "fcpxml_project_apply",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: applyStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "fast_path": .bool(plan.isFastPath),
                "segment_count": .int(subtitles.count),
                "total_frames": .int(totalFrames)
            ]
        )
        // Pre-`48a97fca1` frame-143 damage OFFER. Queued for the next main-actor
        // turn, so it adds nothing to the measured open path above.
        scheduleSubtitleDamageScanAfterProjectOpen(context: "fcpxml_project_open")
        ensureVADDisplayAnalysisIfNeeded(reason: "project_open_ready")
    }

}
private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
