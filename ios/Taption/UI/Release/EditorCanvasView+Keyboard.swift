import SwiftUI

extension EditorCanvasView {
    func updateKeyboardHeight(from notification: Notification) {
        guard let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            keyboardHeight = 0
            return
        }
        let height = keyboardFrame.height
        keyboardHeight = height
    }

    @ViewBuilder
    func keyboardNavigationOverlay(containerSize: CGSize) -> some View {
        Group {
            if let activeKeyboardNavigationMode {
                let centerBinding = Binding<CGPoint>(
                    get: {
                        KeyboardNavigationOverlayPolicy.resolvedCenter(
                            preferred: floatingKeyboardNavigationCenter,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight
                        )
                    },
                    set: { newValue in
                        floatingKeyboardNavigationCenter = KeyboardNavigationOverlayPolicy.clampedCenter(
                            newValue,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight
                        )
                    }
                )

                KeyboardNavigationWindowBridge(
                    center: centerBinding,
                    mode: activeKeyboardNavigationMode,
                    clampCenter: { candidate in
                        KeyboardNavigationOverlayPolicy.clampedCenter(
                            candidate,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight
                        )
                    },
                    onDirectionalControlTouchBegan: beginKeyboardNavigationInteraction,
                    onMoveUp: moveKeyboardNavigationUp,
                    onMoveDown: moveKeyboardNavigationDown,
                    onMoveLeft: moveKeyboardNavigationLeft,
                    onMoveRight: moveKeyboardNavigationRight
                )
            }
        }
    }

    func applySubtitleEditHistoryFocusTarget(_ target: SubtitleEditHistoryFocusTarget?) {
        guard let target else { return }
        timelineNavigationFocusFrame = target.frame
        subtitleEditorScrollFollowSource = .historyEdit
        timelineSelectionFocusToken = "history-edit:\(target.token.uuidString)"
    }

    func beginTimelineSubtitleTextEditing(_ segmentID: UUID) {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onSelectSubtitleWithPlayhead(segmentID, nil)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        editorMode = .editingTimeline(segmentID: segmentID)
    }

    func beginTrackpadSubtitleTextEditing() {
        guard let segmentID = trackpadEditableSubtitleID else { return }
        beginTimelineSubtitleTextEditing(segmentID)
    }

    func endInlineTextEditingForTouchWidgetTouch() -> Bool {
        let shouldConsumeTouch = TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        guard shouldConsumeTouch else {
            return false
        }
        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        editorMode = .normal(selectedID: selectedSubtitleID)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return true
    }

    func endSubtitleEditorTextEditingForVideoWidgetTouch() -> Bool {
        let shouldConsumeTouch = TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        guard shouldConsumeTouch else {
            return false
        }
        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        editorMode = .normal(selectedID: selectedSubtitleID)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return true
    }

    var shouldCaptureVideoWidgetTouchForEditingDismiss: Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        textInputNavigationController.prepareSubtitleEditorTransfer(to: segmentID)
        onPausePlaybackForTimelineInteraction()
        cancelVoiceInputPanels()
        onSelectSubtitleWithPlayhead(segmentID, nil)
        timelineSelectionFocusToken = "editor-edit:\(segmentID.uuidString):\(UUID().uuidString)"
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        editorMode = .editingSubtitleEditor(segmentID: segmentID)
    }

    func moveKeyboardNavigationUp() {
        if activeKeyboardNavigationMode == .subtitleEditor {
            guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: editingSubtitleEditorID
                  ),
                  let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                    in: editorSubtitles,
                    currentID: currentID,
                    direction: .up
                  ) else {
                textInputNavigationController.endKeyboardNavigationInteraction()
                return
            }
            textInputNavigationController.prepareSubtitleEditorTransfer(to: targetID)
            beginSubtitleEditorTextEditing(targetID)
        } else if activeKeyboardNavigationMode == .timeline {
            guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: editingTimelineSubtitleID
                  ),
                  let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                    in: timelineSubtitles,
                    currentID: currentID,
                    direction: .up
                  ) else {
                textInputNavigationController.endKeyboardNavigationInteraction()
                return
            }
            textInputNavigationController.prepareSubtitleEditorTransfer(to: targetID)
            beginTimelineSubtitleTextEditing(targetID)
        } else {
            textInputNavigationController.endKeyboardNavigationInteraction()
        }
    }

    func moveKeyboardNavigationDown() {
        if activeKeyboardNavigationMode == .subtitleEditor {
            guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: editingSubtitleEditorID
                  ),
                  let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                    in: editorSubtitles,
                    currentID: currentID,
                    direction: .down
                  ) else {
                textInputNavigationController.endKeyboardNavigationInteraction()
                return
            }
            textInputNavigationController.prepareSubtitleEditorTransfer(to: targetID)
            beginSubtitleEditorTextEditing(targetID)
        } else if activeKeyboardNavigationMode == .timeline {
            guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: editingTimelineSubtitleID
                  ),
                  let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                    in: timelineSubtitles,
                    currentID: currentID,
                    direction: .down
                  ) else {
                textInputNavigationController.endKeyboardNavigationInteraction()
                return
            }
            textInputNavigationController.prepareSubtitleEditorTransfer(to: targetID)
            beginTimelineSubtitleTextEditing(targetID)
        } else {
            textInputNavigationController.endKeyboardNavigationInteraction()
        }
    }

    func moveKeyboardNavigationLeft() {
        defer { textInputNavigationController.endKeyboardNavigationInteraction() }
        _ = textInputNavigationController.moveCursorLeft()
    }

    func moveKeyboardNavigationRight() {
        defer { textInputNavigationController.endKeyboardNavigationInteraction() }
        _ = textInputNavigationController.moveCursorRight()
    }

    func beginKeyboardNavigationInteraction() {
        if activeKeyboardNavigationMode == .subtitleEditor {
            textInputNavigationController.beginKeyboardNavigationInteraction(
                from: editingSubtitleEditorID
            )
        } else if activeKeyboardNavigationMode == .timeline {
            textInputNavigationController.beginKeyboardNavigationInteraction(
                from: editingTimelineSubtitleID
            )
        }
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
        if focused {
            cancelVoiceInputPanels()
            editorMode = .editingTimeline(segmentID: segmentID)
            pendingSubtitleSelectionAction = nil
        } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
            from: segmentID
        ) {
            editorMode = .editingTimeline(segmentID: segmentID)
        } else if editorMode.editingTimelineSubtitleID == segmentID {
            editorMode = .normal(selectedID: selectedSubtitleID)
            textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        }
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
}

