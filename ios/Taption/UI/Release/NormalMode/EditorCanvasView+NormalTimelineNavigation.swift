import SwiftUI

extension EditorCanvasView {
    private var hasActiveTextEditingRegistrationForKeyboardPreservation: Bool {
        isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || textInputNavigationController.hasFocusedTextInputRegistration
            || textInputNavigationController.isBoundaryDragKeyboardPreservationActive
            // ipad-editing-keyboard-lost-during-canvas-scrub: while the inline
            // text view is transiently dismantled (SwiftUI diffing under a
            // concurrent global-canvas scrub / keyboard-geometry rebuild), the
            // active-registration and first-responder probes all read false for
            // a few frames even though keyboard retention is actively bridging
            // the gap and holding first responder. Without this term the
            // `global_canvas_scrub_finished` stale-release misclassifies that
            // window as "no live text input" and tears the editing session
            // down, resigning the retention field — the keyboard "flies away"
            // mid-edit. Retention-active means editing is still live and must
            // be preserved; it clears on genuine edit end.
            || textInputNavigationController.isKeyboardRetentionActive
    }

    func releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
        reason: String,
        source: String
    ) {
        let _ = logKeyboardLifecycleFunction()
        let hasFocusedTextInput =
            isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasFocusedTextInputRegistration
        guard !editorMode.isEditing, !hasFocusedTextInput else {
            return
        }
        let hadSuppressedInlineFocus = suppressTimelineInlineTextFocusDuringUserNavigation
        let releasedControllerState =
            textInputNavigationController.releaseTransientStateForNormalTimelineNavigation(
                reason: reason
            )
        guard releasedControllerState || hadSuppressedInlineFocus else {
            return
        }
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false
        logEditorInteractionTrace(
            action: "normal_timeline_navigation_state_reset",
            phase: "released",
            source: source,
            fields: [
                "reason": .string(reason),
                "released_controller_state": .bool(releasedControllerState),
                "had_suppressed_inline_focus": .bool(hadSuppressedInlineFocus),
                "cleared_subtitle_edit_focus_target": .bool(true)
            ],
            flush: true
        )
    }

    @discardableResult
    func releaseStaleTextEditingStateForNonTextInteractionIfNeeded(
        reason: String,
        source: String
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        guard editorMode.isEditing else {
            releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
                reason: reason,
                source: source
            )
            return false
        }
        guard !hasActiveTextEditingRegistrationForKeyboardPreservation else {
            return false
        }

        let previousMode = editorMode
        let previousSelectedID = editorMode.selectedSubtitleID ?? selectedSubtitleID
        let hadSuppressedInlineFocus = suppressTimelineInlineTextFocusDuringUserNavigation
        let releasedControllerState =
            textInputNavigationController.releaseTransientStateForNormalTimelineNavigation(
                reason: reason
            )
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false
        editorMode = .normal(selectedID: previousSelectedID)
        logEditorInteractionTrace(
            action: "stale_text_editing_state_reset",
            phase: "released",
            source: source,
            fields: [
                "reason": .string(reason),
                "released_controller_state": .bool(releasedControllerState),
                "had_suppressed_inline_focus": .bool(hadSuppressedInlineFocus),
                "previous_surface": .string(previousMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"),
                "previous_focus_state": .string(previousMode.activeEditingSession.map { "\($0.focusState)" } ?? ""),
                "previous_selected_subtitle_id": .string(previousSelectedID?.uuidString ?? ""),
                "cleared_subtitle_edit_focus_target": .bool(true)
            ],
            flush: true
        )
        return true
    }

    func togglePlaybackFromNormalTimeline(source: String = "timeline") {
        let willStartPlayback = !isPlaying
        releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
            reason: "normal_playback_toggle",
            source: source
        )
        clearTimelineNavigationFocusForPlaybackIfNeeded(
            willStartPlayback: willStartPlayback,
            source: source
        )
        logEditorInteractionTrace(
            action: "timeline_playback_toggle",
            phase: "normal_route",
            source: source,
            fields: [
                "will_start_playback": .bool(willStartPlayback),
                "interaction_mode": .string(TimelineInteractionMode.normal.rawValue)
            ],
            flush: true
        )
        onTogglePlayback()
    }

    func scrubGlobalCanvasTimelineNavigation(toFrame frame: Int, finished: Bool) {
        let _ = logKeyboardLifecycleFunction()
        // Owner (07-18 final): timeline navigation never exits an active
        // software-keyboard editing session. Retention bridges transient row
        // replacement while the playhead target changes.
        if editorMode.isEditing {
            textInputNavigationController.keepKeyboardRetentionActive()
        }
        let followDispatchStarted = ProcessInfo.processInfo.systemUptime
        let beforeVideoFrame = videoState.currentFrame
        let beforeViewportOffsetX = timelineViewportState.contentOffsetX
        let beforeNavigationFocusFrame = timelineNavigationFocusFrame
        let beforeScrollFollowSource = subtitleEditorScrollFollowSource
        let usesOverviewSeekThrottle = true
        releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
            reason: "global_canvas_scrub",
            source: "global_canvas"
        )
        if editorMode.isEditing {
            suppressTimelineInlineTextFocusDuringUserNavigation = !finished
        }
        logEditorInteractionTrace(
            action: "timeline_scrub",
            phase: finished ? "ended" : "changed",
            source: "global_canvas",
            fields: [
                "target_frame": .int(frame),
                "finished": .bool(finished),
                "uses_zoomed_viewport": .bool(!timelineZoomState.isFitToView),
                "uses_overview_seek_throttle": .bool(usesOverviewSeekThrottle),
                "nle_drag_surface": .string("global_canvas_mini_overview"),
                "frame_mapping": .string("overview_fraction"),
                "editing_session_preserved": .bool(editorMode.isEditing),
                "keyboard_dismiss_allowed": .bool(false),
                "keyboard_drag_contract": .string("preserve_until_explicit_user_hide")
            ],
            flush: finished
        )
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .globalCanvas
        // CORE UX: global canvas drag and touch-widget drag must stay on the same navigation path.
        // 삭제 금지 - touching on this surface should also keep playhead and selection synchronized,
        // with edge behavior matching touch-widget playhead scrubs.
        timelineSelectionFocusToken = nil
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            false,
            !NLEDragSkimmingPolicy.allowsVADSnapping(for: .globalCanvasDrag),
            usesOverviewSeekThrottle
        )
        if editorMode.isEditing,
           let targetID = editableSubtitleID(at: frame) {
            _ = synchronizeTimelineEditingTargetDuringPlayheadNavigation(
                to: targetID,
                source: "global_canvas_drag"
            )
        }
        logTimelineVisibleFollowSample(
            source: "global_canvas",
            targetFrame: frame,
            finished: finished,
            callbackStartedUptime: followDispatchStarted,
            beforeVideoFrame: beforeVideoFrame,
            beforeViewportOffsetX: beforeViewportOffsetX,
            beforeNavigationFocusFrame: beforeNavigationFocusFrame,
            beforeScrollFollowSource: beforeScrollFollowSource,
            expectedScrollFollowSource: .globalCanvas
        )
        if finished {
            suppressTextEditingTransferForTimelineNavigationUntil = 0
            DispatchQueue.main.async {
                defer {
                    self.clearTimelineNavigationFocusAfterCommittedScrub(
                        committedFrame: frame,
                        expectedSource: .globalCanvas,
                        source: "global_canvas"
                    )
                }
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                guard !self.releaseStaleTextEditingStateForNonTextInteractionIfNeeded(
                    reason: "global_canvas_scrub_finished",
                    source: "global_canvas"
                ) else {
                    return
                }
                self.synchronizeTimelineEditingTargetAfterPlayheadScrub(
                    committedFrame: frame,
                    source: "global_canvas"
                )
            }
        }
    }

    func scrubTrackpadPlayheadTimelineNavigation(toFrame frame: Int, finished: Bool) {
        let _ = logKeyboardLifecycleFunction()
        // ui15: an active split draft owns the playhead scrub — it is its own
        // interaction mode, not a text-editing session, so it routes first.
        if scrubSubtitleSplitDraftPlayhead(toFrame: frame, finished: finished) {
            return
        }
        // Owner (07-18 final): touch-widget scrubbing preserves the active
        // editing session and software keyboard.
        if editorMode.isEditing {
            textInputNavigationController.keepKeyboardRetentionActive()
            suppressTimelineInlineTextFocusDuringUserNavigation = !finished
        }
        let followDispatchStarted = ProcessInfo.processInfo.systemUptime
        let beforeVideoFrame = videoState.currentFrame
        let beforeViewportOffsetX = timelineViewportState.contentOffsetX
        let beforeNavigationFocusFrame = timelineNavigationFocusFrame
        let beforeScrollFollowSource = subtitleEditorScrollFollowSource
        releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
            reason: "trackpad_playhead_scrub",
            source: "timeline_trackpad"
        )
        logEditorInteractionTrace(
            action: "timeline_scrub",
            phase: finished ? "ended" : "changed",
            source: "timeline_trackpad",
            fields: [
                "target_frame": .int(frame),
                "finished": .bool(finished),
                "uses_zoomed_viewport": .bool(!timelineZoomState.isFitToView),
                "editing_session_preserved": .bool(editorMode.isEditing),
                "keyboard_dismiss_allowed": .bool(false),
                "keyboard_drag_contract": .string("preserve_until_explicit_user_hide")
            ],
            flush: finished
        )
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .timelineTrackpad
        // 삭제 금지: 현재 터치 위젯 드래그 시나리오는 이 경로가 정답이다.
        // 드래그 중에는 플레이헤드가 따라오고, 사용자가 기대하는 현재 iPad UX와 일치한다.
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            true,
            !NLEDragSkimmingPolicy.allowsVADSnapping(for: .widgetPlayheadDrag),
            false
        )
        // Keep the logical edit target synchronized while the finger is down.
        // The visible first-responder hand-off is completed on release, which
        // preserves the software keyboard without focus flicker.
        if editorMode.isEditing,
           let targetID = editableSubtitleID(at: frame) {
            _ = synchronizeTimelineEditingTargetDuringPlayheadNavigation(
                to: targetID,
                source: "timeline_trackpad_drag"
            )
        }
        logTimelineVisibleFollowSample(
            source: "timeline_trackpad",
            targetFrame: frame,
            finished: finished,
            callbackStartedUptime: followDispatchStarted,
            beforeVideoFrame: beforeVideoFrame,
            beforeViewportOffsetX: beforeViewportOffsetX,
            beforeNavigationFocusFrame: beforeNavigationFocusFrame,
            beforeScrollFollowSource: beforeScrollFollowSource,
            expectedScrollFollowSource: .timelineTrackpad
        )
        if finished {
            suppressTextEditingTransferForTimelineNavigationUntil = 0
            DispatchQueue.main.async {
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                guard !self.releaseStaleTextEditingStateForNonTextInteractionIfNeeded(
                    reason: "trackpad_playhead_scrub_finished",
                    source: "timeline_trackpad"
                ) else {
                    return
                }
                self.synchronizeTimelineEditingTargetAfterPlayheadScrub(
                    committedFrame: frame,
                    source: "timeline_trackpad"
                )
            }
        }
    }

    private func logTimelineVisibleFollowSample(
        source: String,
        targetFrame: Int,
        finished: Bool,
        callbackStartedUptime: TimeInterval,
        beforeVideoFrame: Int,
        beforeViewportOffsetX: CGFloat,
        beforeNavigationFocusFrame: Int?,
        beforeScrollFollowSource: SubtitleEditorScrollFollowSource,
        expectedScrollFollowSource: SubtitleEditorScrollFollowSource
    ) {
        let afterViewportOffsetX = timelineViewportState.contentOffsetX
        let afterNavigationFocusFrame = timelineNavigationFocusFrame
        let afterScrollFollowSource = subtitleEditorScrollFollowSource
        logEditorInteractionTrace(
            action: "timeline_visible_follow_sample",
            phase: finished ? "ended" : "changed",
            source: source,
            fields: [
                "visible_follow_contract": .string("procreate_immediate_first_response"),
                "trackpad_global_canvas_pan_sensitivity": .double(
                    Double(TimelineTrackpadView.globalCanvasPanSensitivity)
                ),
                "trackpad_global_canvas_pan_sensitivity_contract": .string("damped_0.32"),
                "target_frame": .int(targetFrame),
                "finished": .bool(finished),
                "follow_dispatch_elapsed_ms": .double(
                    max(0, (ProcessInfo.processInfo.systemUptime - callbackStartedUptime) * 1_000)
                ),
                "video_frame_before": .int(beforeVideoFrame),
                "video_frame_observed_after_dispatch": .int(videoState.currentFrame),
                "video_frame_observed_delta": .int(videoState.currentFrame - beforeVideoFrame),
                "timeline_navigation_focus_before": .int(beforeNavigationFocusFrame ?? -1),
                "timeline_navigation_focus_after": .int(afterNavigationFocusFrame ?? -1),
                "timeline_navigation_focus_delta_to_target": .int(
                    afterNavigationFocusFrame.map { abs($0 - targetFrame) } ?? -1
                ),
                "timeline_navigation_focus_matches_target": .bool(
                    afterNavigationFocusFrame == targetFrame
                ),
                "timeline_viewport_offset_before": .double(Double(beforeViewportOffsetX)),
                "timeline_viewport_offset_after": .double(Double(afterViewportOffsetX)),
                "timeline_viewport_offset_delta": .double(
                    Double(afterViewportOffsetX - beforeViewportOffsetX)
                ),
                "scroll_follow_source_before": .string("\(beforeScrollFollowSource)"),
                "scroll_follow_source_after": .string("\(afterScrollFollowSource)"),
                "scroll_follow_source_expected": .string("\(expectedScrollFollowSource)"),
                "scroll_follow_source_matches_expected": .bool(
                    afterScrollFollowSource == expectedScrollFollowSource
                )
            ],
            flush: finished
        )
    }
}
