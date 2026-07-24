import AVFoundation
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

    func handlePhotoLibraryVideoSelection(localIdentifier: String?) async {
        let requestID = UUID()
        photoLibraryVideoLoadRequestID = requestID
        selectedPhotoLibraryVideoIdentifier = localIdentifier
        statusMessage = AppUIStrings.photoVideoOpeningMessage
        logAutomation(
            "photo_video_open_requested",
            fields: [
                "source": .string("photo_library"),
                "has_identifier": .bool(localIdentifier?.isEmpty == false),
                "status": .string("requested")
            ]
        )

        do {
            let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            guard photoLibraryVideoLoadRequestID == requestID else { return }
            loadPhotoLibraryVideo(video)
        } catch {
            guard photoLibraryVideoLoadRequestID == requestID else { return }
            handlePhotoLibraryVideoOpenFailure(error)
        }
    }

    func handlePhotoLibraryVideoSelections(localIdentifiers: [String]) async {
        let orderedIdentifiers = localIdentifiers.filter { !$0.isEmpty }
        guard orderedIdentifiers.count > 1 else {
            await handlePhotoLibraryVideoSelection(localIdentifier: orderedIdentifiers.first)
            return
        }

        let requestID = UUID()
        photoLibraryVideoLoadRequestID = requestID
        selectedPhotoLibraryVideoIdentifier = orderedIdentifiers.first
        statusMessage = AppUIStrings.photoVideoOpeningMessage
        logAutomation(
            "photo_video_open_requested",
            fields: [
                "source": .string("photo_library_batch"),
                "selected_count": .int(orderedIdentifiers.count),
                "has_identifier": .bool(true),
                "status": .string("requested")
            ]
        )

        var loadedVideos: [PhotoLibraryVideoPlaybackAsset] = []
        loadedVideos.reserveCapacity(orderedIdentifiers.count)
        var failedIdentifiers: [String] = []
        for identifier in orderedIdentifiers {
            do {
                let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
                guard photoLibraryVideoLoadRequestID == requestID else { return }
                loadedVideos.append(video)
            } catch {
                guard photoLibraryVideoLoadRequestID == requestID else { return }
                failedIdentifiers.append(identifier)
            }
        }

        guard !loadedVideos.isEmpty else {
            handlePhotoLibraryVideoOpenFailure(
                NSError(
                    domain: "TaptionPhotoLibraryBatchImport",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Unable to open selected videos."]
                )
            )
            return
        }
        loadPhotoLibraryVideosAsNLEMulticlip(loadedVideos)
        logAutomation(
            "photo_video_batch_loaded",
            fields: [
                "source": .string("photo_library_batch"),
                "requested_count": .int(orderedIdentifiers.count),
                "loaded_count": .int(loadedVideos.count),
                "failed_count": .int(failedIdentifiers.count),
                "failed_identifiers": .string(failedIdentifiers.joined(separator: ",")),
                "status": .string(failedIdentifiers.isEmpty ? "ok" : "partial")
            ]
        )
    }

    func preparePhotoLibraryVideoImport() async -> Bool {
        do {
            try await PhotoLibraryVideoPlaybackPipeline.ensureReadAccess()
            return true
        } catch {
            handlePhotoLibraryVideoOpenFailure(error)
            return false
        }
    }

    func handlePhotoLibraryVideoOpenFailure(_ error: Error) {
        selectedPhotoLibraryVideoIdentifier = nil
        statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
        logAutomation(
            "photo_video_open_failed",
            fields: [
                "source": .string("photo_library"),
                "status": .string("error"),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    func loadAISSProject(from url: URL) {
        projectOpenLoadTask?.cancel()
        projectOpenLoadTask = nil
        loadAISSProject(from: url, preloadedResult: nil)
    }

    func loadAISSProject(
        from url: URL,
        preloadedResult: AISSProjectEditableTrackLoadResult?
    ) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try preloadedResult ?? projectEditableTrackLoader(url)
            let mapped = result.mappedFields
            let finalSubtitles = normalizedImportedSubtitles(
                result.subtitles,
                fps: currentImportedSubtitleNormalizationFPS
            )
            let loadedSidecar = loadSubtitleMetadataSidecarIfPresent(
                alongside: result.trackURL,
                context: "project_load"
            )
            let appliedProjectMetadata = applyLoadedSubtitleMetadataSidecar(
                loadedSidecar,
                to: finalSubtitles,
                sourceURL: result.trackURL,
                context: "project_load"
            )

            videoCanvasDisplaySettings = mapped.videoCanvasDisplaySettings
            let mediaURL = mapped.mediaAsset?.url
            let photoLibraryVideoIdentifier = projectPhotoLibraryVideoIdentifier(
                mapped: mapped,
                mediaURL: mediaURL
            )
            let usesProjectNLETimeline = mapped.mode.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() == "multiclip" || mapped.clips.count > 1
            var pendingPhotoLibraryProjectRestore: (identifier: String, displayName: String)?
            var pendingFileProjectMediaLoadURL: URL?
            var projectOpenRuntimeMediaWillAttach = false
            var projectOpenNoRuntimeMediaReason = "metadata_only"

            if let mediaURL,
               mediaURL.scheme?.lowercased() != "ph",
               FileManager.default.fileExists(atPath: mediaURL.path) {
                if usesProjectNLETimeline {
                    replaceSelectedVideoURL(with: mediaURL)
                    applyProjectTimelineMetadata(mapped)
                    projectOpenNoRuntimeMediaReason = "nle_timeline_selection_only"
                } else {
                    projectOpenRuntimeMediaWillAttach = true
                    pendingFileProjectMediaLoadURL = mediaURL
                }
            } else if let photoLibraryVideoIdentifier {
                // Owner-requested access algorithm: confirm/request Photos
                // permission the moment a photo-library project opens so a
                // denied/limited library surfaces recovery UI instead of a
                // silently broken project.
                Task { @MainActor [weak self] in
                    await self?.ensurePhotoLibraryReadAccess(context: "project_open")
                }
                replaceSelectedPhotoLibraryVideo(with: photoLibraryVideoIdentifier)
                applyProjectTimelineMetadata(mapped)
                if shouldRestorePhotoLibraryVideoDirectlyForProjectLoad(
                    mapped: mapped,
                    usesProjectNLETimeline: usesProjectNLETimeline,
                    photoLibraryVideoIdentifier: photoLibraryVideoIdentifier
                ) {
                    projectOpenRuntimeMediaWillAttach = true
                    // Timeline-clip-source restore: the identifier was recovered
                    // from a timeline clip's ph:// source, so the manifest's
                    // primary path is a dead file and the clip's derived name is
                    // an opaque Photos identifier tail (e.g. "001"). Present the
                    // project's own title instead of either junk name.
                    let identifierCameFromTimelineClips =
                        Self.normalizedPhotoLibraryIdentifier(mapped.photoLibraryVideoIdentifier) == nil
                        && mediaURL.flatMap(Self.photoLibraryIdentifier(from:)) == nil
                    let restoreDisplayName: String
                    if identifierCameFromTimelineClips, mapped.clips.count == 1 {
                        restoreDisplayName = mapped.title.isEmpty
                            ? url.deletingPathExtension().lastPathComponent
                            : mapped.title
                        videoState.sourceName = restoreDisplayName
                    } else {
                        restoreDisplayName = mapped.mediaAsset?.displayName ?? mapped.title
                    }
                    pendingPhotoLibraryProjectRestore = (
                        photoLibraryVideoIdentifier,
                        restoreDisplayName
                    )
                } else {
                    projectOpenNoRuntimeMediaReason = "photo_library_restore_deferred_to_nle"
                    logAutomation(
                        "project_photo_video_restore_deferred_to_nle",
                        fields: fieldsWithProjectOpenTrace([
                            "project": .string(AutomationLogger.pathTail(url)),
                            "clip_count": .int(mapped.clips.count),
                            "source": .string("photo_library_project"),
                            "status": .string("deferred")
                        ], context: currentProjectOpenTraceContext())
                    )
                }
            } else {
                projectOpenNoRuntimeMediaReason = "project_metadata_only"
                applyProjectTimelineMetadata(mapped)
            }

            replaceSelectedSrtURL(with: result.trackURL)
            subtitles = appliedProjectMetadata.subtitles
            subtitleStyleSettings = appliedProjectMetadata.styleSettings
            dismissedSubtitleImportRepairFingerprint = nil
            subtitleImportRepairPrompt = nil
            needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: "project_load")
            autoRepairImportedSubtitleErrorsIfNeeded(context: "project_load")
            projectReferenceTracks = result.referenceTracks
            loadedAISSProjectURL = url
            AISSProjectVADAssetStore.restoreAsset(projectURL: url)
            projectEditableFinalTrackURL = result.trackURL
            reacquireSelectedFileSecurityScopes()
            recentProjects = recentProjectStore.recordProject(
                url: url,
                autosaveContext: SubtitleAutosaveBackupStore.projectContext(for: url)
            )
            selectedSubtitleID = nil
            lastPlaybackActiveSubtitleID = nil
            pendingPlaybackSelectionSyncID = nil
            playbackBoundaryTransactionIndex = 0
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()
            prewarmLoadedProjectEditingRuntime(source: "aiss_project_load")
            let displayTitle = mapped.title.isEmpty ? url.deletingPathExtension().lastPathComponent : mapped.title
            statusMessage = AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
            markProjectShellInteractiveIfNeeded(
                projectURL: url,
                subtitleCount: subtitles.count
            )
            markProjectSubtitlesFirstPaintedIfNeeded(
                projectURL: url,
                subtitleCount: subtitles.count
            )
            let projectLoadedTraceContext = currentProjectOpenTraceContext()
            if let pendingFileProjectMediaLoadURL {
                loadVideo(from: pendingFileProjectMediaLoadURL)
                statusMessage = AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
            }
            if !projectOpenRuntimeMediaWillAttach {
                markProjectOpenNoRuntimeMediaIfNeeded(reason: projectOpenNoRuntimeMediaReason)
            }
            logAutomation(
                "project_loaded",
                fields: fieldsWithProjectOpenTrace([
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "title": .string(mapped.title),
                    "final_srt": .string(AutomationLogger.pathTail(result.trackURL)),
                    "segment_count": .int(subtitles.count),
                    "reference_track_count": .int(mapped.referenceTextTracks.count),
                    "readable_reference_track_count": .int(result.referenceTracks.filter { $0.isReadable }.count),
                    "reference_segment_count": .int(result.referenceTracks.reduce(0) { $0 + $1.preservedSegmentCount }),
                    "total_frames": .int(mapped.totalFrames),
                    "last_playhead_frame": .int(mapped.lastPlayheadFrame),
                    "status": .string("ok")
                ], context: projectLoadedTraceContext)
            )
            if let pendingPhotoLibraryProjectRestore {
                restorePhotoLibraryVideoForProjectLoad(
                    localIdentifier: pendingPhotoLibraryProjectRestore.identifier,
                    projectURL: url,
                    projectDisplayName: pendingPhotoLibraryProjectRestore.displayName
                )
            }
            logAutomation(
                "recent_project_recorded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("ok")
                ]
            )
        } catch {
            reportAISSProjectLoadFailure(error, url: url)
        }
    }

    /// The fully resolved inputs for opening a Taption-authored FCPXML project,
    /// produced by EITHER the rev430 atomic E2 validated-frame-sidecar fast path
    /// (zero FCPXML/SRT parsing) or the canonical parse/reconstruct slow path.
    /// `applyOpenedFCPXMLProject` installs identical user-visible state from either.
    struct FCPXMLProjectOpenPlan {
        let url: URL
        let fps: Double
        let clips: [AISSProjectMappedClip]
        /// Slow path: freshly parsed subtitles to normalize. Fast path: the final,
        /// overlap-repaired, stable-id subtitles hydrated straight from the sidecar.
        let importedSubtitles: [SubtitleSegment]
        let subtitleSource: String
        let assetState: TaptionFCPXMLProjectAssetState?
        let projectUserSettings: TaptionProjectUserSettingsAsset?
        let projectAssetStateWasReset: Bool
        /// False for third-party imports that must become an unsaved Taption
        /// session rather than treating the selected source file as writable.
        let persistsSourceProject: Bool
        /// True only for the pre-parse sidecar fast path: skips import
        /// normalization + overlap repair (the sidecar is already the final truth).
        let isFastPath: Bool
    }

    /// Opens a Taption-authored FCPXML as a project — the native FCPXML open
    /// path (ACTION_ITEMS item#2). Parses the spine + titles back into the
    /// in-app clip/subtitle model (`FinalCutProjectImport.parse`/`reconstruct`,
    /// device-free verified) and installs it through the same multiclip timeline
    /// path `.aissproj` uses, so clips, per-clip trims, cut boundaries, and
    /// subtitles reconstruct in-app.
    ///
    /// Same-device same-path media loads for playback via the NLE composition;
    /// a missing/moved source degrades to a timeline + subtitles view without
    /// the video (no crash). Reconnecting moved media (prompt for the original)
    /// is a follow-up gated on the owner's policy decision.
    func loadFCPXMLProject(from url: URL) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
