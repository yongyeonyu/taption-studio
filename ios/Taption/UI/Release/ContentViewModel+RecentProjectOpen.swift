import AVFoundation
import Foundation

/// A media-session bookmark may follow its SRT across app-container changes,
/// while its companion video is stored only as an absolute path. Rebase only
/// a sibling video in the same original folder; unrelated external media is
/// never silently redirected into Taption Documents.
nonisolated enum RecentMediaSessionVideoRecovery {
    static func availableURL(
        storedVideoPath: String,
        storedSubtitlePath: String,
        resolvedSubtitleURL: URL,
        fileManager: FileManager = .default
    ) -> URL? {
        let video = URL(fileURLWithPath: storedVideoPath).standardizedFileURL
        if fileManager.fileExists(atPath: video.path) { return video }
        let storedSubtitle = URL(fileURLWithPath: storedSubtitlePath).standardizedFileURL
        guard video.deletingLastPathComponent() == storedSubtitle.deletingLastPathComponent(),
              storedSubtitle != resolvedSubtitleURL.standardizedFileURL else { return nil }
        let companion = resolvedSubtitleURL.deletingLastPathComponent()
            .appendingPathComponent(video.lastPathComponent).standardizedFileURL
        return fileManager.fileExists(atPath: companion.path) ? companion : nil
    }
}

extension ContentViewModel {
    func removeRecentMediaSessionFromHistory(_ entry: RecentProjectEntry) {
        guard entry.sourceKind == .mediaSession else { return }
        recentProjects = recentProjectStore.removeProject(id: entry.id)
        logAutomation("recent_media_session_removed_from_history", fields: [
            "filename": .string(entry.displayName),
            "recent_count": .int(recentProjects.count),
            "status": .string("ok")
        ])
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
                let startedAt = DiagnosticsClock.now()
                let result = try loader(access.url)
                let durationMS = DiagnosticsClock.elapsedMillisecondsInt(since: startedAt)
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
                            // D-4: one monotonic clock plus its start sample.
                            "started_at_ms": .double(
                                DiagnosticsClock.startedAtMilliseconds(startedAt)
                            ),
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
        // Selecting any new browser entry invalidates the previous open before
        // its cancellation-ignoring loader can return.
        projectOpenLoadSession.cancel()
        if entry.isCollectionEntry {
            let group: RecentProjectEntry?
            if entry.isGroupProject { group = entry }
            else {
                group = recentProjectStore.collectionProjects().first {
                    $0.isGroupProject && $0.collectionIdentity == entry.collectionIdentity
                }
            }
            guard let group else {
                statusMessage = AppUIStrings.recentProjectUnavailableMessage
                return
            }
            let access = recentProjectStore.resolvedAccess(for: group)
            let manifest = access.url.lastPathComponent == "collection.json" ? access.url
                : access.url.appendingPathComponent("collection.json")
            guard FileManager.default.fileExists(atPath: manifest.path), let openGroupProjectHandler else {
                access.stopAccessingIfNeeded()
                statusMessage = AppUIStrings.recentProjectUnavailableMessage
                return
            }
            isProjectBrowserPresented = false
            Task { @MainActor in
                defer { access.stopAccessingIfNeeded() }
                await openGroupProjectHandler(manifest, entry.collectionChildID)
            }
            return
        }
        if entry.sourceKind == .mediaSession {
            openRecentMediaSession(entry)
            return
        }
        if entry.isFCPXMLProject {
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
        let requestID = projectOpenLoadSession.beginRequest()
        if projectBrowserPrefetchEntryID != entry.id {
            // A prefetch armed for a DIFFERENT card must not outlive this
            // open: it holds its own security scope on the other project's
            // URL and can still publish a stale result against the loader
            // this open is about to start. Same-entry prefetches are
            // consumed by the fast path below instead.
            projectBrowserPrefetchTask?.cancel()
            projectBrowserPrefetchTask = nil
            projectBrowserPrefetchEntryID = nil
            projectBrowserPrefetchModifiedAt = nil
            projectBrowserPrefetchedResult = nil
        }
        if projectBrowserPrefetchEntryID == entry.id,
           projectBrowserPrefetchModifiedAt == entry.lastOpenedAt,
           let prefetchedResult = projectBrowserPrefetchedResult {
            guard projectOpenLoadSession.finishRequest(requestID) else {
                access.stopAccessingIfNeeded()
                return
            }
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
            return
        }
        let loader = projectEditableTrackLoader
        let loaderQueuedAt = DiagnosticsClock.now()
        let openTask = Task.detached(priority: .userInitiated) { [weak self, access, entry, loader] in
            defer {
                access.stopAccessingIfNeeded()
            }
            do {
                let startedAt = DiagnosticsClock.now()
                let result = try loader(access.url)
                let finishedAt = DiagnosticsClock.now()
                guard !Task.isCancelled else { return }
                let queueDelayMS = Int(
                    DiagnosticsClock.milliseconds(from: loaderQueuedAt, to: startedAt).rounded()
                )
                let loaderDurationMS = Int(
                    DiagnosticsClock.milliseconds(from: startedAt, to: finishedAt).rounded()
                )
                await MainActor.run { [weak self] in
                    guard let self,
                          self.projectOpenLoadSession.finishRequest(requestID) else {
                        return
                    }
                    self.logAutomation(
                        "project_open_background_load_finished",
                        fields: self.fieldsWithProjectOpenTrace([
                            "filename": .string(AutomationLogger.pathTail(access.url)),
                            // D-4: queue wait and real load are separate deltas
                            // of one monotonic clock, shipped with their origin.
                            "started_at_ms": .double(
                                DiagnosticsClock.startedAtMilliseconds(loaderQueuedAt)
                            ),
                            "loader_queue_delay_ms": .int(queueDelayMS),
                            "loader_duration_ms": .int(loaderDurationMS),
                            "source": .string("recent_project_open"),
                            "status": .string("loaded")
                        ], context: self.currentProjectOpenTraceContext())
                    )
                    self.loadAISSProject(from: access.url, preloadedResult: result)
                    self.restoreRecentAutosaveNLETimelineIfAvailable(for: entry)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self,
                          self.projectOpenLoadSession.finishRequest(requestID) else {
                        return
                    }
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
                }
            }
        }
        projectOpenLoadSession.install(openTask, for: requestID)
    }

    /// Opens a managed native `.fcpxml` project from the project browser. The
    /// validated frame-sidecar plan is read, authenticated and hydrated away
    /// from the main actor; only the exact prepared state is applied on return.
    private func openRecentFCPXMLProject(_ entry: RecentProjectEntry) {
        let isProjectOpenTimingTraceActive = ensureProjectOpenTimingTrace(
            for: entry,
            surface: "recent_fcpxml_project_open"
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
                    "source_kind": .string(entry.sourceKind.rawValue),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("missing")
                ]
            )
            return
        }
        if isProjectOpenTimingTraceActive {
            markProjectBrowserDismissStartedIfNeeded(
                surface: "recent_fcpxml_project_open",
                browserPresented: false
            )
        }

