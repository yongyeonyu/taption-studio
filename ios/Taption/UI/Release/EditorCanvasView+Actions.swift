import SwiftUI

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
            "screen_mode": .string(editorMode.isEditing ? "editor_text_editing" : "editor"),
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
            "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
            "keyboard_navigation_interaction_active": .bool(textInputNavigationController.isKeyboardNavigationInteractionActive),
            "keyboard_route_special_to_text_editing": .bool(textInputNavigationController.shouldRouteSpecialNavigationToTextEditing),
            "keyboard_focus_transition_state": .bool(textInputNavigationController.shouldPreserveFocusTransitionState),
            "keyboard_pending_transfer_id": .string(textInputNavigationController.pendingSubtitleEditorTransferTargetID?.uuidString ?? ""),
            "keyboard_queued_vertical_target_id": .string(textInputNavigationController.queuedVerticalNavigationTargetID?.uuidString ?? ""),
            "keyboard_interaction_source_id": .string(textInputNavigationController.keyboardNavigationInteractionSourceID?.uuidString ?? ""),
            "keyboard_resign_shield_id": .string(textInputNavigationController.keyboardNavigationResignShieldSegmentID?.uuidString ?? ""),
            "keyboard_retention_input_id": .string(textInputNavigationController.keyboardRetentionInputSegmentID?.uuidString ?? ""),
            "keyboard_focus_acquisition_pending": .bool(textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition),
            "keyboard_has_active_registration": .bool(textInputNavigationController.hasAnyActiveTextInputRegistration),
            "keyboard_has_focused_registration": .bool(textInputNavigationController.hasFocusedTextInputRegistration),
            "keyboard_current_navigation_id": .string(currentNavigationID?.uuidString ?? ""),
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
        logEditorInteractionTrace(
            action: "subtitle_select_from_editor",
            phase: "requested",
            source: "subtitle_editor",
            fields: ["target_segment_id": .string(segmentID.uuidString)]
        )
        cancelVoiceInputPanels()
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .editorSelection
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = "editor-select:\(segmentID.uuidString):\(UUID().uuidString)"
        onSelectSubtitleWithPlayhead(segmentID, nil)
    }

    func scrubGlobalCanvasTimelineNavigation(toFrame frame: Int, finished: Bool) {
        let shouldPreserveTextEditingDuringScrub = shouldPreserveTextEditingDuringTimelineScrub
        let preservesTextEditingDuringActiveScrub = shouldPreserveTextEditingDuringScrub && !finished
        if shouldPreserveTextEditingDuringScrub {
            isTimelineNavigationScrubActive = preservesTextEditingDuringActiveScrub
            suppressTimelineInlineTextFocusDuringUserNavigation = preservesTextEditingDuringActiveScrub
            if finished {
                preservesTextEditingDuringActiveTimelineNavigation = false
                preservedTimelineEditingTargetDuringNavigation = nil
            }
        }
        logEditorInteractionTrace(
            action: "timeline_scrub",
            phase: finished ? "ended" : "changed",
            source: "global_canvas",
            fields: [
                "target_frame": .int(frame),
                "finished": .bool(finished),
                "uses_zoomed_viewport": .bool(!timelineZoomState.isFitToView)
            ],
            flush: finished
        )
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = shouldPreserveTextEditingDuringScrub && finished
            ? .editorSelection
            : .globalCanvas
        // CORE UX: global canvas drag and touch-widget drag must stay on the same navigation path.
        // 삭제 금지 - touching on this surface should also keep playhead and selection synchronized,
        // with edge behavior matching touch-widget playhead scrubs.
        timelineSelectionFocusToken = nil
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            false,
            false,
            preservesTextEditingDuringActiveScrub
        )
        if finished {
            DispatchQueue.main.async {
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                self.isTimelineNavigationScrubActive = false
                self.preservesTextEditingDuringActiveTimelineNavigation = false
                self.preservedTimelineEditingTargetDuringNavigation = nil
                if self.subtitleEditorScrollFollowSource == .globalCanvas {
                    self.subtitleEditorScrollFollowSource = .editorSelection
                }
            }
        }
    }

    func scrubTrackpadPlayheadTimelineNavigation(toFrame frame: Int, finished: Bool) {
        let shouldPreserveTextEditingDuringScrub = shouldPreserveTextEditingDuringTimelineScrub
        let preservesTextEditingDuringActiveScrub = shouldPreserveTextEditingDuringScrub && !finished
        if shouldPreserveTextEditingDuringScrub {
            isTimelineNavigationScrubActive = preservesTextEditingDuringActiveScrub
            suppressTimelineInlineTextFocusDuringUserNavigation = preservesTextEditingDuringActiveScrub
            if finished {
                preservesTextEditingDuringActiveTimelineNavigation = false
                preservedTimelineEditingTargetDuringNavigation = nil
            }
        }
        logEditorInteractionTrace(
            action: "timeline_scrub",
            phase: finished ? "ended" : "changed",
            source: "timeline_trackpad",
            fields: [
                "target_frame": .int(frame),
                "finished": .bool(finished),
                "uses_zoomed_viewport": .bool(!timelineZoomState.isFitToView)
            ],
            flush: finished
        )
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = shouldPreserveTextEditingDuringScrub && finished
            ? .editorSelection
            : .timelineTrackpad
        // 삭제 금지: 현재 터치 위젯 드래그 시나리오는 이 경로가 정답이다.
        // 드래그 중에는 플레이헤드가 따라오고, 사용자가 기대하는 현재 iPad UX와 일치한다.
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            true,
            true,
            preservesTextEditingDuringActiveScrub
        )
        if finished {
            DispatchQueue.main.async {
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                self.isTimelineNavigationScrubActive = false
                self.preservesTextEditingDuringActiveTimelineNavigation = false
                self.preservedTimelineEditingTargetDuringNavigation = nil
                if self.subtitleEditorScrollFollowSource == .timelineTrackpad {
                    self.subtitleEditorScrollFollowSource = .editorSelection
                }
            }
        }
    }

    var shouldPreserveTextEditingDuringTimelineScrub: Bool {
        preservesTextEditingDuringActiveTimelineNavigation
            || editorMode.isEditing
            || editingTimelineSubtitleID != nil
            || isTimelineSubtitleTextFocused
            || keyboardHeight > 80
            || keyboardWasVisibleDuringTextEditingSession
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
            || textInputNavigationController.hasAnyActiveTextInputRegistration
    }

    func handleTimelineUserNavigationStarted() {
        handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: true)
    }

    func handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: Bool) {
        let pendingTransferID = textInputNavigationController.pendingSubtitleEditorTransferTargetID
        let timelineEditingSegmentID = editingTimelineSubtitleID
            ?? textInputNavigationController.keyboardNavigationCurrentSegmentID(fallback: selectedSubtitleID)
        let shouldPreserveTimelineInlineEditing: Bool
        if let timelineEditingSegmentID {
            let currentNavigationSegmentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                fallback: selectedSubtitleID
            )
            shouldPreserveTimelineInlineEditing =
                editingTimelineSubtitleID == timelineEditingSegmentID
                || isTimelineSubtitleTextFocused
                || textInputNavigationController.hasActiveTextInputRegistration(
                    mode: .timeline,
                    segmentID: timelineEditingSegmentID
                )
                || textInputNavigationController.keyboardNavigationResignShieldSegmentID == timelineEditingSegmentID
                || (
                    currentNavigationSegmentID == timelineEditingSegmentID
                    && (
                        textInputNavigationController.isKeyboardRetentionActive
                        || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
                    )
                )
        } else {
            shouldPreserveTimelineInlineEditing = false
        }
        logEditorInteractionTrace(
            action: "timeline_user_navigation",
            phase: "began",
            source: "timeline",
            fields: [
                "cancels_pending_text_editing_transfer": .bool(cancelsPendingTextEditingTransfer),
                "cancelled_pending_transfer_id": .string(pendingTransferID?.uuidString ?? "")
            ]
        )
        if !shouldPreserveTimelineInlineEditing {
            timelineSelectionFocusToken = nil
            timelineSelectionFollowBehavior = .center
            timelineNavigationFocusFrame = nil
            subtitleEditorScrollFollowSource = .none
        }
        preservesTextEditingDuringActiveTimelineNavigation = shouldPreserveTimelineInlineEditing
        if shouldPreserveTimelineInlineEditing, cancelsPendingTextEditingTransfer {
            preservedTimelineEditingTargetDuringNavigation = validTimelineEditingSegmentID(
                timelineEditingSegmentID
            )
        } else {
            preservedTimelineEditingTargetDuringNavigation = nil
        }
        if cancelsPendingTextEditingTransfer {
            suppressTextEditingTransferForTimelineNavigationUntil = ProcessInfo.processInfo.systemUptime + 0.9
            cancelDeferredSubtitleEditTextFocus()
            if shouldPreserveTimelineInlineEditing {
                suppressTimelineInlineTextFocusDuringUserNavigation = true
            }
            textInputNavigationController.cancelPendingSubtitleEditorTransfer(
                preservingKeyboardFor: shouldPreserveTimelineInlineEditing ? timelineEditingSegmentID : nil
            )
        }
        onPausePlaybackForTimelineInteraction()
    }

    func timelineEditingTargetForNavigationPreservation(fallback: UUID?) -> UUID? {
        validTimelineEditingSegmentID(preservedTimelineEditingTargetDuringNavigation)
            ?? validTimelineEditingSegmentID(fallback)
    }

    func validTimelineEditingSegmentID(_ segmentID: UUID?) -> UUID? {
        guard let segmentID else { return nil }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        return subtitles.contains(where: { $0.id == segmentID }) ? segmentID : nil
    }

    func restoreTimelineEditingTargetAfterPreservedNavigation(_ segmentID: UUID, source: String) {
        guard let segmentID = validTimelineEditingSegmentID(segmentID),
              editingTimelineSubtitleID != nil else {
            return
        }
        cancelDeferredSubtitleEditTextFocus()
        suppressTextEditingTransferForTimelineNavigationUntil = ProcessInfo.processInfo.systemUptime + 0.9
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
        subtitleEditTextFocusTargetID = segmentID
        editorMode = .editingTimeline(segmentID: segmentID)
            .updatingSelectedSubtitleID(selectedSubtitleID ?? segmentID)
            .updatingFocusState(.pendingAcquisition)
            .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
        logEditorInteractionTrace(
            action: "timeline_user_navigation",
            phase: "restored_preserved_editing_target",
            source: source,
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "preserved_timeline_editing_target_id": .string(
                    preservedTimelineEditingTargetDuringNavigation?.uuidString ?? ""
                )
            ],
            flush: true
        )
    }

    func updateTrackpadSliceVisualOffset(_ offsetY: CGFloat) {
        let nextOffsetY = offsetY
        if nextOffsetY != 0, trackpadSliceVisualOffsetY == 0 {
            handleTimelineUserNavigationStarted()
            onPausePlaybackForTimelineInteraction()
        }
        logEditorInteractionTrace(
            action: "trackpad_two_finger_slice_visual",
            phase: nextOffsetY == 0 ? "ended" : "changed",
            source: "timeline_trackpad",
            fields: ["offset_y": .double(Double(nextOffsetY))],
            flush: nextOffsetY == 0
        )
        trackpadSliceVisualOffsetY = nextOffsetY
        
        let isActive = nextOffsetY != 0
        isPlayheadSliceDragActive = isActive
        isPlayheadMovementVisualActive = isActive
    }

    func cancelPendingSliceDraftInteractions() {
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        trackpadSliceVisualOffsetY = 0
        isPlayheadSliceDragActive = false
        isPlayheadMovementVisualActive = false
    }

    func requestTrackpadTwoFingerSlice() {
        guard isVideoLoaded, timelineTotalFrames > 0 else { return }
        logEditorInteractionTrace(
            action: "trackpad_two_finger_slice",
            phase: "requested",
            source: "timeline_trackpad",
            fields: [
                "playhead_frame": .int(FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)),
                "slice_visual_offset_y": .double(Double(trackpadSliceVisualOffsetY))
            ],
            flush: true
        )
        if trackpadSliceVisualOffsetY <= -34 {
            let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)
            if let targets = resolvePlayheadSliceTargets(
                timelineSubtitles: timelineSubtitles,
                playheadFrame: playheadFrame,
                fps: videoState.normalizedFPS
            ) {
                if let slice = targets.slice {
                    requestSubtitleDelete(segmentID: slice.segmentID)
                } else if let silence = targets.silence {
                    requestSubtitleDelete(segmentID: silence.silenceSegment.id)
                }
            }
            trackpadSliceVisualOffsetY = 0
            isPlayheadSliceDragActive = false
            isPlayheadMovementVisualActive = false
            return
        }

        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)
        guard let targets = resolvePlayheadSliceTargets(
            timelineSubtitles: timelineSubtitles,
            playheadFrame: playheadFrame,
            fps: videoState.normalizedFPS
        ) else {
            return
        }
        onPausePlaybackForTimelineInteraction()
        if let slice = targets.slice {
            requestSubtitleSplit(segmentID: slice.segmentID, splitFrame: slice.splitFrame)
        } else if let silence = targets.silence {
            requestSilencePlayheadAdd(
                silence: silence.silenceSegment,
                playheadFrame: silence.playheadFrame
            )
        }
    }

    func requestSubtitleSplit(segmentID: UUID, splitFrame: Int) {
        guard let segment = timelineSubtitles.first(where: { $0.id == segmentID && !$0.isGap }) else { return }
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
            editorMode = .normal(selectedID: segmentID)
        } else {
            editorMode = editorMode.updatingSelectedSubtitleID(segmentID)
        }
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleSplitDraft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: splitFrame,
            fps: videoState.normalizedFPS
        )
    }

    func requestSubtitleDelete(segmentID: UUID) {
        logEditorInteractionTrace(
            action: "subtitle_delete",
            phase: "requested",
            source: "timeline",
            fields: ["target_segment_id": .string(segmentID.uuidString)],
            flush: true
        )
        if timelineSubtitles.contains(where: { $0.id == segmentID && $0.isGap }) {
            onDeleteSubtitleRow(segmentID)
            return
        }
        guard let selectedSubtitleID, selectedSubtitleID == segmentID else { return }
        onDeleteSubtitleRow(segmentID)
    }
}