#if DEBUG
        fcpxmlOpenParseInvocations = 0
        fcpxmlOpenReconstructInvocations = 0
        fcpxmlOpenSRTParseInvocations = 0
#endif

        // rev430 atomic E2: pre-parse validated-frame-sidecar fast path. Reads only
        // the raw FCPXML/SRT bytes (size + SHA-256) to authenticate the bundle, then
        // hydrates the subtitle/clip arrays, stable UUIDs and per-clip lineage
        // directly from the frame sidecars — ZERO `FinalCutProjectImport`
        // parse/reconstruct and ZERO `SRTParser` parsing. Any missing / stale /
        // corrupt / cross-generation / foreign / hash-mismatched bundle returns nil
        // and falls through to the canonical parse slow path below (fail-closed).
        if let fastPlan = makeValidatedFrameSidecarOpenPlan(url: url) {
            applyOpenedFCPXMLProject(fastPlan)
            return
        }

        guard let xml = try? String(contentsOf: url, encoding: .utf8) else {
            statusMessage = AppUIStrings.projectLoadFailed(url.lastPathComponent)
            logAutomation(
                "fcpxml_project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string("unreadable")
                ]
            )
            return
        }

        let parsed = FinalCutProjectImport.parse(xml)
#if DEBUG
        fcpxmlOpenParseInvocations += 1
