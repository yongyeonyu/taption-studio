import GameController
import SwiftUI

extension EditorCanvasView {
    func applySubtitleEditHistoryFocusTarget(_ target: SubtitleEditHistoryFocusTarget?) {
        let _ = logKeyboardLifecycleFunction()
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
        immediateSubtitleEditorFocus: Bool = false,
        immediateTimelineFocus: Bool = false,
        centersSubtitleEditorRow: Bool = false,
        focusTokenPrefix: String,
        mode: EditorMode,
        admission: SubtitleEditingAdmission,
        onPrepare: () -> Void
    ) {
        let _ = logKeyboardLifecycleFunction()
        // B-4 (clock-less blocker): this clear used to live below BOTH early
        // returns under it, so the two gates that reject a text-editing entry
        // also preserved the navigation suppression that helps keep the entry
        // rejected. A deliberate text-editing request is upstream of every gate
        // it may hit, so the suppression is retired here, unconditionally.
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        // Same reason for the hardware-keyboard presumption: a notification-only
        // latch must not survive into an edit entry unexamined.
        reconcileHardwareKeyboardPresumptionIfExpired(source: focusTokenPrefix)
        let requestedSegmentIsGap = timelineSubtitles.first(where: {
            $0.id == segmentID
        })?.isGap == true
        if !requestedSegmentIsGap,
           let preferredSurface = mode.activeEditingSession?.surface,
           handlePlaybackSuspendedSubtitleRowTap(
               segmentID,
               preferredSurface: preferredSurface,
               source: focusTokenPrefix
           ) {
            return
        }
        guard !textInputNavigationController.isExplicitKeyboardHideSuppressionActive else {
            logEditorInteractionTrace(
                action: "text_editing",
                phase: "begin_blocked_explicit_keyboard_hide",
                source: focusTokenPrefix,
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        guard editorModeTransitionStore.canAdmitEditing(admission) else {
            logEditorInteractionTrace(
                action: "text_editing",
                phase: "begin_rejected_by_mode_transition_store",
                source: focusTokenPrefix,
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "current_mode": .string(
                        editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"
                    )
                ],
                flush: true
            )
            return
        }
        // Owner 668: past the clocked guard above, this IS the user asking for a
        // caret in a row — the evidence that retires the clock-less session
        // withhold. It sits below the guard on purpose: while the guard is
        // closed nothing entered editing, so there is nothing to release.
        textInputNavigationController.noteUserRequestedTextEditingEntry(
            source: focusTokenPrefix
        )
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        var effectiveSegmentID = segmentID
        var effectiveMode = mode
        let requestedIsGap = subtitles.first(where: { $0.id == segmentID })?.isGap == true
        // Retargeting an existing session follows selection only. A gap stays
        // empty until an explicit entry or typed text asks to create a cue.
        if requestedIsGap, case .entry = admission {
            guard let gap = subtitles.first(where: { $0.id == segmentID }),
                  let createdID = onAddSubtitleFromSilenceSegmentReturningID(gap) else {
                return
            }
            effectiveSegmentID = createdID
            effectiveMode = mode.updatingEditingTarget(createdID)
        }
        let effectiveIsGap = requestedIsGap && effectiveSegmentID == segmentID
        let previousEditorMode = editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"
        logEditorInteractionTrace(
            action: "text_editing",
            phase: "begin_requested",
            source: focusTokenPrefix,
            fields: [
                "target_segment_id": .string(effectiveSegmentID.uuidString),
                "previous_editor_mode": .string(previousEditorMode),
                "new_editor_mode": .string(effectiveMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"),
                "mode_transition_reason": .string(focusTokenPrefix),
                "is_gap": .bool(effectiveIsGap),
                "sync_playback": .bool(syncPlayback),
                "recenter_selection": .bool(recenterSelection)
            ],
            flush: true
        )
        let targetTextInputMode: KeyboardNavigationOverlayMode =
            effectiveMode.editingSubtitleEditorID == effectiveSegmentID ? .subtitleEditor : .timeline
        prepareTextEditingTransferIfNeeded(
            to: effectiveSegmentID,
            targetMode: targetTextInputMode
        )
        let requestedMode = effectiveMode
            .updatingSelectedSubtitleID(effectiveSegmentID)
            .updatingFocusState(effectiveIsGap ? .keyboardRetained : .pendingAcquisition)
            .updatingKeyboardNavigation(
                active: textInputNavigationController.isKeyboardNavigationInteractionActive
            )
        guard editorModeTransitionStore.admitEditing(
            requestedMode,
            admission: admission
        ) else {
            return
        }
        textInputNavigationController.syncNavigationTargetForEditingEntry(
            to: effectiveSegmentID,
            isGap: effectiveIsGap,
            mode: targetTextInputMode
        )
        onPrepare()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        cancelVoiceInputPanels()
        subtitleEditorScrollFollowSource = centersSubtitleEditorRow
            ? .editingEntry
            : (recenterSelection ? .keyboardNavigation : .editorSelection)
        timelineNavigationFocusFrame = recenterSelection
            ? selectionCenterFrame(for: effectiveSegmentID)
            : nil
        if syncPlayback {
            onSelectSubtitleWithPlayhead(effectiveSegmentID, nil)
        } else {
            onSelectSubtitle(effectiveSegmentID)
        }
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = recenterSelection
            ? "\(focusTokenPrefix):\(effectiveSegmentID.uuidString):\(UUID().uuidString)"
            : nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        // Publish the text-focus target only after the requested editing
        // surface is active. Publishing it while the normal timeline is still
        // installed lets that outgoing row consume the UUID, so the newly
        // created subtitle-editor row never observes a focus transition until
        // the user drags.
        beginNormalSubtitleEditTextFocus(to: effectiveSegmentID, isGap: effectiveIsGap)
        if effectiveIsGap {
            textInputNavigationController.armKeyboardRetentionInput(for: effectiveSegmentID)
        }

        if !effectiveIsGap, effectiveMode.editingTimelineSubtitleID == effectiveSegmentID {
            scheduleDeferredSubtitleEditTextFocus(
                to: effectiveSegmentID,
                initialDelayNanoseconds: immediateTimelineFocus ? 0 : nil
            )
        } else if !effectiveIsGap, effectiveMode.editingSubtitleEditorID == effectiveSegmentID {
            scheduleDeferredSubtitleEditorTextFocus(
                to: effectiveSegmentID,
                initialDelayNanoseconds: immediateSubtitleEditorFocus ? 0 : nil
            )
        }
        // Playback hides the caret without resigning the text view so the
        // keyboard can stay mounted. On stop, that same live responder does not
        // emit another did-begin callback; reconcile the canonical session here
        // after the focus target and document-end selection have been restored.
        if !effectiveIsGap,
           textInputNavigationController.hasActiveTextInputRegistration(
               mode: targetTextInputMode,
               segmentID: effectiveSegmentID
           ),
           textInputNavigationController.hasFocusedTextInputRegistration,
           editorMode.activeEditingSession?.targetSegmentID == effectiveSegmentID,
           editorMode.activeEditingSession?.focusState != .focused {
            editorModeTransitionStore.updateEditingSession(
                editorMode.updatingFocusState(.focused)
            )
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "focus_state_reconciled_from_live_responder",
                source: focusTokenPrefix,
                fields: [
                    "target_segment_id": .string(effectiveSegmentID.uuidString),
                    "editing_surface": .string("\(targetTextInputMode)"),
                    "reconciliation_reason": .string("live_responder_after_caret_restore")
                ],
                flush: true
            )
        }
        logEditorInteractionTrace(
            action: "text_editing",
            phase: "begin_committed",
            source: focusTokenPrefix,
            fields: [
                "target_segment_id": .string(effectiveSegmentID.uuidString),
                "previous_editor_mode": .string(previousEditorMode),
                "new_editor_mode": .string(editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"),
                "mode_transition_reason": .string(focusTokenPrefix),
                "is_gap": .bool(effectiveIsGap)
            ],
            flush: true
        )
    }

    func moveKeyboardNavigationUp() {
        let _ = logKeyboardLifecycleFunction()
        guard effectiveKeyboardNavigationMode != nil else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "move_up_no_mode",
                source: "keyboard_navigation",
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "move_up_requested",
            source: "keyboard_navigation"
        )
        requestVerticalKeyboardNavigation(.up)
    }

    func moveKeyboardNavigationDown() {
        let _ = logKeyboardLifecycleFunction()
        guard effectiveKeyboardNavigationMode != nil else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "move_down_no_mode",
                source: "keyboard_navigation",
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "move_down_requested",
            source: "keyboard_navigation"
        )
        requestVerticalKeyboardNavigation(.down)
    }

