import SwiftUI

extension EditorCanvasView {
    func prepareTextEditingTransferIfNeeded(to segmentID: UUID) {
        let currentEditingID = editingSubtitleEditorID ?? editingTimelineSubtitleID
        guard textInputNavigationController.shouldPrepareSubtitleEditorFocusAcquisition(
            currentEditingSegmentID: currentEditingID,
            targetSegmentID: segmentID
        ) else {
            return
        }
        // Protect the first focus acquisition as well as cross-row transfers.
        // Without this lock, a stray blur/keyboard-hide can collapse edit mode
        // before the target text view actually becomes first responder.
        textInputNavigationController.prepareSubtitleEditorTransfer(to: segmentID)
    }

    func activeTextEditingTransferTargetID(fallback segmentID: UUID) -> UUID {
        textInputNavigationController.pendingSubtitleEditorTransferTargetID ?? segmentID
    }

    func selectionCenterFrame(for segmentID: UUID) -> Int? {
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        guard let segment = subtitles.first(where: { $0.id == segmentID }),
              !segment.isGap else {
            return nil
        }
        let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let duration = max(0, frameRange.upperBound - frameRange.lowerBound)
        return frameRange.lowerBound + (duration / 2)
    }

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
                    onMoveRight: moveKeyboardNavigationRight,
                    onMoveToPreviousSegment: moveToPreviousSegment,
                    onMoveToNextSegment: moveToNextSegment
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

    private func beginSubtitleTextEditingCommon(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool,
        focusTokenPrefix: String,
        mode: EditorMode,
        onPrepare: () -> Void
    ) {
        prepareTextEditingTransferIfNeeded(to: segmentID)
        onPrepare()
        cancelVoiceInputPanels()
        subtitleEditorScrollFollowSource = .editorSelection
        timelineNavigationFocusFrame = recenterSelection
            ? selectionCenterFrame(for: segmentID)
            : nil
        if syncPlayback {
            onSelectSubtitleWithPlayhead(segmentID, nil)
        } else {
            onSelectSubtitle(segmentID)
        }
        timelineSelectionFocusToken = recenterSelection
            ? "\(focusTokenPrefix):\(segmentID.uuidString):\(UUID().uuidString)"
            : nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        editorMode = mode
    }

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
        beginSubtitleTextEditingCommon(
            segmentID,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection,
            focusTokenPrefix: "editor-edit",
            mode: .editingSubtitleEditor(segmentID: segmentID),
            onPrepare: {
                self.onPausePlaybackForTimelineInteraction()
            }
        )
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
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: true
            )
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
            beginTimelineSubtitleTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: true
            )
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
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: true
            )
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
            beginTimelineSubtitleTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: true
            )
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

    func moveToPreviousSegment() {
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
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: true,
                recenterSelection: true
            )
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
            beginTimelineSubtitleTextEditing(
                targetID,
                syncPlayback: true,
                recenterSelection: true
            )
        } else {
            textInputNavigationController.endKeyboardNavigationInteraction()
        }
    }

    func moveToNextSegment() {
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
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: true,
                recenterSelection: true
            )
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
            beginTimelineSubtitleTextEditing(
                targetID,
                syncPlayback: true,
                recenterSelection: true
            )
        } else {
            textInputNavigationController.endKeyboardNavigationInteraction()
        }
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
        } else if textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil {
            // Prevent the editor mode from degrading to .normal while focus transfer is active
            return
        } else if textInputNavigationController.hasActiveTextInputRegistration(
            mode: .timeline,
            segmentID: segmentID
        ) {
            return
        } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
            from: segmentID
        ) {
            editorMode = .editingTimeline(segmentID: activeTextEditingTransferTargetID(fallback: segmentID))
        } else if editorMode.editingTimelineSubtitleID == segmentID {
            editorMode = .normal(selectedID: selectedSubtitleID)
            textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        }
    }

    func handleSubtitleEditorTextFocusChanged(segmentID: UUID, focused: Bool) {
        if focused {
            cancelVoiceInputPanels()
            editorMode = .editingSubtitleEditor(segmentID: segmentID)
            pendingSubtitleSelectionAction = nil
        } else if textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil {
            // Prevent the editor mode from degrading to .normal while focus transfer is active
            return
        } else if textInputNavigationController.hasActiveTextInputRegistration(
            mode: .subtitleEditor,
            segmentID: segmentID
        ) {
            return
        } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
            from: segmentID
        ) {
            editorMode = .editingSubtitleEditor(segmentID: activeTextEditingTransferTargetID(fallback: segmentID))
        } else if editorMode.editingSubtitleEditorID == segmentID {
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

extension EditorCanvasView {
    func dismissActiveSubtitleEditor() {
        textInputNavigationController.clear()
        editorMode = .normal(selectedID: selectedSubtitleID)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    @ViewBuilder
    func outsideSubtitleEditorDismissOverlay(
        subtitleEditorFrame: CGRect?,
        subtitleSegmentsFrame: CGRect?
    ) -> some View {
        let activeEditorFrame: CGRect? = {
            switch editorMode {
            case .editingSubtitleEditor:
                subtitleEditorFrame
            case .editingTimeline:
                subtitleSegmentsFrame
            case .normal:
                nil
            }
        }()

        if editorMode.isEditing && keyboardHeight > 80,
           let activeEditorFrame {
            // Only software-keyboard sessions should dismiss on outside taps.
            outsideRectDismissOverlay(
                excludedRect: activeEditorFrame,
                action: dismissActiveSubtitleEditor
            )
        }
    }
}
