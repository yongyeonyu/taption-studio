import CoreGraphics
import SwiftUI

extension EditorCanvasView {
    var allowsSubtitleTimelineEditingAtCurrentZoom: Bool {
        guard !isDocumentEditingBlocked else { return false }
        let duration = videoState.duration > 0
            ? videoState.duration
            : Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
        return timelineZoomState.allowsTimelineEditing(
            totalDuration: duration,
            detailWindowDuration: editorInterfaceSettings.zoomWindowDurationSeconds
        )
    }

    func beginTimelineSubtitleTextEditing(_ segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        guard !isDocumentEditingBlocked else { return }
        guard editorMode.isEditing else {
            logEditorInteractionTrace(
                action: "text_editing",
                phase: "retarget_rejected_without_active_session",
                source: "timeline-edit",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        beginTimelineSubtitleTextEditing(
            segmentID,
            syncPlayback: false,
            recenterSelection: false,
            admission: .retarget(.sessionContinuation)
        )
    }

    func beginTimelineSubtitleTextEditing(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool,
        immediateFocus: Bool = false,
        admission: SubtitleEditingAdmission = .retarget(.sessionContinuation)
    ) {
        let _ = logKeyboardLifecycleFunction()
        // A canonical edit admission stays valid at the current presentation
        // zoom. Normal-mode boundary editing remains protected by the detail
        // gate; entering text edit mode must not mutate zoom to pass it.
        guard !isDocumentEditingBlocked,
              allowsSubtitleTimelineEditingAtCurrentZoom
            || editorModeTransitionStore.canAdmitEditing(admission) else {
            return
        }
        focusSubtitleSliceEditTarget(source: "subtitle_text_edit")
        beginSubtitleTextEditingCommon(
            segmentID,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection,
            immediateTimelineFocus: immediateFocus,
            focusTokenPrefix: "timeline-edit",
            mode: .editingTimeline(segmentID: segmentID),
            admission: admission,
            onPrepare: {
                self.handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: false)
            }
        )
    }

    func endInlineTextEditingForTouchWidgetTouch() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    func prepareForTimelineSubtitleSelection() {
        let _ = logKeyboardLifecycleFunction()
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        if editorMode.activeEditingSession != nil {
            preserveKeyboardForLockedEditingIfNeeded()
        } else if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        pendingVideoFrameJumpDraft = nil
    }

    func touchSelectTimelineSubtitleSegment(_ segmentID: UUID) {
        focusSubtitleSliceEditTarget(source: "subtitle_segment_touch")
        prepareForTimelineSubtitleSelection()
        onSelectSubtitle(segmentID)
    }

    func selectTimelineSubtitleSegment(_ segmentID: UUID, preferredFrame: Int?) {
        focusSubtitleSliceEditTarget(source: "subtitle_segment_select")
        prepareForTimelineSubtitleSelection()
        onSelectSubtitleWithPlayhead(segmentID, preferredFrame)
    }

    func handleTimelineTextFocusChanged(segmentID: UUID, focused: Bool) {
        let _ = logKeyboardLifecycleFunction()
        handleTextFocusChanged(segmentID: segmentID, focused: focused, mode: .timeline)
    }

    func selectAdjacentSubtitle(direction: KeyboardNavigationOverlayVerticalDirection) {
        guard let currentID = selectedSubtitleID ?? activeSubtitleID ?? editorSubtitles.first?.id else {
            return
        }
        if let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
            in: editorSubtitles,
            currentID: currentID,
            direction: direction
        ) {
            selectTimelineSubtitleSegment(targetID, preferredFrame: nil)
        }
    }

    func subtitleSegmentsWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .subtitleSegments, from: specs, topReservedHeight: topReservedHeight).map { frame in
            return KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftedFrame(
                frame,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight,
                keyboardHeight: keyboardHeight,
                focusedVisibleHeight: subtitleSegmentKeyboardLiftVisibleHeight(
                    forPanelHeight: frame.height,
                    isLandscape: frame.width > containerHeight
                ),
                isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
                editingSubtitleEditorID: editingSubtitleEditorID,
                isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
                editingTimelineSubtitleID: editingTimelineSubtitleID
            )
        }
    }

    func subtitleSegmentKeyboardLiftVisibleHeight(
        forPanelHeight panelHeight: CGFloat,
        isLandscape: Bool = false
    ) -> CGFloat {
        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(
            for: editorInterfaceSettings
        )
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: panelHeight,
            trackHeightOverride: segmentBlockHeight + 6,
            isPlaybackWidgetAtTop: !clipReorderModePresentation.isActive
                && effectiveEditorInterfaceSettings.playbackWidgetPosition.usesTopPlaybackLane
        )
        guard isLandscape,
              keyboardHeight > 80,
              editingTimelineSubtitleID != nil else {
            return metrics.keyboardLiftVisibleHeight
        }
        return metrics.landscapeKeyboardLiftVisibleHeight
    }
}
