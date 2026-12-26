import Foundation
import TaptionBottomMenuKit
import Testing

struct EditorCanvasPopupKeyboardCleanupSourceTests {
    @Test func keyboardMergeUsesTheLiveEditingTargetAndPopupOwnsKeyboardFocus() throws {
        let popups = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let request = try sourceSlice(
            popups,
            from: "func requestSubtitleOverwriteProposalFromKeyboard",
            to: "func navigateSubtitleMergePopupFromKeyboard"
        )
        #expect(request.contains("SubtitleSegmentMergeProposal.keyboardSourceSegmentID("))
        #expect(request.contains("editingSegmentID: editorMode.activeEditingSession?.targetSegmentID"))
        #expect(request.contains("selectedSegmentID: selectedSubtitleID"))
        #expect(request.contains("activeSegmentID: activeSubtitleID"))
        #expect(request.contains("currentFrame: videoState.currentFrame"))
        #expect(request.contains("pendingSubtitleMergeProposal == nil"))
        #expect(request.contains("target: targetPrevious ? .previous : .next"))
        #expect(request.contains("SubtitleSegmentMergeProposal.resolveForKeyboardMerge("))
        #expect(!request.contains("onMerge"))
        let shortcuts = try sourceFile("Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift")
        #expect(shortcuts.contains("&& pendingSubtitleMergeProposal == nil,"))
        #expect(shortcuts.contains("textInputNavigationController.ownsFocusedTextInput(textView)"))
        #expect(shortcuts.contains(".taptionSubtitleMergeShortcutRequested"))
        #expect(shortcuts.contains("textInputNavigationController.performTextViewFocusHandoff("))
        let cancel = try sourceSlice(popups, from: "func cancelSubtitleMergeProposalPopup", to: "func confirmSubtitleMergeProposal")
        try expect("pendingSubtitleMergeProposal = nil", before: "endKeyboardNavigationInteraction()", in: cancel)
        for (start, end) in [
            ("func confirmSubtitleMergeProposal", "func confirmSubtitleOverwriteProposal"),
            ("func confirmSubtitleOverwriteProposal", "func confirmDeleteSubtitleMergeProposal"),
            ("func confirmDeleteSubtitleMergeProposal", "func cancelSubtitleSelectionActionPopup")
        ] {
            let confirmation = try sourceSlice(popups, from: start, to: end)
            try expect("pendingSubtitleMergeProposal = nil", before: "endKeyboardNavigationInteraction()", in: confirmation)
        }
    }

    @Test func timelineEditingNeverMountsSubtitleListTextInputAndLiveSessionWinsStaleRegistration() throws {
        let widgets = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let factory = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )

