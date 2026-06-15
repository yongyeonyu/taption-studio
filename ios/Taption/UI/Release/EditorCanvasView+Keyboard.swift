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
        // First double-tap entry needs the blur shield, but not the hidden
        // keyboard-retention responder. Retention is only for real transfers.
        let shouldPreserveKeyboard = currentEditingID != nil
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || textInputNavigationController.keyboardNavigationInteractionSourceID != nil
        textInputNavigationController.prepareSubtitleEditorTransfer(
            to: segmentID,
            preserveKeyboard: shouldPreserveKeyboard
        )
    }

    func activeTextEditingTransferTargetID(fallback segmentID: UUID) -> UUID {
        textInputNavigationController.pendingSubtitleEditorTransferTargetID ?? segmentID
    }

    func selectionCenterFrame(for segmentID: UUID) -> Int? {
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let duration = max(0, frameRange.upperBound - frameRange.lowerBound)
        return frameRange.lowerBound + (duration / 2)
    }

    func updateKeyboardHeight(from notification: Notification) {
        guard let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            keyboardHeight = 0
            dismissEditingForKeyboardFrameHideIfNeeded()
            return
        }
        let height = keyboardFrame.height
        keyboardHeight = height
        if height <= 80 {
            dismissEditingForKeyboardFrameHideIfNeeded()
        }
    }

    func dismissEditingForKeyboardFrameHideIfNeeded() {
        let shouldDismissEditing = KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
            keyboardHeight: keyboardHeight,
            isFloatingNavigationInteractionActive: textInputNavigationController.isKeyboardNavigationInteractionActive,
            isKeyboardRetentionActive: textInputNavigationController.isKeyboardRetentionActive,
            hasPendingSubtitleEditorTransfer: textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
            hasPendingSubtitleEditorFocusAcquisition: textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        guard shouldDismissEditing else {
            return
        }
        dismissActiveSubtitleEditor()
        floatingKeyboardNavigationCenter = nil
    }

    @ViewBuilder
    func keyboardNavigationOverlay(
        containerSize: CGSize,
        subtitleSegmentsWidgetFrame: CGRect?
    ) -> some View {
        Group {
            if let activeKeyboardNavigationMode,
               !KeyboardNavigationOverlayPolicy.usesFixedTouchWidgetNavigation(
                    containerSize: containerSize,
                    keyboardHeight: keyboardHeight,
                    isTimelineEditing: editingTimelineSubtitleID != nil
               ) {
                let fixedHorizontalAnchor = KeyboardNavigationOverlayPolicy.fixedHorizontalAnchor(
                    in: containerSize,
                    trackpadToolColumnSide: editorInterfaceSettings.trackpadToolColumnSide
                )
                let centerBinding = Binding<CGPoint>(
                    get: {
                        KeyboardNavigationOverlayPolicy.resolvedCenter(
                            preferred: floatingKeyboardNavigationCenter,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight,
                            fixedHorizontalAnchor: fixedHorizontalAnchor,
                            avoiding: subtitleSegmentsWidgetFrame
                        )
                    },
                    set: { newValue in
                        guard fixedHorizontalAnchor == nil else {
                            floatingKeyboardNavigationCenter = nil
                            return
                        }
                        floatingKeyboardNavigationCenter = KeyboardNavigationOverlayPolicy.clampedCenter(
                            newValue,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight,
                            avoiding: subtitleSegmentsWidgetFrame
                        )
                    }
                )

                KeyboardNavigationWindowBridge(
                    center: centerBinding,
                    mode: activeKeyboardNavigationMode,
                    clampCenter: { candidate in
                        if let fixedHorizontalAnchor {
                            return KeyboardNavigationOverlayPolicy.resolvedCenter(
                                preferred: nil,
                                in: containerSize,
                                keyboardHeight: effectiveKeyboardNavigationHeight,
                                fixedHorizontalAnchor: fixedHorizontalAnchor,
                                avoiding: subtitleSegmentsWidgetFrame
                            )
                        }
                        return KeyboardNavigationOverlayPolicy.clampedCenter(
                            candidate,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight,
                            avoiding: subtitleSegmentsWidgetFrame
                        )
                    },
                    onDirectionalControlTouchBegan: beginKeyboardNavigationInteraction,
                    onDirectionalControlTouchEnded: textInputNavigationController.endKeyboardNavigationInteraction,
                    allowsPositionDrag: fixedHorizontalAnchor == nil,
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
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = "history-edit:\(target.token.uuidString)"
    }

    func beginSubtitleTextEditingCommon(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool,
        focusTokenPrefix: String,
        mode: EditorMode,
        onPrepare: () -> Void
    ) {
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let isGap = subtitles.first(where: { $0.id == segmentID })?.isGap == true
        beginNormalSubtitleEditTextFocus(to: segmentID, isGap: isGap)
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
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = recenterSelection
            ? "\(focusTokenPrefix):\(segmentID.uuidString):\(UUID().uuidString)"
            : nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        editorMode = mode

        if isGap {
            textInputNavigationController.armKeyboardRetentionInput(for: segmentID)
        }
    }

    func moveKeyboardNavigationUp() {
        guard activeKeyboardNavigationMode != nil else {
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        requestVerticalKeyboardNavigation(.up)
    }

    func moveKeyboardNavigationDown() {
        guard activeKeyboardNavigationMode != nil else {
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        requestVerticalKeyboardNavigation(.down)
    }

    func moveKeyboardNavigationLeft() {
        // The floating button's touch lifecycle owns the matching end call.
        // Ending here drops the UITextView resign shield before touch-ended,
        // which can close edit mode when the cursor is already at the edge.
        _ = textInputNavigationController.moveCursorLeft()
    }

    func moveKeyboardNavigationRight() {
        // Keep retention active even when the cursor cannot move further.
        // The button touch-ended callback releases it after UIKit settles.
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

    func pressKeyboardNavigationEnter() {
        guard activeKeyboardNavigationMode != nil else {
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        dismissActiveSubtitleEditor()
    }

    private func requestVerticalKeyboardNavigation(
        _ direction: KeyboardNavigationOverlayVerticalDirection
    ) {
        applySubtitleEditModeVerticalNavigation(direction)
    }

    private var keyboardNavigationSubtitles: [SubtitleSegment] {
        timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
    }

    func handleTextFocusChanged(
        segmentID: UUID,
        focused: Bool,
        mode: KeyboardNavigationOverlayMode
    ) {
        if focused {
            cancelVoiceInputPanels()
            keyboardHideBeganWithActiveTextInput = false
            editorMode = textEditingMode(mode, segmentID: segmentID)
            pendingSubtitleSelectionAction = nil
        } else if textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil {
            // Prevent the editor mode from degrading to .normal while focus transfer is active
            return
        } else if textInputNavigationController.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(
            for: segmentID
        ) {
            // The new text view may still be claiming first responder while a stale blur
            // from the previous instance arrives. Keep the edit session alive until the
            // acquisition shield drains.
            return
        } else if textInputNavigationController.isKeyboardRetentionActive {
            return
        } else if textInputNavigationController.hasActiveTextInputRegistration(
            mode: mode,
            segmentID: segmentID
        ) {
            return
        } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
            from: segmentID
        ) {
            editorMode = textEditingMode(
                mode,
                segmentID: activeTextEditingTransferTargetID(fallback: segmentID)
            )
        } else if let preservedSegmentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
            fallback: selectedSubtitleID
        ),
        preservedSegmentID != segmentID,
        (timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles).contains(where: { $0.id == preservedSegmentID }) {
            // Keep gap and post-gap selections alive even if UIKit delivers a stale blur
            // before the next editor field finishes claiming first responder.
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
        } else if isEditingTextInputMode(mode, segmentID: segmentID) {
            editorMode = .normal(selectedID: selectedSubtitleID)
            textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        }
    }

    private func textEditingMode(_ mode: KeyboardNavigationOverlayMode, segmentID: UUID) -> EditorMode {
        return .editingTimeline(segmentID: segmentID)
    }

    private func isEditingTextInputMode(_ mode: KeyboardNavigationOverlayMode, segmentID: UUID) -> Bool {
        return editorMode.editingTimelineSubtitleID == segmentID
    }

    func handleKeyboardRetentionTextInput(segmentID: UUID, text: String) {
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        guard let segment = subtitles.first(where: { $0.id == segmentID }),
              segment.isGap else {
            return
        }

        let seedText = sanitizedGapKeyboardSeed(from: text)
        guard !seedText.isEmpty else {
            return
        }

        textInputNavigationController.prepareSubtitleEditorTransfer(to: segmentID, preserveKeyboard: true)
        onEditSubtitleText(segmentID, seedText)
    }

    private func sanitizedGapKeyboardSeed(from rawText: String) -> String {
        let filteredScalars = rawText.unicodeScalars.filter { scalar in
            !CharacterSet.newlines.contains(scalar) &&
            !CharacterSet.controlCharacters.contains(scalar)
        }
        return String(String.UnicodeScalarView(filteredScalars))
    }

}
