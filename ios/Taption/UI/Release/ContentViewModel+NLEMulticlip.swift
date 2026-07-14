import AVFoundation
import Foundation
import Photos

private struct NLEClipDeletionTargetResolution {
    let clip: AISSProjectMappedClip?
    let playheadSyncedClipID: String?
    let resolution: String
}

private struct NLETimelineDeletionTiming {
    let start: TimeInterval
    let end: TimeInterval
    let duration: TimeInterval
}

private struct NLETimelineGapCleanupResult {
    let removedRealSubtitleCount: Int
    let shiftedSubtitleCount: Int
    let removedSpeechRangeCount: Int
    let shiftedSpeechRangeCount: Int
}

/// AVFoundation's mutable composition classes are not `Sendable`, but this
/// payload has a strict ownership handoff: the detached builder finishes all
/// mutation before the result is consumed on MainActor, and the composition is
/// never mutated again after that handoff.
nonisolated private struct NLEMultisourceDetachedBuildProduct: @unchecked Sendable {
    let composition: AVMutableComposition
    let duration: CMTime
    let videoTrackCount: Int
    let videoSegmentCount: Int
    let elapsedMilliseconds: Int
}

/// Immutable snapshot captured before leaving MainActor. AVAsset references
/// are read-only inputs during this build and remain retained by the model.
nonisolated private struct NLEMultisourceDetachedBuildInput: @unchecked Sendable {
    let clips: [AISSProjectMappedClip]
    let runtimeAssets: [String: AVAsset]
    let runtimeSourceURLs: [String: URL]
    let timelineFPS: Double
}

