import CoreGraphics
import SwiftUI
import UIKit

extension EditorCanvasView {
    func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        beginSubtitleEditorTextEditing(
            segmentID,
            syncPlayback: false,
            recenterSelection: false
        )
    }

    func beginSubtitleEditorTextEditing(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool
    ) {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        focusSubtitleSliceEditTarget(source: "subtitle_editor_text_edit")
        beginSubtitleTextEditingCommon(
            segmentID,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection,
            focusTokenPrefix: "subtitle-editor-edit",
            mode: .editingSubtitleEditor(segmentID: segmentID),
            onPrepare: {
                self.handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: false)
            }
        )
    }

    func handleSubtitleEditorTextFocusChanged(segmentID: UUID, focused: Bool) {
        handleTextFocusChanged(segmentID: segmentID, focused: focused, mode: .subtitleEditor)
    }

    func endSubtitleEditorTextEditingForVideoWidgetTouch() -> Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    var shouldCaptureVideoWidgetTouchForEditingDismiss: Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    func togglePlaybackFromSubtitleEditingTimeline() {
        let willStartPlayback = !isPlaying
        clearTimelineNavigationFocusForPlaybackIfNeeded(
            willStartPlayback: willStartPlayback,
            source: "timeline"
        )
        let shouldPreserveEditingContext =
            editingTimelineSubtitleID != nil
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
            || textInputNavigationController.hasAnyActiveTextInputRegistration
        let shouldOpenKeyboardNavigationInteraction =
            shouldPreserveEditingContext
            && !textInputNavigationController.isKeyboardNavigationInteractionActive
        logEditorInteractionTrace(
            action: "timeline_playback_toggle",
            phase: shouldPreserveEditingContext ? "editing_route" : "normal_fallback",
            source: "timeline",
            fields: [
                "will_preserve_editing_context": .bool(shouldPreserveEditingContext),
                "will_open_keyboard_navigation_interaction": .bool(shouldOpenKeyboardNavigationInteraction),
                "will_start_playback": .bool(willStartPlayback),
                "interaction_mode": .string(TimelineInteractionMode.subtitleEditing.rawValue),
                "preserved_editing_session": .bool(shouldPreserveEditingContext),
                "active_subtitle_sync_source": .string("PlaybackSubtitleSync")
            ],
            flush: true
        )
        if shouldOpenKeyboardNavigationInteraction {
            beginKeyboardNavigationInteraction()
        }
        if shouldPreserveEditingContext {
            onTogglePlaybackPreservingEditing()
        } else {
            onTogglePlayback()
        }
        if !willStartPlayback {
            handlePlaybackStateChangedForTimelineTextFocus(isPlaying: false)
        }
        if shouldOpenKeyboardNavigationInteraction {
            DispatchQueue.main.async {
                endKeyboardNavigationInteraction()
            }
        }
    }

    func dismissActiveSubtitleEditor() {
        let previousSession = editorMode.activeEditingSession
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "dismiss_active_subtitle_editor_requested",
            source: "subtitle_editor",
            fields: [
                "ui_mode_transition": .string("editing -> normal"),
                "previous_editor_mode": .string(previousSession.map { "\($0.surface)" } ?? "normal"),
                "new_editor_mode": .string("normal"),
                "mode_transition_reason": .string("dismiss_active_subtitle_editor"),
                "previous_editing_surface": .string(previousSession.map { "\($0.surface)" } ?? ""),
                "previous_editing_focus_state": .string(previousSession.map { "\($0.focusState)" } ?? ""),
                "previous_editing_target_id": .string(previousSession?.targetSegmentID.uuidString ?? ""),
                "dismiss_preserves_explicit_keyboard_hide": .bool(
                    textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                ),
                "dismiss_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                )
            ],
            flush: true
        )
        cancelDeferredSubtitleEditTextFocus()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        subtitleEditTextFocusTargetID = nil
        preservedPendingTimelineFocusSegmentID = nil
        preservedPendingTimelineFocusUptime = 0
        keyboardWasVisibleDuringTextEditingSession = false
        clearTimelineNavigationFocusForEditingExit(
            reason: "dismiss_active_subtitle_editor",
            source: "subtitle_editor"
        )
        textInputNavigationController.clear(
            preservingExplicitKeyboardHide: textInputNavigationController.isExplicitKeyboardHideSuppressionActive
        )
        editorMode = .normal(selectedID: selectedSubtitleID)
        timelineNavigationFocusFrame = nil
        timelineSelectionFocusToken = nil
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "dismiss_active_subtitle_editor_committed",
            source: "subtitle_editor",
            fields: [
                "ui_mode_transition": .string("editing -> normal"),
                "previous_editor_mode": .string(previousSession.map { "\($0.surface)" } ?? "normal"),
                "new_editor_mode": .string("normal"),
                "mode_transition_reason": .string("dismiss_active_subtitle_editor"),
                "previous_editing_target_id": .string(previousSession?.targetSegmentID.uuidString ?? ""),
                "selected_after_dismiss_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "dismiss_boundary_drag_active_after_clear": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                )
            ],
            flush: true
        )
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    func subtitleEditorWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        liftedSegmentsFrame: CGRect?
    ) -> CGRect? {
        guard var frame = widgetFrame(for: .subtitleEditor, from: specs, topReservedHeight: topReservedHeight) else {
            return nil
        }
        if keyboardHeight > 80 {
            if isSubtitleEditorTextFocused || editingSubtitleEditorID != nil {
                frame = subtitleEditorKeyboardClampedFrame(
                    frame,
                    topReservedHeight: topReservedHeight,
                    containerHeight: containerHeight
                )
            } else if editingTimelineSubtitleID != nil, let segmentsFrame = liftedSegmentsFrame {
                let maxAllowedHeight = segmentsFrame.origin.y - frame.origin.y - 8
                if maxAllowedHeight > 0 {
                    frame.size.height = min(frame.height, maxAllowedHeight)
                }
            }
        }
        return frame
    }

    func subtitleEditorKeyboardClampedFrame(
        _ frame: CGRect,
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> CGRect {
        KeyboardNavigationOverlayPolicy.subtitleEditorKeyboardClampedFrame(
            frame,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight,
            keyboardHeight: keyboardHeight
        )
    }
}
