import Foundation

extension ContentViewModel {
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
        // The seam is a stored frame; the candidate store follows the drawn
        // timeline (FEAT-027). A join never moves a hole, so the display built
        // from the joined clips maps the seam the same way.
        if let seamFrame = previousClips.first(where: { $0.id == result.leftClipID })
            .map({ nleTimelineDisplay.displayFrame(forTimelineFrame: $0.timelineEndFrame) }) {
            timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
                candidates: timelineCutBoundaryCandidates.candidates.filter {
                    $0.frame != seamFrame
                },
                totalFrames: result.timelineTotalFrames
            )
            refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        }
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        self.selectedNLEClipID = result.keptClipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = drawnNLEFocusFrame(
            withinStoredStart: result.timelineStartFrame,
            storedEnd: result.timelineEndFrame
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.keptClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode,
            cutCandidatesOverride: timelineCutBoundaryCandidates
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
        // `frame` is a drawn frame; the planner compares stored clip edges
        // (FEAT-027). Hidden clips are left out so a seam the strip does not
        // show can never be the one that is healed.
        let storedFrame = nleTimelineDisplay.timelineFrame(forDisplayFrame: frame)
        guard let target = NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
            atFrame: storedFrame,
            toleranceFrames: toleranceFrames,
            in: nleTimelineClips.filter { !$0.isDeleted },
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            // Owner (07-18, log 00:59): distinguish "no boundary in reach"
            // from "boundary exists but is not heal-joinable" (independent
            // import seam / source gap) — the log previously collapsed both
            // into one reason, and the user saw a silent no-op.
            // Review B8: a "boundary" is a SEAM (some clip ends exactly
            // where another starts) — outer edges / gap edges / frame 0 are
            // not seams, and counting them fired the not-joinable toast on
            // single-clip timelines and at the timeline start.
            // Drawn clips against the drawn frame: a seam is what the strip shows.
            let videoClips = nleTimelineDrawnClips
                .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            let clipStartFrames = Set(videoClips.map { $0.timelineStartFrame })
            let seamFrames = Set(
                videoClips.map { $0.timelineEndFrame }.filter { clipStartFrames.contains($0) }
            )
            let nearestBoundary = seamFrames.min { abs($0 - frame) < abs($1 - frame) }
            let nearestDistance = nearestBoundary.map { abs($0 - frame) }
            let boundaryInReach = (nearestDistance ?? Int.max) <= max(0, toleranceFrames)
            let blockReason = boundaryInReach
                ? "non_joinable_boundary"
                : "no_boundary_in_tolerance"
            if boundaryInReach {
                statusMessage = AppUIStrings.clipBoundaryNotJoinableMessage
            }
            logAutomation(
                "nle_clip_boundary_join_ignored",
                fields: [
                    "source": .string(source),
                    "playhead_frame": .int(frame),
                    "tolerance_frames": .int(max(0, toleranceFrames)),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "ignore_reason": .string("no_joinable_cut_boundary_near_playhead"),
                    "join_block_reason": .string(blockReason),
                    "nearest_boundary_frame": .int(nearestBoundary ?? -1),
                    "nearest_boundary_distance_frames": .int(nearestDistance ?? -1),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_boundary_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        selectedNLEClipID = target.selectedClipID
        let didJoin = joinSelectedNLEClip(target.joinDirection)
        // Build 663 instrumentation: read on the NEXT device run whether the
        // join came from a clear tap and how long after the cut it fired.
        let armingStore = NLEClipCutBoundaryDeleteArmingStore.shared
        let activation = armingStore.consumeActivationRecord()
        let millisecondsSinceCut = NLEClipCutBoundaryDeleteArmingPolicy
            .millisecondsSinceCut(
                lastCreatedAt: armingStore.lastCreatedAt,
                now: ProcessInfo.processInfo.systemUptime
            )
        logAutomation(
            didJoin ? "nle_clip_boundary_joined" : "nle_clip_boundary_join_ignored",
            fields: [
                "source": .string(source),
                "activation_gesture": .string(
                    (activation?.gesture
                        ?? NLEClipCutBoundaryDeleteArmingPolicy
                            .ActivationGesture.unknown).rawValue
                ),
                "activation_travel_points": .double(activation?.travelPoints ?? -1),
                "activation_ms_since_cut": .int(
                    activation?.millisecondsSinceCut ?? millisecondsSinceCut
                ),
                "post_cut_grace_seam_frame": .int(
                    armingStore.lastCreatedSeamFrame ?? -1
                ),
                "post_cut_grace_active": .bool(
                    !armingStore.isDeleteArmed(
                        seamFrame: nleTimelineDisplay.displayFrame(
                            forTimelineFrame: target.boundaryFrame
                        )
                    )
                ),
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

}