#endif

        // Taption-authored projects validate every `<name>.assets` hash before
        // using app-only state. A third-party standalone FCPXML has no manifest
        // and opens with reset app state. A present-but-stale asset tree used
        // to fail CLOSED here — one out-of-date hash bricked the project
        // forever (owner: "내 프로젝트 3" never opened again,
        // asset_validation_failed on v332/v333). Degrade instead: open from
        // the canonical FCPXML spine with reset app-only state, exactly like
        // a manifest-less import, and say so. The next full save rewrites the
        // manifest, so the project heals itself.
        var assetState: TaptionFCPXMLProjectAssetState?
        let projectUserSettings: TaptionProjectUserSettingsAsset?
        var projectAssetStateWasReset = false
        do {
            assetState = try TaptionFCPXMLProjectAssetsReader.validatedState(for: url)
            projectUserSettings = assetState == nil
                ? nil
                : try TaptionFCPXMLProjectAssetsReader.validatedProjectUserSettings(for: url)
        } catch {
            assetState = nil
            projectUserSettings = nil
            projectAssetStateWasReset = true
            logAutomation(
                "fcpxml_project_asset_state_reset",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("degraded"),
                    "reason": .string("asset_validation_failed"),
                    "error": .string(error.localizedDescription)
                ]
            )
        }
        // Prefer the Taption sidecar's authoritative per-clip lineage (the exact
        // source-instance token and real media length) so a saved pure split
        // restores its shared lineage and full-length identity precisely — the
        // interoperable FCPXML spine carries neither. The per-clip source/timeline
        // geometry rides along so `reconstruct` can verify each entry actually maps
        // to the spine clip at its index (clip-for-clip, all-or-nothing) before
        // trusting it. Without a validated sidecar, or on any misalignment,
        // `reconstruct` derives a deterministic shared token from the resolved
        // source + asset resource ref instead (rev430 atomic C).
        let authoritativeClipLineage = assetState.map { state in
            state.clips.map {
                FinalCutProjectImport.ClipSourceLineage(
                    sourceInstanceID: $0.sourceInstanceID,
                    sourceMediaFrameCount: $0.sourceMediaFrameCount,
                    sourceURL: $0.sourceURL,
                    timelineStart: $0.timelineStart,
                    sourceStart: $0.sourceStart,
                    duration: $0.duration
                )
            }
        }
        let reconstructed = FinalCutProjectImport.reconstruct(
            parsed,
            authoritativeLineage: authoritativeClipLineage
        )
