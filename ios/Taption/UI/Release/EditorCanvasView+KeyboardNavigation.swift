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
        focusTokenPrefix: String,
        mode: EditorMode,
        onPrepare: () -> Void
    ) {
        let _ = logKeyboardLifecycleFunction()
        if let preferredSurface = mode.activeEditingSession?.surface,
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
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let isGap = subtitles.first(where: { $0.id == segmentID })?.isGap == true
        let previousEditorMode = editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        logEditorInteractionTrace(
            action: "text_editing",
            phase: "begin_requested",
            source: focusTokenPrefix,
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "previous_editor_mode": .string(previousEditorMode),
                "new_editor_mode": .string(mode.activeEditingSession.map { "\($0.surface)" } ?? "normal"),
                "mode_transition_reason": .string(focusTokenPrefix),
                "is_gap": .bool(isGap),
                "sync_playback": .bool(syncPlayback),
                "recenter_selection": .bool(recenterSelection)
            ],
            flush: true
        )
        prepareTextEditingTransferIfNeeded(to: segmentID)
        textInputNavigationController.syncNavigationTargetForEditingEntry(
            to: segmentID,
            isGap: isGap
        )
        onPrepare()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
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
        suppressTimelineInlineTextFocusDuringUserNavigation = false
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
            .updatingSelectedSubtitleID(segmentID)
            .updatingFocusState(isGap ? .keyboardRetained : .pendingAcquisition)
            .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
        // Publish the text-focus target only after the requested editing
        // surface is active. Publishing it while the normal timeline is still
        // installed lets that outgoing row consume the UUID, so the newly
        // created subtitle-editor row never observes a focus transition until
        // the user drags.
        beginNormalSubtitleEditTextFocus(to: segmentID, isGap: isGap)

        if isGap {
            textInputNavigationController.armKeyboardRetentionInput(for: segmentID)
        } else if mode.editingTimelineSubtitleID == segmentID {
            preservedPendingTimelineFocusSegmentID = segmentID
            preservedPendingTimelineFocusUptime = ProcessInfo.processInfo.systemUptime
            scheduleDeferredSubtitleEditTextFocus(to: segmentID)
        } else if mode.editingSubtitleEditorID == segmentID {
            scheduleDeferredSubtitleEditorTextFocus(to: segmentID)
        }
        logEditorInteractionTrace(
            action: "text_editing",
            phase: "begin_committed",
            source: focusTokenPrefix,
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "previous_editor_mode": .string(previousEditorMode),
                "new_editor_mode": .string(editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"),
                "mode_transition_reason": .string(focusTokenPrefix),
                "is_gap": .bool(isGap)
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

    func moveToPreviousSegment() {
        let _ = logKeyboardLifecycleFunction()
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "previous_segment_requested",
            source: "keyboard_navigation"
        )
        let navigationMode = effectiveKeyboardNavigationMode
        if navigationMode == .subtitleEditor {
            guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: editingSubtitleEditorID ?? selectedSubtitleID ?? activeSubtitleID
                  ),
                  let targetID = adjacentKeyboardNavigationTargetID(
                    in: editorSubtitles,
                    currentID: currentID,
                    direction: .up
                  ) else {
                logEditorInteractionTrace(
                    action: "keyboard_navigation",
                    phase: "previous_segment_no_target",
                    source: "keyboard_navigation",
                    flush: true
                )
                textInputNavigationController.endKeyboardNavigationInteraction(preserveRetention: true)
                return
            }
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "previous_segment_resolved",
                source: "keyboard_navigation",
                fields: [
                    "current_segment_id": .string(currentID.uuidString),
                    "target_segment_id": .string(targetID.uuidString)
                ]
            )
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: true,
                recenterSelection: true
            )
        } else if navigationMode == .timeline {
            guard applySubtitleEditModeVerticalNavigation(.up) else {
                logEditorInteractionTrace(
                    action: "keyboard_navigation",
                    phase: "previous_segment_no_target",
                    source: "keyboard_navigation",
                    flush: true
                )
                textInputNavigationController.endKeyboardNavigationInteraction(preserveRetention: true)
                return
            }
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "previous_segment_fast_vertical_navigation",
                source: "keyboard_navigation",
                flush: true
            )
        } else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "previous_segment_no_mode",
                source: "keyboard_navigation",
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
        }
    }

    func moveToNextSegment() {
        let _ = logKeyboardLifecycleFunction()
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "next_segment_requested",
            source: "keyboard_navigation"
        )
        let navigationMode = effectiveKeyboardNavigationMode
        if navigationMode == .subtitleEditor {
            guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: editingSubtitleEditorID ?? selectedSubtitleID ?? activeSubtitleID
                  ),
                  let targetID = adjacentKeyboardNavigationTargetID(
                    in: editorSubtitles,
                    currentID: currentID,
                    direction: .down
                  ) else {
                logEditorInteractionTrace(
                    action: "keyboard_navigation",
                    phase: "next_segment_no_target",
                    source: "keyboard_navigation",
                    flush: true
                )
                textInputNavigationController.endKeyboardNavigationInteraction(preserveRetention: true)
                return
            }
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "next_segment_resolved",
                source: "keyboard_navigation",
                fields: [
                    "current_segment_id": .string(currentID.uuidString),
                    "target_segment_id": .string(targetID.uuidString)
                ]
            )
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: true,
                recenterSelection: true
            )
        } else if navigationMode == .timeline {
            guard applySubtitleEditModeVerticalNavigation(.down) else {
                logEditorInteractionTrace(
                    action: "keyboard_navigation",
                    phase: "next_segment_no_target",
                    source: "keyboard_navigation",
                    flush: true
                )
                textInputNavigationController.endKeyboardNavigationInteraction(preserveRetention: true)
                return
            }
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "next_segment_fast_vertical_navigation",
                source: "keyboard_navigation",
                flush: true
            )
        } else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "next_segment_no_mode",
                source: "keyboard_navigation",
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
        }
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
            editorMode = editorMode.updatingKeyboardNavigation(active: false)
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
        editorMode = editorMode.updatingKeyboardNavigation(active: true)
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
        editorMode = editorMode.updatingKeyboardNavigation(active: false)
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

    func pressKeyboardNavigationEnter() {
        let _ = logKeyboardLifecycleFunction()
        guard let mode = effectiveKeyboardNavigationMode else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "enter_no_mode",
                source: "keyboard_navigation",
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        guard !keepsKeyboardLockedDuringTextEditing else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "enter_preserved_locked_editing",
                source: "keyboard_navigation",
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
            preserveKeyboardForLockedEditingIfNeeded()
            return
        }
        let isAlreadyEditingTimelineText =
            editingTimelineSubtitleID != nil
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
        if mode == .timeline,
           !isAlreadyEditingTimelineText,
           let targetID = editableTimelineTextTargetID(
            textInputNavigationController.keyboardNavigationCurrentSegmentID(
                fallback: editingTimelineSubtitleID ?? selectedSubtitleID ?? activeSubtitleID
            )
           ) {
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
            subtitleEditTextFocusTargetID = targetID
            editorMode = .editingTimeline(
                segmentID: targetID,
                selectedID: targetID,
                focusState: .pendingAcquisition,
                isKeyboardNavigationActive: textInputNavigationController.isKeyboardNavigationInteractionActive
            )
            scheduleDeferredSubtitleEditTextFocus(to: targetID)
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "enter_focus_requested",
                source: "keyboard_navigation",
                fields: [
                    "target_segment_id": .string(targetID.uuidString),
                    "keyboard_edit_entry_requested": .bool(true),
                    "focus_acquisition_scheduled": .bool(true)
                ],
                flush: true
            )
            textInputNavigationController.endKeyboardNavigationInteraction()
            return
        }
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: "enter_dismiss",
            source: "keyboard_navigation",
            flush: true
        )
        dismissActiveSubtitleEditor()
    }

    private func requestVerticalKeyboardNavigation(
        _ direction: KeyboardNavigationOverlayVerticalDirection
    ) {
        let _ = logKeyboardLifecycleFunction()
        applySubtitleEditModeVerticalNavigation(direction)
    }

    private var keyboardNavigationSubtitles: [SubtitleSegment] {
        timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
    }

    private func adjacentKeyboardNavigationTargetID(
        in subtitles: [SubtitleSegment],
        currentID: UUID,
        direction: KeyboardNavigationOverlayVerticalDirection
    ) -> UUID? {
        guard let currentIndex = subtitles.firstIndex(where: { $0.id == currentID }) else {
            return nil
        }
        let step = direction == .up ? -1 : 1
        var nextIndex = currentIndex + step
        while subtitles.indices.contains(nextIndex) {
            let candidate = subtitles[nextIndex]
            if !candidate.isGap {
                return candidate.id
            }
            nextIndex += step
        }
        return nil
    }
}