        #expect(widgets.contains("activeEditingSubtitleEditorID: editingSubtitleEditorID,"))
        #expect(!widgets.contains(
            "activeEditingSubtitleEditorID: editingSubtitleEditorID ?? editingTimelineSubtitleID"
        ))

        let resolution = try sourceSlice(
            factory,
            from: "let resolvedKeyboardNavigationMode",
            to: "let hasKeyboardNavigationContext"
        )
        try expect(
            "(editingSubtitleEditorID != nil ? .subtitleEditor : nil)",
            before: "textInputNavigationController.activeMode",
            in: resolution
        )
        try expect(
            "(editingTimelineSubtitleID != nil ? .timeline : nil)",
            before: "textInputNavigationController.activeMode",
            in: resolution
        )
    }

    @Test func timelineHotPathDiagnosticsSuppressRedundantFramesAndSampleFollowProof() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift"
        )

        #expect(source.contains(#"if action == "timeline_scrub", !isFinal"#))
        #expect(source.contains(#"if action == "timeline_visible_follow_sample""#))
        #expect(source.contains("shouldEmitHotPathSample("))
        #expect(source.contains(#""diagnostic_detail": .string("timeline_hot_path_compact")"#))
        #expect(source.contains(#""diagnostic_sampling_hz""#))
    }

    @Test func subtitleViewportExactIndexMapsRowsOnlyAfterBackgroundDebounce() throws {
        let source = try sourceFile(
            "Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift"
        )
        let owner = try sourceSlice(
            source,
            from: "private func scheduleExactIndexBuild(",
            to: "func verticalRange(for id: UUID)"
        )

        try expect(
            "try? await Task.sleep(nanoseconds: 250_000_000)",
            before: "let items = subtitles.map",
            in: owner
        )
        try expect(
            "guard !Task.isCancelled",
            before: "let items = subtitles.map",
            in: owner
        )
        #expect(owner.contains(#""mapping_actor": .string("detached_after_debounce")"#))
    }

    @Test func boundaryOverwriteRequestPresentsExplicitActionPopup() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let requestSource = try sourceSlice(
            source,
            from: "func requestSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal)",
            to: "func requestSubtitleSelectionAction"
        )

        #expect(requestSource.contains("pendingSubtitleMergeProposal = proposal"))
        #expect(requestSource.contains("subtitle_merge_proposal_popup_presented"))
        #expect(!requestSource.contains("onOverwriteSubtitleMergeProposal(proposal)"))
        #expect(!requestSource.contains("popup_presented\"] = .bool(false)"))
    }

    @Test func nonTextPopupEntrypointsReleaseTransientKeyboardStateBeforePresentation() throws {
        let popupsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let primaryPanelSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let mainMenuSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )

        #expect(primaryPanelSource.contains("onPrepareNonTextPopupPresentation: prepareNonTextPopupPresentation"))

        for token in [
            #"prepareNonTextPopupPresentation("video_frame_jump")"#,
            #"prepareNonTextPopupPresentation("video_info")"#,
            #"prepareNonTextPopupPresentation("editor_settings")"#,
            #"prepareNonTextPopupPresentation("subtitle_style")"#
        ] {
            #expect(popupsSource.contains(token), "Missing popup cleanup route: \(token)")
        }

        // Menu merge: the single 자동 자막 entry replaced the separate
        // `waveform_vad` route; the analysis surfaces are its tabs now.
        for token in [
            #"prepareNonTextPopupPresentation("stt_recognition")"#,
            #"prepareNonTextPopupPresentation("editor_settings")"#,
            #"prepareNonTextPopupPresentation("subtitle_style")"#
        ] {
            #expect(mainMenuSource.contains(token), "Missing main menu cleanup route: \(token)")
        }
        // The capture lane still opens the same merged menu on its VAD tab, so
        // that entry keeps running the shared cleanup first.
        #expect(popupsSource.contains(#"prepareNonTextPopupPresentation("video_analysis")"#))
    }

    @Test func autoCaptionPopupDisarmsWindowLevelVideoSurfaceGestures() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let videoPanel = try sourceSlice(
            source,
            from: "return VideoPlayerPanelView(",
            to: "shouldInterceptEditingDismiss:"
        )

        #expect(videoPanel.contains("&& !isWhisperRecognitionPopupPresented"))
    }

    @Test func nonTextPopupCleanupRunsBeforePopupStateIsPublished() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")

        try expect(
            #"prepareNonTextPopupPresentation("video_frame_jump")"#,
            before: "pendingVideoFrameJumpDraft =",
            in: try sourceSlice(source, from: "func requestVideoFrameJump", to: "func requestVideoInfo")
        )
        try expect(
            #"prepareNonTextPopupPresentation("video_info")"#,
            before: "isVideoInfoPopupPresented = true",
            in: try sourceSlice(source, from: "func requestVideoInfo", to: "func requestForcedVideoFrameJumpPopupIfNeeded")
        )
        try expect(
            #"prepareNonTextPopupPresentation("editor_settings")"#,
            before: "isEditorSettingsPopupPresented = true",
            in: try sourceSlice(source, from: "func requestForcedEditorSettingsPopupIfNeeded", to: "func requestForcedSubtitleStylePopupIfNeeded")
        )
        try expect(
            #"prepareNonTextPopupPresentation("subtitle_style")"#,
            before: "isSubtitleStylePopupPresented = true",
            in: try sourceSlice(source, from: "func requestForcedSubtitleStylePopupIfNeeded", to: "func prepareNonTextPopupPresentation")
        )
    }

    @Test func nonTextPopupHelperUsesNormalTimelineNavigationRelease() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")

        #expect(source.contains("func prepareNonTextPopupPresentation(_ popupName: String)"))
        #expect(source.contains("releaseStaleTextEditingStateForNonTextInteractionIfNeeded("))
        #expect(source.contains(#"reason: "non_text_popup_presentation:\(popupName)""#))
        #expect(source.contains(#"source: "popup""#))
    }

    @Test func nonTextInteractionPreservesTheCanonicalEditingSession() throws {
        let source = try sourceFile("Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift")
        let body = try sourceSlice(
            source,
            from: "func releaseStaleTextEditingStateForNonTextInteractionIfNeeded",
            to: "func togglePlaybackFromNormalTimeline"
        )

        #expect(body.contains("guard editorMode.isEditing else"))
        #expect(source.contains("textInputNavigationController.isBoundaryDragKeyboardPreservationActive"))
        // ipad-editing-keyboard-lost-during-canvas-scrub: the preservation
        // predicate must treat active keyboard retention as a live text-input
        // registration, otherwise the transient dismantle window under a
        // concurrent scrub is misread as stale and the keyboard is torn down.
        let preservationPredicate = try sourceSlice(
            source,
            from: "var hasActiveTextEditingRegistrationForKeyboardPreservation",
            to: "func releaseTransientEditingStateForNormalTimelineNavigationIfNeeded"
        )
        #expect(preservationPredicate.contains("textInputNavigationController.isKeyboardRetentionActive"))
        #expect(body.contains("editorModeTransitionStore.updateEditingSession("))
        #expect(body.contains(#"phase: "preserved_non_terminal""#))
        #expect(body.contains(#""terminal_exit": .bool(false)"#))
        #expect(body.contains(#""editing_session_preserved": .bool(true)"#))
        #expect(!body.contains("exitEditing("))
        #expect(body.contains(#"action: "stale_text_editing_state_reset""#))
        #expect(!body.contains(#""cleared_subtitle_edit_focus_target": .bool(true)"#))
    }

    @Test func rapidBoundaryJumpPublishesTargetNowAndCoalescesOnlyResponderFocus() throws {
        // ipad-boundary-jump-rapid-keyboard-loss: while editing, a << / >> jump
        // must arm the keyboard navigation interaction (so a late will-hide stays
        // preserved), publish the logical editing target in the button callback,
        // and coalesce only responder acquisition (so a rapid burst does not
        // thrash the text view and drop the keyboard). Explicit-hide/edit-exit
        // cleanup must cancel that focus task.
        let source = try sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditingPlaybackBoundaryJump",
            to: "private func landscapeEditingPlaybackBoundaryTargetFrame"
        )
        #expect(body.contains("if editorMode.isEditing {"))
        #expect(body.contains("textInputNavigationController.beginKeyboardNavigationInteraction("))
        #expect(body.contains("textInputNavigationController.noteBoundaryJumpKeyboardPreservation()"))
        #expect(body.contains("EditingSubtitleTransportNavigationPolicy.target("))
        #expect(body.contains("onSelectSubtitleWithPlayhead(targetID, targetFrame)"))
        #expect(body.contains(#""navigation_kind": .string("subtitle_clip_or_cut_boundary")"#))
        try expect(
            "publishBoundaryJumpEditingTarget(",
            before: "scheduleBoundaryJumpFocusAcquisition(",
            in: body
        )
        #expect(source.contains("private func publishBoundaryJumpEditingTarget("))
        #expect(source.contains("private func scheduleBoundaryJumpFocusAcquisition("))
        #expect(source.contains("pendingBoundaryJumpFocusTask?.cancel()"))
        #expect(body.contains("cutBoundaryFrames: timelineCutBoundaryCandidates.candidates.map(\\.frame)"))
        #expect(body.contains("markerFrames: timelineMarkers.map(\\.frame)"))
        #expect(body.contains("if let targetID = target.segmentID"))
        #expect(!body.contains("onAddSubtitle"))


        let publishBody = try sourceSlice(
            source,
            from: "private func publishBoundaryJumpEditingTarget(",
            to: "private struct LandscapeEditingVideoCornerHandleView"
        )
        #expect(publishBody.contains("editorModeTransitionStore.updateEditingSession("))
        #expect(publishBody.contains("timelineNavigationFocusFrame ="))
        #expect(publishBody.contains("programmaticCaretRestoreSelection = ProgrammaticCaretRestoreSelection("))
        #expect(publishBody.contains("committedFrame: frame"))

        #expect(publishBody.contains(#""logical_target_published_before_callback_return""#))
        #expect(!publishBody.contains("Task.sleep"))
        #expect(!publishBody.contains("DispatchQueue"))

        // A UIKeyboard notification is never an edit-mode decision. Boundary
        // navigation keeps its logical session synchronously, while only the
        // responder-owned typed Hide token may perform the terminal transition.
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let willHideBody = try sourceSlice(
            canvasSource,
            from: "private func handleKeyboardWillHide()",
            to: "private func handleKeyboardWillShow("
        )
        #expect(willHideBody.contains(#"phase: "will_hide_notification_observed""#))
        #expect(willHideBody.contains(#""terminal_exit": .bool(false)"#))
        #expect(!willHideBody.contains("commitAndExitSubtitleEditing("))
        #expect(!willHideBody.contains("hasRecentBoundaryJumpKeyboardPreservation"))

        let cleanupSource = try sourceFile("Taption/UX/Release/SubtitleEditModeCoordinator.swift")
        let cleanupBody = try sourceSlice(
            cleanupSource,
            from: "func cancelDeferredSubtitleEditTextFocus()",
            to: "func cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()"
        )
        #expect(cleanupBody.contains("pendingBoundaryJumpFocusTask?.cancel()"))
    }

    @Test func mainBoundaryTransportStaysYellowAndDoesNotRouteThroughSelectedClip() throws {
        let footerSource = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        let footerBody = try sourceSlice(
            footerSource,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        let yellowToken = "accentColor: editorInterfaceSettings.palette.playbackJumpInk"
        #expect(footerBody.components(separatedBy: yellowToken).count - 1 == 2)
        #expect(!footerBody.contains("NLEClipStripVisualStyle.selectedClipBoxStroke"))
        #expect(!footerBody.contains("accentColor: isClipEditTargetActive"))

        let landscapeSource = try sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        let jumpBody = try sourceSlice(
            landscapeSource,
            from: "func handleEditingPlaybackBoundaryJump",
            to: "private func scheduleBoundaryJumpFocusAcquisition"
        )
        #expect(jumpBody.contains("landscapeEditingPlaybackBoundaryTargetFrame"))
        #expect(jumpBody.contains("action()"))
        #expect(!jumpBody.contains("onJumpToSelectedClipEdge"))
        #expect(!jumpBody.contains("selectedClipTransportJumpEdgeTarget"))
    }

    @Test func playbackAndFinishedScrubsPreserveKeyboardEditingContinuity() throws {
        let keyboardSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let editModeSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let navigationSource = try sourceFile("Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift")
        let playbackBody = try sourceSlice(
            keyboardSource,
            from: "func handlePlaybackStateChangedForTimelineTextFocus",
            to: "func activeTextEditingTransferTargetID"
        )
        let playToggleBody = try sourceSlice(
            editModeSource,
            from: "func togglePlaybackFromSubtitleEditingTimeline",
            to: "func suspendSubtitleEditingCursorForPlayback"
        )
        let globalScrubBody = try sourceSlice(
            navigationSource,
            from: "func scrubGlobalCanvasTimelineNavigation",
            to: "func scrubTrackpadPlayheadTimelineNavigation"
        )
        let trackpadScrubBody = try sourceSlice(
            navigationSource,
            from: "func scrubTrackpadPlayheadTimelineNavigation",
            to: "private func logTimelineVisibleFollowSample"
        )
        let scrubCaretSyncBody = try sourceSlice(
            keyboardSource,
            from: "func synchronizeTimelineEditingTargetAfterPlayheadScrub(",
            to: "func handlePlaybackStateChangedForTimelineTextFocus"
        )
        let liveScrubTargetSyncBody = try sourceSlice(
            keyboardSource,
            from: "func synchronizeTimelineEditingTargetDuringPlayheadNavigation(",
            to: "func synchronizeTimelineEditingTargetAfterPlayheadScrub("
        )

        #expect(playToggleBody.contains("suspendSubtitleEditingCursorForPlayback"))
        #expect(!playToggleBody.contains(#"commitAndExitSubtitleEditing(source: "play_button")"#))
        #expect(playbackBody.contains("editableSubtitleAtCurrentPlayheadID()"))
        #expect(
            playbackBody.contains(
                "textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)"
            )
        )
        #expect(playbackBody.contains("beginSubtitleEditorTextEditing("))
        #expect(playbackBody.contains("beginTimelineSubtitleTextEditing("))
        #expect(playbackBody.contains(#"phase: "caret_restore_requested_after_playback""#))
        #expect(playbackBody.contains("requestDocumentEndCaretOnNextFocus(for: targetID)"))
        #expect(playbackBody.contains(#"phase: "caret_suspended_in_gap_keyboard_retained""#))
        #expect(!playbackBody.contains("editableTimelineTextTargetID(activeSubtitleID)"))
        #expect(!playbackBody.contains("editableTimelineTextTargetID(selectedSubtitleID)"))
        #expect(!playbackBody.contains("previousSession.flatMap"))

        let playbackRowTapBody = try sourceSlice(
            editModeSource,
            from: "func handlePlaybackSuspendedSubtitleRowTap",
            to: "func commitSubtitleEditingDraftPreservingSession("
        )
        #expect(playbackRowTapBody.contains("onTogglePlaybackPreservingEditing()"))
        #expect(playbackRowTapBody.contains("playbackCaretRestoreOverrideID = targetID"))
        #expect(playbackRowTapBody.contains("playbackCaretRestoreExplicitlySuppressesCaret = targetID == nil"))
        #expect(playbackRowTapBody.contains(#""caret_destination": .string(targetID == nil ? "none" : "document_end")"#))

        for (scrubBody, frameSymbol) in [
            (globalScrubBody, "frame"),
            (trackpadScrubBody, "targetFrame")
        ] {
            #expect(scrubBody.contains("textInputNavigationController.keepKeyboardRetentionActive()"))
            #expect(scrubBody.contains("logEditorInteractionSample("))
            #expect(!scrubBody.contains("logEditorInteractionTrace("))
            #expect(scrubBody.contains(#""editing_session_preserved": .bool(editorMode.isEditing)"#))
            #expect(scrubBody.contains(#""keyboard_dismiss_allowed": .bool(false)"#))
            #expect(scrubBody.contains("editableSubtitleID(at: \(frameSymbol))"))
            #expect(scrubBody.contains("synchronizeTimelineEditingTargetDuringPlayheadNavigation("))
            #expect(scrubBody.contains("committedFrame: \(frameSymbol)"))
            #expect(!scrubBody.contains("commitAndExitSubtitleEditing("))
            #expect(
                !scrubBody.contains(
                    "releaseStaleTextEditingStateForNonTextInteractionIfNeeded("
                )
            )
        }
        #expect(scrubCaretSyncBody.contains("editableSubtitleID(at: committedFrame)"))
        #expect(scrubCaretSyncBody.contains("ProgrammaticCaretRestoreSelection("))
        #expect(scrubCaretSyncBody.contains("requestDocumentEndCaretOnNextFocus(for: targetID)"))
        #expect(scrubCaretSyncBody.contains("beginSubtitleEditorTextEditing("))
        #expect(scrubCaretSyncBody.contains("beginTimelineSubtitleTextEditing("))
        #expect(!scrubCaretSyncBody.contains("selectedSubtitleID ?? activeSubtitleID"))
        #expect(liveScrubTargetSyncBody.contains("let synchronizedMode = editorMode"))
        #expect(liveScrubTargetSyncBody.contains("guard synchronizedMode != editorMode else"))
        #expect(liveScrubTargetSyncBody.contains("logEditorInteractionSample("))
        #expect(liveScrubTargetSyncBody.contains(#""state_publish_elided": .bool(true)"#))
    }

    @Test func timelineNavigationPreservesInlineEditingBeforeCallerSpecificCancellation() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+Actions.swift"
        )
        let body = try sourceSlice(
            source,
            from:
                "func handleTimelineUserNavigationStarted(cancelsPendingTextEditingTransfer: Bool)",
            to: "func beginSubtitleBoundaryDragFromTimeline"
        )

        #expect(
            body.contains(
                "if shouldPreserveTimelineInlineEditing {\n            suppressTimelineInlineTextFocusDuringUserNavigation = true"
            )
        )
        try expect(
            "suppressTimelineInlineTextFocusDuringUserNavigation = true",
            before:
                "if textInputNavigationController.isBoundaryDragKeyboardPreservationActive",
            in: body
        )
        try expect(
            "suppressTimelineInlineTextFocusDuringUserNavigation = true",
            before: "if cancelsPendingTextEditingTransfer",
            in: body
        )
    }

    @Test func activeSubtitleEditorSessionLetsRowAndTextTapsReacquireEditing() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        let rowTapBody = try sourceSlice(
            source,
            from: "func selectRowIfDisplayMode()",
            to: "func handleSubtitleTextTap"
        )
        let textTapBody = try sourceSlice(
            source,
            from: "func handleSubtitleTextTap(count: Int)",
            to: "func applyTapIntent"
        )

        #expect(rowTapBody.contains("hasActiveEditingSession: hasAnyActiveEditingSession"))
        #expect(textTapBody.contains("hasActiveEditingSession: hasAnyActiveEditingSession"))
        #expect(!rowTapBody.contains("hasActiveEditingSessionOnAnotherRow"))
        #expect(!textTapBody.contains("hasActiveEditingSessionOnAnotherRow"))
    }

    @Test func rowAndBlockCallbacksCannotCreateAnEditingSession() throws {
        let subtitleEditorSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let subtitleEditorBody = try sourceSlice(
            subtitleEditorSource,
            from: "func beginSubtitleEditorTextEditing(_ segmentID: UUID)",
            to: "func beginSubtitleEditorTextEditing(\n        _ segmentID: UUID,"
        )
        let timelineSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift"
        )
        let timelineBody = try sourceSlice(
            timelineSource,
            from: "func beginTimelineSubtitleTextEditing(_ segmentID: UUID)",
            to: "func beginTimelineSubtitleTextEditing(\n        _ segmentID: UUID,"
        )

        for body in [subtitleEditorBody, timelineBody] {
            #expect(body.contains("guard editorMode.isEditing else"))
            #expect(body.contains("retarget_rejected_without_active_session"))
            #expect(body.contains("admission: .retarget(.sessionContinuation)"))
            #expect(!body.contains(".entry("))
        }
    }

    @Test func activeEditingSessionMakesTimelineSubtitleTapsDirectEditingTargets() throws {
        let blockSource = try sourceFile("Taption/UI/Release/SegmentTimelineBlockView.swift")
        let trackSource = try sourceFile("Taption/UI/Release/SubtitleFrameTrackView.swift")
        let transferPolicyBody = try sourceSlice(
            blockSource,
            from: "var shouldTransferEditingSessionOnSingleTap: Bool",
            to: "\n    }\n\n}"
        )
        let denseTapBody = try sourceSlice(
            trackSource,
            from: "TimelineSegmentTapRecognizerOverlay(\n                        onSingleTap:",
            to: "allowsHitAt:"
        )

        #expect(transferPolicyBody.contains("activeEditingSegmentID != nil"))
        #expect(transferPolicyBody.contains("!block.segment.isGap"))
        #expect(!transferPolicyBody.contains("activeEditingSegmentID != block.segment.id"))
        #expect(denseTapBody.contains("context.editingSubtitleID != nil"))
        #expect(denseTapBody.contains("callbacks.onBeginSubtitleTextEditing(segmentID)"))
        #expect(!denseTapBody.contains("context.editingSubtitleID != segmentID"))
    }

    @Test func keyboardAndTrackpadDiagnosticsCarryStableLifecycleCorrelation() throws {
        let diagnosticsSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift"
        )
        let textInputSource = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )
        let retentionSource = try sourceFile(
            "Taption/UI/Release/KeyboardRetentionResponderView.swift"
        )
        let controllerSource = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let trackpadSource = try sourceFile(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )

        #expect(diagnosticsSource.contains(#""keyboard_lifecycle_id""#))
        #expect(diagnosticsSource.contains(#""playback_editing_suspension_id""#))
        #expect(textInputSource.contains(#""text_input_lifecycle_id""#))
        #expect(textInputSource.contains(#"phase: "text_view_created""#))
        #expect(textInputSource.contains(#"phase: "should_begin_editing""#))
        #expect(textInputSource.contains(#"phase: "become_first_responder_attempt_completed""#))
        #expect(retentionSource.contains(#"phase: "keyboard_retention_field_created""#))
        #expect(!retentionSource.contains("keyboard_retention_field_async_claim_completed"))
        #expect(!retentionSource.contains("keyboard_retention_field_async_resign_completed"))
        #expect(controllerSource.contains(#"phase: "keyboard_retention_first_responder_claimed""#))
        #expect(controllerSource.contains("let diagnosticLifecycleID = UUID()"))
        #expect(controllerSource.contains(#""is_edit_exit_keyboard_retention_hold_active""#))
        #expect(trackpadSource.contains(#""trackpad_surface_lifecycle_id""#))
        #expect(trackpadSource.contains(#""preserves_keyboard_at_sequence_begin""#))
        #expect(trackpadSource.contains(#""keyboard_preservation_changed_during_sequence""#))
    }

    @Test func globalCanvasScrubAlwaysUsesOverviewSeekThrottle() throws {
        let source = try sourceFile("Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift")
        let body = try sourceSlice(
            source,
            from: "func scrubGlobalCanvasTimelineNavigation",
            to: "func scrubTrackpadPlayheadTimelineNavigation"
        )

        #expect(body.contains("let usesOverviewSeekThrottle = true"))
        #expect(body.contains(#""uses_overview_seek_throttle": .bool(usesOverviewSeekThrottle)"#))
        try expect(
            "|| !NLEDragSkimmingPolicy.allowsVADSnapping(",
            before: "usesOverviewSeekThrottle\n        )",
            in: body
        )
    }

    @Test func globalCanvasScrubClearsOnlyItsCommittedNavigationFocusAfterRelease() throws {
        let navigationSource = try sourceFile(
            "Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift"
        )
        let actionsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let scrubBody = try sourceSlice(
            navigationSource,
            from: "func scrubGlobalCanvasTimelineNavigation",
            to: "func scrubTrackpadPlayheadTimelineNavigation"
        )
        let cleanupBody = try sourceSlice(
            actionsSource,
            from: "func clearTimelineNavigationFocusAfterCommittedScrub",
            to: "func clearTimelineNavigationFocusForEditingExit"
        )

        #expect(scrubBody.contains("defer {"))
        #expect(scrubBody.contains("committedFrame: frame"))
        #expect(scrubBody.contains("expectedSource: .globalCanvas"))
        try expect(
            "clearTimelineNavigationFocusAfterCommittedScrub(",
            before: "self.synchronizeTimelineEditingTargetAfterPlayheadScrub(",
            in: scrubBody
        )
        #expect(cleanupBody.contains("timelineNavigationFocusFrame == committedFrame"))
        #expect(cleanupBody.contains("subtitleEditorScrollFollowSource == expectedSource"))
        try expect(
            "timelineNavigationFocusFrame = nil",
            before: "subtitleEditorScrollFollowSource = .none",
            in: cleanupBody
        )
        #expect(cleanupBody.contains(#"phase: "cleared_after_committed_scrub""#))
    }

    @Test func explicitTimelineTextEditingClearsNavigationFocusSuppressionAfterPreparationAndSelection() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift")
        let body = try sourceSlice(
            source,
            from: "func beginSubtitleTextEditingCommon",
            to: "func moveKeyboardNavigationUp"
        )
        let afterPrepare = try sourceSlice(
            body,
            from: "onPrepare()",
            to: "cancelVoiceInputPanels()"
        )
        let afterSelection = try sourceSlice(
            body,
            from: "if syncPlayback {",
            to: "timelineSelectionFollowBehavior = .center"
        )

        #expect(afterPrepare.contains("suppressTimelineInlineTextFocusDuringUserNavigation = false"))
        #expect(
            afterSelection.contains(
                "onSelectSubtitleWithPlayhead(effectiveSegmentID, nil)"
            )
        )
        #expect(afterSelection.contains("onSelectSubtitle(effectiveSegmentID)"))
        #expect(afterSelection.contains("suppressTimelineInlineTextFocusDuringUserNavigation = false"))
        try expect(
            "suppressTimelineInlineTextFocusDuringUserNavigation = false",
            before: "editorModeTransitionStore.admitEditing(",
            in: body
        )
        try expect(
            "editorModeTransitionStore.admitEditing(",
            before: "beginNormalSubtitleEditTextFocus(to: effectiveSegmentID",
            in: body
        )
    }

    @Test func timelineContextKeepsSubtitleEditorFocusOutOfTimelineSurface() throws {
        let factorySource = try sourceFile("Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift")
        let widgetsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Widgets.swift")
        let timelinePanelSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+TimelinePanelWidgets.swift"
        )

        #expect(widgetsSource.contains("subtitleSegmentsWidgetView("))
        #expect(timelinePanelSource.contains("timelinePresentationContext("))
        #expect(!widgetsSource.contains("KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID("))
        #expect(!timelinePanelSource.contains("KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID("))
        #expect(factorySource.contains("KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID("))
        #expect(factorySource.contains("explicitFocusTargetID: editingTimelineSubtitleID == nil"))
        #expect(factorySource.contains("editingSubtitleID: editingTimelineSubtitleID"))
        #expect(factorySource.contains("focusedEditingSubtitleID: focusedTimelineSubtitleID"))
        #expect(factorySource.contains("hasPendingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide"))
        #expect(factorySource.contains("hasFocusedTextInputRegistration: textInputNavigationController.hasFocusedTextInputRegistration"))
    }

    @Test func mainMenuActionsShareCleanupWhilePreservingRouteSpecificState() throws {
        let widgetsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Widgets.swift")
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift")
        let navigationPreparation = try sourceSlice(
            source,
            from: "func prepareBottomMenuNavigationAction()",
            to: "private func prepareBottomMenuPopupAction("
        )
        let popupPreparation = try sourceSlice(
            source,
            from: "private func prepareBottomMenuPopupAction(",
            to: "private func prepareBottomMenuAuxiliaryAction()"
        )
        let auxiliaryPreparation = try sourceSlice(
            source,
            from: "private func prepareBottomMenuAuxiliaryAction()",
            to: "private func prepareMainMenuAction("
        )
        let sharedPreparation = try sourceSlice(
            source,
            from: "private func prepareMainMenuAction(",
            to: "private func dismissTransientMainMenuPopups("
        )

        #expect(navigationPreparation.contains("clearsActiveSubtitleSelectionMove: true"))
        #expect(navigationPreparation.contains("dismissTransientMainMenuPopups()"))
        #expect(popupPreparation.contains("dismissTransientMainMenuPopups(except: popup)"))
        #expect(auxiliaryPreparation.contains("clearsActiveSubtitleSelectionMove: false"))
        #expect(auxiliaryPreparation.contains("dismissTransientMainMenuPopups()"))
        // Phone Phase 1 (batch 2026-08-04 #10): the video-overlay hamburger is
        // retired, and its dedicated phone preparation went with it. Every
        // phone main-menu route now enters through the SAME bottom-menu
        // preparations above (the 더보기 popup opens via
        // prepareBottomMenuPopupAction preserving .phoneMoreMenu, which runs
        // the shared cleanup before any absorbed action can fire).
        #expect(!source.contains("preparePhoneMainMenuAction"))
        #expect(sharedPreparation.contains("cancelVoiceInputPanels()"))
        #expect(sharedPreparation.contains("onStopVoiceScriptAuthoring()"))
        #expect(sharedPreparation.contains("pendingSubtitleSelectionAction = nil"))
        #expect(sharedPreparation.contains("if clearsActiveSubtitleSelectionMove"))
        #expect(widgetsSource.contains("bottomMenuWidgetView("))
        #expect(!widgetsSource.contains("BottomMenuBarView("))
        #expect(
            source.components(
                separatedBy: "VoiceInputMenuContextResolver.primaryToolbarButtonAction("
            ).count - 1 == 1
        )

        // Menu merge: `waveformVAD` is gone as a separate popup route — the VAD,
        // cut and speaker surfaces are tabs of `whisperRecognition` now, so one
        // route covers them. TaptionBottomMenuKit owns the UI-free route while
        // this app adapter maps it to concrete popup state.
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .settings)
                == .popup(.settings, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .style)
                == .popup(.subtitleStyle, clearsActiveSubtitleSelectionMove: false)
        )
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .subtitleExport)
                == .popup(.subtitleExport, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .stt)
                == .popup(.autoCaption, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .youTubeChapters)
                == .popup(.chapterList, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(
            BottomMenuActionPreparationPolicy.phoneMoreMenuPreparation
                == .popup(.phoneMoreMenu, clearsActiveSubtitleSelectionMove: true)
        )
        for popup in [
            "settings",
            "subtitleStyleExport",
            "subtitleStyle",
            "whisperRecognition",
            "chapterList",
            "phoneMoreMenu"
        ] {
            #expect(source.contains("if popup != .\(popup)"))
        }
        for mapping in [
            "case .settings: return .settings",
            "case .subtitleExport: return .subtitleStyleExport",
            "case .subtitleStyle: return .subtitleStyle",
            "case .autoCaption: return .whisperRecognition",
            "case .chapterList: return .chapterList",
            "case .phoneMoreMenu: return .phoneMoreMenu"
        ] {
            #expect(source.contains(mapping))
        }
        #expect(source.contains("BottomMenuActionPreparationPolicy.phoneMoreMenuPreparation"))
        #expect(!source.contains("preserving: .waveformVAD"))
        #expect(source.contains("onDismissChapterNavigationList()"))
    }

    @Test func commonEditingAdmissionCannotClearAnExplicitHideLatch() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift")
        let body = try sourceSlice(
            source,
            from: "func beginSubtitleTextEditingCommon",
            to: "func moveKeyboardNavigationUp"
        )

        #expect(body.contains("isExplicitKeyboardHideSuppressionActive"))
        #expect(body.contains(#"phase: "begin_blocked_explicit_keyboard_hide""#))
        #expect(!body.contains("resumeTextEditingAfterExplicitKeyboardHide()"))
        #expect(!body.contains(".entry(.textTap)"))
    }

    @Test func pencilEntryReassertsSubtitleEditorFocusAcrossLayoutReplacement() throws {
        let toggleSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let toggleBody = try sourceSlice(
            toggleSource,
            from: "func handleEditModeTogglePressed",
            to: "private func transitionSubtitleEditingToNormal("
        )
        #expect(toggleBody.contains("immediateFocus: true"))
        #expect(!toggleBody.contains("immediateFocus: false"))

        let entrySource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift"
        )
        let entryBody = try sourceSlice(
            entrySource,
            from: "func beginSubtitleTextEditingCommon",
            to: "func moveKeyboardNavigationUp"
        )
        #expect(
            entryBody.contains(
                "effectiveMode.editingSubtitleEditorID == effectiveSegmentID"
            )
        )
        #expect(entryBody.contains("scheduleDeferredSubtitleEditorTextFocus("))
        #expect(entryBody.contains("to: effectiveSegmentID"))

        let coordinatorSource = try sourceFile(
            "Taption/UX/Release/SubtitleEditModeCoordinator.swift"
        )
        let retryBody = try sourceSlice(
            coordinatorSource,
            from: "func scheduleDeferredSubtitleEditorTextFocus",
            to: "func scheduleDeferredSubtitleEditTextFocus"
        )
        #expect(retryBody.contains("subtitleEditorFocusMaximumAttempts"))
        #expect(retryBody.contains("editingSubtitleEditorID == segmentID"))
        #expect(retryBody.contains("isExplicitKeyboardHideSuppressionActive"))
        #expect(retryBody.contains("mode: .subtitleEditor"))
        #expect(retryBody.contains("hasFocusedTextInputRegistration"))
        #expect(
            retryBody.components(
                separatedBy: "subtitleEditTextFocusTargetID = nil"
            ).count == 2
        )
        #expect(!retryBody.contains("subtitleEditorFocusResetDelayNanoseconds"))
        #expect(retryBody.contains("subtitleEditTextFocusTargetID = segmentID"))
        #expect(retryBody.contains(#"phase: "focus_target_retained_until_registration""#))

        let rowSource = try sourceFile(
            "Taption/UI/Release/SubtitleEditorRowView.swift"
        )
        #expect(rowSource.contains(
            "_isTextFocused = State(initialValue: forceTextFocus)"
        ))
    }

    @Test func pencilTimelineEntryStartsFocusWithoutTheDeferredDelay() throws {
        let timelineSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift"
        )
        let timelineEntryBody = try sourceSlice(
            timelineSource,
            from: "func beginTimelineSubtitleTextEditing(\n        _ segmentID: UUID,",
            to: "func endInlineTextEditingForTouchWidgetTouch"
        )
        let pencilSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let pencilEntryBody = try sourceSlice(
            pencilSource,
            from: "private func beginPencilEditingTarget(",
            to: "private func logPencilEditEntry"
        )
        let coordinatorSource = try sourceFile(
            "Taption/UX/Release/SubtitleEditModeCoordinator.swift"
        )

        #expect(timelineEntryBody.contains("immediateFocus: Bool = false"))
        #expect(timelineEntryBody.contains("immediateTimelineFocus: immediateFocus"))
        #expect(pencilEntryBody.contains("case .timeline:"))
        #expect(pencilEntryBody.contains("immediateFocus: true"))
        #expect(coordinatorSource.contains("initialDelayNanoseconds: UInt64? = nil"))
        #expect(coordinatorSource.contains("if delay == 0"))
    }

    @Test func pencilRetapUsesTerminalKeyboardHideContract() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed",
            to: "private func transitionSubtitleEditingToNormal("
        )

        #expect(body.contains("trigger: .pencilToggle"))
        #expect(body.contains("resumeTextEditingAfterExplicitKeyboardHide()"))

        let exitBody = try sourceSlice(
            source,
            from: "func commitAndExitSubtitleEditing(",
            to: "func handleEditModeTogglePressed"
        )
        #expect(exitBody.contains("guard editorMode.activeEditingSession != nil"))
        #expect(exitBody.contains("beginExplicitKeyboardHideRequest("))
        #expect(!exitBody.contains("hasFallbackLiveEditingContext"))
    }

    @Test func subtitleEditorRowsDoNotGateKeyboardAcquisitionOnForceFocusOnly() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")

        #expect(source.contains("allowsFocusAcquisition: isEditingText && !shouldSuppressTextFocus"))
        #expect(!source.contains("allowsFocusAcquisition: forceTextFocus && !shouldSuppressTextFocus"))
    }

    @Test func keyboardHideNotificationsOnlyUpdateLayoutDiagnosticsAndNormalResidualState() throws {
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let keyboardSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let willHideBody = try sourceSlice(
            canvasSource,
            from: "private func handleKeyboardWillHide()",
            to: "private func handleKeyboardWillShow"
        )
        // `adjustSegmentStart` moved to EditorCanvasView+KeyboardShortcuts.swift,
        // which silently broke this slice. `handleTabPressed` is the declaration
        // that now immediately follows `finalizeKeyboardDismissIfNeeded`, so the
        // slice still covers exactly that one function body.
        let didHideBody = try sourceSlice(
            canvasSource,
            from: "private func finalizeKeyboardDismissIfNeeded()",
            to: "func handleTabPressed(source: String)"
        )
        let frameBody = try sourceSlice(
            keyboardSource,
            from: "func updateKeyboardHeight(from notification: Notification)",
            to: "func handleTextFocusChanged("
        )

        for body in [willHideBody, didHideBody, frameBody] {
            #expect(!body.contains("scheduleDeferredSubtitleEditTextFocus"))
            #expect(!body.contains("scheduleDeferredSubtitleEditorTextFocus"))
            #expect(!body.contains("prepareFastNavigationFocusAcquisition"))
        }
        for body in [willHideBody, didHideBody, frameBody] {
            #expect(body.contains("keyboardHeight = 0"))
            #expect(body.contains(#""terminal_exit": .bool(false)"#))
            #expect(body.contains(#""hide_intent_inferred": .bool(false)"#))
            for forbiddenInference in [
                "isUserInitiatedKeyboardHide(",
                "shouldDismissEditingOnSoftwareKeyboardHide(",
                "shouldFinalizeEditingOnSoftwareKeyboardDidHide(",
                "beginExplicitKeyboardHideRequest(",
                "commitSubtitleEditingDraftPreservingSession(",
                "dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(",
                "dismissGapEditingOnKeyboardHideIfNeeded("
            ] {
                #expect(!body.contains(forbiddenInference))
            }
        }
        #expect(didHideBody.contains("!hadEditingSession"))
        #expect(didHideBody.contains("textInputNavigationController.clear("))
        #expect(!didHideBody.contains("editorModeTransitionStore"))
        for removedRecovery in [
            "preserveDetachedTextInputKeyboardHide",
            "preservePendingTimelineFocusAcquisitionKeyboardCollapse",
            "preserveRecentTimelineFocusGraceKeyboardCollapse",
            "shouldRestorePendingTimelineFocusAfterPreservedKeyboardHide"
        ] {
            #expect(!canvasSource.contains(removedRecovery))
            #expect(!keyboardSource.contains(removedRecovery))
        }
    }

    @Test func keyboardNavigationContainsNoDeadQueuedVerticalRoute() throws {
        let navigationSource = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let keyboardNavigationSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift"
        )

        for removedSymbol in [
            "queuedVerticalNavigationTargetID",
            "onCommitQueuedVerticalNavigation",
            "requestCoalescedVerticalNavigation",
            "unregisterKeyboardRetentionTextField"
        ] {
            #expect(!navigationSource.contains(removedSymbol))
            #expect(!canvasSource.contains(removedSymbol))
        }
        #expect(!keyboardNavigationSource.contains("func moveToPreviousSegment"))
        #expect(!keyboardNavigationSource.contains("func moveToNextSegment"))
        #expect(!keyboardNavigationSource.contains("adjacentKeyboardNavigationTargetID"))
    }

    @Test func subtitleEditingMaterializesExactlyOneFocusAcquiringTextInputSurface() throws {
        let timelineSource = try sourceFile("Taption/UI/Release/SubtitleFrameTrackView.swift")
        let segmentSource = try sourceFile("Taption/UI/Release/SegmentTimelineBlockView.swift")

        #expect(timelineSource.contains("shouldRenderTimelineTextInput("))
        #expect(
            segmentSource.contains(
                "initialValue: isTextEditing && !suppressesTextFocusAcquisition"
            )
        )
        #expect(segmentSource.contains("if suppresses {"))
        #expect(segmentSource.contains("isTextFocused = false"))
    }

    @Test func waveformVADRunPopupDismissesFromScrimWithoutCancelButton() throws {
        let source = try sourceFile("Taption/UI/Release/WaveformVADRunPopupView.swift")
        let bodySource = try sourceSlice(source, from: "var body: some View", to: "private var header")

        #expect(bodySource.contains("PrimaryEditorPopupScrim("))
        #expect(bodySource.contains("onDismiss: onDismiss"))
        #expect(!source.contains("Text(\"Cancel\")"))
        #expect(!source.contains("Button(\"Cancel\""))
    }

    @Test func widgetLayoutHelpersHaveDedicatedOwner() throws {
        let hostSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Widgets.swift")
        let layoutSource = try sourceFile("Taption/UI/Release/EditorCanvasView+WidgetLayout.swift")

        for declaration in [
            "func widgetFrame(",
            "func keyboardLiftedWidgetSpecs(",
            "func keyboardEditingWidgetFrames(",
            "func usesLandscapeKeyboardEditingDensity(",
            "func waveformVerticalScale(",
            "func waveformWidgetFrame(",
            "func bottomMenuWidgetFrame(",
            "func transportLiftAdjustment(",
            "func timelinePlayheadBridge("
        ] {
            #expect(layoutSource.contains(declaration), "Missing layout owner declaration: \(declaration)")
            #expect(!hostSource.contains(declaration), "Widget host still owns layout declaration: \(declaration)")
        }

        #expect(layoutSource.contains("EditorWidgetLayoutBuilder.keyboardEditingFrames("))
        #expect(layoutSource.contains("TimelinePlayheadBridgeLayout.resolve("))
        #expect(layoutSource.contains("let viewportLayout = TimelineViewportLayout.make("))
        #expect(!layoutSource.contains("followsPlaybackCentered:"))
        #expect(hostSource.contains("let playheadBridge = timelinePlayheadBridge("))
        #expect(hostSource.contains("let waveformOverlayVerticalScale = waveformVerticalScale("))
    }

    @Test func keyboardShortcutCompositionHasDedicatedOwner() throws {
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let shortcutSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift"
        )

        for declaration in [
            "func updateTextInputNavigationClosures()",
            "var globalKeyboardShortcutOverlay: some View",
            "func deleteSelectedSubtitleForKeyboardShortcut()",
            "func editSelectedSubtitleForKeyboardShortcut()",
            "func adjustSegmentStart(",
            "func adjustSegmentEnd(",
            "func moveUpForKeyboardShortcut()",
            "func moveDownForKeyboardShortcut()",
            "var specialButtonActionHandlers: SpecialButtonActionHandlers"
        ] {
            #expect(shortcutSource.contains(declaration), "Missing shortcut owner declaration: \(declaration)")
            #expect(!canvasSource.contains(declaration), "Editor canvas still owns shortcut declaration: \(declaration)")
        }

        #expect(canvasSource.contains("let _ = updateTextInputNavigationClosures()"))
        #expect(canvasSource.contains("globalKeyboardShortcutOverlay"))
        #expect(shortcutSource.contains("GlobalKeyboardShortcutView("))
        #expect(shortcutSource.contains("onNLEClipCommand: handleNLEClipKeyboardCommand"))
        #expect(shortcutSource.contains("SpecialButtonActionDispatcher.dispatch("))
        #expect(shortcutSource.contains(".taptionSubtitleSliceShortcutRequested"))
        #expect(shortcutSource.contains(".taptionSubtitleUndoRequested"))
        #expect(shortcutSource.contains(".taptionSubtitleRedoRequested"))
        #expect(shortcutSource.contains(".taptionNLEClipKeyboardCommandRequested"))
        #expect(
            shortcutSource.contains(
                """
                if editorMode.isEditing {
                            handleEditingVerticalArrowForKeyboardShortcut(direction: .up)
                """
            )
        )
        #expect(
            shortcutSource.contains(
                """
                if editorMode.isEditing {
                            handleEditingVerticalArrowForKeyboardShortcut(direction: .down)
                """
            )
        )
        #expect(
            shortcutSource.contains("moveHardwareEditingCaretToBoundaryOutcome(")
        )
        #expect(
            shortcutSource.contains("includesGaps: true")
        )
        #expect(
            !shortcutSource.contains(
                "movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut"
            )
        )

        // Normal hardware arrows step to the current segment edge and then to
        // the adjacent segment's facing edge (including silence/empty gaps).
        #expect(shortcutSource.contains("KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget("))
        #expect(shortcutSource.contains("onSelectSubtitleWithPlayhead(target.segmentID, target.frame)"))
        #expect(!shortcutSource.contains("selectAdjacentSubtitle(direction:"))
        let selectionSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift"
        )
        #expect(selectionSource.contains("KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID("))
        let textViewSource = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineUITextView.swift"
        )
        #expect(textViewSource.contains("handleHardwareVerticalArrow(keyCode: key.keyCode, modifierFlags: key.modifierFlags)"))
        #expect(textViewSource.contains("allowsAdjacentRowNavigation"))
    }

    @Test func editorInteractionTraceSchemaHasDedicatedDiagnosticsOwner() throws {
        let actionSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let diagnosticsSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift"
        )

        for declaration in [
            "func logEditorInteractionSample(",
            "func logEditorInteractionTrace(",
            "func editorInteractionTraceFields("
        ] {
            #expect(diagnosticsSource.contains(declaration), "Missing diagnostics declaration: \(declaration)")
            #expect(!actionSource.contains(declaration), "Action owner still declares diagnostics: \(declaration)")
        }

        for contract in [
            #""trace_schema_version": .int(1)"#,
            #""input_editor_trace""#,
            #""keyboard_lifecycle_id""#,
            #""playback_editing_suspension_id""#,
            #""timeline_viewport_playback_center_locked""#,
            #""playhead_visual_state""#,
            #""selected_segment_present""#
        ] {
            #expect(diagnosticsSource.contains(contract), "Missing diagnostics contract: \(contract)")
        }
        #expect(actionSource.contains("logEditorInteractionTrace("))
    }

    @Test func playheadEditCommandsHaveDedicatedOwner() throws {
        let actionSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let commandSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+PlayheadEditCommands.swift"
        )

        for declaration in [
            "nonisolated enum NLEClipKeyboardEditPolicy",
            "var playheadSliceEnabled: Bool",
            "func performPlayheadSlice()",
            "func handleNLEClipKeyboardCommand(",
            "func trimSelectedNLEClipEdgeToPlayhead(",
            "func moveSelectedNLEClipByKeyboard(",
            "func nleClipID(spanningPlayhead",
            "func subtitleID(spanningPlayhead"
        ] {
            #expect(commandSource.contains(declaration), "Missing playhead command declaration: \(declaration)")
            #expect(!actionSource.contains(declaration), "General action owner still declares: \(declaration)")
        }

        for contract in [
            "EditorPlayheadSliceActionPolicy.resolve(",
            #"source: "transport_scissors""#,
            #"source: "hardware_keyboard_command_b""#,
            "NLEClipKeyboardEditPolicy.trimResolution(",
            "requestSelectedNLEClipAdjustment(",
            "NLEClipKeyboardEditPolicy.moveTargetIndex(",
            "onMoveNLEClip(selectedNLEClipID, targetIndex)"
        ] {
            #expect(commandSource.contains(contract), "Missing playhead command contract: \(contract)")
        }
    }

    @Test func temporaryWorkspaceUsageScanIsDeferredUntilSettingsPresentation() throws {
        let viewModelSource = try sourceFile("Taption/UI/Release/ContentViewModel.swift")
        let popupsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let mainMenuSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )
        let initSource = try sourceSlice(
            viewModelSource,
            from: "init(\n        previewMode: Bool = false",
            to: "let forcedRecentProjects = Self.forcedRecentProjectsFromEnvironment()"
        )
        let forcedSettingsSource = try sourceSlice(
            popupsSource,
            from: "func requestForcedEditorSettingsPopupIfNeeded",
            to: "func requestForcedSubtitleStylePopupIfNeeded"
        )
        let settingsButtonSource = try sourceSlice(
            mainMenuSource,
            from: "onSettings: {",
            to: "isVoiceEnabled:"
        )

        #expect(initSource.contains("self.temporaryWorkspaceUsage = .empty"))
        #expect(!initSource.contains("TaptionTemporaryWorkspace.usage()"))
        try expect("onRefreshTemporaryWorkspaceUsage()", before: "isEditorSettingsPopupPresented = true", in: forcedSettingsSource)
        try expect("onRefreshTemporaryWorkspaceUsage()", before: "isEditorSettingsPopupPresented = true", in: settingsButtonSource)
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        try EditorSourceContractReader.read(relativePath)
    }

    private func sourceSlice(_ source: String, from startToken: String, to endToken: String) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private func expect(_ earlier: String, before later: String, in source: String) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }
}
