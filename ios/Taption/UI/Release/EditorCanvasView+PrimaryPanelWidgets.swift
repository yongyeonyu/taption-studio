import SwiftUI
import UIKit

extension EditorCanvasView {
    func subtitleEditorWidgetView(
        editorUIMode: EditorUIMode?,
        topReservedHeight: CGFloat,
        timelineEditingGateOverride: Bool?
    ) -> some View {
        let hidesSubtitleEditorTopMenu =
            SubtitleEditorEditingChromePolicy.hidesTopMenu(
                editorUIMode: editorUIMode
            )
        let suppressSubtitleEditorRowTextFocus =
            KeyboardNavigationOverlayPolicy.shouldSuppressSubtitleEditorRowTextFocus(
                hasActiveTimelineEditingSession: editingTimelineSubtitleID != nil,
                hasActiveSubtitleEditorEditingSession: editingSubtitleEditorID != nil,
                isTimelineTextFocusFlagSet: isTimelineSubtitleTextFocused,
                isPlaying: isPlaying,
                hasPlaybackEditingSuspension: playbackEditingSuspensionID != nil
            )
        // Owner (07-18 v3): keyboard-less playback centers again;
        // keyboard-up non-editing playback stays still.
        let subtitleEditorPlaybackTargetID =
            isPlaying && (editorInputScene.allowsActiveSubtitleCentering || layoutKeyboardHeight <= 80)
            ? (activeSubtitleID ?? selectedSubtitleID)
            : nil
        // Ordinary playback keeps selection chrome hidden. An active
        // editing session is the explicit exception: the playback row is
        // painted and centered so hardware-F2 and software-keyboard edit
        // surfaces stay synchronized.
        let subtitleEditorEffectiveSelectedID = selectedSubtitleID
        let subtitleEditorEffectiveScrollFollowSource: SubtitleEditorScrollFollowSource = isPlaying
            ? .playback
            : subtitleEditorScrollFollowSource
        return SubtitleEditorLintObservedBridge(lintStore: subtitleLintStore) { findings in
            SubtitleEditorPanelView(
            subtitles: editorPanelSubtitles,
            subtitlesRevision: subtitleSourceRevision,
            committedPresentationCoordinator:
                committedSubtitlePresentationCoordinator,
            sourceName: videoState.sourceName,
            subtitleSourceFilename: subtitleSourceFilename,
            isPlaying: isPlaying,
            showsPlaybackSelectionChrome:
                editorMode.activeEditingSession != nil ||
                playbackEditingSuspensionID != nil,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: subtitleEditorEffectiveSelectedID,
            visibleTarget: SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: editingTimelineSubtitleID,
                editingSubtitleEditorID: editingSubtitleEditorID,
                selectedSubtitleID: selectedSubtitleID,
                playbackSubtitleID: subtitleEditorPlaybackTargetID
            ),
            navigationFocusFrame: timelineNavigationFocusFrame,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            subtitleLintFindings: findings,
            lowConfidenceSubtitleIDs: lowConfidenceSubtitleIDs,
            unsavedSubtitleChanges: unsavedSubtitleChanges,
            subtitleStyleSettings: effectiveSubtitleStyleSettings,
            isPremiumActive: isPremiumActive,
            showsSpeakerIcon: featureAccessSnapshot.speakerSettings.isVisible,
            allowsEditing: !isDocumentEditingBlocked
                && (editorMode.isEditing
                    || (timelineEditingGateOverride ?? allowsSubtitleTimelineEditingAtCurrentZoom)),
            hidesTopActions: hidesSubtitleEditorTopMenu,
            // Owner (07-29) 1-A: edit mode no longer removes the time column.
            // It keeps it and pins it to the START time alone, settings-
            // independent, so `hidesSoftwareKeyboardEditingChrome` stops
            // driving `hidesTimeTags`. The auxiliary-chrome hide still owns the
            // search/close rail and the video close control.
            usesEditModeRowPresentation:
                SubtitleEditorEditingChromePolicy.usesEditModeRowPresentation(
                    editorUIMode: editorUIMode
                ),
            timelineMarkers: timelineMarkers,
            onSelectSubtitle: { segmentID in
                if !handlePlaybackSuspendedSubtitleRowTap(
                    segmentID,
                    preferredSurface: .subtitleEditor,
                    source: "subtitle_editor_row_select"
                ) {
                    selectSubtitleFromEditor(segmentID)
                }
            },
            onEditText: onEditSubtitleText,
            onRequestTimeTagEdit: requestSubtitleTimeEdit,
            onDeleteRow: onDeleteSubtitleRow,
            onDeleteSilenceSegment: onDeleteSilenceSegment,
            onSplitSilenceSegment: onSplitSilenceSegment,
            onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
            onCloseSubtitles: {
                guard editorMode.activeEditingSession == nil else {
                    commitSubtitleEditingDraftPreservingSession(
                        source: "subtitle_editor_close_blocked_while_editing"
                    )
                    return
                }
                onCloseSubtitlesForRegeneration()
            },
            // The subtitle list owns a UIKit text input only for an explicit
            // subtitle-list editing session. A timeline session has its own
            // responder; mounting both lets them fight for the software
            // keyboard and corrupts the retained segment surface.
            activeEditingSubtitleEditorID: editingSubtitleEditorID,
            focusedSubtitleEditorID: suppressSubtitleEditorRowTextFocus
                ? nil
                : (editingSubtitleEditorID != nil ? subtitleEditTextFocusTargetID : nil),
            suppressRowTextFocus: suppressSubtitleEditorRowTextFocus,
            allowsActiveAutoScroll: subtitleListAllowsActiveAutoScroll,
            scrollFollowSource: subtitleEditorEffectiveScrollFollowSource,
            keyboardNavigationController: textInputNavigationController,
            onDismissEditingTouch: {
                if playbackEditingSuspensionID != nil {
                    logEditorInteractionTrace(
                        action: "playback_text_focus",
                        phase: "editing_dismiss_blocked_during_playback_suspension",
                        source: "subtitle_editor_row",
                        flush: true
                    )
                } else if editorMode.activeEditingSession != nil {
                    commitSubtitleEditingDraftPreservingSession(
                        source: "editing_dismiss_touch"
                    )
                }
            },
            onBeginTextEditing: beginSubtitleEditorTextEditing,
            onTextFocusChanged: handleSubtitleEditorTextFocusChanged,
            onKeyboardEscapePressed: handleKeyboardEscapePressed,
            onKeyboardReturnCommit: {
                commitAndExitSubtitleEditing(
                    trigger: .hardwareReturn,
                    source: "return_key_subtitle_editor"
                )
            },
            onSubtitleListScrollActivity: {
                textInputNavigationController.noteSubtitleListScrollActivity()
            },
            onSegmentContextAction: handleSubtitleEditorRowContextAction,
            onShowSubtitleWarnings: onShowSubtitleWarnings,
            timelineMarkerFrames: timelineMarkers.map(\.frame),
            timelineMarkersFPS: videoState.normalizedFPS,
            // Owner 07-17: the row flag edits the marker's memo (the
            // playhead jump it used to perform is removed). The frame is
            // the row's primary (earliest) marker per the row policy.
            onMarkerFlagTap: { frame in
                if let marker = timelineMarkers.first(where: { $0.frame == frame }) {
                    AutomationLogger.shared.log(
                        "timeline_marker_memo_popup_requested",
                        fields: [
                            "marker_id": .string(marker.id),
                            "frame": .int(marker.frame),
                            "source": .string("subtitle_editor_row_flag")
                        ]
                    )
                    pendingTimelineMarkerMemo = marker
                }
            },
            onDeleteMarkersInSegment: deleteMarkersInSegment,
            topMenuRailLift: topReservedHeight
            )
            .equatable()
        }
        .overlay {
            // EMOCNV1209: the Emoticon Canvas menus take the subtitle editor's
            // place while a sticker is selected or the add menu is open.
            if let decorTab, !isDocumentEditingBlocked {
                DecorEditorPanelOverlay(binding: handwritingBinding(decorTab))
            }
        }
        .overlay {
            if isPendingSliceDraftInteractionPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
            }
        }
        .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
    }

    func videoPlayerWidgetView(
        editorUIMode: EditorUIMode?,
        topReservedHeight: CGFloat,
        canvasControlsAvailableHeight: CGFloat = 0
    ) -> some View {
        let preservesVideoKeyboardOnTouch = isEditingOrRetainingKeyboard(editorUIMode: editorUIMode)
        let hidesSoftwareKeyboardEditingChrome =
            SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
                editorUIMode: editorUIMode,
                keyboardHeight: layoutKeyboardHeight
            )
        return VideoPlayerPanelView(
            player: player,
            subtitleTimingPreviewFillerState: subtitleTimingPreviewFillerState,
            fullscreenOriginalPlaybackSource: fullscreenOriginalPlaybackSource,
            fullscreenSubtitleFrameIndex: timelineSubtitleFrameIndex,
            onPauseEditorPlaybackForFullscreen: onPausePlaybackForTimelineInteraction,
            onRestoreEditorPlaybackFromFullscreen: onRestoreFullscreenPlayback,
            videoState: videoState,
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            isVideoLoaded: isVideoLoaded,
            isPlaying: isPlaying,
            playTimePublisher: playTimePublisher,
            activeSubtitleText: activeSubtitleText,
            subtitleStyleSettings: effectiveSubtitleStyleSettings,
            activeSubtitleSegment: activeSubtitleSegment,
            isPremiumActive: isPremiumActive,
            inputEnabled: EditorModalInputBlockPolicy.isVideoStageInputEnabled(.init(
                isAppModalInputBlocked: isAppModalInputBlocked,
                isWritingOnTrackpad: isWritingOnTrackpad,
                isEditorSettingsPopupPresented: isEditorSettingsPopupPresented,
                isSubtitleStylePopupPresented: isSubtitleStylePopupPresented,
                isWhisperRecognitionPopupPresented: isWhisperRecognitionPopupPresented,
                isChapterNavigationListPresented: isChapterNavigationListPresented,
                hasTimelineMarkerMemoPopup: pendingTimelineMarkerMemo != nil,
                hasPlayheadKnobActionPopup: playheadKnobActionFrame != nil,
                isProjectMenuPopupPresented: isProjectMenuPopupPresented,
                isSubtitleStyleExportPopupPresented: isSubtitleStyleExportPopupPresented,
                isPhoneMoreMenuPopupPresented: isPhoneMoreMenuPopupPresented,
                hasVideoFrameJumpDraft: pendingVideoFrameJumpDraft != nil,
                isVideoInfoPopupPresented: isVideoInfoPopupPresented,
                hasSubtitleTimeEditDraft: pendingSubtitleTimeEditDraft != nil,
                hasSubtitleSpeakerSavePrompt: subtitleSpeakerSavePrompt != nil,
                hasSubtitleImportRepairPrompt: subtitleImportRepairPrompt != nil,
                hasAV1TranscodingPrompt: av1TranscodingPrompt != nil,
                isSubtitleVideoExportInProgress: isSubtitleVideoExportInProgress,
                isAV1TranscodingInProgress: isAV1TranscodingInProgress
            )),
            shouldInterceptEditingDismiss: false,
            onDismissEditingTouch: {
                _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
            },
            preservesKeyboardOnTouch: preservesVideoKeyboardOnTouch,
            onKeyboardPreservingTouchBegan: beginKeyboardNavigationInteraction,
            onKeyboardPreservingTouchEnded: endKeyboardNavigationInteraction,
            allowsSpeakerAvatarEditing: !isDocumentEditingBlocked
                && (editorMode.isEditing || editorUIMode?.isEditing == true),
            onPauseSpeakerAvatarInteraction: {
                onPausePlaybackForTimelineInteraction()
            },
            onEditSpeakerAvatar: { segmentID, choice, scope, lineIndex in
                guard !isDocumentEditingBlocked else { return }
                onEditSpeakerAvatar(segmentID, lineIndex, choice, scope)
            },
            decorCanvas: isDocumentEditingBlocked ? decorCanvas?.readOnly : decorCanvas,
            onTogglePlayback: {
                if isEditingOrRetainingKeyboard(editorUIMode: editorUIMode) {
                    togglePlaybackFromSubtitleEditingTimeline()
                } else {
                    togglePlaybackFromNormalTimeline(source: "video_widget")
                }
            },
            onSeekZero: onSeekZero,
            onRequestFrameJump: requestVideoFrameJump,
            projectDisplayName: projectDisplayName,
            onUpdateVideoCanvasDisplaySettings: { settings in
                guard !isDocumentEditingBlocked else { return }
                onUpdateVideoCanvasDisplaySettings(settings)
            },
            onPreviewVideoCanvasDisplaySettings: onPreviewVideoCanvasDisplaySettings.map { callback in
                { settings in
                    guard !isDocumentEditingBlocked else { return }
                    callback(settings)
                }
            },
            onCommitCanvasAdjustment: onCommitCanvasAdjustment.map { callback in
                { settings in
                    guard !isDocumentEditingBlocked else { return }
                    callback(settings)
                }
            },
            onApplyVideoCanvasDisplaySettingsToAllClips: { settings in
                guard !isDocumentEditingBlocked else { return }
                onApplyVideoCanvasDisplaySettingsToAllClips(settings)
            },
            onPrepareNonTextPopupPresentation: prepareNonTextPopupPresentation,
            onCanvasControlsPresentationChanged: { presented in
                if presented && isDocumentEditingBlocked {
                    NotificationCenter.default.post(
                        name: .taptionDismissVideoCanvasControls,
                        object: nil
                    )
                    return
                }
                if isVideoCanvasSettingsPopoverPresented != presented {
                    isVideoCanvasSettingsPopoverPresented = presented
                }
                if presented {
                    // Do not let the outside-tap layer join the same touch
                    // transaction that opened the menu. It arms one main-loop
                    // turn later, before any subsequent physical tap.
                    isVideoCanvasOutsideDismissArmed = false
                    DispatchQueue.main.async {
                        if isVideoCanvasSettingsPopoverPresented {
                            isVideoCanvasOutsideDismissArmed = true
                        }
                    }
                } else {
                    isVideoCanvasOutsideDismissArmed = false
                }
            },
            onRequestVideoInfo: requestVideoInfo,
            clipHideTarget: videoPlayerClipHideTarget,
            allowsVideoClose: !isDocumentEditingBlocked
                && allowsVideoPlayerClose && !hidesSoftwareKeyboardEditingChrome,
            onCloseVideo: {
                guard !isDocumentEditingBlocked else { return }
                _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                onCloseVideo()
            },
            onDeleteNLEClip: {
                guard !isDocumentEditingBlocked else { return }
                _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                onDeleteNLEClipFromVideoPlayer()
            },
            // Phone Phase 1 (batch 2026-08-04 #10): the video-overlay
            // hamburger is retired — its actions live in the bottom tab bar's
            // 더보기 popup (1:1 mapping in PhoneTabBarCatalog).
            phoneTopBar: phoneTopBar(),
            topMenuRailLift: topReservedHeight,
            canvasControlsAvailableHeight: canvasControlsAvailableHeight,
            hidesTopMenu: hidesSoftwareKeyboardEditingChrome,
            phoneTopBleed: phoneTopBleed,
            // IPHN019A1 stage 4: iPhone always centers the preview.
            videoHorizontalAlignment: editorUIMode == .landscapeEditing
                || UIDevice.current.userInterfaceIdiom == .phone
                ? .center
                : .leading
        )
        // .clipped() removed: blocks UIKit gesture delivery to volume slider
        .overlay {
            if isPendingSliceDraftInteractionPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
            }
        }
        .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
    }
}
