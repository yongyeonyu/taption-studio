import Foundation

extension ContentViewModel {
    func beginPendingNLETimelineMediaOpen(
        requestID: UUID,
        source: NLELoadedMediaTimelineSource,
        sourceName: String
    ) {
        pendingNLETimelineMediaOpen = PendingNLETimelineMediaOpen(
            requestID: requestID,
            source: source,
            sourceName: sourceName
        )
    }

    func applyPendingNLETimelineMediaOpenIfNeeded(
        requestID: UUID,
        metadata: VideoFileMetadata,
        sourceName: String
    ) {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let pending = pendingNLETimelineMediaOpen,
              pending.requestID == requestID else {
            return
        }
        pendingNLETimelineMediaOpen = nil
        let displayName = pending.sourceName.isEmpty ? sourceName : pending.sourceName
        let draft = NLEMulticlipTimelinePlanner.MediaDraft(
            sourceURL: pending.source.sourceURL,
            displayName: displayName,
            duration: metadata.duration,
            fps: metadata.fps,
            sourceSize: metadata.resolution,
            kind: .video
        )
        let timelineFPS = nleTimelineClips.isEmpty
            ? FrameClockSync.normalizeFPS(metadata.fps)
            : nleTimelinePrimaryFPS
        let appendedClips = NLEMulticlipTimelinePlanner.appendedClips(
            after: nleTimelineClips,
            mediaDrafts: [draft],
            timelineFPS: timelineFPS
        )
        guard let appendedClip = appendedClips.first else { return }
        if nleTimelineClips.isEmpty {
            nleTimelinePrimaryFPS = timelineFPS
        }
        nleTimelineClips.append(appendedClip)
        selectedNLEClipID = appendedClip.id
        applyNLETimelinePresentation(
            focusFrame: appendedClip.timelineStartFrame,
            metadata: metadata,
            sourceName: displayName
        )
        logAutomation(
            "nle_multiclip_timeline_updated",
            fields: [
                "source": .string("media_open"),
                "mode": .string(nleTimelineClips.count == 1 ? "replace_initial" : "append"),
                "clip_count": .int(nleTimelineClips.count),
                "selected_clip_id": .string(appendedClip.id),
                "timeline_start_frame": .int(appendedClip.timelineStartFrame),
                "timeline_end_frame": .int(appendedClip.timelineEndFrame),
                "source_name": .string(displayName),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "multiclip_import_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
    }

    func replaceNLETimeline(
        with clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        primaryFPS: Double? = nil
    ) {
        if let primaryFPS {
            nleTimelinePrimaryFPS = FrameClockSync.normalizeFPS(primaryFPS)
        }
        nleTimelineClips = clips
        selectedNLEClipID = selectedClipID.flatMap { id in
            clips.contains { $0.id == id } ? id : nil
        } ?? clips.first?.id
        pendingNLETimelineMediaOpen = nil
        logAutomation(
            "nle_multiclip_timeline_updated",
            fields: [
                "source": .string("project_metadata"),
                "mode": .string("replace_project_timeline"),
                "clip_count": .int(clips.count),
                "selected_clip_id": .string(selectedNLEClipID ?? ""),
                "status": .string("ok")
            ]
        )
    }

    func applyNLETimelinePresentation(
        focusFrame: Int,
        metadata: VideoFileMetadata,
        sourceName: String
    ) {
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: sourceName,
            resolution: metadata.resolution,
            details: metadata.details,
            sourceTimecode: metadata.sourceTimecode
        )
    }

    func clearNLETimeline() {
        nleTimelineClips = []
        selectedNLEClipID = nil
        nleTimelinePrimaryFPS = FrameClockSync.defaultFPS
        pendingNLETimelineMediaOpen = nil
    }

    @discardableResult
    func focusNLEClip(_ clipID: String) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let target = NLEMulticlipTimelinePlanner.focusTarget(
            for: clipID,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            return false
        }
        selectedNLEClipID = target.clipID
        seek(toFrame: target.frame, exact: true, clearsSelection: false)
        logAutomation(
            "nle_clip_focus_changed",
            fields: [
                "clip_id": .string(target.clipID),
                "target_frame": .int(target.frame),
                "target_time": .double(target.time),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_focus_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func moveSelectedNLEClipFocus(_ direction: NLEMulticlipTimelinePlanner.ClipNavigationDirection) -> Bool {
        guard let selectedNLEClipID,
              let targetClipID = NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: selectedNLEClipID,
                direction: direction,
                in: nleTimelineClips
              ) else {
            return false
        }
        return focusNLEClip(targetClipID)
    }

    func selectedNLEClipAdjustmentAvailability(
        minimumFrameCount: Int = 1
    ) -> NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability? {
        guard let selectedNLEClipID else { return nil }
        return NLEMulticlipTimelinePlanner.adjustmentAvailability(
            for: selectedNLEClipID,
            in: nleTimelineClips,
            minimumFrameCount: minimumFrameCount
        )
    }

    func closeVideoOrDeleteFocusedNLEClip() {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard nleTimelineClips.count > 1 else {
            closeCurrentVideo()
            return
        }
        guard let targetClipID = NLEMulticlipTimelinePlanner.clipDeletionTargetID(
            selectedClipID: selectedNLEClipID,
            currentFrame: videoState.currentFrame,
            in: nleTimelineClips
        ),
              let result = NLEMulticlipTimelinePlanner.deletingClip(
                targetClipID: targetClipID,
                from: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            closeCurrentVideo()
            return
        }

        nleTimelineClips = result.clips
        selectedNLEClipID = result.focusedClipID
        refreshNLETimelinePresentation(
            focusFrame: result.focusFrame,
            sourceName: result.focusedClipID.flatMap { id in
                result.clips.first(where: { $0.id == id })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if result.timelineTotalFrames > 0 {
            seek(toFrame: result.focusFrame, exact: true, clearsSelection: false)
        }
        logAutomation(
            "nle_clip_deleted",
            fields: [
                "source": .string("video_player_close_button"),
                "deleted_clip_id": .string(result.deletedClipID),
                "selected_clip_id_after": .string(selectedNLEClipID ?? ""),
                "clip_count_after": .int(nleTimelineClips.count),
                "focus_frame": .int(result.focusFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func splitNLEClip(_ clipID: String, atFrame splitFrame: Int) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let result = NLEMulticlipTimelinePlanner.splittingClip(
            targetClipID: clipID,
            at: splitFrame,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_clip_split_ignored",
                fields: [
                    "clip_id": .string(clipID),
                    "split_frame": .int(splitFrame),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        nleTimelineClips = result.clips
        selectedNLEClipID = result.rightClipID
        refreshNLETimelinePresentation(
            focusFrame: result.splitFrame,
            sourceName: result.clips.first(where: { $0.id == result.rightClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: result.splitFrame, exact: true, clearsSelection: false)
        logAutomation(
            "nle_clip_split",
            fields: [
                "clip_id": .string(result.originalClipID),
                "right_clip_id": .string(result.rightClipID),
                "split_frame": .int(result.splitFrame),
                "clip_count_after": .int(nleTimelineClips.count),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func adjustSelectedNLEClip(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int = 1
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: selectedNLEClipID,
                edge: edge,
                direction: direction,
                frameDelta: frameDelta,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
              ) else {
            logAutomation(
                "nle_clip_adjustment_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "edge": .string("\(edge)"),
                    "direction": .string("\(direction)"),
                    "frame_delta": .int(frameDelta),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        nleTimelineClips = result.clips
        self.selectedNLEClipID = result.clipID
        let focusedFrame = min(
            max(videoState.currentFrame, result.timelineStartFrame),
            max(result.timelineStartFrame, result.timelineEndFrame - 1)
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        logAutomation(
            "nle_clip_adjusted",
            fields: [
                "clip_id": .string(result.clipID),
                "edge": .string("\(result.edge)"),
                "direction": .string("\(result.direction)"),
                "applied_frame_delta": .int(result.appliedFrameDelta),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func joinSelectedNLEClip(_ direction: NLEMulticlipTimelinePlanner.ClipJoinDirection) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: selectedNLEClipID,
                direction: direction,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_join_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "direction": .string("\(direction)"),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        nleTimelineClips = result.clips
        self.selectedNLEClipID = result.keptClipID
        let focusedFrame = min(
            max(videoState.currentFrame, result.timelineStartFrame),
            max(result.timelineStartFrame, result.timelineEndFrame - 1)
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.keptClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        logAutomation(
            "nle_clip_joined",
            fields: [
                "kept_clip_id": .string(result.keptClipID),
                "removed_clip_id": .string(result.removedClipID),
                "left_clip_id": .string(result.leftClipID),
                "right_clip_id": .string(result.rightClipID),
                "direction": .string("\(direction)"),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func refreshNLETimelinePresentation(
        focusFrame: Int,
        sourceName: String,
        resolution: CGSize,
        details: VideoFileExtendedMetadata,
        sourceTimecode: VideoSourceTimecode?
    ) {
        let totalFrames = nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        guard totalFrames > 0 else { return }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let clampedFocusFrame = FrameClockSync.clampedFrame(focusFrame, totalFrames: totalFrames)
        videoState = VideoPresentationState(
            currentTime: FrameClockSync.time(for: clampedFocusFrame, fps: fps),
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: clampedFocusFrame,
            totalFrames: totalFrames,
            fps: fps,
            resolution: resolution,
            sourceName: nleTimelineClips.count > 1 ? "\(nleTimelineClips.count) clips" : sourceName,
            details: details,
            sourceTimecode: sourceTimecode
        )
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: nleTimelineClips,
            cutBoundaries: [],
            totalFrames: totalFrames
        )
    }
}

private func nleMulticlipOperationElapsedMilliseconds(since startedAt: TimeInterval) -> Int {
    max(0, Int(((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000).rounded()))
}

private extension ContentViewModel.NLELoadedMediaTimelineSource {
    var sourceURL: URL? {
        switch self {
        case .file(let url):
            return url
        case .photoLibrary:
            return nil
        }
    }
}