nonisolated struct ProgressiveClipAnalysisBoundaryApplicationResult: Equatable, Sendable {
    let boundaryFrame: Int
    let splitCount: Int
    let reconciledExistingClipBoundary: Bool
    let fallbackSnappedSubtitleEdgeCount: Int
    let subtitleSourceRevisionBefore: Int
    let subtitleSourceRevisionAfter: Int

    var didPublishSubtitleAlignment: Bool {
        subtitleSourceRevisionAfter != subtitleSourceRevisionBefore
    }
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
        if nleTimelineClips.isEmpty {
            nleTimelinePrimaryFPS = timelineFPS
        }
        nleTimelineClips.append(appendedClip)
        selectedNLEClipID = appendedClip.id
        refreshNLETimelineUnsavedChanges()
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
        let splitFrame = clip.timelineStartFrame + max(2, durationFrames / 2)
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
                "focus_frame": .int(forcedFocusFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames)
            ]
        )
        applyForcedNLEClipTrimAdjustIfNeeded(environment: environment)
    }

    /// Deterministic staged-trim replay for XCUI (DEX-122): synthesized
    /// coordinate drags never reach the SwiftUI trim drag gesture, so
    /// `AISS_FORCE_NLE_CLIP_TRIM_ADJUST="trailing:shorten:24"` drives the
    /// exact model adjust the staged-trim commit calls, right after the
    /// forced fixture engages. The arm/preview UI path stays covered by the
    /// staged-arm XCUITest and the staged-interaction policy unit tests.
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
        scheduleNLEMultisourcePlayerRebuild(reason: "project_metadata")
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

    func currentNLEClipDeletionConfirmation() -> VideoPlayerClipDeletionConfirmation? {
        guard nleTimelineClips.count > 1 else { return nil }
        let target = focusedNLEClipDeletionTargetResolution()
        guard let targetClip = target.clip else { return nil }
        let timing = nleTimelineDeletionTiming(for: targetClip)
        let cleanup = nleTimelineGapCleanupPreview(
            deletingStartTime: timing.start,
            deletingEndTime: timing.end,
            removedDuration: timing.duration
        )
        return VideoPlayerClipDeletionConfirmation(
            clipID: targetClip.id,
            clipName: targetClip.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? AppUIStrings.videoPlayerPlaceholderText
                : targetClip.displayName,
            removedDurationSeconds: timing.duration,
            subtitleCleanupCount: cleanup.removedRealSubtitleCount,
            speechRangeCleanupCount: cleanup.removedSpeechRangeCount
        )
    }

    func closeVideoOrDeleteFocusedNLEClip() {
        if nleTimelineClips.count <= 1 {
            closeCurrentVideo()
            return
        }
        _ = deleteFocusedNLEClip(source: "video_player_close_button")
    }

    @discardableResult
    func deleteFocusedNLEClipFromVideoPlayer() -> Bool {
        deleteFocusedNLEClip(source: "video_player_clip_delete_button")
    }

    @discardableResult
    private func deleteFocusedNLEClip(source: String) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard nleTimelineClips.count > 1 else {
            logAutomation(
                "nle_clip_delete_ignored",
                fields: [
                    "source": .string(source),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "playhead_synced_clip_id": .string(""),
                    "target_resolution": .string("none"),
                    "current_frame": .int(videoState.currentFrame),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("single_clip_or_no_multiclip_target")
                ]
            )
            return false
        }
        let target = focusedNLEClipDeletionTargetResolution()
        guard let targetClipID = target.clip?.id,
              let result = NLEMulticlipTimelinePlanner.deletingClip(
                targetClipID: targetClipID,
                from: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_delete_ignored",
                fields: [
                    "source": .string(source),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "playhead_synced_clip_id": .string(target.playheadSyncedClipID ?? ""),
                    "target_resolution": .string(target.resolution),
                    "current_frame": .int(videoState.currentFrame),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("no_selected_or_playhead_synced_clip")
                ]
            )
            return false
        }

        guard let deletedClip = nleTimelineClips.first(where: { $0.id == result.deletedClipID }) else {
            return false
        }
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let speechRangeCountBefore = waveformSpeechRanges.count
        let subtitleCountBefore = subtitles.count
        let timing = nleTimelineDeletionTiming(for: deletedClip)
        let cleanup = applyNLETimelineGapCleanup(
            deletingStartTime: timing.start,
            deletingEndTime: timing.end,
            removedDuration: timing.duration
        )
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        selectedNLEClipID = result.focusedClipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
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
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_delete",
            focusFrame: result.focusFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_deleted",
            fields: [
                "source": .string(source),
                "deleted_clip_id": .string(result.deletedClipID),
                "selected_clip_id_after": .string(selectedNLEClipID ?? ""),
                "playhead_synced_clip_id": .string(target.playheadSyncedClipID ?? ""),
                "target_resolution": .string(target.resolution),
                "clip_count_after": .int(nleTimelineClips.count),
                "focus_frame": .int(result.focusFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "deleted_clip_start_frame": .int(deletedClip.timelineStartFrame),
                "deleted_clip_end_frame": .int(deletedClip.timelineEndFrame),
                "removed_duration_ms": .int(max(0, Int((timing.duration * 1000).rounded()))),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "deleted_subtitle_count": .int(cleanup.removedRealSubtitleCount),
                "shifted_subtitle_count": .int(cleanup.shiftedSubtitleCount),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(cleanup.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(cleanup.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func splitNLEClip(
        _ clipID: String,
        atFrame splitFrame: Int,
        defersExpensiveMediaRefresh: Bool = false
    ) -> Bool {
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
                    "ignore_reason": .string(
                        nleClipSplitIgnoredReason(clipID: clipID, splitFrame: splitFrame)
                    ),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        selectedNLEClipID = result.rightClipID
        let speechRangeCountAfter = splitWaveformSpeechRanges(atTimelineFrame: result.splitFrame)
        let subtitleAlignment = snapSubtitleEdgesToNLEClipBoundary(
            atTimelineFrame: result.splitFrame
        )
        if !defersExpensiveMediaRefresh {
            registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
        }
        refreshNLETimelinePresentation(
            focusFrame: result.splitFrame,
            sourceName: result.clips.first(where: { $0.id == result.rightClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if !defersExpensiveMediaRefresh {
            seek(toFrame: result.splitFrame, exact: true, clearsSelection: false)
            scheduleNLEMultisourcePlayerRebuild(
                reason: "clip_split",
                focusFrame: result.splitFrame,
                preservesExistingSpeechRanges: true
            )
        }
        logAutomation(
            "nle_clip_split",
            fields: [
                "clip_id": .string(result.originalClipID),
                "right_clip_id": .string(result.rightClipID),
                "split_frame": .int(result.splitFrame),
                "clip_count_after": .int(nleTimelineClips.count),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(speechRangeCountAfter),
                "snapped_subtitle_edge_count": .int(subtitleAlignment.snappedEdgeCount),
                "merged_subtitle_count": .int(subtitleAlignment.mergedSubtitleCount),
                "closed_short_gap_count": .int(subtitleAlignment.closedGapCount),
                "deferred_expensive_media_refresh": .bool(defersExpensiveMediaRefresh),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    /// vad-auto-split-clips: after a manual-VAD scan confirms cut boundaries, split
    /// the timeline clips at each confirmed boundary automatically (owner decision
    /// "자동 분할까지"). Each boundary reuses the fully-reconciled single-split path
    /// (`splitNLEClip`) so subtitle edge snapping, speech-range splitting, undo
    /// registration, and player rebuild all match a manual split. Frames are applied
    /// in ascending order and the containing clip is re-resolved each step because a
    /// split changes the clip set. Frames already on a clip boundary are skipped
    /// (`splittingClip` returns nil), so re-running a scan does not duplicate splits.
    @discardableResult
    func autoSplitNLETimelineAtConfirmedCutBoundaries(
        _ timelineFrames: [Int],
        defersExpensiveMediaRefresh: Bool = false
    ) -> Int {
        let uniqueSortedFrames = Array(Set(timelineFrames)).sorted()
        guard !uniqueSortedFrames.isEmpty else { return 0 }
        let subtitleRangesBefore = SubtitleBoundaryAdjustment.frameRangesByID(
            from: subtitles,
            fps: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        )
        var splitCount = 0
        for frame in uniqueSortedFrames {
            guard let containingClip = nleTimelineClips.first(where: { clip in
                (clip.kind == .video || clip.timelineTrackType == "video")
                    && clip.timelineStartFrame < frame
                    && frame < clip.timelineEndFrame
            }) else {
                continue
            }
            if splitNLEClip(
                containingClip.id,
                atFrame: frame,
                defersExpensiveMediaRefresh: defersExpensiveMediaRefresh
            ) {
                splitCount += 1
            }
        }
        let subtitleRangesAfter = SubtitleBoundaryAdjustment.frameRangesByID(
            from: subtitles,
            fps: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        )
        var snappedSubtitleIDs: [UUID] = []
        var snappedSubtitleEdgeCount = 0
        for (segmentID, beforeRange) in subtitleRangesBefore {
            guard let afterRange = subtitleRangesAfter[segmentID] else { continue }
            let changedStart = beforeRange.startFrame != afterRange.startFrame
            let changedEnd = beforeRange.endFrame != afterRange.endFrame
            guard changedStart || changedEnd else { continue }
            snappedSubtitleIDs.append(segmentID)
            snappedSubtitleEdgeCount += (changedStart ? 1 : 0) + (changedEnd ? 1 : 0)
        }
        logAutomation(
            "nle_clip_vad_auto_split_completed",
            fields: [
                "requested_boundary_count": .int(uniqueSortedFrames.count),
                "split_count": .int(splitCount),
                "clip_count_after": .int(nleTimelineClips.count),
                "subtitle_auto_snap_enabled": .bool(subtitleAutoSnapToCutEnabled),
                "snapped_subtitle_count": .int(snappedSubtitleIDs.count),
                "snapped_subtitle_edge_count": .int(snappedSubtitleEdgeCount),
                "snapped_subtitle_ids": .string(AutomationLogger.idList(snappedSubtitleIDs)),
                "subtitle_snap_priority": .string("cut_exact"),
                "deferred_expensive_media_refresh": .bool(defersExpensiveMediaRefresh),
                "status": .string(splitCount > 0 ? "ok" : "no_split")
            ]
        )
        return splitCount
    }

    /// Applies one precision-detector boundary on the main actor and publishes
    /// any subtitle timing change immediately. When the clip was already split
    /// (for example Auto Caption preserves an earlier manual edit), the normal
    /// split path is a no-op; explicitly re-run the cut-edge alignment so the
    /// current subtitle snapshot still reaches the same exact boundary.
    @discardableResult
    func applyProgressiveClipAnalysisBoundary(
        _ boundaryFrame: Int
    ) -> ProgressiveClipAnalysisBoundaryApplicationResult {
        let revisionBefore = subtitleSourceRevision
        let splitCount = autoSplitNLETimelineAtConfirmedCutBoundaries(
            [boundaryFrame],
            defersExpensiveMediaRefresh: true
        )
        let reconcilesExistingBoundary = splitCount == 0
            && isExistingNLEVideoClipBoundary(at: boundaryFrame)
        let fallbackAlignment = reconcilesExistingBoundary
            ? snapSubtitleEdgesToNLEClipBoundary(atTimelineFrame: boundaryFrame)
            : .empty
        let result = ProgressiveClipAnalysisBoundaryApplicationResult(
            boundaryFrame: boundaryFrame,
            splitCount: splitCount,
            reconciledExistingClipBoundary: reconcilesExistingBoundary,
            fallbackSnappedSubtitleEdgeCount: fallbackAlignment.snappedEdgeCount,
            subtitleSourceRevisionBefore: revisionBefore,
            subtitleSourceRevisionAfter: subtitleSourceRevision
        )
        logAutomation(
            "clip_analysis_subtitle_alignment_published_progressively",
            fields: [
                "boundary_frame": .int(boundaryFrame),
                "split_applied": .bool(splitCount > 0),
                "reconciled_existing_clip_boundary": .bool(reconcilesExistingBoundary),
                "fallback_snapped_subtitle_edge_count": .int(fallbackAlignment.snappedEdgeCount),
                "fallback_merged_subtitle_count": .int(fallbackAlignment.mergedSubtitleCount),
                "subtitle_source_revision_before": .int(revisionBefore),
                "subtitle_source_revision_after": .int(subtitleSourceRevision),
                "subtitle_alignment_published": .bool(result.didPublishSubtitleAlignment),
                "subtitle_count_after": .int(subtitles.count),
                "display_status": .string(
                    result.didPublishSubtitleAlignment ? "published" : "unchanged"
                ),
                "status": .string("displayed")
            ]
        )
        return result
    }

    private func isExistingNLEVideoClipBoundary(at frame: Int) -> Bool {
        let totalFrames = nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        guard frame > 0, frame < totalFrames else { return false }
        return nleTimelineClips.contains { clip in
            (clip.kind == .video || clip.timelineTrackType == "video")
                && (clip.timelineStartFrame == frame || clip.timelineEndFrame == frame)
        }
    }

    func beginProgressiveClipAnalysisEditBatch() {
        guard progressiveClipAnalysisEditSnapshot == nil else { return }
        progressiveClipAnalysisEditSnapshot = currentNLETimelineEditSnapshot()
        progressiveClipAnalysisSubtitlesBefore = subtitles
        logAutomation(
            "clip_analysis_edit_batch_started",
            fields: [
                "clip_count_before": .int(nleTimelineClips.count),
                "subtitle_count_before": .int(subtitles.count),
                "status": .string("ok")
            ]
        )
    }

    func completeProgressiveClipAnalysisEditBatch(focusFrame: Int?) {
        guard let snapshot = progressiveClipAnalysisEditSnapshot else { return }
        let subtitlesBefore = progressiveClipAnalysisSubtitlesBefore ?? subtitles
        progressiveClipAnalysisEditSnapshot = nil
        progressiveClipAnalysisSubtitlesBefore = nil
        let didChange = snapshot != currentNLETimelineEditSnapshot() || subtitlesBefore != subtitles
        if didChange {
            registerNLETimelineEdit(before: snapshot, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
            scheduleNLEMultisourcePlayerRebuild(
                reason: "clip_analysis_batch_completed",
                focusFrame: focusFrame,
                preservesExistingSpeechRanges: true
            )
        }
        logAutomation(
            "clip_analysis_edit_batch_completed",
            fields: [
                "clip_count_after": .int(nleTimelineClips.count),
                "subtitle_count_after": .int(subtitles.count),
                "single_composition_rebuild_requested": .bool(didChange),
                "status": .string(didChange ? "ok" : "unchanged")
            ]
        )
    }

    func cancelProgressiveClipAnalysisEditBatch(reason: String) {
        let hadBatch = progressiveClipAnalysisEditSnapshot != nil
        progressiveClipAnalysisEditSnapshot = nil
        progressiveClipAnalysisSubtitlesBefore = nil
        guard hadBatch else { return }
        logAutomation(
            "clip_analysis_edit_batch_cancelled",
            fields: [
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
    }

    /// vad-fresh-reset (owner "새로 시작하면 다시 첨부터"): collapse every video clip
    /// back into a single clip and clear the cut-boundary candidates so a fresh VAD
    /// scan re-splits from scratch. Declines (returns false) when the clips cannot be
    /// cleanly merged, so a reordered/edited timeline is never corrupted.
    @discardableResult
    func resetNLETimelineToSingleClipForFreshVAD() -> Bool {
        let videoClipCount = nleTimelineClips.filter {
            $0.kind == .video || $0.timelineTrackType == "video"
        }.count
        guard videoClipCount > 1,
              let merged = NLEMulticlipTimelinePlanner.mergingAllVideoClipsToSingle(
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            return false
        }
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: merged)
        nleTimelineClips = merged
        selectedNLEClipID = merged.first {
            $0.kind == .video || $0.timelineTrackType == "video"
        }?.id
        let totalFrames = merged.map(\.timelineEndFrame).max() ?? 0
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: merged,
            cutBoundaries: [],
            totalFrames: totalFrames
        )
        refreshCutBoundaryUnsavedChanges()
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: videoState.currentFrame,
            sourceName: merged.first?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "vad_fresh_reset",
            focusFrame: videoState.currentFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_timeline_reset_to_single_clip",
            fields: [
                "previous_clip_count": .int(previousClips.count),
                "clip_count_after": .int(merged.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    private struct CutBoundarySubtitleAlignmentResult {
        let snappedEdgeCount: Int
        let mergedSubtitleCount: Int
        let closedGapCount: Int

        static let empty = CutBoundarySubtitleAlignmentResult(
            snappedEdgeCount: 0,
            mergedSubtitleCount: 0,
            closedGapCount: 0
        )
    }

    @discardableResult
    private func snapSubtitleEdgesToNLEClipBoundary(
        atTimelineFrame boundaryFrame: Int
    ) -> CutBoundarySubtitleAlignmentResult {
        guard subtitleAutoSnapToCutEnabled, !subtitles.isEmpty else { return .empty }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(
            videoState.totalFrames,
            max(nleTimelineClips.map(\.timelineEndFrame).max() ?? 0, boundaryFrame)
        )
        guard totalFrames > 1 else { return .empty }
        let boundary = FrameClockSync.clampedFrame(boundaryFrame, totalFrames: totalFrames)
        // Cut-boundary alignment is deliberately more generous than the interactive
        // magnet threshold (owner: "컷경계에 자막이 근처에 있으면 경계 기준으로 이전,
        // 이후 자막 스냅해서 정렬"): a subtitle edge within ~0.5s of a new cut snaps
        // onto it so the previous subtitle ends AT the cut and the next starts AT it.
        let magnetThreshold = SubtitleBoundarySnapping.snapThresholdFrames(
            fps: fps,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        let snapThreshold = max(
            magnetThreshold,
            max(1, FrameClockSync.frame(for: 0.5, fps: fps, mode: .ceil))
        )
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
        var snappedEdgeCount = 0
        var changedSegmentIDs: Set<UUID> = []
        var originalRangesByID: [UUID: ClosedRange<Int>] = [:]
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(subtitles.count)

        for segment in subtitles {
            guard !segment.isGap else {
                updated.append(segment)
                continue
            }

            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            originalRangesByID[segment.id] = range
            var startFrame = range.lowerBound
            var endFrame = range.upperBound

            if startFrame != boundary,
               abs(startFrame - boundary) <= snapThreshold,
               boundary <= endFrame - minimumFrames {
                startFrame = boundary
                snappedEdgeCount += 1
            }
            if endFrame != boundary,
               abs(endFrame - boundary) <= snapThreshold,
               boundary >= startFrame + minimumFrames {
                endFrame = boundary
                snappedEdgeCount += 1
            }

            if startFrame != range.lowerBound || endFrame != range.upperBound {
                changedSegmentIDs.insert(segment.id)
                updated.append(
                    segment.updatingTiming(
                        start: FrameClockSync.time(for: startFrame, fps: fps),
                        end: FrameClockSync.time(for: endFrame, fps: fps)
                    )
                )
            } else {
                updated.append(segment)
            }
        }

        let reconciliation = snappedEdgeCount > 0
            ? reconcileSubtitleOverlapsCreatedByCutSnap(
                in: updated,
                changedSegmentIDs: changedSegmentIDs,
                originalRangesByID: originalRangesByID,
                fps: fps,
                minimumFrames: minimumFrames
            )
            : (subtitles: updated, mergedSubtitleCount: 0)
        let gapAlignment = subtitleCutGapAlignment(
            for: reconciliation.subtitles,
            additionalExactCutFrames: [boundary],
            alignsNearbyCutEdges: false
        )
        let totalSnappedEdgeCount = snappedEdgeCount + gapAlignment.changedEdgeCount
        guard totalSnappedEdgeCount > 0 || reconciliation.mergedSubtitleCount > 0 else {
            return .empty
        }
        let subtitleCountBeforeEdgeSnap = subtitles.count
        subtitles = SubtitleTimelineRows.renumber(gapAlignment.subtitles)
        logNLESubtitleMutation(
            reason: reconciliation.mergedSubtitleCount > 0
                ? "subtitle_merge_before_cut_edge_snap"
                : "subtitle_edge_snap",
            before: subtitleCountBeforeEdgeSnap
        )
        logAutomation(
            "subtitle_cut_boundary_alignment_completed",
            fields: [
                "boundary_frame": .int(boundary),
                "snapped_subtitle_edge_count": .int(totalSnappedEdgeCount),
                "merged_subtitle_count": .int(reconciliation.mergedSubtitleCount),
                "closed_short_gap_count": .int(gapAlignment.closedGapCount),
                "cut_exact_gap_count": .int(gapAlignment.cutAlignedGapCount),
                "vad_gap_count": .int(gapAlignment.vadAlignedGapCount),
                "midpoint_gap_count": .int(gapAlignment.midpointAlignedGapCount),
                "subtitle_source_revision": .int(subtitleSourceRevision),
                "status": .string("ok")
            ]
        )
        logSubtitleCutGapAlignment(
            gapAlignment,
            context: "progressive_cut_boundary_\(boundary)",
            mode: "progressive_clip_analysis"
        )
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        return CutBoundarySubtitleAlignmentResult(
            snappedEdgeCount: totalSnappedEdgeCount,
            mergedSubtitleCount: reconciliation.mergedSubtitleCount,
            closedGapCount: gapAlignment.closedGapCount
        )
    }

    private func reconcileSubtitleOverlapsCreatedByCutSnap(
        in subtitles: [SubtitleSegment],
        changedSegmentIDs: Set<UUID>,
        originalRangesByID: [UUID: ClosedRange<Int>],
        fps: Double,
        minimumFrames: Int
    ) -> (subtitles: [SubtitleSegment], mergedSubtitleCount: Int) {
        let orderedReal = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        var reconciled: [SubtitleSegment] = []
        reconciled.reserveCapacity(orderedReal.count)
        var removedIDs: Set<UUID> = []
        var mergedSubtitleCount = 0

        for candidate in orderedReal {
            guard let previous = reconciled.last else {
                reconciled.append(candidate)
                continue
            }
            let previousRange = FrameClockSync.segmentFrameRange(for: previous, fps: fps)
            let candidateRange = FrameClockSync.segmentFrameRange(for: candidate, fps: fps)
            let wasChanged = changedSegmentIDs.contains(previous.id)
                || changedSegmentIDs.contains(candidate.id)
            guard wasChanged, previousRange.upperBound > candidateRange.lowerBound else {
                reconciled.append(candidate)
                continue
            }

            if shouldMergeCutSnappedSubtitles(previous, candidate, fps: fps) {
                reconciled.removeLast()
                reconciled.append(
                    SubtitleSegment(
                        id: previous.id,
                        index: previous.index,
                        start: min(previous.start, candidate.start),
                        end: max(previous.end, candidate.end),
                        text: [previous.text, candidate.text]
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " "),
                        speaker: previous.speaker ?? candidate.speaker,
                        speakerLineAssignments: previous.speakerLineAssignments
                            ?? candidate.speakerLineAssignments,
                        isGap: false,
                        source: previous.source ?? candidate.source
                    )
                )
                removedIDs.insert(candidate.id)
                mergedSubtitleCount += 1
                continue
            }

            // A long pair should not be merged into an unreadable caption. Revert
            // only the edge that introduced the overlap and preserve both rows.
            var resolvedCandidate = candidate
            if changedSegmentIDs.contains(candidate.id),
               let original = originalRangesByID[candidate.id],
               original.lowerBound >= previousRange.upperBound,
               original.upperBound >= original.lowerBound + minimumFrames {
                resolvedCandidate = candidate.updatingTiming(
                    start: FrameClockSync.time(for: original.lowerBound, fps: fps),
                    end: candidate.end
                )
            } else if changedSegmentIDs.contains(previous.id),
                      let original = originalRangesByID[previous.id],
                      original.upperBound <= candidateRange.lowerBound,
                      original.upperBound >= original.lowerBound + minimumFrames {
                reconciled[reconciled.count - 1] = previous.updatingTiming(
                    start: previous.start,
                    end: FrameClockSync.time(for: original.upperBound, fps: fps)
                )
            }
            reconciled.append(resolvedCandidate)
        }

        let replacementByID = Dictionary(uniqueKeysWithValues: reconciled.map { ($0.id, $0) })
        var result: [SubtitleSegment] = []
        result.reserveCapacity(max(0, subtitles.count - removedIDs.count))
        for segment in subtitles {
            if removedIDs.contains(segment.id) { continue }
            if let replacement = replacementByID[segment.id] {
                result.append(replacement)
            } else {
                result.append(segment)
            }
        }
        return (result, mergedSubtitleCount)
    }

    private func shouldMergeCutSnappedSubtitles(
        _ lhs: SubtitleSegment,
        _ rhs: SubtitleSegment,
        fps: Double
    ) -> Bool {
        if let leftSpeaker = lhs.speaker,
           let rightSpeaker = rhs.speaker,
           leftSpeaker != rightSpeaker {
            return false
        }
        let leftCharacters = lhs.text.filter { !$0.isWhitespace }.count
        let rightCharacters = rhs.text.filter { !$0.isWhitespace }.count
        let leftFrames = FrameClockSync.segmentFrameRange(for: lhs, fps: fps).count
        let rightFrames = FrameClockSync.segmentFrameRange(for: rhs, fps: fps).count
        let microDurationFrames = max(1, FrameClockSync.frame(for: 0.3, fps: fps, mode: .ceil))
        return leftCharacters <= 4
            || rightCharacters <= 4
            || leftFrames <= microDurationFrames
            || rightFrames <= microDurationFrames
            || leftCharacters + rightCharacters <= 24
    }

    private func nleClipSplitIgnoredReason(clipID: String, splitFrame: Int) -> String {
        guard let clip = nleTimelineClips.first(where: { $0.id == clipID }) else {
            return "unknown_clip"
        }
        guard clip.sourceEndFrame - clip.sourceStartFrame >= 2 else {
            return "source_too_short"
        }
        if splitFrame <= clip.timelineStartFrame || splitFrame >= clip.timelineEndFrame {
            return "outside_clip_bounds"
        }
        return "unavailable"
    }

    func currentNLETimelineEditSnapshot() -> NLETimelineEditSnapshot {
        NLETimelineEditSnapshot(
            nleTimelineClips: nleTimelineClips,
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            waveformSpeechRanges: waveformSpeechRanges
        )
    }

    func restoreNLETimelineEditSnapshot(_ snapshot: NLETimelineEditSnapshot, reason: String) {
        // Undo/redo restores document and clip topology, not transport intent.
        // Preserve the frame the owner is currently inspecting instead of
        // jumping forward/back to the restored selected clip's start.
        let preservedPlayheadFrame = videoState.currentFrame
        let previousClips = nleTimelineClips
        nleTimelinePrimaryFPS = FrameClockSync.normalizeFPS(snapshot.nleTimelinePrimaryFPS)
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: snapshot.nleTimelineClips)
        nleTimelineClips = snapshot.nleTimelineClips
        selectedNLEClipID = snapshot.selectedNLEClipID
        waveformSpeechRanges = snapshot.waveformSpeechRanges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = snapshot.waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: snapshot.waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        let restoredTotalFrames = max(0, snapshot.nleTimelineClips.map(\.timelineEndFrame).max() ?? 0)
        let focusFrame = min(max(0, preservedPlayheadFrame), restoredTotalFrames)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: snapshot.selectedNLEClipID.flatMap { clipID in
                snapshot.nleTimelineClips.first(where: { $0.id == clipID })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: reason,
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true
        )
    }

    private func focusedNLEClipDeletionTargetResolution() -> NLEClipDeletionTargetResolution {
        let selectedClipIsValid = selectedNLEClipID.map { selectedID in
            nleTimelineClips.contains { $0.id == selectedID }
        } ?? false
        let playheadSyncedClipID = NLEMulticlipTimelinePlanner.syncedClipID(
            at: videoState.currentFrame,
            in: nleTimelineClips
        )
        let targetClipID = selectedClipIsValid ? selectedNLEClipID : playheadSyncedClipID
        let resolution = selectedClipIsValid
            ? "selected_clip"
            : (playheadSyncedClipID == nil ? "none" : "playhead_synced_clip")
        return NLEClipDeletionTargetResolution(
            clip: targetClipID.flatMap { id in
                nleTimelineClips.first(where: { $0.id == id })
            },
            playheadSyncedClipID: playheadSyncedClipID,
            resolution: resolution
        )
    }

    private func nleTimelineDeletionTiming(for clip: AISSProjectMappedClip) -> NLETimelineDeletionTiming {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let startTime = FrameClockSync.time(for: max(0, clip.timelineStartFrame), fps: fps)
        let endTime = FrameClockSync.time(
            for: max(clip.timelineStartFrame, clip.timelineEndFrame),
            fps: fps
        )
        let duration = max(0, endTime - startTime)
        return NLETimelineDeletionTiming(start: startTime, end: endTime, duration: duration)
    }

    private func nleTimelineGapCleanupPreview(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        return NLETimelineGapCleanupResult(
            removedRealSubtitleCount: subtitleResult.removedRealSubtitleCount,
            shiftedSubtitleCount: subtitleResult.shiftedSubtitleCount,
            removedSpeechRangeCount: speechRangeResult.removedSpeechRangeCount,
            shiftedSpeechRangeCount: speechRangeResult.shiftedSpeechRangeCount
        )
    }

    @discardableResult
    private func applyNLETimelineGapCleanup(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        let subtitleCountBeforeRangeDelete = subtitles.count
        subtitles = subtitleResult.segments
        logNLESubtitleMutation(reason: "timeline_range_delete", before: subtitleCountBeforeRangeDelete)
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        waveformSpeechRanges = speechRangeResult.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return NLETimelineGapCleanupResult(
            removedRealSubtitleCount: subtitleResult.removedRealSubtitleCount,
            shiftedSubtitleCount: subtitleResult.shiftedSubtitleCount,
            removedSpeechRangeCount: speechRangeResult.removedSpeechRangeCount,
            shiftedSpeechRangeCount: speechRangeResult.shiftedSpeechRangeCount
        )
    }

    private func recalculatedSubtitlesAfterDeletingTimelineRange(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentSubtitles: [SubtitleSegment]
    ) -> (segments: [SubtitleSegment], removedRealSubtitleCount: Int, shiftedSubtitleCount: Int) {
        guard deletingEndTime > deletingStartTime else {
            return (currentSubtitles, 0, 0)
        }
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(currentSubtitles.count)
        var removedRealSubtitleCount = 0
        var shiftedSubtitleCount = 0
        // Ripple surviving subtitles in the frame domain so the shift lands on
        // the clip frame grid instead of preserving sub-frame seconds offsets.
        let fps = canvasVideoState.normalizedFPS
        let removedFrames = FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        for segment in currentSubtitles {
            if segment.end <= deletingStartTime {
                updated.append(segment)
            } else if segment.start >= deletingEndTime {
                let shiftedStartFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
                let shiftedEndFrame = max(shiftedStartFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
                updated.append(segment.updatingTiming(startFrame: shiftedStartFrame, endFrame: shiftedEndFrame, fps: fps))
                shiftedSubtitleCount += 1
            } else if !segment.isGap {
                removedRealSubtitleCount += 1
            }
        }
        return (
            SubtitleTimelineRows.renumber(updated),
            removedRealSubtitleCount,
            shiftedSubtitleCount
        )
    }

    private func recalculatedSpeechRangesAfterDeletingTimelineRange(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard deletingEndTime > deletingStartTime else {
            return (currentRanges, 0, 0)
        }
        var updated: [WaveformSpeechRange] = []
        updated.reserveCapacity(currentRanges.count)
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0
        for range in currentRanges {
            if range.end <= deletingStartTime {
                updated.append(range)
            } else if range.start >= deletingEndTime {
                updated.append(
                    WaveformSpeechRange(
                        start: range.start - removedDuration,
                        end: range.end - removedDuration
                    )
                )
                shiftedSpeechRangeCount += 1
            } else {
                removedSpeechRangeCount += 1
            }
        }
        return (updated, removedSpeechRangeCount, shiftedSpeechRangeCount)
    }

    @discardableResult
    private func applyNLESelectedClipGapSnapCleanup(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterClosingSelectedClipGap(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterClosingSelectedClipGap(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        let subtitleCountBeforeGapClose = subtitles.count
        subtitles = subtitleResult.segments
        logNLESubtitleMutation(reason: "selected_clip_gap_close", before: subtitleCountBeforeGapClose)
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        waveformSpeechRanges = speechRangeResult.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return NLETimelineGapCleanupResult(
            removedRealSubtitleCount: subtitleResult.removedRealSubtitleCount,
            shiftedSubtitleCount: subtitleResult.shiftedSubtitleCount,
            removedSpeechRangeCount: speechRangeResult.removedSpeechRangeCount,
            shiftedSpeechRangeCount: speechRangeResult.shiftedSpeechRangeCount
        )
    }

    private func recalculatedSubtitlesAfterClosingSelectedClipGap(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentSubtitles: [SubtitleSegment]
    ) -> (segments: [SubtitleSegment], removedRealSubtitleCount: Int, shiftedSubtitleCount: Int) {
        guard gapEndTime > gapStartTime, removedDuration > 0 else {
            return (currentSubtitles, 0, 0)
        }
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(currentSubtitles.count)
        var removedRealSubtitleCount = 0
        var shiftedSubtitleCount = 0
        // Ripple surviving subtitles in the frame domain so the gap-close shift
        // lands on the clip frame grid instead of preserving sub-frame offsets.
        let fps = canvasVideoState.normalizedFPS
        let removedFrames = FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        for segment in currentSubtitles {
            if segment.end > gapStartTime, segment.start < gapEndTime {
                if !segment.isGap {
                    removedRealSubtitleCount += 1
                }
                continue
            }
            if segment.start >= selectedOriginalStartTime,
               segment.end <= selectedOriginalEndTime {
                let shiftedStartFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
                let shiftedEndFrame = max(shiftedStartFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
                updated.append(segment.updatingTiming(startFrame: shiftedStartFrame, endFrame: shiftedEndFrame, fps: fps))
                shiftedSubtitleCount += 1
            } else {
                updated.append(segment)
            }
        }
        return (
            SubtitleTimelineRows.renumber(updated),
            removedRealSubtitleCount,
            shiftedSubtitleCount
        )
    }

    private func recalculatedSpeechRangesAfterClosingSelectedClipGap(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard gapEndTime > gapStartTime, removedDuration > 0 else {
            return (currentRanges, 0, 0)
        }
        var updated: [WaveformSpeechRange] = []
        updated.reserveCapacity(currentRanges.count)
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0
        for range in currentRanges {
            if range.end > gapStartTime, range.start < gapEndTime {
                removedSpeechRangeCount += 1
                continue
            }
            if range.start >= selectedOriginalStartTime,
               range.end <= selectedOriginalEndTime {
                updated.append(
                    WaveformSpeechRange(
                        start: range.start - removedDuration,
                        end: range.end - removedDuration
                    )
                )
                shiftedSpeechRangeCount += 1
            } else {
                updated.append(range)
            }
        }
        return (updated, removedSpeechRangeCount, shiftedSpeechRangeCount)
    }

    private func remappedSpeechRangesAfterNLETimelineClipMapping(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard !currentRanges.isEmpty else {
            return ([], 0, 0)
        }
        let previousOrderedClips = previousClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        let updatedOrderedClips = updatedClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        let updatedClipsByID = Dictionary(grouping: updatedOrderedClips, by: \.id)
        let updatedClipCoverage = updatedOrderedClips.map { clip in
            (
                start: nleTimelineTime(for: clip.timelineStartFrame),
                end: nleTimelineTime(for: clip.timelineEndFrame)
            )
        }
        var remappedRanges: [WaveformSpeechRange] = []
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0

        for range in currentRanges {
            let rangeStart = max(0, range.start)
            let rangeEnd = max(rangeStart, range.end)
            guard rangeEnd > rangeStart else {
                removedSpeechRangeCount += 1
                continue
            }
            var rangePieces: [WaveformSpeechRange] = []
            var oldClipCoverage: [(start: TimeInterval, end: TimeInterval)] = []

            for previousClip in previousOrderedClips {
                let previousStart = nleTimelineTime(for: previousClip.timelineStartFrame)
                let previousEnd = nleTimelineTime(for: previousClip.timelineEndFrame)
                let overlapStart = max(rangeStart, previousStart)
                let overlapEnd = min(rangeEnd, previousEnd)
                guard overlapEnd > overlapStart else { continue }
                oldClipCoverage.append((overlapStart, overlapEnd))

                let sourceOverlapStart = previousClip.sourceStart + (overlapStart - previousStart)
                let sourceOverlapEnd = previousClip.sourceStart + (overlapEnd - previousStart)
                let sameIDUpdatedClips = updatedClipsByID[previousClip.id] ?? []
                let candidateUpdatedClips = sameIDUpdatedClips.isEmpty
                    ? updatedOrderedClips.filter { nleClipsShareSpeechRangeSource(previousClip, $0) }
                    : sameIDUpdatedClips
                for updatedClip in candidateUpdatedClips {
                    let mappedSourceStart = max(sourceOverlapStart, updatedClip.sourceStart)
                    let mappedSourceEnd = min(sourceOverlapEnd, updatedClip.sourceEnd)
                    guard mappedSourceEnd > mappedSourceStart else { continue }
                    let updatedStart = nleTimelineTime(for: updatedClip.timelineStartFrame)
                    rangePieces.append(
                        WaveformSpeechRange(
                            start: updatedStart + (mappedSourceStart - updatedClip.sourceStart),
                            end: updatedStart + (mappedSourceEnd - updatedClip.sourceStart)
                        )
                    )
                }
            }

            let oldGapSegments = subtractNLETimeSegments(
                [(start: rangeStart, end: rangeEnd)],
                removing: oldClipCoverage
            )
            for gapSegment in oldGapSegments {
                let retainedGapSegments = subtractNLETimeSegments([gapSegment], removing: updatedClipCoverage)
                for retained in retainedGapSegments where retained.end > retained.start {
                    rangePieces.append(WaveformSpeechRange(start: retained.start, end: retained.end))
                }
            }

            let normalizedPieces = snapAndMergeSpeechRanges(
                from: rangePieces,
                fps: nleTimelinePrimaryFPS
            )
            if normalizedPieces.isEmpty {
                removedSpeechRangeCount += 1
            } else {
                let unchanged = normalizedPieces.count == 1
                    && abs(normalizedPieces[0].start - range.start) < 0.001
                    && abs(normalizedPieces[0].end - range.end) < 0.001
                if !unchanged {
                    shiftedSpeechRangeCount += 1
                }
                remappedRanges.append(contentsOf: normalizedPieces)
            }
        }

        return (
            snapAndMergeSpeechRanges(from: remappedRanges, fps: nleTimelinePrimaryFPS),
            removedSpeechRangeCount,
            shiftedSpeechRangeCount
        )
    }

    @discardableResult
    private func applyNLETimelineSpeechRangeRemap(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        let speechRangeRemap = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: previousClips,
            updatedClips: updatedClips,
            from: waveformSpeechRanges
        )
        waveformSpeechRanges = speechRangeRemap.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return speechRangeRemap
    }

    private func nleClipsShareSpeechRangeSource(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        lhs.kind == rhs.kind &&
            lhs.timelineTrackID == rhs.timelineTrackID &&
            lhs.timelineTrackType == rhs.timelineTrackType &&
            lhs.timelineTrackOrder == rhs.timelineTrackOrder &&
            lhs.sourceURL == rhs.sourceURL &&
            lhs.displayName == rhs.displayName &&
            lhs.sourceMediaFrameCount == rhs.sourceMediaFrameCount &&
            FrameClockSync.normalizeFPS(lhs.fps) == FrameClockSync.normalizeFPS(rhs.fps)
    }

    private func nleTimelineTime(for frame: Int) -> TimeInterval {
        FrameClockSync.time(for: max(0, frame), fps: nleTimelinePrimaryFPS)
    }

    private func subtractNLETimeSegments(
        _ segments: [(start: TimeInterval, end: TimeInterval)],
        removing removals: [(start: TimeInterval, end: TimeInterval)]
    ) -> [(start: TimeInterval, end: TimeInterval)] {
        var remaining = segments
        for removal in removals where removal.end > removal.start {
            remaining = remaining.flatMap { segment -> [(start: TimeInterval, end: TimeInterval)] in
                guard removal.end > segment.start, removal.start < segment.end else {
                    return [segment]
                }
                var pieces: [(start: TimeInterval, end: TimeInterval)] = []
                let leadingEnd = min(removal.start, segment.end)
                if leadingEnd > segment.start {
                    pieces.append((segment.start, leadingEnd))
                }
                let trailingStart = max(removal.end, segment.start)
                if trailingStart < segment.end {
                    pieces.append((trailingStart, segment.end))
                }
                return pieces
            }
        }
        return remaining.filter { $0.end - $0.start > 0.0005 }
    }

    @discardableResult
    func splitWaveformSpeechRanges(atTimelineFrame splitFrame: Int) -> Int {
        guard !waveformSpeechRanges.isEmpty else { return 0 }
        let splitTime = FrameClockSync.time(for: splitFrame, fps: nleTimelinePrimaryFPS)
        let minimumDuration = 1.0 / max(FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS), 1)
        var splitRanges: [WaveformSpeechRange] = []
        splitRanges.reserveCapacity(waveformSpeechRanges.count + 1)
        for range in waveformSpeechRanges {
            guard range.start + minimumDuration < splitTime,
                  splitTime + minimumDuration < range.end else {
                splitRanges.append(range)
                continue
            }
            splitRanges.append(WaveformSpeechRange(start: range.start, end: splitTime))
            splitRanges.append(WaveformSpeechRange(start: splitTime, end: range.end))
        }
        waveformSpeechRanges = splitRanges
        waveformSpeechRegionLoadState = splitRanges.isEmpty
            ? .idle
            : .loaded(requestID: UUID(), rangeCount: splitRanges.count, detectorLabel: "Reused VAD")
        return splitRanges.count
    }

    @discardableResult
    func closeSelectedNLEClipPreviousGap(source: String) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
                clipID: selectedNLEClipID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_gap_snap_ignored",
                fields: [
                    "source": .string(source),
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_gap_snap_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let gapStartTime = FrameClockSync.time(for: result.removedGapStartFrame, fps: fps)
        let gapEndTime = FrameClockSync.time(for: result.removedGapEndFrame, fps: fps)
        let selectedOriginalStartTime = FrameClockSync.time(for: result.originalTimelineStartFrame, fps: fps)
        let selectedOriginalEndTime = FrameClockSync.time(for: result.originalTimelineEndFrame, fps: fps)
        let removedDuration = max(0, gapEndTime - gapStartTime)
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let subtitleCountBefore = subtitles.count
        let speechRangeCountBefore = waveformSpeechRanges.count
        let cleanup = applyNLESelectedClipGapSnapCleanup(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration
        )
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        self.selectedNLEClipID = result.clipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: result.timelineStartFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: result.timelineStartFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_gap_snap",
            focusFrame: result.timelineStartFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_gap_snapped",
            fields: [
                "source": .string(source),
                "clip_id": .string(result.clipID),
                "previous_clip_id": .string(result.previousClipID),
                "removed_gap_start_frame": .int(result.removedGapStartFrame),
                "removed_gap_end_frame": .int(result.removedGapEndFrame),
                "removed_gap_frame_count": .int(result.removedGapFrameCount),
                "removed_duration_ms": .int(max(0, Int((removedDuration * 1000).rounded()))),
                "original_timeline_start_frame": .int(result.originalTimelineStartFrame),
                "original_timeline_end_frame": .int(result.originalTimelineEndFrame),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "deleted_subtitle_count": .int(cleanup.removedRealSubtitleCount),
                "shifted_subtitle_count": .int(cleanup.shiftedSubtitleCount),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(cleanup.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(cleanup.shiftedSpeechRangeCount),
                "vad_reused": .bool(true),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_gap_snap_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private struct NLEClipBoundarySnapResolution {
        let frameDelta: Int
        let snapFrame: Int?
        let snapKind: String?

        var didSnap: Bool {
            snapFrame != nil
        }
    }

    @discardableResult
    func adjustSelectedNLEClip(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int = 1
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        let selectedClip = selectedNLEClipID.flatMap { selectedID in
            nleTimelineClips.first(where: { $0.id == selectedID })
        }
        let selectedAvailability = selectedNLEClipID.flatMap { selectedID in
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: selectedID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
            )
        }
        let snapResolution: NLEClipBoundarySnapResolution
        if let selectedClip, let selectedAvailability {
            snapResolution = resolvedNLEClipBoundarySnap(
                clip: selectedClip,
                availability: selectedAvailability,
                edge: edge,
                direction: direction,
                requestedFrameDelta: frameDelta,
                minimumFrameCount: minimumFrameCount
            )
        } else {
            snapResolution = NLEClipBoundarySnapResolution(
                frameDelta: frameDelta,
                snapFrame: nil,
                snapKind: nil
            )
        }

        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: selectedNLEClipID,
                edge: edge,
                direction: direction,
                frameDelta: snapResolution.frameDelta,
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

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let previousSubtitles = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        // Owner 2026-07-15: a selected clip-edge trim changes only the real
        // subtitle touching that same edge. Other subtitle rows stay fixed,
        // keeping this commit narrow enough for the D1 timeline-cache splice.
        let subtitleCountBeforeTrimSync = subtitles.count
        let updatedSelectedClip = result.clips.first(where: { $0.id == result.clipID })
        let subtitleSync: NLEClipBoundarySubtitleSync.Result
        if let selectedClip, let updatedSelectedClip {
            subtitleSync =
            NLEClipBoundarySubtitleSync.applying(
                previousClip: selectedClip,
                updatedClip: updatedSelectedClip,
                edge: edge,
                subtitles: previousSubtitles,
                fps: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
            )
        } else {
            subtitleSync = NLEClipBoundarySubtitleSync.Result(
                subtitles: previousSubtitles,
                outcome: .unchanged
            )
        }
        subtitles = subtitleSync.subtitles
        logNLESubtitleMutation(reason: "clip_trim_sync", before: subtitleCountBeforeTrimSync)
        self.selectedNLEClipID = result.clipID
        // Pass the pre-trim subtitles so undo restores them (the default would
        // capture the already-recomputed value, losing the subtitle change).
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: previousSubtitles)
        refreshNLETimelineUnsavedChanges()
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
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_adjust",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_adjusted",
            fields: [
                "clip_id": .string(result.clipID),
                "edge": .string("\(result.edge)"),
                "direction": .string("\(result.direction)"),
                "requested_frame_delta": .int(frameDelta),
                "applied_frame_delta": .int(result.appliedFrameDelta),
                "clip_boundary_snapped": .bool(snapResolution.didSnap),
                "clip_boundary_snap_frame": .int(snapResolution.snapFrame ?? -1),
                "clip_boundary_snap_kind": .string(snapResolution.snapKind ?? ""),
                "subtitle_boundary_sync_outcome": .string("\(subtitleSync.outcome)"),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func resolvedNLEClipBoundarySnap(
        clip: AISSProjectMappedClip,
        availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        requestedFrameDelta: Int,
        minimumFrameCount: Int
    ) -> NLEClipBoundarySnapResolution {
        let fallback = NLEClipBoundarySnapResolution(
            frameDelta: requestedFrameDelta,
            snapFrame: nil,
            snapKind: nil
        )
        guard requestedFrameDelta > 0,
              editorInterfaceSettings.enableMagnetSnapping else {
            return fallback
        }

        let currentStart = clip.timelineStartFrame
        let currentEnd = clip.timelineEndFrame
        let minimumFrames = max(1, minimumFrameCount)
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let boundaryRange: ClosedRange<Int>
        let requestedBoundaryFrame: Int

        switch (edge, direction) {
        case (.leading, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart + requestedDelta
            boundaryRange = (currentStart + 1)...(currentEnd - minimumFrames)
        case (.trailing, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd - requestedDelta
            boundaryRange = (currentStart + minimumFrames)...(currentEnd - 1)
        case (.leading, .lengthen):
            let movableGapFrames = max(0, availability.previousGapFrames)
            guard movableGapFrames > 0 else { return fallback }
            // A request larger than the movable gap must keep the planner's
            // insert+ripple lengthen; clamping it to the gap here would silently
            // shrink the requested delta.
            guard requestedFrameDelta <= movableGapFrames else { return fallback }
            let requestedDelta = requestedFrameDelta
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart - requestedDelta
            boundaryRange = (currentStart - movableGapFrames)...(currentStart - 1)
        case (.trailing, .lengthen):
            let sourceAvailableFrames = nleTimelineFrameCount(
                sourceFrameCount: max(0, clip.sourceMediaFrameCount - clip.sourceEndFrame),
                sourceFPS: clip.fps,
                timelineFPS: normalizedFPS
            )
            guard sourceAvailableFrames > 0 else { return fallback }
            let requestedDelta = min(requestedFrameDelta, sourceAvailableFrames)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd + requestedDelta
            boundaryRange = (currentEnd + 1)...(currentEnd + sourceAvailableFrames)
        }

        let totalFrames = max(
            videoState.totalFrames,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            boundaryRange.upperBound
        )
        // Track C cross-track polish: clip-trim snapping considers the same
        // candidate classes as subtitle-boundary drags — subtitle edges, cut
        // and clip boundaries, plus the playhead and VAD speech edges. The
        // moving clip's own current edges stay excluded below so the drag can
        // always escape its origin.
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: max(0, videoState.currentFrame),
            speechRanges: waveformSpeechRanges,
            cutCandidates: timelineCutBoundaryCandidates
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedBoundaryFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: boundaryRange.lowerBound,
            maximumFrame: boundaryRange.upperBound,
            excludedOriginalFrames: Set([currentStart, currentEnd]),
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        guard result.didSnap else {
            return fallback
        }

        let snappedDelta: Int
        switch (edge, direction) {
        case (.leading, .shorten):
            snappedDelta = result.snappedFrame - currentStart
        case (.trailing, .shorten):
            snappedDelta = currentEnd - result.snappedFrame
        case (.leading, .lengthen):
            snappedDelta = currentStart - result.snappedFrame
        case (.trailing, .lengthen):
            snappedDelta = result.snappedFrame - currentEnd
        }
        guard snappedDelta > 0 else {
            return fallback
        }
        return NLEClipBoundarySnapResolution(
            frameDelta: snappedDelta,
            snapFrame: result.snappedFrame,
            snapKind: result.candidate?.kind
        )
    }

    private func nleTimelineFrameCount(
        sourceFrameCount: Int,
        sourceFPS: Double,
        timelineFPS: Double
    ) -> Int {
        let sourceDuration = FrameClockSync.time(
            for: max(0, sourceFrameCount),
            fps: FrameClockSync.normalizeFPS(sourceFPS)
        )
        return max(
            0,
            FrameClockSync.frameCount(
                duration: sourceDuration,
                fps: FrameClockSync.normalizeFPS(timelineFPS)
            )
        )
    }

    @discardableResult
    func mergeNLEClipProposal(_ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool {
        guard proposal.clipID == selectedNLEClipID, proposal.allowsMerge else {
            logAutomation(
                "nle_clip_merge_proposal_ignored",
                fields: [
                    "clip_id": .string(proposal.clipID),
                    "covered_clip_id": .string(proposal.coveredClipID),
                    "action": .string("merge"),
                    "status": .string("unavailable")
                ]
            )
            return false
        }
        let didJoin = joinSelectedNLEClip(proposal.joinDirection)
        if didJoin {
            logAutomation(
                "nle_clip_merge_proposal_merged",
                fields: nleClipMergeProposalFields(proposal, action: "merge", status: "ok")
            )
        }
        return didJoin
    }

    @discardableResult
    func overwriteNLEClipProposal(_ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard proposal.clipID == selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.overwritingClip(
                proposal: proposal,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_overwrite_ignored",
                fields: nleClipMergeProposalFields(
                    proposal,
                    action: "overwrite",
                    status: "unavailable",
                    startedAt: operationStartedAt
                )
            )
            return false
        }

        let previousClips = nleTimelineClips
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        selectedNLEClipID = result.keptClipID
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = min(
            max(videoState.currentFrame, result.proposedStartFrame),
            max(result.proposedStartFrame, result.proposedEndFrame - 1)
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.keptClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_overwrite",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        var fields = nleClipMergeProposalFields(
            proposal,
            action: "overwrite",
            status: "ok",
            startedAt: operationStartedAt
        )
        fields["kept_clip_id"] = .string(result.keptClipID)
        fields["removed_clip_id"] = .string(result.removedClipID)
        fields["timeline_total_frames"] = .int(result.timelineTotalFrames)
        fields["clip_count_after"] = .int(nleTimelineClips.count)
        fields["vad_reused"] = .bool(true)
        fields["speech_range_count_before"] = .int(speechRangeCountBefore)
        fields["speech_range_count_after"] = .int(waveformSpeechRanges.count)
        fields["deleted_speech_range_count"] = .int(speechRangeRemap.removedSpeechRangeCount)
        fields["shifted_speech_range_count"] = .int(speechRangeRemap.shiftedSpeechRangeCount)
        logAutomation("nle_clip_overwrite_applied", fields: fields)
        return true
    }

    @discardableResult
    func deleteNLEClipMergeProposal(_ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard proposal.clipID == selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.deletingClip(
            targetClipID: proposal.coveredClipID,
            from: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_clip_merge_proposal_delete_ignored",
                fields: nleClipMergeProposalFields(
                    proposal,
                    action: "delete",
                    status: "unavailable",
                    startedAt: operationStartedAt
                )
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        // Same source-anchored re-derivation as the trim path: deleting the
        // covered clip ripples later clips left, so subtitles must follow the
        // source content they cover (previously only speech ranges moved).
        let subtitleCountBeforeMergeDeleteSync = subtitles.count
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: result.clips,
            subtitles: subtitlesBefore,
            fps: nleTimelinePrimaryFPS
        )
        logNLESubtitleMutation(
            reason: "clip_merge_proposal_delete_sync",
            before: subtitleCountBeforeMergeDeleteSync
        )
        selectedNLEClipID = result.clips.contains { $0.id == proposal.keepClipID }
            ? proposal.keepClipID
            : result.focusedClipID
        // Pass the pre-delete subtitles so undo restores them alongside the clips.
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusFrame = selectedNLEClipID
            .flatMap { id in result.clips.first(where: { $0.id == id })?.timelineStartFrame }
            ?? result.focusFrame
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: selectedNLEClipID.flatMap { id in
                result.clips.first(where: { $0.id == id })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if result.timelineTotalFrames > 0 {
            seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_merge_proposal_delete",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true
        )
        var fields = nleClipMergeProposalFields(
            proposal,
            action: "delete",
            status: "ok",
            startedAt: operationStartedAt
        )
        fields["deleted_clip_id"] = .string(result.deletedClipID)
        fields["selected_clip_id_after"] = .string(selectedNLEClipID ?? "")
        fields["timeline_total_frames"] = .int(result.timelineTotalFrames)
        fields["clip_count_after"] = .int(nleTimelineClips.count)
        fields["vad_reused"] = .bool(true)
        fields["speech_range_count_before"] = .int(speechRangeCountBefore)
        fields["speech_range_count_after"] = .int(waveformSpeechRanges.count)
        fields["deleted_speech_range_count"] = .int(speechRangeRemap.removedSpeechRangeCount)
        fields["shifted_speech_range_count"] = .int(speechRangeRemap.shiftedSpeechRangeCount)
        logAutomation("nle_clip_merge_proposal_deleted", fields: fields)
        return true
    }

    @discardableResult
    func moveSelectedNLEClip(_ direction: NLEMulticlipTimelinePlanner.ClipMoveDirection) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.movingClip(
                clipID: selectedNLEClipID,
                direction: direction,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_move_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "direction": .string("\(direction)"),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_move_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        // Same source-anchored re-derivation as the trim path: a reordered clip
        // carries the subtitles covering its source content to its new timeline
        // position (previously only speech ranges were remapped, leaving the
        // subtitle track stale after a move).
        let subtitleCountBeforeMoveSync = subtitles.count
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: result.clips,
            subtitles: subtitlesBefore,
            fps: nleTimelinePrimaryFPS
        )
        logNLESubtitleMutation(reason: "clip_move_sync", before: subtitleCountBeforeMoveSync)
        self.selectedNLEClipID = result.movedClipID
        // Pass the pre-move subtitles so undo restores them alongside the clips.
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = result.timelineStartFrame
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.movedClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_move",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_moved",
            fields: [
                "clip_id": .string(result.movedClipID),
                "moved_clip_id": .string(result.movedClipID),
                "displaced_clip_id": .string(result.displacedClipID),
                "direction": .string("\(direction)"),
                "from_index": .int(result.fromIndex),
                "to_index": .int(result.toIndex),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "clip_count_after": .int(nleTimelineClips.count),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_move_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func nleClipMergeProposalFields(
        _ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal,
        action: String,
        status: String,
        startedAt: TimeInterval? = nil
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "clip_id": .string(proposal.clipID),
            "covered_clip_id": .string(proposal.coveredClipID),
            "keep_clip_id": .string(proposal.keepClipID),
            "left_clip_id": .string(proposal.leftClipID),
            "right_clip_id": .string(proposal.rightClipID),
            "target": .string(proposal.target.rawValue),
            "edge": .string("\(proposal.edge)"),
            "action": .string(action),
            "proposed_start_frame": .int(proposal.proposedStartFrame),
            "proposed_end_frame": .int(proposal.proposedEndFrame),
            "allows_merge": .bool(proposal.allowsMerge),
            "allows_overwrite": .bool(proposal.allowsOverwrite),
            "status": .string(status)
        ]
        if let startedAt {
            fields["operation_elapsed_ms"] = .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
            fields["clip_merge_proposal_elapsed_ms"] = .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
        }
        return fields
    }

    /// Records every mutation of the `subtitles` array from NLE timeline edits so a
    /// captured log pins exactly which path emptied the track (owner C1-1: clip
    /// split/delete "전체 자막이 날라가는" data loss). `real_count` excludes silence
    /// placeholders so a drop to zero real subtitles is unmistakable.
    func logNLESubtitleMutation(reason: String, before: Int) {
        let after = subtitles.count
        let realAfter = subtitles.filter { !$0.isGap }.count
        logAutomation(
            "nle_subtitle_mutation",
            fields: [
                "reason": .string(reason),
                "subtitle_count_before": .int(before),
                "subtitle_count_after": .int(after),
                "real_subtitle_count_after": .int(realAfter),
                "wiped_all": .bool(before > 0 && realAfter == 0),
                "status": .string(before > 0 && realAfter == 0 ? "all_subtitles_cleared" : "ok")
            ]
        )
    }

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

        let previousClips = nleTimelineClips
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        self.selectedNLEClipID = result.keptClipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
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
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_join",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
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
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func joinNLEClipBoundaryNearFrame(
        _ frame: Int,
        toleranceFrames: Int,
        source: String
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let target = NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
            atFrame: frame,
            toleranceFrames: toleranceFrames,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_clip_boundary_join_ignored",
                fields: [
                    "source": .string(source),
                    "playhead_frame": .int(frame),
                    "tolerance_frames": .int(max(0, toleranceFrames)),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "ignore_reason": .string("no_joinable_cut_boundary_near_playhead"),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_boundary_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        selectedNLEClipID = target.selectedClipID
        let didJoin = joinSelectedNLEClip(target.joinDirection)
        logAutomation(
            didJoin ? "nle_clip_boundary_joined" : "nle_clip_boundary_join_ignored",
            fields: [
                "source": .string(source),
                "playhead_frame": .int(frame),
                "boundary_frame": .int(target.boundaryFrame),
                "boundary_distance_frames": .int(target.frameDistance),
                "tolerance_frames": .int(max(0, toleranceFrames)),
                "selected_clip_id": .string(target.selectedClipID),
                "left_clip_id": .string(target.leftClipID),
                "right_clip_id": .string(target.rightClipID),
                "edge": .string("\(target.edge)"),
                "join_direction": .string("\(target.joinDirection)"),
                "ignore_reason": .string(didJoin ? "" : "join_failed"),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_boundary_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string(didJoin ? "ok" : "unavailable")
            ]
        )
        return didJoin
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

    private func registerNLERuntimeMedia(
        asset: AVAsset?,
        sourceURL: URL?,
        for clipID: String
    ) {
        if let asset {
            nleRuntimeAssetByClipID[clipID] = asset
        }
        registerNLERuntimeSourceLease(sourceURL: sourceURL, for: clipID)
    }

    private func reconcileNLERuntimeAssets(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) {
        var nextAssets: [String: AVAsset] = [:]
        nextAssets.reserveCapacity(updatedClips.count)
        var nextSourceKeys: [String: String] = [:]
        nextSourceKeys.reserveCapacity(updatedClips.count)
        for clip in updatedClips {
            if let asset = nleRuntimeAssetByClipID[clip.id] {
                nextAssets[clip.id] = asset
            }
            if let sourceKey = nleClipSourceKeyByID[clip.id] {
                nextSourceKeys[clip.id] = sourceKey
            }
            if nextAssets[clip.id] == nil || nextSourceKeys[clip.id] == nil {
                if let sourceClip = previousClips.first(where: { isSameRuntimeMedia($0, clip) }) {
                    if nextAssets[clip.id] == nil,
                       let sourceAsset = nleRuntimeAssetByClipID[sourceClip.id] {
                        nextAssets[clip.id] = sourceAsset
                    }
                    if nextSourceKeys[clip.id] == nil,
                       let sourceKey = nleClipSourceKeyByID[sourceClip.id] {
                        nextSourceKeys[clip.id] = sourceKey
                    }
                }
            }
            if nextSourceKeys[clip.id] == nil {
                registerNLERuntimeSourceLease(sourceURL: clip.sourceURL, for: clip.id)
                if let sourceKey = nleClipSourceKeyByID[clip.id] {
                    nextSourceKeys[clip.id] = sourceKey
                }
            }
            if nextAssets[clip.id] == nil,
               let fileBackedAsset = fileBackedRuntimeAsset(for: clip) {
                nextAssets[clip.id] = fileBackedAsset
            }
        }
        nleRuntimeAssetByClipID = nextAssets
        nleClipSourceKeyByID = nextSourceKeys
        pruneUnusedNLERuntimeSourceLeases()
    }

    private func fileBackedRuntimeAsset(for clip: AISSProjectMappedClip) -> AVAsset? {
        guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip) else {
            return nil
        }
        return AVURLAsset(url: sourceURL)
    }

    private func resolvedFileBackedRuntimeURL(for clip: AISSProjectMappedClip) -> URL? {
        guard let sourceURL = clip.sourceURL,
              sourceURL.isFileURL else {
            return nil
        }
        let sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
        if let resolvedURL = nleResolvedSourceURLByKey[sourceKey],
           FileManager.default.fileExists(atPath: resolvedURL.path) {
            return resolvedURL
        }
        if let resolvedAccess = nleSourceAccessStore.resolvedAccess(
            sourceKey: sourceKey,
            fallbackURL: sourceURL
        ) {
            nleResolvedSourceURLByKey[sourceKey] = resolvedAccess.url
            if resolvedAccess.didAccessSecurityScope {
                nleSecurityScopedSourceURLByKey[sourceKey] = resolvedAccess.url
            }
            if FileManager.default.fileExists(atPath: resolvedAccess.url.path) {
                return resolvedAccess.url
            }
        }
        let fallbackURL = sourceURL.standardizedFileURL
        guard FileManager.default.fileExists(atPath: fallbackURL.path) else {
            return nil
        }
        nleResolvedSourceURLByKey[sourceKey] = fallbackURL
        return fallbackURL
    }

    private func isSameRuntimeMedia(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        if let lhsURL = lhs.sourceURL, let rhsURL = rhs.sourceURL {
            return Self.nleRuntimeSourceKey(for: lhsURL) == Self.nleRuntimeSourceKey(for: rhsURL)
        }
        return lhs.sourceURL == nil &&
            rhs.sourceURL == nil &&
            lhs.kind == rhs.kind &&
            lhs.displayName == rhs.displayName
    }

    private static func nleRuntimeSourceKey(for url: URL) -> String {
        if url.isFileURL {
            return NLESourceAccessStore.sourceKey(for: url)
        }
        return url.absoluteString
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    private func registerNLERuntimeSourceLease(sourceURL: URL?, for clipID: String) {
        guard let sourceURL else { return }
        let sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
        nleClipSourceKeyByID[clipID] = sourceKey
        guard sourceURL.isFileURL else { return }
        if FileManager.default.fileExists(atPath: sourceURL.path) {
            _ = nleSourceAccessStore.recordSource(url: sourceURL, sourceKey: sourceKey)
        }
        if let activeURL = nleSecurityScopedSourceURLByKey[sourceKey] {
            nleResolvedSourceURLByKey[sourceKey] = activeURL
            return
        }
        if let resolvedAccess = nleSourceAccessStore.resolvedAccess(
            sourceKey: sourceKey,
            fallbackURL: sourceURL
        ) {
            nleResolvedSourceURLByKey[sourceKey] = resolvedAccess.url
            if resolvedAccess.didAccessSecurityScope {
                nleSecurityScopedSourceURLByKey[sourceKey] = resolvedAccess.url
            }
            return
        }
        nleResolvedSourceURLByKey[sourceKey] = sourceURL.standardizedFileURL
        guard nleSecurityScopedSourceURLByKey[sourceKey] == nil else { return }
        if sourceURL.startAccessingSecurityScopedResource() {
            nleSecurityScopedSourceURLByKey[sourceKey] = sourceURL
        }
    }

    private func pruneUnusedNLERuntimeSourceLeases() {
        let activeSourceKeys = Set(nleClipSourceKeyByID.values)
        let staleSourceKeys = nleSecurityScopedSourceURLByKey.keys.filter { !activeSourceKeys.contains($0) }
        for sourceKey in staleSourceKeys {
            guard let sourceURL = nleSecurityScopedSourceURLByKey[sourceKey] else { continue }
            sourceURL.stopAccessingSecurityScopedResource()
            nleSecurityScopedSourceURLByKey[sourceKey] = nil
        }
        nleResolvedSourceURLByKey = nleResolvedSourceURLByKey.filter { activeSourceKeys.contains($0.key) }
    }

    private func clearNLERuntimeMediaRegistry() {
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = nil
        nleRuntimeAssetByClipID = [:]
        nleClipSourceKeyByID = [:]
        nleSecurityScopedSourceURLByKey.values.forEach { $0.stopAccessingSecurityScopedResource() }
        nleSecurityScopedSourceURLByKey = [:]
        nleResolvedSourceURLByKey = [:]
    }

    private func scheduleNLEPhotoLibraryRuntimeReattachmentIfNeeded(reason: String) {
        guard !nlePhotoLibraryRuntimeReattachmentTargets().isEmpty else { return }
        let projectOpenTraceContext = currentProjectOpenTraceContext()
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = Task { @MainActor [weak self, projectOpenTraceContext] in
            await self?.reattachNLEPhotoLibraryRuntimeAssets(
                reason: reason,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
    }

    private func nlePhotoLibraryRuntimeReattachmentTargets() -> [(clipID: String, identifier: String)] {
        nleTimelineClips.compactMap { clip in
            guard nleRuntimeAssetByClipID[clip.id] == nil,
                  let sourceURL = clip.sourceURL,
                  let identifier = Self.photoLibraryIdentifier(from: sourceURL) else {
                return nil
            }
            return (clip.id, identifier)
        }
    }

    @discardableResult
    func reattachNLEPhotoLibraryRuntimeAssets(
        reason: String,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil,
        loadAsset: @escaping (String) async throws -> PhotoLibraryVideoPlaybackAsset = { identifier in
            try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
        }
    ) async -> Int {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        let targets = nlePhotoLibraryRuntimeReattachmentTargets()
        guard !targets.isEmpty else { return 0 }

        var reattachedClipIDs: [String] = []
        var failedClipIDs: [String] = []
        var failureReasons: [String] = []
        for target in targets {
            if Task.isCancelled { break }
            do {
                let video = try await loadAsset(target.identifier)
                guard nleTimelineClips.contains(where: { $0.id == target.clipID }) else {
                    failedClipIDs.append(target.clipID)
                    failureReasons.append("clip_removed")
                    continue
                }
                nleRuntimeAssetByClipID[target.clipID] = video.asset
                if let sourceURL = nleTimelineClips.first(where: { $0.id == target.clipID })?.sourceURL {
                    registerNLERuntimeSourceLease(sourceURL: sourceURL, for: target.clipID)
                }
                reattachedClipIDs.append(target.clipID)
            } catch {
                failedClipIDs.append(target.clipID)
                failureReasons.append(Self.photoLibraryReattachFailureReason(for: error))
            }
        }
        if Task.isCancelled { return reattachedClipIDs.count }
        var projectLevelFallbackAttachedCount = 0
        if reattachedClipIDs.isEmpty,
           !failedClipIDs.isEmpty,
           failureReasons.allSatisfy({ $0 == "asset_not_found" }) {
            projectLevelFallbackAttachedCount = await attachProjectLevelPhotoAssetAfterReattachFailure(
                failedClipIDs: failedClipIDs,
                failedIdentifiers: targets.map(\.identifier),
                loadAsset: loadAsset,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
        routePhotoLibraryReattachFailureIfNeeded(
            failureReasons: failureReasons,
            reattachedCount: reattachedClipIDs.count + projectLevelFallbackAttachedCount,
            context: "nle_runtime_reattachment"
        )

        let recoveredClipCount = reattachedClipIDs.count + projectLevelFallbackAttachedCount
        if recoveredClipCount > 0 {
            let startsPendingPlayback = pendingNLEMultisourcePlaybackAfterRuntimeReattach
            let preservesSelection = pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection
            pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
            pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
            scheduleNLEMultisourcePlayerRebuild(
                reason: "photo_library_runtime_reattached",
                focusFrame: videoState.currentFrame,
                startsPlaybackWhenReady: startsPendingPlayback,
                preservingSelectionForEditingOnPlaybackStart: preservesSelection,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
        logAutomation(
            "nle_photo_library_runtime_reattachment_completed",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "requested_clip_count": .int(targets.count),
                "reattached_clip_count": .int(reattachedClipIDs.count),
                "failed_clip_count": .int(failedClipIDs.count),
                "reattached_clip_ids": .string(Self.nleClipIDDiagnosticSummary(reattachedClipIDs)),
                "failed_clip_ids": .string(Self.nleClipIDDiagnosticSummary(failedClipIDs)),
                "failure_reasons": .string(failureReasons.joined(separator: ",")),
                "photo_access_status": .string(
                    Self.photoLibraryAccessOutcome(
                        for: PHPhotoLibrary.authorizationStatus(for: .readWrite)
                    ).rawValue
                ),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "photo_library_reattach_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "project_level_fallback_attached_clip_count": .int(projectLevelFallbackAttachedCount),
                "status": .string(
                    projectLevelFallbackAttachedCount > 0
                        ? "recovered_project_level_fallback"
                        : (recoveredClipCount == targets.count
                            ? "ok"
                            : (reattachedClipIDs.isEmpty ? "failed" : "partial"))
                )
            ], context: projectOpenTraceContext)
        )
        return recoveredClipCount
    }

    /// Last-resort project reopen recovery: every per-clip Photos identifier
    /// failed to fetch (`asset_not_found`) even though a project-level
    /// identifier is selected. Album projects saved with stale per-clip
    /// `ph://` sources hit this after the asset was re-picked or the library
    /// re-synced; the project-level identifier is then the only identity that
    /// still resolves, so load it once and fan it out across the failed clips
    /// when they all belong to one split-clip family.
    private func attachProjectLevelPhotoAssetAfterReattachFailure(
        failedClipIDs: [String],
        failedIdentifiers: [String],
        loadAsset: (String) async throws -> PhotoLibraryVideoPlaybackAsset,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) async -> Int {
        let trimmedProjectIdentifier = selectedPhotoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedProjectIdentifier.isEmpty else { return 0 }
        let projectIdentifier = trimmedProjectIdentifier
        // The per-clip identifiers just failed; retrying the same identity at
        // the project level cannot succeed.
        guard !failedIdentifiers.contains(where: {
            Self.photoLibraryIdentifiersMatch($0, projectIdentifier)
        }) else {
            return 0
        }
        let failedClipRoots = Set(failedClipIDs.compactMap {
            Self.projectRuntimeSplitRootIdentity(for: $0)
        })
        guard failedClipRoots.count == 1 else { return 0 }
        do {
            let video = try await loadAsset(projectIdentifier)
            guard !Task.isCancelled else { return 0 }
            return attachNLEPhotoLibraryRuntimeAsset(
                video.asset,
                requestedIdentifier: projectIdentifier,
                reason: "photo_library_project_level_reattach_fallback",
                attachesUnidentifiedPhotoClips: true,
                unidentifiedPhotoClipIDRoots: failedClipRoots,
                schedulesPlayerRebuild: false,
                projectOpenTraceContext: projectOpenTraceContext
            )
        } catch {
            logAutomation(
                "nle_photo_library_project_level_reattach_fallback_failed",
                fields: fieldsWithProjectOpenTrace([
                    "context": .string("nle_runtime_reattachment"),
                    "failed_clip_count": .int(failedClipIDs.count),
                    "status": .string("error"),
                    "reason": .string(Self.photoLibraryReattachFailureReason(for: error))
                ], context: projectOpenTraceContext)
            )
            return 0
        }
    }

    /// Compact, bounded representation of a clip-ID list for diagnostic logs.
    ///
    /// NLE clip IDs encode their full cut lineage
    /// (`clip_0_001_cut_3269_cut_3589_…`), so a raw `joined(",")` of dozens of
    /// deeply-cut clips can exceed 30 KB on a single log line and bloats the
    /// automation journal (multi-MB). This keeps a bounded sample, shortening
    /// each long ID to `head…tail` so both the base clip and the most recent
    /// cut stay visible, and reports how many were elided.
    static func nleClipIDDiagnosticSummary(
        _ ids: [String],
        sampleLimit: Int = 8,
        maxIDLength: Int = 48
    ) -> String {
        guard !ids.isEmpty else { return "" }
        let sample = ids.prefix(sampleLimit).map { id -> String in
            guard id.count > maxIDLength else { return id }
            let head = id.prefix(max(0, maxIDLength - 12))
            let tail = id.suffix(9)
            return "\(head)…\(tail)"
        }
        var summary = sample.joined(separator: ",")
        if ids.count > sampleLimit {
            summary += ",+\(ids.count - sampleLimit)_more"
        }
        return summary
    }

    static func photoLibraryReattachFailureReason(for error: Error) -> String {
        guard let pipelineError = error as? PhotoLibraryVideoPlaybackPipelineError else {
            return "load_failed"
        }
        switch pipelineError {
        case .missingIdentifier: return "missing_identifier"
        case .assetNotFound: return "asset_not_found"
        case .requestCancelled: return "request_cancelled"
        case .avAssetUnavailable: return "av_asset_unavailable"
        case .notAuthorized: return "not_authorized"
        case .photoKit: return "photokit_error"
        }
    }

    /// Owner-reported regression: album-video projects silently failed to
    /// reattach with no user-visible cause. Route the two actionable failure
    /// classes to their recovery UI.
    func routePhotoLibraryReattachFailureIfNeeded(
        failureReasons: [String],
        reattachedCount: Int,
        context: String
    ) {
        guard reattachedCount == 0, !failureReasons.isEmpty else { return }
        if failureReasons.contains("not_authorized") {
            presentPhotoLibraryAccessDeniedPrompt(context: context)
            return
        }
        if failureReasons.contains("asset_not_found"),
           PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
            presentPhotoLimitedLibraryPickerForMissingAssets(context: context)
            return
        }
        if failureReasons.contains("asset_not_found") {
            statusMessage = AppUIStrings.photoVideoOpenFailed(
                PhotoLibraryVideoPlaybackPipelineError.assetNotFound.localizedDescription
            )
            logAutomation(
                "nle_photo_library_runtime_reattachment_recovery_needed",
                fields: [
                    "context": .string(context),
                    "failure_reasons": .string(failureReasons.joined(separator: ",")),
                    "photo_access_status": .string(
                        Self.photoLibraryAccessOutcome(
                            for: PHPhotoLibrary.authorizationStatus(for: .readWrite)
                        ).rawValue
                    ),
                    "status": .string("missing_photo_asset")
                ]
            )
        }
    }

    @discardableResult
    func attachNLEPhotoLibraryRuntimeAsset(
        _ asset: AVAsset,
        requestedIdentifier: String,
        reason: String,
        attachesUnidentifiedPhotoClips: Bool = false,
        unidentifiedPhotoClipSourceIdentities: Set<String> = [],
        unidentifiedPhotoClipIDRoots: Set<String> = [],
        // The reattach fallback schedules its own rebuild afterwards with the
        // pending-playback flags; a second same-signature schedule here would
        // preempt it and drop the photo_library_runtime_reattached rebuild.
        schedulesPlayerRebuild: Bool = true,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil
    ) -> Int {
        let candidateIdentifiers = Self.normalizedPhotoLibraryIdentifierCandidates(from: requestedIdentifier)
        guard !candidateIdentifiers.isEmpty else { return 0 }

        var attachedClipIDs: [String] = []
        var projectPhotoAttachedClipIDs: [String] = []
        for clip in nleTimelineClips {
            let clipIdentifierCandidates = Self.normalizedPhotoLibraryIdentifierCandidates(
                from: clip.sourceURL.flatMap(Self.photoLibraryIdentifier(from:))
            )
            let hasMatchingPhotoIdentifier = !clipIdentifierCandidates.isEmpty &&
                !candidateIdentifiers.isDisjoint(with: clipIdentifierCandidates)
            let shouldAttachProjectPhotoClip: Bool
            if attachesUnidentifiedPhotoClips && Self.isNLEVideoRuntimeClip(clip) {
                shouldAttachProjectPhotoClip = clipIdentifierCandidates.isEmpty
                    ? Self.canAttachUnidentifiedProjectPhotoClip(
                        clip,
                        allowedSourceIdentities: unidentifiedPhotoClipSourceIdentities,
                        allowedClipIDRoots: unidentifiedPhotoClipIDRoots
                    )
                    : Self.canAttachProjectLocalPhotoIdentifierClip(
                        clip,
                        identifierCandidates: clipIdentifierCandidates,
                        allowedClipIDRoots: unidentifiedPhotoClipIDRoots
                    )
            } else {
                shouldAttachProjectPhotoClip = false
            }
            guard hasMatchingPhotoIdentifier || shouldAttachProjectPhotoClip else {
                continue
            }
            if let sourceURL = clip.sourceURL,
               !sourceURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                registerNLERuntimeSourceLease(sourceURL: sourceURL, for: clip.id)
            }
            nleRuntimeAssetByClipID[clip.id] = asset
            attachedClipIDs.append(clip.id)
            if shouldAttachProjectPhotoClip && !hasMatchingPhotoIdentifier {
                projectPhotoAttachedClipIDs.append(clip.id)
            }
        }
        guard !attachedClipIDs.isEmpty else { return 0 }

        let healedClipCount = healNLEPhotoClipSourceIdentifiers(
            clipIDs: projectPhotoAttachedClipIDs,
            workingIdentifier: requestedIdentifier,
            projectOpenTraceContext: projectOpenTraceContext
        )
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = nil
        if schedulesPlayerRebuild {
            scheduleNLEMultisourcePlayerRebuild(
                reason: reason,
                focusFrame: videoState.currentFrame,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
        logAutomation(
            "nle_photo_library_runtime_asset_attached",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "requested_identifier_present": .bool(true),
                "attached_clip_count": .int(attachedClipIDs.count),
                "attached_clip_ids": .string(Self.nleClipIDDiagnosticSummary(attachedClipIDs)),
                "attached_unidentified_photo_clips": .bool(attachesUnidentifiedPhotoClips),
                "unidentified_photo_clip_source_identity_count": .int(unidentifiedPhotoClipSourceIdentities.count),
                "unidentified_photo_clip_id_root_count": .int(unidentifiedPhotoClipIDRoots.count),
                "healed_source_identifier_clip_count": .int(healedClipCount),
                "status": .string("ok")
            ], context: projectOpenTraceContext)
        )
        return attachedClipIDs.count
    }

    @discardableResult
    private func healNLEPhotoClipSourceIdentifiers(
        clipIDs: [String],
        workingIdentifier: String,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil
    ) -> Int {
        guard !clipIDs.isEmpty else { return 0 }
        // DEX-184: heal into the path-form `ph:///…` (empty authority,
        // `.alphanumerics`) so the healed clip URL round-trips its
        // case-sensitive PHAsset id instead of re-corrupting it via the host.
        let encoded = workingIdentifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            ?? workingIdentifier
        guard let healedURL = URL(string: "ph:///\(encoded)") else { return 0 }
        let healTargets = Set(clipIDs)
        var healedClipIDs: [String] = []
        nleTimelineClips = nleTimelineClips.map { clip in
            guard healTargets.contains(clip.id), clip.sourceURL != healedURL else { return clip }
            healedClipIDs.append(clip.id)
            return Self.replacingClipSourceURL(clip, with: healedURL)
        }
        guard !healedClipIDs.isEmpty else { return 0 }
        for clipID in healedClipIDs {
            registerNLERuntimeSourceLease(sourceURL: healedURL, for: clipID)
        }
        refreshNLETimelineUnsavedChanges()
        logAutomation(
            "nle_photo_clip_source_identifier_healed",
            fields: fieldsWithProjectOpenTrace([
                "healed_clip_count": .int(healedClipIDs.count),
                "healed_clip_ids": .string(Self.nleClipIDDiagnosticSummary(healedClipIDs)),
                "status": .string("ok")
            ], context: projectOpenTraceContext)
        )
        return healedClipIDs.count
    }

    private static func replacingClipSourceURL(
        _ clip: AISSProjectMappedClip,
        with sourceURL: URL
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: clip.id,
            timelineTrackID: clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: clip.order,
            kind: clip.kind,
            sourceURL: sourceURL,
            displayName: clip.displayName,
            timelineStartFrame: clip.timelineStartFrame,
            timelineEndFrame: clip.timelineEndFrame,
            timelineStart: clip.timelineStart,
            timelineEnd: clip.timelineEnd,
            sourceFrameCount: clip.sourceFrameCount,
            sourceDuration: clip.sourceDuration,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceStart: clip.sourceStart,
            sourceEnd: clip.sourceEnd,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps,
            sourceSize: clip.sourceSize,
            // Photo source-URL healing derives from the same instance; keep the
            // lineage so a healed clip still shares with its split siblings.
            sourceInstanceID: clip.sourceInstanceID
        )
    }

    private static func isNLEVideoRuntimeClip(_ clip: AISSProjectMappedClip) -> Bool {
        clip.kind == .video ||
            clip.timelineTrackType == "video"
    }

    private static func nlePlayerItemStatus(_ status: AVPlayerItem.Status?) -> String {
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

    private static func nlePlayerTimeControlStatus(_ status: AVPlayer.TimeControlStatus?) -> String {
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

    private static func canAttachUnidentifiedProjectPhotoClip(
        _ clip: AISSProjectMappedClip,
        allowedSourceIdentities: Set<String>,
        allowedClipIDRoots: Set<String>
    ) -> Bool {
        if !allowedSourceIdentities.isEmpty,
           let sourceURL = clip.sourceURL,
           allowedSourceIdentities.contains(runtimeSourceIdentity(for: sourceURL)) {
            return true
        }
        guard !allowedClipIDRoots.isEmpty,
              let clipIDRoot = projectRuntimeSplitRootIdentity(for: clip.id) else {
            return false
        }
        return allowedClipIDRoots.contains(clipIDRoot)
    }

    private static func canAttachProjectLocalPhotoIdentifierClip(
        _ clip: AISSProjectMappedClip,
        identifierCandidates: Set<String>,
        allowedClipIDRoots: Set<String>
    ) -> Bool {
        guard !allowedClipIDRoots.isEmpty else { return false }
        if identifierCandidates.contains(where: { identifier in
            guard let root = projectLocalPhotoIdentifierRoot(for: identifier) else { return false }
            return allowedClipIDRoots.contains(root)
        }) {
            return true
        }
        // Stale real-format Photos identifier: the clip's identifier fetches
        // nothing, so its split lineage is the remaining restore identity.
        // Callers only pass a non-empty root set after collapsing the project
        // to a single trusted split family.
        guard let clipIDRoot = projectRuntimeSplitRootIdentity(for: clip.id) else { return false }
        return allowedClipIDRoots.contains(clipIDRoot)
    }

    @discardableResult
    func scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded(
        preservingSelectionForEditing: Bool
    ) -> Bool {
        guard player == nil,
              nleTimelineClips.count > 1,
              max(videoState.totalFrames, nleTimelineTotalFrames) > 0 else {
            return false
        }
        if let pendingGeneration = pendingNLEMultisourcePlaybackGeneration,
           pendingGeneration == nleMultisourceCompositionGeneration,
           nleMultisourceCompositionTask != nil {
            pendingNLEMultisourcePlaybackPreservesSelection =
                pendingNLEMultisourcePlaybackPreservesSelection || preservingSelectionForEditing
            logAutomation(
                "nle_multisource_composition_rebuild_playback_request_reused",
                fields: [
                    "reason": .string("playback_toggle_missing_player"),
                    "generation": .int(pendingGeneration),
                    "clip_count": .int(nleTimelineClips.count),
                    "preserves_selection": .bool(pendingNLEMultisourcePlaybackPreservesSelection),
                    "status": .string("pending")
                ]
            )
            return true
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "playback_toggle_missing_player",
            focusFrame: videoState.currentFrame,
            startsPlaybackWhenReady: true,
            preservingSelectionForEditingOnPlaybackStart: preservingSelectionForEditing
        )
        return true
    }

    private func scheduleNLEMultisourcePlayerRebuild(
        reason: String,
        focusFrame: Int? = nil,
        preservesExistingSpeechRanges: Bool = false,
        startsPlaybackWhenReady: Bool = false,
        preservingSelectionForEditingOnPlaybackStart: Bool = false,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil
    ) {
        let clips = nleTimelineClips
        guard !clips.isEmpty, clips.count > 1 || nleMultisourceCompositionGeneration > 0 else { return }
        let timelineFPS = nleTimelinePrimaryFPS
        let compositionCacheKey = Self.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: timelineFPS
        )
        if isNLEMultisourceCompositionReady(cacheKey: compositionCacheKey) {
            let targetFrame = focusFrame ?? videoState.currentFrame
            let clampedFrame = FrameClockSync.clampedFrame(
                targetFrame,
                totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
            )
            if focusFrame != nil, clampedFrame != videoState.currentFrame {
                seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
            }
            if startsPlaybackWhenReady {
                startPlaybackAfterNLEMultisourceRebuild(
                    preservingSelectionForEditing: preservingSelectionForEditingOnPlaybackStart
                )
            }
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
            logAutomation(
                "nle_multisource_composition_rebuild_skipped",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "clip_count": .int(clips.count),
                    "cache_key": .string(compositionCacheKey),
                    "is_player_ready": .bool(player != nil),
                    "target_frame": .int(clampedFrame),
                    "starts_playback_when_ready": .bool(startsPlaybackWhenReady),
                    "preserves_existing_speech_ranges": .bool(preservesExistingSpeechRanges),
                    "status": .string("current_signature_ready")
                ], context: projectOpenTraceContext)
            )
            return
        }
        loadedMediaRuntimeOverrides = LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: loadedMediaRuntimeOverrides?.waveformSourceID,
            waveformCacheKey: loadedMediaRuntimeOverrides?.waveformCacheKey
        )
        let missingClipIDs = clips.compactMap { clip -> String? in
            if nleRuntimeAssetByClipID[clip.id] != nil {
                return nil
            }
            if resolvedFileBackedRuntimeURL(for: clip) != nil {
                return nil
            }
            return clip.id
        }
        guard missingClipIDs.isEmpty else {
            if startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackAfterRuntimeReattach = true
                pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection =
                    pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection
                    || preservingSelectionForEditingOnPlaybackStart
            }
            logAutomation(
                "nle_multisource_composition_rebuild_skipped",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "clip_count": .int(clips.count),
                    "missing_clip_ids": .string(Self.nleClipIDDiagnosticSummary(missingClipIDs)),
                    "missing_clip_count": .int(missingClipIDs.count),
                    "starts_playback_when_ready": .bool(startsPlaybackWhenReady),
                    "pending_playback_after_runtime_reattach": .bool(
                        pendingNLEMultisourcePlaybackAfterRuntimeReattach
                    ),
                    "status": .string("missing_runtime_asset")
                ], context: projectOpenTraceContext)
            )
            return
        }

        let targetFrame = focusFrame ?? videoState.currentFrame
        if var inFlight = nleMultisourceCompositionInFlightRequest,
           inFlight.cacheKey == compositionCacheKey,
           inFlight.generation == nleMultisourceCompositionGeneration,
           nleMultisourceCompositionTask != nil {
            let previousTargetFrame = inFlight.targetFrame
            inFlight.targetFrame = targetFrame
            inFlight.preservesExistingSpeechRanges =
                inFlight.preservesExistingSpeechRanges || preservesExistingSpeechRanges
            inFlight.startsPlaybackWhenReady =
                inFlight.startsPlaybackWhenReady || startsPlaybackWhenReady
            inFlight.preservingSelectionForEditingOnPlaybackStart =
                inFlight.preservingSelectionForEditingOnPlaybackStart
                || preservingSelectionForEditingOnPlaybackStart
            if inFlight.projectOpenTraceContext == nil {
                inFlight.projectOpenTraceContext = projectOpenTraceContext
            }
            nleMultisourceCompositionInFlightRequest = inFlight
            if inFlight.startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackGeneration = inFlight.generation
                pendingNLEMultisourcePlaybackPreservesSelection =
                    pendingNLEMultisourcePlaybackPreservesSelection
                    || inFlight.preservingSelectionForEditingOnPlaybackStart
            }
            logAutomation(
                "nle_multisource_composition_rebuild_request_coalesced",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "coalesced_into_reason": .string(inFlight.reason),
                    "generation": .int(inFlight.generation),
                    "clip_count": .int(clips.count),
                    "cache_key": .string(compositionCacheKey),
                    "previous_target_frame": .int(previousTargetFrame),
                    "target_frame": .int(targetFrame),
                    "starts_playback_when_ready": .bool(inFlight.startsPlaybackWhenReady),
                    "preserves_selection": .bool(inFlight.preservingSelectionForEditingOnPlaybackStart),
                    "preserves_existing_speech_ranges": .bool(inFlight.preservesExistingSpeechRanges),
                    "status": .string("pending")
                ], context: inFlight.projectOpenTraceContext)
            )
            return
        }

        nleMultisourceCompositionGeneration += 1
        let generation = nleMultisourceCompositionGeneration
        if startsPlaybackWhenReady {
            pendingNLEMultisourcePlaybackGeneration = generation
            pendingNLEMultisourcePlaybackPreservesSelection = preservingSelectionForEditingOnPlaybackStart
        } else {
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
        }
        let runtimeAssets = nleRuntimeAssetByClipID
        let runtimeSourceURLs = Dictionary(
            uniqueKeysWithValues: clips.compactMap { clip -> (String, URL)? in
                guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip) else { return nil }
                return (clip.id, sourceURL)
            }
        )
        let videoClips = clips.filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
        let timelineTrackCount = Set(
            videoClips.map { "\($0.timelineTrackType)|\($0.timelineTrackOrder)|\($0.timelineTrackID)" }
        ).count
        let startedAt = ProcessInfo.processInfo.systemUptime
        nleMultisourceCompositionTask?.cancel()
        nleMultisourceCompositionInFlightRequest = NLEMultisourceCompositionInFlightRequest(
            generation: generation,
            cacheKey: compositionCacheKey,
            reason: reason,
            targetFrame: targetFrame,
            preservesExistingSpeechRanges: preservesExistingSpeechRanges,
            startsPlaybackWhenReady: startsPlaybackWhenReady,
            preservingSelectionForEditingOnPlaybackStart: preservingSelectionForEditingOnPlaybackStart,
            projectOpenTraceContext: projectOpenTraceContext
        )
        beginNLEMultisourceWaveformPlaceholder(reason: reason, clipCount: clips.count)
        logAutomation(
            "nle_multisource_composition_rebuild_started",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "generation": .int(generation),
                "clip_count": .int(clips.count),
                "target_frame": .int(targetFrame),
                "status": .string("started")
            ], context: projectOpenTraceContext)
        )
        let detachedBuildInput = NLEMultisourceDetachedBuildInput(
            clips: clips,
            runtimeAssets: runtimeAssets,
            runtimeSourceURLs: runtimeSourceURLs,
            timelineFPS: timelineFPS
        )
        nleMultisourceCompositionTask = Task { [weak self] in
            do {
                // Keep every mutable-composition insertion and asset-track
                // load on an explicit detached executor. The outer task stays
                // MainActor-isolated for safe model ownership; cancellation is
                // forwarded to the detached builder.
                let detachedBuildTask = Task.detached(priority: .userInitiated) {
                    let compositionBuildStartedAt = ProcessInfo.processInfo.systemUptime
                    let composition = try await NLEMultisourceCompositionBuilder.build(
                        clips: detachedBuildInput.clips,
                        assetForClip: { clip in
                            if let asset = detachedBuildInput.runtimeAssets[clip.id] {
                                return asset
                            }
                            guard let sourceURL = clip.sourceURL else {
                                throw NLEMultisourceRuntimeAssetError.missingRuntimeAsset(clip.id)
                            }
                            return AVURLAsset(
                                url: detachedBuildInput.runtimeSourceURLs[clip.id] ?? sourceURL
                            )
                        },
                        timelineFPS: detachedBuildInput.timelineFPS
                    )
                    let duration = try await composition.load(.duration)
                    let compositionVideoTracks = try await composition.loadTracks(withMediaType: .video)
                    let compositionVideoSegmentCount = compositionVideoTracks.reduce(0) { count, track in
                        count + track.segments.count
                    }
                    return NLEMultisourceDetachedBuildProduct(
                        composition: composition,
                        duration: duration,
                        videoTrackCount: compositionVideoTracks.count,
                        videoSegmentCount: compositionVideoSegmentCount,
                        elapsedMilliseconds: nleMulticlipOperationElapsedMilliseconds(
                            since: compositionBuildStartedAt
                        )
                    )
                }
                let buildProduct = try await withTaskCancellationHandler {
                    try await detachedBuildTask.value
                } onCancel: {
                    detachedBuildTask.cancel()
                }
                let composition = buildProduct.composition
                let duration = buildProduct.duration
                let compositionVideoTrackCount = buildProduct.videoTrackCount
                let compositionVideoSegmentCount = buildProduct.videoSegmentCount
                let compositionBuildElapsedMS = buildProduct.elapsedMilliseconds
                await MainActor.run {
                    guard let self else { return }
                    guard self.nleMultisourceCompositionGeneration == generation else {
                        self.logAutomation(
                            "nle_multisource_composition_rebuild_stale",
                            fields: self.fieldsWithProjectOpenTrace([
                                "reason": .string(reason),
                                "generation": .int(generation),
                                "current_generation": .int(self.nleMultisourceCompositionGeneration),
                                "clip_count": .int(clips.count),
                                "status": .string("stale_result_ignored")
                            ], context: projectOpenTraceContext)
                        )
                        self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                        return
                    }
                    let request = self.nleMultisourceCompositionInFlightRequest?.generation == generation
                        ? self.nleMultisourceCompositionInFlightRequest
                        : nil
                    let completionReason = request?.reason ?? reason
                    let completionTargetFrame = request?.targetFrame ?? targetFrame
                    let completionStartsPlaybackWhenReady = request?.startsPlaybackWhenReady ?? startsPlaybackWhenReady
                    let completionPreservesExistingSpeechRanges =
                        request?.preservesExistingSpeechRanges ?? preservesExistingSpeechRanges
                    let completionProjectOpenTraceContext =
                        request?.projectOpenTraceContext ?? projectOpenTraceContext
                    let mainActorApplyStartedAt = ProcessInfo.processInfo.systemUptime
                    let playerApplyStartedAt = ProcessInfo.processInfo.systemUptime
                    self.prepareLoadedMediaPlayer(for: composition)
                    let playerApplyElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: playerApplyStartedAt
                    )
                    let waveformCacheKey = compositionCacheKey
                    let exportDisplayName = self.nleMultisourceExportDisplayName(clipCount: clips.count)
                    let exportSourceID = Self.nleMultisourceExportSourceID(
                        clips: clips,
                        generation: generation
                    )
                    self.loadedMediaRuntimeOverrides = LoadedMediaRuntimeOverrides(
                        exportSource: .runtimeAsset(
                            BurnedSubtitleVideoExportRuntimeAsset(
                                sourceID: exportSourceID,
                                displayName: exportDisplayName,
                                asset: composition
                            )
                        ),
                        waveformSourceID: "nle_multisource_composition",
                        waveformCacheKey: waveformCacheKey
                    )
                    if self.videoState.totalFrames <= 0, self.nleTimelineTotalFrames > 0 {
                        self.refreshNLETimelinePresentation(
                            focusFrame: completionTargetFrame,
                            sourceName: exportDisplayName,
                            resolution: clips.first?.sourceSize ?? self.videoState.resolution,
                            details: self.videoState.details,
                            sourceTimecode: self.videoState.sourceTimecode
                        )
                    }
                    let completionTotalFrames = max(self.videoState.totalFrames, self.nleTimelineTotalFrames)
                    let effectiveCompletionFrame = completionStartsPlaybackWhenReady
                        ? self.videoState.currentFrame
                        : completionTargetFrame
                    let clampedFrame = FrameClockSync.clampedFrame(
                        effectiveCompletionFrame,
                        totalFrames: completionTotalFrames
                    )
                    let seekStartedAt = ProcessInfo.processInfo.systemUptime
                    self.seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
                    let seekElapsedMS = nleMulticlipOperationElapsedMilliseconds(since: seekStartedAt)
                    let waveformReloadStartedAt = ProcessInfo.processInfo.systemUptime
                    self.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
                        reason: completionReason,
                        cacheKey: waveformCacheKey,
                        assetOverride: composition,
                        preservesExistingSpeechRanges: completionPreservesExistingSpeechRanges
                    )
                    let waveformReloadScheduleElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: waveformReloadStartedAt
                    )
                    if completionStartsPlaybackWhenReady, self.player != nil {
                        self.startPlaybackAfterNLEMultisourceRebuild(
                            preservingSelectionForEditing: self.pendingNLEMultisourcePlaybackPreservesSelection
                        )
                    }
                    self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                    self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                    self.nleMultisourceCompositionTask = nil
                    let mainActorApplyElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: mainActorApplyStartedAt
                    )
                    self.logAutomation(
                        "nle_multisource_composition_rebuild_completed",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(completionReason),
                            "generation": .int(generation),
                            "clip_count": .int(clips.count),
                            "timeline_track_count": .int(timelineTrackCount),
                            "composition_video_track_count": .int(compositionVideoTrackCount),
                            "composition_video_segment_count": .int(compositionVideoSegmentCount),
                            "target_frame": .int(clampedFrame),
                            "duration_sec": .double(duration.seconds),
                            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_build_elapsed_ms": .int(compositionBuildElapsedMS),
                            "main_actor_apply_elapsed_ms": .int(mainActorApplyElapsedMS),
                            "player_apply_elapsed_ms": .int(playerApplyElapsedMS),
                            "seek_apply_elapsed_ms": .int(seekElapsedMS),
                            "waveform_reload_schedule_elapsed_ms": .int(waveformReloadScheduleElapsedMS),
                            "is_player_ready": .bool(self.player != nil),
                            "item_status": .string(Self.nlePlayerItemStatus(self.player?.currentItem?.status)),
                            "starts_playback_when_ready": .bool(completionStartsPlaybackWhenReady),
                            "status": .string("ok")
                        ], context: completionProjectOpenTraceContext)
                    )
                    self.logNLEMultisourcePlayerReadyWhenAvailable(
                        generation: generation,
                        reason: completionReason,
                        clipCount: clips.count,
                        targetFrame: clampedFrame,
                        projectOpenTraceContext: completionProjectOpenTraceContext
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self,
                          self.nleMultisourceCompositionGeneration == generation else {
                        return
                    }
                    self.logAutomation(
                        "nle_multisource_composition_rebuild_failed",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(reason),
                            "generation": .int(generation),
                            "clip_count": .int(clips.count),
                            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "error": .string(error.localizedDescription),
                            "status": .string("error")
                        ], context: projectOpenTraceContext)
                    )
                    self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                    self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                    self.nleMultisourceCompositionTask = nil
                }
            }
        }
    }

    private func logNLEMultisourcePlayerReadyWhenAvailable(
        generation: Int,
        reason: String,
        clipCount: Int,
        targetFrame: Int,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) {
        guard let item = player?.currentItem else { return }

        func logReadiness(itemStatus: String, attempt: Int, status: String) {
            logAutomation(
                "nle_multisource_player_ready",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(player?.timeControlStatus)),
                    "reason_for_waiting": .string(player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(attempt),
                    "status": .string(status)
                ], context: projectOpenTraceContext)
            )
        }

        let initialStatus = Self.nlePlayerItemStatus(item.status)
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
                      self.nleMultisourceCompositionGeneration == generation,
                      self.player?.currentItem === item else {
                    return
                }
                let itemStatus = Self.nlePlayerItemStatus(item.status)
                if itemStatus != "unknown" {
                    self.logAutomation(
                        "nle_multisource_player_ready",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(reason),
                            "generation": .int(generation),
                            "clip_count": .int(clipCount),
                            "target_frame": .int(targetFrame),
                            "is_player_ready": .bool(self.player != nil),
                            "player_ready": .bool(itemStatus == "ready_to_play"),
                            "item_status": .string(itemStatus),
                            "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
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
                  self.nleMultisourceCompositionGeneration == generation,
                  self.player?.currentItem === item else {
                return
            }
            let itemStatus = Self.nlePlayerItemStatus(item.status)
            self.logAutomation(
                "nle_multisource_player_ready",
                fields: self.fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(self.player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
                    "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(10),
                    "status": .string("timeout")
                ], context: projectOpenTraceContext)
            )
        }
    }

    private func isNLEMultisourceCompositionReady(cacheKey: String) -> Bool {
        guard player != nil,
              loadedMediaRuntimeOverrides?.waveformSourceID == "nle_multisource_composition",
              loadedMediaRuntimeOverrides?.waveformCacheKey == cacheKey,
              case .runtimeAsset = loadedMediaRuntimeOverrides?.exportSource else {
            return false
        }
        return true
    }

    private func clearPendingNLEMultisourcePlaybackRequest(generation: Int) {
        guard pendingNLEMultisourcePlaybackGeneration == generation else { return }
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
    }

    private func clearNLEMultisourceCompositionInFlightRequest(generation: Int) {
        guard nleMultisourceCompositionInFlightRequest?.generation == generation else { return }
        nleMultisourceCompositionInFlightRequest = nil
    }

    private func startPlaybackAfterNLEMultisourceRebuild(preservingSelectionForEditing: Bool) {
        guard player != nil, !isPlaying else { return }
        let selectedBeforeToggle = selectedSubtitleID
        let scrubPreviewWasActive = activeTimelineScrubPreviewFrame != nil
        activeTimelineScrubPreviewFrame = nil
        if !preservingSelectionForEditing {
            selectedSubtitleID = nil
        }
        playbackEditingSessionSelectionFollowActive = preservingSelectionForEditing
        let postSTTStartup = isPostSTTPlaybackPublishThrottleActive
        playbackController.play(
            emitsStartupDiagnostic: !postSTTStartup,
            startsImmediately: postSTTStartup
        )
        setPlaybackActive(true)
        logAutomation(
            "video_playback_toggled",
            fields: [
                "is_playing": .bool(isPlaying),
                "playback_toggle_context": .string(
                    preservingSelectionForEditing ? "subtitle_editing" : "normal"
                ),
                "preserved_editing_session": .bool(preservingSelectionForEditing),
                "cleared_stale_scrub_preview": .bool(scrubPreviewWasActive),
                "selected_before_toggle_id": .string(selectedBeforeToggle?.uuidString ?? ""),
                "selected_after_toggle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "active_subtitle_sync_source": .string("PlaybackSubtitleSync"),
                "deferred_nle_player_rebuild": .bool(true)
            ]
        )
    }

    private func nleMultisourceExportDisplayName(clipCount: Int) -> String {
        let sourceName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return sourceName.isEmpty ? "\(clipCount) clips" : sourceName
    }

    nonisolated static func nleMultisourceWaveformCacheKey(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> String {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let clipSignature = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { lhs, rhs in
                if lhs.timelineTrackOrder == rhs.timelineTrackOrder {
                    if lhs.timelineStartFrame == rhs.timelineStartFrame {
                        return lhs.order < rhs.order
                    }
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.timelineTrackOrder < rhs.timelineTrackOrder
            }
            .map(Self.nleMultisourceWaveformCacheComponent)
            .joined(separator: "|")
        return [
            "nle",
            "v2",
            "timeline_fps=\(Self.cacheInteger(normalizedTimelineFPS, scale: 1_000))",
            clipSignature.isEmpty ? "empty" : clipSignature
        ].joined(separator: "|")
    }

    private nonisolated static func nleMultisourceWaveformCacheComponent(
        for clip: AISSProjectMappedClip
    ) -> String {
        [
            "id=\(Self.cacheEscaped(clip.id))",
            "kind=\(clip.kind.rawValue)",
            "track=\(Self.cacheEscaped(clip.timelineTrackID)):\(Self.cacheEscaped(clip.timelineTrackType)):\(clip.timelineTrackOrder)",
            "order=\(clip.order)",
            "timeline=\(clip.timelineStartFrame)-\(clip.timelineEndFrame)",
            "timeline_time_ms=\(Self.cacheInteger(clip.timelineStart, scale: 1_000))-\(Self.cacheInteger(clip.timelineEnd, scale: 1_000))",
            "source=\(clip.sourceStartFrame)-\(clip.sourceEndFrame)-\(clip.sourceMediaFrameCount)",
            "source_frame_count=\(clip.sourceFrameCount)",
            "source_time_ms=\(Self.cacheInteger(clip.sourceStart, scale: 1_000))-\(Self.cacheInteger(clip.sourceEnd, scale: 1_000))",
            "source_duration_ms=\(Self.cacheInteger(clip.sourceMediaDuration, scale: 1_000))",
            "source_fps=\(Self.cacheInteger(FrameClockSync.normalizeFPS(clip.fps), scale: 1_000))",
            "source_size=\(Self.cacheSizeComponent(clip.sourceSize))",
            "media=\(Self.cacheMediaIdentity(for: clip))"
        ].joined(separator: ";")
    }

    private nonisolated static func cacheMediaIdentity(for clip: AISSProjectMappedClip) -> String {
        guard let sourceURL = clip.sourceURL else {
            return [
                "nil",
                Self.cacheEscaped(clip.displayName),
                "\(clip.sourceMediaFrameCount)",
                "\(Self.cacheInteger(clip.sourceMediaDuration, scale: 1_000))"
            ].joined(separator: ":")
        }
        let fileURL = sourceURL.standardizedFileURL
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = Int((resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0).rounded())
        return [
            "file",
            Self.cacheEscaped(fileURL.path),
            "\(fileSize)",
            "\(modifiedAt)"
        ].joined(separator: ":")
    }

    private nonisolated static func cacheSizeComponent(_ size: CGSize?) -> String {
        guard let size else { return "nil" }
        return "\(Self.cacheInteger(Double(size.width), scale: 1))x\(Self.cacheInteger(Double(size.height), scale: 1))"
    }

    private nonisolated static func cacheInteger(_ value: Double, scale: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int((value * scale).rounded())
    }

    private nonisolated static func cacheEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "|", with: "%7C")
            .replacingOccurrences(of: ";", with: "%3B")
            .replacingOccurrences(of: ":", with: "%3A")
            .replacingOccurrences(of: "\n", with: "%0A")
    }

    private static func nleMultisourceExportSourceID(
        clips: [AISSProjectMappedClip],
        generation: Int
    ) -> String {
        let clipSignature = clips.map { clip in
            [
                clip.id,
                "\(clip.timelineStartFrame)-\(clip.timelineEndFrame)",
                "\(clip.sourceStartFrame)-\(clip.sourceEndFrame)",
                "\(clip.sourceMediaFrameCount)"
            ].joined(separator: ":")
        }
        .joined(separator: "|")
        return "nle_multisource_export:g\(generation):\(clipSignature)"
    }
}

private enum NLEMultisourceRuntimeAssetError: Error {
    case missingRuntimeAsset(String)
}

nonisolated func nleMulticlipOperationElapsedMilliseconds(since startedAt: TimeInterval) -> Int {
    max(0, Int(((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000).rounded()))
}

private extension ContentViewModel.NLELoadedMediaTimelineSource {
    var sourceURL: URL? {
        switch self {
        case .file(let url):
            return url
        case .photoLibrary(let identifier):
            // DEX-184: put the PHAsset localIdentifier in the URL *path* (after
            // `ph:///`, empty authority), never the authority/host, because iOS
            // 16+ case-folds URL hosts and the identifier is a case-sensitive
            // uppercase UUID (e.g. `C44AF739-.../L0/001`). `.alphanumerics`
            // percent-encodes the `/` and `-` so the whole opaque identifier
            // survives as one path token and round-trips byte-for-byte.
            let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
            return URL(string: "ph:///\(encoded)")
        }
    }
}
