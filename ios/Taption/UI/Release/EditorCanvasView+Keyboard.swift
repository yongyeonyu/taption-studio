import GameController
import SwiftUI

/// Who is responsible for placing the caret behind a playhead-driven highlight
/// change in edit mode.
///
/// 659 diagnosis: the live navigation sync moved the editing target to
/// `.keyboardRetained` and suppressed the text transfer for EVERY caller. That
/// suppression is only legitimate while a timeline gesture is in flight, because
/// the gesture's release commit places the caret exactly once. A highlight
/// change that never reaches that release callback moved the chrome with no
/// caret behind it — the owner-reported "edit-mode highlight, no caret".
enum PlayheadHighlightCaretOwnership: Equatable {
    /// A live timeline gesture drives the highlight. Its release commit
    /// (`…AfterPlayheadScrub`) owns the single caret acquisition, so this call
    /// must not arm a second one mid-gesture.
    case scrubGestureCommit
    /// No gesture is in flight, so this highlight change is the only event that
    /// will ever reach the caret. It must request the caret itself.
    case settledHighlightChange
}

/// Owner contract (편집모드 캐럿): stopping places the caret at the very END of
/// the subtitle under the playhead; a gap places none; playback hides it; a live
/// drag defers to its release commit.
enum PlayheadHighlightCaretRequestPolicy {
    enum Decision: Equatable {
        case requestDocumentEndCaret
        case suppressed(reason: String)

        nonisolated var requestsCaret: Bool { self == .requestDocumentEndCaret }

        nonisolated var suppressionReason: String {
            switch self {
            case .requestDocumentEndCaret:
                return ""
            case .suppressed(let reason):
                return reason
            }
        }
    }

    nonisolated static let playbackSuppressionReason = "playing"
    nonisolated static let liveDragSuppressionReason = "live_drag"
    nonisolated static let gapSuppressionReason = "gap"

    nonisolated static func decision(
        ownership: PlayheadHighlightCaretOwnership,
        isPlaying: Bool,
        hasEditableTarget: Bool
    ) -> Decision {
        // Owner contract ②: playback hides the cursor outright, whatever the
        // highlight does.
        guard !isPlaying else {
            return .suppressed(reason: playbackSuppressionReason)
        }
        switch ownership {
        case .scrubGestureCommit:
            // Owner contract ④: the drag release path is unchanged — it already
            // acquires the caret once, from the committed frame.
            return .suppressed(reason: liveDragSuppressionReason)
        case .settledHighlightChange:
            // Owner contract: a gap under the playhead places NO caret.
            guard hasEditableTarget else {
                return .suppressed(reason: gapSuppressionReason)
            }
            return .requestDocumentEndCaret
        }
    }
}

extension EditorCanvasView {
    /// Whether a live timeline gesture owns the caret for the highlight change
    /// being applied right now.
    ///
    /// Reuses the gesture flags that already exist instead of introducing new
    /// global state: every playhead scrub surface publishes
    /// `isPlayheadMovementVisualActive`, the slice drag publishes
    /// `isPlayheadSliceDragActive`, timeline navigation publishes
    /// `suppressTimelineInlineTextFocusDuringUserNavigation` for the duration of
    /// the gesture, and a boundary drag publishes its own preservation flag.
    var playheadHighlightCaretOwnership: PlayheadHighlightCaretOwnership {
        let hasLiveTimelineGesture =
            isPlayheadMovementVisualActive
            || isPlayheadSliceDragActive
            || suppressTimelineInlineTextFocusDuringUserNavigation
            || textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        return hasLiveTimelineGesture ? .scrubGestureCommit : .settledHighlightChange
    }

    var effectiveKeyboardNavigationMode: KeyboardNavigationOverlayMode? {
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

    func prepareTextEditingTransferIfNeeded(
        to segmentID: UUID,
        targetMode: KeyboardNavigationOverlayMode
    ) {
        let _ = logKeyboardLifecycleFunction()
        let currentEditingID = editingSubtitleEditorID ?? editingTimelineSubtitleID
        let hasActiveTargetRegistration =
            textInputNavigationController.hasActiveTextInputRegistration(
                mode: targetMode,
                segmentID: segmentID
            )
        guard textInputNavigationController.shouldPrepareSubtitleEditorFocusAcquisition(
            currentEditingSegmentID: currentEditingID,
            targetSegmentID: segmentID,
            hasActiveTargetRegistration: hasActiveTargetRegistration
        ) else {
            logEditorInteractionTrace(
                action: "text_focus_transfer",
                phase: "skipped_same_target",
                source: "text_editor",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "current_editing_id": .string(currentEditingID?.uuidString ?? ""),
                    "has_active_target_registration": .bool(hasActiveTargetRegistration)
                ]
            )
            return
        }
        // First double-tap entry needs the blur shield, but not the hidden
        // keyboard-retention responder. Retention is only for real transfers.
        let shouldPreserveKeyboard = KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
            hasCurrentEditingTarget: currentEditingID != nil,
            controllerRoutesSpecialNavigationToTextEditing: textInputNavigationController.shouldRouteSpecialNavigationToTextEditing,
            hasRetainedSoftwareKeyboardFromEditing:
                textInputNavigationController.isEditExitKeyboardRetentionHoldActive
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
        let _ = logKeyboardLifecycleFunction()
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
            if suppressTimelineInlineTextFocusDuringUserNavigation {
                editorMode = editorMode.updatingSelectedSubtitleID(id)
                logEditorInteractionTrace(
                    action: "selected_subtitle_change",
                    phase: "timeline_navigation_transfer_deferred_until_scrub_end",
                    source: "model",
                    fields: [
                        "new_selected_subtitle_id": .string(id.uuidString),
                        "suppressed_text_transfer": .bool(true),
                        "scrub_focus_suppression_active": .bool(true)
                    ],
                    flush: true
                )
                return
            }
            // 659: this observer is the ONLY sync caller that is not itself a
            // gesture callback, so it cannot know statically whether a finger is
            // down. Resolve it from the existing gesture flags.
            let caretOwnership = playheadHighlightCaretOwnership
            let syncedEditingTarget = synchronizeTimelineEditingTargetDuringPlayheadNavigation(
                to: id,
                source: "model",
                caretOwnership: caretOwnership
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
                    "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1),
                    "caret_ownership": .string("\(caretOwnership)")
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
            prepareTextEditingTransferIfNeeded(
                to: id,
                targetMode: activeKeyboardNavigationMode
                    ?? effectiveKeyboardNavigationMode
                    ?? .timeline
            )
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
        let _ = logKeyboardLifecycleFunction()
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
        source: String,
        caretOwnership: PlayheadHighlightCaretOwnership
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard editorMode.isEditing else { return false }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let targetSegment = subtitles.first(where: { $0.id == targetID })
        guard targetSegment != nil,
              targetSegment?.isGap == false else {
            let currentEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
            let gapDecision = PlayheadHighlightCaretRequestPolicy.decision(
                ownership: caretOwnership,
                isPlaying: isPlaying,
                hasEditableTarget: false
            )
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
                    "current_editing_id": .string(currentEditingID?.uuidString ?? ""),
                    "caret_ownership": .string("\(caretOwnership)"),
                    "caret_requested_on_highlight": .bool(false),
                    "caret_request_suppressed_reason": .string(gapDecision.suppressionReason)
                ],
                flush: true
            )
            return false
        }

