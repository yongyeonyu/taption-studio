import Foundation

extension ContentViewModel {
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
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: url)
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

            let mediaURL = mapped.mediaAsset?.url
            let photoLibraryVideoIdentifier = mapped.photoLibraryVideoIdentifier
                ?? mediaURL.flatMap(Self.photoLibraryIdentifier(from:))

            if let mediaURL,
               mediaURL.scheme?.lowercased() != "ph",
               FileManager.default.fileExists(atPath: mediaURL.path) {
                loadVideo(from: mediaURL)
            } else if let photoLibraryVideoIdentifier {
                replaceSelectedPhotoLibraryVideo(with: photoLibraryVideoIdentifier)
                applyProjectTimelineMetadata(mapped)
                Task { [weak self] in
                    await self?.handlePhotoLibraryVideoSelection(localIdentifier: photoLibraryVideoIdentifier)
                }
            } else {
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
            clearSubtitleAutosaveRecoveryOverride()
            recentProjects = recentProjectStore.recordProject(url: url)
            selectedSubtitleID = nil
            lastPlaybackActiveSubtitleID = nil
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()
            let displayTitle = mapped.title.isEmpty ? url.deletingPathExtension().lastPathComponent : mapped.title
            statusMessage = AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
            logAutomation(
                "project_loaded",
                fields: [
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
                ]
            )
            logAutomation(
                "recent_project_recorded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
            logAutomation(
                "project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    static func photoLibraryIdentifier(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "ph" else { return nil }
        let prefix = "ph://"
        let raw = url.absoluteString.hasPrefix(prefix)
            ? String(url.absoluteString.dropFirst(prefix.count))
            : "\(url.host ?? "")\(url.path)"
        let decoded = raw.removingPercentEncoding ?? raw
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func recordRecentMediaSessionIfPossible(reason: String) {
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
            autosaveContext: subtitleAutosaveContext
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
        if entry.sourceKind == .mediaSession {
            openRecentMediaSession(entry)
            return
        }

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
                "status": .string("requested")
            ]
        )
        loadAISSProject(from: access.url)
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
                loadVideo(from: videoURL)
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
            Task { [weak self] in
                await self?.handlePhotoLibraryVideoSelection(localIdentifier: photoLibraryVideoIdentifier)
            }
        }

        recentProjects = recentProjectStore.recordMediaSession(
            subtitleURL: access.url,
            videoURL: restoredVideoURL,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            displayName: entry.displayName,
            autosaveContext: entry.autosaveContext
        )
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
