import CoreGraphics
import SwiftUI

extension EditorCanvasView {
    func timelinePresentationContext(
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        showsEmbeddedTouchControls: Bool
    ) -> TimelinePresentationContext {
        let preservesTimelineTextEditing = editingTimelineSubtitleID != nil
        let preservesSoftwareKeyboardForEditing =
            layoutKeyboardHeight > 80 && isEditingOrRetainingKeyboard(editorUIMode: editorUIMode)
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
            explicitFocusTargetID: subtitleEditTextFocusTargetID,
            editingSubtitleID: editingTimelineSubtitleID ?? editingSubtitleEditorID,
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
            isBetaMode: ProductSurfaceGatingPolicy.exposesBetaTools(surfaceMode),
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
            isSoftwareKeyboardVisibleDuringEditing: layoutKeyboardHeight > 80 && hasKeyboardNavigationContext,
            keyboardNavigationMode: hasKeyboardNavigationContext ? resolvedKeyboardNavigationMode : nil,
            portraitSpecialControlColumnBottomExtension: portraitSpecialControlColumnBottomExtension,
            showsEmbeddedTouchControls: showsEmbeddedTouchControls,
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

    func timelineInteractionCallbacks() -> TimelineInteractionCallbacks {
        TimelineInteractionCallbacks(
            onTouchSelectSubtitleSegment: touchSelectTimelineSubtitleSegment,
            onSelectSubtitleSegment: selectTimelineSubtitleSegment,
            onDismissEditingTouch: dismissActiveSubtitleEditor,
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
            onMoveSelectedNLEClip: onMoveSelectedNLEClip,
            onAdjustSelectedNLEClip: requestSelectedNLEClipAdjustment,
            onCloseSelectedNLEClipPreviousGap: onCloseSelectedNLEClipPreviousGap,
            onRequestNLEClipMergeProposal: requestSelectedNLEClipMergeProposal,
            onDeleteNLEClipCutBoundary: { frame in
                let toleranceFrames = max(6, Int((videoState.normalizedFPS * 0.75).rounded()))
                _ = onJoinNLEClipBoundaryNearPlayhead(frame, toleranceFrames, "clip_strip_seam")
            },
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
                commitAndExitSubtitleEditing(source: "return_key_timeline")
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
            onPlayheadSnapChanged: onPlayheadSnapChanged
        )
    }
}
