import Foundation
import Testing

struct EditorCanvasPopupKeyboardCleanupSourceTests {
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
        let widgetsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Widgets.swift")

        #expect(widgetsSource.contains("onPrepareNonTextPopupPresentation: prepareNonTextPopupPresentation"))

        for token in [
            #"prepareNonTextPopupPresentation("video_frame_jump")"#,
            #"prepareNonTextPopupPresentation("video_info")"#,
            #"prepareNonTextPopupPresentation("editor_settings")"#,
            #"prepareNonTextPopupPresentation("subtitle_style")"#
        ] {
            #expect(popupsSource.contains(token), "Missing popup cleanup route: \(token)")
        }

        for token in [
            #"prepareNonTextPopupPresentation("stt_recognition")"#,
            #"prepareNonTextPopupPresentation("waveform_vad")"#,
            #"prepareNonTextPopupPresentation("editor_settings")"#,
            #"prepareNonTextPopupPresentation("subtitle_style")"#
        ] {
            #expect(widgetsSource.contains(token), "Missing bottom menu cleanup route: \(token)")
        }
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

    @Test func staleEditingCleanupNormalizesEditingModeOnlyWithoutActiveTextInput() throws {
        let source = try sourceFile("Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift")
        let body = try sourceSlice(
            source,
            from: "func releaseStaleTextEditingStateForNonTextInteractionIfNeeded",
            to: "func togglePlaybackFromNormalTimeline"
        )

        #expect(body.contains("guard !hasActiveTextEditingRegistrationForKeyboardPreservation else"))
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
        #expect(body.contains("textInputNavigationController.releaseTransientStateForNormalTimelineNavigation("))
        #expect(body.contains("cancelDeferredSubtitleEditTextFocus()"))
        #expect(body.contains("subtitleEditTextFocusTargetID = nil"))
        #expect(body.contains("editorMode = .normal(selectedID: previousSelectedID)"))
        #expect(body.contains(#"action: "stale_text_editing_state_reset""#))
        #expect(body.contains(#""cleared_subtitle_edit_focus_target": .bool(true)"#))
    }

    @Test func rapidBoundaryJumpArmsKeyboardNavigationAndCoalescesEditingTargetSync() throws {
        // ipad-boundary-jump-rapid-keyboard-loss: while editing, a << / >> jump
        // must arm the keyboard navigation interaction (so a late will-hide stays
        // preserved) and coalesce the editing-target focus transfer through the
        // debounced task (so a rapid burst does not thrash the text view and drop
        // the keyboard). Explicit-hide/edit-exit cleanup must cancel that task.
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
        #expect(body.contains("scheduleBoundaryJumpEditingTargetSync(at: targetFrame)"))
        #expect(source.contains("func scheduleBoundaryJumpEditingTargetSync(at frame: Int)"))
        #expect(source.contains("pendingBoundaryJumpEditingSyncTask?.cancel()"))

        // The will-hide classifier must keep the keyboard for a grace window after
        // boundary-jump activity, since the OS will-hide for a rapid burst arrives
        // after the shorter-lived focus/retention shields have expired.
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        #expect(canvasSource.contains("hasRecentBoundaryJumpKeyboardPreservation(maximumAge:"))
        #expect(canvasSource.contains("|| hasRecentBoundaryJumpPreservation"))

        let cleanupSource = try sourceFile("Taption/UX/Release/SubtitleEditModeCoordinator.swift")
        let cleanupBody = try sourceSlice(
            cleanupSource,
            from: "func cancelDeferredSubtitleEditTextFocus()",
            to: "func cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()"
        )
        #expect(cleanupBody.contains("pendingBoundaryJumpEditingSyncTask?.cancel()"))
    }

