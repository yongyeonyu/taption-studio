import SwiftUI

nonisolated enum NLEClipKeyboardEditPolicy {
    nonisolated struct TrimResolution: Equatable, Sendable {
        let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection
        let frameDelta: Int
    }

    static func trimResolution(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        playheadFrame: Int,
        clipStartFrame: Int,
        clipEndFrame: Int
    ) -> TrimResolution? {
        let boundaryFrame: Int
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection
        switch edge {
        case .leading:
            guard playheadFrame < clipEndFrame else { return nil }
            boundaryFrame = clipStartFrame
            direction = playheadFrame > boundaryFrame ? .shorten : .lengthen
        case .trailing:
            guard playheadFrame > clipStartFrame else { return nil }
            boundaryFrame = clipEndFrame
            direction = playheadFrame < boundaryFrame ? .shorten : .lengthen
        }
        let frameDelta = abs(playheadFrame - boundaryFrame)
        guard frameDelta > 0 else { return nil }
        return TrimResolution(
            edge: edge,
            direction: direction,
            frameDelta: frameDelta
        )
    }

    static func moveTargetIndex(
        sourceIndex: Int,
        clipCount: Int,
        offset: Int
    ) -> Int? {
        let targetIndex = sourceIndex + offset
        return (0..<clipCount).contains(targetIndex) ? targetIndex : nil
    }
}

