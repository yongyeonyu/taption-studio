import SwiftUI

extension EditorCanvasView {
    func releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
        reason: String,
        source: String
    ) {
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
                "had_suppressed_inline_focus": .bool(hadSuppressedInlineFocus)
            ],
            flush: true
        )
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
        let isStartingSession = !isGlobalCanvasScrubSessionActive
        if isStartingSession {
            isGlobalCanvasScrubSessionActive = true
            releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
                reason: "global_canvas_scrub",
                source: "global_canvas"
            )
        }
        if !finished, lastGlobalCanvasScrubFrame == frame {
            return
        }
        lastGlobalCanvasScrubFrame = frame
        if editingTimelineSubtitleID != nil || isTimelineSubtitleTextFocused {
            suppressTimelineInlineTextFocusDuringUserNavigation = !finished
        }
        if isStartingSession || finished {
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
        }
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .globalCanvas
        // CORE UX: global canvas drag and touch-widget drag must stay on the same navigation path.
        // During drag, preview and segment highlight both stay live; text focus transfer
        // remains deferred until release by suppressTimelineInlineTextFocusDuringUserNavigation.
        timelineSelectionFocusToken = nil
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            false,
            false,
            true
        )
        if finished {
            isGlobalCanvasScrubSessionActive = false
            lastGlobalCanvasScrubFrame = nil
            suppressTextEditingTransferForTimelineNavigationUntil = 0
            DispatchQueue.main.async {
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                self.synchronizeTimelineEditingTargetAfterPlayheadScrub(source: "global_canvas")
            }
        }
    }

    func scrubTrackpadPlayheadTimelineNavigation(toFrame frame: Int, finished: Bool) {
        let isStartingSession = !isTrackpadPlayheadScrubSessionActive
        if isStartingSession {
            isTrackpadPlayheadScrubSessionActive = true
            releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(
                reason: "trackpad_playhead_scrub",
                source: "timeline_trackpad"
            )
        }
        if !finished, lastTrackpadPlayheadScrubFrame == frame {
            return
        }
        lastTrackpadPlayheadScrubFrame = frame
        if isStartingSession || finished {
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
        }
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .timelineTrackpad
        // 삭제 금지: 현재 터치 위젯 드래그 시나리오는 이 경로가 정답이다.
        // 드래그 중에는 플레이헤드가 따라오고, 사용자가 기대하는 현재 iPad UX와 일치한다.
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            true,
            true,
            true
        )
        if finished {
            isTrackpadPlayheadScrubSessionActive = false
            lastTrackpadPlayheadScrubFrame = nil
            suppressTextEditingTransferForTimelineNavigationUntil = 0
            DispatchQueue.main.async {
                self.suppressTimelineInlineTextFocusDuringUserNavigation = false
                self.synchronizeTimelineEditingTargetAfterPlayheadScrub(source: "timeline_trackpad")
            }
        }
    }
}
