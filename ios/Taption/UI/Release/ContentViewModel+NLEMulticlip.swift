import AVFoundation
import Foundation
import Photos

struct NLEClipDeletionTargetResolution {
    let clip: AISSProjectMappedClip?
    let playheadSyncedClipID: String?
    let resolution: String
}

struct NLETimelineDeletionTiming {
    let start: TimeInterval
    let end: TimeInterval
    let duration: TimeInterval
}

struct NLETimelineGapCleanupResult {
    let removedRealSubtitleCount: Int
    let shiftedSubtitleCount: Int
    let removedSpeechRangeCount: Int
    let shiftedSpeechRangeCount: Int
}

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
              case let .success(.deleted(result)) = NLESingleVideoTrackEditor.apply(
                .delete(clipID: targetClipID),
                to: nleTimelineClips,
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
        // Owner O1: re-derive the canvas from the remaining highest clip.
        recomputeAutoCanvasResolution(source: "clip_delete", postsStatus: true)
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
        guard case let .success(.cutAdded(result)) = NLESingleVideoTrackEditor.apply(
            .addCut(clipID: clipID, timelineFrame: splitFrame, minimumSideFrames: 1),
            to: nleTimelineClips,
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
            // rev430 pure clip split: inserting a cut boundary does not change any
            // source sample, the timeline duration or the playback output, so keep the
            // current player/`currentItem` asset, the resident waveform peaks/cache and
            // any in-flight waveform load exactly — no AVComposition/player rebuild, no
            // waveform reload, no re-decode. The exact seek to the cut still runs, and
            // a change that is NOT a proven-pure split falls back to the full rebuild.
            finalizeNLEClipSplitMedia(
                previousClips: previousClips,
                updatedClips: result.clips,
                focusFrame: result.splitFrame,
                reason: "clip_split"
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
        // A batch of pure same-source splits inserts cut boundaries only, so the media
        // output stays byte-identical. Keep exactly one undo registration and one
        // persistence, and route media finalize through the rev430 zero-rebuild path
        // (which fails closed to a single composition rebuild for any non-pure or
        // multi-source change). The finalize outcome drives the batch log so it
        // reports whether a composition rebuild was actually requested.
        var mediaOutcome: NLEClipSplitMediaOutcome?
        if didChange {
            registerNLETimelineEdit(before: snapshot, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
            mediaOutcome = finalizeNLEClipSplitMedia(
                previousClips: snapshot.nleTimelineClips,
                updatedClips: nleTimelineClips,
                focusFrame: focusFrame,
                reason: "clip_analysis_batch_completed"
            )
        }
        let compositionRebuildRequested = didChange && !(mediaOutcome?.tookZeroRebuildRoute ?? false)
        logAutomation(
            "clip_analysis_edit_batch_completed",
            fields: [
                "clip_count_after": .int(nleTimelineClips.count),
                "subtitle_count_after": .int(subtitles.count),
                "single_composition_rebuild_requested": .bool(compositionRebuildRequested),
                "composition_rebuild_requested": .bool(compositionRebuildRequested),
                "media_output_unchanged": .bool(mediaOutcome?.mediaOutputUnchanged ?? true),
                "single_loaded_source_identity": .bool(mediaOutcome?.singleLoadedSourceIdentity ?? false),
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
        // 이후 자막 스냅해서 정렬"): a subtitle edge within ~3.0s of a new cut snaps
        // onto it so the previous subtitle ends AT the cut and the next starts AT it.
        let magnetThreshold = SubtitleBoundarySnapping.snapThresholdFrames(
            fps: fps,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        let snapThreshold = max(
            magnetThreshold,
            max(1, FrameClockSync.frame(for: 3.0, fps: fps, mode: .ceil))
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

}
