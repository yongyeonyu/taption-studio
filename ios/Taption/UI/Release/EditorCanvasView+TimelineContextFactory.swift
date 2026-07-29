import CoreGraphics
import SwiftUI

nonisolated enum EditorTimelineSurfaceRoute: Equatable, Sendable {
    case embeddedWidget
    case landscapeEditing

    var showsEmbeddedTouchControls: Bool {
        self == .embeddedWidget
    }

    var includesRetainedSoftwareKeyboardContext: Bool {
        self == .landscapeEditing
    }

    var commitsActiveEditingSessionOnDismiss: Bool {
        self == .embeddedWidget
    }

    var returnCommitSource: String {
        switch self {
        case .embeddedWidget:
            return "return_key_embedded_timeline"
        case .landscapeEditing:
            return "return_key_timeline"
        }
    }
}

extension EditorCanvasView {
    func timelinePresentationContext(
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        route: EditorTimelineSurfaceRoute
    ) -> TimelinePresentationContext {
        let preservesTimelineTextEditing = editingTimelineSubtitleID != nil
        let preservesSoftwareKeyboardForEditing =
            route.includesRetainedSoftwareKeyboardContext
            && isLayoutSoftwareKeyboardPresented
            && isEditingOrRetainingKeyboard(editorUIMode: editorUIMode)
        let resolvedKeyboardNavigationMode = activeKeyboardNavigationMode
            ?? textInputNavigationController.activeMode
            ?? (editingTimelineSubtitleID != nil ? .timeline : nil)
            ?? (editingSubtitleEditorID != nil ? .subtitleEditor : nil)
            ?? (preservesSoftwareKeyboardForEditing ? .timeline : nil)
        let hasKeyboardNavigationContext = resolvedKeyboardNavigationMode != nil
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
            || preservesSoftwareKeyboardForEditing
        let surfaceMode = internalBuildConfiguration?.productSurfaceMode ?? .release
        let subtitleSegmentsSurfaceWidth = widgetFrame(
            for: .subtitleSegments,
            from: renderedSpecs,
            topReservedHeight: topReservedHeight
        )?.width ?? .greatestFiniteMagnitude
        let policyPortraitIntegratedEditMode = KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
            padLandscapeLayoutIsActive: padLandscapeLayout != nil,
            containerHeight: containerHeight,
            subtitleSegmentsSurfaceWidth: subtitleSegmentsSurfaceWidth,
            keyboardHeight: layoutKeyboardHeight,
            preservesTimelineTextEditing: preservesTimelineTextEditing
        )
        let isPortraitIntegratedEditMode = editorUIMode == .portraitEditing
            || (editorUIMode == nil && policyPortraitIntegratedEditMode)
        let portraitSpecialControlColumnBottomExtension = TimelineSpecialControlColumnExtensionPolicy.bottomExtensionToKeyboardTop(
            isPortraitIntegratedEditMode: isPortraitIntegratedEditMode,
            subtitleSegmentsFrame: widgetFrame(
                for: .subtitleSegments,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            ),
            bottomMenuFrame: widgetFrame(
                for: .bottomMenu,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )
        )

