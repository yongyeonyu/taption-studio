import TaptionCoreEngine
import Foundation

extension ContentViewModel {
    @discardableResult
    func moveSelectedNLEClip(_ direction: NLEMulticlipTimelinePlanner.ClipMoveDirection) -> Bool {
        guard let selectedNLEClipID else {
            logNLEClipMoveIgnored(
                clipID: "",
                direction: "\(direction)",
                targetIndex: nil,
                startedAt: ProcessInfo.processInfo.systemUptime
            )
            return false
        }
        return applyNLEClipMove(
            clipID: selectedNLEClipID,
            command: .move(clipID: selectedNLEClipID, direction: direction),
            requestedDirection: "\(direction)",
            requestedTargetIndex: nil
        )
    }

    /// Direct drag/drop entry point. The dragged clip need not already be
    /// selected; selection, subtitle/speech remap, undo registration and the
    /// player rebuild all land in this single release commit.
    @discardableResult
    func moveNLEClip(_ clipID: String, toSameTrackIndex targetIndex: Int) -> Bool {
        applyNLEClipMove(
            clipID: clipID,
            command: .moveToIndex(clipID: clipID, sameTrackIndex: targetIndex),
            requestedDirection: "drop",
            requestedTargetIndex: targetIndex
        )
    }

    private func applyNLEClipMove(
        clipID: String,
        command: NLESingleVideoTrackEditor.Command,
        requestedDirection: String,
        requestedTargetIndex: Int?
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        // FEAT-027: the engine refuses to reorder a timeline with holes, and the
        // strip's indices count drawn clips anyway. With hidden clips the move
        // runs on the drawn timeline and is mapped back around the holes; it is
        // refused when the result would not draw exactly as it was moved.
        let storedClipsBefore = nleTimelineClips
        let hasHiddenClip = storedClipsBefore.contains(where: \.isDeleted)
        guard case let .success(.moved(result)) = NLESingleVideoTrackEditor.apply(
                command,
                to: hasHiddenClip ? nleTimelineDrawnClips : storedClipsBefore,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logNLEClipMoveIgnored(
                clipID: clipID,
                direction: requestedDirection,
                targetIndex: requestedTargetIndex,
                startedAt: operationStartedAt
            )
            return false
        }
        guard let movedStoredClips = hasHiddenClip
                ? ContentViewModel.nleStoredClipsAfterDrawnMove(
                    movedDrawnClips: result.clips,
                    storedClips: storedClipsBefore,
                    display: nleTimelineDisplay,
                    fps: nleTimelinePrimaryFPS, owners: clipLinks.trims
                )
                : result.clips else {
            // The engine could move the drawn clips, but the result cannot be
            // stored around the hidden clip; say why instead of failing silently.
            statusMessage = AppUIStrings.clipMoveBlockedByHiddenClipMessage
            logNLEClipMoveIgnored(
                clipID: clipID,
                direction: requestedDirection,
                targetIndex: requestedTargetIndex,
                startedAt: operationStartedAt
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: movedStoredClips)
        nleTimelineClips = movedStoredClips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: movedStoredClips
        )
        // Same source-anchored re-derivation as the trim path: a reordered clip
        // carries the subtitles covering its source content to its new timeline
        // position (previously only speech ranges were remapped, leaving the
        // subtitle track stale after a move).
        let subtitleCountBeforeMoveSync = subtitles.count
        subtitles = linkedCaptionsAfterMove(from: editSnapshotBefore, rows: subtitlesBefore)
        logNLESubtitleMutation(reason: "clip_move_sync", before: subtitleCountBeforeMoveSync)
        self.selectedNLEClipID = result.movedClipID
        // Pass the pre-move subtitles so undo restores them alongside the clips.
        registerNLETimelineEdit(
            before: editSnapshotBefore, beforeSubtitles: subtitlesBefore, linkedEdit: .reorder)
        refreshNLETimelineUnsavedChanges()
        // Drawn in both paths: with hidden clips the engine moved drawn clips,
        // and without them the two timelines are the same.
        let focusedFrame = result.timelineStartFrame
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: movedStoredClips.first(where: { $0.id == result.movedClipID })?.displayName ?? videoState.sourceName,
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
                "direction": .string("\(result.direction)"),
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

    private func logNLEClipMoveIgnored(
        clipID: String,
        direction: String,
        targetIndex: Int?,
        startedAt: TimeInterval
    ) {
        var fields: [String: AutomationLogValue] = [
            "clip_id": .string(clipID),
            "direction": .string(direction),
            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
            "clip_move_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
            "status": .string("unavailable")
        ]
        if let targetIndex {
            fields["to_index"] = .int(targetIndex)
        }
        logAutomation("nle_clip_move_ignored", fields: fields)
    }

    /// Stored clips for a move that the engine performed on the drawn timeline.
    ///
    /// `storedClips(fromDrawn:tombstones:)` keeps every hole at its drawn
    /// position, which is only a valid stored timeline when no moved clip ends
    /// up straddling one. The result is therefore projected again and must draw
    /// exactly as the engine laid it out, with the same holes and no clip lost;
    /// otherwise the move is refused rather than written with overlapping
    /// footage.
    nonisolated static func nleStoredClipsAfterDrawnMove(
        movedDrawnClips: [AISSProjectMappedClip],
        storedClips: [AISSProjectMappedClip],
        display: NLETimelineDisplay,
        fps: Double,
        owners: [String: String] = [:]
    ) -> [AISSProjectMappedClip]? {
        if !display.trimClock(in: storedClips).isIdentity {
            // Keep genuine hidden slots protected while moving retained
            // handles with the clip that was shortened.
            let ordered = storedClips.filter(\.isVideoTimelineClip).sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            var visible = movedDrawnClips.filter(\.isVideoTimelineClip)
                .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes).makeIterator()
            let ids = ordered.compactMap { $0.isDeleted ? $0.id : visible.next()?.id }
            guard let plan = NLEClipReorderPreviewLayoutPlan(clips: storedClips, timelineFPS: fps, owners: owners),
                  let result = plan.reorderedClips(orderedClipIDs: ids) else { return nil }
            let updated = NLETimelineDisplay(clips: result, fps: fps)
            let drawn = updated.projectedClips(result)
            guard drawn.count == movedDrawnClips.count, zip(drawn, movedDrawnClips).allSatisfy({
                $0.id == $1.id && $0.timelineStartFrame == $1.timelineStartFrame &&
                $0.timelineEndFrame == $1.timelineEndFrame
            }) else { return nil }
            return result
        }
        let restored = display.storedClips(
            fromDrawn: movedDrawnClips,
            tombstones: storedClips.filter(\.isDeleted)
        )
        guard restored.count == storedClips.count else { return nil }
        let restoredDisplay = NLETimelineDisplay(clips: restored, fps: fps)
        guard restoredDisplay.deletedFrameRanges == display.deletedFrameRanges else {
            return nil
        }
        let reprojected = restoredDisplay.projectedClips(restored)
        guard reprojected.count == movedDrawnClips.count else { return nil }
        let movedByID = Dictionary(
            movedDrawnClips.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for clip in reprojected {
            guard let moved = movedByID[clip.id],
                  moved.timelineStartFrame == clip.timelineStartFrame,
                  moved.timelineEndFrame == clip.timelineEndFrame else {
                return nil
            }
        }
        return restored
    }
}
