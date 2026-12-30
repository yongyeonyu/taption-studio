import Foundation
import TaptionCoreEngine
extension ContentViewModel {
    @discardableResult
    func replaceNLETimeline(
        with clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        primaryFPS: Double? = nil,
        transitions: [NLEClipTransition] = [],
        transitionDetails: [NLEClipTransitionDetails] = [],
        fillerState: TaptionTimelineFillerState = .empty,
        clipLinks: NLEClipLinks = .init(),
        preservesExistingSpeechRanges: Bool = false
    ) -> Bool {
        guard let transitionDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(transitionDetails, matching: transitions) else {
            logAutomation(
                "nle_timeline_replace_refused",
                fields: [
                    "reason": .string("invalid_transition_details"),
                    "transition_count": .int(transitions.count),
                    "transition_detail_count": .int(transitionDetails.count),
                    "status": .string("refused")
                ]
            )
            return false
        }
        if let primaryFPS {
            nleTimelinePrimaryFPS = FrameClockSync.normalizeFPS(primaryFPS)
        }
        reconcileNLERuntimeAssets(previousClips: nleTimelineClips, updatedClips: clips)
        nleClipTransitionSubtitleAdjustmentByPair = [:]
        timelineFillerState = fillerState
        self.clipLinks = clipLinks
        nleTimelineClips = clips
        nleClipTransitionDetailsByPair = transitionDetailsByPair
        nleClipTransitions = NLEClipTransitionEngineAdapter.projection(
            clips: clips,
            transitions: transitions,
            detailsByPair: nleClipTransitionDetailsByPair
        ).retainedTransitions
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
            scheduleNLEMultisourcePlayerRebuild(
                reason: "project_metadata",
                preservesExistingSpeechRanges: preservesExistingSpeechRanges,
                projectOpenTraceContext: currentProjectOpenTraceContext(),
                // Direct preparation declined this timeline. A cold project
                // still needs a player when its spine contains only one clip.
                forcesProjectComposition: true
            )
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
        return true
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
        nleClipTransitionSubtitleAdjustmentByPair = [:]
        timelineFillerState = .empty
        clipLinks = .init()
        nleTimelineClips = []
        nleClipTransitions = []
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
