import Foundation

extension ContentViewModel {
    @discardableResult
    func saveCurrentLocalProjectSnapshot(reason: String, updatesStatus: Bool) -> LocalAISSProjectSaveResult? {
        guard canSaveLocalProjectSnapshot else { return nil }
        let subtitlesForSave = correctedSubtitlesForCurrentFPS()
        do {
            let result = try localProjectStore.save(
                LocalAISSProjectSaveRequest(
                    projectName: localProjectNameCandidate,
                    subtitles: subtitlesForSave,
                    referenceTracks: projectReferenceTracks,
                    speakerColorMode: effectiveSRTSaveFormat,
                    styleSettings: subtitleStyleSettings.normalized,
                    videoState: videoState,
                    selectedVideoURL: selectedVideoURL,
                    selectedPhotoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
                    selectedPhotoLibraryVideoDisplayName: videoState.sourceName,
                    existingProjectURL: localProjectStore.isManagedProjectURL(loadedAISSProjectURL)
                        ? loadedAISSProjectURL
                        : nil,
                    lastEditedSegmentHint: localProjectLastEditedSegmentHint(in: subtitlesForSave),
                    waveformSpeechRegionCache: localProjectWaveformSpeechRegionCache()
                )
            )
            replaceSelectedSrtURL(with: result.finalSRTURL)
            loadedAISSProjectURL = result.projectURL
            projectEditableFinalTrackURL = result.finalSRTURL
            restoredLastEditedSubtitleID = nil
            syncSubtitleMetadataSidecarIfPossible(
                to: result.finalSRTURL,
                mode: "local_project"
            )
            recentProjects = recentProjectStore.recordProject(url: result.projectURL)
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
        clearSubtitleAutosaveRecoveryOverride()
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
        let candidates = [
            loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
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
        pendingProjectWaveformSpeechRegionCache = nil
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
        restoredLastEditedSubtitleID = nil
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
            pendingProjectWaveformSpeechRegionCache = mapped.waveformSpeechRegionCache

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
                restoreProjectWaveformSpeechRegionCacheIfPossible(
                    mapped.waveformSpeechRegionCache,
                    sourceName: mapped.title.isEmpty ? url.lastPathComponent : mapped.title
                )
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
            lastPlaybackActiveSubtitleSyncSignature = nil
            let restoredMarkerID = resolveLastEditedSubtitleMarker(
                from: mapped.lastEditedSegment,
                in: subtitles,
                fps: mapped.primaryFPS
            )
            restoredLastEditedSubtitleID = restoredMarkerID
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
                    "restored_last_edited_marker": .bool(restoredMarkerID != nil),
                    "has_vad_cache": .bool(mapped.waveformSpeechRegionCache != nil),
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

    func recordRecentMediaSessionIfPossible(
        reason: String,
        subtitleURL: URL,
        videoURL: URL?,
        photoLibraryVideoIdentifier: String?,
        displayName: String,
        autosaveContext: SubtitleAutosaveBackupContext?
    ) {
        guard videoURL != nil || photoLibraryVideoIdentifier != nil else {
            return
        }

        recentProjects = recentProjectStore.recordMediaSession(
            subtitleURL: subtitleURL,
            videoURL: videoURL,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            displayName: displayName,
            autosaveContext: autosaveContext
        )
        logAutomation(
            "recent_media_session_recorded",
            fields: [
                "reason": .string(reason),
                "subtitle_filename": .string(AutomationLogger.pathTail(subtitleURL)),
                "has_file_video": .bool(videoURL != nil),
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

    func deleteManagedProject(_ entry: RecentProjectEntry) {
        let access = recentProjectStore.resolvedAccess(for: entry)
        defer {
            access.stopAccessingIfNeeded()
        }

        let projectURL = access.url.standardizedFileURL
        guard entry.sourceKind == .aissProject,
              localProjectStore.isManagedProjectURL(projectURL) else {
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            statusMessage = AppUIStrings.recentProjectUnavailableMessage
            logAutomation(
                "managed_project_delete_rejected",
                fields: [
                    "filename": .string(entry.displayName),
                    "source_kind": .string(entry.sourceKind.rawValue),
                    "status": .string("unmanaged")
                ]
            )
            return
        }

        do {
            try localProjectStore.deleteProject(at: projectURL)
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            if loadedAISSProjectURL?.standardizedFileURL.path == projectURL.path {
                loadedAISSProjectURL = nil
                if let trackURL = projectEditableFinalTrackURL,
                   localProjectStore.isManagedProjectURL(trackURL) {
                    clearSelectedSrtURL()
                }
                projectEditableFinalTrackURL = nil
            }
            statusMessage = AppUIStrings.localProjectDeletedMessage(projectURL.lastPathComponent)
            logAutomation(
                "managed_project_deleted",
                fields: [
                    "filename": .string(projectURL.lastPathComponent),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.localProjectDeleteFailed(error.localizedDescription)
            logAutomation(
                "managed_project_delete_failed",
                fields: [
                    "filename": .string(projectURL.lastPathComponent),
                    "status": .string("error"),
                    "error": .string(error.localizedDescription)
                ]
            )
        }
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
        restoredLastEditedSubtitleID = nil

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

    func localProjectWaveformSpeechRegionCache() -> AISSProjectWaveformSpeechRegionCache? {
        let detectorLabel: String
        switch waveformSpeechRegionLoadState {
        case .loaded(_, _, let label), .empty(_, let label):
            detectorLabel = label
        case .idle, .loading, .cancelled:
            return nil
        }
        return AISSProjectWaveformSpeechRegionCache(
            schema: AISSProjectWaveformSpeechRegionCache.schema,
            ranges: waveformSpeechRanges,
            duration: videoState.durationFrameTime,
            fps: videoState.normalizedFPS,
            detectorLabel: detectorLabel,
            detectorSource: "webrtc_vad_bsd"
        )
    }

    @discardableResult
    func restoreProjectWaveformSpeechRegionCacheIfPossible(
        _ cache: AISSProjectWaveformSpeechRegionCache?,
        sourceName: String
    ) -> Bool {
        pendingProjectWaveformSpeechRegionCache = nil
        guard let cache, editorInterfaceSettings.waveformVADEnabled else {
            return false
        }
        let requestID = waveformSpeechRegionSession.requestID
        pendingWaveformSpeechRegionStart = nil
        waveformSpeechRegionSession.cancel(resetRequestID: false)
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRanges = snapAndMergeSpeechRanges(from: cache.ranges, fps: videoState.normalizedFPS)
        let detectorLabel = cache.detectorLabel.isEmpty ? "WebRTC VAD (BSD)" : cache.detectorLabel
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .empty(requestID: requestID, detectorLabel: detectorLabel)
            : .loaded(
                requestID: requestID,
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: detectorLabel
            )
        logAutomation(
            "waveform_speech_region_project_cache_restored",
            fields: [
                "filename": .string(sourceName),
                "range_count": .int(waveformSpeechRanges.count),
                "duration": .double(cache.duration),
                "fps": .double(cache.fps),
                "detector_label": .string(detectorLabel),
                "detector_source": .string(cache.detectorSource),
                "state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "status": .string("ok")
            ]
        )
        return true
    }
}

private extension ContentViewModel {
    func localProjectLastEditedSegmentHint(in saveSubtitles: [SubtitleSegment]) -> AISSProjectLastEditedSegment? {
        guard !saveSubtitles.isEmpty else { return nil }
        let targetID = selectedSubtitleID ?? activeSubtitleID
        let selectedSegment = targetID.flatMap { id in
            saveSubtitles.first { $0.id == id && !$0.isGap }
        }
        let playheadSegment = saveSubtitles.first { segment in
            guard !segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
            return range.lowerBound <= videoState.currentFrame && videoState.currentFrame <= range.upperBound
        }
        guard let segment = selectedSegment ?? playheadSegment else { return nil }
        let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        return AISSProjectLastEditedSegment(
            segmentID: segment.id.uuidString,
            cueIndex: segment.index,
            startFrame: frameRange.lowerBound,
            endFrame: frameRange.upperBound,
            startTime: segment.start,
            endTime: segment.end,
            playheadFrame: max(frameRange.lowerBound, min(videoState.currentFrame, frameRange.upperBound)),
            textHash: Self.lastEditedSegmentTextHash(segment.text)
        )
    }

    func resolveLastEditedSubtitleMarker(
        from hint: AISSProjectLastEditedSegment?,
        in subtitles: [SubtitleSegment],
        fps: Double
    ) -> UUID? {
        guard let hint else { return nil }
        let candidates = subtitles.filter { !$0.isGap }
        guard !candidates.isEmpty else { return nil }
        if let uuid = UUID(uuidString: hint.segmentID),
           candidates.contains(where: { $0.id == uuid }) {
            return uuid
        }
        let hasFallbackHint = hint.cueIndex != nil
            || hint.startFrame != nil
            || hint.endFrame != nil
            || hint.startTime != nil
            || hint.endTime != nil
            || !hint.textHash.isEmpty
        guard hasFallbackHint else { return nil }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let cueIndex = hint.cueIndex
        let startFrame = hint.startFrame ?? hint.startTime.map { FrameClockSync.frame(for: $0, fps: normalizedFPS) }
        let endFrame = hint.endFrame ?? hint.endTime.map { FrameClockSync.frame(for: $0, fps: normalizedFPS) }
        let textHash = hint.textHash

        func frameMatches(_ segment: SubtitleSegment, tolerance: Int = 1) -> Bool {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            let startMatches = startFrame.map { abs(range.lowerBound - $0) <= tolerance } ?? true
            let endMatches = endFrame.map { abs(range.upperBound - $0) <= tolerance } ?? true
            return startMatches && endMatches
        }

        func textMatches(_ segment: SubtitleSegment) -> Bool {
            textHash.isEmpty || Self.lastEditedSegmentTextHash(segment.text) == textHash
        }

        if let match = candidates.first(where: { segment in
            cueIndex.map { segment.index == $0 } ?? false
                && frameMatches(segment)
                && textMatches(segment)
        }) {
            return match.id
        }

        if let match = candidates.first(where: { frameMatches($0) && textMatches($0) }) {
            return match.id
        }

        if let cueIndex,
           let match = candidates.first(where: { $0.index == cueIndex && textMatches($0) }) {
            return match.id
        }

        if let match = candidates.first(where: textMatches) {
            return match.id
        }

        return nil
    }

    static func lastEditedSegmentTextHash(_ text: String) -> String {
        let data = Data(text.utf8)
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in data {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(format: "%016llx", hash)
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
