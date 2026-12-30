import AVFoundation
import FinalierDecorKit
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
    /// Drops recent rows that cannot be opened now (see
    /// `RecentProjectStore.availability(of:)`) and publishes the list before
    /// returning. Called when Home/the project browser is about to show the
    /// list; the per-tap removal in the open path stays as the last guard.
    @discardableResult
    func pruneUnavailableRecentProjects(reason: String) -> [RecentProjectEntry] {
        let prune = recentProjectStore.pruneUnavailableEntries()
        recentProjects = prune.kept
        if !prune.removed.isEmpty {
            logAutomation(
                "recent_projects_unavailable_pruned",
                fields: [
                    "reason": .string(reason),
                    "removed_count": .int(prune.removed.count),
                    "removed_reasons": .string(prune.removed.map(\.reason.rawValue).joined(separator: ",")),
                    "recent_count": .int(prune.kept.count),
                    "status": .string("ok")
                ]
            )
        }
        return prune.kept
    }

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
              let subtitleURL = activeSRTSaveURL,
              !isHelpPracticeSession else {
            return
        }
        let photoLibraryVideoIdentifier = selectedPhotoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        guard selectedVideoURL != nil || photoLibraryVideoIdentifier != nil else {
            return
        }

        // The example project keeps its localized name instead of its file name.
        let exampleName = HelpExampleProjectLocation.isExample(path: subtitleURL.path)
            ? recentProjects.first { HelpExampleProjectLocation.isExample(path: $0.path) }?.displayName
            : nil
        recentProjects = recentProjectStore.recordMediaSession(
            subtitleURL: subtitleURL,
            videoURL: selectedVideoURL,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            displayName: exampleName ?? subtitleAutosaveSourceDisplayName,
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

    func openRecentProject(_ entry: RecentProjectEntry) {
        // Unsaved edits of the current project are published before another
        // one replaces the session; a failed save keeps the session.
        guard !deferSessionReplacementUntilSaved(
            source: "recent_project_open",
            replay: { [weak self] in self?.openRecentProject(entry) }
        ) else { return }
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
        guard entry.isFinalierProject else {
            // Rows of removed project formats are never opened.
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            statusMessage = AppUIStrings.projectImportUnsupportedMessage
            return
        }
        openRecentFinalierProject(entry)
    }

    /// Opens a managed `.finalier` package from the project browser. The package
    /// is read, validated and decoded away from the main actor; only the exact
    /// prepared plan is applied on return.
    private func openRecentFinalierProject(_ entry: RecentProjectEntry) {
        let isProjectOpenTimingTraceActive = ensureProjectOpenTimingTrace(
            for: entry,
            surface: "recent_finalier_project_open"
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
                surface: "recent_finalier_project_open",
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
                "source": .string("recent_finalier_project_open"),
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
                        "source": .string("recent_finalier_project_open"),
                        "status": .string("loaded")
                    ], context: self.currentProjectOpenTraceContext())
                )
                guard let resolved = self.recordFinalierOpenResolution(
                    resolution,
                    url: access.url
                ) else {
                    return
                }
                self.applyResolvedFinalierOpen(resolved, url: access.url)
                // The recovery copy is re-applied only over the exact head it
                // was captured on, for this same project.
                guard let openedProjectID = FinalierProjectStore
                    .autosaveBackupIdentity(of: access.url)?.projectID else {
                    return
                }
                self.restoreRecentAutosaveNLETimelineIfAvailable(
                    for: entry,
                    openedFinalierHead: (
                        projectID: openedProjectID,
                        generationID: resolved.diagnostics.generationID
                    )
                )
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

        // A successfully opened loose SRT session has no decoration sidecar.
        decor.load(.init())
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

    /// `openedFinalierHead` is the package identity and head generation that
    /// was just installed; nil for a media session, which has no generations.
    func restoreRecentAutosaveNLETimelineIfAvailable(
        for entry: RecentProjectEntry,
        openedFinalierHead: (projectID: UUID, generationID: UUID)? = nil
    ) {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let context = entry.autosaveContext else { return }
        do {
            guard let snapshot = try subtitleAutosaveBackupStore.backup(for: context),
                  let env = snapshot.env else {
                return
            }
            if let openedFinalierHead,
               !snapshot.metadata.isRestorable(
                overProjectID: openedFinalierHead.projectID,
                headGenerationID: openedFinalierHead.generationID
               ) {
                logAutomation(
                    "nle_multiclip_autosave_restore_skipped",
                    fields: [
                        "source_kind": .string(entry.sourceKind.rawValue),
                        "has_backup_identity": .bool(
                            snapshot.metadata.projectID != nil
                                && snapshot.metadata.parentGenerationID != nil
                        ),
                        "same_project": .bool(
                            snapshot.metadata.projectID == openedFinalierHead.projectID
                        ),
                        "status": .string("stale")
                    ]
                )
                return
            }
            let shouldRestoreTimeline = !env.nleTimelineClips.isEmpty
                || !env.timelineFillerState.isEmpty
            let shouldRestoreCanvas = env.hasVideoCanvasDisplaySettingsPayload
                && env.videoCanvasDisplaySettings != videoCanvasDisplaySettings
            let shouldRestoreCutBoundaries = env.hasCutBoundaryPayload
            // REVFIX1128 #2: only over a package head, where the identity
            // gate above proved the copy was captured on this generation.
            let restoredSubtitles = SubtitleAutosaveRestorePolicy.subtitlesToRestore(
                copy: env.subtitles,
                current: subtitles,
                openedOverPackageHead: openedFinalierHead != nil
            )
            // TYPFX1212: same gate as the rows; the effect is keyed by row id.
            let restoredTypingEffect = SubtitleAutosaveRestorePolicy.typingEffectToRestore(
                copy: env.subtitleTypingEffect,
                current: subtitleTypingEffect,
                openedOverPackageHead: openedFinalierHead != nil
            )
            // EMPHDS1213: same gate; emphasis is keyed by row id too.
            let restoredEmphasis = SubtitleAutosaveRestorePolicy.emphasisToRestore(
                copy: env.subtitleEmphasis,
                current: subtitleEmphasis,
                openedOverPackageHead: openedFinalierHead != nil
            )
            guard shouldRestoreTimeline || shouldRestoreCanvas || shouldRestoreCutBoundaries
                    || restoredSubtitles != nil || restoredTypingEffect != nil
                    || restoredEmphasis != nil else {
                return
            }
            if shouldRestoreTimeline {
                guard replaceNLETimeline(
                    with: env.nleTimelineClips,
                    selectedClipID: env.selectedNLEClipID,
                    primaryFPS: env.nleTimelinePrimaryFPS,
                    transitions: env.nleClipTransitions,
                    transitionDetails: env.nleClipTransitionDetails,
                    fillerState: env.timelineFillerState,
                    clipLinks: env.clipLinks
                ) else {
                    return
                }
                refreshNLETimelineUnsavedChanges()
                if let data = env.linkedDecor, let recovered = try? DecorDocumentCodec.decode(data) {
                    decor.replace(recovered)
                }
                // Debug-only fixture hook: a restored single clip never passes
                // through the media-open path, so split it here as well.
                applyForcedNLEMulticlipFixtureIfNeeded()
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
            if let restoredSubtitles {
                // After the clips: a clip restore must not re-derive the rows.
                subtitles = restoredSubtitles
                refreshSubtitleUnsavedChanges()
            }
            if let restoredTypingEffect {
                subtitleTypingEffect = restoredTypingEffect
                refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
            }
            if let restoredEmphasis {
                subtitleEmphasis = restoredEmphasis
                refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
            }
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
                    "subtitles_restored": .bool(restoredSubtitles != nil),
                    "typing_effect_restored": .bool(restoredTypingEffect != nil),
                    "emphasis_restored": .bool(restoredEmphasis != nil),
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

/// REVFIX1128 #2: which subtitle rows a recovery copy puts back.
nonisolated enum SubtitleAutosaveRestorePolicy {
    /// TYPFX1212: the copy's typing-effect state, under the same rule as the
    /// rows: only over a matched package head, only when it differs, and never
    /// from a copy that predates the field.
    static func typingEffectToRestore(
        copy: SubtitleTypingEffectSettings?,
        current: SubtitleTypingEffectSettings,
        openedOverPackageHead: Bool
    ) -> SubtitleTypingEffectSettings? {
        guard openedOverPackageHead, let copy, copy != current else { return nil }
        return copy
    }

    /// EMPHDS1213: the copy's emphasis, under the same rule as the typing
    /// effect.
    static func emphasisToRestore(
        copy: SubtitleEmphasis?,
        current: SubtitleEmphasis,
        openedOverPackageHead: Bool
    ) -> SubtitleEmphasis? {
        guard openedOverPackageHead, let copy, copy != current else { return nil }
        return copy
    }

    /// The copy's rows, when it has any, they differ from the opened rows,
    /// and the copy was matched to the opened package head. Nil otherwise: a
    /// copy from an older build has no rows, and a media session has no head
    /// to prove the copy's age against.
    static func subtitlesToRestore(
        copy: [SubtitleSegment]?,
        current: [SubtitleSegment],
        openedOverPackageHead: Bool
    ) -> [SubtitleSegment]? {
        guard openedOverPackageHead, let copy, !copy.isEmpty, copy != current else { return nil }
        return copy
    }
}
