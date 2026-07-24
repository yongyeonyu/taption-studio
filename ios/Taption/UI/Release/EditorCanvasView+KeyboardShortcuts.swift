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
        textInputNavigationController.onSoftwareKeyboardDismissRequested = { source in
            self.handleSoftwareKeyboardDismissRequestedFromResponder(source: source)
        }
    }

    var globalKeyboardShortcutOverlay: some View {
        GlobalKeyboardShortcutView(
            isEditing: editorMode.isEditing && pendingSubtitleSplitDraft == nil,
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
            onToggleMarker: {
                if let marker = onCreateTimelineMarkerAtFrame(videoState.currentFrame) {
                    pendingTimelineMarkerMemo = marker
                }
            },
            onJumpToAdjacentMarker: onJumpToAdjacentTimelineMarker,
            onNLEClipCommand: handleNLEClipKeyboardCommand,
            specialButtonKeyBindings: editorInterfaceSettings.specialButtonKeyBindings,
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
    }

    private func deleteSelectedSubtitleForKeyboardShortcut() {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        onDeleteSubtitleRow(selectedID)
    }

    private func editSelectedSubtitleForKeyboardShortcut() {
        // Owner (07-18, KEYBOARD_INPUT_SCENES.md): F2 and the pencil
        // transport button are the same toggle — enter (pausing playback,
        // creating a subtitle on a gap) or commit-and-exit.
        handleEditModeTogglePressed(source: "keyboard_f2")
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
            movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut(start: true)
            return
        } else if movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: true) {
            return
        } else {
            selectAdjacentSubtitle(direction: .up)
        }
    }

    private func moveDownForKeyboardShortcut() {
        if editorMode.isEditing {
            movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut(start: false)
            return
        } else if movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: false) {
            return
        } else {
            selectAdjacentSubtitle(direction: .down)
        }
    }

    private func movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut(
        start: Bool
    ) {
        let editingSegmentID =
            editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? selectedSubtitleID
            ?? activeSubtitleID
        let subtitles = timelineSubtitles.isEmpty
            ? editorSubtitles
            : timelineSubtitles
        guard let editingSegmentID,
              let segment = subtitles.first(where: { $0.id == editingSegmentID })
        else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "editing_boundary_missing_target",
                source: start ? "keyboard_up" : "keyboard_down",
                flush: true
            )
            return
        }

        let currentFrame = videoState.currentFrame
        let range = FrameClockSync.segmentFrameRange(
            for: segment,
            fps: videoState.normalizedFPS
        )
        let targetFrame = start ? range.lowerBound : range.upperBound
        onStepFrames(targetFrame - currentFrame)
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: start
                ? "editing_segment_start_selected"
                : "editing_segment_end_selected",
            source: start ? "keyboard_up" : "keyboard_down",
            fields: [
                "segment_id": .string(editingSegmentID.uuidString),
                "origin_frame": .int(currentFrame),
                "target_frame": .int(targetFrame)
            ],
            flush: true
        )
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
    /// editor entry points. Shared by the configurable rail (SpecialButtonRailView)
    /// and the Q7 keyboard shortcuts, so a tap and a shortcut run identical code.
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
            onApplyWordCorrections(nil)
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
