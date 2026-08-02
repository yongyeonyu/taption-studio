import CoreGraphics
import SwiftUI
import UIKit

extension EditorCanvasView {
    func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        let admission: SubtitleEditingAdmission = editorMode.isEditing
            ? .retarget(.sessionContinuation)
            : .entry(.textTap)
        beginSubtitleEditorTextEditing(
            segmentID,
            syncPlayback: false,
            recenterSelection: false,
            admission: admission
        )
    }

    func beginSubtitleEditorTextEditing(
        _ segmentID: UUID,
        syncPlayback: Bool,
        recenterSelection: Bool,
        immediateFocus: Bool = false,
        centersEditorRow: Bool = false,
        admission: SubtitleEditingAdmission = .retarget(.sessionContinuation)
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
            admission: admission,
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

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): the four input scenes,
    /// resolved from hardware-keyboard presence and the active editing
    /// session. Every keyboard-adjacent gate answers through this.
    var editorInputScene: EditorInputScene {
        let _ = logKeyboardLifecycleFunction()
        return EditorInputScene.resolve(
            hardwareKeyboardConnected: isHardwareKeyboardActiveForInputRouting,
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
        editorModeTransitionStore.updateEditingSession(
            editorMode
                .updatingFocusState(.keyboardRetained)
                .updatingKeyboardNavigation(
                    active: textInputNavigationController.isKeyboardNavigationInteractionActive
                )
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

    /// Commits the text model while preserving the logical edit session. This
    /// is the only behavior used by Return, outside touches and editor actions.
    /// Those interactions may move focus, but they are never edit-exit intent.
    func commitSubtitleEditingDraftPreservingSession(source: String) {
        let _ = logKeyboardLifecycleFunction()
        guard editorMode.activeEditingSession != nil else { return }
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "draft_committed_editing_preserved",
            source: source,
            fields: ["terminal_exit": .bool(false)],
            flush: true
        )
    }

    /// Single terminal owner. Callers cannot provide an arbitrary source-only
    /// exit: they must prove one of the two owner-approved user intents.
    func commitAndExitSubtitleEditing(
        trigger: SubtitleEditingTerminalExitTrigger,
        source: String
    ) {
        let _ = logKeyboardLifecycleFunction()
        guard editorMode.activeEditingSession != nil else {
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
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "commit_and_exit_requested",
            source: source,
            fields: [
                "input_scene": .string(editorInputScene.rawValue),
                "terminal_exit_trigger": .string(trigger.rawValue),
                "keeps_software_keyboard": .bool(false)
            ],
            flush: true
        )
        NotificationCenter.default.post(
            name: .taptionCommitPendingSubtitleTextEdits,
            object: nil
        )
        if !textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: editingTimelineSubtitleID
                    ?? editingSubtitleEditorID
                    ?? selectedSubtitleID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
        }
        transitionSubtitleEditingToNormal(trigger: trigger, source: source)
    }

    /// Single input path for pencil and F2. The trigger, rather than a caller-
    /// side guard, defines whether an existing session exits or is preserved.
    /// Entry pauses playback if needed and edits the playhead segment,
    /// converting a gap into a fresh subtitle first.
    func handlePencilEditModeButtonPressed(
        entrySurface: EditorEditingSurface
    ) {
        handleEditModeTogglePressed(
            trigger: .pencil,
            source: "transport_pencil",
            entrySurface: entrySurface
        )
    }

    func handleEditModeTogglePressed(
        trigger: SubtitleEditingEntryTrigger,
        source: String,
        entrySurface: EditorEditingSurface
    ) {
        let _ = logKeyboardLifecycleFunction()
        let correlationID = PencilEditEntryDiagnostics.consumeCorrelationID(source: source)
        // B-4: a deliberate pencil press or entry-only F2 press is upstream of
        // every gate this command can hit, so the notification-only hardware-
        // keyboard presumption is examined here rather than inside one branch.
        reconcileHardwareKeyboardPresumptionIfExpired(source: source)
        // The canonical editor session owns the pencil meaning. A detached or
        // stale text-input registration is responder cleanup state, not edit
        // mode; letting it override this scene consumes the first pencil tap as
        // an exit even though there is no session to exit.
        let resolvedInputScene = editorInputScene
        if trigger == .f2, resolvedInputScene.isEditing {
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "f2_ignored_editing_preserved",
                source: source,
                fields: ["terminal_exit": .bool(false)],
                flush: true
            )
            return
        }
        let pencilAction = resolvedInputScene.pencilAction
        let pencilActionName = pencilAction == .enterEditing ? "enter_editing" : "exit_editing"
        logPencilEditEntry(
            phase: "scene_resolved",
            source: source,
            correlationID: correlationID,
            fields: [
                "input_scene": .string(resolvedInputScene.rawValue),
                "pencil_action": .string(pencilActionName),
                "allows_editing_at_current_zoom": .bool(
                    allowsSubtitleTimelineEditingAtCurrentZoom
                )
            ]
        )
        switch pencilAction {
        case .exitEditing:
            guard trigger == .pencil else { return }
            PencilEditEntryDiagnostics.clearBoundEditingTarget()
            // Owner (07-18): pencil re-tap is a terminal editing exit, exactly
            // like the software keyboard hide button. It commits the draft,
            // latches refocus suppression, releases every responder, and
            // transitions the whole UI to normal mode in one operation.
            let targetID =
                editingTimelineSubtitleID
                ?? editingSubtitleEditorID
                ?? selectedSubtitleID
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "exit_requested_terminal_keyboard_hide",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "target_segment_id": .string(targetID?.uuidString ?? ""),
                    "exit_matches_keyboard_hide_button": .bool(true)
                ],
                flush: true
            )
            commitAndExitSubtitleEditing(
                trigger: .pencilToggle,
                source: source
            )
            logPencilEditEntry(
                phase: "entry_result",
                source: source,
                correlationID: correlationID,
                fields: [
                    "entry_result": .string(
                        editorMode.activeEditingSession == nil ? "exited" : "stale_scene"
                    ),
                    "logical_session_published": .bool(
                        editorMode.activeEditingSession != nil
                    )
                ]
            )
        case .enterEditing:
            // Resolve an immutable target before changing zoom, playback or
            // keyboard state. A failed pencil press is a strict no-op: it must
            // never remount 1,000+ rows and let stale local drafts reach the
            // model merely because no editable target was available.
            let subtitles = timelineSubtitles.isEmpty
                ? editorSubtitles
                : timelineSubtitles
            let fps = videoState.normalizedFPS
            let frame = videoState.currentFrame
            let playheadSegment = subtitles.first { segment in
                let range = FrameClockSync.segmentFrameRange(
                    for: segment,
                    fps: fps
                )
                return range.lowerBound <= frame && frame < range.upperBound
            }
            let selectedSegment = subtitles.first {
                $0.id == selectedSubtitleID && !$0.isGap
            }
            let entrySegment = playheadSegment ?? selectedSegment
            let createsEmptyProjectTarget = subtitles.allSatisfy(\.isGap)
                && timelineTotalFrames > 0
            let targetSource: String
            if let playheadSegment {
                targetSource = playheadSegment.isGap
                    ? "playhead_gap"
                    : "playhead_subtitle"
            } else if selectedSegment != nil {
                targetSource = "selected_subtitle_fallback"
            } else if createsEmptyProjectTarget {
                targetSource = "empty_project_playhead"
            } else {
                targetSource = "none"
            }
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "target_resolved",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "input_scene": .string(resolvedInputScene.rawValue),
                    "playhead_frame": .int(frame),
                    "target_is_gap": .bool(entrySegment?.isGap ?? false),
                    "target_segment_id": .string(entrySegment?.id.uuidString ?? ""),
                    "target_source": .string(targetSource),
                    "timeline_subtitle_count": .int(timelineSubtitles.count),
                    "editor_subtitle_count": .int(editorSubtitles.count)
                ],
                flush: true
            )
            guard entrySegment != nil || createsEmptyProjectTarget else {
                logPencilEditEntry(
                    phase: "entry_result",
                    source: source,
                    correlationID: correlationID,
                    fields: [
                        "entry_result": .string("no_target"),
                        "logical_session_published": .bool(false),
                        "playhead_frame": .int(frame),
                        "state_mutated": .bool(false)
                    ]
                )
                return
            }

            let zoomBeforeEntry = timelineZoomState
            let wasPlayingBeforeEntry = isPlaying
            // Owner input-callback visibility contract: the pencil and F2 enter
            // edit mode at every zoom level. Preparing the editable detail
            // window mutates TimelineZoomState synchronously, so this same input
            // continues into edit entry instead of scheduling a second toggle on
            // a later run-loop turn.
            if !allowsSubtitleTimelineEditingAtCurrentZoom {
                let scaleBeforePreparation = timelineZoomState.scale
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
                    fields: [
                        "edit_entry_correlation_id": .string(correlationID.uuidString),
                        "input_scene": .string(resolvedInputScene.rawValue),
                        "zoom_scale_before": .double(scaleBeforePreparation),
                        "zoom_scale_after": .double(timelineZoomState.scale),
                        "zoom_preparation_succeeded": .bool(
                            allowsSubtitleTimelineEditingAtCurrentZoom
                        )
                    ],
                    flush: true
                )
                guard allowsSubtitleTimelineEditingAtCurrentZoom else {
                    timelineZoomState = zoomBeforeEntry
                    logPencilEditEntry(
                        phase: "entry_result",
                        source: source,
                        correlationID: correlationID,
                        fields: [
                            "input_scene": .string(resolvedInputScene.rawValue),
                            "entry_result": .string("blocked_zoom"),
                            "logical_session_published": .bool(false),
                            "zoom_rolled_back": .bool(true),
                            "state_mutated": .bool(false)
                        ]
                    )
                    return
                }
            }
            // Only a fully preflighted request may release terminal keyboard
            // suppression. Stale representable callbacks remain blocked in
            // beginSubtitleTextEditingCommon.
            textInputNavigationController
                .resumeTextEditingAfterExplicitKeyboardHide()
            if isPlaying {
                // 재생 중 연필 = 일시정지 후 진입 (커서는 재생과 공존 금지).
                onTogglePlayback()
            }
            let recentersSynchronizedSurfaces =
                EditorEditingEntryPresentationPolicy.recentersSynchronizedSurfaces(
                    source: source
                )
            let restorePreparationIfEntryFailed: (Bool) -> Void = {
                entered in
                guard !entered else { return }
                let zoomChanged = timelineZoomState != zoomBeforeEntry
                if zoomChanged {
                    timelineZoomState = zoomBeforeEntry
                }
                let playbackChanged = wasPlayingBeforeEntry != isPlaying
                if playbackChanged {
                    onTogglePlayback()
                }
                logPencilEditEntry(
                    phase: "entry_rollback",
                    source: source,
                    correlationID: correlationID,
                    fields: [
                        "zoom_rolled_back": .bool(zoomChanged),
                        "playback_rolled_back": .bool(playbackChanged),
                        "logical_session_published": .bool(false)
                    ]
                )
            }
            if let entrySegment, entrySegment.isGap {
                // Gap conversion publishes the model row first. Logical edit
                // mode is then published in this same input callback; only the
                // new row's responder acquisition is allowed to wait for mount.
                guard let createdID = onAddSubtitleFromSilenceSegmentReturningID(entrySegment) else {
                    restorePreparationIfEntryFailed(false)
                    logPencilEditEntry(
                        phase: "entry_result",
                        source: source,
                        correlationID: correlationID,
                        fields: [
                            "entry_result": .string("target_creation_failed"),
                            "source_segment_id": .string(entrySegment.id.uuidString),
                            "logical_session_published": .bool(false)
                        ]
                    )
                    return
                }
                let entered = beginPencilEditingTarget(
                    createdID,
                    source: source,
                    entrySurface: entrySurface,
                    admission: .entry(trigger),
                    correlationID: correlationID,
                    recentersSynchronizedSurfaces: recentersSynchronizedSurfaces,
                    targetSource: "playhead_gap_created"
                )
                restorePreparationIfEntryFailed(entered)
            } else if let entrySegment {
                let entered = beginPencilEditingTarget(
                    entrySegment.id,
                    source: source,
                    entrySurface: entrySurface,
                    admission: .entry(trigger),
                    correlationID: correlationID,
                    recentersSynchronizedSurfaces: recentersSynchronizedSurfaces,
                    targetSource: targetSource
                )
                restorePreparationIfEntryFailed(entered)
            } else if createsEmptyProjectTarget {
                let startFrame = min(
                    max(0, frame),
                    max(0, timelineTotalFrames - 1)
                )
                let endFrame = min(
                    timelineTotalFrames,
                    startFrame + max(1, Int(videoState.normalizedFPS.rounded()))
                )
                let syntheticGap = SubtitleTimelineRows.silenceSegment(
                    startFrame: startFrame,
                    endFrame: max(startFrame + 1, endFrame),
                    fps: fps,
                    index: timelineSubtitles.first?.index ?? 0
                )
                guard let createdID = onAddSubtitleFromSilenceSegmentReturningID(
                    syntheticGap
                ) else {
                    restorePreparationIfEntryFailed(false)
                    logPencilEditEntry(
                        phase: "entry_result",
                        source: source,
                        correlationID: correlationID,
                        fields: [
                            "entry_result": .string("target_creation_failed"),
                            "target_source": .string("empty_project_playhead"),
                            "logical_session_published": .bool(false)
                        ]
                    )
                    return
                }
                let entered = beginPencilEditingTarget(
                    createdID,
                    source: source,
                    entrySurface: entrySurface,
                    admission: .entry(trigger),
                    correlationID: correlationID,
                    recentersSynchronizedSurfaces: recentersSynchronizedSurfaces,
                    targetSource: "empty_project_playhead"
                )
                restorePreparationIfEntryFailed(entered)
            }
        }
    }

    @discardableResult
    private func beginPencilEditingTarget(
        _ segmentID: UUID,
        source: String,
        entrySurface: EditorEditingSurface,
        admission: SubtitleEditingAdmission,
        correlationID: UUID,
        recentersSynchronizedSurfaces: Bool,
        targetSource: String
    ) -> Bool {
        let targetSurface = entrySurface == .timeline
            ? "timeline"
            : "subtitle_editor"
        PencilEditEntryDiagnostics.bindEditingTarget(
            correlationID: correlationID,
            segmentID: segmentID,
            surface: targetSurface
        )
        switch entrySurface {
        case .timeline:
            beginTimelineSubtitleTextEditing(
                segmentID,
                syncPlayback: false,
                recenterSelection: recentersSynchronizedSurfaces,
                immediateFocus: true,
                admission: admission
            )
        case .subtitleEditor:
            beginSubtitleEditorTextEditing(
                segmentID,
                syncPlayback: false,
                recenterSelection: recentersSynchronizedSurfaces,
                immediateFocus: true,
                centersEditorRow: true,
                admission: admission
            )
        }

        let publishedSession = editorMode.activeEditingSession
        let targetMatches = publishedSession?.targetSegmentID == segmentID
        let surfaceMatches = publishedSession?.surface == entrySurface
        let logicalSessionPublished = targetMatches && surfaceMatches
        let result: String
        if logicalSessionPublished {
            result = "entered_focus_pending"
        } else if publishedSession != nil {
            result = "stale_scene"
        } else {
            result = "focus_failed"
        }
        logPencilEditEntry(
            phase: "entry_result",
            source: source,
            correlationID: correlationID,
            fields: [
                "entry_result": .string(result),
                "target_segment_id": .string(segmentID.uuidString),
                "target_source": .string(targetSource),
                "target_surface": .string(targetSurface),
                "logical_session_published": .bool(logicalSessionPublished),
                "responder_focus_initial_delay_ms": .int(0),
                "responder_focus_deferred": .bool(true),
                "published_focus_state": .string(
                    publishedSession.map { "\($0.focusState)" } ?? ""
                )
            ]
        )
        if !logicalSessionPublished {
            PencilEditEntryDiagnostics.clearBoundEditingTarget(
                correlationID: correlationID
            )
        }
        return logicalSessionPublished
    }

    private func logPencilEditEntry(
        phase: String,
        source: String,
        correlationID: UUID,
        fields additionalFields: [String: AutomationLogValue] = [:]
    ) {
        var fields = additionalFields
        fields["edit_entry_correlation_id"] = .string(correlationID.uuidString)
        logEditorInteractionTrace(
            action: "edit_mode_toggle",
            phase: phase,
            source: source,
            fields: fields,
            flush: true
        )
    }

    private func transitionSubtitleEditingToNormal(
        trigger: SubtitleEditingTerminalExitTrigger,
        source: String
    ) {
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
            source: source,
            fields: [
                "ui_mode_transition": .string("editing -> normal"),
                "previous_editor_mode": .string(previousSession.map { "\($0.surface)" } ?? "normal"),
                "new_editor_mode": .string("normal"),
                "mode_transition_reason": .string(trigger.rawValue),
                "terminal_exit_trigger": .string(trigger.rawValue),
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
            reason: trigger.rawValue,
            source: source
        )
        textInputNavigationController.clear(
            preservingExplicitKeyboardHide: textInputNavigationController.isExplicitKeyboardHideSuppressionActive,
            preservingKeyboardRetentionHold: false
        )
        let exited = editorModeTransitionStore.exitEditing(
            reason: trigger,
            selectedID: selectedSubtitleID
        )
        guard exited else { return }
        // `exitEditing` publishes the logical normal state, but SwiftUI's
        // reconciliation of that state is asynchronous. Clear every retained
        // subtitle preview inline as the terminal callback commits so a
        // cancelled boundary/reorder chrome cannot survive one normal-mode
        // frame or wait for an unrelated timeline gesture to disappear.
        let normalPresentationRestore = committedSubtitlePresentationCoordinator
            .publishLive(
                phase: .cancelled,
                frameRanges: [:],
                selectedSegmentID: selectedSubtitleID
            )
        timelineNavigationFocusFrame = nil
        timelineSelectionFocusToken = nil
        logEditorInteractionTrace(
            action: "editor_mode_transition",
            phase: "dismiss_active_subtitle_editor_committed",
            source: source,
            fields: [
                "ui_mode_transition": .string("editing -> normal"),
                "previous_editor_mode": .string(previousSession.map { "\($0.surface)" } ?? "normal"),
                "new_editor_mode": .string("normal"),
                "mode_transition_reason": .string(trigger.rawValue),
                "terminal_exit_trigger": .string(trigger.rawValue),
                "previous_editing_target_id": .string(previousSession?.targetSegmentID.uuidString ?? ""),
                "selected_after_dismiss_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "dismiss_boundary_drag_active_after_clear": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "normal_restore_consumer_count": .int(
                    normalPresentationRestore.consumerCount
                ),
                "normal_restore_applied_consumer_count": .int(
                    normalPresentationRestore.appliedConsumerCount
                ),
                "normal_restore_elapsed_ms": .double(
                    normalPresentationRestore.elapsedMilliseconds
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
