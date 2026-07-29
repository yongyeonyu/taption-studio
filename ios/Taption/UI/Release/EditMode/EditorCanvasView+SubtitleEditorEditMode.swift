import CoreGraphics
import SwiftUI
import UIKit

extension EditorCanvasView {
    func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        beginSubtitleEditorTextEditing(
            segmentID,
            syncPlayback: false,
            recenterSelection: false
        )
    }

    func beginSubtitleEditorTextEditing(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool,
        immediateFocus: Bool = false,
        centersEditorRow: Bool = false
    ) {
        let _ = logKeyboardLifecycleFunction()
        if handlePlaybackSuspendedSubtitleRowTap(
            segmentID,
            preferredSurface: .subtitleEditor,
            source: "subtitle_editor_row"
        ) {
            return
        }
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        focusSubtitleSliceEditTarget(source: "subtitle_editor_text_edit")
        beginSubtitleTextEditingCommon(
            segmentID,
            syncPlayback: syncPlayback,
            recenterSelection: recenterSelection,
            immediateSubtitleEditorFocus: immediateFocus,
            centersSubtitleEditorRow: centersEditorRow,
            focusTokenPrefix: "subtitle-editor-edit",
            mode: .editingSubtitleEditor(segmentID: segmentID),
            onPrepare: {
                self.handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: false)
            }
        )
    }

    func handleSubtitleEditorTextFocusChanged(segmentID: UUID, focused: Bool) {
        let _ = logKeyboardLifecycleFunction()
        handleTextFocusChanged(segmentID: segmentID, focused: focused, mode: .subtitleEditor)
    }

    func endSubtitleEditorTextEditingForVideoWidgetTouch() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    var shouldCaptureVideoWidgetTouchForEditingDismiss: Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): the four input scenes,
    /// resolved from hardware-keyboard presence and the active editing
    /// session. Every keyboard-adjacent gate answers through this.
    var editorInputScene: EditorInputScene {
        let _ = logKeyboardLifecycleFunction()
        return EditorInputScene.resolve(
            hardwareKeyboardConnected: isHardwareKeyboardConnected,
            hasActiveEditingSession: editorMode.activeEditingSession != nil
        )
    }

    func togglePlaybackFromSubtitleEditingTimeline() {
        let _ = logKeyboardLifecycleFunction()
        let willStartPlayback = !isPlaying
        // Owner (07-18 final): play saves the current draft and removes only
        // the caret. The edit session and software keyboard stay alive; pause
        // restores the caret on the subtitle under the playhead.
        if willStartPlayback, editorMode.activeEditingSession != nil {
            // Owner (07-18, 355): fence the arm window so a re-entrant callback
            // triggered while suspending cannot consume the suspension via
            // `resumePlaybackSuspendedCaretIfPossible` before playback begins.
            isSuspendingCursorForPlaybackStart = true
            suspendSubtitleEditingCursorForPlayback(source: "play_button")
        }
        clearTimelineNavigationFocusForPlaybackIfNeeded(
            willStartPlayback: willStartPlayback,
            source: "timeline"
        )
        // v360 (device 20260718-163012, session F305DEC4): a live subtitleEditor
        // session reached this decision with every term below false — the
        // timeline-surface terms are nil/false for surface == .subtitleEditor and
        // the suspension above has already moved focusState to .keyboardRetained —
        // so play routed to normal_fallback, togglePlayback() cleared the
        // selection, the blur dropped editorMode to normal, and STOP had no live
        // session to restore (restore_cancelled_no_live_editing_session). Mirror
        // the suspension guard: ANY live editing session preserves the editing
        // route (surface-independent, focus-state-independent).
        let shouldPreserveEditingContext =
            editorMode.activeEditingSession != nil
            || editingTimelineSubtitleID != nil
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
            || textInputNavigationController.hasAnyActiveTextInputRegistration
        let shouldOpenKeyboardNavigationInteraction =
            shouldPreserveEditingContext
            && !textInputNavigationController.isKeyboardNavigationInteractionActive
        logEditorInteractionTrace(
            action: "timeline_playback_toggle",
            phase: shouldPreserveEditingContext ? "editing_route" : "normal_fallback",
            source: "timeline",
            fields: [
                "will_preserve_editing_context": .bool(shouldPreserveEditingContext),
                "will_open_keyboard_navigation_interaction": .bool(shouldOpenKeyboardNavigationInteraction),
                "will_start_playback": .bool(willStartPlayback),
                "interaction_mode": .string(TimelineInteractionMode.subtitleEditing.rawValue),
                "preserved_editing_session": .bool(shouldPreserveEditingContext),
                "active_subtitle_sync_source": .string("PlaybackSubtitleSync")
            ],
            flush: true
        )
        if shouldOpenKeyboardNavigationInteraction {
            beginKeyboardNavigationInteraction()
        }
        if shouldPreserveEditingContext {
            onTogglePlaybackPreservingEditing()
        } else {
            onTogglePlayback()
        }
        // Owner (07-18, 355): the caret restore is driven exclusively by
        // `EditorCanvasView.onChange(of: isPlaying)`, which observes the actual
        // committed stop state. The previous synchronous stop transition here
        // ran before the playhead committed, so it read a stale frame and
        // restored against the segment playback STARTED from (device evidence:
        // start 643 → cross into 804 → snap back to 643). Removing it lets the
        // single authoritative observer restore against the segment under the
        // real stop frame.
        if willStartPlayback {
            // The arm-for-start fence is released once playback has actually
            // been toggled on; any suspension consume from here on is a genuine
            // stop restore.
            isSuspendingCursorForPlaybackStart = false
        }
        if shouldOpenKeyboardNavigationInteraction {
            DispatchQueue.main.async {
                endKeyboardNavigationInteraction()
            }
        }
    }

    func suspendSubtitleEditingCursorForPlayback(source: String) {
        let _ = logKeyboardLifecycleFunction()
        guard let session = editorMode.activeEditingSession else { return }
        if playbackEditingSuspensionID != nil {
            logEditorInteractionTrace(
                action: "playback_text_focus",
                phase: "suspension_already_active",
                source: source,
                flush: true
            )
            return
        }
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        suppressTimelineInlineTextFocusDuringUserNavigation = true

        let suspensionID = UUID()
        playbackEditingSuspensionID = suspensionID
        playbackSuspendedEditingSurface = session.surface
        playbackCaretRestoreOverrideID = nil
        playbackCaretRestoreSurfaceOverride = nil
        playbackCaretRestoreExplicitlySuppressesCaret = false
        let claimedRetention =
            textInputNavigationController.beginEditExitKeyboardRetentionHold()
        editorMode = editorMode
            .updatingFocusState(.keyboardRetained)
            .updatingKeyboardNavigation(
                active: textInputNavigationController.isKeyboardNavigationInteractionActive
            )
        logEditorInteractionTrace(
            action: "playback_text_focus",
            phase: "cursor_suspended_for_playback",
            source: source,
            fields: [
                "playback_editing_suspension_id": .string(suspensionID.uuidString),
                "suspended_editing_surface": .string("\(session.surface)"),
                "suspended_target_segment_id": .string(session.targetSegmentID.uuidString),
                "software_keyboard_retention_claimed": .bool(claimedRetention),
                "editing_session_preserved": .bool(true),
                "cursor_visible_after_transition": .bool(false)
            ],
            flush: true
        )
    }

    @discardableResult
    func handlePlaybackSuspendedSubtitleRowTap(
        _ segmentID: UUID,
        preferredSurface: EditorEditingSurface,
        source: String
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard let suspensionID = playbackEditingSuspensionID else { return false }
        let targetID = editableTimelineTextTargetID(segmentID)
        playbackCaretRestoreOverrideID = targetID
        playbackCaretRestoreSurfaceOverride = preferredSurface
        playbackCaretRestoreExplicitlySuppressesCaret = targetID == nil
        logEditorInteractionTrace(
            action: "playback_text_focus",
            phase: targetID == nil
                ? "playback_row_gap_tapped_keyboard_retained"
                : "playback_row_tapped_stop_and_restore_requested",
            source: source,
            fields: [
                "playback_editing_suspension_id": .string(suspensionID.uuidString),
                "target_segment_id": .string(segmentID.uuidString),
                "target_is_editable": .bool(targetID != nil),
                "will_stop_playback": .bool(isPlaying),
                "caret_destination": .string(targetID == nil ? "none" : "document_end")
            ],
            flush: true
        )
        if isPlaying {
            onTogglePlaybackPreservingEditing()
        } else {
            resumePlaybackSuspendedCaretIfPossible(
                source: source,
                preferredTargetID: targetID,
                preferredSurface: preferredSurface
            )
        }
        return true
    }

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): commit the draft and end the
    /// editing session with the scene's exit style — internal editing keeps
    /// the soft keyboard up via the retention hold (only the system hide key
    /// dismisses it), external editing releases the whole responder chain so
    /// global shortcuts (Space) rearm immediately.
    func commitAndExitSubtitleEditing(source: String) {
        let _ = logKeyboardLifecycleFunction()
        commitAndExitSubtitleEditing(source: source, keepsSoftwareKeyboardOverride: nil)
    }

    func commitAndExitSubtitleEditing(
        source: String,
        keepsSoftwareKeyboardOverride: Bool?
    ) {
        let _ = logKeyboardLifecycleFunction()
        // A SwiftUI surface transfer can briefly clear the canonical session
        // while its text view, focused flag, or editing target is still live.
        // Treat that state as an editing exit too. Otherwise a pencil re-tap
        // latches the keyboard hide but returns here without resetting
        // `editorMode`, leaving editing chrome behind and allowing the stale
        // representable to reacquire first responder.
        let hasFallbackLiveEditingContext =
            editorMode.isEditing
            || editingTimelineSubtitleID != nil
            || editingSubtitleEditorID != nil
            || isTimelineSubtitleTextFocused
            || isSubtitleEditorTextFocused
            || textInputNavigationController.hasAnyActiveTextInputRegistration
            || textInputNavigationController.hasFocusedTextInputRegistration
        guard editorMode.activeEditingSession != nil || hasFallbackLiveEditingContext else {
            logEditorInteractionTrace(
                action: "editor_mode_transition",
                phase: "commit_and_exit_skipped_no_live_context",
                source: source,
                flush: true
            )
            return
        }
        playbackEditingSuspensionID = nil
        playbackSuspendedEditingSurface = nil
        playbackCaretRestoreOverrideID = nil
        playbackCaretRestoreSurfaceOverride = nil
        playbackCaretRestoreExplicitlySuppressesCaret = false
        programmaticCaretRestoreSelection = nil
        isSuspendingCursorForPlaybackStart = false
        let keepsKeyboard = keepsSoftwareKeyboardOverride
            ?? editorInputScene.exitKeepsSoftwareKeyboard
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "commit_and_exit_requested",
            source: source,
            fields: [
                "input_scene": .string(editorInputScene.rawValue),
                "keeps_software_keyboard": .bool(keepsKeyboard)
            ],
            flush: true
        )
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        if !keepsKeyboard,
           !textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: editingTimelineSubtitleID
                    ?? editingSubtitleEditorID
                    ?? selectedSubtitleID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        }
        if keepsKeyboard,
           textInputNavigationController.beginEditExitKeyboardRetentionHold() {
            // The hidden retention field now holds first responder — the
            // keyboard survives the session teardown.
            dismissActiveSubtitleEditor(keepsSoftwareKeyboard: true)
        } else {
            // Claim failed (or external scene): exit honestly with a full
            // release instead of a hold that dies on the next system hide.
            dismissActiveSubtitleEditor()
        }
    }

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): the pencil transport button
    /// and hardware F2 share this toggle. Outside a session it pauses
    /// playback if needed and begins editing the playhead segment,
    /// converting a gap into a fresh subtitle first; inside a session it
    /// commits and exits with the scene's exit style.
    func handleEditModeTogglePressed(source: String) {
        let _ = logKeyboardLifecycleFunction()
        // B-4: a deliberate pencil/F2 press is upstream of every gate this
        // toggle can hit, so the notification-only hardware-keyboard
        // presumption is examined here rather than inside one branch.
        reconcileHardwareKeyboardPresumptionIfExpired(source: source)
        // During row virtualization/focus transfer the canonical session can
        // be nil for one SwiftUI turn while a live text view or retention
        // route still renders the editing UI. Resolving from `editorMode`
        // alone then misclassified a second pencil tap as ENTER, producing the
        // owner's "keyboard hid but editing chrome remained" loop. Any live
        // text-input route is an exit context; residual post-exit retention is
        // explicitly excluded by this helper.
        let hasCanonicalEditingSession = editorMode.activeEditingSession != nil
        let hasLiveEditingContext =
            source == "keyboard_f2"
                ? hasCanonicalEditingSession
                : isEditingOrRetainingKeyboard(editorUIMode: nil)
                    || hasCanonicalEditingSession
        let pencilAction: EditorInputScene.PencilAction =
            hasLiveEditingContext ? .exitEditing : editorInputScene.pencilAction
        switch pencilAction {
        case .exitEditing:
            // Owner (07-18): pencil re-tap is a terminal editing exit, exactly
            // like the software keyboard hide button. It commits the draft,
            // latches refocus suppression, releases every responder, and
            // transitions the whole UI to normal mode in one operation.
            let targetID =
                editingTimelineSubtitleID
                ?? editingSubtitleEditorID
                ?? selectedSubtitleID
            textInputNavigationController.beginExplicitKeyboardHideRequest(for: targetID)
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "exit_requested_terminal_keyboard_hide",
                source: source,
                fields: [
                    "target_segment_id": .string(targetID?.uuidString ?? ""),
                    "exit_matches_keyboard_hide_button": .bool(true)
                ],
                flush: true
            )
            commitAndExitSubtitleEditing(
                source: source,
                keepsSoftwareKeyboardOverride: false
            )
        case .enterEditing:
            // A new, deliberate pencil/F2 entry is the only point allowed to
            // clear the terminal-hide latch. Stale representable callbacks are
            // blocked in beginSubtitleTextEditingCommon and cannot do this.
            //
            // B-4 (clock-less blocker): this clear used to sit BELOW the zoom
            // gate. A press taken at a zoom below the editable window returned
            // through `blocked_zoom_gate_after_preparation` with the latch still
            // armed, so the intent that was supposed to release the latch was
            // consumed by a gate instead. The user's press is the evidence, not
            // the zoom level — release first, then gate.
            textInputNavigationController.resumeTextEditingAfterExplicitKeyboardHide()
            // Owner 2026-07-25: the pencil and F2 enter edit mode at every
            // zoom level. A zoom below the editable window first zooms to the
            // editable detail window (the device-probe preparation) and then
            // re-runs this same toggle on the settled layout, so the entry
            // side effects (pause, gap subtitle) still only run once the gate
            // is open.
            guard allowsSubtitleTimelineEditingAtCurrentZoom else {
                let duration = videoState.duration > 0
                    ? videoState.duration
                    : Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
                timelineZoomState.setVisibleDuration(
                    seconds: editorInterfaceSettings.zoomWindowDurationSeconds,
                    totalDuration: duration,
                    probeSource: "edit_mode_toggle.\(source)"
                )
                logEditorInteractionTrace(
                    action: "edit_mode_toggle",
                    phase: "editable_zoom_prepared",
                    source: source,
                    fields: ["input_scene": .string(editorInputScene.rawValue)],
                    flush: true
                )
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                    // Owner contract: an explicit hide is terminal. The zoom
                    // preparation re-runs this toggle 300ms later, and that
                    // re-run enters `.enterEditing` — which clears the latch
                    // before any gate. A hide taken inside that window would be
                    // undone by a press the user already spent. The deferred
                    // retry is not a new press, so it yields to the hide.
                    guard !textInputNavigationController
                        .isExplicitKeyboardHideSuppressionActive else {
                        logEditorInteractionTrace(
                            action: "edit_mode_toggle",
                            phase: "zoom_retry_yielded_to_explicit_keyboard_hide",
                            source: source,
                            fields: ["input_scene": .string(editorInputScene.rawValue)],
                            flush: true
                        )
                        return
                    }
                    guard allowsSubtitleTimelineEditingAtCurrentZoom else {
                        logEditorInteractionTrace(
                            action: "edit_mode_toggle",
                            phase: "blocked_zoom_gate_after_preparation",
                            source: source,
                            fields: ["input_scene": .string(editorInputScene.rawValue)],
                            flush: true
                        )
                        return
                    }
                    handleEditModeTogglePressed(source: source)
                }
                return
            }
            if isPlaying {
                // 재생 중 연필 = 일시정지 후 진입 (커서는 재생과 공존 금지).
                onTogglePlayback()
            }
            let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
            let fps = videoState.normalizedFPS
            let frame = videoState.currentFrame
            let recentersSynchronizedSurfaces =
                EditorEditingEntryPresentationPolicy.recentersSynchronizedSurfaces(
                    source: source
                )
            let selectedSegmentForEntry = EditorEditingEntryPresentationPolicy
                .prefersSelectedSubtitle(source: source)
                ? subtitles.first {
                    $0.id == selectedSubtitleID && !$0.isGap
                }
                : nil
            let segmentAtPlayhead = selectedSegmentForEntry ?? subtitles.first { segment in
                let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                return range.lowerBound <= frame && frame < range.upperBound
            }
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "enter_requested",
                source: source,
                fields: [
                    "input_scene": .string(editorInputScene.rawValue),
                    "playhead_frame": .int(frame),
                    "target_is_gap": .bool(segmentAtPlayhead?.isGap ?? false),
                    "target_segment_id": .string(segmentAtPlayhead?.id.uuidString ?? ""),
                    "target_source": .string(
                        selectedSegmentForEntry == nil ? "playhead" : "selected_subtitle"
                    )
                ],
                flush: true
            )
            if let segmentAtPlayhead, segmentAtPlayhead.isGap {
                // 갭에서 연필 = 새 자막 생성 후 편집 (오너 확정). The model
                // returns the created ID; begin editing on the next runloop
                // turn so the new row exists in the published tree first.
                guard let createdID = onAddSubtitleFromSilenceSegmentReturningID(segmentAtPlayhead) else {
                    return
                }
                DispatchQueue.main.async {
                    if EditModeTextEditingSurfaceRoutePolicy.routesToTimelineSegment(source: source) {
                        beginTimelineSubtitleTextEditing(
                            createdID,
                            syncPlayback: false,
                            recenterSelection: recentersSynchronizedSurfaces
                        )
                    } else {
                        beginSubtitleEditorTextEditing(
                            createdID,
                            syncPlayback: false,
                            recenterSelection: recentersSynchronizedSurfaces,
                            immediateFocus: true,
                            centersEditorRow: true
                        )
                    }
                }
            } else if let segmentAtPlayhead {
                if EditModeTextEditingSurfaceRoutePolicy.routesToTimelineSegment(source: source) {
                    beginTimelineSubtitleTextEditing(
                        segmentAtPlayhead.id,
                        syncPlayback: false,
                        recenterSelection: recentersSynchronizedSurfaces
                    )
                } else {
                    beginSubtitleEditorTextEditing(
                        segmentAtPlayhead.id,
                        syncPlayback: false,
                        recenterSelection: recentersSynchronizedSurfaces,
                        immediateFocus: true,
                        centersEditorRow: true
                    )
                }
            } else if let selectedID = selectedSubtitleID {
                // Playhead outside the subtitle span — the auto-selected
                // first/last row is the target.
                if EditModeTextEditingSurfaceRoutePolicy.routesToTimelineSegment(source: source) {
                    beginTimelineSubtitleTextEditing(
                        selectedID,
                        syncPlayback: false,
                        recenterSelection: recentersSynchronizedSurfaces
                    )
                } else {
                    beginSubtitleEditorTextEditing(
                        selectedID,
                        syncPlayback: false,
                        recenterSelection: recentersSynchronizedSurfaces,
                        immediateFocus: true,
                        centersEditorRow: true
                    )
                }
            }
        }
    }

    func dismissActiveSubtitleEditor() {
        let _ = logKeyboardLifecycleFunction()
        dismissActiveSubtitleEditor(keepsSoftwareKeyboard: false)
    }

    func dismissActiveSubtitleEditor(keepsSoftwareKeyboard: Bool) {
        let _ = logKeyboardLifecycleFunction()
        let previousSession = editorMode.activeEditingSession
        playbackEditingSuspensionID = nil
        playbackSuspendedEditingSurface = nil
        playbackCaretRestoreOverrideID = nil
        playbackCaretRestoreSurfaceOverride = nil
        playbackCaretRestoreExplicitlySuppressesCaret = false
        programmaticCaretRestoreSelection = nil
        isSuspendingCursorForPlaybackStart = false
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "dismiss_active_subtitle_editor_requested",
            source: "subtitle_editor",
            fields: [
                "ui_mode_transition": .string("editing -> normal"),
                "previous_editor_mode": .string(previousSession.map { "\($0.surface)" } ?? "normal"),
                "new_editor_mode": .string("normal"),
                "mode_transition_reason": .string("dismiss_active_subtitle_editor"),
                "previous_editing_surface": .string(previousSession.map { "\($0.surface)" } ?? ""),
                "previous_editing_focus_state": .string(previousSession.map { "\($0.focusState)" } ?? ""),
                "previous_editing_target_id": .string(previousSession?.targetSegmentID.uuidString ?? ""),
                "dismiss_preserves_explicit_keyboard_hide": .bool(
                    textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                ),
                "dismiss_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                )
            ],
            flush: true
        )
        cancelDeferredSubtitleEditTextFocus()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        subtitleEditTextFocusTargetID = nil
        keyboardWasVisibleDuringTextEditingSession = false
        clearTimelineNavigationFocusForEditingExit(
            reason: "dismiss_active_subtitle_editor",
            source: "subtitle_editor"
        )
        textInputNavigationController.clear(
            preservingExplicitKeyboardHide: textInputNavigationController.isExplicitKeyboardHideSuppressionActive,
            preservingKeyboardRetentionHold: keepsSoftwareKeyboard
        )
        editorMode = .normal(selectedID: selectedSubtitleID)
        timelineNavigationFocusFrame = nil
        timelineSelectionFocusToken = nil
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "dismiss_active_subtitle_editor_committed",
            source: "subtitle_editor",
            fields: [
                "ui_mode_transition": .string("editing -> normal"),
                "previous_editor_mode": .string(previousSession.map { "\($0.surface)" } ?? "normal"),
                "new_editor_mode": .string("normal"),
                "mode_transition_reason": .string("dismiss_active_subtitle_editor"),
                "previous_editing_target_id": .string(previousSession?.targetSegmentID.uuidString ?? ""),
                "selected_after_dismiss_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "dismiss_boundary_drag_active_after_clear": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                )
            ],
            flush: true
        )
        // Terminal keyboard release is owned by
        // beginExplicitKeyboardHideRequest while the registered UITextView is
        // still available. Do not issue a second responder-chain-wide resign:
        // it can hit a newly mounted editor or another scene's text input.
    }

    func subtitleEditorWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        liftedSegmentsFrame: CGRect?
    ) -> CGRect? {
        guard var frame = widgetFrame(for: .subtitleEditor, from: specs, topReservedHeight: topReservedHeight) else {
            return nil
        }
        if keyboardHeight > 80 {
            if isSubtitleEditorTextFocused || editingSubtitleEditorID != nil {
                frame = subtitleEditorKeyboardClampedFrame(
                    frame,
                    topReservedHeight: topReservedHeight,
                    containerHeight: containerHeight
                )
            } else if editingTimelineSubtitleID != nil, let segmentsFrame = liftedSegmentsFrame {
                let maxAllowedHeight = segmentsFrame.origin.y - frame.origin.y - 8
                if maxAllowedHeight > 0 {
                    frame.size.height = min(frame.height, maxAllowedHeight)
                }
            }
        }
        return frame
    }

    func subtitleEditorKeyboardClampedFrame(
        _ frame: CGRect,
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> CGRect {
        KeyboardNavigationOverlayPolicy.subtitleEditorKeyboardClampedFrame(
            frame,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight,
            keyboardHeight: keyboardHeight
        )
    }
}