    @Test func mainBoundaryTransportStaysYellowAndDoesNotRouteThroughSelectedClip() throws {
        let footerSource = try sourceFile("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let footerBody = try sourceSlice(
            footerSource,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        let yellowToken = "accentColor: NLEClipStripVisualStyle.selectedClipBoxStroke"
        #expect(footerBody.components(separatedBy: yellowToken).count - 1 == 2)
        #expect(!footerBody.contains("accentColor: isClipEditTargetActive"))

        let landscapeSource = try sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        let jumpBody = try sourceSlice(
            landscapeSource,
            from: "func handleEditingPlaybackBoundaryJump",
            to: "private func scheduleBoundaryJumpEditingTargetSync"
        )
        #expect(jumpBody.contains("landscapeEditingPlaybackBoundaryTargetFrame"))
        #expect(jumpBody.contains("action()"))
        #expect(!jumpBody.contains("onJumpToSelectedClipEdge"))
        #expect(!jumpBody.contains("selectedClipTransportJumpEdgeTarget"))
    }

    @Test func playbackStopAndFinishedScrubsReleaseStaleEditingBeforeFocusReacquisition() throws {
        let keyboardSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let navigationSource = try sourceFile("Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift")
        let playbackBody = try sourceSlice(
            keyboardSource,
            from: "func handlePlaybackStateChangedForTimelineTextFocus",
            to: "func activeTextEditingTransferTargetID"
        )
        let globalScrubBody = try sourceSlice(
            navigationSource,
            from: "self.suppressTimelineInlineTextFocusDuringUserNavigation = false",
            to: "func scrubTrackpadPlayheadTimelineNavigation"
        )
        let trackpadScrubBody = try sourceSlice(
            navigationSource,
            from: "func scrubTrackpadPlayheadTimelineNavigation",
            to: "private func logTimelineVisibleFollowSample"
        )

        try expect(
            "releaseStaleTextEditingStateForNonTextInteractionIfNeeded(",
            before: "prepareFastNavigationFocusAcquisition",
            in: playbackBody
        )
        try expect(
            "releaseStaleTextEditingStateForNonTextInteractionIfNeeded(",
            before: #"self.synchronizeTimelineEditingTargetAfterPlayheadScrub(source: "global_canvas")"#,
            in: globalScrubBody
        )
        try expect(
            "releaseStaleTextEditingStateForNonTextInteractionIfNeeded(",
            before: #"self.synchronizeTimelineEditingTargetAfterPlayheadScrub(source: "timeline_trackpad")"#,
            in: trackpadScrubBody
        )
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
            "!NLEDragSkimmingPolicy.allowsVADSnapping(for: .globalCanvasDrag)",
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
            before: #"self.synchronizeTimelineEditingTargetAfterPlayheadScrub(source: "global_canvas")"#,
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
        #expect(afterSelection.contains("onSelectSubtitleWithPlayhead(segmentID, nil)"))
        #expect(afterSelection.contains("onSelectSubtitle(segmentID)"))
        #expect(afterSelection.contains("suppressTimelineInlineTextFocusDuringUserNavigation = false"))
        try expect(
            "suppressTimelineInlineTextFocusDuringUserNavigation = false",
            before: "editorMode = mode",
            in: body
        )
    }

    @Test func timelineContextUsesActiveEditingTargetAsPersistentFocusFallback() throws {
        let factorySource = try sourceFile("Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift")
        let widgetsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Widgets.swift")

        for source in [factorySource, widgetsSource] {
            #expect(source.contains("KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID("))
            #expect(source.contains("explicitFocusTargetID: subtitleEditTextFocusTargetID"))
            #expect(source.contains("editingSubtitleID: editingTimelineSubtitleID"))
            #expect(source.contains("focusedEditingSubtitleID: focusedTimelineSubtitleID"))
            #expect(source.contains("hasPendingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide"))
            #expect(source.contains("hasFocusedTextInputRegistration: textInputNavigationController.hasFocusedTextInputRegistration"))
        }
    }

    @Test func subtitleEditorRowsDoNotGateKeyboardAcquisitionOnForceFocusOnly() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")

        #expect(source.contains("allowsFocusAcquisition: isEditingText && !shouldSuppressTextFocus"))
        #expect(!source.contains("allowsFocusAcquisition: forceTextFocus && !shouldSuppressTextFocus"))
    }

    @Test func waveformVADRunPopupDismissesFromScrimWithoutCancelButton() throws {
        let source = try sourceFile("Taption/UI/Release/WaveformVADRunPopupView.swift")
        let bodySource = try sourceSlice(source, from: "var body: some View", to: "private var header")

        #expect(bodySource.contains(".onTapGesture(perform: onDismiss)"))
        #expect(!source.contains("Text(\"Cancel\")"))
        #expect(!source.contains("Button(\"Cancel\""))
    }

    @Test func temporaryWorkspaceUsageScanIsDeferredUntilSettingsPresentation() throws {
        let viewModelSource = try sourceFile("Taption/UI/Release/ContentViewModel.swift")
        let popupsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let widgetsSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Widgets.swift")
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
        let waveformVADAdvancedSource = try sourceSlice(
            popupsSource,
            from: "onOpenAdvanced: { settings in",
            to: "onDismiss:"
        )
        let settingsButtonSource = try sourceSlice(
            widgetsSource,
            from: "onSettings: {",
            to: "isVoiceEnabled:"
        )

        #expect(initSource.contains("self.temporaryWorkspaceUsage = .empty"))
        #expect(!initSource.contains("TaptionTemporaryWorkspace.usage()"))
        try expect("onRefreshTemporaryWorkspaceUsage()", before: "isEditorSettingsPopupPresented = true", in: forcedSettingsSource)
        try expect("onRefreshTemporaryWorkspaceUsage()", before: "isEditorSettingsPopupPresented = true", in: waveformVADAdvancedSource)
        try expect("onRefreshTemporaryWorkspaceUsage()", before: "isEditorSettingsPopupPresented = true", in: settingsButtonSource)
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: sourceURL, encoding: .utf8)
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
