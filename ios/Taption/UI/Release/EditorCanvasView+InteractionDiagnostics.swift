import SwiftUI

extension EditorCanvasView {
    /// Compact per-input-frame trace for timeline hot paths.
    ///
    /// `editorInteractionTraceFields` intentionally captures the complete
    /// editor/focus state for lifecycle boundaries. Building that large
    /// dictionary twice for every scrub callback produced 1,240 full records in
    /// the attached six-minute device log and repeatedly rotated an 8 MB
    /// input.jsonl file. Per-frame follow proof needs only the supplied exact
    /// frame/viewport fields; lifecycle start/end events still use the full
    /// schema below.
    func logEditorInteractionSample(
        action: String,
        phase: String,
        source: String,
        fields additionalFields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        let isFinal = phase == "ended"
        // `timeline_visible_follow_sample` contains the complete before/after
        // proof, so its per-frame sibling is redundant until release.
        if action == "timeline_scrub", !isFinal {
            return
        }
        if action == "timeline_visible_follow_sample"
            || action == "timeline_scrub_edit_cursor_sync" {
            guard InteractionDiagnosticsLogger.shared.shouldEmitHotPathSample(
                key: "\(action):\(source)",
                force: isFinal
            ) else {
                return
            }
        }
        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "diagnostic_detail": .string("timeline_hot_path_compact"),
            "diagnostic_sampling_hz": .double(
                1.0 / InteractionDiagnosticsLogger.hotPathMinimumSampleInterval
            ),
            "input_kind": .string("editor_trace"),
            "screen": .string("editor"),
            "screen_mode": .string(editorMode.isEditing ? "editor_text_editing" : "editor"),
            "interaction_mode": .string(
                editorMode.isEditing
                    ? TimelineInteractionMode.subtitleEditing.rawValue
                    : TimelineInteractionMode.normal.rawValue
            ),
            "source": .string(source),
            "action": .string(action),
            "phase": .string(phase),
            "video_current_frame": .int(videoState.currentFrame),
            "is_playing": .bool(isPlaying),
            "timeline_zoom_scale": .double(timelineZoomState.scale),
            "timeline_zoom_fit_to_view": .bool(timelineZoomState.isFitToView)
        ]
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        InteractionDiagnosticsLogger.shared.log(
            "input_editor_trace",
            fields: fields,
            flush: flush
        )
    }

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
            // B-4: the remaining clock-less suppression states were invisible in
            // device logs — a stuck one could not be told apart from a slow one.
            "suppress_timeline_inline_text_focus": .bool(
                suppressTimelineInlineTextFocusDuringUserNavigation
            ),
            "keyboard_explicit_hide_latched": .bool(
                textInputNavigationController.isExplicitKeyboardHideLatched
            ),
            "keyboard_explicit_hide_latch_age_ms": .int(
                Int((textInputNavigationController.explicitKeyboardHideLatchAge * 1000).rounded())
            ),
            "hardware_keyboard_presumption_source": .string(
                hardwareKeyboardPresumptionSource.rawValue
            ),
            "hardware_keyboard_presumption_age_ms": .int(
                Int((hardwareKeyboardPresumptionAge * 1000).rounded())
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
            // B-5: the focus-acquisition shield is the suppression that
            // disabled the explicit hide button on build 656.
            "keyboard_focus_acquisition_shield_id": .string(
                textInputNavigationController.focusAcquisitionShieldSegmentID?.uuidString ?? ""
            ),
            "keyboard_focus_acquisition_shield_age_ms": .int(
                Int((textInputNavigationController.focusAcquisitionShieldAge * 1000).rounded())
            ),
            "keyboard_focus_acquisition_shield_expired": .bool(
                textInputNavigationController.isFocusAcquisitionShieldExpired
            ),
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
}
