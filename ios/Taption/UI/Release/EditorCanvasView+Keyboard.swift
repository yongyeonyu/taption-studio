import GameController
import SwiftUI

extension EditorCanvasView {
    private var effectiveKeyboardNavigationMode: KeyboardNavigationOverlayMode? {
        guard !textInputNavigationController.isExplicitKeyboardHideLatched else {
            return nil
        }
        if let activeKeyboardNavigationMode {
            return activeKeyboardNavigationMode
        }
        if editingSubtitleEditorID != nil {
            return .subtitleEditor
        }
        if editingTimelineSubtitleID != nil {
            return .timeline
        }
        if let activeMode = textInputNavigationController.activeMode {
            return activeMode
        }
        if isSubtitleEditorTextFocused {
            return .subtitleEditor
        }
        if isTimelineSubtitleTextFocused
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing {
            return .timeline
        }
        if keyboardHeight > 80,
           editorMode.isEditing {
            return .timeline
        }
        return nil
    }

    func prepareTextEditingTransferIfNeeded(to segmentID: UUID) {
        let currentEditingID = editingSubtitleEditorID ?? editingTimelineSubtitleID
        guard textInputNavigationController.shouldPrepareSubtitleEditorFocusAcquisition(
            currentEditingSegmentID: currentEditingID,
            targetSegmentID: segmentID
        ) else {
            logEditorInteractionTrace(
                action: "text_focus_transfer",
                phase: "skipped_same_target",
                source: "text_editor",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "current_editing_id": .string(currentEditingID?.uuidString ?? "")
                ]
            )
            return
        }
        // First double-tap entry needs the blur shield, but not the hidden
        // keyboard-retention responder. Retention is only for real transfers.
        let shouldPreserveKeyboard = KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
            hasCurrentEditingTarget: currentEditingID != nil,
            controllerRoutesSpecialNavigationToTextEditing: textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
        )
        textInputNavigationController.prepareSubtitleEditorTransfer(
            to: segmentID,
            preserveKeyboard: shouldPreserveKeyboard
        )
        logEditorInteractionTrace(
            action: "text_focus_transfer",
            phase: "prepared",
            source: "text_editor",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "current_editing_id": .string(currentEditingID?.uuidString ?? ""),
                "preserve_keyboard": .bool(shouldPreserveKeyboard)
            ],
            flush: true
        )
    }

    func handleSelectedSubtitleIDChange(oldValue: UUID?, newValue: UUID?) {
        let isPlaybackSelectionChange = isPlaying
        logEditorInteractionTrace(
            action: "selected_subtitle_change",
            phase: "observed",
            source: "model",
            fields: [
                "old_selected_subtitle_id": .string(oldValue?.uuidString ?? ""),
                "new_selected_subtitle_id": .string(newValue?.uuidString ?? ""),
                "diagnostic_flush_policy": .string(
                    isPlaybackSelectionChange
                        ? "batched_playback_selection"
                        : "immediate_selection_change"
                )
            ],
            flush: !isPlaybackSelectionChange
        )
        requestForcedVoiceInputSpeechPanelIfNeeded()
        if voiceScriptState.isActive, let newValue {
            timelineSelectionFollowBehavior = .center
            timelineSelectionFocusToken = "voice-script-select:\(newValue.uuidString):\(UUID().uuidString)"
        }
        if suppressTextFocusTransferDuringPlaybackSelectionChange(newValue) {
            return
        }
        if !editorMode.isEditing {
            editorMode = .normal(selectedID: newValue)
            return
        }
        guard let id = newValue else { return }

        let isTimelineNavigationSelection =
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: subtitleEditorScrollFollowSource,
                hasNavigationFocusFrame: timelineNavigationFocusFrame != nil,
                isInlineFocusSuppressedDuringNavigation: suppressTimelineInlineTextFocusDuringUserNavigation,
                isWithinNavigationSuppressionWindow: ProcessInfo.processInfo.systemUptime
                    < suppressTextEditingTransferForTimelineNavigationUntil
            )
        guard !isTimelineNavigationSelection else {
            let syncedEditingTarget = synchronizeTimelineEditingTargetDuringPlayheadNavigation(
                to: id,
                source: "model"
            )
            if !syncedEditingTarget {
                editorMode = editorMode.updatingSelectedSubtitleID(id)
            }
            logEditorInteractionTrace(
                action: "selected_subtitle_change",
                phase: syncedEditingTarget
                    ? "timeline_navigation_editing_target_synced"
                    : "applied_without_text_transfer",
                source: "model",
                fields: [
                    "new_selected_subtitle_id": .string(id.uuidString),
                    "suppressed_text_transfer": .bool(true),
                    "synced_editing_target": .bool(syncedEditingTarget),
                    "suppression_source": .string(String(describing: subtitleEditorScrollFollowSource)),
                    "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1)
                ],
                flush: true
            )
            return
        }

        let currentEditingID = editingSubtitleEditorID ?? editingTimelineSubtitleID
        let isFastNavigationFocusTarget = textInputNavigationController.isFastNavigationFocusTarget(id)
        let isExistingEditingTarget = currentEditingID == id
        let stalePendingTransferID = textInputNavigationController.pendingSubtitleEditorTransferTargetID
        let clearedStalePendingTransfer =
            isExistingEditingTarget
            && stalePendingTransferID != nil
            && stalePendingTransferID != id

        if clearedStalePendingTransfer {
            textInputNavigationController.cancelPendingSubtitleEditorTransfer(
                preservingKeyboardFor: id
            )
        }

        if !isFastNavigationFocusTarget && !isExistingEditingTarget {
            prepareTextEditingTransferIfNeeded(to: id)
        }
        editorMode = editorMode.updatingSelectedSubtitleID(id)
        if isFastNavigationFocusTarget {
            editorMode = editorMode.updatingEditingTarget(
                id,
                focusState: .pendingAcquisition
            )
        } else if !isExistingEditingTarget {
            editorMode = editorMode.updatingEditingTarget(
                id,
                focusState: .transferring
            )
        }
        logEditorInteractionTrace(
            action: "selected_subtitle_change",
            phase: isExistingEditingTarget
                ? "applied_existing_editing_target"
                : "applied_text_transfer",
            source: "model",
            fields: [
                "new_selected_subtitle_id": .string(id.uuidString),
                "is_fast_navigation_focus_target": .bool(isFastNavigationFocusTarget),
                "is_existing_editing_target": .bool(isExistingEditingTarget),
                "cleared_stale_pending_transfer": .bool(clearedStalePendingTransfer),
                "stale_pending_transfer_id": .string(stalePendingTransferID?.uuidString ?? "")
            ],
            flush: true
        )
    }

    func suppressTextFocusTransferDuringPlaybackSelectionChange(_ newValue: UUID?) -> Bool {
        guard editorMode.isEditing,
              isPlaying,
              let id = newValue else {
            return false
        }
        let previousEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        let hasEditablePlaybackSelection = editableTimelineTextTargetID(id) != nil
        if hasEditablePlaybackSelection {
            textInputNavigationController.keepKeyboardRetentionActive()
            suppressTimelineInlineTextFocusDuringUserNavigation = true
            editorMode = editorMode
                .updatingPlaybackVisualSelection(
                    id,
                    isKeyboardNavigationActive: textInputNavigationController.isKeyboardNavigationInteractionActive
                )
            preservedPendingTimelineFocusSegmentID = previousEditingID
            preservedPendingTimelineFocusUptime = ProcessInfo.processInfo.systemUptime
        } else {
            editorMode = editorMode.updatingSelectedSubtitleID(id)
        }
        logEditorInteractionTrace(
            action: "selected_subtitle_change",
            phase: hasEditablePlaybackSelection
                ? "focus_transfer_suppressed_during_playback_visual_selection_synced"
                : "focus_transfer_suppressed_during_playback_no_editable_target",
            source: "playback",
            fields: [
                "new_selected_subtitle_id": .string(id.uuidString),
                "previous_editing_id": .string(previousEditingID?.uuidString ?? ""),
                "editing_target_before": .string(previousEditingID?.uuidString ?? ""),
                "editing_target_after": .string((editingTimelineSubtitleID ?? editingSubtitleEditorID)?.uuidString ?? ""),
                "synced_visual_selection": .bool(hasEditablePlaybackSelection),
                "synced_editing_target": .bool(false),
                "prepared_playback_transfer_preservation": .bool(false),
                "suppressed_inline_focus_during_playback": .bool(hasEditablePlaybackSelection),
                "preserved_editing_session": .bool(true),
                "active_subtitle_sync_source": .string("playback_active_subtitle_sync"),
                "diagnostic_flush_policy": .string("batched_playback_selection")
            ],
            flush: false
        )
        return true
    }

    @discardableResult
    func synchronizeTimelineEditingTargetDuringPlayheadNavigation(
        to targetID: UUID,
        source: String
    ) -> Bool {
        guard editorMode.isEditing else { return false }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let targetSegment = subtitles.first(where: { $0.id == targetID })
        guard targetSegment != nil,
              targetSegment?.isGap == false else {
            let currentEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
            logEditorInteractionTrace(
                action: "timeline_scrub_edit_cursor_sync",
                phase: targetSegment?.isGap == true
                    ? "gap_or_no_editable_target_preserved"
                    : "skipped_no_editable_navigation_target",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID.uuidString),
                    "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                    "active_subtitle_id": .string(activeSubtitleID?.uuidString ?? ""),
                    "target_segment_present": .bool(targetSegment != nil),
                    "target_is_gap": .bool(targetSegment?.isGap == true),
                    "preserved_existing_editing_target": .bool(currentEditingID != nil),
                    "current_editing_id": .string(currentEditingID?.uuidString ?? "")
                ],
                flush: true
            )
            return false
        }

        let previousEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        editorMode = editorMode
            .updatingSelectedSubtitleID(targetID)
            .updatingEditingTarget(targetID, focusState: .keyboardRetained)
            .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
        preservedPendingTimelineFocusSegmentID = targetID
        preservedPendingTimelineFocusUptime = ProcessInfo.processInfo.systemUptime
        logEditorInteractionTrace(
            action: "timeline_scrub_edit_cursor_sync",
            phase: previousEditingID == targetID
                ? "navigation_target_already_synced"
                : "navigation_target_synced_without_focus_transfer",
            source: source,
            fields: [
                "target_segment_id": .string(targetID.uuidString),
                "previous_editing_id": .string(previousEditingID?.uuidString ?? ""),
                "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1),
                "suppressed_text_transfer": .bool(true)
            ],
            flush: true
        )
        return true
    }

    func synchronizeTimelineEditingTargetAfterPlayheadScrub(source: String) {
        guard editorMode.isEditing else { return }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        guard let targetID = selectedSubtitleID ?? activeSubtitleID else {
            logEditorInteractionTrace(
                action: "timeline_scrub_edit_cursor_sync",
                phase: "skipped_no_editable_target",
                source: source,
                fields: [
                    "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                    "active_subtitle_id": .string(activeSubtitleID?.uuidString ?? "")
                ],
                flush: true
            )
            return
        }
        let targetSegment = subtitles.first(where: { $0.id == targetID })
        guard targetSegment != nil,
              targetSegment?.isGap == false else {
            let currentEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
            logEditorInteractionTrace(
                action: "timeline_scrub_edit_cursor_sync",
                phase: targetSegment?.isGap == true
                    ? "gap_or_no_editable_target_preserved"
                    : "skipped_no_editable_target",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID.uuidString),
                    "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                    "active_subtitle_id": .string(activeSubtitleID?.uuidString ?? ""),
                    "target_segment_present": .bool(targetSegment != nil),
                    "target_is_gap": .bool(targetSegment?.isGap == true),
                    "preserved_existing_editing_target": .bool(currentEditingID != nil),
                    "current_editing_id": .string(currentEditingID?.uuidString ?? "")
                ],
                flush: true
            )
            return
        }

        let currentEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        guard currentEditingID != targetID else {
            let targetHasFocusedRegistration =
                textInputNavigationController.hasActiveTextInputRegistration(
                    mode: .timeline,
                    segmentID: targetID
                )
                && textInputNavigationController.hasFocusedTextInputRegistration
            let needsFocusAcquisition = !targetHasFocusedRegistration
            editorMode = editorMode.updatingSelectedSubtitleID(targetID)
            if needsFocusAcquisition {
                textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
                scheduleDeferredSubtitleEditTextFocus(to: targetID)
                editorMode = editorMode
                    .updatingEditingTarget(targetID, focusState: .pendingAcquisition)
                    .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            }
            logEditorInteractionTrace(
                action: "timeline_scrub_edit_cursor_sync",
                phase: needsFocusAcquisition
                    ? "applied_text_transfer_existing_target"
                    : "skipped_existing_target",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID.uuidString),
                    "current_editing_id": .string(currentEditingID?.uuidString ?? ""),
                    "target_has_focused_registration": .bool(targetHasFocusedRegistration),
                    "needed_focus_acquisition": .bool(needsFocusAcquisition)
                ],
                flush: true
            )
            return
        }

        prepareTextEditingTransferIfNeeded(to: targetID)
        editorMode = editorMode
            .updatingSelectedSubtitleID(targetID)
            .updatingEditingTarget(targetID, focusState: .transferring)
        logEditorInteractionTrace(
            action: "timeline_scrub_edit_cursor_sync",
            phase: "applied_text_transfer",
            source: source,
            fields: [
                "target_segment_id": .string(targetID.uuidString),
                "previous_editing_id": .string(currentEditingID?.uuidString ?? ""),
                "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1)
            ],
            flush: true
        )
    }

    func handlePlaybackStateChangedForTimelineTextFocus(isPlaying playing: Bool) {
        guard !playing else { return }
        let hadSuppressedInlineFocus = suppressTimelineInlineTextFocusDuringUserNavigation
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        guard !releaseStaleTextEditingStateForNonTextInteractionIfNeeded(
            reason: "playback_stop",
            source: "playback"
        ) else {
            return
        }
        let stopTargetID = editableTimelineTextTargetID(selectedSubtitleID) ?? editingTimelineSubtitleID
        guard let targetID = stopTargetID,
              !textInputNavigationController.isExplicitKeyboardHideSuppressionActive else {
            if hadSuppressedInlineFocus {
                logEditorInteractionTrace(
                    action: "playback_text_focus",
                    phase: "inline_focus_suppression_cleared",
                    source: "playback",
                    fields: [
                        "had_suppressed_inline_focus": .bool(hadSuppressedInlineFocus),
                        "target_segment_id": .string(editingTimelineSubtitleID?.uuidString ?? ""),
                        "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                        "has_pending_explicit_keyboard_hide": .bool(
                            textInputNavigationController.hasPendingExplicitKeyboardHide
                        )
                    ],
                    flush: true
                )
            }
            return
        }
        let previousEditingID = editingTimelineSubtitleID
        if previousEditingID != targetID {
            editorMode = editorMode
                .updatingEditingTarget(targetID, focusState: .pendingAcquisition)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
        }
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
        scheduleDeferredSubtitleEditTextFocus(to: targetID)
        logEditorInteractionTrace(
            action: "playback_text_focus",
            phase: previousEditingID == targetID
                ? "restored_after_playback"
                : "retargeted_and_restored_after_playback",
            source: "playback",
            fields: [
                "target_segment_id": .string(targetID.uuidString),
                "previous_editing_id": .string(previousEditingID?.uuidString ?? ""),
                "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "had_suppressed_inline_focus": .bool(hadSuppressedInlineFocus),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive)
            ],
            flush: true
        )
    }

    func activeTextEditingTransferTargetID(fallback segmentID: UUID) -> UUID {
        textInputNavigationController.pendingSubtitleEditorTransferTargetID ?? segmentID
    }

    func editableTimelineTextTargetID(_ candidate: UUID?) -> UUID? {
        guard let candidate else { return nil }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        guard let segment = subtitles.first(where: { $0.id == candidate }),
              !segment.isGap else {
            return nil
        }
        return candidate
    }

    func timelineKeyboardPreservationTarget(fallback segmentID: UUID) -> (id: UUID, source: String) {
        let navigationCurrentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
            fallback: selectedSubtitleID ?? activeSubtitleID ?? segmentID
        )
        let candidates: [(UUID?, String)] = [
            (textInputNavigationController.pendingSubtitleEditorTransferTargetID, "pending_transfer"),
            (selectedSubtitleID, "selected_subtitle"),
            (activeSubtitleID, "active_subtitle"),
            (textInputNavigationController.boundaryDragKeyboardPreservationSegmentID, "boundary_preservation"),
            (navigationCurrentID, "keyboard_navigation_current"),
            (segmentID, "fallback_segment")
        ]
        for (candidate, source) in candidates {
            if let id = editableTimelineTextTargetID(candidate) {
                return (id, source)
            }
        }
        return (segmentID, "fallback_noneditable")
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
            logEditorInteractionTrace(
                action: "keyboard_frame",
                phase: "missing_frame",
                source: "keyboard_notification",
                flush: true
            )
            if suppressKeyboardHideForEscapeIfNeeded() {
                return
            }
            if dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
                source: "keyboard_frame_missing",
                notificationHeight: nil
            ) {
                return
            }
            if preservePendingTimelineFocusAcquisitionKeyboardCollapse(
                source: "keyboard_frame_missing",
                notificationHeight: nil
            ) {
                return
            }
            if !textInputNavigationController.isExplicitKeyboardHideSuppressionActive, preserveKeyboardForLockedEditingIfNeeded() {
                keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
                return
            }
            keyboardHeight = 0
            dismissEditingForKeyboardFrameHideIfNeeded()
            return
        }
        let height = keyboardFrame.height
        if height <= 80, suppressKeyboardHideForEscapeIfNeeded() {
            logEditorInteractionTrace(
                action: "keyboard_frame",
                phase: "suppressed_escape",
                source: "keyboard_notification",
                fields: ["notification_keyboard_height": .double(Double(height))],
                flush: true
            )
            return
        }
        if height <= 80,
           dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
            source: "keyboard_frame",
            notificationHeight: height
           ) {
            return
        }
        if height <= 80,
           preservePendingTimelineFocusAcquisitionKeyboardCollapse(
            source: "keyboard_frame",
            notificationHeight: height
           ) {
            return
        }
        if height <= 80, !textInputNavigationController.isExplicitKeyboardHideSuppressionActive, preserveKeyboardForLockedEditingIfNeeded() {
            keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
            logEditorInteractionTrace(
                action: "keyboard_frame",
                phase: "preserved_locked_editing",
                source: "keyboard_notification",
                fields: [
                    "notification_keyboard_height": .double(Double(height)),
                    "boundary_drag_keyboard_preservation_active": .bool(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                    ),
                    "is_boundary_drag_active": .bool(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                    ),
                    "keyboard_preservation_reason": .string(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                            ? "boundary_drag_active"
                            : "locked_editing"
                    ),
                    "dismiss_prevention_reason": .string(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                            ? "boundary_drag_active"
                            : "locked_editing"
                    ),
                    "keyboard_hide_prevented": .bool(true),
                    "keyboard_dismiss_prevented": .bool(true),
                    "blocking_focus_acquisition_for_keyboard_hide": .bool(
                        textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                    )
                ],
                flush: true
            )
            return
        }
        if height > 80, editingTimelineSubtitleID != nil {
            keyboardHeight = max(keyboardHeight, height)
        } else {
            keyboardHeight = height
        }
        if height > 80,
           editingSubtitleEditorID != nil
            || editingTimelineSubtitleID != nil
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing {
            keyboardWasVisibleDuringTextEditingSession = true
        }
        logEditorInteractionTrace(
            action: "keyboard_frame",
            phase: height > 80 ? "shown_or_changed" : "hidden_or_collapsed",
            source: "keyboard_notification",
            fields: [
                "notification_keyboard_height": .double(Double(height)),
                "applied_keyboard_height": .double(Double(keyboardHeight)),
                "boundary_drag_keyboard_preservation_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "is_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(
                    textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                ),
                "keyboard_preservation_reason": .string(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                        ? "boundary_drag_active"
                        : ""
                ),
                "dismiss_prevention_reason": .string(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                        ? "boundary_drag_active"
                        : ""
                ),
                "keyboard_hide_prevented": .bool(height <= 80),
                "keyboard_dismiss_prevented": .bool(height <= 80),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive)
            ],
            flush: height <= 80
        )
        if height <= 80 {
            dismissEditingForKeyboardFrameHideIfNeeded()
        }
    }

    func dismissEditingForKeyboardFrameHideIfNeeded() {
        if dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
            source: "keyboard_frame_hide_dismiss_check",
            notificationHeight: keyboardHeight
        ) {
            return
        }
        if let segmentID = editingTimelineSubtitleID ?? preservedPendingTimelineFocusSegmentID,
           preserveRecentTimelineFocusGraceKeyboardCollapse(
            segmentID: segmentID,
            source: "keyboard_frame_hide_dismiss_check",
            notificationHeight: keyboardHeight
           ) {
            return
        }
        guard !preservePendingTimelineFocusAcquisitionKeyboardCollapse(
            source: "keyboard_frame_hide_dismiss_check",
            notificationHeight: keyboardHeight
        ) else {
            return
        }
        let hasFocusedTextInput =
            isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasFocusedTextInputRegistration
        if hasFocusedTextInput,
           !textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
            keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
            keyboardHideBeganWithActiveTextInput = false
            logEditorInteractionTrace(
                action: "keyboard_frame_hide_dismiss_check",
                phase: "preserved_focused_text_input",
                source: "keyboard_notification",
                fields: [
                    "keyboard_hide_prevented": .bool(true),
                    "keyboard_dismiss_prevented": .bool(true),
                    "keyboard_preservation_reason": .string("focused_text_input_waiting_for_hide_notification"),
                    "dismiss_prevention_reason": .string("focused_text_input_waiting_for_hide_notification")
                ],
                flush: true
            )
            return
        }
        let shouldDismissEditing = KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
            keyboardHeight: keyboardHeight,
            isHardwareKeyboardActive: GCKeyboard.coalesced != nil,
            isFloatingNavigationInteractionActive: textInputNavigationController.isKeyboardNavigationInteractionActive,
            isKeyboardRetentionActive: textInputNavigationController.isKeyboardRetentionActive,
            isKeyboardPersistenceLocked: keepsKeyboardLockedDuringTextEditing,
            hasPendingSubtitleEditorTransfer: textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
            isBlockingFocusAcquisitionForKeyboardHide: textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide,
            hasRecentKeyboardPreservingTouch: textInputNavigationController.hasRecentKeyboardPreservingTouch(),
            hasPendingExplicitKeyboardHide: textInputNavigationController.isExplicitKeyboardHideSuppressionActive,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        let hasEditingSession = editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil
        let shouldTreatFrameHideAsExplicit =
            !shouldDismissEditing
            && keyboardWasVisibleDuringTextEditingSession
            && hasEditingSession
            && GCKeyboard.coalesced == nil
            && !textInputNavigationController.isKeyboardNavigationInteractionActive
            && !textInputNavigationController.isKeyboardRetentionActive
            && textInputNavigationController.pendingSubtitleEditorTransferTargetID == nil
            && !textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
        logEditorInteractionTrace(
            action: "keyboard_frame_hide_dismiss_check",
            phase: shouldDismissEditing || shouldTreatFrameHideAsExplicit ? "will_dismiss" : "preserved",
            source: "keyboard_notification",
            fields: [
                "should_dismiss_editing": .bool(shouldDismissEditing),
                "frame_hide_treated_as_explicit": .bool(shouldTreatFrameHideAsExplicit),
                "keyboard_was_visible_during_text_editing": .bool(keyboardWasVisibleDuringTextEditingSession),
                "boundary_drag_keyboard_preservation_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "is_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(
                    textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                ),
                "keyboard_preservation_reason": .string(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                        ? "boundary_drag_active"
                        : ""
                ),
                "dismiss_prevention_reason": .string(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                        ? "boundary_drag_active"
                        : ""
                ),
                "keyboard_hide_prevented": .bool(!shouldDismissEditing && !shouldTreatFrameHideAsExplicit),
                "keyboard_dismiss_prevented": .bool(!shouldDismissEditing && !shouldTreatFrameHideAsExplicit),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive)
            ],
            flush: true
        )
        guard shouldDismissEditing || shouldTreatFrameHideAsExplicit else {
            return
        }
        if shouldTreatFrameHideAsExplicit {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        }
        dismissActiveSubtitleEditor()
    }

    @discardableResult
    func dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
        source: String,
        notificationHeight: CGFloat?
    ) -> Bool {
        guard KeyboardNavigationOverlayPolicy.shouldDismissEmptyTimelineEditingOnKeyboardHide(
            timelineSubtitleCount: timelineSubtitles.count,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        ) else {
            return false
        }
        let targetSegmentID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        keyboardHeight = 0
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false
        preservedPendingTimelineFocusSegmentID = nil
        preservedPendingTimelineFocusUptime = 0
        textInputNavigationController.beginExplicitKeyboardHideRequest(for: targetSegmentID)
        cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "empty_timeline_editing_dismissed",
            source: source,
            fields: [
                "target_segment_id": .string(targetSegmentID?.uuidString ?? ""),
                "notification_keyboard_height": .double(Double(notificationHeight ?? -1)),
                "keyboard_height_after_hide_decision": .double(0),
                "timeline_subtitle_count": .int(timelineSubtitles.count),
                "editor_subtitle_count": .int(editorSubtitles.count),
                "synthetic_editor_gap_present": .bool(editorSubtitles.contains(where: \.isGap)),
                "keyboard_hide_prevented": .bool(false),
                "keyboard_dismiss_prevented": .bool(false),
                "keyboard_hide_decision_reason": .string("empty_document_timeline")
            ],
            flush: true
        )
        dismissActiveSubtitleEditor()
        return true
    }

    func preservePendingTimelineFocusAcquisitionKeyboardCollapse(
        source: String,
        notificationHeight: CGFloat?
    ) -> Bool {
        guard !textInputNavigationController.isExplicitKeyboardHideSuppressionActive,
              let activeSession = editorMode.activeEditingSession,
              activeSession.surface == .timeline,
              !isTimelineSubtitleTextFocused,
              !textInputNavigationController.hasFocusedTextInputRegistration else {
            return false
        }
        let targetSegmentID = activeSession.targetSegmentID
        let isPendingTimelineFocus =
            activeSession.focusState == .pendingAcquisition
            || subtitleEditTextFocusTargetID == targetSegmentID
            || textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition
            || textInputNavigationController.pendingSubtitleEditorTransferTargetID == targetSegmentID
        guard isPendingTimelineFocus else {
            return false
        }
        keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
        keyboardHideBeganWithActiveTextInput = false
        preservedPendingTimelineFocusSegmentID = targetSegmentID
        preservedPendingTimelineFocusUptime = ProcessInfo.processInfo.systemUptime
        let shouldRearmFocus = !textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        if shouldRearmFocus {
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetSegmentID)
            scheduleDeferredSubtitleEditTextFocus(to: targetSegmentID)
        }
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: shouldRearmFocus
                ? "preserved_pending_timeline_focus_acquisition"
                : "preserved_boundary_drag_without_focus_rearm",
            source: source,
            fields: [
                "target_segment_id": .string(targetSegmentID.uuidString),
                "notification_keyboard_height": .double(Double(notificationHeight ?? -1)),
                "keyboard_height_after_hide_decision": .double(Double(keyboardHeight)),
                "editing_focus_state": .string("\(activeSession.focusState)"),
                "keyboard_hide_prevented": .bool(true),
                "keyboard_dismiss_prevented": .bool(true),
                "keyboard_preservation_reason": .string(
                    shouldRearmFocus
                        ? "pending_timeline_focus_acquisition"
                        : "boundary_drag_active"
                ),
                "dismiss_prevention_reason": .string(
                    shouldRearmFocus
                        ? "pending_timeline_focus_acquisition"
                        : "boundary_drag_active"
                ),
                "suppressed_focus_rearm_for_boundary_drag": .bool(!shouldRearmFocus)
            ],
            flush: true
        )
        return true
    }

    func shouldRestorePendingTimelineFocusAfterPreservedKeyboardHide(for segmentID: UUID) -> Bool {
        guard !textInputNavigationController.isExplicitKeyboardHideSuppressionActive,
              preservedPendingTimelineFocusSegmentID == segmentID else {
            return false
        }
        return ProcessInfo.processInfo.systemUptime - preservedPendingTimelineFocusUptime <= 1.5
    }

    func preserveRecentTimelineFocusGraceKeyboardCollapse(
        segmentID: UUID,
        source: String,
        notificationHeight: CGFloat?
    ) -> Bool {
        guard shouldRestorePendingTimelineFocusAfterPreservedKeyboardHide(for: segmentID) else {
            return false
        }
        keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
        keyboardHideBeganWithActiveTextInput = false
        let shouldRearmFocus = !textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        if shouldRearmFocus {
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
            scheduleDeferredSubtitleEditTextFocus(to: segmentID)
        }
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: shouldRearmFocus
                ? (
                    source == "keyboard_did_hide"
                        ? "did_hide_preserved_pending_focus_reacquisition"
                        : "preserved_recent_timeline_focus_grace"
                )
                : "preserved_boundary_drag_recent_focus_without_rearm",
            source: source,
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "notification_keyboard_height": .double(Double(notificationHeight ?? -1)),
                "keyboard_height_after_hide_decision": .double(Double(keyboardHeight)),
                "keyboard_hide_prevented": .bool(true),
                "keyboard_dismiss_prevented": .bool(true),
                "keyboard_preservation_reason": .string(
                    shouldRearmFocus
                        ? "recent_timeline_focus_grace"
                        : "boundary_drag_active"
                ),
                "dismiss_prevention_reason": .string(
                    shouldRearmFocus
                        ? "recent_timeline_focus_grace"
                        : "boundary_drag_active"
                ),
                "suppressed_focus_rearm_for_boundary_drag": .bool(!shouldRearmFocus)
            ],
            flush: true
        )
        return true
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
        textInputNavigationController.resumeTextEditingAfterExplicitKeyboardHide()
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
        beginNormalSubtitleEditTextFocus(to: segmentID, isGap: isGap)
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

        if isGap {
            textInputNavigationController.armKeyboardRetentionInput(for: segmentID)
        } else if mode.editingTimelineSubtitleID == segmentID {
            preservedPendingTimelineFocusSegmentID = segmentID
            preservedPendingTimelineFocusUptime = ProcessInfo.processInfo.systemUptime
            scheduleDeferredSubtitleEditTextFocus(to: segmentID)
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

    func handleTextFocusChanged(
        segmentID: UUID,
        focused: Bool,
        mode: KeyboardNavigationOverlayMode
    ) {
        logEditorInteractionTrace(
            action: "text_focus",
            phase: focused ? "focused_event" : "blurred_event",
            source: "\(mode)",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "text_focus_event_is_focused": .bool(focused),
                "text_focus_event_mode": .string("\(mode)"),
                "text_focus_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "text_focus_has_pending_transfer": .bool(
                    textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil
                ),
                "text_focus_has_pending_explicit_hide": .bool(
                    textInputNavigationController.hasPendingExplicitKeyboardHide
                ),
                "text_focus_ignore_acquisition_for_target": .bool(
                    textInputNavigationController.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(
                        for: segmentID
                    )
                ),
                "text_focus_keyboard_retention_active": .bool(
                    textInputNavigationController.isKeyboardRetentionActive
                ),
                "text_focus_has_active_registration_for_target": .bool(
                    textInputNavigationController.hasActiveTextInputRegistration(
                        mode: mode,
                        segmentID: segmentID
                    )
                ),
                "text_focus_keyboard_hide_began_with_active_text_input": .bool(
                    keyboardHideBeganWithActiveTextInput
                )
            ],
            flush: true
        )
        if focused {
            cancelVoiceInputPanels()
            keyboardHideBeganWithActiveTextInput = false
            editorMode = textEditingMode(mode, segmentID: segmentID)
                .updatingSelectedSubtitleID(segmentID)
                .updatingFocusState(.focused)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            pendingSubtitleSelectionAction = nil
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "focused_committed",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            if textInputNavigationController.consumeExplicitKeyboardHideIfReady(
                focusedSegmentID: segmentID
            ) {
                cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
                logEditorInteractionTrace(
                    action: "keyboard_hide",
                    phase: "explicit_keyboard_hide_consumed_after_transition",
                    source: "text_focus",
                    fields: ["target_segment_id": .string(segmentID.uuidString)],
                    flush: true
                )
                dismissActiveSubtitleEditor()
                return
            }
            if textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
                cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
                dismissActiveSubtitleEditor()
                return
            }
        } else if textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
            preservedPendingTimelineFocusSegmentID = nil
            preservedPendingTimelineFocusUptime = 0
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            if isEditingTextInputMode(mode, segmentID: segmentID) {
                editorMode = .normal(selectedID: selectedSubtitleID)
            }
            clearTimelineNavigationFocusForEditingExit(
                reason: "explicit_keyboard_hide_suppressed_refocus",
                source: "\(mode)"
            )
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "suppressed_refocus_for_explicit_hide",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "blocked_same_segment_refocus_for_keyboard_hide": .bool(true)
                ],
                flush: true
            )
            return
        } else if mode == .timeline,
                  shouldRestorePendingTimelineFocusAfterPreservedKeyboardHide(for: segmentID) {
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
            subtitleEditTextFocusTargetID = segmentID
            scheduleDeferredSubtitleEditTextFocus(to: segmentID)
            editorMode = textEditingMode(mode, segmentID: segmentID)
                .updatingSelectedSubtitleID(segmentID)
                .updatingFocusState(.pendingAcquisition)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_restored_pending_timeline_focus_after_keyboard_hide",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "keyboard_preservation_reason": .string("pending_timeline_focus_acquisition"),
                    "dismiss_prevention_reason": .string("pending_timeline_focus_acquisition")
                ],
                flush: true
            )
            return
        } else if mode == .timeline,
                  textInputNavigationController.isBoundaryDragKeyboardPreservationActive {
            let previousEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
            let preservationTarget = timelineKeyboardPreservationTarget(fallback: segmentID)
            let preservedSegmentID = preservationTarget.id
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
                .updatingSelectedSubtitleID(preservedSegmentID)
                .updatingFocusState(.keyboardRetained)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_boundary_drag",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "preserved_segment_id": .string(preservedSegmentID.uuidString),
                    "previous_editing_id": .string(previousEditingID?.uuidString ?? ""),
                    "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                    "active_subtitle_id": .string(activeSubtitleID?.uuidString ?? ""),
                    "preservation_target_source": .string(preservationTarget.source),
                    "blur_preservation_target_reconciled": .bool(preservedSegmentID != segmentID),
                    "is_boundary_drag_active": .bool(true),
                    "keyboard_preservation_reason": .string("boundary_drag_active"),
                    "ui_mode_transition": .string("timeline_blur -> editingTimeline(keyboardRetained)")
                ],
                flush: true
            )
            return
        } else if textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil {
            let preservedSegmentID = activeTextEditingTransferTargetID(fallback: segmentID)
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
                .updatingSelectedSubtitleID(preservedSegmentID)
                .updatingFocusState(.transferring)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_pending_transfer",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            // Prevent the editor mode from degrading to .normal while focus transfer is active
            return
        } else if textInputNavigationController.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(
            for: segmentID
        ) {
            let preservedSegmentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                fallback: selectedSubtitleID ?? segmentID
            ) ?? segmentID
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
                .updatingSelectedSubtitleID(preservedSegmentID)
                .updatingFocusState(.pendingAcquisition)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_acquisition_shield",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            // The new text view may still be claiming first responder while a stale blur
            // from the previous instance arrives. Keep the edit session alive until the
            // acquisition shield drains.
            return
        } else if textInputNavigationController.isKeyboardRetentionActive {
            let preservedSegmentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                fallback: selectedSubtitleID ?? segmentID
            ) ?? segmentID
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
                .updatingSelectedSubtitleID(preservedSegmentID)
                .updatingFocusState(.keyboardRetained)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_keyboard_retention",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        } else if keepsKeyboardLockedDuringTextEditing, isEditingTextInputMode(mode, segmentID: segmentID) {
            subtitleEditTextFocusTargetID = segmentID
            editorMode = editorMode.updatingFocusState(.keyboardRetained)
            preserveKeyboardForLockedEditingIfNeeded()
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_locked_editing",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        } else if textInputNavigationController.hasActiveTextInputRegistration(
            mode: mode,
            segmentID: segmentID
        ) {
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_ignored_active_registration",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
            from: segmentID
        ) {
            let transferTargetID = activeTextEditingTransferTargetID(fallback: segmentID)
            editorMode = textEditingMode(
                mode,
                segmentID: transferTargetID
            )
            .updatingSelectedSubtitleID(transferTargetID)
            .updatingFocusState(.transferring)
            .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_transfer_source",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
        } else if let preservedSegmentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
            fallback: selectedSubtitleID
        ),
        preservedSegmentID != segmentID,
        (timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles).contains(where: { $0.id == preservedSegmentID }) {
            // Keep gap and post-gap selections alive even if UIKit delivers a stale blur
            // before the next editor field finishes claiming first responder.
            let rearmedPreservedFocusAcquisition =
                mode == .timeline
                && !textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition
                && !textInputNavigationController.isKeyboardRetentionActive
                && !textInputNavigationController.isExplicitKeyboardHideSuppressionActive
            if rearmedPreservedFocusAcquisition {
                textInputNavigationController.prepareFastNavigationFocusAcquisition(
                    to: preservedSegmentID
                )
            }
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
                .updatingSelectedSubtitleID(preservedSegmentID)
                .updatingFocusState(
                    rearmedPreservedFocusAcquisition ? .pendingAcquisition : .transferring
                )
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_navigation_id",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "preserved_segment_id": .string(preservedSegmentID.uuidString),
                    "rearmed_focus_acquisition": .bool(rearmedPreservedFocusAcquisition)
                ],
                flush: true
            )
        } else if mode == .timeline,
                  suppressTimelineInlineTextFocusDuringUserNavigation,
                  let preservedSegmentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                    fallback: selectedSubtitleID ?? segmentID
                  ),
                  (timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles).contains(where: { $0.id == preservedSegmentID }) {
            editorMode = textEditingMode(mode, segmentID: preservedSegmentID)
                .updatingSelectedSubtitleID(preservedSegmentID)
                .updatingFocusState(.transferring)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_user_navigation_suppression",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "preserved_segment_id": .string(preservedSegmentID.uuidString)
                ],
                flush: true
            )
        } else if mode == .timeline {
            // A same-segment tap can briefly blur the inline UITextView before UIKit
            // immediately re-focuses it. On the iPad, the final blur can also land a
            // beat after the fast-navigation handoff target was recorded, so keep
            // the same-segment edit session alive when any recent keyboard-
            // preserving interaction is still within a tight window.
            let hadRecentTargetKeyboardPreservingTouch =
                textInputNavigationController.hadRecentKeyboardPreservingTouch(
                    for: segmentID,
                    maximumAge: 0.5
                )
            let hadAnyRecentKeyboardPreservingTouch =
                textInputNavigationController.hasRecentKeyboardPreservingTouch(
                    maximumAge: 0.5
                )
            let isEditingTimelineSegment = isEditingTextInputMode(mode, segmentID: segmentID)
            guard KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(
                selectedSubtitleID: selectedSubtitleID,
                blurredSegmentID: segmentID,
                keyboardHeight: keyboardHeight,
                keyboardHideBeganWithActiveTextInput: keyboardHideBeganWithActiveTextInput,
                hadRecentTargetKeyboardPreservingTouch: hadRecentTargetKeyboardPreservingTouch,
                hadAnyRecentKeyboardPreservingTouch: hadAnyRecentKeyboardPreservingTouch,
                isEditingTimelineSegment: isEditingTimelineSegment,
                hasPendingExplicitKeyboardHide: textInputNavigationController.isExplicitKeyboardHideSuppressionActive
            ) else {
                if isEditingTimelineSegment {
                    editorMode = .normal(selectedID: selectedSubtitleID)
                    textInputNavigationController.cancelPendingSubtitleEditorTransfer()
                    clearTimelineNavigationFocusForEditingExit(
                        reason: "same_segment_guard_failed",
                        source: "\(mode)"
                    )
                    logEditorInteractionTrace(
                        action: "text_focus",
                        phase: "blur_dropped_to_normal",
                        source: "\(mode)",
                        fields: [
                            "target_segment_id": .string(segmentID.uuidString),
                            "drop_reason": .string("same_segment_guard_failed"),
                            "selected_matches_blurred_segment": .bool(selectedSubtitleID == segmentID),
                            "keyboard_hide_began_with_active_text_input": .bool(
                                keyboardHideBeganWithActiveTextInput
                            ),
                            "had_recent_target_keyboard_preserving_touch": .bool(
                                hadRecentTargetKeyboardPreservingTouch
                            ),
                            "had_any_recent_keyboard_preserving_touch": .bool(
                                hadAnyRecentKeyboardPreservingTouch
                            ),
                            "is_editing_timeline_segment": .bool(isEditingTimelineSegment)
                        ],
                        flush: true
                    )
                }
                return
            }
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
            editorMode = textEditingMode(mode, segmentID: segmentID)
                .updatingSelectedSubtitleID(segmentID)
                .updatingFocusState(.pendingAcquisition)
                .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_preserved_same_segment_refocus",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "had_recent_target_keyboard_preserving_touch": .bool(
                        hadRecentTargetKeyboardPreservingTouch
                    ),
                    "had_any_recent_keyboard_preserving_touch": .bool(
                        hadAnyRecentKeyboardPreservingTouch
                    ),
                    "is_editing_timeline_segment": .bool(isEditingTimelineSegment)
                ],
                flush: true
            )
            return
        } else if isEditingTextInputMode(mode, segmentID: segmentID) {
            editorMode = .normal(selectedID: selectedSubtitleID)
            textInputNavigationController.cancelPendingSubtitleEditorTransfer()
            clearTimelineNavigationFocusForEditingExit(
                reason: "text_focus_blur_dropped_to_normal",
                source: "\(mode)"
            )
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "blur_dropped_to_normal",
                source: "\(mode)",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
        }
    }

    private func textEditingMode(_ mode: KeyboardNavigationOverlayMode, segmentID: UUID) -> EditorMode {
        switch mode {
        case .subtitleEditor:
            return .editingSubtitleEditor(segmentID: segmentID)
        case .timeline:
            return .editingTimeline(segmentID: segmentID)
        }
    }

    private func isEditingTextInputMode(_ mode: KeyboardNavigationOverlayMode, segmentID: UUID) -> Bool {
        switch mode {
        case .subtitleEditor:
            return editorMode.editingSubtitleEditorID == segmentID
        case .timeline:
            return editorMode.editingTimelineSubtitleID == segmentID
        }
    }

    var keepsKeyboardLockedDuringTextEditing: Bool {
        false
    }

    func recordHardwareKeyboardActivity(source: String) {
        let shouldLogTransition = !isHardwareKeyboardConnected || keyboardHeight > 0
        isHardwareKeyboardConnected = true
        keyboardHeight = 0
        guard shouldLogTransition else { return }
        logEditorInteractionTrace(
            action: "hardware_keyboard_activity",
            phase: "layout_normalized",
            source: source,
            fields: [
                "hardware_keyboard_present": .bool(true),
                "keyboard_height_after_activity": .double(0),
                "ui_layout_policy": .string("normal_mode_editing")
            ],
            flush: true
        )
    }

    func recordHardwareKeyboardDisconnect() {
        isHardwareKeyboardConnected = false
        keyboardHeight = 0
        logEditorInteractionTrace(
            action: "hardware_keyboard_activity",
            phase: "disconnected",
            source: "gc_keyboard_disconnected",
            fields: ["hardware_keyboard_present": .bool(false)],
            flush: true
        )
    }

    func handleKeyboardEscapePressed() {
        recordHardwareKeyboardActivity(source: "keyboard_escape")
        keyboardHideSuppressedByEscapeUntil = 0
        logEditorInteractionTrace(
            action: "keyboard_escape",
            phase: "pressed",
            source: "keyboard",
            flush: true
        )
        if pendingSubtitleSplitDraft != nil {
            cancelSubtitleSplitPopup()
            return
        }
        if pendingSubtitleMergeProposal != nil {
            cancelSubtitleMergeProposalPopup()
            return
        }
        if pendingNLEClipMergeProposal != nil {
            cancelNLEClipMergeProposalPopup()
            return
        }
        if selectedNLEClipID != nil {
            onClearNLEClipSelection()
            return
        }
        guard editorMode.isEditing
            || editingTimelineSubtitleID != nil
            || editingSubtitleEditorID != nil else {
            return
        }
        textInputNavigationController.beginExplicitKeyboardHideRequest(
            for: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID
        )
        cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        dismissActiveSubtitleEditor()
    }

    func suppressKeyboardHideForEscapeIfNeeded() -> Bool {
        guard ProcessInfo.processInfo.systemUptime <= keyboardHideSuppressedByEscapeUntil else {
            return false
        }
        keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
        keyboardHideBeganWithActiveTextInput = false
        textInputNavigationController.keepKeyboardRetentionActive()
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "suppressed_escape",
            source: "keyboard",
            flush: true
        )
        return true
    }

    @discardableResult
    func preserveKeyboardForLockedEditingIfNeeded() -> Bool {
        guard keepsKeyboardLockedDuringTextEditing else {
            return false
        }
        textInputNavigationController.keepKeyboardRetentionActive()
        logEditorInteractionTrace(
            action: "keyboard_retention",
            phase: "preserved_locked_editing",
            source: "keyboard",
            flush: true
        )
        return true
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

        logEditorInteractionTrace(
            action: "keyboard_retention_text_input",
            phase: "routed_to_gap",
            source: "keyboard",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "text_length": .int(seedText.count)
            ],
            flush: true
        )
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