struct TouchDismissDetectionShape: Shape {
    let editorRect: CGRect
    let trackpadRect: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        if editorRect.width > 0 && editorRect.height > 0 {
            path.addRect(editorRect)
        }
        if trackpadRect.width > 0 && trackpadRect.height > 0 {
            path.addRect(trackpadRect)
        }
        return path
    }
}

struct TouchDismissDetectionView: View {
    let subtitleEditorFrame: CGRect?
    let timelineTrackpadFrame: CGRect?
    let action: () -> Void

    var body: some View {
        Color.black.opacity(0.001)
            .contentShape(
                TouchDismissDetectionShape(
                    editorRect: subtitleEditorFrame ?? .zero,
                    trackpadRect: timelineTrackpadFrame ?? .zero
                ),
                eoFill: true
            )
            .onTapGesture(perform: action)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EditorCanvasView {
    func dismissActiveSubtitleEditor() {
        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        editorMode = .normal(selectedID: selectedSubtitleID)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    @ViewBuilder
    func outsideSubtitleEditorDismissOverlay(
        subtitleEditorFrame: CGRect?,
        subtitleSegmentsFrame: CGRect?
    ) -> some View {
        if editorMode.isEditing {
            TouchDismissDetectionView(
                subtitleEditorFrame: subtitleEditorFrame,
                timelineTrackpadFrame: subtitleSegmentsFrame,
                action: {
                    dismissActiveSubtitleEditor()
                }
            )
        }
    }
}

