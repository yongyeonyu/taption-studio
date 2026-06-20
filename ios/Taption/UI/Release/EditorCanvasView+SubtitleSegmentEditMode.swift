import CoreGraphics
import SwiftUI

extension EditorCanvasView {
    func beginTimelineSubtitleTextEditing(_ segmentID: UUID, preferredFrame: Int? = nil) {
        beginTimelineSubtitleTextEditing(
            segmentID,
            preferredFrame: preferredFrame,
            syncPlayback: true,
            recenterSelection: true
        )
    }

    func beginTimelineSubtitleTextEditing(
        _ segmentID: UUID,
        preferredFrame: Int? = nil,
        syncPlayback: Bool,
        recenterSelection: Bool
    ) {
        beginSubtitleTextEditingCommon(
            segmentID,
            preferredFrame: preferredFrame,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection,
            focusTokenPrefix: "timeline-edit",
            mode: .editingTimeline(segmentID: segmentID),
            onPrepare: {
                self.handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: false)
            }
        )
    }

    func beginTrackpadSubtitleTextEditing(at frame: Int? = nil) {
        let segmentID = trackpadEditableSubtitleID(at: frame)
        guard let segmentID else { return }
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
        subtitleEditorScrollFollowSource = .editorSelection
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        isTimelineNavigationScrubActive = false
        preservesTextEditingDuringActiveTimelineNavigation = false
        preservedTimelineEditingTargetDuringNavigation = nil
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        if keepsKeyboardLockedDuringTextEditing {
            preserveKeyboardForLockedEditingIfNeeded()
        } else {
            editorMode = .normal(selectedID: selectedSubtitleID)
        }
        pendingVideoFrameJumpDraft = nil
    }

    func touchSelectTimelineSubtitleSegment(_ segmentID: UUID) {
        let currentEditingID = editingTimelineSubtitleID
            ?? textInputNavigationController.keyboardNavigationCurrentSegmentID(fallback: selectedSubtitleID)
        if let currentEditingID,
           currentEditingID != segmentID,
           editorMode.isEditing {
            textInputNavigationController.prepareSubtitleEditorTransfer(
                to: segmentID,
                preserveKeyboard: true
            )
            beginTimelineSubtitleTextEditing(segmentID)
            return
        }
        prepareForTimelineSubtitleSelection()
        onSelectSubtitle(segmentID)
    }

    func selectTimelineSubtitleSegment(_ segmentID: UUID, preferredFrame: Int?) {
        prepareForTimelineSubtitleSelection()
        onSelectSubtitleWithPlayhead(segmentID, preferredFrame)
    }

    var trackpadEditableSubtitleID: UUID? {
        trackpadEditableSubtitleID(at: nil)
    }

    func trackpadEditableSubtitleID(at frame: Int?) -> UUID? {
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        return TimelineTrackpadEditTarget.segmentID(
            in: subtitles,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: activeSubtitleID,
            currentFrame: frame ?? videoState.currentFrame,
            fps: videoState.normalizedFPS,
            preferredFrame: frame
        )
    }

    func handleTimelineTextFocusChanged(segmentID: UUID, focused: Bool) {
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
            let waveformFrame = widgetFrame(for: .waveform, from: specs, topReservedHeight: topReservedHeight)
            return KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftedFrame(
                frame,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight,
                keyboardHeight: keyboardHeight,
                focusedVisibleHeight: subtitleSegmentKeyboardLiftVisibleHeight(
                    forPanelHeight: frame.height,
                    waveformHeight: waveformFrame?.height ?? 0,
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
        waveformHeight: CGFloat = 0,
        isLandscape: Bool = false
    ) -> CGFloat {
        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(
            for: editorInterfaceSettings
        )
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: panelHeight,
            trackHeightOverride: segmentBlockHeight + 6,
            isPlaybackWidgetAtTop: editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
        )
        guard isLandscape,
              keyboardHeight > 80,
              editingTimelineSubtitleID != nil else {
            return metrics.keyboardLiftVisibleHeight
        }
        return metrics.landscapeKeyboardLiftVisibleHeight
    }
}
