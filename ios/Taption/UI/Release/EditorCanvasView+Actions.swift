import SwiftUI
import UIKit

extension EditorCanvasView {
    func selectSubtitleFromEditor(_ segmentID: UUID) {
        // Owner (07-18, 355): a programmatic playback-stop restore routes its
        // row selection through here via the text-focus change. When the pending
        // restore matches this row, preserve the committed stop frame instead of
        // seeking to the segment start (programmatic-vs-user selection).
        let restore = programmaticCaretRestoreSelection
        let isProgrammaticRestore = restore?.segmentID == segmentID
        if isProgrammaticRestore {
            programmaticCaretRestoreSelection = nil
        }
        logEditorInteractionTrace(
            action: "subtitle_select_from_editor",
            phase: isProgrammaticRestore ? "programmatic_restore_preserves_frame" : "requested",
            source: "subtitle_editor",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "programmatic_playback_restore": .bool(isProgrammaticRestore),
                "preserved_committed_frame": .int(
                    isProgrammaticRestore ? (restore?.committedFrame ?? -1) : -1
                )
            ]
        )
        cancelVoiceInputPanels()
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .editorSelection
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = "editor-select:\(segmentID.uuidString):\(UUID().uuidString)"
        // A user selection seeks to the segment start (preferredFrame nil); a
        // programmatic stop restore keeps the committed frame it stopped on.
        onSelectSubtitleWithPlayhead(
            segmentID,
            isProgrammaticRestore ? restore?.committedFrame : nil
        )
    }

    func clearTimelineNavigationFocusForPlaybackIfNeeded(
        willStartPlayback: Bool,
        source: String
    ) {
        guard willStartPlayback,
              let staleFocusFrame = timelineNavigationFocusFrame else {
            return
        }
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        timelineSelectionFocusToken = nil
        logEditorInteractionTrace(
            action: "timeline_navigation_focus",
            phase: "cleared_for_playback",
            source: source,
            fields: [
                "stale_focus_frame": .int(staleFocusFrame),
                "current_frame": .int(videoState.currentFrame)
            ],
            flush: true
        )
    }

    func clearTimelineNavigationFocusAfterCommittedScrub(
        committedFrame: Int,
        expectedSource: SubtitleEditorScrollFollowSource,
        source: String
    ) {
        guard timelineNavigationFocusFrame == committedFrame,
              subtitleEditorScrollFollowSource == expectedSource else {
            return
        }
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        logEditorInteractionTrace(
            action: "timeline_navigation_focus",
            phase: "cleared_after_committed_scrub",
            source: source,
            fields: [
                "committed_frame": .int(committedFrame),
                "current_frame": .int(videoState.currentFrame),
                "previous_scroll_follow_source": .string("\(expectedSource)")
            ],
            flush: true
        )
    }

    func clearTimelineNavigationFocusForEditingExit(
        reason: String,
        source: String
    ) {
        let previousFocusFrame = timelineNavigationFocusFrame
        let hadSelectionFocusToken = timelineSelectionFocusToken != nil
        let previousScrollFollowSource = subtitleEditorScrollFollowSource
        guard previousFocusFrame != nil
            || hadSelectionFocusToken
            || previousScrollFollowSource != .none else {
            return
        }
        timelineNavigationFocusFrame = nil
        timelineSelectionFocusToken = nil
        subtitleEditorScrollFollowSource = .none
        logEditorInteractionTrace(
            action: "timeline_navigation_focus",
            phase: "cleared_for_editing_exit",
            source: source,
            fields: [
                "reason": .string(reason),
                "stale_focus_frame": .int(previousFocusFrame ?? -1),
                "had_selection_focus_token": .bool(hadSelectionFocusToken),
                "previous_scroll_follow_source": .string("\(previousScrollFollowSource)"),
                "current_frame": .int(videoState.currentFrame)
            ],
            flush: true
        )
    }

    func handleTimelineUserNavigationStarted() {
        let _ = logKeyboardLifecycleFunction()
        handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: true)
    }

    func handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: Bool) {
        let _ = logKeyboardLifecycleFunction()
        onPrepareTimelineNavigationMemorySnapshot()
        if playbackClockIsPlaying {
            onPausePlaybackForTimelineInteraction()
        }
        let pendingTransferID = textInputNavigationController.pendingSubtitleEditorTransferTargetID
        let timelineEditingSegmentID = editingTimelineSubtitleID
            ?? textInputNavigationController.keyboardNavigationCurrentSegmentID(fallback: selectedSubtitleID)
        let hasConcreteTimelineInlineEditingContext: Bool
        let shouldPreserveTimelineInlineEditing: Bool
        if let timelineEditingSegmentID {
            hasConcreteTimelineInlineEditingContext =
                editingTimelineSubtitleID == timelineEditingSegmentID
                || isTimelineSubtitleTextFocused
                || textInputNavigationController.hasActiveTextInputRegistration(
                    mode: .timeline,
                    segmentID: timelineEditingSegmentID
                )
            // A retained hidden text field or a stale resign shield is not an
            // editing session. Treating either as one lets ordinary up/down
            // subtitle navigation transfer first responder away from the
            // global hardware-keyboard shortcut responder.
            shouldPreserveTimelineInlineEditing = hasConcreteTimelineInlineEditingContext
        } else {
            hasConcreteTimelineInlineEditingContext = false
            shouldPreserveTimelineInlineEditing = false
        }
        logEditorInteractionTrace(
            action: "timeline_user_navigation",
            phase: "began",
            source: "timeline",
            fields: [
                "cancels_pending_text_editing_transfer": .bool(cancelsPendingTextEditingTransfer),
                "cancelled_pending_transfer_id": .string(pendingTransferID?.uuidString ?? ""),
                "has_concrete_timeline_inline_editing_context": .bool(
                    hasConcreteTimelineInlineEditingContext
                ),
                "keyboard_retention_only_context_ignored": .bool(
                    !hasConcreteTimelineInlineEditingContext
                    && textInputNavigationController.isKeyboardRetentionActive
                )
            ]
        )
        // IMPORTANT!! Once a concrete inline edit session is identified,
        // every timeline gesture keeps its focus handoff suppressed until the
        // gesture's committed frame is synchronized. This must not depend on
        // whether the caller also cancels a pending transfer: edit-mode drags
        // deliberately pass `false` and previously fell through to a transient
        // row remount that could switch the editor back to normal mode.
        if shouldPreserveTimelineInlineEditing {
            suppressTimelineInlineTextFocusDuringUserNavigation = true
        }
        if textInputNavigationController.isBoundaryDragKeyboardPreservationActive {
            timelineSelectionFocusToken = nil
            timelineSelectionFollowBehavior = .center
            timelineNavigationFocusFrame = nil
            subtitleEditorScrollFollowSource = .none
            logEditorInteractionTrace(
                action: "timeline_user_navigation",
                phase: "timeline_user_navigation_boundary_guard",
                source: "timeline",
                fields: [
                    "cancels_pending_text_editing_transfer": .bool(cancelsPendingTextEditingTransfer),
                    "cancelled_pending_transfer_id": .string(pendingTransferID?.uuidString ?? ""),
                    "timeline_editing_segment_id": .string(timelineEditingSegmentID?.uuidString ?? ""),
                    "should_preserve_timeline_inline_editing": .bool(shouldPreserveTimelineInlineEditing),
                    "boundary_drag_keyboard_preservation_active": .bool(true),
                    "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                    "will_cancel_deferred_focus": .bool(false),
                    "will_release_transient_state": .bool(false),
                    "will_cancel_pending_transfer": .bool(false)
                ],
                flush: true
            )
            onPausePlaybackForTimelineInteraction()
            return
        }
        if !shouldPreserveTimelineInlineEditing {
            timelineSelectionFocusToken = nil
            timelineSelectionFollowBehavior = .center
            timelineNavigationFocusFrame = nil
            subtitleEditorScrollFollowSource = .none
        }
        if cancelsPendingTextEditingTransfer {
            suppressTextEditingTransferForTimelineNavigationUntil = ProcessInfo.processInfo.systemUptime + 0.9
            cancelDeferredSubtitleEditTextFocus()
            if !shouldPreserveTimelineInlineEditing {
                releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
                    reason: "timeline_user_navigation_started",
                    source: "timeline"
                )
            }
            textInputNavigationController.cancelPendingSubtitleEditorTransfer(
                preservingKeyboardFor: shouldPreserveTimelineInlineEditing ? timelineEditingSegmentID : nil
            )
        }
        onPausePlaybackForTimelineInteraction()
    }

    func beginSubtitleBoundaryDragFromTimeline(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    ) {
        let _ = logKeyboardLifecycleFunction()
        let previousFocusFrame = timelineNavigationFocusFrame
        let hadTimelineTextEditingOrFocus =
            editingTimelineSubtitleID != nil
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasActiveTextInputRegistration(
                mode: .timeline,
                segmentID: segmentID
            )
            || textInputNavigationController.hasAnyActiveTextInputRegistration
        if hadTimelineTextEditingOrFocus {
            textInputNavigationController.beginBoundaryDragKeyboardPreservation(
                segmentID: segmentID,
                edge: edge.rawValue,
                behavior: behavior.rawValue
            )
        }
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        logEditorInteractionTrace(
            action: "subtitle_boundary_drag",
            phase: "began_state_isolated",
            source: "timeline_boundary_drag",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "previous_navigation_focus_frame": .int(previousFocusFrame ?? -1),
                "current_frame": .int(videoState.currentFrame),
                "boundary_preservation_started_before_navigation": .bool(hadTimelineTextEditingOrFocus),
                "skipped_transient_release_for_boundary_drag": .bool(hadTimelineTextEditingOrFocus),
                "had_timeline_text_editing_or_focus": .bool(hadTimelineTextEditingOrFocus),
                "started_boundary_keyboard_preservation": .bool(hadTimelineTextEditingOrFocus),
                "boundary_drag_keyboard_preservation_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "is_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "active_handle_edge": .string(edge.rawValue),
                "keyboard_preservation_reason": .string(
                    hadTimelineTextEditingOrFocus ? "boundary_drag_active" : ""
                ),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(
                    textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                )
            ],
            flush: true
        )
        onBeginSubtitleBoundaryDrag(segmentID, edge, behavior)
    }

    func finishSubtitleBoundaryDragFromTimeline(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    ) {
        let _ = logKeyboardLifecycleFunction()
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        let hadBoundaryDragKeyboardPreservation =
            textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        logEditorInteractionTrace(
            action: "subtitle_boundary_drag",
            phase: "finished_state_isolated",
            source: "timeline_boundary_drag",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "target_frame": .int(targetFrame),
                "current_frame": .int(videoState.currentFrame),
                "boundary_drag_keyboard_preservation_active": .bool(
                    hadBoundaryDragKeyboardPreservation
                ),
                "is_boundary_drag_active": .bool(
                    hadBoundaryDragKeyboardPreservation
                ),
                "active_handle_edge": .string(edge.rawValue),
                "keyboard_preservation_reason": .string(
                    hadBoundaryDragKeyboardPreservation ? "boundary_drag_active" : ""
                ),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(
                    textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                )
            ],
            flush: true
        )
        if hadBoundaryDragKeyboardPreservation {
            textInputNavigationController.endBoundaryDragKeyboardPreservation(segmentID: segmentID)
        }
        onFinishSubtitleBoundaryDrag(segmentID, edge, behavior, targetFrame)
    }

    func applySubtitleSegmentUXCommitPlanFromTimeline(
        _ plan: SubtitleSegmentUXCommitPlan,
        edge: SubtitleBoundaryEdge
    ) {
        switch plan {
        case let .requestOverwriteConfirmation(proposal, _, _):
            requestSubtitleMergeProposal(proposal)
        case .unchanged, .applyMove:
            onApplySubtitleSegmentUXCommitPlan(plan, edge)
        }
    }

    func cancelSubtitleBoundaryDragFromTimeline() {
        let _ = logKeyboardLifecycleFunction()
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        let hadBoundaryDragKeyboardPreservation =
            textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        logEditorInteractionTrace(
            action: "subtitle_boundary_drag",
            phase: "cancelled_state_isolated",
            source: "timeline_boundary_drag",
            fields: [
                "boundary_drag_keyboard_preservation_active": .bool(hadBoundaryDragKeyboardPreservation),
                "is_boundary_drag_active": .bool(hadBoundaryDragKeyboardPreservation),
                "keyboard_preservation_reason": .string(
                    hadBoundaryDragKeyboardPreservation ? "boundary_drag_active" : ""
                ),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(
                    textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                )
            ],
            flush: true
        )
        if hadBoundaryDragKeyboardPreservation {
            textInputNavigationController.endBoundaryDragKeyboardPreservation(segmentID: nil)
        }
        onCancelSubtitleBoundaryDrag()
    }

    func updateTrackpadSliceVisualOffset(_ offsetY: CGFloat) {
        let nextOffsetY = offsetY
        let nextIsActive = nextOffsetY != 0
        guard nextOffsetY != trackpadSliceVisualOffsetY ||
                isPlayheadSliceDragActive != nextIsActive ||
                isPlayheadMovementVisualActive != nextIsActive else {
            return
        }
        if nextOffsetY != 0, trackpadSliceVisualOffsetY == 0 {
            handleTimelineUserNavigationStarted()
            onPausePlaybackForTimelineInteraction()
        }
        // The terminal detented offset is authoritative. Keeping every action
        // crossed during the gesture made a return to the common center commit
        // an earlier split/delete even though the visible beans were neutral.
        trackpadSliceGestureActions = SubtitleSegmentSliceGesture.trackpadAction(
            offsetY: nextOffsetY
        ).map { [$0] } ?? []
        var fields: [String: AutomationLogValue] = [
            "offset_y": .double(Double(nextOffsetY)),
            "touch_window_kind": .string("two_finger_slice"),
            "slice_gesture_actions": .string(trackpadSliceGestureActions.map(\.rawValue).joined(separator: ","))
        ]
        if Self.isTrackpadTwoFingerSliceReplayContextActive {
            fields["touch_replay_source"] = .string("xcui_internal_two_finger_slice_replay")
        } else if Self.isTrackpadPhysicalUITouchContextActive {
            fields["touch_event_source"] = .string("ui_touch")
            fields["touch_surface_event_path"] = .string("physical_uikit_callback")
        }
        logEditorInteractionTrace(
            action: "trackpad_two_finger_slice_visual",
            phase: nextOffsetY == 0 ? "ended" : "changed",
            source: "timeline_trackpad",
            fields: fields,
            flush: nextOffsetY == 0
        )
        trackpadSliceVisualOffsetY = nextOffsetY

        isPlayheadSliceDragActive = nextIsActive
        isPlayheadMovementVisualActive = nextIsActive
    }

    func cancelPendingSliceDraftInteractions() {
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingPlayheadSliceAction = nil
        trackpadSliceGestureActions = []
        trackpadSliceVisualOffsetY = 0
        isPlayheadSliceDragActive = false
        isPlayheadMovementVisualActive = false
    }

    func activateClipSliceEditTarget(source: String) {
        setTimelineSliceEditTarget(.clip, source: source, playheadFrame: nil)
    }

    func focusClipSliceEditTarget(playheadFrame: Int? = nil, source: String) {
        focusClipSliceEditTarget(playheadFrame: playheadFrame, source: source, selectsSyncedClip: true)
    }

    func focusClipSliceEditTarget(playheadFrame: Int? = nil, source: String, selectsSyncedClip: Bool) {
        let resolvedFrame = playheadFrame ?? FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: timelineTotalFrames
        )
        setTimelineSliceEditTarget(.clip, source: source, playheadFrame: resolvedFrame)
        guard selectsSyncedClip else { return }
        selectPlayheadSyncedNLEClipIfNeeded(playheadFrame: resolvedFrame, source: source)
    }

    /// Owner (07-18): 1-second centered toast for mode toggles that need
    /// an unmissable cue (scissors subtitle/clip switch).
    func presentCenterToast(_ message: String) {
        presentCenterToast(message, replacements: [:], duration: 1)
    }

    /// The ONE toast lane. Phone Phase 1 (batch 2026-08-04 #10) extends it
    /// with a dwell parameter and post-localization replacements so status
    /// traffic can ride the existing mechanism instead of a second system.
    func presentCenterToast(
        _ message: String,
        replacements: [String: String],
        duration: TimeInterval
    ) {
        centerToastDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.12)) {
            centerToastMessage = message
            centerToastReplacements = replacements
        }
        centerToastDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0.1, duration) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                centerToastMessage = nil
            }
        }
    }

    /// Phone status-toast entry point: on iPhone the persistent footer status
    /// log is replaced by transient toasts on the shared center-toast lane.
    /// Admission and dwell come from `PhoneStatusToastPresentation`; on iPad
    /// this is a no-op so the persistent `BottomMenuStatusLogView` stays the
    /// sole status surface there.
    func presentPhoneStatusToast(
        _ message: String,
        replacements: [String: String] = [:]
    ) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        guard PhoneStatusToastPresentation.shouldPresent(message) else { return }
        presentCenterToast(
            message,
            replacements: replacements,
            duration: PhoneStatusToastPresentation.visibleDuration(for: message)
        )
    }

    func focusSubtitleSliceEditTarget(source: String) {
        setTimelineSliceEditTarget(.subtitle, source: source, playheadFrame: nil)
    }

    private func setTimelineSliceEditTarget(
        _ target: TimelineSliceEditTarget,
        source: String,
        playheadFrame: Int?
    ) {
        guard timelineSliceEditTarget != target else { return }
        timelineSliceEditTarget = target
        onTimelineSliceEditTargetChanged(target)
        var fields: [String: AutomationLogValue] = [
            "slice_edit_target": .string(target.rawValue),
            "source": .string(source)
        ]
        if let playheadFrame {
            fields["playhead_frame"] = .int(playheadFrame)
        }
        logEditorInteractionTrace(
            action: "timeline_slice_edit_target",
            phase: "changed",
            source: source,
            fields: fields,
            flush: false
        )
    }

    private func selectPlayheadSyncedNLEClipIfNeeded(playheadFrame: Int, source: String) {
        guard nleTimelineClips.count > 1,
              let syncedClipID = NLEMulticlipTimelinePlanner.syncedClipID(
                at: playheadFrame,
                in: nleTimelineClips
              ),
              syncedClipID != selectedNLEClipID else {
            return
        }
        onSelectNLEClipForScrub(syncedClipID)
        logEditorInteractionTrace(
            action: "nle_clip_focus",
            phase: "selected",
            source: source,
            fields: [
                "clip_id": .string(syncedClipID),
                "playhead_frame": .int(playheadFrame),
                "focus_reason": .string("slice_edit_target_clip")
            ],
            flush: false
        )
    }

    func requestTrackpadTwoFingerSlice() {
        guard pendingSubtitleSplitDraft == nil else { return }
        // Review B6: while the pencil is live, two contact patches from a
        // resting palm must not commit a destructive cut.
        guard !PencilInputPolicy.isActive else { return }
        guard isVideoLoaded, timelineTotalFrames > 0 else { return }
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)
        let sliceVisualOffsetY = trackpadSliceVisualOffsetY
        let fallbackAction = SubtitleSegmentSliceGesture.trackpadAction(offsetY: sliceVisualOffsetY)
        let actions = trackpadSliceGestureActions.isEmpty
            ? fallbackAction.map { [$0] } ?? []
            : trackpadSliceGestureActions
        var fields: [String: AutomationLogValue] = [
            "playhead_frame": .int(playheadFrame),
            "slice_visual_offset_y": .double(Double(trackpadSliceVisualOffsetY)),
            "touch_window_kind": .string("two_finger_slice"),
            "slice_edit_target": .string(timelineSliceEditTarget.rawValue),
            "slice_gesture_actions": .string(actions.map(\.rawValue).joined(separator: ",")),
            "slice_gesture_action_count": .int(actions.count)
        ]
        if Self.isTrackpadTwoFingerSliceReplayContextActive {
            fields["touch_replay_source"] = .string("xcui_internal_two_finger_slice_replay")
        } else if Self.isTrackpadPhysicalUITouchContextActive {
            fields["touch_event_source"] = .string("ui_touch")
            fields["touch_surface_event_path"] = .string("physical_uikit_callback")
        }
        logEditorInteractionTrace(
            action: "trackpad_two_finger_slice",
            phase: "requested",
            source: "timeline_trackpad",
            fields: fields,
            flush: true
        )
        guard !actions.isEmpty else {
            logTrackpadTwoFingerSliceIgnored(
                playheadFrame: playheadFrame,
                offsetY: sliceVisualOffsetY,
                reason: "insufficient_vertical_commit"
            )
            resetTrackpadSliceVisualState()
            return
        }

        // single-direction-commit: a two-finger slice is one directional intent —
        // up = clip edit, down = subtitle edit. A wobbly drag that briefly crosses
        // both sides of the resting line used to accumulate BOTH a clip-target and a
        // subtitle-target action and commit both, so a single clip-boundary delete
        // also silently deleted a subtitle row (owner C1: "컷 경계 나누면 ... 갑자기
        // 자막이 전부 지워짐"). Keep only the target matching the drag's final direction.
        let committedTarget: TimelineSliceEditTarget? = sliceVisualOffsetY < 0
            ? .clip
            : (sliceVisualOffsetY > 0 ? .subtitle : nil)
        let committedActions = committedTarget
            .map { target in actions.filter { $0.target == target } } ?? actions
        var didPerformAction = false
        for action in committedActions {
            didPerformAction = performPlayheadSliceGestureAction(
                action,
                playheadFrame: playheadFrame,
                source: "timeline_trackpad_two_finger"
            ) || didPerformAction
        }
        if !didPerformAction {
            logTrackpadTwoFingerSliceIgnored(
                playheadFrame: playheadFrame,
                offsetY: sliceVisualOffsetY,
                reason: "no_slice_action_performed"
            )
        }
        resetTrackpadSliceVisualState()
    }

    @discardableResult
    func performPlayheadSliceGestureAction(
        _ action: PlayheadSliceGestureAction,
        playheadFrame: Int,
        source: String
    ) -> Bool {
        HelpPracticeSignalLedger.shared.recordEdit(source: source)
        switch action {
        case .clipSplit:
            guard nleClipTransitionPair(at: playheadFrame) == nil else {
                logPlayheadSliceGestureIgnored(
                    action,
                    playheadFrame: playheadFrame,
                    source: source,
                    reason: "clip_transition_overlap_noop"
                )
                return false
            }
            guard !isPlayheadOnNLEClipBoundary(playheadFrame) else {
                logPlayheadSliceGestureIgnored(
                    action,
                    playheadFrame: playheadFrame,
                    source: source,
                    reason: "clip_boundary_exact_noop"
                )
                return false
            }
            focusClipSliceEditTarget(
                playheadFrame: playheadFrame,
                source: "\(source)_clip_split",
                selectsSyncedClip: false
            )
            return requestSelectedNLEClipSplitIfAvailable(
                playheadFrame: playheadFrame,
                source: "\(source)_clip_split",
                alignsSubtitleTiming: false
            )
        case .clipBoundaryDelete:
            // nle-clip-boundary-delete-on-boundary: deleting a clip boundary while
            // the playhead sits exactly ON that boundary is the primary use case
            // (owner: "클립 경계에서 핸들을 100% 올려도 아무 변화 없음"). The old guard
            // treated on-boundary as a no-op, so the delete never fired. The join
            // resolver already validates that a joinable adjacent clip exists (and
            // safely no-ops at the timeline's outer edge), so attempt it directly.
            focusClipSliceEditTarget(playheadFrame: playheadFrame, source: "\(source)_clip_boundary_delete")
            return requestNearestNLEClipBoundaryJoinIfAvailable(
                playheadFrame: playheadFrame,
                source: "\(source)_clip_boundary_delete"
            )
        case .subtitleSplit:
            guard let targets = resolvePlayheadSliceTargets(
                timelineSubtitles: timelineSubtitles,
                playheadFrame: playheadFrame,
                fps: videoState.normalizedFPS
            ) else {
                logPlayheadSliceGestureIgnored(
                    action,
                    playheadFrame: playheadFrame,
                    source: source,
                    reason: "no_subtitle_target"
                )
                return false
            }
            if let slice = targets.slice {
                guard !isPlayheadOnSubtitleBoundary(playheadFrame, segmentID: slice.segmentID) else {
                    logPlayheadSliceGestureIgnored(
                        action,
                        playheadFrame: playheadFrame,
                        source: source,
                        reason: "subtitle_boundary_exact_noop"
                    )
                    return false
                }
                focusSubtitleSliceEditTarget(source: "\(source)_subtitle_split")
                requestSubtitleSplit(segmentID: slice.segmentID, splitFrame: slice.splitFrame)
                return true
            }
            if let silenceTarget = targets.silence {
                guard !isPlayheadOnSegmentBoundary(
                    playheadFrame,
                    segment: silenceTarget.silenceSegment
                ) else {
                    logPlayheadSliceGestureIgnored(
                        action,
                        playheadFrame: playheadFrame,
                        source: source,
                        reason: "silence_boundary_exact_noop"
                    )
                    return false
                }
                focusSubtitleSliceEditTarget(source: "\(source)_silence_split")
                requestSilencePlayheadAdd(
                    silence: silenceTarget.silenceSegment,
                    playheadFrame: silenceTarget.playheadFrame
                )
                return true
            }
            logPlayheadSliceGestureIgnored(
                action,
                playheadFrame: playheadFrame,
                source: source,
                reason: "no_subtitle_at_playhead"
            )
            return false
        case .subtitleDelete:
            guard let targets = resolvePlayheadSliceTargets(
                timelineSubtitles: timelineSubtitles,
                playheadFrame: playheadFrame,
                fps: videoState.normalizedFPS
            ) else {
                logPlayheadSliceGestureIgnored(
                    action,
                    playheadFrame: playheadFrame,
                    source: source,
                    reason: "no_subtitle_at_playhead"
                )
                return false
            }
            if let slice = targets.slice {
                guard !isPlayheadOnSubtitleBoundary(playheadFrame, segmentID: slice.segmentID) else {
                    logPlayheadSliceGestureIgnored(
                        action,
                        playheadFrame: playheadFrame,
                        source: source,
                        reason: "subtitle_boundary_exact_noop"
                    )
                    return false
                }
                focusSubtitleSliceEditTarget(source: "\(source)_subtitle_delete")
                requestSubtitleDelete(
                    segmentID: slice.segmentID,
                    source: "\(source)_subtitle_delete",
                    requiresSelection: false
                )
                return true
            }
            if let silenceTarget = targets.silence {
                guard !isPlayheadOnSegmentBoundary(
                    playheadFrame,
                    segment: silenceTarget.silenceSegment
                ) else {
                    logPlayheadSliceGestureIgnored(
                        action,
                        playheadFrame: playheadFrame,
                        source: source,
                        reason: "silence_boundary_exact_noop"
                    )
                    return false
                }
                focusSubtitleSliceEditTarget(source: "\(source)_silence_delete")
                onDeleteSilenceSegment(silenceTarget.silenceSegment)
                return true
            }
            logPlayheadSliceGestureIgnored(
                action,
                playheadFrame: playheadFrame,
                source: source,
                reason: "no_subtitle_at_playhead"
            )
            return false
        }
    }

    @discardableResult
    private func requestNearestNLEClipBoundaryJoinIfAvailable(
        playheadFrame: Int,
        source: String
    ) -> Bool {
        // nle-clip-boundary-delete-tolerance: the two-finger clip-boundary delete
        // (join) was ignored as `no_joinable_cut_boundary_near_playhead` whenever
        // the playhead sat more than 6 frames (~0.1s at 60fps) from the boundary,
        // so a slightly-off finger drag silently did nothing. The target search
        // still snaps to the NEAREST joinable boundary, so widen the reach to a
        // more forgiving ~0.75s-equivalent window scaled to the source fps.
        let toleranceFrames = max(
            6,
            FrameTimeQuantizer.frame(
                for: 0.75,
                fps: videoState.normalizedFPS,
                mode: .nearest
            )
        )
        let didJoin = onJoinNLEClipBoundaryNearPlayhead(
            playheadFrame,
            toleranceFrames,
            source
        )
        logEditorInteractionTrace(
            action: "nle_clip_boundary_join",
            phase: didJoin ? "requested" : "ignored",
            source: source,
            fields: [
                "playhead_frame": .int(playheadFrame),
                "slice_edit_target": .string(TimelineSliceEditTarget.clip.rawValue),
                "tolerance_frames": .int(toleranceFrames),
                "status": .string(didJoin ? "ok" : "unavailable")
            ],
            flush: true
        )
        return didJoin
    }

    /// Delete the same-source cut boundary at a clip-strip seam frame (owner 350).
    /// Shared by the clip-strip ✕ wiring; mirrors the playhead-drag join tolerance.
    func deleteNLEClipCutBoundary(
        atSeamFrame frame: Int,
        toleranceFrames: Int? = nil
    ) {
        let resolvedToleranceFrames = toleranceFrames ?? max(
            6,
            FrameTimeQuantizer.frame(
                for: 0.75,
                fps: videoState.normalizedFPS,
                mode: .nearest
            )
        )
        _ = onJoinNLEClipBoundaryNearPlayhead(
            frame,
            resolvedToleranceFrames,
            "clip_strip_seam"
        )
    }

    private func logTrackpadTwoFingerSliceIgnored(
        playheadFrame: Int,
        offsetY: CGFloat,
        reason: String
    ) {
        logEditorInteractionTrace(
            action: "trackpad_two_finger_slice",
            phase: "ignored",
            source: "timeline_trackpad",
            fields: [
                "playhead_frame": .int(playheadFrame),
                "slice_visual_offset_y": .double(Double(offsetY)),
                "touch_window_kind": .string("two_finger_slice"),
                "slice_edit_target": .string(timelineSliceEditTarget.rawValue),
                "ignore_reason": .string(reason)
            ],
            flush: true
        )
    }

    private func logPlayheadSliceGestureIgnored(
        _ action: PlayheadSliceGestureAction,
        playheadFrame: Int,
        source: String,
        reason: String
    ) {
        logEditorInteractionTrace(
            action: "playhead_slice_gesture",
            phase: "ignored",
            source: source,
            fields: [
                "playhead_frame": .int(playheadFrame),
                "slice_gesture_action": .string(action.rawValue),
                "slice_edit_target": .string(action.target.rawValue),
                "ignore_reason": .string(reason)
            ],
            flush: true
        )
    }

    private func resetTrackpadSliceVisualState() {
        trackpadSliceGestureActions = []
        trackpadSliceVisualOffsetY = 0
        isPlayheadSliceDragActive = false
        isPlayheadMovementVisualActive = false
    }

    func requestTrackpadTabTiming(source: String) {
        guard isVideoLoaded, timelineTotalFrames > 0 else { return }
        let playheadFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: timelineTotalFrames
        )
        let isMainTransport = source == "main_playback_transport"
        let actionStartedAt = ProcessInfo.processInfo.systemUptime

        // IMPORTANT!! Alignment must mutate the shared project frame before
        // diagnostic formatting or flushing. Logging is evidence, never an
        // input-to-visible-update gate.
        handleTabPressed(source: source)
        let actionElapsedMS = max(
            0,
            ProcessInfo.processInfo.systemUptime - actionStartedAt
        ) * 1_000
        var fields: [String: AutomationLogValue] = [
            "playhead_frame": .int(playheadFrame),
            "slice_edit_target": .string(timelineSliceEditTarget.rawValue),
            "touch_window_kind": .string(
                isMainTransport ? "one_finger_button" : "one_finger_double_tap"
            ),
            "input_surface": .string(
                isMainTransport ? "main_playback_transport" : "timeline_trackpad"
            ),
            "activation_policy": .string(
                isMainTransport ? "touch_down" : "gesture_terminal"
            ),
            "action_elapsed_ms": .double(actionElapsedMS)
        ]
        if !isMainTransport, Self.isTrackpadPhysicalUITouchContextActive {
            fields["touch_event_source"] = .string("ui_touch")
            fields["touch_surface_event_path"] = .string("physical_uikit_callback")
        }
        logEditorInteractionTrace(
            action: isMainTransport ? "main_transport_tab_timing" : "trackpad_one_finger_tab_timing",
            phase: "action_completed",
            source: source,
            fields: fields,
            flush: false
        )
    }

    func requestTrackpadNearestSubtitleBoundaryAlignment(source: String) {
        let didAlign = onTrackpadNearestSubtitleBoundaryPressed(source)
        logEditorInteractionTrace(
            action: "trackpad_two_finger_subtitle_boundary_alignment",
            phase: didAlign ? "action_completed" : "ignored",
            source: source,
            fields: [
                "playhead_frame": .int(videoState.currentFrame),
                "touch_window_kind": .string("two_finger_double_tap"),
                "input_surface": .string("timeline_trackpad"),
                "ignore_reason": .string(
                    didAlign ? "none" : "no_subtitle_boundary_change"
                )
            ],
            flush: false
        )
    }

    func requestSelectedNLEClipSplitIfAvailable(
        playheadFrame: Int,
        source: String = "timeline_trackpad",
        alignsSubtitleTiming: Bool = true
    ) -> Bool {
        guard !nleTimelineClips.isEmpty else {
            logNLEClipSplitIgnored(
                playheadFrame: playheadFrame,
                reason: "no_timeline_clips",
                selectedClipID: selectedNLEClipID,
                syncedClipID: nil,
                source: source
            )
            return false
        }
        let frameResolution = nleClipSplitFrameResolution(
            playheadFrame: playheadFrame,
            preferredClipID: selectedNLEClipID
        )
        let syncedClipID = frameResolution?.clipID
        let canonicalFrame = frameResolution?.canonicalFrame ?? playheadFrame
        let selectedSplitClipID: String? = selectedNLEClipID.flatMap { clipID in
            guard frameResolution?.clipID == clipID else { return nil }
            return splittableNLEClipID(clipID, playheadFrame: canonicalFrame)
        }
        let syncedSplitClipID: String? = syncedClipID.flatMap { clipID in
            splittableNLEClipID(clipID, playheadFrame: canonicalFrame)
        }
        guard let splitClipID = selectedSplitClipID ?? syncedSplitClipID else {
            let reason: String
            if syncedClipID == nil {
                reason = "no_clip_at_playhead"
            } else if selectedNLEClipID != nil && selectedSplitClipID == nil {
                reason = "selected_or_synced_clip_not_splittable"
            } else {
                reason = "synced_clip_not_splittable"
            }
            logNLEClipSplitIgnored(
                playheadFrame: playheadFrame,
                reason: reason,
                selectedClipID: selectedNLEClipID,
                syncedClipID: syncedClipID,
                source: source
            )
            return false
        }
        return requestNLEClipSplitFromPlayhead(
            clipID: splitClipID,
            playheadFrame: playheadFrame,
            source: source,
            alignsSubtitleTiming: alignsSubtitleTiming
        )
    }

    private func logNLEClipSplitIgnored(
        playheadFrame: Int,
        reason: String,
        selectedClipID: String?,
        syncedClipID: String?,
        source: String = "timeline_trackpad"
    ) {
        logEditorInteractionTrace(
            action: "nle_clip_split",
            phase: "ignored",
            source: source,
            fields: [
                "playhead_frame": .int(playheadFrame),
                "slice_edit_target": .string(TimelineSliceEditTarget.clip.rawValue),
                "selected_clip_id": .string(selectedClipID ?? ""),
                "playhead_synced_clip_id": .string(syncedClipID ?? ""),
                "ignore_reason": .string(reason)
            ],
            flush: true
        )
    }

    private func splittableNLEClipID(_ clipID: String, playheadFrame: Int) -> String? {
        guard NLEMulticlipTimelinePlanner.splittingClip(
            targetClipID: clipID,
            at: playheadFrame,
            in: nleTimelineClips,
            timelineFPS: videoState.normalizedFPS
        ) != nil else {
            return nil
        }
        return clipID
    }

    @discardableResult
    func requestNLEClipSplitFromPlayhead(
        clipID: String,
        playheadFrame: Int,
        source: String,
        alignsSubtitleTiming: Bool = false
    ) -> Bool {
        guard let frameResolution = nleClipSplitFrameResolution(
            playheadFrame: playheadFrame,
            preferredClipID: clipID
        ), frameResolution.clipID == clipID else {
            logNLEClipSplitIgnored(
                playheadFrame: playheadFrame,
                reason: "projected_frame_resolution_unavailable",
                selectedClipID: selectedNLEClipID,
                syncedClipID: nil,
                source: source
            )
            return false
        }
        onPausePlaybackForTimelineInteraction()
        handleTimelineUserNavigationStarted()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        selectedNLEClipTransitionPair = nil
        let didSplit = onSplitNLEClip(clipID, frameResolution.canonicalFrame)
        if didSplit {
            logEditorInteractionTrace(
                action: "nle_clip_split",
                phase: "requested",
                source: source,
                fields: [
                    "clip_id": .string(clipID),
                    "projected_split_frame": .int(playheadFrame),
                    "canonical_split_frame": .int(frameResolution.canonicalFrame),
                    "projection_delta_frames": .int(
                        frameResolution.canonicalFrame - playheadFrame
                    ),
                    "slice_edit_target": .string(TimelineSliceEditTarget.clip.rawValue)
                ],
                flush: true
            )
            if alignsSubtitleTiming {
                handleTabPressed(source: "\(source)_subtitle_timing_alignment")
            }
        }
        return didSplit
    }

    private func nleClipSplitFrameResolution(
        playheadFrame: Int,
        preferredClipID: String?
    ) -> NLEClipProjectedFrameResolution? {
        if nleClipTransitions.isEmpty {
            let clipID = preferredClipID.flatMap { preferredID in
                nleTimelineClips.first(where: {
                    $0.id == preferredID
                        && $0.timelineStartFrame <= playheadFrame
                        && playheadFrame < $0.timelineEndFrame
                })?.id
            } ?? NLEMulticlipTimelinePlanner.syncedClipID(
                at: playheadFrame,
                in: nleTimelineClips
            )
            guard let clipID,
                  let clip = nleTimelineClips.first(where: { $0.id == clipID }) else {
                return nil
            }
            return NLEClipProjectedFrameResolution(
                clipID: clipID,
                projectedFrame: playheadFrame,
                canonicalFrame: playheadFrame,
                projectedClipStartFrame: clip.timelineStartFrame,
                canonicalClipStartFrame: clip.timelineStartFrame
            )
        }
        return NLEClipTransitionEngineAdapter.canonicalFrameResolution(
            atProjectedFrame: playheadFrame,
            preferredClipID: preferredClipID,
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
    }

    private static var isTrackpadTwoFingerSliceReplayContextActive: Bool {
        TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive
    }

    private static var isTrackpadPhysicalUITouchContextActive: Bool {
        TimelineTrackpadAutomationProofContext.isPhysicalUITouchCallbackActive
    }

    // Owner-approved commercial-NLE UX candidate: segment context menu.
    // Dispatches the editor-row context menu actions to existing flows.
    func handleSubtitleEditorRowContextAction(
        _ segment: SubtitleSegment,
        _ action: SubtitleEditorRowContextAction
    ) {
        switch action {
        case .splitAtPlayhead:
            let fps = videoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
            let splitFrame = SubtitleSegmentContextMenuPolicy.splitFrame(
                startFrame: startFrame,
                endFrame: endFrame,
                playheadFrame: videoState.currentFrame
            )
            requestSubtitleSplit(segmentID: segment.id, splitFrame: splitFrame)
        case .addMarker:
            let fps = videoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            onAddMarkerAtFrame(startFrame)
        case .deleteMarker:
            deleteMarkersInSegment(segment)
        case .delete:
            onDeleteSubtitleRow(segment.id)
        case .addTypingEffect:
            onSetSubtitleTypingEffect(segment.id, true)
        case .removeTypingEffect:
            onSetSubtitleTypingEffect(segment.id, false)
        case .setTypingEffectSpeed(let preset):
            onSetSubtitleTypingEffectSpeed(preset.speed)
        case .openTypingEffectSettings, .removeEmphasis:
            // The row handles these itself; it never dispatches them.
            break
        }
    }

    /// Owner P4: removes every user marker owned by this subtitle row. Use the
    /// same half-open boundary rule as the row flag so a marker on an adjacent
    /// subtitle boundary cannot appear/delete from both rows.
    func deleteMarkersInSegment(_ segment: SubtitleSegment) {
        let fps = videoState.normalizedFPS
        let ownedFrames = Set(
            SubtitleRowMarkerPresentationPolicy.markerFrames(
                inSegment: segment,
                allMarkerFrames: timelineMarkers.map(\.frame),
                fps: fps
            )
        )
        for marker in timelineMarkers where ownedFrames.contains(marker.frame) {
            onRemoveTimelineMarker(marker.id)
        }
    }

    // MARK: - Owner P5': playhead knob long-press action popup

    /// Frames within which a marker counts as "at the playhead" for the knob
    /// popup's toggle/memo actions.
    var playheadKnobMarkerTolerance: Int { 1 }

    func presentPlayheadKnobActionPopup() {
        prepareNonTextPopupPresentation("playhead_knob_action")
        playheadKnobActionFrame = videoState.currentFrame
    }

    /// The nearest marker to the captured playhead frame, within tolerance.
    var playheadKnobMarkerAtFrame: TimelineMarker? {
        guard let frame = playheadKnobActionFrame else { return nil }
        return timelineMarkers
            .min { abs($0.frame - frame) < abs($1.frame - frame) }
            .flatMap { abs($0.frame - frame) <= playheadKnobMarkerTolerance ? $0 : nil }
    }

    /// Markers that can be offered by the playhead popup's move action.  The
    /// destination is captured when the popup opens, so a playback tick cannot
    /// retarget a card while the user is choosing it.
    var playheadKnobMovableMarkers: [TimelineMarker] {
        guard let frame = playheadKnobActionFrame else { return [] }
        return timelineMarkers
            .filter { $0.frame != frame }
            .sorted { lhs, rhs in
                let lhsDistance = abs(lhs.frame - frame)
                let rhsDistance = abs(rhs.frame - frame)
                if lhsDistance != rhsDistance {
                    return lhsDistance < rhsDistance
                }
                if lhs.frame != rhs.frame {
                    return lhs.frame < rhs.frame
                }
                return lhs.id < rhs.id
            }
    }

    var playheadKnobMoveDestinationIsOccupied: Bool {
        guard let frame = playheadKnobActionFrame else { return false }
        return timelineMarkers.contains { $0.frame == frame }
    }

    @discardableResult
    func moveMarkerFromPlayheadKnobPopup(_ marker: TimelineMarker) -> Bool {
        guard let frame = playheadKnobActionFrame else { return false }
        let result = onMoveTimelineMarker(marker.id, frame)
        guard result == .moved else { return false }
        playheadKnobActionFrame = nil
        return true
    }

    /// The knob has one marker action: create the marker when needed and open
    /// its chapter/memo editor. Deletion remains on the marker itself (ruler
    /// hold / subtitle-row context), so "marker" and "memo" can never diverge.
    func editPlayheadKnobMarkerMemo() {
        guard let frame = playheadKnobActionFrame else { return }
        if let existing = playheadKnobMarkerAtFrame {
            pendingTimelineMarkerMemo = existing
        } else if let created = onCreateTimelineMarkerAtFrame(frame) {
            pendingTimelineMarkerMemo = created
        }
        playheadKnobActionFrame = nil
    }

    func requestSubtitleSplit(segmentID: UUID, splitFrame: Int) {
        let activeTextDraft = textInputNavigationController.activeTextDraft(for: segmentID)
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        guard let segment = timelineSubtitles.first(where: { $0.id == segmentID && !$0.isGap }) else { return }
        focusSubtitleSliceEditTarget(source: "subtitle_split")
        logEditorInteractionTrace(
            action: "subtitle_split",
            phase: "requested",
            source: "timeline",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "split_frame": .int(splitFrame)
            ],
            flush: true
        )
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onSelectSubtitle(segmentID)
        timelineSelectionFocusToken = nil
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(segmentID)
        }
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleSplitDraft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: splitFrame,
            fps: videoState.normalizedFPS,
            originalText: activeTextDraft
        )
    }

    func requestSubtitleDelete(
        segmentID: UUID,
        source: String = "timeline",
        requiresSelection: Bool = true
    ) {
        logEditorInteractionTrace(
            action: "subtitle_delete",
            phase: "requested",
            source: source,
            fields: ["target_segment_id": .string(segmentID.uuidString)],
            flush: true
        )
        if timelineSubtitles.contains(where: { $0.id == segmentID && $0.isGap }) {
            onDeleteSubtitleRow(segmentID)
            return
        }
        if requiresSelection {
            guard let selectedSubtitleID, selectedSubtitleID == segmentID else { return }
        } else {
            onSelectSubtitle(segmentID)
        }
        onDeleteSubtitleRow(segmentID)
    }

    func isPlayheadOnSubtitleBoundary(_ playheadFrame: Int, segmentID: UUID) -> Bool {
        guard let segment = timelineSubtitles.first(where: { $0.id == segmentID && !$0.isGap }) else {
            return false
        }
        return isPlayheadOnSegmentBoundary(playheadFrame, segment: segment)
    }

    func isPlayheadOnSegmentBoundary(_ playheadFrame: Int, segment: SubtitleSegment) -> Bool {
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
        let endFrame = max(startFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest))
        return playheadFrame == startFrame || playheadFrame == endFrame
    }

    func isPlayheadOnNLEClipBoundary(_ playheadFrame: Int) -> Bool {
        nleTimelineClips.contains {
            $0.timelineStartFrame == playheadFrame || $0.timelineEndFrame == playheadFrame
        }
    }
}
