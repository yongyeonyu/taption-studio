import SwiftUI

extension EditorCanvasView {
    func updateTextInputNavigationClosures() {
        textInputNavigationController.onMoveUp = {
            self.moveUpForKeyboardShortcut()
        }
        textInputNavigationController.onMoveDown = {
            self.moveDownForKeyboardShortcut()
        }
        textInputNavigationController.onKeyboardRetentionTextInput = { segmentID, text in
            self.handleKeyboardRetentionTextInput(segmentID: segmentID, text: text)
        }
        textInputNavigationController.onHardwareReturnRequested = {
            self.commitAndExitSubtitleEditing(
                trigger: .hardwareReturn,
                source: "return_key_keyboard_retention"
            )
        }
        textInputNavigationController.onSoftwareKeyboardDismissRequested = { token in
            self.handleSoftwareKeyboardDismissRequestedFromResponder(token: token)
        }
    }

    var globalKeyboardShortcutOverlay: some View {
        GlobalKeyboardShortcutView(
            isEditing: editorMode.isEditing && pendingSubtitleSplitDraft == nil
                && pendingSubtitleMergeProposal == nil,
            isPlaying: isPlaying,
            editorModeDescription: editorMode.keyboardShortcutDiagnosticsDescription,
            suppressesFocusAcquisitionForKeyboardDismissal:
                textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                && keyboardHeight > 0,
            keyboardLifecycleID: textInputNavigationController.diagnosticLifecycleID,
            firstResponderProbe: {
                GlobalKeyboardFirstResponderProbe(
                    shortcutResponderIsFirstResponder: false,
                    retentionFieldIsFirstResponder:
                        textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics,
                    activeTextViewIsFirstResponder:
                        textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics,
                    isKeyboardRetentionActive:
                        textInputNavigationController.isKeyboardRetentionActive
                )
            },
            onPlayPause: onTogglePlayback,
            onDeleteSelected: deleteSelectedSubtitleForKeyboardShortcut,
            onEditSelected: editSelectedSubtitleForKeyboardShortcut,
            onAdjustStart: adjustSelectedSubtitleStartForKeyboardShortcut,
            onAdjustEnd: adjustSelectedSubtitleEndForKeyboardShortcut,
            onStepFrame: stepFrameForKeyboardShortcut,
            onJumpBackward: {
                handleEditingPlaybackBoundaryJump(
                    direction: .backward,
                    action: onJumpBackward
                )
            },
            onJumpForward: {
                handleEditingPlaybackBoundaryJump(
                    direction: .forward,
                    action: onJumpForward
                )
            },
            onMoveUp: moveUpForKeyboardShortcut,
            onMoveDown: moveDownForKeyboardShortcut,
            onRequestSubtitleOverwrite: requestSubtitleOverwriteProposalFromKeyboard,
            onTabPressed: { handleTabPressed(source: "keyboard_tab") },
            onEscapePressed: handleKeyboardEscapePressed,
            isSubtitleSplitPopupPresented: pendingSubtitleSplitDraft != nil,
            onAdjustSubtitleSplitPlayhead: adjustSubtitleSplitPlayheadByKeyboard,
            onConfirmSubtitleSplit: confirmPendingSubtitleSplitFromKeyboard,
            isSubtitleMergePopupPresented: pendingSubtitleMergeProposal != nil,
            onNavigateSubtitleMergePopup: navigateSubtitleMergePopupFromKeyboard,
            onConfirmSubtitleMergePopup: confirmSubtitleMergePopupFromKeyboard,
            performMergePopupFocusHandoff: { claimFocus in
                guard let targetID = editorMode.activeEditingSession?.targetSegmentID else {
                    return claimFocus()
                }
                return textInputNavigationController.performTextViewFocusHandoff(
                    to: targetID,
                    claimFocus
                )
            },
            onToggleMarker: {
                if let marker = onCreateTimelineMarkerAtFrame(videoState.currentFrame) {
                    pendingTimelineMarkerMemo = marker
                }
            },
            onJumpToAdjacentMarker: onJumpToAdjacentTimelineMarker,
            onNLEClipCommand: handleNLEClipKeyboardCommand,
            specialButtonKeyBindings: editorInterfaceSettings.specialButtonKeyBindings,
            keyboardShortcutOverrides: keyboardShortcutOverrides,
            onRemappableShortcut: performRemappableKeyboardShortcut,
            onSpecialButtonShortcut: { button in
                SpecialButtonActionDispatcher.dispatch(button, using: specialButtonActionHandlers)
            }
        )
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleSliceShortcutRequested)) { _ in
            guard pendingSubtitleSplitDraft == nil,
                  pendingSubtitleMergeProposal == nil,
                  pendingNLEClipMergeProposal == nil else { return }
            _ = performPlayheadSliceGestureAction(
                .subtitleSplit,
                playheadFrame: videoState.currentFrame,
                source: "hardware_shift_subtitle_split"
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionAdvanceSubtitleEditingRequested)) { _ in
            advanceSubtitleEditingFromHardwareReturn()
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleMergeShortcutRequested)) { notification in
            guard let textView = notification.object as? SubtitleMultilineUITextView,
                  textInputNavigationController.ownsFocusedTextInput(textView),
                  let targetPrevious = notification.userInfo?["targetPrevious"] as? Bool else { return }
            requestSubtitleOverwriteProposalFromKeyboard(targetPrevious: targetPrevious)
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleUndoRequested)) { _ in
            NotificationCenter.default.post(
                name: .taptionCommitPendingSubtitleTextEdits,
                object: nil
            )
            _ = onUndoSubtitleEdit()
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleRedoRequested)) { _ in
            NotificationCenter.default.post(
                name: .taptionCommitPendingSubtitleTextEdits,
                object: nil
            )
            _ = onRedoSubtitleEdit()
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionNLEClipKeyboardCommandRequested)) {
            notification in
            guard let rawValue = notification.userInfo?["command"] as? String,
                  let command = NLEClipKeyboardCommand(rawValue: rawValue) else {
                return
            }
            handleNLEClipKeyboardCommand(command)
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionRemappableKeyboardShortcutRequested)) { notification in
            guard let actionID = notification.userInfo?["actionID"] as? String else { return }
            performRemappableKeyboardShortcut(actionID)
        }
    }

    func performRemappableKeyboardShortcut(_ actionID: String) {
        HelpPracticeSignalLedger.shared.recordShortcut(actionID)
        switch actionID {
        case "play_pause": onTogglePlayback()
        case "step_frame_previous": onStepFrames(-1)
        case "step_frame_next": onStepFrames(1)
        case "move_subtitle_start": moveUpForKeyboardShortcut()
        case "move_subtitle_end": moveDownForKeyboardShortcut()
        case "slice_subtitle":
            NotificationCenter.default.post(name: .taptionSubtitleSliceShortcutRequested, object: nil)
        case "merge_previous": requestSubtitleOverwriteProposalFromKeyboard(targetPrevious: true)
        case "merge_next": requestSubtitleOverwriteProposalFromKeyboard(targetPrevious: false)
        case "delete_subtitle": deleteSelectedSubtitleForKeyboardShortcut()
        case "adjust_start_pull": adjustSelectedSubtitleStartForKeyboardShortcut(push: false, frameCount: 1)
        case "adjust_start_push": adjustSelectedSubtitleStartForKeyboardShortcut(push: true, frameCount: 1)
        case "adjust_end_pull": adjustSelectedSubtitleEndForKeyboardShortcut(push: false, frameCount: 1)
        case "adjust_end_push": adjustSelectedSubtitleEndForKeyboardShortcut(push: true, frameCount: 1)
        case "toggle_marker":
            if let marker = onCreateTimelineMarkerAtFrame(videoState.currentFrame) {
                pendingTimelineMarkerMemo = marker
            }
        case "jump_previous_marker": onJumpToAdjacentTimelineMarker(false)
        case "jump_next_marker": onJumpToAdjacentTimelineMarker(true)
        case "split_clip": handleNLEClipKeyboardCommand(.splitAtPlayhead)
        case "trim_clip_leading": handleNLEClipKeyboardCommand(.trimLeadingToPlayhead)
        case "trim_clip_trailing": handleNLEClipKeyboardCommand(.trimTrailingToPlayhead)
        case "move_clip_previous": handleNLEClipKeyboardCommand(.movePrevious)
        case "move_clip_next": handleNLEClipKeyboardCommand(.moveNext)
        default: break
        }
    }

    private func deleteSelectedSubtitleForKeyboardShortcut() {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        onDeleteSubtitleRow(selectedID)
    }

    private func editSelectedSubtitleForKeyboardShortcut() {
        handleEditModeTogglePressed(
            trigger: .f2,
            source: "keyboard_f2",
            entrySurface: .timeline
        )
    }

    private func adjustSelectedSubtitleStartForKeyboardShortcut(
        push: Bool,
        frameCount: Int
    ) {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        adjustSegmentStart(
            segmentID: selectedID,
            push: push,
            frameCount: frameCount
        )
    }

    private func adjustSelectedSubtitleEndForKeyboardShortcut(
        push: Bool,
        frameCount: Int
    ) {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        adjustSegmentEnd(
            segmentID: selectedID,
            push: push,
            frameCount: frameCount
        )
    }

    private func adjustSegmentStart(
        segmentID: UUID,
        push: Bool,
        frameCount: Int = 1
    ) {
        guard let segment = editorSubtitles.first(where: { $0.id == segmentID }) else { return }
        let fps = videoState.normalizedFPS
        let currentFrame = FrameClockSync.frame(for: segment.start, fps: fps)
        let delta = max(1, frameCount) * (push ? 1 : -1)
        let targetFrame = currentFrame + delta
        if let proposal = onAdjustSubtitleBoundary(segmentID, .start, targetFrame) {
            requestSubtitleMergeProposal(proposal)
        }
    }

    private func adjustSegmentEnd(
        segmentID: UUID,
        push: Bool,
        frameCount: Int = 1
    ) {
        guard let segment = editorSubtitles.first(where: { $0.id == segmentID }) else { return }
        let fps = videoState.normalizedFPS
        let currentFrame = FrameClockSync.frame(for: segment.end, fps: fps)
        let delta = max(1, frameCount) * (push ? 1 : -1)
        let targetFrame = currentFrame + delta
        if let proposal = onAdjustSubtitleBoundary(segmentID, .end, targetFrame) {
            requestSubtitleMergeProposal(proposal)
        }
    }

    private func stepFrameForKeyboardShortcut(steps: Int) {
        onStepFrames(steps)
    }

    private func moveUpForKeyboardShortcut() {
        if editorMode.isEditing {
            handleEditingVerticalArrowForKeyboardShortcut(direction: .up)
            return
        } else if movePlayheadToCurrentSubtitleBoundaryForKeyboardShortcut(direction: .up) {
            return
        } else {
            _ = movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: true)
        }
    }

    private func moveDownForKeyboardShortcut() {
        if editorMode.isEditing {
            handleEditingVerticalArrowForKeyboardShortcut(direction: .down)
            return
        } else if movePlayheadToCurrentSubtitleBoundaryForKeyboardShortcut(direction: .down) {
            return
        } else {
            _ = movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: false)
        }
    }

    private func handleEditingVerticalArrowForKeyboardShortcut(
        direction: KeyboardNavigationOverlayVerticalDirection
    ) {
        let towardEnd = direction == .down
        let outcome = textInputNavigationController.moveHardwareEditingCaretToBoundaryOutcome(
            towardEnd: towardEnd
        )
        if outcome == .movedWithinCurrentText {
            return
        }
        guard outcome == .alreadyAtBoundary
                || textInputNavigationController.isKeyboardRetentionActive else {
            return
        }
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        _ = applySubtitleEditModeVerticalNavigation(
            direction,
            includesGaps: true,
            preferredFrameForTarget: { _, range in
                let firstFrame = max(0, range.lowerBound)
                let lastFrame = max(firstFrame, range.upperBound - 1)
                return direction == .up ? lastFrame : firstFrame
            },
            setsExplicitCaretOffset: true,
            preferredCaretUTF16Offset: direction == .up ? nil : 0
        )
    }

    private func movePlayheadToCurrentSubtitleBoundaryForKeyboardShortcut(
        direction: KeyboardNavigationOverlayVerticalDirection
    ) -> Bool {
        guard let target = KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: timelineSubtitles,
            selectedID: selectedSubtitleID,
            activeID: activeSubtitleID,
            currentFrame: videoState.currentFrame,
            fps: videoState.normalizedFPS,
            direction: direction
        ) else { return false }
        onSelectSubtitleWithPlayhead(target.segmentID, target.frame)
        return true
    }

    private func movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: Bool) -> Bool {
        let currentFrame = videoState.currentFrame
        let fps = videoState.normalizedFPS
        for segment in timelineSubtitles where segment.isGap {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            guard currentFrame >= range.lowerBound,
                  currentFrame <= range.upperBound else {
                continue
            }
            let targetFrame = start ? range.lowerBound : range.upperBound
            onStepFrames(targetFrame - currentFrame)
            return true
        }
        return false
    }

    /// Phase 3 (A4/Q7): binds the special-button catalog to its already-wired
    /// editor entry points. The Q7 keyboard shortcuts dispatch every catalog
    /// action through this shared handler table.
    /// All 16 catalog actions are wired (owner-confirmed 2026-07-16): lasso enters
    /// the multi-select cover/merge/delete popup, translate runs the English
    /// bilingual-prep flow.
    ///
    /// Migration note (kpd/phase3-migrated): `onSpellCorrection` and
    /// `onTranslateEnglish` reach Subtitle Learning capabilities that main
    /// disabled after this branch was authored (SubtitleLearningFeature, main
    /// commits 73b17affd/66c24e39c/dbac942d5). Both are gated here with main's
    /// own guard idiom so a Q7 shortcut cannot reopen a surface the release
    /// state closed. Re-enabling stays a single flag change.
    var specialButtonActionHandlers: SpecialButtonActionHandlers {
        var handlers = SpecialButtonActionHandlers()
        handlers.onSkipBoundary = { direction in
            switch direction {
            case .forward: onJumpForward()
            case .backward: onJumpBackward()
            }
        }
        handlers.onStepFrame = { direction in
            switch direction {
            case .forward: onStepForwardFrame()
            case .backward: onStepBackwardFrame()
            }
        }
        handlers.onTogglePlayback = onTogglePlayback
        handlers.onToggleLoopPlayback = onToggleSelectedSubtitleLoopPlayback
        handlers.onAlignTiming = { handleTabPressed(source: "special_button") }
        handlers.onCutSubtitle = {
            _ = performPlayheadSliceGestureAction(
                .subtitleSplit,
                playheadFrame: videoState.currentFrame,
                source: "special_button"
            )
        }
        handlers.onCutClip = {
            _ = performPlayheadSliceGestureAction(
                .clipSplit,
                playheadFrame: videoState.currentFrame,
                source: "special_button"
            )
        }
        handlers.onEraseSelection = deleteSelectedSubtitleForKeyboardShortcut
        handlers.onLassoSelection = beginLassoSelectionFromSpecialButton
        handlers.onSpellCorrection = {
            guard SubtitleLearningFeature.isEnabled else {
                return
            }
            onApplyWordCorrections(nil, nil)
        }
        handlers.onTranslateEnglish = {
            guard SubtitleLearningFeature.isEnabled else {
                return
            }
            onPrepareEnglishTranslation()
        }
        handlers.onEditMode = editSelectedSubtitleForKeyboardShortcut
        handlers.onSaveProject = {
            NotificationCenter.default.post(
                name: .taptionCommitPendingSubtitleTextEdits,
                object: nil
            )
            persistCurrentTimelineWorkspace()
            onSaveSRT()
        }
        handlers.onMicrophone = { beginDirectVoiceInputMode() }
        handlers.onUndo = { _ = onUndoSubtitleEdit() }
        handlers.onRedo = { _ = onRedoSubtitleEdit() }
        return handlers
    }
}
