import SwiftUI

nonisolated enum TimelinePlayheadDragInputSource: String, Sendable {
    case touchWidget = "timeline_trackpad"
    case waveformPanel = "waveform_panel"
    case waveformPlayhead = "waveform_playhead"
    case globalCanvas = "global_canvas"

    var editingTargetSource: String { "\(rawValue)_drag" }

    var skimmingSurface: NLEDragSkimmingSurface {
        switch self {
        case .touchWidget:
            return .widgetPlayheadDrag
        case .waveformPanel, .waveformPlayhead:
            return .waveformDrag
        case .globalCanvas:
            return .globalCanvasDrag
        }
    }
}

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
        editorModeTransitionStore.updateEditingSession(
            editorMode.updatingFocusState(
                hasActiveTextEditingRegistrationForKeyboardPreservation
                    ? editorMode.activeEditingSession?.focusState ?? .keyboardRetained
                    : .keyboardRetained
            )
        )
        logEditorInteractionTrace(
            action: "stale_text_editing_state_reset",
            phase: "preserved_non_terminal",
            source: source,
            fields: [
                "reason": .string(reason),
                "terminal_exit": .bool(false),
                "editing_session_preserved": .bool(true)
            ],
            flush: true
        )
        return false
    }

    func togglePlaybackFromNormalTimeline(source: String = "timeline") {
        TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(.normal)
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

    // 절대 계약: 이 스크럽은 고정 중앙 플레이헤드를 움직이지 않는다.
    // 입력된 동일 프레임으로 룰러·파형·클립·자막 세그먼트·자막 에디터·
    // 비디오 프리뷰를 같은 interaction update 안에서 함께 이동/포커싱한다.
    // release-only 동기화, 두 개의 선택 하이라이트, 텍스트 없는 세그먼트는 실패다.
    func scrubGlobalCanvasTimelineNavigation(toFrame frame: Int, finished: Bool) {
        scrubGlobalCanvasTimelineNavigation(
            toFrame: frame,
            finished: finished,
            forcesExactFrame: false
        )
    }

    /// A subtitle reorder commit owns an exact document frame. Keep the same
    /// synchronous global-canvas publication path, but make exactness explicit
    /// instead of relying on the current drag-skimming policy configuration.
    func commitSubtitleMoveTimelineNavigation(toFrame frame: Int) {
        scrubGlobalCanvasTimelineNavigation(
            toFrame: frame,
            finished: true,
            forcesExactFrame: true
        )
    }

    private func scrubGlobalCanvasTimelineNavigation(
        toFrame frame: Int,
        finished: Bool,
        forcesExactFrame: Bool
    ) {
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
        logEditorInteractionSample(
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
        // 삭제 금지 - 이 표면도 고정 중앙 플레이헤드 아래에서 타임라인과
        // 선택을 같은 프레임으로 동기화하며, 가장자리 동작도 위젯과 동일하다.
        timelineSelectionFocusToken = nil
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            false,
            forcesExactFrame
                || !NLEDragSkimmingPolicy.allowsVADSnapping(
                    for: .globalCanvasDrag
                ),
            usesOverviewSeekThrottle
        )
        if editorMode.isEditing,
           let targetID = editableSubtitleID(at: frame) {
            // This surface is only ever reached from a live drag callback, and
            // its release commit below owns the single caret acquisition.
            _ = synchronizeTimelineEditingTargetDuringPlayheadNavigation(
                to: targetID,
                source: "global_canvas_drag",
                caretOwnership: .scrubGestureCommit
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
                // IMPORTANT!! A retained text row may be between UIKit
                // registrations during this release callback. Timeline drag is
                // never an implicit edit-exit command, so do not reinterpret
                // that transient window as a request to enter normal mode.
                self.synchronizeTimelineEditingTargetAfterPlayheadScrub(
                    committedFrame: frame,
                    source: "global_canvas"
                )
            }
        }
    }

    // 절대 계약: 웨이브폼과 터치 위젯 드래그는 이 함수 하나만 사용하며
    // 고정 중앙 플레이헤드를 움직이지 않는다.
    // 매 입력 프레임마다 룰러·파형·클립·자막 세그먼트(텍스트 포함)·
    // 자막 에디터와 클립/자막 하이라이트·비디오 프리뷰를 하나의
    // 프로젝트 프레임으로 즉시 이동/포커싱해야 한다.
    // 드래그 종료까지 기다리거나 선택이 둘로 보이는 경로로 바꾸지 않는다.
    func scrubTrackpadPlayheadTimelineNavigation(
        toFrame frame: Int,
        finished: Bool,
        inputSource: TimelinePlayheadDragInputSource
    ) {
        let _ = logKeyboardLifecycleFunction()
        let targetFrame = frame
        // Owner (07-18 final): touch-widget scrubbing preserves the active
        // editing session and software keyboard.
        if editorMode.isEditing {
            textInputNavigationController.keepKeyboardRetentionActive()
            suppressTimelineInlineTextFocusDuringUserNavigation = !finished
        }
        if TimelineTrackpadGesturePolicy.isFullSurfaceVisualActive(
            finished: finished
        ), !isPlayheadMovementVisualActive {
            // IMPORTANT!! A normal trackpad pan does not enter the dedicated
            // playhead-handle movement mode. Arm the complete retained surface
            // once at the first changed input; never write this state on every
            // frame. Per-frame work remains one render-clock/CALayer transform.
            isPlayheadMovementVisualActive = true
        }
        let followDispatchStarted = ProcessInfo.processInfo.systemUptime
        let beforeVideoFrame = videoState.currentFrame
        let beforeViewportOffsetX = timelineViewportState.contentOffsetX
        let beforeNavigationFocusFrame = timelineNavigationFocusFrame
        let beforeScrollFollowSource = subtitleEditorScrollFollowSource
        releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
            reason: "shared_playhead_drag",
            source: inputSource.rawValue
        )
        logEditorInteractionSample(
            action: "timeline_scrub",
            phase: finished ? "ended" : "changed",
            source: inputSource.rawValue,
            fields: [
                "target_frame": .int(targetFrame),
                "finished": .bool(finished),
                "uses_zoomed_viewport": .bool(!timelineZoomState.isFitToView),
                "uses_overview_seek_throttle": .bool(false),
                "nle_drag_surface": .string("\(inputSource.skimmingSurface)"),
                "frame_mapping": .string("touch_widget_translated_frame"),
                "editing_session_preserved": .bool(editorMode.isEditing),
                "keyboard_dismiss_allowed": .bool(false),
                "keyboard_drag_contract": .string("preserve_until_explicit_user_hide")
            ],
            flush: finished
        )
        timelineNavigationFocusFrame = targetFrame
        subtitleEditorScrollFollowSource = .timelineTrackpad
        // 삭제 금지: 웨이브폼과 터치 위젯 드래그의 단일 동기화 경로다.
        // 플레이헤드는 중앙에 고정되고 모든 타임라인 콘텐츠가 그 아래에서
        // 함께 이동한다.
        onScrubTimelineNavigationToFrame(
            targetFrame,
            finished,
            !timelineZoomState.isFitToView,
            true,
            !NLEDragSkimmingPolicy.allowsVADSnapping(
                for: inputSource.skimmingSurface
            ),
            false
        )
        // Keep the logical edit target synchronized while the finger is down.
        // The visible first-responder hand-off is completed on release, which
        // preserves the software keyboard without focus flicker.
        if editorMode.isEditing,
           let targetID = editableSubtitleID(at: targetFrame) {
            // Same as the global canvas: a widget drag callback, whose release
            // commit below owns the single caret acquisition.
            _ = synchronizeTimelineEditingTargetDuringPlayheadNavigation(
                to: targetID,
                source: inputSource.editingTargetSource,
                caretOwnership: .scrubGestureCommit
            )
        }
        logTimelineVisibleFollowSample(
            source: inputSource.rawValue,
            targetFrame: targetFrame,
            finished: finished,
            callbackStartedUptime: followDispatchStarted,
            beforeVideoFrame: beforeVideoFrame,
            beforeViewportOffsetX: beforeViewportOffsetX,
            beforeNavigationFocusFrame: beforeNavigationFocusFrame,
            beforeScrollFollowSource: beforeScrollFollowSource,
            expectedScrollFollowSource: .timelineTrackpad
        )
        if finished {
            isPlayheadMovementVisualActive = false
            suppressTextEditingTransferForTimelineNavigationUntil = 0
            DispatchQueue.main.async {
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                // IMPORTANT!! Preserve edit mode across the final retained-row
                // handoff. A physical drag release is not a keyboard-hide or
                // editing-exit action even if the text view is remounting.
                self.synchronizeTimelineEditingTargetAfterPlayheadScrub(
                    committedFrame: targetFrame,
                    source: inputSource.rawValue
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
        var fields: [String: AutomationLogValue] = [
            "visible_follow_contract": .string("full_surface_same_project_frame"),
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
            "video_frame_field_scope": .string("committed_model_not_preview_pixel"),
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
            "viewport_field_scope": .string("release_persistence_not_live_presentation"),
            "full_surface_visual_active": .bool(isPlayheadMovementVisualActive),
            "scroll_follow_source_before": .string("\(beforeScrollFollowSource)"),
            "scroll_follow_source_after": .string("\(afterScrollFollowSource)"),
            "scroll_follow_source_expected": .string("\(expectedScrollFollowSource)"),
            "scroll_follow_source_matches_expected": .bool(
                afterScrollFollowSource == expectedScrollFollowSource
            )
        ]
        #if DEBUG
        let waveformPresentation =
            TimelineRetainedContentPresentationProbe.shared.snapshot(
                surfaceRole: "waveform_panel"
            )
        let subtitlePresentation =
            TimelineRetainedContentPresentationProbe.shared.snapshot(
                surfaceRole: "subtitle_frame_track"
            )
        let presentationTolerance: CGFloat = 0.5
        let waveformAppliedRequestedOffset =
            abs(
                waveformPresentation.appliedOffsetX
                    - waveformPresentation.requestedOffsetX
            ) <= presentationTolerance
        let subtitleAppliedRequestedOffset =
            abs(
                subtitlePresentation.appliedOffsetX
                    - subtitlePresentation.requestedOffsetX
            ) <= presentationTolerance
        let retainedFramesMatchTarget =
            waveformPresentation.appliedFrame == targetFrame
            && subtitlePresentation.appliedFrame == targetFrame
        let retainedOffsetsMatch =
            abs(
                waveformPresentation.appliedOffsetX
                    - subtitlePresentation.appliedOffsetX
            ) <= presentationTolerance
        let retainedTimelineSurfacesPassed =
            retainedFramesMatchTarget
            && waveformAppliedRequestedOffset
            && subtitleAppliedRequestedOffset
            && retainedOffsetsMatch
        fields["retained_waveform_frame"] = .int(
            waveformPresentation.appliedFrame
        )
        fields["retained_subtitle_frame"] = .int(
            subtitlePresentation.appliedFrame
        )
        fields["retained_waveform_applied_offset_x"] = .double(
            Double(waveformPresentation.appliedOffsetX)
        )
        fields["retained_waveform_requested_offset_x"] = .double(
            Double(waveformPresentation.requestedOffsetX)
        )
        fields["retained_subtitle_applied_offset_x"] = .double(
            Double(subtitlePresentation.appliedOffsetX)
        )
        fields["retained_subtitle_requested_offset_x"] = .double(
            Double(subtitlePresentation.requestedOffsetX)
        )
        fields["retained_frames_match_target"] = .bool(
            retainedFramesMatchTarget
        )
        fields["retained_offsets_match"] = .bool(retainedOffsetsMatch)
        fields["retained_timeline_surfaces_passed"] = .bool(
            retainedTimelineSurfacesPassed
        )
        fields["release_only_visual_failure"] = .bool(
            !finished && !retainedTimelineSurfacesPassed
        )
        fields["video_preview_pixel_scope"] = .string(
            "requires_physical_screen_observation"
        )
        #endif
        logEditorInteractionSample(
            action: "timeline_visible_follow_sample",
            phase: finished ? "ended" : "changed",
            source: source,
            fields: fields,
            flush: finished
        )
    }
}