extension EditorCanvasView {
    func logEditorInteractionTrace(
        action: String,
        phase: String,
        source: String,
        fields additionalFields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        var fields = editorInteractionTraceFields(source: source)
        fields["action"] = .string(action)
        fields["phase"] = .string(phase)
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        if ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1" {
            let reason: String
            if case .string(let value)? = additionalFields["mode_transition_reason"] {
                reason = ":\(value)"
            } else if case .string(let value)? = additionalFields["keyboard_hide_decision_reason"] {
                reason = ":\(value)"
            } else if case .string(let value)? = additionalFields["keyboard_finalize_decision_reason"] {
                reason = ":\(value)"
            } else if case .string(let value)? = additionalFields["drop_reason"] {
                reason = ":\(value)"
            } else {
                reason = ""
            }
            let entry = "\(action):\(phase)\(reason)"
            let previousEntries = editorInteractionDebugSummary
                .split(separator: ">")
                .suffix(7)
                .map(String.init)
            editorInteractionDebugSummary = (previousEntries + [entry]).joined(separator: ">")
        }
        InteractionDiagnosticsLogger.shared.log(
            "input_editor_trace",
            fields: fields,
            flush: flush
        )
    }

    func editorInteractionTraceFields(source: String) -> [String: AutomationLogValue] {
        let activeSession = editorMode.activeEditingSession
        let currentNavigationID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
            fallback: selectedSubtitleID ?? activeSubtitleID
        )
        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "input_kind": .string("editor_trace"),
            "screen": .string("editor"),
            "editor_mode_kind": .string(activeSession.map { "\($0.surface)" } ?? "normal"),
            "screen_mode": .string(editorMode.isEditing ? "editor_text_editing" : "editor"),
            "interaction_mode": .string(
                editorMode.isEditing
                    ? TimelineInteractionMode.subtitleEditing.rawValue
                    : TimelineInteractionMode.normal.rawValue
            ),
            "source": .string(source),
            "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
            "active_subtitle_id": .string(activeSubtitleID?.uuidString ?? ""),
            "editing_timeline_subtitle_id": .string(editingTimelineSubtitleID?.uuidString ?? ""),
            "editing_subtitle_editor_id": .string(editingSubtitleEditorID?.uuidString ?? ""),
            "editing_session_selected_id": .string(activeSession?.selectedSegmentID.uuidString ?? ""),
            "editing_session_target_id": .string(activeSession?.targetSegmentID.uuidString ?? ""),
            "editing_surface": .string(activeSession.map { "\($0.surface)" } ?? ""),
            "editing_focus_state": .string(activeSession.map { "\($0.focusState)" } ?? ""),
            "editing_keyboard_navigation_active": .bool(activeSession?.isKeyboardNavigationActive ?? false),
            "keyboard_height": .double(Double(keyboardHeight)),
            "keyboard_visible": .bool(keyboardHeight > 80),
            "keyboard_hide_event_count": .int(keyboardHideEventCount),
            "keyboard_hide_began_with_active_text_input": .bool(keyboardHideBeganWithActiveTextInput),
            "keyboard_was_visible_during_text_editing": .bool(keyboardWasVisibleDuringTextEditingSession),
            "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
            "keyboard_lifecycle_id": .string(
                textInputNavigationController.diagnosticLifecycleID.uuidString
            ),
            "keyboard_active_text_view_first_responder": .bool(
                textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics
            ),
            "keyboard_active_text_view_window_attached": .bool(
                textInputNavigationController.activeTextViewIsWindowAttachedForDiagnostics
            ),
            "keyboard_retention_field_first_responder": .bool(
                textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics
            ),
            "keyboard_retention_field_window_attached": .bool(
                textInputNavigationController.keyboardRetentionTextFieldIsWindowAttachedForDiagnostics
            ),
            "playback_editing_suspension_id": .string(
                playbackEditingSuspensionID?.uuidString ?? ""
            ),
            "playback_suspended_editing_surface": .string(
                playbackSuspendedEditingSurface.map { "\($0)" } ?? ""
            ),
            "playback_caret_restore_override_id": .string(
                playbackCaretRestoreOverrideID?.uuidString ?? ""
            ),
            "playback_caret_restore_surface_override": .string(
                playbackCaretRestoreSurfaceOverride.map { "\($0)" } ?? ""
            ),
            "playback_caret_restore_suppressed_for_gap": .bool(
                playbackCaretRestoreExplicitlySuppressesCaret
            ),
            "keyboard_pending_document_end_focus_id": .string(
                textInputNavigationController.pendingDocumentEndFocusSegmentID?.uuidString ?? ""
            ),
            "keyboard_navigation_interaction_active": .bool(textInputNavigationController.isKeyboardNavigationInteractionActive),
            "keyboard_route_special_to_text_editing": .bool(textInputNavigationController.shouldRouteSpecialNavigationToTextEditing),
            "keyboard_focus_transition_state": .bool(textInputNavigationController.shouldPreserveFocusTransitionState),
            "keyboard_has_pending_explicit_hide": .bool(textInputNavigationController.hasPendingExplicitKeyboardHide),
            "keyboard_blocking_focus_acquisition_for_hide": .bool(
                textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
            ),
            "keyboard_settled_focus_segment_for_hide": .bool(
                textInputNavigationController.isSettledFocusedSegmentForKeyboardHide
            ),
            "keyboard_pending_transfer_id": .string(textInputNavigationController.pendingSubtitleEditorTransferTargetID?.uuidString ?? ""),
            "keyboard_interaction_source_id": .string(textInputNavigationController.keyboardNavigationInteractionSourceID?.uuidString ?? ""),
            "keyboard_resign_shield_id": .string(textInputNavigationController.keyboardNavigationResignShieldSegmentID?.uuidString ?? ""),
            "keyboard_retention_input_id": .string(textInputNavigationController.keyboardRetentionInputSegmentID?.uuidString ?? ""),
            "keyboard_focus_acquisition_pending": .bool(textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition),
            "keyboard_has_active_registration": .bool(textInputNavigationController.hasAnyActiveTextInputRegistration),
            "keyboard_has_focused_registration": .bool(textInputNavigationController.hasFocusedTextInputRegistration),
            "keyboard_current_navigation_id": .string(currentNavigationID?.uuidString ?? ""),
            "boundary_drag_keyboard_preservation_id": .string(
                textInputNavigationController.boundaryDragKeyboardPreservationSegmentID?.uuidString ?? ""
            ),
            "boundary_drag_keyboard_preservation_edge": .string(
                textInputNavigationController.boundaryDragKeyboardPreservationEdge ?? ""
            ),
            "boundary_drag_keyboard_preservation_behavior": .string(
                textInputNavigationController.boundaryDragKeyboardPreservationBehavior ?? ""
            ),
            "boundary_drag_keyboard_preservation_active": .bool(
                textInputNavigationController.isBoundaryDragKeyboardPreservationActive
            ),
            "boundary_preservation_sequence": .int(
                textInputNavigationController.boundaryDragKeyboardPreservationSequence
            ),
            "boundary_release_sequence": .int(
                textInputNavigationController.boundaryDragKeyboardPreservationReleaseSequence
            ),
            "is_boundary_drag_active": .bool(
                textInputNavigationController.isBoundaryDragKeyboardPreservationActive
            ),
            "keyboard_preservation_reason": .string(
                textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                    ? "boundary_drag_active"
                    : ""
            ),
            "video_current_frame": .int(videoState.currentFrame),
            "video_total_frames": .int(videoState.totalFrames),
            "video_current_time": .double(videoState.currentTime),
            "video_duration": .double(videoState.duration),
            "video_fps": .double(videoState.normalizedFPS),
            "is_video_loaded": .bool(isVideoLoaded),
            "is_playing": .bool(isPlaying),
            "timeline_subtitle_count": .int(timelineSubtitles.count),
            "editor_subtitle_count": .int(editorSubtitles.count),
            "overlap_count": .int(overlappingSubtitleIDs.count),
            "unsaved_changed_segment_count": .int(unsavedSubtitleChanges.changedSegmentCount),
            "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1),
            "timeline_selection_focus_token_present": .bool(timelineSelectionFocusToken != nil),
            "timeline_selection_follow_behavior": .string("\(timelineSelectionFollowBehavior)"),
            "subtitle_editor_scroll_follow_source": .string("\(subtitleEditorScrollFollowSource)"),
            "timeline_zoom_scale": .double(timelineZoomState.scale),
            "timeline_zoom_fit_to_view": .bool(timelineZoomState.isFitToView),
            "timeline_viewport_offset_x": .double(Double(timelineViewportState.contentOffsetX)),
            "timeline_viewport_playback_center_locked": .bool(timelineViewportState.isPlaybackCenterLocked),
            "playhead_visual_state": .string("\(currentPlayheadVisualState)"),
            "playhead_slice_drag_active": .bool(isPlayheadSliceDragActive),
            "playhead_movement_visual_active": .bool(isPlayheadMovementVisualActive),
            "trackpad_slice_visual_offset_y": .double(Double(trackpadSliceVisualOffsetY)),
            "has_split_draft": .bool(pendingSubtitleSplitDraft != nil),
            "has_silence_playhead_add_draft": .bool(pendingSilencePlayheadAddDraft != nil),
            "has_merge_proposal": .bool(pendingSubtitleMergeProposal != nil),
            "has_selection_action": .bool(pendingSubtitleSelectionAction != nil),
            "has_selection_move": .bool(activeSubtitleSelectionMove != nil),
            "voice_script_active": .bool(voiceScriptState.isActive),
            "voice_input_panel_visible": .bool(isVoiceInputPanelVisible),
            "voice_input_boundary_panel_visible": .bool(isVoiceInputBoundaryPanelVisible)
        ]
        if let selectedSubtitleID,
           let selectedSegment = (timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles)
            .first(where: { $0.id == selectedSubtitleID }) {
            fields.merge(
                AutomationLogger.segmentFields(
                    prefix: "selected_segment",
                    segment: selectedSegment,
                    fps: videoState.normalizedFPS
                ),
                uniquingKeysWith: { _, new in new }
            )
        } else {
            fields["selected_segment_present"] = .bool(false)
        }
        return fields
    }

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
        if textInputNavigationController.isBoundaryDragKeyboardPreservationActive {
            timelineSelectionFocusToken = nil
            timelineSelectionFollowBehavior = .center
            timelineNavigationFocusFrame = nil
            subtitleEditorScrollFollowSource = .none
            if shouldPreserveTimelineInlineEditing {
                suppressTimelineInlineTextFocusDuringUserNavigation = true
            }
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
            if shouldPreserveTimelineInlineEditing {
                suppressTimelineInlineTextFocusDuringUserNavigation = true
            } else {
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
        centerToastDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.12)) {
            centerToastMessage = message
        }
        centerToastDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                centerToastMessage = nil
            }
        }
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
        onSelectNLEClip(syncedClipID)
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
        switch action {
        case .clipSplit:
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
    func deleteNLEClipCutBoundary(atSeamFrame frame: Int) {
        let toleranceFrames = max(
            6,
            FrameTimeQuantizer.frame(
                for: 0.75,
                fps: videoState.normalizedFPS,
                mode: .nearest
            )
        )
        _ = onJoinNLEClipBoundaryNearPlayhead(frame, toleranceFrames, "clip_strip_seam")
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
        var fields: [String: AutomationLogValue] = [
            "playhead_frame": .int(playheadFrame),
            "slice_edit_target": .string(timelineSliceEditTarget.rawValue),
            "touch_window_kind": .string("two_finger_tap")
        ]
        if Self.isTrackpadPhysicalUITouchContextActive {
            fields["touch_event_source"] = .string("ui_touch")
            fields["touch_surface_event_path"] = .string("physical_uikit_callback")
        }
        logEditorInteractionTrace(
            action: "trackpad_two_finger_tab_timing",
            phase: "requested",
            source: source,
            fields: fields,
            flush: true
        )
        handleTabPressed(source: source)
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
        let selectedSplitClipID = selectedNLEClipID.flatMap { clipID in
            splittableNLEClipID(clipID, playheadFrame: playheadFrame)
        }
        let syncedClipID = NLEMulticlipTimelinePlanner.syncedClipID(
            at: playheadFrame,
            in: nleTimelineClips
        )
        let syncedSplitClipID = NLEMulticlipTimelinePlanner.syncedClipID(
            at: playheadFrame,
            in: nleTimelineClips
        ).flatMap { clipID in
            splittableNLEClipID(clipID, playheadFrame: playheadFrame)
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

    func canSplitSelectedNLEClipAtPlayhead(playheadFrame: Int) -> Bool {
        guard !nleTimelineClips.isEmpty else { return false }
        let selectedSplitClipID = selectedNLEClipID.flatMap { clipID in
            splittableNLEClipID(clipID, playheadFrame: playheadFrame)
        }
        if selectedSplitClipID != nil { return true }
        return NLEMulticlipTimelinePlanner.syncedClipID(
            at: playheadFrame,
            in: nleTimelineClips
        ).flatMap { clipID in
            splittableNLEClipID(clipID, playheadFrame: playheadFrame)
        } != nil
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
        onPausePlaybackForTimelineInteraction()
        handleTimelineUserNavigationStarted()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        let didSplit = onSplitNLEClip(clipID, playheadFrame)
        if didSplit {
            logEditorInteractionTrace(
                action: "nle_clip_split",
                phase: "requested",
                source: source,
                fields: [
                    "clip_id": .string(clipID),
                    "split_frame": .int(playheadFrame),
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

    func requestPlayheadSliceActionMenu(segmentID: UUID, playheadFrame: Int, source: String) {
        onPausePlaybackForTimelineInteraction()
        handleTimelineUserNavigationStarted()
        cancelSubtitleSplitPopup()
        cancelSilencePlayheadAddPopup()
        cancelSubtitleMergeProposalPopup()
        cancelSubtitleSelectionActionPopup()
        cancelNLEClipMergeProposalPopup()
        pendingPlayheadSliceAction = PlayheadSliceActionState(
            segmentID: segmentID,
            playheadFrame: playheadFrame,
            canSplitClip: canSplitSelectedNLEClipAtPlayhead(playheadFrame: playheadFrame)
        )
        logEditorInteractionTrace(
            action: "playhead_slice_action_menu",
            phase: "presented",
            source: source,
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "playhead_frame": .int(playheadFrame),
                "can_split_clip": .bool(canSplitSelectedNLEClipAtPlayhead(playheadFrame: playheadFrame))
            ],
            flush: true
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
        playheadKnobActionFrame = videoState.currentFrame
    }

    /// The nearest marker to the captured playhead frame, within tolerance.
    var playheadKnobMarkerAtFrame: TimelineMarker? {
        guard let frame = playheadKnobActionFrame else { return nil }
        return timelineMarkers
            .min { abs($0.frame - frame) < abs($1.frame - frame) }
            .flatMap { abs($0.frame - frame) <= playheadKnobMarkerTolerance ? $0 : nil }
    }

    /// Adds a marker at the captured playhead frame, or removes the one already
    /// there (a toggle), then dismisses the popup.
    func togglePlayheadKnobMarker() {
        guard let frame = playheadKnobActionFrame else { return }
        if let existing = playheadKnobMarkerAtFrame {
            onRemoveTimelineMarker(existing.id)
        } else {
            onAddMarkerAtFrame(frame)
        }
        playheadKnobActionFrame = nil
    }

    /// Opens the memo editor for the marker at the playhead, creating one first
    /// if none exists, then dismisses the popup.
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
        editorMode = .normal(selectedID: segmentID)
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

    // Owner feature: transport "scissors" button. Cuts at the playhead — an NLE
    // clip (default) or a subtitle segment — per editorInterfaceSettings.
    var playheadSliceEnabled: Bool {
        EditorPlayheadSliceActionPolicy.resolve(
            configuredTarget: editorInterfaceSettings.playheadSliceAction,
            isVideoLoaded: isVideoLoaded,
            hasClipAtPlayhead: nleClipID(spanningPlayhead: videoState.currentFrame) != nil,
            hasSubtitleAtPlayhead: subtitleID(spanningPlayhead: videoState.currentFrame) != nil
        ).isEnabled
    }

    func performPlayheadSlice() {
        // Review A2: the split scrim leaves the transport hittable — a
        // scissors press must not replace the open draft or cut under the
        // modal (the keyboard shortcut already guards exactly this).
        guard pendingSubtitleSplitDraft == nil else { return }
        let frame = videoState.currentFrame
        switch editorInterfaceSettings.playheadSliceAction {
        case .clip:
            guard let clipID = nleClipID(spanningPlayhead: frame) else { return }
            _ = requestNLEClipSplitFromPlayhead(
                clipID: clipID,
                playheadFrame: frame,
                source: "transport_scissors"
            )
        case .subtitle:
            guard let segmentID = subtitleID(spanningPlayhead: frame) else { return }
            requestSubtitleSplit(segmentID: segmentID, splitFrame: frame)
        }
    }

    func handleNLEClipKeyboardCommand(_ command: NLEClipKeyboardCommand) {
        guard pendingSubtitleSplitDraft == nil,
              pendingSubtitleMergeProposal == nil,
              pendingNLEClipMergeProposal == nil,
              isVideoLoaded,
              timelineTotalFrames > 0 else {
            return
        }

        let playheadFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: timelineTotalFrames
        )
        switch command {
        case .splitAtPlayhead:
            _ = performPlayheadSliceGestureAction(
                .clipSplit,
                playheadFrame: playheadFrame,
                source: "hardware_keyboard_command_b"
            )
        case .trimLeadingToPlayhead:
            trimSelectedNLEClipEdgeToPlayhead(
                .leading,
                playheadFrame: playheadFrame
            )
        case .trimTrailingToPlayhead:
            trimSelectedNLEClipEdgeToPlayhead(
                .trailing,
                playheadFrame: playheadFrame
            )
        case .movePrevious:
            moveSelectedNLEClipByKeyboard(offset: -1)
        case .moveNext:
            moveSelectedNLEClipByKeyboard(offset: 1)
        }
    }

    private func trimSelectedNLEClipEdgeToPlayhead(
        _ edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        playheadFrame: Int
    ) {
        guard let selectedNLEClipID,
              let clip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) else {
            return
        }
        guard let resolution = NLEClipKeyboardEditPolicy.trimResolution(
            edge: edge,
            playheadFrame: playheadFrame,
            clipStartFrame: clip.timelineStartFrame,
            clipEndFrame: clip.timelineEndFrame
        ) else { return }
        _ = requestSelectedNLEClipAdjustment(
            edge: resolution.edge,
            direction: resolution.direction,
            frameDelta: resolution.frameDelta
        )
    }

    private func moveSelectedNLEClipByKeyboard(offset: Int) {
        guard let selectedNLEClipID else { return }
        let sameTrack = nleTimelineClips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .sorted {
                if $0.timelineStartFrame == $1.timelineStartFrame {
                    return $0.order < $1.order
                }
                return $0.timelineStartFrame < $1.timelineStartFrame
            }
        guard let sourceIndex = sameTrack.firstIndex(where: { $0.id == selectedNLEClipID }) else {
            return
        }
        guard let targetIndex = NLEClipKeyboardEditPolicy.moveTargetIndex(
            sourceIndex: sourceIndex,
            clipCount: sameTrack.count,
            offset: offset
        ) else { return }
        _ = onMoveNLEClip(selectedNLEClipID, targetIndex)
    }

    private func nleClipID(spanningPlayhead frame: Int) -> String? {
        nleTimelineClips.first {
            $0.timelineStartFrame <= frame && frame < $0.timelineEndFrame
        }?.id
    }

    private func subtitleID(spanningPlayhead frame: Int) -> UUID? {
        let fps = videoState.normalizedFPS
        return timelineSubtitles.first { segment in
            guard !segment.isGap else { return false }
            let start = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let end = max(start + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest))
            return start <= frame && frame < end
        }?.id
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
