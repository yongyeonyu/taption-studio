import AVFoundation
import Foundation

extension ContentViewModel {
    private static let projectOpenTimingPendingTraceTTL: TimeInterval = 3

    func recordProjectRowTouchDown(_ entry: RecentProjectEntry, surface: String) {
        guard shouldInstrumentProjectOpenTiming(for: entry) else { return }
        beginProjectOpenTimingTrace(
            for: entry,
            surface: surface,
            touchDownSource: "touch_down"
        )
    }

    func recordProjectBrowserDismissStarted(for entry: RecentProjectEntry, surface: String) {
        guard ensureProjectOpenTimingTrace(for: entry, surface: surface) else { return }
        markProjectBrowserDismissStartedIfNeeded(
            surface: surface,
            browserPresented: true
        )
    }

    private func shouldInstrumentProjectOpenTiming(for entry: RecentProjectEntry) -> Bool {
        entry.sourceKind == .aissProject
    }

    @discardableResult
    private func ensureProjectOpenTimingTrace(
        for entry: RecentProjectEntry,
        surface: String
    ) -> Bool {
        guard shouldInstrumentProjectOpenTiming(for: entry) else { return false }
        if let trace = projectOpenTimingTrace,
           !trace.didLogOpenComplete,
           projectOpenTimingTraceMatches(trace, entry: entry),
           ProcessInfo.processInfo.systemUptime - trace.createdUptime <= Self.projectOpenTimingPendingTraceTTL {
            return true
        }
        beginProjectOpenTimingTrace(
            for: entry,
            surface: surface,
            touchDownSource: "open_action_fallback"
        )
        return true
    }