        let previousEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        let synchronizedMode = editorMode
            .updatingSelectedSubtitleID(targetID)
            .updatingEditingTarget(targetID, focusState: .keyboardRetained)
            .updatingKeyboardNavigation(active: textInputNavigationController.isKeyboardNavigationInteractionActive)
        // IMPORTANT!! Keep the active editor synchronized on every input frame,
        // but do not publish the identical edit session again. The retained
        // timeline already presents the current project frame; an equal state
        // assignment only schedules unrelated SwiftUI work behind that frame.
        guard synchronizedMode != editorMode else {
            logEditorInteractionSample(
                action: "timeline_scrub_edit_cursor_sync",
                phase: "navigation_target_already_synced",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID.uuidString),
                    "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1),
                    "suppressed_text_transfer": .bool(true),
                    "state_publish_elided": .bool(true)
                ]
            )
            // 659: an elided state publish is exactly the case the owner sees —
            // the chrome is ALREADY on the right row and only the caret is
            // missing. The caret request must therefore survive this elision.
            requestDocumentEndCaretForSettledHighlightIfNeeded(
                targetID: targetID,
                source: source,
                caretOwnership: caretOwnership
            )
            return true
        }
        editorMode = synchronizedMode
        logEditorInteractionTrace(
            action: "timeline_scrub_edit_cursor_sync",
            phase: "navigation_target_synced_without_focus_transfer",
            source: source,
            fields: [
                "target_segment_id": .string(targetID.uuidString),
                "previous_editing_id": .string(previousEditingID?.uuidString ?? ""),
                "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1),
                "suppressed_text_transfer": .bool(true),
                "state_publish_elided": .bool(false),
                "caret_ownership": .string("\(caretOwnership)")
            ],
            flush: true
        )
        // The editing target is published first so the caret acquisition below
        // lands on the row this navigation just highlighted.
        requestDocumentEndCaretForSettledHighlightIfNeeded(
            targetID: targetID,
            source: source,
            caretOwnership: caretOwnership
        )
        return true
    }

    /// Places the caret at the END of the subtitle under the playhead for a
    /// highlight change that no scrub-release commit will ever reach.
    ///
    /// This is the settled-state twin of the scrub commit and deliberately
    /// mirrors its proven acquisition sequence (committed-frame carrier →
    /// document-end request → fast-navigation acquisition → surface re-entry).
    /// Every suppression is a named, logged reason so the next device log can be
    /// read per route.
    @discardableResult
    func requestDocumentEndCaretForSettledHighlightIfNeeded(
        targetID: UUID?,
        source: String,
        caretOwnership: PlayheadHighlightCaretOwnership
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard let editingSurface = editorMode.activeEditingSession?.surface else {
            return false
        }
        let editableTargetID = editableTimelineTextTargetID(targetID)
        let decision = PlayheadHighlightCaretRequestPolicy.decision(
            ownership: caretOwnership,
            isPlaying: isPlaying,
            hasEditableTarget: editableTargetID != nil
        )
        guard decision.requestsCaret, let editableTargetID else {
            logEditorInteractionTrace(
                action: "timeline_highlight_caret_sync",
                phase: "caret_request_suppressed",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID?.uuidString ?? ""),
                    "caret_ownership": .string("\(caretOwnership)"),
                    "caret_requested_on_highlight": .bool(false),
                    "caret_request_suppressed_reason": .string(decision.suppressionReason),
                    "editing_surface": .string("\(editingSurface)")
                ],
                flush: true
            )
            return false
        }
        // Same reacquisition guard as the scrub commit: a target that already
        // holds the focused registration already owns a live caret, so re-arming
        // would only churn first responder.
        let currentEditingID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        let registrationMode: KeyboardNavigationOverlayMode =
            editingSurface == .subtitleEditor ? .subtitleEditor : .timeline
        let targetHasFocusedRegistration =
            textInputNavigationController.hasActiveTextInputRegistration(
                mode: registrationMode,
                segmentID: editableTargetID
            )
            && textInputNavigationController.hasFocusedTextInputRegistration
        guard currentEditingID != editableTargetID || !targetHasFocusedRegistration else {
            logEditorInteractionTrace(
                action: "timeline_highlight_caret_sync",
                phase: "caret_already_focused_on_target",
                source: source,
                fields: [
                    "target_segment_id": .string(editableTargetID.uuidString),
                    "caret_ownership": .string("\(caretOwnership)"),
                    "caret_requested_on_highlight": .bool(false),
                    "caret_request_suppressed_reason": .string("already_focused"),
                    "editing_surface": .string("\(editingSurface)")
                ],
                flush: true
            )
            return false
        }
        // Carry the committed playhead frame through the focus callback so the
        // acquired caret cannot seek the playhead back to the segment start.
        programmaticCaretRestoreSelection = ProgrammaticCaretRestoreSelection(
            segmentID: editableTargetID,
            committedFrame: videoState.currentFrame
        )
        textInputNavigationController.requestDocumentEndCaretOnNextFocus(
            for: editableTargetID
        )
        textInputNavigationController.prepareFastNavigationFocusAcquisition(
            to: editableTargetID
        )
        switch editingSurface {
        case .subtitleEditor:
            beginSubtitleEditorTextEditing(
                editableTargetID,
                syncPlayback: false,
                recenterSelection: false
            )
        case .timeline:
            beginTimelineSubtitleTextEditing(
                editableTargetID,
                syncPlayback: false,
                recenterSelection: false
            )
        }
        logEditorInteractionTrace(
            action: "timeline_highlight_caret_sync",
            phase: "caret_requested_on_settled_highlight",
            source: source,
            fields: [
                "target_segment_id": .string(editableTargetID.uuidString),
                "previous_editing_id": .string(currentEditingID?.uuidString ?? ""),
                "committed_frame": .int(videoState.currentFrame),
                "editing_surface": .string("\(editingSurface)"),
                "caret_ownership": .string("\(caretOwnership)"),
                "caret_requested_on_highlight": .bool(true),
                "caret_request_suppressed_reason": .string(""),
                "caret_destination": .string("document_end")
            ],
            flush: true
        )
        return true
    }

    func synchronizeTimelineEditingTargetAfterPlayheadScrub(
        committedFrame: Int,
        source: String
    ) {
        let _ = logKeyboardLifecycleFunction()
        guard let editingSurface = editorMode.activeEditingSession?.surface else {
            return
        }
        if playbackEditingSuspensionID != nil {
            resumePlaybackSuspendedCaretIfPossible(
                source: "\(source)_finished",
                preferredTargetID: editableSubtitleID(at: committedFrame),
                preferredSurface: editingSurface,
                preservesCommittedFrame: true
            )
            return
        }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        // The selected/editing ids can still describe the row that owned the
        // caret before the drag. Resolve from the committed scrub frame instead
        // so acquiring the next text view cannot pull the playhead back to that
        // stale edit point.
        guard let targetID = editableSubtitleID(at: committedFrame) else {
            logEditorInteractionTrace(
                action: "timeline_scrub_edit_cursor_sync",
                phase: "skipped_no_editable_target",
                source: source,
                fields: [
                    "committed_frame": .int(committedFrame),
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
                    "committed_frame": .int(committedFrame),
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
        let registrationMode: KeyboardNavigationOverlayMode =
            editingSurface == .subtitleEditor ? .subtitleEditor : .timeline
        let targetHasFocusedRegistration =
            textInputNavigationController.hasActiveTextInputRegistration(
                mode: registrationMode,
                segmentID: targetID
            )
            && textInputNavigationController.hasFocusedTextInputRegistration
        guard currentEditingID != targetID || !targetHasFocusedRegistration else {
            editorMode = editorMode.updatingSelectedSubtitleID(targetID)
            logEditorInteractionTrace(
                action: "timeline_scrub_edit_cursor_sync",
                phase: "skipped_existing_focused_target",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID.uuidString),
                    "committed_frame": .int(committedFrame),
                    "current_editing_id": .string(currentEditingID?.uuidString ?? ""),
                    "target_has_focused_registration": .bool(targetHasFocusedRegistration),
                    "editing_surface": .string("\(editingSurface)")
                ],
                flush: true
            )
            return
        }

        // The focus callback routes through `selectSubtitleFromEditor`. Carry
        // the exact committed frame through that callback so the new caret
        // cannot seek the playhead to the segment start.
        programmaticCaretRestoreSelection = ProgrammaticCaretRestoreSelection(
            segmentID: targetID,
            committedFrame: committedFrame
        )
        textInputNavigationController.requestDocumentEndCaretOnNextFocus(for: targetID)
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
        switch editingSurface {
        case .subtitleEditor:
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: false
            )
        case .timeline:
            beginTimelineSubtitleTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: false
            )
        }
        logEditorInteractionTrace(
            action: "timeline_scrub_edit_cursor_sync",
            phase: currentEditingID == targetID
                ? "reacquired_existing_target"
                : "applied_text_transfer",
            source: source,
            fields: [
                "target_segment_id": .string(targetID.uuidString),
                "committed_frame": .int(committedFrame),
                "previous_editing_id": .string(currentEditingID?.uuidString ?? ""),
                "timeline_navigation_focus_frame": .int(timelineNavigationFocusFrame ?? -1),
                "editing_surface": .string("\(editingSurface)"),
                "preserved_committed_frame": .bool(true),
                "focus_acquisition_requested": .bool(true)
            ],
            flush: true
        )
    }

    func handlePlaybackStateChangedForTimelineTextFocus(
        wasPlaying: Bool,
        isPlaying playing: Bool
    ) {
        let _ = logKeyboardLifecycleFunction()
        guard wasPlaying != playing else { return }
        logEditorInteractionTrace(
            action: "playback_text_focus",
            phase: playing ? "playback_started_observed" : "playback_stopped_observed",
            source: "playback_state",
            fields: [
                "was_playing": .bool(wasPlaying),
                "is_playing_after_transition": .bool(playing),
                "has_playback_editing_suspension": .bool(playbackEditingSuspensionID != nil)
            ],
            flush: true
        )
        guard !playing else { return }
        guard playbackEditingSuspensionID != nil,
              playbackSuspendedEditingSurface != nil else {
            // 654 evidence: `caret_restore_requested_after_playback` never
            // appeared because the suspension is armed ONLY by the edit-mode
            // play button. A stop reached from any other route (space, normal
            // transport, end of media) therefore left a live editing session
            // with a moved highlight and no caret. Route it through the same
            // settled-highlight mechanism: document end, gap places none, and a
            // live gesture still defers to its own release commit.
            requestDocumentEndCaretForSettledHighlightIfNeeded(
                targetID: editableSubtitleID(at: videoState.currentFrame),
                source: "playback_stopped_without_suspension",
                caretOwnership: playheadHighlightCaretOwnership
            )
            return
        }
        let committedFrame = videoState.currentFrame
        let committedTargetID = editableSubtitleID(at: committedFrame)
        logEditorInteractionTrace(
            action: "playback_text_focus",
            phase: "playback_stop_committed_target_resolved",
            source: "playback_state",
            fields: [
                "committed_stop_frame": .int(committedFrame),
                "committed_target_segment_id": .string(
                    committedTargetID?.uuidString ?? ""
                ),
                "selected_subtitle_id": .string(
                    selectedSubtitleID?.uuidString ?? ""
                ),
                "suspended_editing_target_id": .string(
                    (editingTimelineSubtitleID ?? editingSubtitleEditorID)?
                        .uuidString ?? ""
                )
            ],
            flush: true
        )
        // Owner (07-18, 355): an automatic stop restore preserves the committed
        // stop frame — the caret is placed at document end on the segment under
        // that frame without seeking back to the segment start.
        resumePlaybackSuspendedCaretIfPossible(
            source: "playback_stopped",
            preferredTargetID: committedTargetID,
            preservesCommittedFrame: true
        )
    }

    func resumePlaybackSuspendedCaretIfPossible(
        source: String,
        preferredTargetID: UUID? = nil,
        preferredSurface: EditorEditingSurface? = nil,
        preservesCommittedFrame: Bool = false
    ) {
        let _ = logKeyboardLifecycleFunction()
        // Owner (07-18, 355): never consume the suspension while it is still
        // being armed for a playback START — the suspension id is set before the
        // retention claim, so a re-entrant callback in that window would restore
        // the caret immediately and defeat play-hides-caret.
        guard !isSuspendingCursorForPlaybackStart else {
            logEditorInteractionTrace(
                action: "playback_text_focus",
                phase: "resume_skipped_arming_for_playback_start",
                source: source,
                fields: [
                    "playback_editing_suspension_id": .string(
                        playbackEditingSuspensionID?.uuidString ?? ""
                    )
                ],
                flush: true
            )
            return
        }
        guard !isPlaying,
              let suspensionID = playbackEditingSuspensionID,
              let suspendedSurface = playbackSuspendedEditingSurface else {
            return
        }
        let previousSession = editorMode.activeEditingSession

        guard previousSession != nil,
              !textInputNavigationController.isExplicitKeyboardHideSuppressionActive else {
            playbackEditingSuspensionID = nil
            playbackSuspendedEditingSurface = nil
            playbackCaretRestoreOverrideID = nil
            playbackCaretRestoreSurfaceOverride = nil
            playbackCaretRestoreExplicitlySuppressesCaret = false
            programmaticCaretRestoreSelection = nil
            suppressTimelineInlineTextFocusDuringUserNavigation = false
            logEditorInteractionTrace(
                action: "playback_text_focus",
                phase: "restore_cancelled_no_live_editing_session",
                source: source,
                fields: [
                    "completed_playback_editing_suspension_id": .string(suspensionID.uuidString),
                    "had_live_editing_session": .bool(previousSession != nil),
                    "explicit_keyboard_hide_active": .bool(
                        textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                    )
                ],
                flush: true
            )
            return
        }

        let requestedTargetID = playbackCaretRestoreExplicitlySuppressesCaret
            ? nil
            : (
                preferredTargetID
                ?? playbackCaretRestoreOverrideID
                ?? editableSubtitleAtCurrentPlayheadID()
            )
        let targetID = editableTimelineTextTargetID(requestedTargetID)
        guard let targetID else {
            // A gap-row tap suppresses exactly this restore attempt. Owner
            // contract: stopping inside a gap places NO caret, and the keyboard
            // stays up (only an explicit hide takes it down).
            //
            // B-4 (clock-less blocker): this branch used to `return` with the
            // whole suspension still armed. A live `playbackEditingSuspensionID`
            // makes `shouldSuppressSubtitleEditorRowTextFocus` true, which turns
            // every editor row's `allowsFocusAcquisition` off — so the editing
            // chrome stayed lit while no row could ever become first responder
            // and the software keyboard could not appear. Nothing in the branch
            // held a clock, and the tap that would clear it is itself routed
            // through `handlePlaybackSuspendedSubtitleRowTap`, which re-arms the
            // caret-restore override instead. Retire the suspension here: the
            // editing session and the keyboard retention are untouched (contract
            // ① and the gap-keyboard hold both hold), only the row-focus
            // suppression is released.
            playbackCaretRestoreExplicitlySuppressesCaret = false
            let hadSuppressedInlineFocus = suppressTimelineInlineTextFocusDuringUserNavigation
            playbackEditingSuspensionID = nil
            playbackSuspendedEditingSurface = nil
            playbackCaretRestoreOverrideID = nil
            playbackCaretRestoreSurfaceOverride = nil
            programmaticCaretRestoreSelection = nil
            suppressTimelineInlineTextFocusDuringUserNavigation = false
            logEditorInteractionTrace(
                action: "playback_text_focus",
                phase: "caret_suspended_in_gap_keyboard_retained",
                source: source,
                fields: [
                    "playback_editing_suspension_id": .string(suspensionID.uuidString),
                    "playhead_frame": .int(videoState.currentFrame),
                    "requested_target_segment_id": .string(requestedTargetID?.uuidString ?? ""),
                    "editing_session_preserved": .bool(true),
                    "released_row_text_focus_suppression": .bool(true),
                    "cleared_suppressed_inline_focus": .bool(hadSuppressedInlineFocus),
                    "keyboard_retention_active": .bool(
                        textInputNavigationController.isKeyboardRetentionActive
                    )
                ],
                flush: true
            )
            return
        }

        let restoredSurface =
            preferredSurface
            ?? playbackCaretRestoreSurfaceOverride
            ?? suspendedSurface
        let hadSuppressedInlineFocus = suppressTimelineInlineTextFocusDuringUserNavigation
        playbackEditingSuspensionID = nil
        playbackSuspendedEditingSurface = nil
        playbackCaretRestoreOverrideID = nil
        playbackCaretRestoreSurfaceOverride = nil
        playbackCaretRestoreExplicitlySuppressesCaret = false
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        if preservesCommittedFrame {
            // The restored row's text-focus change re-enters selection through
            // `selectSubtitleFromEditor`. Hand it the committed stop frame so it
            // keeps the exact stop position (device evidence: no snap to start).
            programmaticCaretRestoreSelection = ProgrammaticCaretRestoreSelection(
                segmentID: targetID,
                committedFrame: videoState.currentFrame
            )
        }
        textInputNavigationController.requestDocumentEndCaretOnNextFocus(for: targetID)
        // Playback suspension uses the stable retention field as an edit-exit
        // hold. Re-arm it as a session-driven acquisition before rebuilding
        // the visible editor, so the caret's text view can reclaim responder.
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
        switch restoredSurface {
        case .subtitleEditor:
            beginSubtitleEditorTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: false
            )
        case .timeline:
            beginTimelineSubtitleTextEditing(
                targetID,
                syncPlayback: false,
                recenterSelection: false
            )
        }
        logEditorInteractionTrace(
            action: "playback_text_focus",
            phase: "caret_restore_requested_after_playback",
            source: source,
            fields: [
                "completed_playback_editing_suspension_id": .string(suspensionID.uuidString),
                "target_segment_id": .string(targetID.uuidString),
                "restored_editing_surface": .string("\(restoredSurface)"),
                "caret_destination": .string("document_end"),
                "had_suppressed_inline_focus": .bool(hadSuppressedInlineFocus),
                "keyboard_retention_active": .bool(
                    textInputNavigationController.isKeyboardRetentionActive
                )
            ],
            flush: true
        )
    }

    func editableSubtitleAtCurrentPlayheadID() -> UUID? {
        // Owner (07-18): resolve the restore target from the committed playhead
        // frame through the shared, unit-tested policy so a cross-segment stop
        // restores against the segment under the ACTUAL stop frame.
        editableSubtitleID(at: videoState.currentFrame)
    }

    func editableSubtitleID(at committedFrame: Int) -> UUID? {
        PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles,
            committedFrame: committedFrame,
            fps: videoState.normalizedFPS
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
        let _ = logKeyboardLifecycleFunction()
        if keepsKeyboardLockedDuringTextEditing, keyboardHeight > 80 {
            let _ = logKeyboardLifecycleFunction(
                "persistent_editing_keyboard_layout_update_ignored",
                fields: [
                    "notification_name": .string(notification.name.rawValue),
                    "keyboard_height": .double(Double(keyboardHeight))
                ],
                minimumInterval: 0.20
            )
            return
        }
        guard !isHardwareKeyboardConnected else {
            let staleHeight = keyboardHeight
            keyboardHeight = 0
            logEditorInteractionTrace(
                action: "keyboard_frame",
                phase: "hardware_keyboard_ignored_software_frame",
                source: "keyboard_notification",
                fields: [
                    "stale_keyboard_height": .double(Double(staleHeight)),
                    "hardware_keyboard_present": .bool(true)
                ],
                flush: staleHeight > 0
            )
            return
        }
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
            if dismissGapEditingOnKeyboardHideIfNeeded(
                source: "keyboard_frame_missing",
                notificationHeight: nil
            ) {
                return
            }
            if !textInputNavigationController.isExplicitKeyboardHideSuppressionActive, preserveKeyboardForLockedEditingIfNeeded() {
                keyboardHeight = KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: keyboardHeight,
                isHardwareKeyboardActive: isHardwareKeyboardConnected
            )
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
           dismissGapEditingOnKeyboardHideIfNeeded(
            source: "keyboard_frame",
            notificationHeight: height
           ) {
            return
        }
        if height <= 80, !textInputNavigationController.isExplicitKeyboardHideSuppressionActive, preserveKeyboardForLockedEditingIfNeeded() {
            keyboardHeight = KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: keyboardHeight,
                isHardwareKeyboardActive: isHardwareKeyboardConnected
            )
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
        let _ = logKeyboardLifecycleFunction()
        // Owner ABSOLUTE RULE (frame-notification twin of handleKeyboardWillHide):
        // a genuine user-initiated soft-keyboard hide ALWAYS dismisses editing
        // and drops the keyboard, before any preservation branch can defer it or
        // re-inflate the height. Real navigation sets a shield flag so this is
        // false and the existing ladder below runs unchanged.
        let hasEditingSessionAtHide = editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil
        let recentBoundaryJumpForUserHide = hasEditingSessionAtHide
            && textInputNavigationController.hasRecentBoundaryJumpKeyboardPreservation(maximumAge: EditorTextInputNavigationController.boundaryJumpUserHideShieldMaximumAge)
        if KeyboardNavigationOverlayPolicy.isUserInitiatedKeyboardHide(
            hasEditingSession: hasEditingSessionAtHide,
            keyboardWasVisibleDuringTextEditingSession: keyboardWasVisibleDuringTextEditingSession,
            activeTextViewIsFirstResponder:
                textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics,
            keyboardRetentionTextFieldIsFirstResponder:
                textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics,
            isHardwareKeyboardActive: GCKeyboard.coalesced != nil,
            isFloatingNavigationInteractionActive: textInputNavigationController.isKeyboardNavigationInteractionActive,
            hasPendingSubtitleEditorTransfer: textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
            isBlockingFocusAcquisitionForKeyboardHide: textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide,
            isBoundaryDragKeyboardPreservationActive: textInputNavigationController.isBoundaryDragKeyboardPreservationActive,
            hasRecentBoundaryJumpPreservation: recentBoundaryJumpForUserHide,
            hasRecentKeyboardPreservingTouch: textInputNavigationController.hasRecentKeyboardPreservingTouch(
                maximumAge: EditorTextInputNavigationController.preservingTouchUserHideShieldMaximumAge
            ),
            hasPendingKeyboardRetentionInput: textInputNavigationController.keyboardRetentionInputSegmentID != nil,
            hasRecentSubtitleListScrollRetention: textInputNavigationController.hasRecentSubtitleListScroll()
        ) {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            keyboardWasVisibleDuringTextEditingSession = false
            keyboardHeight = 0
            commitAndExitSubtitleEditing(
                source: "software_keyboard_frame_hide",
                keepsSoftwareKeyboardOverride: false
            )
            return
        }
        if dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
            source: "keyboard_frame_hide_dismiss_check",
            notificationHeight: keyboardHeight
        ) {
            return
        }
        if dismissGapEditingOnKeyboardHideIfNeeded(
            source: "keyboard_frame_hide_dismiss_check",
            notificationHeight: keyboardHeight
        ) {
            return
        }
        let hasFocusedTextInput =
            isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasFocusedTextInputRegistration
        if hasFocusedTextInput,
           !textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
            keyboardHeight = KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: keyboardHeight,
                isHardwareKeyboardActive: isHardwareKeyboardConnected
            )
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
        commitAndExitSubtitleEditing(
            source: "software_keyboard_frame_hide",
            keepsSoftwareKeyboardOverride: false
        )
    }

    @discardableResult
    func dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
        source: String,
        notificationHeight: CGFloat?
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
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
        commitAndExitSubtitleEditing(
            source: source,
            keepsSoftwareKeyboardOverride: false
        )
        return true
    }

    /// Sibling of `dismissEmptyTimelineEditingOnKeyboardHideIfNeeded` for a gap
    /// row in a POPULATED timeline, whose armed retention input otherwise refuses
    /// every user hide with nothing on the hide path able to clear it.
    /// `beginExplicitKeyboardHideRequest` is what finally releases that retention
    /// — and only on a hide, so typing into a gap is unaffected.
    @discardableResult
    func dismissGapEditingOnKeyboardHideIfNeeded(
        source: String,
        notificationHeight: CGFloat?
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let editingSegmentID = editingTimelineSubtitleID ?? editingSubtitleEditorID
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let isEditingGapSegment = editingSegmentID
            .flatMap { id in subtitles.first(where: { $0.id == id }) }?.isGap == true
        guard KeyboardNavigationOverlayPolicy.shouldDismissGapEditingOnKeyboardHide(
            isEditingGapSegment: isEditingGapSegment,
            keyboardRetentionInputSegmentID: textInputNavigationController.keyboardRetentionInputSegmentID,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID,
            focusAcquisitionShieldSegmentID:
                textInputNavigationController.focusAcquisitionShieldSegmentID,
            hasPendingSubtitleEditorTransfer:
                textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
            isFloatingNavigationInteractionActive:
                textInputNavigationController.isKeyboardNavigationInteractionActive,
            isBoundaryDragKeyboardPreservationActive:
                textInputNavigationController.isBoundaryDragKeyboardPreservationActive,
            isKeyboardPersistenceLocked: keepsKeyboardLockedDuringTextEditing
        ) else {
            return false
        }
        keyboardHeight = 0
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false
        textInputNavigationController.beginExplicitKeyboardHideRequest(for: editingSegmentID)
        cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "gap_editing_dismissed",
            source: source,
            fields: [
                "target_segment_id": .string(editingSegmentID?.uuidString ?? ""),
                "notification_keyboard_height": .double(Double(notificationHeight ?? -1)),
                "timeline_subtitle_count": .int(timelineSubtitles.count),
                "keyboard_hide_prevented": .bool(false),
                "keyboard_hide_decision_reason": .string("gap_editing_user_hide")
            ],
            flush: true
        )
        commitAndExitSubtitleEditing(
            source: source,
            keepsSoftwareKeyboardOverride: false
        )
        return true
    }

    func handleTextFocusChanged(
        segmentID: UUID,
        focused: Bool,
        mode: KeyboardNavigationOverlayMode
    ) {
        let _ = logKeyboardLifecycleFunction()
        let eventSurface: EditorEditingSurface =
            mode == .timeline ? .timeline : .subtitleEditor
        let activeSession = editorMode.activeEditingSession
        let matchesActiveSession =
            activeSession?.surface == eventSurface
            && activeSession?.targetSegmentID == segmentID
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
                ),
                "text_focus_matches_active_session": .bool(matchesActiveSession),
                "active_session_surface": .string(
                    activeSession.map { "\($0.surface)" } ?? "normal"
                ),
                "active_session_target_id": .string(
                    activeSession?.targetSegmentID.uuidString ?? ""
                )
            ],
            flush: true
        )
        guard matchesActiveSession else {
            logEditorInteractionTrace(
                action: "text_focus",
                phase: focused
                    ? "focused_rejected_stale_or_wrong_surface"
                    : "blurred_rejected_stale_or_wrong_surface",
                source: "\(mode)",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "event_surface": .string("\(eventSurface)"),
                    "active_session_surface": .string(
                        activeSession.map { "\($0.surface)" } ?? "normal"
                    ),
                    "active_session_target_id": .string(
                        activeSession?.targetSegmentID.uuidString ?? ""
                    )
                ],
                flush: true
            )
            return
        }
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
            // Review B2: a shield armed during the residual keyboard hold has
            // no session to preserve — rebuilding `.editing` here resurrected
            // dismissed sessions (same family as the 339 retention guard).
            guard editorMode.activeEditingSession != nil else {
                logEditorInteractionTrace(
                    action: "text_focus",
                    phase: "blur_ignored_acquisition_shield_no_session",
                    source: "\(mode)",
                    fields: ["target_segment_id": .string(segmentID.uuidString)],
                    flush: true
                )
                return
            }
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
            // Owner (07-18): after a deliberate exit (pencil re-tap, soft
            // return, drag) the edit-exit hold keeps retention active with NO
            // session — the deferred blur from the torn-down text view must
            // not resurrect `.editing` here (it re-latched the pencil, killed
            // play, and revived the drag flicker).
            guard editorMode.activeEditingSession != nil else {
                logEditorInteractionTrace(
                    action: "text_focus",
                    phase: "blur_ignored_edit_exit_hold",
                    source: "\(mode)",
                    fields: ["target_segment_id": .string(segmentID.uuidString)],
                    flush: true
                )
                return
            }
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
        let hasPersistentSubtitleEditingSession =
            editorMode.isEditing
            || editingTimelineSubtitleID != nil
            || editingSubtitleEditorID != nil
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || (
                textInputNavigationController.isKeyboardRetentionActive
                && !textInputNavigationController.isEditExitKeyboardRetentionHoldActive
            )
        let sessionMode = EditorSoftwareKeyboardSessionMode.resolve(
            hardwareKeyboardConnected: isHardwareKeyboardConnected,
            hasPersistentSubtitleEditingSession: hasPersistentSubtitleEditingSession
        )
        // Owner 668: `hasPersistentSubtitleEditingSession` stays true for the
        // whole session, so the ONLY thing that stops this lock re-inflating
        // the keyboard is the hide suppression — which used to expire after 5s
        // while the session did not. The clock-less session withhold closes
        // that window; nothing else here changes.
        return sessionMode.locksVisibilityUntilExplicitDismissal
            && !textInputNavigationController.suppressesUnsolicitedSoftwareKeyboardRaise
    }

    func recordHardwareKeyboardActivity(source: String) {
        let _ = logKeyboardLifecycleFunction()
        // ui358 XCUI fixture (test-only): when the software-keyboard connection
        // contract is forced, GCKeyboard connect + physical UIPress fallbacks
        // must not promote the editor to hardware-keyboard mode, so the on-screen
        // keyboard the two edit-mode contracts drive stays present. Production
        // default leaves the flag unset and behavior unchanged.
        guard !EditorCanvasDebugOverrides.current.forceSoftwareKeyboardConnectionContract else {
            return
        }
        let wasHardwareKeyboardConnected = isHardwareKeyboardConnected
        let shouldLogTransition = !wasHardwareKeyboardConnected || keyboardHeight > 0
        // B-4 (clock-less blocker): record HOW we came to believe a hardware
        // keyboard is attached. Return/Escape/undo/redo publish this
        // notification from the software keyboard's own key commands too, so a
        // bare notification is a presumption with a clock, not a fact. Only
        // `GCKeyboard.coalesced` is hard evidence, and only that class of
        // evidence is allowed to latch indefinitely.
        let coalescedHardwareKeyboardPresent = GCKeyboard.coalesced != nil
        hardwareKeyboardPresumptionSource =
            HardwareKeyboardPresumptionPolicy.presumptionSource(
                coalescedHardwareKeyboardPresent: coalescedHardwareKeyboardPresent
            )
        hardwareKeyboardPresumptionUptime = ProcessInfo.processInfo.systemUptime
        isHardwareKeyboardConnected = true
        keyboardHeight = 0
        if !wasHardwareKeyboardConnected {
            // A disconnect deliberately latches explicit-hide while the old
            // text responder is torn down. Reconnection starts a new hardware
            // input lifetime, so that old latch must not suppress the next F2
            // focus request.
            textInputNavigationController.recoverFromHardwareKeyboardReconnect()
        }
        // Owner (07-18): a hardware keyboard makes the soft-keyboard hold
        // meaningless, and the hidden field would starve the shortcut
        // responder (Space/F2 dead) — end the hold, keep session retention.
        textInputNavigationController.endEditExitKeyboardRetentionHoldForHardwareKeyboard()
        guard shouldLogTransition else { return }
        logEditorInteractionTrace(
            action: "hardware_keyboard_activity",
            phase: "layout_normalized",
            source: source,
            fields: [
                "hardware_keyboard_present": .bool(true),
                "hardware_keyboard_presumption_source": .string(
                    hardwareKeyboardPresumptionSource.rawValue
                ),
                "keyboard_height_after_activity": .double(0),
                "ui_layout_policy": .string("normal_mode_editing")
            ],
            flush: true
        )
    }

    /// Unconditional upstream release for the hardware-keyboard presumption.
    ///
    /// B-4 invariant: a suppression state may not depend on a clearer that sits
    /// downstream of the gate it closes. `recordHardwareKeyboardDisconnect` is
    /// driven by `GCKeyboardDidDisconnect`, which never arrives when no hardware
    /// keyboard was ever connected — so a notification-only latch had no
    /// clearer at all. This runs before every text-editing entry and before the
    /// edit-mode toggle, ahead of every gate either path can hit.
    func reconcileHardwareKeyboardPresumptionIfExpired(source: String) {
        let _ = logKeyboardLifecycleFunction()
        let coalescedHardwareKeyboardPresent = GCKeyboard.coalesced != nil
        let age = hardwareKeyboardPresumptionAge
        guard HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: isHardwareKeyboardConnected,
            presumptionSource: hardwareKeyboardPresumptionSource,
            presumptionAge: age,
            coalescedHardwareKeyboardPresent: coalescedHardwareKeyboardPresent
        ) else {
            return
        }
        isHardwareKeyboardConnected = false
        hardwareKeyboardPresumptionSource = .none
        hardwareKeyboardPresumptionUptime = 0
        logEditorInteractionTrace(
            action: "hardware_keyboard_activity",
            phase: "notification_presumption_expired",
            source: source,
            fields: [
                "hardware_keyboard_present": .bool(false),
                "hardware_keyboard_presumption_age_ms": .int(Int((age * 1000).rounded())),
                "coalesced_hardware_keyboard_present": .bool(coalescedHardwareKeyboardPresent)
            ],
            flush: true
        )
    }

    func recordHardwareKeyboardDisconnect() {
        let _ = logKeyboardLifecycleFunction()
        guard GCKeyboard.coalesced == nil else {
            logEditorInteractionTrace(
                action: "hardware_keyboard_activity",
                phase: "stale_disconnect_ignored",
                source: "gc_keyboard_disconnected",
                fields: ["hardware_keyboard_present": .bool(true)],
                flush: true
            )
            return
        }
        let wasEditing = editorMode.isEditing
            || editingTimelineSubtitleID != nil
            || editingSubtitleEditorID != nil
        let hadKeyboardRetention = textInputNavigationController.isKeyboardRetentionActive
        let hadPendingTransfer = textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil

        // Tear down every text-input owner while the hardware-keyboard
        // suppression view is still active. Flipping the connection flag first
        // exposes the hidden retention field's normal inputView and raises the
        // software keyboard without a visible editor.
        if wasEditing || hadKeyboardRetention || hadPendingTransfer {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            if wasEditing {
                dismissActiveSubtitleEditor()
            } else {
                textInputNavigationController.cancelPendingSubtitleEditorTransfer()
            }
            editorMode = .normal(selectedID: selectedSubtitleID)
        }
        isHardwareKeyboardConnected = false
        hardwareKeyboardPresumptionSource = .none
        hardwareKeyboardPresumptionUptime = 0
        keyboardHeight = 0
        logEditorInteractionTrace(
            action: "hardware_keyboard_activity",
            phase: "disconnected",
            source: "gc_keyboard_disconnected",
            fields: [
                "hardware_keyboard_present": .bool(false),
                "returned_to_normal_mode": .bool(wasEditing || hadKeyboardRetention || hadPendingTransfer),
                "had_editing_session": .bool(wasEditing),
                "had_keyboard_retention": .bool(hadKeyboardRetention),
                "had_pending_transfer": .bool(hadPendingTransfer)
            ],
            flush: true
        )
    }

    func handleSoftwareKeyboardDismissRequestedFromResponder(source: String) {
        let _ = logKeyboardLifecycleFunction()
        // B-6: keeps the earliest stamp of this press, so
        // `explicit_hide_request_to_resign_ms` still measures press → resign
        // when the request arrives through a path that skipped the responder
        // stamp.
        textInputNavigationController.markExplicitKeyboardHideRequestOrigin(source: source)
        guard editorMode.isEditing
                || editingTimelineSubtitleID != nil
                || editingSubtitleEditorID != nil else {
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "responder_request_ignored_without_editing_session",
                source: source,
                flush: true
            )
            return
        }
        let targetID =
            editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? selectedSubtitleID
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "responder_requested_terminal_editing_exit",
            source: source,
            fields: [
                "target_segment_id": .string(targetID?.uuidString ?? "")
            ],
            flush: true
        )
        textInputNavigationController.beginExplicitKeyboardHideRequest(for: targetID)
        cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false
        keyboardHeight = 0
        commitAndExitSubtitleEditing(
            source: source,
            keepsSoftwareKeyboardOverride: false
        )
    }

    func handleKeyboardEscapePressed() {
        let _ = logKeyboardLifecycleFunction()
        recordHardwareKeyboardActivity(source: "keyboard_escape")
        // B-6: escape is the hardware twin of the hide key and reaches
        // `beginExplicitKeyboardHideRequest` without a responder stamp.
        textInputNavigationController.markExplicitKeyboardHideRequestOrigin(
            source: "keyboard_escape"
        )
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
        let _ = logKeyboardLifecycleFunction()
        guard ProcessInfo.processInfo.systemUptime <= keyboardHideSuppressedByEscapeUntil else {
            return false
        }
        keyboardHeight = KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: keyboardHeight,
                isHardwareKeyboardActive: isHardwareKeyboardConnected
            )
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
        let _ = logKeyboardLifecycleFunction()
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

        if text.unicodeScalars.contains(where: {
            CharacterSet.newlines.contains($0)
        }) {
            _ = createSubtitleFromSelectedSilenceForKeyboardEnter(
                source: "keyboard_retention_return"
            )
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

    @discardableResult
    func createSubtitleFromSelectedSilenceForKeyboardEnter(
        source: String
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let subtitles = timelineSubtitles.isEmpty
            ? editorSubtitles
            : timelineSubtitles
        let candidateIDs = [
            selectedSubtitleID,
            textInputNavigationController.keyboardRetentionInputSegmentID,
            editingTimelineSubtitleID,
            editingSubtitleEditorID,
            activeSubtitleID
        ].compactMap { $0 }
        guard let silence = candidateIDs
            .compactMap({ candidateID in
                subtitles.first(where: { $0.id == candidateID })
            })
            .first(where: { $0.isGap })
        else {
            return false
        }

        let navigationModeBeforeCreation = effectiveKeyboardNavigationMode
        let usesTimelineEditing =
            navigationModeBeforeCreation == .timeline
            || (
                navigationModeBeforeCreation == nil
                && isHardwareKeyboardConnected
            )
        guard let createdID =
            onAddSubtitleFromSilenceSegmentReturningID(silence)
        else {
            return false
        }

        textInputNavigationController.prepareSubtitleEditorTransfer(
            to: createdID,
            preserveKeyboard: true
        )
        logEditorInteractionTrace(
            action: "silence_subtitle_creation",
            phase: "return_created",
            source: source,
            fields: [
                "source_segment_id": .string(silence.id.uuidString),
                "created_segment_id": .string(createdID.uuidString),
                "target_surface": .string(
                    usesTimelineEditing ? "timeline" : "subtitle_editor"
                ),
                "hardware_keyboard_present": .bool(
                    isHardwareKeyboardConnected
                )
            ],
            flush: true
        )

        DispatchQueue.main.async {
            if usesTimelineEditing {
                beginTimelineSubtitleTextEditing(
                    createdID,
                    syncPlayback: false,
                    recenterSelection: true
                )
            } else {
                beginSubtitleEditorTextEditing(
                    createdID,
                    syncPlayback: false,
                    recenterSelection: true,
                    immediateFocus: true,
                    centersEditorRow: true
                )
            }
        }
        return true
    }

    private func sanitizedGapKeyboardSeed(from rawText: String) -> String {
        let filteredScalars = rawText.unicodeScalars.filter { scalar in
            !CharacterSet.newlines.contains(scalar) &&
            !CharacterSet.controlCharacters.contains(scalar)
        }
        return String(String.UnicodeScalarView(filteredScalars))
    }

}
