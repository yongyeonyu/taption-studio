import CoreGraphics
import SwiftUI

extension EditorCanvasView {
    func beginTimelineSubtitleTextEditing(_ segmentID: UUID) {
        beginTimelineSubtitleTextEditing(
            segmentID,
            syncPlayback: true,
            recenterSelection: true
        )
    }

    func beginTimelineSubtitleTextEditing(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool
    ) {
        beginSubtitleTextEditingCommon(
            segmentID,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection,
            focusTokenPrefix: "timeline-edit",
            mode: .editingTimeline(segmentID: segmentID),
            onPrepare: {
                self.handleTimelineUserNavigationStarted()
            }
        )
    }

    func beginTrackpadSubtitleTextEditing() {
        guard let segmentID = trackpadEditableSubtitleID else { return }
        beginTimelineSubtitleTextEditing(segmentID)
    }

    func endInlineTextEditingForTouchWidgetTouch() -> Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    func prepareForTimelineSubtitleSelection() {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        editorMode = .normal(selectedID: selectedSubtitleID)
        pendingVideoFrameJumpDraft = nil
    }

    func touchSelectTimelineSubtitleSegment(_ segmentID: UUID) {
        prepareForTimelineSubtitleSelection()
        onSelectSubtitle(segmentID)
    }

    func selectTimelineSubtitleSegment(_ segmentID: UUID, preferredFrame: Int?) {
        prepareForTimelineSubtitleSelection()
        onSelectSubtitleWithPlayhead(segmentID, preferredFrame)
    }

    var trackpadEditableSubtitleID: UUID? {
        TimelineTrackpadEditTarget.segmentID(
            in: timelineSubtitles,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: activeSubtitleID,
            currentFrame: videoState.currentFrame,
            fps: videoState.normalizedFPS
        )
    }

    func handleTimelineTextFocusChanged(segmentID: UUID, focused: Bool) {
        handleTextFocusChanged(segmentID: segmentID, focused: focused, mode: .timeline)
    }

    func selectAdjacentSubtitle(direction: KeyboardNavigationOverlayVerticalDirection) {
        guard let currentID = selectedSubtitleID ?? activeSubtitleID ?? editorSubtitles.first(where: { !$0.isGap })?.id else {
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
            KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftedFrame(
                frame,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight,
                keyboardHeight: keyboardHeight,
                focusedVisibleHeight: subtitleSegmentKeyboardLiftVisibleHeight(forPanelHeight: frame.height),
                isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
                editingSubtitleEditorID: editingSubtitleEditorID,
                isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
                editingTimelineSubtitleID: editingTimelineSubtitleID
            )
        }
    }

    func subtitleSegmentKeyboardLiftVisibleHeight(forPanelHeight panelHeight: CGFloat) -> CGFloat {
        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(
            for: editorInterfaceSettings
        )
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: panelHeight,
            trackHeightOverride: segmentBlockHeight + 6,
            isPlaybackWidgetAtTop: editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
        )
        return metrics.keyboardLiftVisibleHeight
    }
}
