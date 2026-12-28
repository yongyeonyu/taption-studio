import CoreGraphics
import SwiftUI
import UIKit

extension EditorCanvasView {
    func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        guard !isDocumentEditingBlocked else { return }
        guard editorMode.isEditing else {
            logEditorInteractionTrace(
                action: "text_editing",
                phase: "retarget_rejected_without_active_session",
                source: "subtitle-editor-edit",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        beginSubtitleEditorTextEditing(
            segmentID,
            syncPlayback: false,
            recenterSelection: false,
            admission: .retarget(.sessionContinuation)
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
        guard !isDocumentEditingBlocked else { return }
        if handlePlaybackSuspendedSubtitleRowTap(
            segmentID,
            preferredSurface: .subtitleEditor,
            source: "subtitle_editor_row"
        ) {
            return
        }
        // Explicit Pencil/F2 entry and within-session retargeting stay at the
        // current presentation zoom. A row callback cannot create a session.
        guard allowsSubtitleTimelineEditingAtCurrentZoom
            || editorModeTransitionStore.canAdmitEditing(admission) else {
            return
        }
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
        TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(.normal)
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

    /// A deliberate + enters the same keyboard session as the pencil.
    /// Keyboard retention owns the first input while the gap has no cue ID.
    func beginVacancyDraft(_ gap: SubtitleSegment) {
        guard !isDocumentEditingBlocked, gap.isGap else { return }
        if !SubtitleSegment.isVacant(gap.text) {
            onAddSubtitleFromSilenceSegment(gap)
            return
        }
        if editorMode.isEditing {
            commitSubtitleEditingDraftPreservingSession(source: "gap_add")
        }
        guard let id = onAddSubtitleFromSilenceSegmentReturningID(gap) else { return }
        if isPlaying { onTogglePlayback() }
        textInputNavigationController.resumeTextEditingAfterExplicitKeyboardHide()
        let surface = EditorEditingEntryPresentationPolicy.entrySurface(
            requestedSurface: .subtitleEditor, inputScene: editorInputScene
        )
        _ = beginPencilEditingTarget(
            id, source: "gap_add", entrySurface: surface,
            admission: editorMode.isEditing ? .retarget(.sessionContinuation) : .entry(.pencil),
            correlationID: UUID(), recentersSynchronizedSurfaces: false, targetSource: "gap_add"
        )
    }

    /// Single input path for pencil and F2. The trigger, rather than a caller-
    /// side guard, defines whether an existing session exits or is preserved.
    /// Entry pauses playback if needed and edits the playhead segment,
    /// retaining the keyboard for an empty target until typing starts.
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
        guard !isDocumentEditingBlocked else { return }
        let correlationID = PencilEditEntryDiagnostics.consumeCorrelationID(source: source)
        // B-4: a deliberate pencil press or entry-only F2 press is upstream of
        // every gate this command can hit, so the notification-only hardware-
        // keyboard presumption is examined here rather than inside one branch.
        reconcileHardwareKeyboardPresumptionIfExpired(source: source)
        let resolvedInputScene = editorInputScene
        let resolvedEntrySurface = EditorEditingEntryPresentationPolicy.entrySurface(
            requestedSurface: entrySurface,
            inputScene: resolvedInputScene
        )
        let subtitles = timelineSubtitles.isEmpty
            ? editorSubtitles
            : timelineSubtitles
        let fps = videoState.normalizedFPS
        let frame = videoState.currentFrame
        let activeEditingSegmentID = editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? editorMode.activeEditingSession?.targetSegmentID
        let plan = SubtitleEditModeDecisionEngineAdapter.resolve(
            trigger: trigger,
            inputScene: resolvedInputScene,
            activeEditingSegmentID: activeEditingSegmentID,
            currentFrame: frame,
            totalFrames: timelineTotalFrames,
            selectedSegmentID: selectedSubtitleID,
            segments: subtitles,
            fps: fps,
            requestedSurface: resolvedEntrySurface,
            isPlaying: isPlaying
        )
        let pencilActionName = resolvedInputScene.isEditing
            ? "exit_editing"
            : "enter_editing"
        logPencilEditEntry(
            phase: "scene_resolved",
            source: source,
            correlationID: correlationID,
            fields: [
                "input_scene": .string(resolvedInputScene.rawValue),
                "requested_editing_surface": .string(String(describing: entrySurface)),
                "resolved_editing_surface": .string(String(describing: resolvedEntrySurface)),
                "pencil_action": .string(pencilActionName),
                "allows_editing_at_current_zoom": .bool(
                    allowsSubtitleTimelineEditingAtCurrentZoom
                ),
                "package_preserves_zoom": .bool(plan.preservesZoom)
            ]
        )

        switch plan.action {
        case .noOp(reason: .f2PreservesActiveSession):
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "f2_ignored_editing_preserved",
                source: source,
                fields: ["terminal_exit": .bool(false)],
                flush: true
            )
            return

        case .noOp(reason: .noEditableTarget):
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "target_resolved",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "input_scene": .string(resolvedInputScene.rawValue),
                    "playhead_frame": .int(frame),
                    "target_is_gap": .bool(false),
                    "target_segment_id": .string(""),
                    "target_source": .string("none"),
                    "timeline_subtitle_count": .int(timelineSubtitles.count),
                    "editor_subtitle_count": .int(editorSubtitles.count)
                ],
                flush: true
            )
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

        case let .exitTerminally(targetSegmentID):
            PencilEditEntryDiagnostics.clearBoundEditingTarget()
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "exit_requested_terminal_keyboard_hide",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "target_segment_id": .string(targetSegmentID?.uuidString ?? ""),
                    "exit_matches_keyboard_hide_button": .bool(plan.commitsAndExits)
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

        case let .enterExisting(segmentID, targetSourceValue):
            let targetSource = SubtitleEditModeDecisionEngineAdapter
                .targetSourceLabel(targetSourceValue)
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "target_resolved",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "input_scene": .string(resolvedInputScene.rawValue),
                    "playhead_frame": .int(frame),
                    "target_is_gap": .bool(false),
                    "target_segment_id": .string(segmentID.uuidString),
                    "target_source": .string(targetSource),
                    "timeline_subtitle_count": .int(timelineSubtitles.count),
                    "editor_subtitle_count": .int(editorSubtitles.count)
                ],
                flush: true
            )
            performPackagedSubtitleEditEntry(
                plan: plan,
                segmentID: segmentID,
                targetSource: targetSource,
                source: source,
                trigger: trigger,
                entrySurface: resolvedEntrySurface,
                correlationID: correlationID
            )

        case let .createFromGap(gapID, _):
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "target_resolved",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "input_scene": .string(resolvedInputScene.rawValue),
                    "playhead_frame": .int(frame),
                    "target_is_gap": .bool(true),
                    "target_segment_id": .string(gapID.uuidString),
                    "target_source": .string("playhead_gap"),
                    "timeline_subtitle_count": .int(timelineSubtitles.count),
                    "editor_subtitle_count": .int(editorSubtitles.count)
                ],
                flush: true
            )
            guard let gap = subtitles.first(where: { $0.id == gapID }) else {
                logPackagedSubtitleEditCreationFailure(
                    source: source,
                    correlationID: correlationID,
                    sourceSegmentID: gapID,
                    targetSource: "playhead_gap"
                )
                return
            }
            performPackagedSubtitleEditCreation(
                plan: plan,
                silenceSegment: gap,
                targetSource: "playhead_gap_created",
                source: source,
                trigger: trigger,
                entrySurface: resolvedEntrySurface,
                correlationID: correlationID
            )

        case let .createFirstSubtitle(range):
            logEditorInteractionTrace(
                action: "edit_mode_toggle",
                phase: "target_resolved",
                source: source,
                fields: [
                    "edit_entry_correlation_id": .string(correlationID.uuidString),
                    "input_scene": .string(resolvedInputScene.rawValue),
                    "playhead_frame": .int(frame),
                    "target_is_gap": .bool(true),
                    "target_segment_id": .string(""),
                    "target_source": .string("empty_project_playhead"),
                    "timeline_subtitle_count": .int(timelineSubtitles.count),
                    "editor_subtitle_count": .int(editorSubtitles.count)
                ],
                flush: true
            )
            let syntheticGap = SubtitleTimelineRows.silenceSegment(
                startFrame: range.startFrame,
                endFrame: range.endFrame,
                fps: fps,
                index: timelineSubtitles.first?.index ?? 0
            )
            performPackagedSubtitleEditCreation(
                plan: plan,
                silenceSegment: syntheticGap,
                targetSource: "empty_project_playhead",
                source: source,
                trigger: trigger,
                entrySurface: resolvedEntrySurface,
                correlationID: correlationID
            )
        }
    }

    private func performPackagedSubtitleEditEntry(
        plan: SubtitleEditModeDecisionEngineAdapter.Plan,
        segmentID: UUID,
        targetSource: String,
        source: String,
        trigger: SubtitleEditingEntryTrigger,
        entrySurface: EditorEditingSurface,
        correlationID: UUID
    ) {
        let wasPlayingBeforeEntry = isPlaying
        if plan.shouldResumeExplicitKeyboardHide {
            textInputNavigationController
                .resumeTextEditingAfterExplicitKeyboardHide()
        }
        if plan.shouldPausePlayback, isPlaying {
            onTogglePlayback()
        }
        let entered = beginPencilEditingTarget(
            segmentID,
            source: source,
            entrySurface: entrySurface,
            admission: .entry(trigger),
            correlationID: correlationID,
            recentersSynchronizedSurfaces:
                plan.recentersSynchronizedSurfaces,
            targetSource: targetSource
        )
        restorePackagedSubtitleEditPlaybackIfNeeded(
            entered: entered,
            wasPlayingBeforeEntry: wasPlayingBeforeEntry,
            shouldRestore: plan.shouldRestorePlaybackIfEntryFails,
            source: source,
            correlationID: correlationID
        )
    }

    private func performPackagedSubtitleEditCreation(
        plan: SubtitleEditModeDecisionEngineAdapter.Plan,
        silenceSegment: SubtitleSegment,
        targetSource: String,
        source: String,
        trigger: SubtitleEditingEntryTrigger,
        entrySurface: EditorEditingSurface,
        correlationID: UUID
    ) {
        let wasPlayingBeforeEntry = isPlaying
        if plan.shouldResumeExplicitKeyboardHide {
            textInputNavigationController
                .resumeTextEditingAfterExplicitKeyboardHide()
        }
        if plan.shouldPausePlayback, isPlaying {
            onTogglePlayback()
        }
        guard let createdID = onAddSubtitleFromSilenceSegmentReturningID(
            silenceSegment
        ) else {
            restorePackagedSubtitleEditPlaybackIfNeeded(
                entered: false,
                wasPlayingBeforeEntry: wasPlayingBeforeEntry,
                shouldRestore: plan.shouldRestorePlaybackIfEntryFails,
                source: source,
                correlationID: correlationID
            )
            logPackagedSubtitleEditCreationFailure(
                source: source,
                correlationID: correlationID,
                sourceSegmentID: silenceSegment.id,
                targetSource: targetSource
            )
            return
        }
        let entered = beginPencilEditingTarget(
            createdID,
            source: source,
            entrySurface: entrySurface,
            admission: .entry(trigger),
            correlationID: correlationID,
            recentersSynchronizedSurfaces:
                plan.recentersSynchronizedSurfaces,
            targetSource: targetSource
        )
        restorePackagedSubtitleEditPlaybackIfNeeded(
            entered: entered,
            wasPlayingBeforeEntry: wasPlayingBeforeEntry,
            shouldRestore: plan.shouldRestorePlaybackIfEntryFails,
            source: source,
            correlationID: correlationID
        )
    }

    private func restorePackagedSubtitleEditPlaybackIfNeeded(
        entered: Bool,
        wasPlayingBeforeEntry: Bool,
        shouldRestore: Bool,
        source: String,
        correlationID: UUID
    ) {
        guard !entered else { return }
        let playbackChanged = shouldRestore
            && wasPlayingBeforeEntry != isPlaying
        if playbackChanged {
            onTogglePlayback()
        }
        logPencilEditEntry(
            phase: "entry_rollback",
            source: source,
            correlationID: correlationID,
            fields: [
                "playback_rolled_back": .bool(playbackChanged),
                "logical_session_published": .bool(false)
            ]
        )
    }

    private func logPackagedSubtitleEditCreationFailure(
        source: String,
        correlationID: UUID,
        sourceSegmentID: UUID,
        targetSource: String
    ) {
        logPencilEditEntry(
            phase: "entry_result",
            source: source,
            correlationID: correlationID,
            fields: [
                "entry_result": .string("target_creation_failed"),
                "source_segment_id": .string(sourceSegmentID.uuidString),
                "target_source": .string(targetSource),
                "logical_session_published": .bool(false)
            ]
        )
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
        // SwiftUI cannot reconcile the newly published edit scene until this
        // input callback returns. Claim the stable responder after publication
        // but before that return: the keyboard still appears ahead of the
        // cached edit frame, while a rejected/stale entry can no longer leave a
        // hidden normal-mode responder holding first-responder state.
        let keyboardPrewarmed: Bool
        if logicalSessionPublished {
            textInputNavigationController.noteUserRequestedTextEditingEntry(
                source: "\(source)_keyboard_prewarm"
            )
            keyboardPrewarmed = !isHardwareKeyboardActiveForInputRouting
                && textInputNavigationController
                    .prewarmSoftwareKeyboardForEditingEntry(to: segmentID)
        } else {
            keyboardPrewarmed = false
        }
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
                "software_keyboard_prewarmed": .bool(keyboardPrewarmed),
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
