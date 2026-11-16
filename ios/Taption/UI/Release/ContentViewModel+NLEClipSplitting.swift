import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    @discardableResult
    func splitNLEClip(
        _ clipID: String,
        atFrame splitFrame: Int,
        defersExpensiveMediaRefresh: Bool = false,
        allowsSubtitleAutoSnap: Bool = true,
        cutOrigin: TimelineCutBoundaryCandidate.Origin = .manual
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
        let retargetedTransitions = NLEClipTransitionEngineAdapter
            .retargetingTransitionsAfterSplit(
                originalClipID: result.originalClipID,
                rightClipID: result.rightClipID,
                transitions: editSnapshotBefore.nleClipTransitions
            )
        let retargetedDetails = NLEClipTransitionEngineAdapter
            .retargetingDetailsAfterSplit(
                originalClipID: result.originalClipID,
                rightClipID: result.rightClipID,
                details: editSnapshotBefore.nleClipTransitionDetails
            )
        guard let retargetedDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                retargetedDetails,
                matching: retargetedTransitions
            ) else {
            return false
        }
        cancelNLEClipTransitionDraftForTopologyMutation()
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        // The candidate store follows the drawn timeline; a split behind a
        // hidden clip is drawn earlier than its stored frame.
        if let candidateFrame = drawnCutCandidateFrame(forTimelineFrame: result.splitFrame) {
            timelineCutBoundaryCandidates = timelineCutBoundaryCandidates.merging(
                [TimelineCutBoundaryCandidate(
                    frame: candidateFrame,
                    kind: .exact,
                    origin: cutOrigin
                )],
                totalFrames: result.timelineTotalFrames
            )
        }
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        nleClipTransitions = retargetedTransitions
        nleClipTransitionDetailsByPair = retargetedDetailsByPair
        nleClipTransitionSubtitleAdjustmentByPair = Dictionary(
            NLEClipTransitionEngineAdapter.retargetingSubtitleAdjustmentsAfterSplit(
                originalClipID: result.originalClipID,
                rightClipID: result.rightClipID,
                adjustments:
                    editSnapshotBefore.nleClipTransitionSubtitleAdjustments
            ).map { ($0.pair, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        selectedNLEClipID = result.rightClipID
        let projectedSplitFrame = NLEClipTransitionEngineAdapter.projectedFrame(
            forCanonicalFrame: result.splitFrame,
            clipID: result.rightClipID,
            clips: result.clips,
            transitions: nleClipTransitions,
            detailsByPair: nleClipTransitionDetailsByPair
        ) ?? result.splitFrame
        let transitionProjection = NLEClipTransitionEngineAdapter.projection(
            clips: result.clips,
            transitions: nleClipTransitions,
            detailsByPair: nleClipTransitionDetailsByPair
        )
        // Speech ranges and subtitles are stored-domain and keep the stored
        // frame; the playhead, the composition and the strip are drawn
        // (FEAT-027), so everything that focuses or draws uses this one.
        let drawnSplitFrame = nleTimelineDisplay.displayFrame(
            forTimelineFrame: projectedSplitFrame
        )
        let speechRangeCountAfter = splitWaveformSpeechRanges(
            atTimelineFrame: projectedSplitFrame
        )
        let subtitleAlignment = allowsSubtitleAutoSnap
            ? snapSubtitleEdgesToNLEClipBoundary(
                atTimelineFrame: projectedSplitFrame
            )
            : .empty
        if !defersExpensiveMediaRefresh {
            registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
        }
        let preservesActivePlaybackPresentation = defersExpensiveMediaRefresh
            && (isPlaying || playbackController.isPlaying)
        if !preservesActivePlaybackPresentation {
            refreshNLETimelinePresentation(
                focusFrame: drawnSplitFrame,
                sourceName: result.clips.first(where: { $0.id == result.rightClipID })?.displayName ?? videoState.sourceName,
                resolution: videoState.resolution,
                details: videoState.details,
                sourceTimecode: videoState.sourceTimecode,
                cutCandidatesOverride: timelineCutBoundaryCandidates
            )
        }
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
                focusFrame: drawnSplitFrame,
                reason: "clip_split"
            )
        }
        // Build 663 regression: the new seam lands under the fixed-center
        // playhead, where its ✕ merge control used to swallow the very next
        // touch and undo the cut. Disarm just that seam for the policy grace
        // window; every other seam stays tappable.
        NLEClipCutBoundaryDeleteArmingStore.shared.noteCutCreated(
            seamFrame: drawnSplitFrame
        )
        logAutomation(
            "nle_clip_split",
            fields: [
                "clip_id": .string(result.originalClipID),
                "right_clip_id": .string(result.rightClipID),
                "split_frame": .int(result.splitFrame),
                "canonical_split_frame": .int(result.splitFrame),
                "projected_split_frame": .int(projectedSplitFrame),
                "drawn_split_frame": .int(drawnSplitFrame),
                "projection_delta_frames": .int(result.splitFrame - projectedSplitFrame),
                "clip_count_after": .int(nleTimelineClips.count),
                "transition_count_after": .int(nleClipTransitions.count),
                "timeline_total_frames": .int(transitionProjection.totalFrames),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(speechRangeCountAfter),
                "snapped_subtitle_edge_count": .int(subtitleAlignment.snappedEdgeCount),
                "merged_subtitle_count": .int(subtitleAlignment.mergedSubtitleCount),
                "closed_short_gap_count": .int(subtitleAlignment.closedGapCount),
                "subtitle_auto_snap_allowed": .bool(allowsSubtitleAutoSnap),
                "cut_origin": .string(cutOrigin.rawValue),
                "deferred_expensive_media_refresh": .bool(defersExpensiveMediaRefresh),
                "active_playback_presentation_preserved": .bool(preservesActivePlaybackPresentation),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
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
