import AVFoundation
import Foundation
import Photos

/// AVFoundation's mutable composition classes are not `Sendable`, but this
/// payload has a strict ownership handoff: the detached builder finishes all
/// mutation before the result is consumed on MainActor, and the composition is
/// never mutated again after that handoff.
nonisolated struct NLEMultisourceDetachedBuildProduct: @unchecked Sendable {
    let composition: AVMutableComposition
    let duration: CMTime
    let videoTrackCount: Int
    let videoSegmentCount: Int
    let elapsedMilliseconds: Int
}

/// Immutable snapshot captured before leaving MainActor. AVAsset references
/// are read-only inputs during this build and remain retained by the model.
nonisolated struct NLEMultisourceDetachedBuildInput: @unchecked Sendable {
    let clips: [AISSProjectMappedClip]
    let runtimeAssets: [String: AVAsset]
    let runtimeSourceURLs: [String: URL]
    let timelineFPS: Double
}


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

    func applyForcedNLEMulticlipFixtureIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        guard environment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] == "1",
              !didForceNLEMulticlipFixture,
              nleTimelineClips.count == 1,
              let clip = nleTimelineClips.first else {
            return
        }
        let durationFrames = clip.timelineEndFrame - clip.timelineStartFrame
        guard durationFrames >= 4 else { return }
        didForceNLEMulticlipFixture = true
        let subtitleAlignedSplitFrame = environment["AISS_FORCE_NLE_MULTICLIP_SPLIT_AT_SUBTITLE_END"] == "1"
            ? subtitles.lazy
                .filter { !$0.isGap }
                .map { FrameClockSync.segmentFrameRange(for: $0, fps: self.nleTimelinePrimaryFPS).upperBound }
                .first {
                    $0 >= clip.timelineStartFrame + 2
                        && $0 <= clip.timelineEndFrame - 2
                }
            : nil
        let splitFrame = subtitleAlignedSplitFrame
            ?? (clip.timelineStartFrame + max(2, durationFrames / 2))
        guard let result = NLEMulticlipTimelinePlanner.splittingClip(
            targetClipID: clip.id,
            at: splitFrame,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_multiclip_forced_fixture",
                fields: [
                    "source": .string("debug_env"),
                    "status": .string("split_unavailable"),
                    "clip_count": .int(nleTimelineClips.count),
                    "split_frame": .int(splitFrame)
                ]
            )
            return
        }

        let previousClips = nleTimelineClips
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        selectedNLEClipID = result.originalClipID
        refreshNLETimelineUnsavedChanges()
        let selectedClipMidpoint = (clip.timelineStartFrame + result.splitFrame) / 2
        let forcedFocusFrame = environment["AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT"] == "1"
            ? max(clip.timelineStartFrame + 1, min(result.splitFrame - 1, selectedClipMidpoint))
            : clip.timelineStartFrame
        refreshNLETimelinePresentation(
            focusFrame: forcedFocusFrame,
            sourceName: "\(nleTimelineClips.count) clips",
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if forcedFocusFrame != clip.timelineStartFrame {
            seek(toFrame: forcedFocusFrame, exact: true, clearsSelection: false)
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "forced_multiclip_fixture",
            focusFrame: forcedFocusFrame
        )
        logAutomation(
            "nle_multiclip_forced_fixture",
            fields: [
                "source": .string("debug_env"),
                "status": .string("ok"),
                "clip_count": .int(nleTimelineClips.count),
                "selected_clip_id": .string(selectedNLEClipID ?? ""),
                "left_clip_id": .string(result.originalClipID),
                "right_clip_id": .string(result.rightClipID),
                "split_frame": .int(result.splitFrame),
                "split_source": .string(subtitleAlignedSplitFrame == nil ? "midpoint" : "subtitle_end"),
                "focus_frame": .int(forcedFocusFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames)
            ]
        )
        applyForcedNLEClipTrimAdjustIfNeeded(environment: environment)
    }

    /// Deterministic staged-trim model replay for latency measurement.
    /// `AISS_FORCE_NLE_CLIP_TRIM_ADJUST="trailing:shorten:24"` drives the
    /// exact model adjust the direct-touch staged commit calls after the
    /// forced fixture engages. Physical input delivery remains covered by
    /// the dedicated trim interaction test.
    func applyForcedNLEClipTrimAdjustIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        guard let raw = environment["AISS_FORCE_NLE_CLIP_TRIM_ADJUST"],
              !raw.isEmpty,
              !didForceNLEClipTrimAdjust else {
            return
        }
        let parts = raw.split(separator: ":").map(String.init)
        guard parts.count == 3, let frameDelta = Int(parts[2]), frameDelta > 0 else {
            logAutomation(
                "nle_clip_forced_trim_adjust",
                fields: [
                    "status": .string("invalid_spec"),
                    "spec": .string(raw)
                ]
            )
            return
        }
        let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?
        switch parts[0] {
        case "leading": edge = .leading
        case "trailing": edge = .trailing
        default: edge = nil
        }
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection?
        switch parts[1] {
        case "shorten": direction = .shorten
        case "lengthen": direction = .lengthen
        default: direction = nil
        }
        guard let edge, let direction else {
            logAutomation(
                "nle_clip_forced_trim_adjust",
                fields: [
                    "status": .string("invalid_spec"),
                    "spec": .string(raw)
                ]
            )
            return
        }
        didForceNLEClipTrimAdjust = true
        let applied = adjustSelectedNLEClip(edge: edge, direction: direction, frameDelta: frameDelta)
        logAutomation(
            "nle_clip_forced_trim_adjust",
            fields: [
                "status": .string(applied ? "ok" : "adjust_rejected"),
                "spec": .string(raw)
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
        reconcileNLERuntimeAssets(previousClips: nleTimelineClips, updatedClips: clips)
        nleTimelineClips = clips
        selectedNLEClipID = selectedClipID.flatMap { id in
            clips.contains { $0.id == id } ? id : nil
        } ?? clips.first?.id
        pendingNLETimelineMediaOpen = nil
        let presentationClip = selectedNLEClipID.flatMap { selectedID in
            clips.first { $0.id == selectedID }
        } ?? clips.first
        // A live presentation owns the playhead: project loads apply the saved
        // last-playhead (applyProjectTimelineMetadata / the FCPXML preamble)
        // before installing the timeline, so installing it must not yank the
        // playhead to the presentation clip's start. Only an empty
        // presentation (no totals yet) adopts the clip's start frame.
        let focusFrame = videoState.totalFrames > 0
            ? FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: nleTimelineTotalFrames)
            : presentationClip?.timelineStartFrame
                ?? FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: nleTimelineTotalFrames)
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: presentationClip?.displayName ?? videoState.sourceName,
            resolution: presentationClip?.sourceSize ?? videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        // rev430 atomic B: a restored pure single-loaded-source full-length identity
        // timeline (a same-source clip-split project whose loaded file matches the clip
        // source) already plays / waveforms / exports byte-for-byte through the ORIGINAL
        // file, so prepare that direct player once instead of building the N-segment
        // AVComposition. Fail closed to the existing composition rebuild for any
        // trim/reorder/gap/overlap/multi-source/different-instance timeline or a
        // loaded-source mismatch (missing/moved file or a Photos-library project).
        if !prepareDirectSingleLoadedSourcePlayerForProjectOpen(clips: clips) {
            logAutomation(
                "nle_project_open_media_route",
                fields: fieldsWithProjectOpenTrace([
                    "route": .string("composition_rebuild"),
                    "clip_count": .int(clips.count),
                    "composition_rebuild_requested": .bool(true),
                    "single_loaded_source_identity": .bool(
                        Self.nleTimelineOutputMatchesSingleLoadedSource(clips: clips)
                    ),
                    "status": .string("composition_route")
                ], context: currentProjectOpenTraceContext())
            )
            scheduleNLEMultisourcePlayerRebuild(reason: "project_metadata")
        }
        scheduleNLEPhotoLibraryRuntimeReattachmentIfNeeded(reason: "project_metadata")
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
        clearNLERuntimeMediaRegistry()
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
    }

    func clearSelectedNLEClip() {
        guard selectedNLEClipID != nil else { return }
        selectedNLEClipID = nil
        logAutomation(
            "nle_clip_selection_cleared",
            fields: ["source": .string("keyboard_escape")]
        )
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
        refreshNLETimelineUnsavedChanges()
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
            timelineFPS: nleTimelinePrimaryFPS,
            minimumFrameCount: minimumFrameCount
        )
    }

    func selectedNLEClipMoveAvailability() -> NLEMulticlipTimelinePlanner.ClipMoveAvailability? {
        guard let selectedNLEClipID else { return nil }
        return NLEMulticlipTimelinePlanner.moveAvailability(
            for: selectedNLEClipID,
            in: nleTimelineClips
        )
    }

    func selectedNLEClipMergeProposal(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        requestedFrameDelta: Int? = nil
    ) -> NLEMulticlipTimelinePlanner.ClipMergeProposal? {
        guard let selectedNLEClipID else { return nil }
        return NLEMulticlipTimelinePlanner.clipMergeProposal(
            clipID: selectedNLEClipID,
            edge: edge,
            requestedFrameDelta: requestedFrameDelta,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        )
    }


}
