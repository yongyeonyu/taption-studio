import AVFoundation
import Foundation

extension ContentViewModel {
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

    func projectPhotoLibraryVideoIdentifier(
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

    func shouldRestorePhotoLibraryVideoDirectlyForProjectLoad(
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

    static func normalizedPhotoLibraryIdentifier(_ identifier: String?) -> String? {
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

}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
