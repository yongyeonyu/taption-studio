import AVFoundation
import Foundation

extension ContentViewModel {
    func beginPendingNLETimelineMediaOpen(
        requestID: UUID,
        source: NLELoadedMediaTimelineSource,
        sourceName: String,
        runtimeAsset: AVAsset? = nil
    ) {
        pendingNLETimelineMediaOpen = PendingNLETimelineMediaOpen(
            requestID: requestID,
            source: source,
            sourceName: sourceName,
            runtimeAsset: runtimeAsset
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
        let appendedToExistingTimeline = !nleTimelineClips.isEmpty
        if nleTimelineClips.isEmpty {
            nleTimelinePrimaryFPS = timelineFPS
        }
        nleTimelineClips.append(appendedClip)
        selectedNLEClipID = appendedClip.id
        refreshNLETimelineUnsavedChanges()
        // Owner O1: re-derive the auto canvas resolution/fps from the highest
        // clip; announce it only when adding to an existing timeline.
        recomputeAutoCanvasResolution(source: "clip_append", postsStatus: appendedToExistingTimeline)
        registerNLERuntimeMedia(
            asset: pending.runtimeAsset,
            sourceURL: appendedClip.sourceURL,
            for: appendedClip.id
        )
        applyNLETimelinePresentation(
            focusFrame: appendedClip.timelineStartFrame,
            metadata: metadata,
            sourceName: displayName
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "media_open",
            focusFrame: appendedClip.timelineStartFrame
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
        applyForcedNLEMulticlipFixtureIfNeeded()
    }

    @discardableResult
    func replaceNLETimelineWithBatchMedia(
        _ mediaDrafts: [NLEBatchMediaOpenDraft],
        reason: String
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard mediaDrafts.count > 1 else { return false }
        let timelineFPS = FrameClockSync.normalizeFPS(mediaDrafts[0].metadata.fps)
        let plannerDrafts = mediaDrafts.map { media in
            NLEMulticlipTimelinePlanner.MediaDraft(
                sourceURL: media.source.sourceURL,
                displayName: media.displayName,
                duration: media.metadata.duration,
                fps: media.metadata.fps,
                sourceSize: media.metadata.resolution,
                kind: .video
            )
        }
        let clips = NLEMulticlipTimelinePlanner.appendedClips(
            after: [],
            mediaDrafts: plannerDrafts,
            timelineFPS: timelineFPS
        )
        guard clips.count == mediaDrafts.count,
              let firstClip = clips.first else {
            return false
        }

        playbackController.clear()
        player = nil
        setPlaybackActive(false)
        loadedMediaRuntimeOverrides = nil
        pendingNLETimelineMediaOpen = nil
        metadataLoadTask?.cancel()
        cancelBackgroundCutBoundaryDetection(reason: "nle_batch_media_import")
        clearNLERuntimeMediaRegistry()
        replaceSelectionForNLEBatchSource(mediaDrafts[0].source)
        nleTimelinePrimaryFPS = timelineFPS
        nleTimelineClips = clips
        selectedNLEClipID = firstClip.id
        // Capture the primary (first) clip's real file name as the stable media
        // title. This open sets `videoState.sourceName` to the "N clips" timeline
        // SOURCE label below; without capturing the file name here,
        // `primaryMediaDisplayName` stays empty and a later save records the clip
        // count ("N clips") as the project's Recent / Project-menu name instead of
        // the file name (owner P1). Mirrors the single-media open path, which sets
        // `primaryMediaDisplayName` in `openLoadedMedia`.
        primaryMediaDisplayName = mediaDrafts[0].displayName
        for (clip, draft) in zip(clips, mediaDrafts) {
            registerNLERuntimeMedia(
                asset: draft.runtimeAsset,
                sourceURL: clip.sourceURL,
                for: clip.id
            )
        }
        refreshNLETimelineUnsavedChanges()
        // Owner O1: fix the canvas to the highest clip on batch load (silent —
        // the "loaded N clips" message below is the primary notification).
        recomputeAutoCanvasResolution(source: "batch_replace", postsStatus: false)
        refreshNLETimelinePresentation(
            focusFrame: firstClip.timelineStartFrame,
            sourceName: "\(clips.count) clips",
            resolution: mediaDrafts[0].metadata.resolution,
            details: mediaDrafts[0].metadata.details,
            sourceTimecode: mediaDrafts[0].metadata.sourceTimecode
        )
        seek(toFrame: firstClip.timelineStartFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: reason,
            focusFrame: firstClip.timelineStartFrame
        )
        statusMessage = AppUIStrings.loadedVideoMessage(clips.count)
        logAutomation(
            "nle_multiclip_timeline_updated",
            fields: [
                "source": .string(reason),
                "mode": .string("replace_batch"),
                "clip_count": .int(clips.count),
                "selected_clip_id": .string(firstClip.id),
                "timeline_total_frames": .int(clips.map(\.timelineEndFrame).max() ?? 0),
                "source_names": .string(mediaDrafts.map(\.displayName).joined(separator: ",")),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "multiclip_import_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func replaceSelectionForNLEBatchSource(_ source: NLELoadedMediaTimelineSource) {
        switch source {
        case .file(let url):
            replaceSelectedVideoURL(with: url)
        case .photoLibrary(let identifier):
            replaceSelectedPhotoLibraryVideo(with: identifier)
        }
    }
}
