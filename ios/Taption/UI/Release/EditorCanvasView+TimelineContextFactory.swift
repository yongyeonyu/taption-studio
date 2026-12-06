import CoreGraphics
import SwiftUI
import TaptionCoreEngine
import UIKit

nonisolated enum EditorTimelineSurfaceRoute: Equatable, Sendable {
    case embeddedWidget
    case landscapeEditing

    var showsEmbeddedTouchControls: Bool {
        self == .embeddedWidget
    }

    var includesRetainedSoftwareKeyboardContext: Bool {
        self == .landscapeEditing
    }

    /// The caret host follows the surface that is actually mounted, never the
    /// keyboard-height-derived UI mode. During the keyboard rise animation the
    /// UI mode can cross its presentation threshold while the embedded
    /// timeline is still being replaced; deriving ownership from that value
    /// makes the text view resign and reacquire in opposite hosts.
    var hostsEditModeSubtitleOverlayEditor: Bool {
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
    var timelineMagneticCutBoundaryCandidates: TimelineCutBoundaryCandidateStore {
        NLEClipTransitionSnapCandidateProjection.store(
            base: timelineCutBoundaryCandidates,
            clips: nleTimelineClips,
            transitions: nleClipTransitions,
            projection: nleClipTransitionProjection
        )
    }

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
        // The live editing session is authoritative. A responder registration
        // can survive a SwiftUI remount for one turn, so it must never select
        // the other text-input surface while a current session already exists.
        let resolvedKeyboardNavigationMode = (editingSubtitleEditorID != nil ? .subtitleEditor : nil)
            ?? (editingTimelineSubtitleID != nil ? .timeline : nil)
            ?? activeKeyboardNavigationMode
            ?? textInputNavigationController.activeMode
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
            preservesTimelineTextEditing: preservesTimelineTextEditing,
            // Hardware-keyboard iPad editing keeps the normal geometry, but it
            // still has a live edit session. Keep the portrait touch widget,
            // focused text target, and accessibility route bound to that
            // session instead of waiting for a software-keyboard height that
            // will correctly remain zero.
            allowsHardwareKeyboardEditing:
                UIDevice.current.userInterfaceIdiom == .pad
                && isHardwareKeyboardActiveForInputRouting
        )
        let isPortraitIntegratedEditMode = editorUIMode == .portraitEditing
            || policyPortraitIntegratedEditMode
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
            subtitleStyleSettings: effectiveSubtitleStyleSettings,
            subtitlesRevision: subtitleSourceRevision,
            canonicalSubtitlesRevision: canonicalSubtitleSourceRevision,
            hasTransientSubtitlePresentation:
                hasTransientSubtitlePresentation,
            videoState: videoState,
            playTimePublisher: playTimePublisher,
            committedSubtitlePresentationCoordinator:
                committedSubtitlePresentationCoordinator,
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
            canUndoSubtitleEdit: canUndoSubtitleEdit,
            subtitleUndoCount: subtitleUndoCount,
            canRedoSubtitleEdit: canRedoSubtitleEdit,
            subtitleRedoCount: subtitleRedoCount,
            editingSubtitleID: editingTimelineSubtitleID ?? editingSubtitleEditorID,
            focusedEditingSubtitleID: focusedTimelineSubtitleID,
            editorUIMode: editorUIMode,
            editorModeTransitionGeneration:
                editorModeTransitionStore.transitionGeneration,
            hostsEditModeSubtitleOverlayEditor: route.hostsEditModeSubtitleOverlayEditor,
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
            cutBoundaryCandidates: timelineMagneticCutBoundaryCandidates,
            nleTimelineClips: nleTimelineClips,
            timelineFillerState:
                subtitleTimingPreviewFillerState ?? .empty,
            nleClipTransitions: nleClipTransitions,
            nleClipTransitionProjection: nleClipTransitionProjection,
            selectedNLEClipTransitionPair: selectedNLEClipTransitionPair,
            clipReorderModePresentation: clipReorderModePresentation,
            trackpadSegmentBoundaryIndex: trackpadSegmentBoundaryIndex,
            selectedNLEClipID: selectedNLEClipID,
            isPlayheadSnapped: isPlayheadSnapped,
            // A split draft temporarily makes the touch widget a dedicated
            // divider scrubber. Enter that mode on touch-down instead of
            // waiting for the ordinary pan/hold arbitration; otherwise a
            // short physical drag can end before the split playhead ever
            // receives a frame.
            forceTrackpadPlayheadMovementMode:
                pendingSubtitleSplitDraft != nil
                || KeyboardConfig.shared.forcePlayheadMovementLock,
            homeRecentTrackpadState: homeRecentTrackpadState,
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
                if route.commitsActiveEditingSessionOnDismiss,
                   editorMode.activeEditingSession != nil {
                    commitSubtitleEditingDraftPreservingSession(
                        source: "editing_dismiss_touch"
                    )
                }
            },
            onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
            onBeginSubtitleTextEditing: beginTimelineSubtitleTextEditing,
            onEditSubtitleText: onEditSubtitleText,
            onTimelineTextFocusChanged: handleTimelineTextFocusChanged,
            onCancelSubtitleSplit: cancelSubtitleSplitPopup,
            onCancelSilencePlayheadAdd: cancelSilencePlayheadAddPopup,
            onCancelSubtitleSelectionAction: cancelSubtitleSelectionActionPopup,
            onRequestSubtitleSelectionActionFromDrag: requestSubtitleSelectionAction,
            onBeginSubtitleBoundaryDrag: beginSubtitleBoundaryDragFromTimeline,
            onFinishSubtitleBoundaryDrag: finishSubtitleBoundaryDragFromTimeline,
            onCancelSubtitleBoundaryDrag: cancelSubtitleBoundaryDragFromTimeline,
            onRequestSubtitleMergeProposal: requestSubtitleMergeProposal,
            onApplySubtitleSegmentUXCommitPlan:
                applySubtitleSegmentUXCommitPlanFromTimeline,
            onCancelSubtitleSelectionMove: cancelSubtitleSelectionMove,
            onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
            onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
            onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
            onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
            onCancelSubtitleSegmentMove: onCancelSubtitleSegmentMove,
            onJumpToTimelineMarker: { marker in
                scrubGlobalCanvasTimelineNavigation(
                    toFrame: marker.frame,
                    finished: true
                )
            },
            onScrubToFrame: scrubGlobalCanvasTimelineNavigation,
            onCommitSubtitleMoveToFrame:
                commitSubtitleMoveTimelineNavigation,
            onTogglePlaybackNormal: { togglePlaybackFromNormalTimeline() },
            onTogglePlaybackEditing: togglePlaybackFromSubtitleEditingTimeline,
            onToggleSelectedSubtitleLoopPlayback: onToggleSelectedSubtitleLoopPlayback,
            onEditSpeakerAvatar: { segmentID, lineIndex, choice, scope in
                onEditSpeakerAvatar(segmentID, lineIndex, choice, scope)
            },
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
            // Owner (슬라이스 모드): one tap = 취소. Routed through the same
            // presentation-scoped gate that owns the split-handle drag, so the
            // pad's tap meaning cannot drift from the dialog's presentation.
            onTrackpadSingleTap: {
                guard SubtitleSplitTrackpadHandleRoutingPolicy.routesTapToSplitCancel(
                    isSplitDialogPresented: pendingSubtitleSplitDraft != nil
                ) else {
                    return
                }
                cancelSubtitleSplitPopup()
            },
            // A held double-tap tail is consumed by fast search before this
            // terminal callback. Split confirmation keeps priority; an
            // ordinary completed pair runs the exact transport-I action.
            onTrackpadDoubleTap: { _ in
                if SubtitleSplitTrackpadHandleRoutingPolicy.routesDoubleTapToSplitConfirm(
                    isSplitDialogPresented: pendingSubtitleSplitDraft != nil
                ) {
                    confirmPendingSubtitleSplitFromKeyboard()
                    return
                }
                requestTrackpadTabTiming(source: "trackpad_one_finger_double_tap")
            },
            onTrackpadTwoFingerSliceTriggered: requestTrackpadTwoFingerSlice,
            onTrackpadTwoFingerTapTriggered:
                requestTrackpadNearestSubtitleBoundaryAlignment,
            onOpenMarkerMemo: presentPlayheadKnobActionPopup,
            onTrackpadHistoryAction: { action in
                switch action {
                case .undo:
                    return onUndoSubtitleEdit()
                case .redo:
                    return onRedoSubtitleEdit()
                }
            },
            onTrackpadTwoFingerSliceVisualOffsetChanged: updateTrackpadSliceVisualOffset,
            onTrackpadPlayheadScrubToFrame: { frame, finished, inputSource in
                scrubTrackpadPlayheadTimelineNavigation(
                    toFrame: frame,
                    finished: finished,
                    inputSource: inputSource
                )
            },
            onSubtitleSplitDividerScrubToFrame: { frame, finished in
                _ = scrubSubtitleSplitDraftPlayhead(
                    toFrame: frame,
                    finished: finished
                )
            },
            onSubtitleSplitHandleCursorScrub: updateSubtitleSplitCursorFromTrackpad,
            onHomeRecentHighlightScrub: moveHomeRecentHighlight(toIndex:),
            onHomeRecentOpenHighlighted: openHighlightedHomeRecentProject,
            onSelectNLEClip: { clipID in
                selectedNLEClipTransitionPair = nil
                onSelectNLEClip(clipID)
            },
            onMoveNLEClip: onMoveNLEClip,
            onAdjustSelectedNLEClip: requestSelectedNLEClipAdjustment,
            onClipTrimLivePreviewEvent: onClipTrimLivePreviewEvent,
            onRequestNLEClipMergeProposal: requestSelectedNLEClipMergeProposal,
            onDeleteNLEClipCutBoundary: { deleteNLEClipCutBoundary(atSeamFrame: $0) },
            onTrackpadPlayheadMovementModeChanged: { isPlayheadMovementVisualActive = $0 },
            onUserNavigationStarted: handleTimelineUserNavigationStarted,
            onTimelineInteractionAnchorFrame: onTimelineInteractionAnchorFrame,
            onKeyboardNavigationTouchBegan: beginKeyboardNavigationInteraction,
            onKeyboardNavigationTouchEnded: endKeyboardNavigationInteraction,
            onKeyboardNavigationMoveUp: moveKeyboardNavigationUp,
            onKeyboardNavigationMoveDown: moveKeyboardNavigationDown,
            onKeyboardNavigationMoveLeft: moveKeyboardNavigationLeft,
            onKeyboardNavigationMoveRight: moveKeyboardNavigationRight,
            onKeyboardEscapePressed: handleKeyboardEscapePressed,
            onKeyboardReturnCommit: {
                commitAndExitSubtitleEditing(
                    trigger: .hardwareReturn,
                    source: route.returnCommitSource
                )
            },
            onConfirmVoiceInputSpeechSession: onConfirmVoiceInputSpeechSession,
            onPlayheadSnapChanged: onPlayheadSnapChanged,
            onCommitTrackpadToolColumnSide: { side in
                onApplyEditorInterfaceSettings(
                    editorInterfaceSettings.updatingTrackpadToolColumnSide(side)
                )
            },
            onBeginNLEClipReorderMode: onBeginNLEClipReorderMode,
            onEditSelectedNLEClipTransition: {
                guard let selectedNLEClipTransitionPair else { return }
                onEditNLEClipTransition(selectedNLEClipTransitionPair)
            },
            onSelectNLEClipReorderThumbnail: onSelectNLEClipReorderThumbnail,
            onMoveNLEClipReorderThumbnail: onMoveNLEClipReorderThumbnail,
            onEndNLEClipReorderThumbnailDrag: onEndNLEClipReorderThumbnailDrag,
            onResetNLEClipReorderMode: onResetNLEClipReorderMode,
            onDeleteSelectedNLEClipInReorderMode: onDeleteSelectedNLEClipInReorderMode,
            onCancelNLEClipReorderMode: onCancelNLEClipReorderMode,
            onConfirmNLEClipReorderMode: onConfirmNLEClipReorderMode,
            onBeginNLEClipInPlaceReorder: onBeginNLEClipInPlaceReorder,
            onMoveNLEClipInPlaceReorder: onMoveNLEClipInPlaceReorder,
            onEndNLEClipInPlaceReorder: onEndNLEClipInPlaceReorder
        )
    }

    // MARK: - Home recent-project touch-widget routing (owner screenshot)

    /// The Home 최근 프로젝트 card is on screen exactly when the editor sits on
    /// Home with recorded projects — the same condition the card's own overlay
    /// is gated on, so the pad and the card can never disagree.
    var isHomeRecentProjectListVisible: Bool {
        isHomeScreen && !recentProjects.isEmpty
    }

    var homeRecentTrackpadState: HomeRecentProjectTrackpadState? {
        HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
            isHomeRecentListVisible: isHomeRecentProjectListVisible,
            entryCount: recentProjects.count,
            highlightedIndex: homeRecentHighlightIndex
        )
    }

    /// Publishes the highlighted row for one input frame. Transient selection
    /// only — a drag on the Home card commits no document, undo or save state.
    func moveHomeRecentHighlight(toIndex index: Int) {
        guard let state = homeRecentTrackpadState else { return }
        let clamped = max(0, min(state.visibleEntryCount - 1, index))
        guard clamped != homeRecentHighlightIndex else { return }
        homeRecentHighlightIndex = clamped
        if editorInterfaceSettings.trackpadHapticsEnabled {
            EditorHaptics.triggerLightFeedback()
        }
    }

    /// Opens the highlighted row through the EXACT closure a direct tap on that
    /// row runs (`onOpenRecentProject`, which the card hands to every row), so
    /// the trackpad and finger paths cannot diverge.
    func openHighlightedHomeRecentProject() {
        guard let entry = HomeRecentProjectTrackpadRoutingPolicy.highlightedEntry(
            in: recentProjects,
            state: homeRecentTrackpadState
        ) else {
            return
        }
        onOpenRecentProject(entry)
    }
}
