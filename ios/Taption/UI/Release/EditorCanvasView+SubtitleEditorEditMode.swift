import CoreGraphics
import SwiftUI
import UIKit

extension EditorCanvasView {
    func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        beginSubtitleEditorTextEditing(
            segmentID,
            syncPlayback: true,
            recenterSelection: true
        )
    }

    func beginSubtitleEditorTextEditing(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool
    ) {
        beginTimelineSubtitleTextEditing(
            segmentID,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection
        )
    }

    func handleSubtitleEditorTextFocusChanged(segmentID: UUID, focused: Bool) {
        handleTextFocusChanged(segmentID: segmentID, focused: focused, mode: .timeline)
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
                "interaction_mode": .string(TimelineInteractionMode.subtitleEditing.rawValue)
            ],
            flush: true
        )
        if shouldOpenKeyboardNavigationInteraction {
            beginKeyboardNavigationInteraction()
        }
        onTogglePlayback()
        if shouldOpenKeyboardNavigationInteraction {
            DispatchQueue.main.async {
                endKeyboardNavigationInteraction()
            }
        }
    }

    func dismissActiveSubtitleEditor() {
        cancelDeferredSubtitleEditTextFocus()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        subtitleEditTextFocusTargetID = nil
        keyboardWasVisibleDuringTextEditingSession = false
        clearTimelineNavigationFocusForEditingExit(
            reason: "dismiss_active_subtitle_editor",
            source: "subtitle_editor"
        )
        textInputNavigationController.clear(
            preservingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide
        )
        editorMode = .normal(selectedID: selectedSubtitleID)
        timelineNavigationFocusFrame = nil
        timelineSelectionFocusToken = nil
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