    func moveKeyboardNavigationLeft() {
        let _ = logKeyboardLifecycleFunction()
        // The floating button's touch lifecycle owns the matching end call.
        // Ending here drops the UITextView resign shield before touch-ended,
        // which can close edit mode when the cursor is already at the edge.
        let didMove = textInputNavigationController.moveCursorLeft()
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "cursor_left",
            source: "keyboard_navigation",
            fields: ["cursor_moved": .bool(didMove)],
            flush: !didMove
        )
    }

    func moveKeyboardNavigationRight() {
        let _ = logKeyboardLifecycleFunction()
        // Keep retention active even when the cursor cannot move further.
        // The button touch-ended callback releases it after UIKit settles.
        let didMove = textInputNavigationController.moveCursorRight()
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "cursor_right",
            source: "keyboard_navigation",
            fields: ["cursor_moved": .bool(didMove)],
            flush: !didMove
        )
    }

    func beginKeyboardNavigationInteraction() {
        let _ = logKeyboardLifecycleFunction()
        logEditorInteractionTrace(
            action: "keyboard_navigation_touch",
            phase: "began",
            source: "keyboard_navigation"
        )
        pendingSyntheticTimelineSameSegmentBlurTask?.cancel()
        pendingSyntheticTimelineSameSegmentBlurTask = nil
        guard !textInputNavigationController.isExplicitKeyboardHideSuppressionActive else {
            editorModeTransitionStore.updateEditingSession(
                editorMode.updatingKeyboardNavigation(active: false)
            )
            return
        }
        let navigationMode = effectiveKeyboardNavigationMode
        if navigationMode == .subtitleEditor {
            textInputNavigationController.beginKeyboardNavigationInteraction(
                from: editingSubtitleEditorID ?? selectedSubtitleID ?? activeSubtitleID
            )
        } else if navigationMode == .timeline {
            textInputNavigationController.beginKeyboardNavigationInteraction(
                from: editingTimelineSubtitleID ?? selectedSubtitleID ?? activeSubtitleID
            )
            if KeyboardConfig.shared.forceSyntheticTimelineSameSegmentBlur,
               editingTimelineSubtitleID != nil {
                shouldInjectSyntheticTimelineSameSegmentBlur = true
            }
        }
        editorModeTransitionStore.updateEditingSession(
            editorMode.updatingKeyboardNavigation(active: true)
        )
    }

    func endKeyboardNavigationInteraction() {
        let _ = logKeyboardLifecycleFunction()
        let shouldPreserveRetention =
            !textInputNavigationController.isExplicitKeyboardHideSuppressionActive
            && (
                keepsKeyboardLockedDuringTextEditing
                || textInputNavigationController.hasAnyActiveTextInputRegistration
                || (
                    suppressTimelineInlineTextFocusDuringUserNavigation
                    && (
                        editingTimelineSubtitleID != nil
                        || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
                    )
                )
                || textInputNavigationController.keyboardNavigationResignShieldSegmentID != nil
                || textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition
            )
        let shouldRestoreTimelineInlineFocusAcquisition =
            !textInputNavigationController.isExplicitKeyboardHideSuppressionActive
            && suppressTimelineInlineTextFocusDuringUserNavigation
            && (
                editingTimelineSubtitleID != nil
                || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
                || textInputNavigationController.keyboardNavigationResignShieldSegmentID != nil
            )
        let syntheticSameSegmentBlurTargetID =
            shouldPreserveRetention
            && shouldInjectSyntheticTimelineSameSegmentBlur
            && KeyboardConfig.shared.forceSyntheticTimelineSameSegmentBlur
            ? editingTimelineSubtitleID
            : nil
        textInputNavigationController.endKeyboardNavigationInteraction(
            preserveRetention: shouldPreserveRetention
        )
        editorModeTransitionStore.updateEditingSession(
            editorMode.updatingKeyboardNavigation(active: false)
        )
        if shouldPreserveRetention {
            preserveKeyboardForLockedEditingIfNeeded()
        }
        if let syntheticSameSegmentBlurTargetID {
            shouldInjectSyntheticTimelineSameSegmentBlur = false
            pendingSyntheticTimelineSameSegmentBlurTask?.cancel()
            pendingSyntheticTimelineSameSegmentBlurTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
                textInputNavigationController.prepareSyntheticLateSameSegmentBlurState(
                    for: syntheticSameSegmentBlurTargetID
                )
                logEditorInteractionTrace(
                    action: "text_focus",
                    phase: "synthetic_same_segment_blur_injected",
                    source: "timeline",
                    fields: ["target_segment_id": .string(syntheticSameSegmentBlurTargetID.uuidString)],
                    flush: true
                )
                handleTextFocusChanged(
                    segmentID: syntheticSameSegmentBlurTargetID,
                    focused: false,
                    mode: .timeline
                )
                pendingSyntheticTimelineSameSegmentBlurTask = nil
            }
        }
        if shouldRestoreTimelineInlineFocusAcquisition {
            suppressTimelineInlineTextFocusDuringUserNavigation = false
        }
        logEditorInteractionTrace(
            action: "keyboard_navigation_touch",
            phase: "ended",
            source: "keyboard_navigation",
            fields: [
                "preserve_retention": .bool(shouldPreserveRetention),
                "restored_inline_focus_acquisition": .bool(shouldRestoreTimelineInlineFocusAcquisition)
            ],
            flush: true
        )
    }

    private func requestVerticalKeyboardNavigation(
        _ direction: KeyboardNavigationOverlayVerticalDirection
    ) {
        let _ = logKeyboardLifecycleFunction()
        applySubtitleEditModeVerticalNavigation(direction)
    }

    func advanceSubtitleEditingFromHardwareReturn() {
        let _ = logKeyboardLifecycleFunction()
        let hasLiveEditingContext =
            editorMode.activeEditingSession != nil
            || editingTimelineSubtitleID != nil
            || editingSubtitleEditorID != nil
            || textInputNavigationController.hasAnyActiveTextInputRegistration
        guard hasLiveEditingContext else { return }

        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        let didAdvance = applySubtitleEditModeVerticalNavigation(.down)
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: didAdvance ? "shift_return_advanced" : "shift_return_kept_last_row",
            source: "hardware_shift_return",
            fields: [
                "did_advance": .bool(didAdvance),
                "caret_destination": .string(didAdvance ? "next_subtitle_document_end" : "current_subtitle")
            ],
            flush: true
        )
    }

}