        let suppressesInlineTextFocusAcquisition = suppressTimelineInlineTextFocusDuringUserNavigation
            || isPlaying
            || editingSubtitleEditorID != nil
        let focusedTimelineSubtitleID = KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
            explicitFocusTargetID: editingTimelineSubtitleID == nil
                ? nil
                : subtitleEditTextFocusTargetID,
            editingSubtitleID: editingTimelineSubtitleID,
            suppressesFocusAcquisition: suppressesInlineTextFocusAcquisition,
            hasPendingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide,
            hasFocusedTextInputRegistration: textInputNavigationController.hasFocusedTextInputRegistration
        )

        return TimelinePresentationContext(
            subtitles: timelineSubtitles,
            subtitlesRevision: subtitleSourceRevision,
            videoState: videoState,
            playTimePublisher: playTimePublisher,
            timelineTotalFrames: timelineTotalFrames,
            isVideoLoaded: isVideoLoaded,
            isPremiumActive: isPremiumActive,
            isBetaMode: surfaceMode == .beta,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            unsavedSubtitleChanges: unsavedSubtitleChanges,
            selectionFocusToken: timelineSelectionFocusToken,
            selectionFollowBehavior: timelineSelectionFollowBehavior,
            navigationFocusFrame: timelineNavigationFocusFrame,
            isPlaying: isPlaying,
            playbackClockIsPlaying: playbackClockIsPlaying,
            isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
            editingSubtitleID: editingTimelineSubtitleID ?? editingSubtitleEditorID,
            focusedEditingSubtitleID: focusedTimelineSubtitleID,
            editorUIMode: editorUIMode,
            keepsTouchWidgetVisibleDuringEditing: isPortraitIntegratedEditMode,
            // Owner 667: derived from the resolved UI mode, not re-measured, so
            // `layout_mode == landscape_keyboard_editing` can never be logged
            // (or rendered) alongside `is_keyboard_visible_during_editing == false`.
            isSoftwareKeyboardVisibleDuringEditing: EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: editorUIMode,
                isSoftwareKeyboardPresented: isLayoutSoftwareKeyboardPresented,
                hasKeyboardNavigationContext: hasKeyboardNavigationContext
            ),
            keyboardNavigationMode: hasKeyboardNavigationContext ? resolvedKeyboardNavigationMode : nil,
            portraitSpecialControlColumnBottomExtension: portraitSpecialControlColumnBottomExtension,
            showsEmbeddedTouchControls: route.showsEmbeddedTouchControls,
            splitPreview: pendingSubtitleSplitDraft?.preview,
            subtitleSplitDraft: pendingSubtitleSplitDraft,
            silencePlayheadAddDraft: pendingSilencePlayheadAddDraft,
            subtitleMergeProposal: pendingSubtitleMergeProposal,
            subtitleSelectionActionState: pendingSubtitleSelectionAction,
            nleClipMergeProposal: pendingNLEClipMergeProposal,
            subtitleSelectionMoveState: activeSubtitleSelectionMove,
            playheadVisualState: currentPlayheadVisualState,
            showsPlayheadLine: !isPlayheadSliceDragActive,
            trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
            sliceEditTarget: timelineSliceEditTarget,
            voiceScriptState: voiceScriptState,
            speechRanges: waveformSpeechRanges,
            cutBoundaryCandidates: timelineCutBoundaryCandidates,
            nleTimelineClips: nleTimelineClips,
            selectedNLEClipID: selectedNLEClipID,
            isPlayheadSnapped: isPlayheadSnapped,
            forceTrackpadPlayheadMovementMode: KeyboardConfig.shared.forcePlayheadMovementLock,
            isVoiceInputPanelVisible: isVoiceInputPanelVisible,
            isVoiceInputBoundaryPanelVisible: isVoiceInputBoundaryPanelVisible,
            voiceInputBoundaryDraft: voiceInputBoundaryDraft,
            voiceInputMenuState: voiceInputMenuState,
            voiceInputLiveVADSessionState: voiceInputLiveVADSessionState,
            voiceInputSpeechSessionState: voiceInputSpeechSessionState,
            keyboardNavigationController: textInputNavigationController,
            suppressesInlineTextFocusAcquisition: suppressesInlineTextFocusAcquisition,
            zoomState: timelineInteraction.zoomStateBinding,
            viewportState: timelineInteraction.viewportStateBinding,
            timelineMarkers: timelineMarkers
        )
    }

    func timelineInteractionCallbacks(
        route: EditorTimelineSurfaceRoute
    ) -> TimelineInteractionCallbacks {
        TimelineInteractionCallbacks(
            onTouchSelectSubtitleSegment: touchSelectTimelineSubtitleSegment,
            onSelectSubtitleSegment: selectTimelineSubtitleSegment,
            onDismissEditingTouch: {
                guard route.commitsActiveEditingSessionOnDismiss,
                      editorMode.activeEditingSession != nil else {
                    dismissActiveSubtitleEditor()
                    return
                }
                commitAndExitSubtitleEditing(source: "editing_dismiss_touch")
            },
            onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
            onRequestSilencePlayheadAdd: requestSilencePlayheadAdd,
            onBeginSubtitleTextEditing: beginTimelineSubtitleTextEditing,
            onEditSubtitleText: onEditSubtitleText,
            onTimelineTextFocusChanged: handleTimelineTextFocusChanged,
            onRequestSubtitleSplit: requestSubtitleSplit,
            onCancelSubtitleSplit: cancelSubtitleSplitPopup,
            onSubtitleSplitCursorChanged: updateSubtitleSplitCursor,
            onConfirmSubtitleSplit: confirmSubtitleSplit,
            onCancelSilencePlayheadAdd: cancelSilencePlayheadAddPopup,
            onConfirmSilencePlayheadAdd: confirmSilencePlayheadAdd,
            onCancelSubtitleMergeProposal: cancelSubtitleMergeProposalPopup,
            onConfirmSubtitleMerge: confirmSubtitleMergeProposal,
            onConfirmSubtitleOverwrite: confirmSubtitleOverwriteProposal,
            onConfirmDeleteSubtitleMergeProposal: confirmDeleteSubtitleMergeProposal,
            onCancelSubtitleSelectionAction: cancelSubtitleSelectionActionPopup,
            onConfirmSubtitleSelectionMerge: confirmSubtitleSelectionMerge,
            onConfirmSubtitleSelectionOverwrite: confirmSubtitleSelectionOverwrite,
            onConfirmDeleteSubtitleSelection: confirmDeleteSubtitleSelection,
            onRequestSubtitleSelectionActionFromDrag: requestSubtitleSelectionAction,
            onBeginSubtitleBoundaryDrag: beginSubtitleBoundaryDragFromTimeline,
            onFinishSubtitleBoundaryDrag: finishSubtitleBoundaryDragFromTimeline,
            onCancelSubtitleBoundaryDrag: cancelSubtitleBoundaryDragFromTimeline,
            onRequestSubtitleMergeProposal: requestSubtitleMergeProposal,
            onCancelSubtitleSelectionMove: cancelSubtitleSelectionMove,
            onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
            onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
            onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
            onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
            onAssignNextSpeaker: { segmentID in
                onAssignNextSpeaker(segmentID, nil, nil)
            },
            onJumpToTimelineMarker: { marker in
                scrubGlobalCanvasTimelineNavigation(
                    toFrame: marker.frame,
                    finished: true
                )
            },
            onScrubToFrame: scrubGlobalCanvasTimelineNavigation,
            onTogglePlaybackNormal: { togglePlaybackFromNormalTimeline() },
            onTogglePlaybackEditing: togglePlaybackFromSubtitleEditingTimeline,
            onToggleSelectedSubtitleLoopPlayback: onToggleSelectedSubtitleLoopPlayback,
            onSelectPreviousVoiceScriptSegment: onSelectPreviousVoiceScriptSegment,
            onSelectNextVoiceScriptSegment: onSelectNextVoiceScriptSegment,
            onRestartVoiceScriptRecording: {
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.speechRecognition)
                    return
                }
                onRestartVoiceScriptRecording()
            },
            onToggleVoiceScriptRecording: {
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.speechRecognition)
                    return
                }
                onToggleVoiceScriptRecording()
            },
            onFocusViewportCenterFrame: scrubGlobalCanvasTimelineNavigation,
            onTrackpadTouchShouldDismissEditing: endInlineTextEditingForTouchWidgetTouch,
            // Owner (07-18, KEYBOARD_INPUT_SCENES.md): double-tap
            // editing entry retired — pencil button / F2 only.
            onTrackpadDoubleTap: { _ in },
            onTrackpadTwoFingerSliceTriggered: requestTrackpadTwoFingerSlice,
            onTrackpadTwoFingerTapTriggered: requestTrackpadTabTiming,
            onTrackpadTwoFingerSliceVisualOffsetChanged: updateTrackpadSliceVisualOffset,
            onTrackpadPlayheadScrubToFrame: scrubTrackpadPlayheadTimelineNavigation,
            onSelectNLEClip: onSelectNLEClip,
            onMoveNLEClip: onMoveNLEClip,
            onAdjustSelectedNLEClip: requestSelectedNLEClipAdjustment,
            onCloseSelectedNLEClipPreviousGap: onCloseSelectedNLEClipPreviousGap,
            onRequestNLEClipMergeProposal: requestSelectedNLEClipMergeProposal,
            onDeleteNLEClipCutBoundary: { deleteNLEClipCutBoundary(atSeamFrame: $0) },
            onTrackpadPlayheadMovementModeChanged: { isPlayheadMovementVisualActive = $0 },
            onUserNavigationStarted: handleTimelineUserNavigationStarted,
            onTimelineInteractionAnchorFrame: onTimelineInteractionAnchorFrame,
            onKeyboardNavigationTouchBegan: beginKeyboardNavigationInteraction,
            onKeyboardNavigationTouchEnded: endKeyboardNavigationInteraction,
            onKeyboardNavigationEnter: pressKeyboardNavigationEnter,
            onKeyboardNavigationMoveUp: moveKeyboardNavigationUp,
            onKeyboardNavigationMoveDown: moveKeyboardNavigationDown,
            onKeyboardNavigationMoveLeft: moveKeyboardNavigationLeft,
            onKeyboardNavigationMoveRight: moveKeyboardNavigationRight,
            onKeyboardEscapePressed: handleKeyboardEscapePressed,
            onKeyboardReturnCommit: {
                commitAndExitSubtitleEditing(source: route.returnCommitSource)
            },
            onTogglePortraitKeyboardPosition: {
                onApplyEditorInterfaceSettings(editorInterfaceSettings.toggledPortraitKeyboardPosition())
            },
            onOpenVideoFromVoicePanel: openVideoFromVoicePanel,
            onMarkVoiceInputBoundaryStart: markVoiceInputBoundaryStart,
            onStartVoiceInputLiveVADPanel: presentVoiceInputLiveVADPanel,
            onStartVoiceInputLiveVADCapture: onStartVoiceInputLiveVADSession,
            onStopVoiceInputLiveVADCapture: onStopVoiceInputLiveVADSession,
            onStartVoiceScriptAuthoringFromPanel: startVoiceScriptAuthoringFromVoicePanel,
            onCreateTemporaryVoiceInputSegment: createTemporaryVoiceInputSegment,
            onStartVoiceInputSpeechSession: onStartVoiceInputSpeechSession,
            onStopVoiceInputSpeechSession: onStopVoiceInputSpeechSession,
            onConfirmVoiceInputSpeechSession: onConfirmVoiceInputSpeechSession,
            onCancelVoiceInputPanels: cancelVoiceInputPanels,
            onPlayheadSnapChanged: onPlayheadSnapChanged,
            onCommitTrackpadToolColumnSide: { side in
                onApplyEditorInterfaceSettings(
                    editorInterfaceSettings.updatingTrackpadToolColumnSide(side)
                )
            }
        )
    }
}