    @discardableResult
    private func beginProjectOpenTimingTrace(
        for entry: RecentProjectEntry,
        surface: String,
        touchDownSource: String
    ) -> ProjectOpenTimingTrace {
        let trace = ProjectOpenTimingTrace(
            traceID: UUID().uuidString,
            entryID: entry.id,
            projectPath: entry.path,
            displayName: entry.displayName,
            sourceKind: entry.sourceKind.rawValue,
            surface: surface,
            createdUptime: ProcessInfo.processInfo.systemUptime
        )
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_row_touch_down",
            fields: [
                "touch_down_source": .string(touchDownSource),
                "status": .string("started")
            ]
        )
        return trace
    }

    private func projectOpenTimingTraceMatches(
        _ trace: ProjectOpenTimingTrace,
        entry: RecentProjectEntry
    ) -> Bool {
        trace.entryID == entry.id || trace.projectPath == entry.path
    }

    private func markProjectBrowserDismissStartedIfNeeded(
        surface: String,
        browserPresented: Bool
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogBrowserDismissStarted else {
            return
        }
        trace.didLogBrowserDismissStarted = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_browser_dismiss_started",
            fields: [
                "surface": .string(surface),
                "browser_presented": .bool(browserPresented),
                "status": .string(browserPresented ? "dismissing" : "not_presented")
            ]
        )
        completeProjectOpenTimingIfReady()
    }

    private func markProjectShellInteractiveIfNeeded(
        projectURL: URL,
        subtitleCount: Int
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogShellInteractive else {
            return
        }
        trace.didLogShellInteractive = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_shell_interactive",
            fields: [
                "filename": .string(AutomationLogger.pathTail(projectURL)),
                "subtitle_count": .int(subtitleCount),
                "has_loaded_project_url": .bool(loadedAISSProjectURL != nil),
                "status": .string("interactive")
            ]
        )
        completeProjectOpenTimingIfReady()
    }

    private func markProjectSubtitlesFirstPaintedIfNeeded(
        projectURL: URL,
        subtitleCount: Int
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogSubtitlesFirstPainted else {
            return
        }
        trace.didLogSubtitlesFirstPainted = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_subtitles_first_painted",
            fields: [
                "filename": .string(AutomationLogger.pathTail(projectURL)),
                "subtitle_count": .int(subtitleCount),
                "timeline_total_frames": .int(timelineTotalFrames),
                "status": .string("paint_ready")
            ]
        )
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenMediaAttachStartedIfNeeded(
        source: String,
        requestID: UUID? = nil,
        status: String = "starting"
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogMediaAttachStarted else {
            return
        }
        trace.didLogMediaAttachStarted = true
        projectOpenTimingTrace = trace
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "status": .string(status)
        ]
        if let requestID {
            fields["metadata_request_id"] = .string(requestID.uuidString)
        }
        logProjectOpenTimingEvent("media_attach_started", fields: fields)
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenMediaAttachReadyIfNeeded(
        source: String,
        requestID: UUID? = nil,
        status: String = "ready"
    ) {
        guard let existing = projectOpenTimingTrace,
              !existing.didLogMediaAttachReady else {
            return
        }
        // project-open-timing-media-attach-order: some device paths (e.g. an
        // already-attached/fast media path) reach "ready" before "started" was
        // ever marked. The timing analyzer computes
        // media_attach_duration = ready − started, so an out-of-order pair
        // yields a negative duration and a failed_event_order classification.
        // Back-fill "started" first so the two events are always emitted in
        // contract order (duration collapses to ~0 when start was never
        // separately observed).
        if !existing.didLogMediaAttachStarted {
            markProjectOpenMediaAttachStartedIfNeeded(source: source, requestID: requestID)
        }
        guard var trace = projectOpenTimingTrace,
              !trace.didLogMediaAttachReady else {
            return
        }
        trace.didLogMediaAttachReady = true
        projectOpenTimingTrace = trace
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "has_player": .bool(player != nil),
            "has_selected_video": .bool(selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil),
            "status": .string(status)
        ]
        if let requestID {
            fields["metadata_request_id"] = .string(requestID.uuidString)
        }
        logProjectOpenTimingEvent("media_attach_ready", fields: fields)
        completeProjectOpenTimingIfReady()
    }

    func markProjectOpenWaveformDeferredStartedIfNeeded(
        requestID: UUID? = nil,
        delayNanoseconds: UInt64? = nil,
        status: String = "deferred"
    ) {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogWaveformDeferredStarted else {
            return
        }
        trace.didLogWaveformDeferredStarted = true
        projectOpenTimingTrace = trace
        var fields: [String: AutomationLogValue] = [
            "status": .string(status)
        ]
        if let requestID {
            fields["waveform_request_id"] = .string(requestID.uuidString)
        }
        if let delayNanoseconds {
            fields["delay_ms"] = .double(Double(delayNanoseconds) / 1_000_000)
        }
        logProjectOpenTimingEvent("waveform_deferred_started", fields: fields)
        completeProjectOpenTimingIfReady()
    }

    private func markProjectOpenNoRuntimeMediaIfNeeded(reason: String) {
        markProjectOpenMediaAttachStartedIfNeeded(
            source: reason,
            status: "no_runtime_media"
        )
        markProjectOpenMediaAttachReadyIfNeeded(
            source: reason,
            status: "no_runtime_media"
        )
        markProjectOpenWaveformDeferredStartedIfNeeded(
            status: "not_scheduled_no_runtime_media"
        )
    }

    private func completeProjectOpenTimingIfReady() {
        guard var trace = projectOpenTimingTrace,
              !trace.didLogOpenComplete,
              trace.didLogBrowserDismissStarted,
              trace.didLogShellInteractive,
              trace.didLogSubtitlesFirstPainted,
              trace.didLogMediaAttachStarted,
              trace.didLogMediaAttachReady,
              trace.didLogWaveformDeferredStarted else {
            return
        }
        trace.didLogOpenComplete = true
        projectOpenTimingTrace = trace
        logProjectOpenTimingEvent(
            "project_open_complete",
            fields: [
                "subtitle_count": .int(subtitles.count),
                "has_player": .bool(player != nil),
                "has_waveform_task": .bool(waveformLoadTask != nil),
                "status": .string("ok")
            ]
        )
        projectOpenTimingTrace = nil
    }

    func currentProjectOpenTraceContext() -> ProjectOpenTraceContext? {
        projectOpenTimingTrace.map(ProjectOpenTraceContext.init(trace:))
    }

    func projectOpenTraceFields(
        _ context: ProjectOpenTraceContext?
    ) -> [String: AutomationLogValue] {
        guard let context else { return [:] }
        return [
            "project_open_trace_id": .string(context.traceID),
            "project_open_entry_id": .string(context.entryID),
            "project_open_path": .string(context.projectPath),
            "project_open_display_name": .string(context.displayName),
            "project_open_surface": .string(context.surface),
            "source_kind": .string(context.sourceKind)
        ]
    }

    func fieldsWithProjectOpenTrace(
        _ fields: [String: AutomationLogValue],
        context: ProjectOpenTraceContext?
    ) -> [String: AutomationLogValue] {
        var resolvedFields = fields
        resolvedFields.merge(projectOpenTraceFields(context)) { _, new in new }
        return resolvedFields
    }

    private func logProjectOpenTimingEvent(
        _ event: String,
        fields: [String: AutomationLogValue]
    ) {
        guard let trace = projectOpenTimingTrace else { return }
        var resolvedFields = projectOpenTraceFields(ProjectOpenTraceContext(trace: trace))
        for (key, value) in fields {
            resolvedFields[key] = value
        }
        logAutomation(event, fields: resolvedFields)
    }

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

    private func loadAISSProject(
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
        let reconstructed = FinalCutProjectImport.reconstruct(parsed)
        let fps = FrameClockSync.normalizeFPS(parsed.fps)
        let clips = reconstructed.clips
        let totalFrames = max(0, clips.map(\.timelineEndFrame).max() ?? 0)

        // Taption-authored projects validate every `<name>.assets` hash before
        // using app-only state. A third-party standalone FCPXML has no manifest
        // and opens with reset app state; a present but corrupt asset tree fails
        // closed instead of silently mixing stale JSON with the canonical spine.
        let assetState: TaptionFCPXMLProjectAssetState?
        do {
            assetState = try TaptionFCPXMLProjectAssetsReader.validatedState(for: url)
        } catch {
            statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
            logAutomation(
                "fcpxml_project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string("asset_validation_failed"),
                    "error": .string(error.localizedDescription)
                ]
            )
            return
        }
        let editEnvironment = assetState?.editEnvironment
        let restoredWorkspace = editEnvironment?.editor?.workspace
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
        if let assetState {
            subtitleStyleSettings = assetState.subtitleStyle.normalized
            videoCanvasDisplaySettings = assetState.videoCanvasDisplaySettings
            waveformSpeechRanges = assetState.speechRanges
            var restoredSettings = editorInterfaceSettings
            restoredSettings.waveformVADEnabled = assetState.waveformVADEnabled
            restoredSettings.waveformVADNoiseSuppressionEnabled =
                assetState.waveformVADNoiseSuppressionEnabled
            restoredSettings.waveformVADSelectionMode = .custom
            restoredSettings.waveformVADCustomSettings = assetState.waveformVADSettings
            editorInterfaceSettings = restoredSettings.normalized
        }

        subtitles = normalizedImportedSubtitles(
            reconstructed.subtitles,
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
        timelineZoomScale = TaptionProjectWorkspaceRestorePolicy.zoomScale(
            workspace: restoredWorkspace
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
        if !mediaExists,
           let photoIdentifier = editEnvironment?.media?.photoLibraryIdentifier?.nilIfEmpty {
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
        // subtitles immediately, with or without the video reconnected.
        _ = autoRepairImportedSubtitleErrorsIfNeeded(context: "fcpxml_load")

        // Restore the saved playhead (edit status) when it lands inside the
        // timeline; frame 0 / out-of-range leaves the default start position.
        if let playheadFrame = restoredPlayheadFrame, playheadFrame > 0 {
            seek(toFrame: playheadFrame, exact: true, clearsSelection: false)
        }

        loadedAISSProjectURL = url
        let canonicalSRTURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: url)
        if FileManager.default.fileExists(atPath: canonicalSRTURL.path) {
            replaceSelectedSrtURL(with: canonicalSRTURL)
            projectEditableFinalTrackURL = canonicalSRTURL
        }
        // fcpxml-recent-routing: record the opened FCPXML in Recent tagged as an
        // FCPXML project (so a later Recent tap routes to loadFCPXMLProject, not the
        // `.aissproj` reader) with the video title rather than the `.fcpxml` filename.
        let recentDisplayName: String = {
            let primary = primaryMediaDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !primary.isEmpty { return primary }
            return clips.first?.displayName ?? videoState.sourceName
        }()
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

        let displayTitle = url.deletingPathExtension().lastPathComponent
        statusMessage = AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
        logAutomation(
            "fcpxml_project_loaded",
            fields: [
                "filename": .string(AutomationLogger.pathTail(url)),
                "clip_count": .int(clips.count),
                "segment_count": .int(subtitles.count),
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

    private func reportAISSProjectLoadFailure(_ error: Error, url: URL) {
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

    func restorePhotoLibraryVideoForProjectLoad(
        localIdentifier: String,
        projectURL: URL,
        projectDisplayName: String
    ) {
        guard let identifier = localIdentifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty else {
            return
        }
        let displayName = projectDisplayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? AutomationLogger.pathTail(projectURL)
        let requestID = UUID()
        let traceContext = currentProjectOpenTraceContext()
        photoLibraryProjectRestoreTraceContext = traceContext
        photoLibraryVideoLoadRequestID = requestID
        mediaOpenPreparationTask?.cancel()
        mediaOpenPreparationTask = nil
        logAutomation(
            "project_photo_video_restore_requested",
            fields: fieldsWithProjectOpenTrace([
                "project": .string(AutomationLogger.pathTail(projectURL)),
                "display_name": .string(displayName),
                "source": .string("photo_library_project"),
                "has_identifier": .bool(true),
                "status": .string("requested")
            ], context: traceContext)
        )

        Task { @MainActor [weak self, traceContext] in
            guard let self else { return }
            do {
                let video = try await self.photoLibraryVideoProjectLoader(identifier)
                guard self.photoLibraryVideoLoadRequestID == requestID,
                      Self.photoLibraryIdentifiersMatch(
                        self.selectedPhotoLibraryVideoIdentifier,
                        identifier
                      ) else {
                    return
                }
                self.attachPhotoLibraryProjectVideo(
                    video,
                    requestedIdentifier: identifier,
                    projectURL: projectURL,
                    projectOpenTraceContext: traceContext
                )
            } catch {
                guard self.photoLibraryVideoLoadRequestID == requestID else { return }
                self.statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
                self.logAutomation(
                    "project_photo_video_restore_failed",
                    fields: self.fieldsWithProjectOpenTrace([
                        "project": .string(AutomationLogger.pathTail(projectURL)),
                        "source": .string("photo_library_project"),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ], context: traceContext)
                )
                self.routePhotoLibraryProjectRestoreFailureIfNeeded(error)
            }
        }
    }

    private func routePhotoLibraryProjectRestoreFailureIfNeeded(_ error: Error) {
        guard let pipelineError = error as? PhotoLibraryVideoPlaybackPipelineError else { return }
        switch pipelineError {
        case .notAuthorized:
            presentPhotoLibraryAccessDeniedPrompt(context: "project_photo_video_restore")
        case .assetNotFound:
            presentPhotoLimitedLibraryPickerForMissingAssets(context: "project_photo_video_restore")
        case .missingIdentifier, .requestCancelled, .avAssetUnavailable, .photoKit:
            break
        }
    }

    private func attachPhotoLibraryProjectVideo(
        _ video: PhotoLibraryVideoPlaybackAsset,
        requestedIdentifier: String,
        projectURL: URL,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) {
        photoLibraryProjectRestoreTraceContext = projectOpenTraceContext
        playbackController.clear()
        player = nil
        setPlaybackActive(false)
        loadedMediaRuntimeOverrides = nil
        pendingNLETimelineMediaOpen = nil
        let loadSession = beginMediaLoadSession()
        if videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            videoState.sourceName = video.displayName
        }
        // Preserve the reconnected media's real title so a re-save keeps the video
        // name in Recent instead of a clip index (owner P1).
        if primaryMediaDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            primaryMediaDisplayName = video.displayName
        }
        markProjectOpenMediaAttachStartedIfNeeded(
            source: "photos_project_restore",
            requestID: loadSession.metadataRequestID
        )
        prepareLoadedMediaPlayerIfNeeded(
            for: video.asset,
            requestID: loadSession.metadataRequestID,
            event: "project_photo_video_loaded",
            filename: video.displayName,
            playbackSource: "photos_project_restore",
            source: "photo_library",
            additionalFields: projectOpenTraceFields(projectOpenTraceContext)
        )
        // Re-apply the restored playhead: the fresh player's first observer tick publishes t=0.
        if videoState.currentFrame > 0 {
            seek(toFrame: videoState.currentFrame, exact: true, clearsSelection: false)
            pendingMediaAttachPlayheadRestoreFrame = videoState.currentFrame
        }
        markProjectOpenMediaAttachReadyIfNeeded(
            source: "photos_project_restore",
            requestID: loadSession.metadataRequestID,
            status: Self.projectPhotoPlayerItemStatus(player?.currentItem?.status)
        )
        scheduleWaveformLoad(
            from: video.asset,
            sourceID: video.displayName,
            cacheKey: "photo-library:\(requestedIdentifier)",
            requestID: loadSession.waveformRequestID
        )
        markProjectOpenWaveformDeferredStartedIfNeeded(
            requestID: loadSession.waveformRequestID,
            status: "scheduled"
        )
        let attachedClipCount = attachNLEPhotoLibraryRuntimeAsset(
            video.asset,
            requestedIdentifier: requestedIdentifier,
            reason: "photo_library_project_runtime_attached",
            attachesUnidentifiedPhotoClips: true,
            unidentifiedPhotoClipSourceIdentities: projectLevelPhotoRuntimeSourceIdentitiesForDirectRestore(),
            unidentifiedPhotoClipIDRoots: projectLevelPhotoRuntimeClipIDRootsForDirectRestore(
                expectedIdentifier: requestedIdentifier
            ),
            projectOpenTraceContext: projectOpenTraceContext
        )
        let projectVideoClipCount = nleTimelineClips.filter { clip in
            clip.kind == .video || clip.timelineTrackType == "video"
        }.count
        let runtimeAttachmentStatus: String
        if projectVideoClipCount == 0 {
            runtimeAttachmentStatus = "no_nle_video_clips"
        } else if attachedClipCount == projectVideoClipCount {
            runtimeAttachmentStatus = "runtime_assets_attached"
        } else if attachedClipCount == 0 {
            runtimeAttachmentStatus = "failed_runtime_attach"
        } else {
            runtimeAttachmentStatus = "partial_runtime_attach"
        }
        logAutomation(
            "project_photo_video_restored",
            fields: fieldsWithProjectOpenTrace([
                "project": .string(AutomationLogger.pathTail(projectURL)),
                "filename": .string(video.displayName),
                "is_player_ready": .bool(player != nil),
                "item_status": .string(Self.projectPhotoPlayerItemStatus(player?.currentItem?.status)),
                "time_control_status": .string(Self.projectPhotoTimeControlStatus(player?.timeControlStatus)),
                "reason_for_waiting": .string(player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                "nle_runtime_attached_clip_count": .int(attachedClipCount),
                "nle_video_clip_count": .int(projectVideoClipCount),
                "waveform_request_id": .string(loadSession.waveformRequestID.uuidString),
                "source": .string("photo_library_project"),
                "project_reopen_proof_status": .string("requires_nle_multisource_player_ready"),
                "runtime_attachment_status": .string(runtimeAttachmentStatus),
                "status": .string(runtimeAttachmentStatus)
            ], context: projectOpenTraceContext)
        )
        if projectVideoClipCount <= 1 {
            logProjectPhotoVideoPlayerReadyWhenAvailable(
                projectURL: projectURL,
                filename: video.displayName,
                requestID: loadSession.metadataRequestID,
                projectVideoClipCount: projectVideoClipCount,
                attachedClipCount: attachedClipCount,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
    }

    private func logProjectPhotoVideoPlayerReadyWhenAvailable(
        projectURL: URL,
        filename: String,
        requestID: UUID,
        projectVideoClipCount: Int,
        attachedClipCount: Int,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) {
        guard let item = player?.currentItem else { return }

        func logReadiness(itemStatus: String, attempt: Int, status: String) {
            logAutomation(
                "project_photo_video_player_ready",
                fields: fieldsWithProjectOpenTrace([
                    "project": .string(AutomationLogger.pathTail(projectURL)),
                    "filename": .string(filename),
                    "request_id": .string(requestID.uuidString),
                    "source": .string("photo_library_project"),
                    "nle_video_clip_count": .int(projectVideoClipCount),
                    "nle_runtime_attached_clip_count": .int(attachedClipCount),
                    "is_player_ready": .bool(player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.projectPhotoTimeControlStatus(player?.timeControlStatus)),
                    "reason_for_waiting": .string(player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(attempt),
                    "status": .string(status)
                ], context: projectOpenTraceContext)
            )
        }

        let initialStatus = Self.projectPhotoPlayerItemStatus(item.status)
        if initialStatus != "unknown" {
            logReadiness(
                itemStatus: initialStatus,
                attempt: 0,
                status: initialStatus == "ready_to_play" ? "ready" : "not_ready"
            )
            return
        }

        Task { @MainActor [weak self, weak item] in
            for attempt in 1...10 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard let self,
                      let item,
                      self.player?.currentItem === item else {
                    return
                }
                let itemStatus = Self.projectPhotoPlayerItemStatus(item.status)
                if itemStatus != "unknown" {
                    self.logAutomation(
                        "project_photo_video_player_ready",
                        fields: self.fieldsWithProjectOpenTrace([
                            "project": .string(AutomationLogger.pathTail(projectURL)),
                            "filename": .string(filename),
                            "request_id": .string(requestID.uuidString),
                            "source": .string("photo_library_project"),
                            "nle_video_clip_count": .int(projectVideoClipCount),
                            "nle_runtime_attached_clip_count": .int(attachedClipCount),
                            "is_player_ready": .bool(self.player != nil),
                            "player_ready": .bool(itemStatus == "ready_to_play"),
                            "item_status": .string(itemStatus),
                            "time_control_status": .string(Self.projectPhotoTimeControlStatus(self.player?.timeControlStatus)),
                            "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                            "ready_probe_attempt": .int(attempt),
                            "status": .string(itemStatus == "ready_to_play" ? "ready" : "not_ready")
                        ], context: projectOpenTraceContext)
                    )
                    return
                }
            }

            guard let self,
                  let item,
                  self.player?.currentItem === item else {
                return
            }
            let itemStatus = Self.projectPhotoPlayerItemStatus(item.status)
            self.logAutomation(
                "project_photo_video_player_ready",
                fields: self.fieldsWithProjectOpenTrace([
                    "project": .string(AutomationLogger.pathTail(projectURL)),
                    "filename": .string(filename),
                    "request_id": .string(requestID.uuidString),
                    "source": .string("photo_library_project"),
                    "nle_video_clip_count": .int(projectVideoClipCount),
                    "nle_runtime_attached_clip_count": .int(attachedClipCount),
                    "is_player_ready": .bool(self.player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.projectPhotoTimeControlStatus(self.player?.timeControlStatus)),
                    "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(10),
                    "status": .string("timeout")
                ], context: projectOpenTraceContext)
            )
        }
    }

    private static func projectPhotoPlayerItemStatus(_ status: AVPlayerItem.Status?) -> String {
        switch status {
        case .readyToPlay?:
            return "ready_to_play"
        case .failed?:
            return "failed"
        case .unknown?:
            return "unknown"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }

    private static func projectPhotoTimeControlStatus(_ status: AVPlayer.TimeControlStatus?) -> String {
        switch status {
        case .paused?:
            return "paused"
        case .waitingToPlayAtSpecifiedRate?:
            return "waiting"
        case .playing?:
            return "playing"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }

    private func projectPhotoLibraryVideoIdentifier(
        mapped: AISSProjectMappedFields,
        mediaURL: URL?
    ) -> String? {
        if let identifier = Self.normalizedPhotoLibraryIdentifier(mapped.photoLibraryVideoIdentifier) {
            return identifier
        }
        if let identifier = mediaURL.flatMap(Self.photoLibraryIdentifier(from:)) {
            return identifier
        }
        return mapped.clips.lazy.compactMap { clip in
            clip.sourceURL.flatMap(Self.photoLibraryIdentifier(from:))
        }.first
    }

    private func shouldRestorePhotoLibraryVideoDirectlyForProjectLoad(
        mapped: AISSProjectMappedFields,
        usesProjectNLETimeline: Bool,
        photoLibraryVideoIdentifier: String?
    ) -> Bool {
        guard usesProjectNLETimeline else { return true }
        let videoClips = mapped.clips.filter { clip in
            clip.kind == .video ||
                clip.timelineTrackType == "video" ||
                clip.sourceURL?.scheme?.lowercased() == "ph"
        }
        let videoClipCount = videoClips.count
        if videoClipCount == 0, photoLibraryVideoIdentifier != nil {
            return true
        }
        let projectPhotoSourceIdentities = Self.projectLevelPhotoRuntimeSourceIdentitiesForDirectRestore(in: videoClips)
        let projectPhotoClipIDRoots = Self.projectLevelPhotoRuntimeClipIDRootsForDirectRestore(
            in: videoClips,
            expectedIdentifier: photoLibraryVideoIdentifier
        )
        let photoVideoIdentifiers = videoClips.compactMap { clip in
            clip.sourceURL
                .flatMap(Self.photoLibraryIdentifier(from:))
                .flatMap(Self.normalizedPhotoLibraryIdentifier)
        }
        let photoVideoClipCount = photoVideoIdentifiers.count
        if let expectedIdentifier = Self.normalizedPhotoLibraryIdentifier(photoLibraryVideoIdentifier),
           videoClips.allSatisfy({
               Self.canRestoreClipFromProjectLevelPhoto(
                   $0,
                   expectedIdentifier: expectedIdentifier,
                   allowedSourceIdentities: projectPhotoSourceIdentities,
                   allowedClipIDRoots: projectPhotoClipIDRoots
               )
           }) {
            return true
        }
        if videoClipCount > 0,
           photoVideoClipCount == 0,
           Self.normalizedPhotoLibraryIdentifier(photoLibraryVideoIdentifier) != nil {
            return !projectPhotoSourceIdentities.isEmpty ||
                !projectPhotoClipIDRoots.isEmpty
        }
        if videoClipCount > 0,
           photoVideoClipCount == videoClipCount,
           let expectedIdentifier = Self.normalizedPhotoLibraryIdentifier(photoLibraryVideoIdentifier),
           !photoVideoIdentifiers.allSatisfy({ Self.photoLibraryIdentifiersMatch($0, expectedIdentifier) }),
           Self.videoClipsUseOnlyProjectLocalPhotoIdentifiers(
               videoClips,
               expectedIdentifier: expectedIdentifier
           ) {
            return !projectPhotoClipIDRoots.isEmpty
        }
        if videoClipCount <= 1 && photoVideoClipCount == 1 {
            return true
        }
        guard videoClipCount > 1,
              photoVideoClipCount == videoClipCount,
              let expectedIdentifier = Self.normalizedPhotoLibraryIdentifier(photoLibraryVideoIdentifier) else {
            return false
        }
        return photoVideoIdentifiers.allSatisfy {
            Self.photoLibraryIdentifiersMatch($0, expectedIdentifier)
        }
    }

    private static func canRestoreClipFromProjectLevelPhoto(
        _ clip: AISSProjectMappedClip,
        expectedIdentifier: String,
        allowedSourceIdentities: Set<String>,
        allowedClipIDRoots: Set<String>
    ) -> Bool {
        guard clip.kind == .video || clip.timelineTrackType == "video" else {
            return true
        }
        if let identifier = clip.sourceURL.flatMap(photoLibraryIdentifier(from:)) {
            if photoLibraryIdentifiersMatch(identifier, expectedIdentifier) {
                return true
            }
            if let root = projectLocalPhotoIdentifierRoot(for: identifier) {
                return allowedClipIDRoots.contains(root)
            }
            // Stale real-format Photos identifier (asset re-picked or library
            // re-synced after the clips were split): the only remaining
            // restore identity is the clip-ID split lineage.
            guard let root = projectRuntimeSplitRootIdentity(for: clip.id) else {
                return false
            }
            return allowedClipIDRoots.contains(root)
        }
        guard isUnidentifiedVideoClip(clip) else {
            return false
        }
        if let sourceURL = clip.sourceURL,
           allowedSourceIdentities.contains(runtimeSourceIdentity(for: sourceURL)) {
            return true
        }
        guard let root = projectRuntimeSplitRootIdentity(for: clip.id) else {
            return false
        }
        return allowedClipIDRoots.contains(root)
    }

    private static func normalizedPhotoLibraryIdentifier(_ identifier: String?) -> String? {
        guard let candidate = PhotoLibraryVideoPlaybackPipeline
            .candidateLocalIdentifiers(from: identifier)
            .reversed()
            .first(where: { !$0.lowercased().hasPrefix("ph://") }) else {
            return nil
        }
        return (candidate.removingPercentEncoding ?? candidate)
            .precomposedStringWithCanonicalMapping
    }

    static func normalizedPhotoLibraryIdentifierCandidates(from identifier: String?) -> Set<String> {
        Set(
            PhotoLibraryVideoPlaybackPipeline
                .candidateLocalIdentifiers(from: identifier)
                .compactMap { candidate -> String? in
                    guard !candidate.lowercased().hasPrefix("ph://") else { return nil }
                    let normalized = (candidate.removingPercentEncoding ?? candidate)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .precomposedStringWithCanonicalMapping
                    return normalized.isEmpty ? nil : normalized
                }
        )
    }

    static func photoLibraryIdentifiersMatch(_ lhs: String?, _ rhs: String?) -> Bool {
        let left = normalizedPhotoLibraryIdentifierCandidates(from: lhs)
        let right = normalizedPhotoLibraryIdentifierCandidates(from: rhs)
        return !left.isEmpty && !right.isEmpty && !left.isDisjoint(with: right)
    }

    private func projectLevelPhotoRuntimeSourceIdentitiesForDirectRestore() -> Set<String> {
        Self.projectLevelPhotoRuntimeSourceIdentitiesForDirectRestore(in: nleTimelineClips)
    }

    private func projectLevelPhotoRuntimeClipIDRootsForDirectRestore(
        expectedIdentifier: String? = nil
    ) -> Set<String> {
        Self.projectLevelPhotoRuntimeClipIDRootsForDirectRestore(
            in: nleTimelineClips,
            expectedIdentifier: expectedIdentifier
        )
    }

    private static func projectLevelPhotoRuntimeSourceIdentitiesForDirectRestore(
        in clips: [AISSProjectMappedClip]
    ) -> Set<String> {
        let sourceIdentities = Self.unidentifiedVideoClipSourceIdentities(in: clips)
        if sourceIdentities.count <= 1 {
            return sourceIdentities
        }
        let splitRoots = Set(sourceIdentities.compactMap(Self.projectRuntimeSplitRootIdentity))
        return splitRoots.count == 1 ? sourceIdentities : []
    }

    private static func projectLevelPhotoRuntimeClipIDRootsForDirectRestore(
        in clips: [AISSProjectMappedClip],
        expectedIdentifier: String? = nil
    ) -> Set<String> {
        var splitRoots = Set(clips.compactMap { clip -> String? in
            guard isUnidentifiedVideoClip(clip) else { return nil }
            return Self.projectRuntimeSplitRootIdentity(for: clip.id)
        })
        splitRoots.formUnion(projectLocalPhotoIdentifierRoots(in: clips))
        splitRoots.formUnion(stalePhotoVideoClipIDRoots(in: clips, expectedIdentifier: expectedIdentifier))
        return splitRoots.count == 1 ? splitRoots : []
    }

    /// Split-root identities of video clips saved with a real-format Photos
    /// identifier that no longer matches the project-level identifier (the
    /// asset was re-picked or the library re-synced after the clips were
    /// split, leaving every clip with a `ph://` source that fetches nothing).
    /// Such clips can only be restored through their clip-ID split lineage,
    /// and only when no clip that does match the project-level identifier
    /// belongs to a different lineage — otherwise a second Photos source
    /// could be overwritten with the wrong video.
    private static func stalePhotoVideoClipIDRoots(
        in clips: [AISSProjectMappedClip],
        expectedIdentifier: String?
    ) -> Set<String> {
        guard let expectedIdentifier = normalizedPhotoLibraryIdentifier(expectedIdentifier) else {
            return []
        }
        var staleRoots: Set<String> = []
        var matchingRoots: Set<String> = []
        for clip in clips {
            guard clip.kind == .video || clip.timelineTrackType == "video",
                  let identifier = clip.sourceURL.flatMap(photoLibraryIdentifier(from:)) else {
                continue
            }
            guard let root = projectRuntimeSplitRootIdentity(for: clip.id) else { return [] }
            if photoLibraryIdentifiersMatch(identifier, expectedIdentifier) {
                matchingRoots.insert(root)
            } else if projectLocalPhotoIdentifierRoot(for: identifier) == nil {
                staleRoots.insert(root)
            }
        }
        guard staleRoots.count == 1,
              matchingRoots.subtracting(staleRoots).isEmpty else {
            return []
        }
        return staleRoots
    }

    private static func videoClipsUseOnlyProjectLocalPhotoIdentifiers(
        _ clips: [AISSProjectMappedClip],
        expectedIdentifier: String
    ) -> Bool {
        clips.allSatisfy { clip in
            guard clip.kind == .video || clip.timelineTrackType == "video" else { return true }
            guard let identifier = clip.sourceURL.flatMap(photoLibraryIdentifier(from:)) else {
                return false
            }
            if photoLibraryIdentifiersMatch(identifier, expectedIdentifier) {
                return true
            }
            return projectLocalPhotoIdentifierRoot(for: identifier) != nil
        }
    }

    private static func projectLocalPhotoIdentifierRoots(
        in clips: [AISSProjectMappedClip]
    ) -> Set<String> {
        Set(clips.compactMap { clip -> String? in
            guard clip.kind == .video || clip.timelineTrackType == "video",
                  let identifier = clip.sourceURL.flatMap(photoLibraryIdentifier(from:)) else {
                return nil
            }
            return projectLocalPhotoIdentifierRoot(for: identifier)
        })
    }

    private static func unidentifiedVideoClipSourceIdentities(
        in clips: [AISSProjectMappedClip]
    ) -> Set<String> {
        Set(clips.compactMap { clip in
            guard isUnidentifiedVideoClip(clip),
                  let sourceURL = clip.sourceURL else {
                return nil
            }
            return runtimeSourceIdentity(for: sourceURL)
        })
    }

    static func isUnidentifiedVideoClip(_ clip: AISSProjectMappedClip) -> Bool {
        guard clip.kind == .video || clip.timelineTrackType == "video" else { return false }
        guard clip.sourceURL?.scheme?.lowercased() != "ph" else { return false }
        return normalizedPhotoLibraryIdentifierCandidates(
            from: clip.sourceURL.flatMap(photoLibraryIdentifier(from:))
        ).isEmpty
    }

    static func runtimeSourceIdentity(for url: URL) -> String {
        let value = url.isFileURL ? url.standardizedFileURL.path : url.absoluteString
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
    }

    static func projectRuntimeSplitRootIdentity(for identity: String) -> String? {
        let trimmed = identity.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !trimmed.isEmpty else { return nil }

        let nsValue = trimmed as NSString
        let pathExtension = nsValue.pathExtension
        var root = pathExtension.isEmpty ? trimmed : nsValue.deletingPathExtension
        while let cutRange = root.range(of: #"_cut_[0-9]+$"#, options: .regularExpression) {
            root.removeSubrange(cutRange)
        }
        guard !root.isEmpty else { return nil }
        return pathExtension.isEmpty ? root : "\(root).\(pathExtension)"
    }

    static func projectLocalPhotoIdentifierRoot(for identifier: String) -> String? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard trimmed.hasPrefix("clip_") || trimmed.contains("_cut_") else { return nil }
        return projectRuntimeSplitRootIdentity(for: trimmed)
    }

    static func photoLibraryIdentifier(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "ph" else { return nil }
        let prefix = "ph://"
        var raw = url.absoluteString.hasPrefix(prefix)
            ? String(url.absoluteString.dropFirst(prefix.count))
            : "\(url.host ?? "")\(url.path)"
        if raw.hasPrefix("/") { raw.removeFirst() }   // ph:/// path separator, not part of the id
        let decoded = raw.removingPercentEncoding ?? raw
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func recordRecentMediaSessionIfPossible(
        reason: String,
        lastTemporarySaveAt: Date? = nil
    ) {
        guard loadedAISSProjectURL == nil,
              projectEditableFinalTrackURL == nil,
              let subtitleURL = activeSRTSaveURL else {
            return
        }
        let photoLibraryVideoIdentifier = selectedPhotoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        guard selectedVideoURL != nil || photoLibraryVideoIdentifier != nil else {
            return
        }

        recentProjects = recentProjectStore.recordMediaSession(
            subtitleURL: subtitleURL,
            videoURL: selectedVideoURL,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            displayName: subtitleAutosaveSourceDisplayName,
            autosaveContext: subtitleAutosaveContext,
            lastTemporarySaveAt: lastTemporarySaveAt
        )
        logAutomation(
            "recent_media_session_recorded",
            fields: [
                "reason": .string(reason),
                "subtitle_filename": .string(AutomationLogger.pathTail(subtitleURL)),
                "has_file_video": .bool(selectedVideoURL != nil),
                "has_photo_video": .bool(photoLibraryVideoIdentifier != nil),
                "recent_count": .int(recentProjects.count),
                "status": .string("ok")
            ]
        )
    }

    func prefetchProjectBrowserEntryForOpen(_ entry: RecentProjectEntry) {
        guard entry.sourceKind == .aissProject else { return }
        projectBrowserPrefetchTask?.cancel()
        projectBrowserPrefetchEntryID = entry.id
        projectBrowserPrefetchModifiedAt = entry.lastOpenedAt
        projectBrowserPrefetchedResult = nil

        let access = recentProjectStore.resolvedAccess(for: entry)
        guard FileManager.default.fileExists(atPath: access.url.path) else {
            access.stopAccessingIfNeeded()
            return
        }
        let loader = projectEditableTrackLoader
        projectBrowserPrefetchTask = Task.detached(priority: .userInitiated) { [weak self, access, entry, loader] in
            defer { access.stopAccessingIfNeeded() }
            do {
                let startedAt = DispatchTime.now().uptimeNanoseconds
                let result = try loader(access.url)
                let durationMS = Int(
                    (DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000
                )
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self,
                          self.projectBrowserPrefetchEntryID == entry.id,
                          self.projectBrowserPrefetchModifiedAt == entry.lastOpenedAt else { return }
                    self.projectBrowserPrefetchedResult = result
                    self.projectBrowserPrefetchTask = nil
                    self.logAutomation(
                        "project_browser_prefetch_finished",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(access.url)),
                            "loader_duration_ms": .int(durationMS),
                            "status": .string("ready")
                        ]
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self, self.projectBrowserPrefetchEntryID == entry.id else { return }
                    self.projectBrowserPrefetchTask = nil
                    self.projectBrowserPrefetchedResult = nil
                    self.logAutomation(
                        "project_browser_prefetch_finished",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(access.url)),
                            "reason": .string(error.localizedDescription),
                            "status": .string("error")
                        ]
                    )
                }
            }
        }
    }

    func openRecentProject(_ entry: RecentProjectEntry) {
        requestCancelWhisperMenuModelPrewarm(reason: "project_open")
        if entry.sourceKind == .mediaSession {
            openRecentMediaSession(entry)
            return
        }
        if entry.sourceKind == .fcpxmlProject {
            openRecentFCPXMLProject(entry)
            return
        }
        let isProjectOpenTimingTraceActive = ensureProjectOpenTimingTrace(
            for: entry,
            surface: "recent_project_open"
        )

        let access = recentProjectStore.resolvedAccess(for: entry)

        guard FileManager.default.fileExists(atPath: access.url.path) else {
            access.stopAccessingIfNeeded()
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            statusMessage = AppUIStrings.recentProjectUnavailableMessage
            logAutomation(
                "recent_project_unavailable",
                fields: [
                    "filename": .string(entry.displayName),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("missing")
                ]
            )
            return
        }
        if isProjectOpenTimingTraceActive {
            markProjectBrowserDismissStartedIfNeeded(
                surface: "recent_project_open",
                browserPresented: false
            )
        }

        logAutomation(
            "recent_project_opened",
            fields: fieldsWithProjectOpenTrace([
                "filename": .string(entry.displayName),
                "status": .string("requested")
            ], context: currentProjectOpenTraceContext())
        )
        logAutomation(
            "project_open_background_load_started",
            fields: fieldsWithProjectOpenTrace([
                "filename": .string(AutomationLogger.pathTail(access.url)),
                "source": .string("recent_project_open"),
                "status": .string("started")
            ], context: currentProjectOpenTraceContext())
        )
        projectOpenLoadTask?.cancel()
        if projectBrowserPrefetchEntryID == entry.id,
           projectBrowserPrefetchModifiedAt == entry.lastOpenedAt,
           let prefetchedResult = projectBrowserPrefetchedResult {
            projectBrowserPrefetchedResult = nil
            projectBrowserPrefetchEntryID = nil
            projectBrowserPrefetchModifiedAt = nil
            logAutomation(
                "project_open_background_load_finished",
                fields: fieldsWithProjectOpenTrace([
                    "filename": .string(AutomationLogger.pathTail(access.url)),
                    "loader_queue_delay_ms": .int(0),
                    "loader_duration_ms": .int(0),
                    "source": .string("project_browser_prefetch_cache"),
                    "status": .string("loaded")
                ], context: currentProjectOpenTraceContext())
            )
            loadAISSProject(from: access.url, preloadedResult: prefetchedResult)
            restoreRecentAutosaveNLETimelineIfAvailable(for: entry)
            access.stopAccessingIfNeeded()
            projectOpenLoadTask = nil
            return
        }
        let loader = projectEditableTrackLoader
        let loaderQueuedAt = DispatchTime.now().uptimeNanoseconds
        projectOpenLoadTask = Task.detached(priority: .userInitiated) { [weak self, access, entry, loader] in
            defer {
                access.stopAccessingIfNeeded()
            }
            do {
                let startedAt = DispatchTime.now().uptimeNanoseconds
                let result = try loader(access.url)
                let finishedAt = DispatchTime.now().uptimeNanoseconds
                guard !Task.isCancelled else { return }
                let queueDelayMS = Int((startedAt - loaderQueuedAt) / 1_000_000)
                let loaderDurationMS = Int((finishedAt - startedAt) / 1_000_000)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.logAutomation(
                        "project_open_background_load_finished",
                        fields: self.fieldsWithProjectOpenTrace([
                            "filename": .string(AutomationLogger.pathTail(access.url)),
                            "loader_queue_delay_ms": .int(queueDelayMS),
                            "loader_duration_ms": .int(loaderDurationMS),
                            "source": .string("recent_project_open"),
                            "status": .string("loaded")
                        ], context: self.currentProjectOpenTraceContext())
                    )
                    self.loadAISSProject(from: access.url, preloadedResult: result)
                    self.restoreRecentAutosaveNLETimelineIfAvailable(for: entry)
                    self.projectOpenLoadTask = nil
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.logAutomation(
                        "project_open_background_load_finished",
                        fields: self.fieldsWithProjectOpenTrace([
                        "filename": .string(AutomationLogger.pathTail(access.url)),
                        "source": .string("recent_project_open"),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                        ], context: self.currentProjectOpenTraceContext())
                    )
                    self.reportAISSProjectLoadFailure(error, url: access.url)
                    self.projectOpenLoadTask = nil
                }
            }
        }
    }

    /// Opens a managed native `.fcpxml` project from the project browser. The
    /// file lives in the app's managed project directory (not security-scoped),
    /// and `loadFCPXMLProject` reads + reconstructs it synchronously.
    private func openRecentFCPXMLProject(_ entry: RecentProjectEntry) {
        let access = recentProjectStore.resolvedAccess(for: entry)
        defer {
            access.stopAccessingIfNeeded()
        }

        guard FileManager.default.fileExists(atPath: access.url.path) else {
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            statusMessage = AppUIStrings.recentProjectUnavailableMessage
            logAutomation(
                "recent_project_unavailable",
                fields: [
                    "filename": .string(entry.displayName),
                    "source_kind": .string(entry.sourceKind.rawValue),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("missing")
                ]
            )
            return
        }

        logAutomation(
            "recent_project_opened",
            fields: [
                "filename": .string(entry.displayName),
                "source_kind": .string(entry.sourceKind.rawValue),
                "status": .string("requested")
            ]
        )
        loadFCPXMLProject(from: access.url)
    }

    private func openRecentMediaSession(_ entry: RecentProjectEntry) {
        let access = recentProjectStore.resolvedAccess(for: entry)
        defer {
            access.stopAccessingIfNeeded()
        }

        guard FileManager.default.fileExists(atPath: access.url.path) else {
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            statusMessage = AppUIStrings.recentProjectUnavailableMessage
            logAutomation(
                "recent_project_unavailable",
                fields: [
                    "filename": .string(entry.displayName),
                    "source_kind": .string(entry.sourceKind.rawValue),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("missing")
                ]
            )
            return
        }

        logAutomation(
            "recent_project_opened",
            fields: [
                "filename": .string(entry.displayName),
                "source_kind": .string(entry.sourceKind.rawValue),
                "status": .string("requested")
            ]
        )

        let restoresAutosavedNLETimeline = hasRecentAutosavedNLETimeline(for: entry)
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = nil

        guard loadSrt(from: access.url, allowCompanionFolderFallback: false) else {
            return
        }

        let restoredVideoURL: URL?
        if let videoPath = entry.videoPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !videoPath.isEmpty {
            let videoURL = URL(fileURLWithPath: videoPath)
            if FileManager.default.fileExists(atPath: videoURL.path) {
                restoredVideoURL = videoURL
                if restoresAutosavedNLETimeline {
                    replaceSelectedVideoURL(with: videoURL)
                } else {
                    loadVideo(from: videoURL)
                }
            } else {
                restoredVideoURL = nil
                logAutomation(
                    "recent_media_session_video_unavailable",
                    fields: [
                        "filename": .string(entry.displayName),
                        "video_path": .string(videoPath),
                        "status": .string("missing")
                    ]
                )
            }
        } else {
            restoredVideoURL = nil
        }

        let photoLibraryVideoIdentifier = entry.photoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        if restoredVideoURL == nil,
           let photoLibraryVideoIdentifier {
            replaceSelectedPhotoLibraryVideo(with: photoLibraryVideoIdentifier)
            if !restoresAutosavedNLETimeline {
                restoreRecentMediaSessionPhotoVideo(
                    localIdentifier: photoLibraryVideoIdentifier,
                    displayName: entry.displayName
                )
            }
        }

        recentProjects = recentProjectStore.recordMediaSession(
            subtitleURL: access.url,
            videoURL: restoredVideoURL,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            displayName: entry.displayName,
            autosaveContext: entry.autosaveContext,
            lastTemporarySaveAt: entry.lastTemporarySaveAt
        )
        restoreRecentAutosaveNLETimelineIfAvailable(for: entry)
    }

    /// Reattaches playback for a recent mixed-media session's Photos video.
    /// Mirrors `restorePhotoLibraryVideoForProjectLoad`: the persisted
    /// identifier is the session's durable identity, so a failed asset load
    /// (revoked access, re-synced library, simulator without the asset) must
    /// NOT clear `selectedPhotoLibraryVideoIdentifier` the way the
    /// user-initiated picker failure path (`handlePhotoLibraryVideoOpenFailure`)
    /// does — it only reports that playback is unavailable.
    private func restoreRecentMediaSessionPhotoVideo(
        localIdentifier: String,
        displayName: String
    ) {
        let requestID = UUID()
        photoLibraryVideoLoadRequestID = requestID
        statusMessage = AppUIStrings.photoVideoOpeningMessage
        logAutomation(
            "photo_video_open_requested",
            fields: [
                "source": .string("recent_media_session"),
                "has_identifier": .bool(true),
                "status": .string("requested")
            ]
        )
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let video = try await self.photoLibraryVideoProjectLoader(localIdentifier)
                guard self.photoLibraryVideoLoadRequestID == requestID,
                      Self.photoLibraryIdentifiersMatch(
                        self.selectedPhotoLibraryVideoIdentifier,
                        localIdentifier
                      ) else {
                    return
                }
                self.loadPhotoLibraryVideo(video)
            } catch {
                guard self.photoLibraryVideoLoadRequestID == requestID else { return }
                self.statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
                self.logAutomation(
                    "recent_media_session_photo_video_unavailable",
                    fields: [
                        "filename": .string(displayName),
                        "source": .string("recent_media_session"),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
    }

    private func hasRecentAutosavedNLETimeline(for entry: RecentProjectEntry) -> Bool {
        guard let context = entry.autosaveContext,
              let snapshot = try? subtitleAutosaveBackupStore.backup(for: context),
              let env = snapshot.env else {
            return false
        }
        return env.nleTimelineClips.count > 1
    }

    private func restoreRecentAutosaveNLETimelineIfAvailable(for entry: RecentProjectEntry) {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let context = entry.autosaveContext else { return }
        do {
            guard let snapshot = try subtitleAutosaveBackupStore.backup(for: context),
                  let env = snapshot.env else {
                return
            }
            let shouldRestoreTimeline = !env.nleTimelineClips.isEmpty
            let shouldRestoreCanvas = env.hasVideoCanvasDisplaySettingsPayload
                && env.videoCanvasDisplaySettings != videoCanvasDisplaySettings
            let shouldRestoreCutBoundaries = env.hasCutBoundaryPayload
            guard shouldRestoreTimeline || shouldRestoreCanvas || shouldRestoreCutBoundaries else {
                return
            }
            if shouldRestoreTimeline {
                replaceNLETimeline(
                    with: env.nleTimelineClips,
                    selectedClipID: env.selectedNLEClipID,
                    primaryFPS: env.nleTimelinePrimaryFPS
                )
                refreshNLETimelineUnsavedChanges()
            }
            if shouldRestoreCanvas {
                videoCanvasDisplaySettings = env.videoCanvasDisplaySettings
                refreshVideoCanvasDisplaySettingsUnsavedChanges()
            }
            if shouldRestoreCutBoundaries {
                let restoredClips = shouldRestoreTimeline ? env.nleTimelineClips : nleTimelineClips
                let restoredTotalFrames = max(
                    videoState.totalFrames,
                    restoredClips.map(\.timelineEndFrame).max() ?? 0,
                    env.cutBoundaries.map(\.frame).max() ?? 0
                )
                timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
                    clips: restoredClips,
                    cutBoundaries: env.cutBoundaries,
                    totalFrames: restoredTotalFrames
                )
                refreshCutBoundaryUnsavedChanges()
            }
            applyLoadedProjectMarkers(env.markers)
            refreshMarkerUnsavedChanges()
            logAutomation(
                "nle_multiclip_autosave_restored",
                fields: [
                    "source_kind": .string(entry.sourceKind.rawValue),
                    "clip_count": .int(env.nleTimelineClips.count),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "video_canvas_restored": .bool(shouldRestoreCanvas),
                    "cut_boundary_restored": .bool(shouldRestoreCutBoundaries),
                    "cut_boundary_count": .int(env.cutBoundaries.count),
                    "nle_multiclip_autosave_restore_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "nle_multiclip_autosave_restore_failed",
                fields: [
                    "source_kind": .string(entry.sourceKind.rawValue),
                    "nle_multiclip_autosave_restore_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("error"),
                    "failure": .string(error.localizedDescription)
                ]
            )
        }
    }

    func currentProjectCutBoundariesForPersistence() -> [AISSProjectCutBoundary] {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(
            videoState.totalFrames,
            timelineCutBoundaryCandidates.totalFrames,
            timelineCutBoundaryCandidates.candidates.map(\.frame).max() ?? 0
        )
        guard totalFrames > 1 else { return [] }
        return timelineCutBoundaryCandidates.candidates.compactMap { candidate in
            let frame = FrameClockSync.clampedFrame(candidate.frame, totalFrames: totalFrames)
            guard frame > 0, frame < totalFrames else { return nil }
            let kind: AISSProjectCutBoundaryKind = candidate.kind == .exact ? .exact : .detected
            return AISSProjectCutBoundary(
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                kind: kind,
                source: "taption",
                detector: kind == .exact ? "timeline-cut-boundary-store" : "manual-vad-provisional-detection",
                status: kind == .exact ? "confirmed" : "provisional"
            )
        }
    }

    // MARK: - Owner-approved commercial-NLE UX candidate: user timeline markers

    /// Serializes the in-memory marker store to the persisted project shape.
    func currentProjectMarkersForPersistence() -> [AISSProjectMarker] {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(1, videoState.totalFrames)
        return timelineMarkers.markers.map { marker in
            let frame = FrameClockSync.clampedFrame(marker.frame, totalFrames: totalFrames)
            return AISSProjectMarker(
                id: marker.id,
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                label: marker.label,
                color: marker.colorHex
            )
        }
    }

    /// Rebuilds the in-memory marker store from a loaded project.
    func applyLoadedProjectMarkers(_ markers: [AISSProjectMarker]) {
        timelineMarkers = TimelineMarkerStore(
            markers: markers.map { marker in
                TimelineMarker(
                    id: marker.id,
                    frame: marker.frame,
                    label: marker.label,
                    colorHex: marker.color.isEmpty ? TimelineMarker.defaultColorHex : marker.color
                )
            }
        )
    }

    /// Drops a marker at the current playhead (or removes the one already
    /// sitting there — a toggle), then flags the edit for autosave.
    func toggleMarkerAtPlayhead() {
        let frame = videoState.currentFrame
        let totalFrames = max(1, videoState.totalFrames)
        if let existing = timelineMarkers.nearestMarker(to: frame, maximumDistance: 0) {
            timelineMarkers = timelineMarkers.removing(id: existing.id)
            logAutomation("timeline_marker_removed", fields: ["frame": .int(frame)])
        } else {
            timelineMarkers = timelineMarkers.adding(
                frame: frame,
                id: "marker-\(UUID().uuidString.lowercased())",
                totalFrames: totalFrames
            )
            logAutomation("timeline_marker_added", fields: ["frame": .int(frame)])
        }
        refreshMarkerUnsavedChanges()
    }

    /// Adds a marker at an explicit frame (e.g. a segment start) if one is not
    /// already there. Used by the segment context menu.
    func addMarker(atFrame frame: Int) {
        _ = createMarker(atFrame: frame, source: "segment_context_menu")
    }

    @discardableResult
    func createMarker(atFrame frame: Int, source: String = "timeline_ruler") -> TimelineMarker? {
        let totalFrames = max(1, videoState.totalFrames)
        let clamped = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        if let existing = timelineMarkers.nearestMarker(to: clamped, maximumDistance: 0) {
            return existing
        }
        let marker = TimelineMarker(
            id: "marker-\(UUID().uuidString.lowercased())",
            frame: clamped
        )
        timelineMarkers = timelineMarkers.adding(
            frame: clamped,
            id: marker.id,
            totalFrames: totalFrames
        )
        logAutomation(
            "timeline_marker_added",
            fields: ["frame": .int(clamped), "source": .string(source)]
        )
        refreshMarkerUnsavedChanges()
        return timelineMarkers.marker(withID: marker.id)
    }

    func removeMarker(id: String) {
        guard timelineMarkers.marker(withID: id) != nil else { return }
        timelineMarkers = timelineMarkers.removing(id: id)
        logAutomation("timeline_marker_removed", fields: ["marker_id": .string(id)])
        refreshMarkerUnsavedChanges()
    }

    func updateMarkerMemo(id: String, memo: String) {
        guard let marker = timelineMarkers.marker(withID: id) else { return }
        let boundedMemo = String(memo.prefix(2_000))
        guard marker.label != boundedMemo else { return }
        timelineMarkers = timelineMarkers.updatingMemo(id: id, memo: boundedMemo)
        logAutomation(
            "timeline_marker_memo_updated",
            fields: [
                "marker_id": .string(id),
                "frame": .int(marker.frame),
                "memo_length": .int(boundedMemo.count)
            ]
        )
        refreshMarkerUnsavedChanges()
    }

    func jumpToMarker(id: String) {
        guard let marker = timelineMarkers.marker(withID: id) else { return }
        jumpToFrame(marker.frame)
    }

    func jumpToAdjacentMarker(forward: Bool) {
        let frame = videoState.currentFrame
        let target = forward
            ? timelineMarkers.markerAfter(frame: frame)
            : timelineMarkers.markerBefore(frame: frame)
        guard let target else { return }
        jumpToFrame(target.frame)
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
