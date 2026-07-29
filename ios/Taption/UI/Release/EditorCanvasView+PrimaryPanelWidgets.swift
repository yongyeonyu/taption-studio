import SwiftUI
import UIKit

extension EditorCanvasView {
    func subtitleEditorWidgetView(
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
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
        let timelineMarkerPreview = timelineMarkers
            .filter {
                !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .min {
                abs($0.frame - videoState.currentFrame)
                    < abs($1.frame - videoState.currentFrame)
            }
            .flatMap {
                abs($0.frame - videoState.currentFrame) <= 1 ? $0 : nil
            }

        return SubtitleEditorPanelView(
            subtitles: editorPanelSubtitles,
            subtitlesRevision: subtitleSourceRevision,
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
            subtitleLintFindings: subtitleLintFindings,
            lowConfidenceSubtitleIDs: lowConfidenceSubtitleIDs,
            unsavedSubtitleChanges: unsavedSubtitleChanges,
            subtitleStyleSettings: effectiveSubtitleStyleSettings,
            isPremiumActive: isPremiumActive,
            showsSpeakerIcon: featureAccessSnapshot.speakerSettings.isVisible,
            allowsEditing: timelineEditingGateOverride ?? allowsSubtitleTimelineEditingAtCurrentZoom,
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
            onAssignNextSpeaker: onAssignNextSpeaker,
            onEditText: onEditSubtitleText,
            onEditTiming: { segmentID, startText, endText in
                onEditSubtitleTiming(segmentID, startText, endText, false)
            },
            onReorderRow: onReorderSubtitleRow,
            onRequestTimeTagEdit: requestSubtitleTimeEdit,
            onAddRow: onAddSubtitleRow,
            onDeleteRow: onDeleteSubtitleRow,
            onDeleteSilenceSegment: onDeleteSilenceSegment,
            onSplitSilenceSegment: onSplitSilenceSegment,
            onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
            onCloseSubtitles: {
                dismissActiveSubtitleEditor()
                onCloseSubtitlesForRegeneration()
            },
            activeEditingSubtitleEditorID: editingSubtitleEditorID ?? editingTimelineSubtitleID,
            focusedSubtitleEditorID: suppressSubtitleEditorRowTextFocus
                ? nil
                : (editingSubtitleEditorID != nil ? subtitleEditTextFocusTargetID : nil),
            suppressRowTextFocus: suppressSubtitleEditorRowTextFocus,
            allowsActiveAutoScroll: subtitleListAllowsActiveAutoScroll,
            scrollFollowSource: subtitleEditorEffectiveScrollFollowSource,
            keyboardNavigationController: textInputNavigationController,
            editorLayoutForScrollbarResize: padLandscapeLayout,
            onEditorLayoutResizePreferenceChanged: { preference in
                activeEditorLayoutPreference = preference
            },
            onDismissEditingTouch: {
                if playbackEditingSuspensionID != nil {
                    logEditorInteractionTrace(
                        action: "playback_text_focus",
                        phase: "editing_dismiss_blocked_during_playback_suspension",
                        source: "subtitle_editor_row",
                        flush: true
                    )
                } else if editorMode.activeEditingSession != nil {
                    commitAndExitSubtitleEditing(source: "editing_dismiss_touch")
                } else {
                    dismissActiveSubtitleEditor()
                }
            },
            onBeginTextEditing: beginSubtitleEditorTextEditing,
            onTextFocusChanged: handleSubtitleEditorTextFocusChanged,
            onKeyboardEscapePressed: handleKeyboardEscapePressed,
            onKeyboardReturnCommit: {
                commitAndExitSubtitleEditing(source: "return_key_subtitle_editor")
            },
            onSubtitleListScrollActivity: {
                textInputNavigationController.noteSubtitleListScrollActivity()
            },
            onSegmentContextAction: handleSubtitleEditorRowContextAction,
            onShowSubtitleWarnings: onShowSubtitleWarnings,
            timelineMarkerFrames: timelineMarkers.map(\.frame),
            timelineMarkersFPS: videoState.normalizedFPS,
            timelineMarkerPreview: timelineMarkerPreview,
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
        .overlay {
            if isPendingSliceDraftInteractionPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
            }
        }
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }

    /// Whether the video player's `?` badge shows. Owner: normal mode only,
    /// iPad only, both orientations — decided in `ContextHelpBadgePolicy`, one
    /// function for all three badges, never re-derived here.
    private func showsVideoPlayerContextHelpBadge(editorUIMode: EditorUIMode?) -> Bool {
        ContextHelpBadgePolicy.showsBadges(
            editorUIMode: editorUIMode,
            isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone
        )
    }

    func videoPlayerWidgetView(
        editorUIMode: EditorUIMode?,
        topReservedHeight: CGFloat
    ) -> some View {
        let preservesVideoKeyboardOnTouch = isEditingOrRetainingKeyboard(editorUIMode: editorUIMode)
        let hidesSoftwareKeyboardEditingChrome =
            SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
                editorUIMode: editorUIMode,
                keyboardHeight: layoutKeyboardHeight
            )
        let showsContextHelpBadge = showsVideoPlayerContextHelpBadge(editorUIMode: editorUIMode)

        return VideoPlayerPanelView(
            player: player,
            videoState: videoState,
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            isVideoLoaded: isVideoLoaded,
            isPlaying: isPlaying,
            playTimePublisher: playTimePublisher,
            activeSubtitleText: activeSubtitleText,
            subtitleStyleSettings: effectiveSubtitleStyleSettings,
            activeSubtitleSegment: activeSubtitleSegment,
            isPremiumActive: isPremiumActive,
            shouldInterceptEditingDismiss: false,
            onDismissEditingTouch: {
                _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
            },
            preservesKeyboardOnTouch: preservesVideoKeyboardOnTouch,
            onKeyboardPreservingTouchBegan: beginKeyboardNavigationInteraction,
            onKeyboardPreservingTouchEnded: endKeyboardNavigationInteraction,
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
            onUpdateVideoCanvasDisplaySettings: onUpdateVideoCanvasDisplaySettings,
            onCommitCanvasAdjustment: onCommitCanvasAdjustment,
            onApplyVideoCanvasDisplaySettingsToAllClips: onApplyVideoCanvasDisplaySettingsToAllClips,
            onPrepareNonTextPopupPresentation: prepareNonTextPopupPresentation,
            onCanvasControlsPresentationChanged: { presented in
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
            clipDeletionConfirmation: videoPlayerClipDeletionConfirmation,
            allowsVideoClose: allowsVideoPlayerClose && !hidesSoftwareKeyboardEditingChrome,
            onCloseVideo: {
                _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                onCloseVideo()
            },
            onDeleteNLEClip: {
                _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                onDeleteNLEClipFromVideoPlayer()
            },
            phoneTopMenuOverlay: AnyView(phoneVideoOverlayMainMenuButton()),
            topMenuRailLift: topReservedHeight,
            hidesTopMenu: hidesSoftwareKeyboardEditingChrome,
            videoHorizontalAlignment: editorUIMode == .landscapeEditing
                ? .center
                : .leading
        )
        // .clipped() removed: blocks UIKit gesture delivery to volume slider
        .overlay {
            if isPendingSliceDraftInteractionPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
            }
        }
        // Top band `?` — explains the video player, the top menu and the
        // subtitle editor (`ContextHelpBadgePolicy.Surface.videoPlayer`).
        // Dropped below `videoBadgeTopInset` so it clears the source-status
        // row and the close ✕ that `VideoPlayerPanelView` already draws in
        // its own `.topTrailing` overlay, rather than covering either.
        .overlay(alignment: .topTrailing) {
            if showsContextHelpBadge {
                ContextHelpBadgeOverlay(surface: .videoPlayer)
                    .padding(.trailing, ContextHelpBadgePolicy.edgeInset)
                    .padding(.top, ContextHelpBadgePolicy.videoBadgeTopInset)
            }
        }
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }
}
