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
        isSubtitleEditorTextFocused = false
        editingSubtitleEditorID = nil
        isTimelineSubtitleTextFocused = true
        editingTimelineSubtitleID = segmentID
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
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingSubtitleEditorID = nil
        editingTimelineSubtitleID = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return true
    }

    func endSubtitleEditorTextEditingForVideoWidgetTouch() -> Bool {
        let shouldConsumeTouch = TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID
        )
        guard shouldConsumeTouch else {
            return false
        }
        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        isSubtitleEditorTextFocused = false
        editingSubtitleEditorID = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return true
    }

    var shouldCaptureVideoWidgetTouchForEditingDismiss: Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID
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
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        isSubtitleEditorTextFocused = true
        editingSubtitleEditorID = segmentID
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
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingSubtitleEditorID = nil
        editingTimelineSubtitleID = nil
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
            isSubtitleEditorTextFocused = false
            editingSubtitleEditorID = nil
            isTimelineSubtitleTextFocused = true
            editingTimelineSubtitleID = segmentID
            pendingSubtitleSelectionAction = nil
        } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
            from: segmentID
        ) {
            isTimelineSubtitleTextFocused = true
        } else if editingTimelineSubtitleID == segmentID {
            isTimelineSubtitleTextFocused = false
            textInputNavigationController.cancelPendingSubtitleEditorTransfer()
            editingTimelineSubtitleID = nil
        }
    }
}
