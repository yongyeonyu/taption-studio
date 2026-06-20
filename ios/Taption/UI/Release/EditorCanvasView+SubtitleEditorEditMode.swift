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

    func dismissActiveSubtitleEditor(clearSelection: Bool = false) {
        let explicitHideSegmentID = editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? selectedSubtitleID
        if clearSelection {
            textInputNavigationController.beginExplicitKeyboardHideRequest(for: explicitHideSegmentID)
        }
        cancelDeferredSubtitleEditTextFocus()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        isTimelineNavigationScrubActive = false
        preservesTextEditingDuringActiveTimelineNavigation = false
        preservedTimelineEditingTargetDuringNavigation = nil
        subtitleEditTextFocusTargetID = nil
        keyboardWasVisibleDuringTextEditingSession = false
        textInputNavigationController.clear(
            preservingExplicitKeyboardHide: clearSelection
                || textInputNavigationController.hasPendingExplicitKeyboardHide
        )
        editorMode = .normal(selectedID: clearSelection ? nil : selectedSubtitleID)
        if clearSelection {
            textInputNavigationController.markExplicitKeyboardHideDismissedEditingBeforeDidHide()
            onClearSubtitleSelection()
        } else {
            onClearPlaybackSelectionPreservation()
        }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    func togglePlaybackUsingSharedFocusSync() {
        if editorMode.isEditing {
            let editingSegmentID = editingTimelineSubtitleID
                ?? editingSubtitleEditorID
                ?? selectedSubtitleID
            textInputNavigationController.clearExplicitKeyboardHideForUserInitiatedEditing()
            textInputNavigationController.keepKeyboardRetentionActive()
            suppressTextEditingTransferForTimelineNavigationUntil = 0
            suppressTimelineInlineTextFocusDuringUserNavigation = false
            isTimelineNavigationScrubActive = false
            preservesTextEditingDuringActiveTimelineNavigation = false
            preservedTimelineEditingTargetDuringNavigation = nil
            subtitleEditorScrollFollowSource = .editorSelection
            keyboardHideBeganWithActiveTextInput = false
            if keyboardHeight > 80 {
                keyboardWasVisibleDuringTextEditingSession = true
            }
            logEditorInteractionTrace(
                action: "video_playback_toggle",
                phase: "preserved_editing_for_shared_focus_sync",
                source: "editor",
                fields: [
                    "editing_segment_id": .string(editingSegmentID?.uuidString ?? ""),
                    "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                    "keyboard_visible": .bool(keyboardHeight > 80),
                    "cleared_navigation_transfer_suppression": .bool(true),
                    "keeps_timeline_editing": .bool(editingTimelineSubtitleID != nil),
                    "keeps_subtitle_editor_editing": .bool(editingSubtitleEditorID != nil)
                ],
                flush: true
            )
        }
        onClearPlaybackSelectionPreservation()
        onTogglePlayback(false)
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