        logAutomation(
            "recent_project_opened",
            fields: fieldsWithProjectOpenTrace([
                "filename": .string(entry.displayName),
                "source_kind": .string(entry.sourceKind.rawValue),
                "status": .string("requested")
            ], context: currentProjectOpenTraceContext())
        )
        logAutomation(
            "project_open_background_load_started",
            fields: fieldsWithProjectOpenTrace([
                "filename": .string(AutomationLogger.pathTail(access.url)),
                "source": .string("recent_fcpxml_project_open"),
                "status": .string("started")
            ], context: currentProjectOpenTraceContext())
        )
        let requestID = projectOpenLoadSession.beginRequest()
        let resolver = validatedFrameSidecarOpenResolver
        let loaderQueuedAt = DiagnosticsClock.now()
        let openTask = Task.detached(
            priority: .userInitiated
        ) { [weak self, access] in
            defer { access.stopAccessingIfNeeded() }
            let startedAt = DiagnosticsClock.now()
            let resolution = resolver(access.url)
            let finishedAt = DiagnosticsClock.now()
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self,
                      self.projectOpenLoadSession.finishRequest(requestID) else {
                    return
                }
                let queueDelayMS = Int(
                    DiagnosticsClock.milliseconds(
                        from: loaderQueuedAt,
                        to: startedAt
                    ).rounded()
                )
                let loaderDurationMS = Int(
                    DiagnosticsClock.milliseconds(
                        from: startedAt,
                        to: finishedAt
                    ).rounded()
                )
                self.logAutomation(
                    "project_open_background_load_finished",
                    fields: self.fieldsWithProjectOpenTrace([
                        "filename": .string(
                            AutomationLogger.pathTail(access.url)
                        ),
                        "loader_queue_delay_ms": .int(queueDelayMS),
                        "loader_duration_ms": .int(loaderDurationMS),
                        "source": .string("recent_fcpxml_project_open"),
                        "status": .string("loaded")
                    ], context: self.currentProjectOpenTraceContext())
                )
                if let plan = self.recordValidatedFrameSidecarOpenResolution(
                    resolution,
                    url: access.url
                ) {
                    self.flushAutosaveBackupIfNeeded(
                        reason: SubtitleAutosaveTrigger.importReplace.rawValue
                    )
                    self.applyOpenedFCPXMLProject(plan)
                } else {
                    // Foreign/legacy projects use the canonical compatibility
                    // parser. Managed Taption projects take the background fast
                    // path above; this fallback preserves existing behavior.
                    _ = self.loadFCPXMLProject(from: access.url)
                }
            }
        }
        projectOpenLoadSession.install(openTask, for: requestID)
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
            if let videoURL = RecentMediaSessionVideoRecovery.availableURL(
                storedVideoPath: videoPath,
                storedSubtitlePath: entry.path,
                resolvedSubtitleURL: access.url
            ) {
                restoredVideoURL = videoURL
                if videoURL.path != videoPath {
                    logAutomation("recent_media_session_video_rebased", fields: [
                        "filename": .string(entry.displayName),
                        "status": .string("ok")
                    ])
                }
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
                        "video_path": .string(DiagnosticsUserContentMask.path(videoPath)),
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
        return env.nleTimelineClips.count > 1 || !env.timelineFillerState.isEmpty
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
                || !env.timelineFillerState.isEmpty
            let shouldRestoreCanvas = env.hasVideoCanvasDisplaySettingsPayload
                && env.videoCanvasDisplaySettings != videoCanvasDisplaySettings
            let shouldRestoreCutBoundaries = env.hasCutBoundaryPayload
            guard shouldRestoreTimeline || shouldRestoreCanvas || shouldRestoreCutBoundaries else {
                return
            }
            if shouldRestoreTimeline {
                guard replaceNLETimeline(
                    with: env.nleTimelineClips,
                    selectedClipID: env.selectedNLEClipID,
                    primaryFPS: env.nleTimelinePrimaryFPS,
                    transitions: env.nleClipTransitions,
                    transitionDetails: env.nleClipTransitionDetails,
                    fillerState: env.timelineFillerState
                ) else {
                    return
                }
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
                    env.timelineFillerState.totalFrames,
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
            prewarmLoadedProjectEditingRuntime(source: "recent_project_autosave_restore")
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

}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
