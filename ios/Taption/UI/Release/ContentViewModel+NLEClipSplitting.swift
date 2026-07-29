import Foundation

extension ContentViewModel {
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
        // Build 663 regression: the new seam lands under the fixed-center
        // playhead, where its ✕ merge control used to swallow the very next
        // touch and undo the cut. Disarm just that seam for the policy grace
        // window; every other seam stays tappable.
        NLEClipCutBoundaryDeleteArmingStore.shared.noteCutCreated(
            seamFrame: result.splitFrame
        )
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