#if DEBUG
        fcpxmlOpenReconstructInvocations += 1
#endif
        let fps = FrameClockSync.normalizeFPS(parsed.fps)
        let canonicalSRTURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: url)
        let canonicalSubtitles: [SubtitleSegment]?
        let subtitleSource: String
        if assetState != nil,
           let canonicalSRT = try? String(contentsOf: canonicalSRTURL, encoding: .utf8) {
            // Taption keeps one canonical subtitle document in the validated
            // assets SRT. FCPXML titles are an interoperability projection and
            // may be split at clip boundaries, so rebuilding the document from
            // those titles can grow or shift subtitles on every save/reopen.
            canonicalSubtitles = SRTParser.parse(canonicalSRT)
#if DEBUG
            fcpxmlOpenSRTParseInvocations += 1
#endif
            subtitleSource = "canonical_assets_srt"
        } else {
            canonicalSubtitles = nil
            subtitleSource = "fcpxml_titles"
        }
        applyOpenedFCPXMLProject(
            FCPXMLProjectOpenPlan(
                url: url,
                fps: fps,
                clips: reconstructed.clips,
                importedSubtitles: canonicalSubtitles ?? reconstructed.subtitles,
                subtitleSource: subtitleSource,
                assetState: assetState,
                projectUserSettings: projectUserSettings,
                projectAssetStateWasReset: projectAssetStateWasReset,
                persistsSourceProject: true,
                isFastPath: false
            )
        )
    }

    /// Opens a LumaFusion project through the same frame-based installation
    /// tail as native/FCPXML projects. A package can restore its bundled video;
    /// a plain archive without an accessible media path still restores clips and
    /// subtitles and reports the missing-media state instead of inventing data.
    func loadLumaFusionProject(from url: URL) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let project = try LumaFusionProjectImport.load(from: url)
            applyOpenedFCPXMLProject(
                FCPXMLProjectOpenPlan(
                    url: url,
                    fps: project.fps,
                    clips: project.clips,
                    importedSubtitles: project.subtitles,
                    subtitleSource: "lumafusion_runtime_titles",
                    assetState: nil,
                    projectUserSettings: nil,
                    projectAssetStateWasReset: false,
                    persistsSourceProject: false,
                    isFastPath: false
                )
            )
            let mediaAttached = project.clips.contains { clip in
                guard let sourceURL = clip.sourceURL else { return false }
                return FileManager.default.fileExists(atPath: sourceURL.path)
            }
            if !mediaAttached {
                statusMessage = AppUIStrings.projectImportedWithoutMediaMessage(
                    url.deletingPathExtension().lastPathComponent
                )
            }
            logAutomation(
                "lumafusion_project_opened",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "clip_count": .int(project.clips.count),
                    "subtitle_count": .int(project.subtitles.count),
                    "media_attached": .bool(mediaAttached),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.projectLoadFailed(url.lastPathComponent)
            logAutomation(
                "lumafusion_project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "reason": .string(error.localizedDescription),
                    "status": .string("error")
                ]
            )
        }
    }

    /// Installs the fully resolved FCPXML project state — the tail shared by the
    /// canonical parse slow path and the rev430 atomic E2 validated-frame-sidecar
    /// fast path. Both produce identical user-visible state (clips, subtitle
    /// text/timing/order, selection, playhead, markers, settings); the ONLY
    /// difference is the source of `plan.clips` / `plan.importedSubtitles` and
    /// that the fast path skips import normalization + overlap repair because the
    /// sidecar already stores the final, clean, stable-id arrays.
    func applyOpenedFCPXMLProject(_ plan: FCPXMLProjectOpenPlan) {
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
        let projectUserSettings = plan.projectUserSettings
        let totalFrames = max(0, clips.map(\.timelineEndFrame).max() ?? 0)
        let editEnvironment = assetState?.editEnvironment
        let restoredWorkspace = editEnvironment?.editor?.workspace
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

        // `replaceNLETimeline` reconciles per-clip runtime assets and rebuilds
        // the multisource player, but does not set `videoState` — set it first
        // (mirrors `applyProjectTimelineMetadata`).
        videoState = VideoPresentationState(
            currentTime: 0,
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: 0,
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

        replaceNLETimeline(
            with: clips,
            selectedClipID: restoredSelectedClipID,
            primaryFPS: fps
        )
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: clips,
            cutBoundaries: [],
            totalFrames: totalFrames
        )
        // Marker state belongs to the opened project. A standalone FCPXML has
        // no Taption sidecar and must clear markers from the previous project.
        applyLoadedProjectMarkers(assetState?.markers ?? [])
        applyDefaultProjectUserSettingsForProjectOpen()
        if let assetState {
            waveformSpeechRanges = assetState.speechRanges
            if let projectUserSettings {
                subtitleStyleSettings = projectUserSettings.subtitleStyle.normalized
                videoCanvasDisplaySettings = projectUserSettings.videoCanvasDisplaySettings
                editorInterfaceSettings = projectUserSettings.editorInterfaceSettings.normalized
                clipAnalysisPrecisionStep = projectUserSettings.clipAnalysisPrecisionStep
                autoCutBoundaryDuringVADEnabled =
                    projectUserSettings.autoCutBoundaryDuringVADEnabled
                subtitleAutoSnapToCutEnabled =
                    projectUserSettings.subtitleAutoSnapToCutEnabled
            } else {
                // Backward compatibility for projects saved before the dedicated
                // project-settings asset existed.
                subtitleStyleSettings = assetState.subtitleStyle.normalized
                videoCanvasDisplaySettings = assetState.videoCanvasDisplaySettings
                var restoredSettings = editorInterfaceSettings
                restoredSettings.waveformVADEnabled = assetState.waveformVADEnabled
                restoredSettings.waveformVADNoiseSuppressionEnabled =
                    assetState.waveformVADNoiseSuppressionEnabled
                restoredSettings.waveformVADPresetLevel =
                    WaveformVADSensitivitySettings.presetLevel(
                        matching: assetState.waveformVADSettings
                    ) ?? WaveformVADSensitivitySettings.defaultPresetLevel
                editorInterfaceSettings = restoredSettings.normalized
            }
        }

        // Fast path: the sidecar already stores the final, overlap-repaired,
        // renumbered subtitles with their stable UUIDs — install them verbatim.
        // Slow path: normalize the freshly parsed import (quantization/silence/
        // renumber) exactly as before.
        subtitles = plan.isFastPath
            ? plan.importedSubtitles
            : normalizedImportedSubtitles(
                plan.importedSubtitles,
                fps: currentImportedSubtitleNormalizationFPS
            )
        let restoredPlayheadFrame: Int? = editEnvironment?.editor?.lastPlayheadFrame.flatMap { frame in
            guard frame >= 0, frame <= totalFrames else { return nil }
            return frame
        }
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
        timelineViewportContentOffsetX = TaptionProjectWorkspaceRestorePolicy.viewportContentOffsetX(
            workspace: restoredWorkspace
        )
        persistedTimelineSliceEditTarget = TaptionProjectWorkspaceRestorePolicy.editTarget(
            workspace: restoredWorkspace
        )
        lastPlaybackActiveSubtitleID = nil
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()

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

        loadedAISSProjectURL = plan.persistsSourceProject ? url : nil
        if plan.persistsSourceProject {
            AISSProjectVADAssetStore.restoreAsset(projectURL: url)
            if FileManager.default.fileExists(atPath: canonicalSRTURL.path) {
                replaceSelectedSrtURL(with: canonicalSRTURL)
                projectEditableFinalTrackURL = canonicalSRTURL
            }
        } else {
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
                fps: fps
            )
        } else {
            frameSidecarHydrated = false
        }
        // The degraded-open notice must survive to the end of the load —
        // stamping it at validation time got overwritten by this loaded
        // message before the user could read it (Dex device run).
        prewarmLoadedProjectEditingRuntime(
            source: frameSidecarHydrated
                ? "fcpxml_project_load_frame_sidecar"
                : "fcpxml_project_load"
        )
        statusMessage = assetState == nil && plan.projectAssetStateWasReset
            ? AppUIStrings.projectAssetStateResetMessage
            : AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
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
                "status": .string("ok")
            ]
        )
    }

    func reportAISSProjectLoadFailure(_ error: Error, url: URL) {
        statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
        logAutomation(
            "project_load_failed",
            fields: fieldsWithProjectOpenTrace([
                "filename": .string(AutomationLogger.pathTail(url)),
                "status": .string("error"),
                "reason": .string(error.localizedDescription)
            ], context: currentProjectOpenTraceContext())
        )
    }

}
private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
