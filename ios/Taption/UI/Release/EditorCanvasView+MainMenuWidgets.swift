import Foundation
import SwiftUI

private enum EditorMainMenuPopup: Equatable {
    case settings
    case projectMenu
    case subtitleStyle
    case whisperRecognition
    case waveformVAD
}

extension EditorCanvasView {
    func bottomMenuWidgetView(
        editorUIMode: EditorUIMode?,
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> some View {
        let bottomMenuCanvasFrame = widgetFrame(
            for: .bottomMenu,
            from: renderedSpecs,
            topReservedHeight: topReservedHeight
        )
        let locksPlaybackTransportToKeyboardEdge =
            layoutKeyboardHeight > 80
            && editingTimelineSubtitleID != nil
        let playbackSubtitleSegmentsFrame = widgetFrame(
            for: .subtitleSegments,
            from: renderedSpecs,
            topReservedHeight: topReservedHeight
        )
        let playbackTransportLiftAdjustment = transportLiftAdjustment(
            subtitleSegmentsFrame: playbackSubtitleSegmentsFrame,
            bottomMenuFrame: bottomMenuCanvasFrame,
            containerHeight: containerHeight
        )
        // Owner 07-29: the reposition guide needs the top lane's lift even while
        // the transport sits in the bottom lane.
        let prospectiveTopPlaybackTransportLiftAdjustment = prospectiveTopTransportLiftAdjustment(
            subtitleSegmentsFrame: playbackSubtitleSegmentsFrame,
            bottomMenuFrame: bottomMenuCanvasFrame,
            containerHeight: containerHeight
        )

        return BottomMenuBarView(
            statusMessage: statusMessage,
            isPortraitMode: editorUIMode?.isPortrait == true,
            onOpenFiles: {
                prepareBottomMenuNavigationAction()
                onOpenFiles()
            },
            onOpenVideo: {
                prepareBottomMenuNavigationAction()
                onOpenVideo()
            },
            onOpenProjectFile: {
                prepareBottomMenuNavigationAction()
                onOpenProjectFile()
            },
            onProjectMenuPopup: {
                prepareNonTextPopupPresentation("project_menu")
                prepareBottomMenuPopupAction(
                    preserving: .projectMenu,
                    clearsActiveSubtitleSelectionMove: true
                )
                isProjectMenuPopupPresented = true
            },
            onImportProjectFile: {
                prepareBottomMenuNavigationAction()
                onImportProjectFile()
            },
            onPresentProjectExport: {
                prepareBottomMenuNavigationAction()
                onPresentProjectExport()
            },
            whisperRecognitionMenuState: whisperRecognitionMenuState,
            showsSTT2CandidateControls: showsSTT2CandidateControls,
            onSTTRecognitionMenu: {
                prepareNonTextPopupPresentation("stt_recognition")
                prepareBottomMenuPopupAction(
                    preserving: .whisperRecognition,
                    clearsActiveSubtitleSelectionMove: true
                )
                onPrewarmWhisperRecognitionModel()
                isWhisperRecognitionPopupPresented = true
            },
            onVADMenu: {
                prepareNonTextPopupPresentation("waveform_vad")
                prepareBottomMenuPopupAction(
                    preserving: .waveformVAD,
                    clearsActiveSubtitleSelectionMove: true
                )
                isWaveformVADPopupPresented = true
            },
            // VAD analysis is a separate mode from video / cut analysis, so a
            // VAD run keeps the video-analysis indicator at 0 / off
            // (owner: "vad 분석시 영상 분석 값은 0으로"). Only a real clip / cut
            // analysis (published clipAnalysisProgress) lights this up.
            isVideoAnalysisRunning: BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: {
                    if case .loading = waveformSpeechRegionLoadState { return true }
                    return false
                }(),
                clipAnalysisProgress: clipAnalysisProgress
            ),
            clipAnalysisProgress: clipAnalysisProgress,
            onVoice: handlePrimaryVoiceToolbarAction,
            onSettings: {
                prepareNonTextPopupPresentation("editor_settings")
                prepareBottomMenuPopupAction(
                    preserving: .settings,
                    clearsActiveSubtitleSelectionMove: true
                )
                editorSettingsInitialCategory = .control
                onRefreshTemporaryWorkspaceUsage()
                isEditorSettingsPopupPresented = true
            },
            isVoiceEnabled: featureAccessSnapshot.voiceTools.isEnabled,
            showsVoiceMenu: featureAccessSnapshot.voiceTools.isVisible,
            showsFCPXMLMenu: featureAccessSnapshot.finalCutProjectExport.isVisible,
            showsLumaMenu: featureAccessSnapshot.lumaTools.isVisible,
            isVoiceScriptModeActive: voiceScriptState.isActive
                || voiceInputSpeechSessionState != nil
                || voiceInputLiveVADSessionState != nil
                || isVoiceInputPanelPresented,
            isVoiceScriptRecordingActive: voiceInputSpeechSessionState?.phase == .listening
                || voiceInputSpeechSessionState?.phase == .requestingPermissions
                || voiceInputSpeechSessionState?.phase == .finalizing,
            isVideoLoaded: isVideoLoaded,
            isPlaying: isPlaying,
            isClipEditTargetActive: isClipTransportJumpActive,
            onJumpBackward: {
                handleEditingPlaybackBoundaryJump(
                    direction: .backward,
                    action: onJumpBackward
                )
            },
            onStepBackwardFrame: onStepBackwardFrame,
            onTogglePlayback: {
                if isEditingOrRetainingKeyboard(editorUIMode: editorUIMode) {
                    togglePlaybackFromSubtitleEditingTimeline()
                } else {
                    togglePlaybackFromNormalTimeline(source: "video_widget")
                }
            },
            onTabTiming: {
                requestTrackpadTabTiming(source: "main_playback_transport")
            },
            onStepForwardFrame: onStepForwardFrame,
            onJumpForward: {
                handleEditingPlaybackBoundaryJump(
                    direction: .forward,
                    action: onJumpForward
                )
            },
            onSlice: performPlayheadSlice,
            isSliceEnabled: playheadSliceEnabled,
            onToggleSliceTarget: {
                let nextAction = editorInterfaceSettings.playheadSliceAction.toggled
                if let onTogglePlayheadSliceAction {
                    onTogglePlayheadSliceAction()
                } else {
                    onApplyEditorInterfaceSettings(
                        editorInterfaceSettings.updatingPlayheadSliceAction(
                            nextAction
                        )
                    )
                }
                let toggleMessage = nextAction == .subtitle
                    ? AppUIStrings.subtitleScissorsSelectedMessage
                    : AppUIStrings.clipScissorsSelectedMessage
                EditorStatusEventCenter.post(toggleMessage)
                presentCenterToast(toggleMessage)
            },
            // Owner 2026-07-25: the pencil stays enabled at every zoom; a
            // below-window zoom auto-prepares the editable window on entry.
            isEditActionEnabled: isVideoLoaded || !editorSubtitles.isEmpty,
            isEditModeActive: editorMode.activeEditingSession != nil,
            onToggleEditMode: {
                handlePencilEditModeButtonPressed(
                    entrySurface: editorUIMode?.isLandscape == true
                        ? .timeline
                        : .subtitleEditor
                )
            },
            // Owner 2026-07-31: the long-press eraser mode button wires the
            // existing playhead-target delete commands only.
            isEraseClipActionEnabled: playheadEraseResolution.isClipDeleteEnabled,
            isEraseSubtitleActionEnabled: playheadEraseResolution.isSubtitleDeleteEnabled,
            onEraseClipSegment: performPlayheadEraseClip,
            onEraseSubtitleSegment: performPlayheadEraseSubtitle,
            onEraserTargetChanged: { target in
                let message = target == .clip
                    ? AppUIStrings.eraserDeleteClipSegmentTitle
                    : AppUIStrings.eraserDeleteSubtitleSegmentTitle
                EditorStatusEventCenter.post(message)
                presentCenterToast(message)
            },
            onSaveSRT: {
                NotificationCenter.default.post(
                    name: .taptionCommitPendingSubtitleTextEdits,
                    object: nil
                )
                prepareBottomMenuNavigationAction()
                persistCurrentTimelineWorkspace()
                onSaveSRT()
            },
            onExportFCPXML: { mode in
                prepareBottomMenuNavigationAction()
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.finalCutProjectExport)
                    return
                }
                persistCurrentTimelineWorkspace()
                onExportFCPXML(mode)
            },
            onExportLuma: {
                prepareBottomMenuNavigationAction()
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.lumaTools)
                    return
                }
                onExportLuma()
            },
            onShowChapterList: {
                prepareBottomMenuNavigationAction()
                onShowYouTubeChapterList()
            },
            onStyle: {
                prepareNonTextPopupPresentation("subtitle_style")
                prepareBottomMenuPopupAction(
                    preserving: .subtitleStyle,
                    clearsActiveSubtitleSelectionMove: false
                )
                isSubtitleStylePopupPresented = true
            },
            isPremiumActive: isPremiumActive,
            transportLiftAdjustment: playbackTransportLiftAdjustment,
            prospectiveTopTransportLiftAdjustment: prospectiveTopPlaybackTransportLiftAdjustment,
            onCommitPlaybackWidgetPosition: { position in
                onApplyEditorInterfaceSettings(
                    editorInterfaceSettings.updatingPlaybackWidgetPosition(position)
                )
            },
            locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
            selectedMenuID: bottomMenuSelectionID,
            onHelp: {
                prepareBottomMenuAuxiliaryAction()
                onHelp()
            },
            onExit: {
                prepareBottomMenuAuxiliaryAction()
                persistCurrentTimelineWorkspace()
                onExit()
            }
        )
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }

    func phoneVideoOverlayMainMenuButton() -> some View {
        PhoneVideoOverlayMainMenuButton(
            onOpenFiles: {
                preparePhoneMainMenuAction()
                onOpenFiles()
            },
            onOpenVideo: {
                preparePhoneMainMenuAction()
                onOpenVideo()
            },
            onOpenProjectFile: {
                preparePhoneMainMenuAction()
                onOpenProjectFile()
            },
            onImportProjectFile: {
                preparePhoneMainMenuAction()
                onImportProjectFile()
            },
            onPresentProjectExport: {
                preparePhoneMainMenuAction()
                onPresentProjectExport()
            },
            onSave: {
                NotificationCenter.default.post(
                    name: .taptionCommitPendingSubtitleTextEdits,
                    object: nil
                )
                preparePhoneMainMenuAction()
                persistCurrentTimelineWorkspace()
                onSaveSRT()
            },
            showsFCPXMLMenu: featureAccessSnapshot.finalCutProjectExport.isVisible,
            onExportFCPXML: { mode in
                preparePhoneMainMenuAction()
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.finalCutProjectExport)
                    return
                }
                persistCurrentTimelineWorkspace()
                onExportFCPXML(mode)
            },
            showsLumaMenu: featureAccessSnapshot.lumaTools.isVisible,
            onExportLuma: {
                preparePhoneMainMenuAction()
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.lumaTools)
                    return
                }
                onExportLuma()
            },
            onShowChapterList: {
                preparePhoneMainMenuAction()
                onShowYouTubeChapterList()
            },
            showsVoiceMenu: featureAccessSnapshot.voiceTools.isVisible,
            isVoiceEnabled: featureAccessSnapshot.voiceTools.isEnabled,
            onVoice: handlePrimaryVoiceToolbarAction,
            onStyle: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("subtitle_style")
                isSubtitleStylePopupPresented = true
            },
            onAutoCaption: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("stt_recognition")
                onPrewarmWhisperRecognitionModel()
                isWhisperRecognitionPopupPresented = true
            },
            onVideoAnalysis: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("waveform_vad")
                isWaveformVADPopupPresented = true
            },
            onSettings: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("editor_settings")
                editorSettingsInitialCategory = .control
                onRefreshTemporaryWorkspaceUsage()
                isEditorSettingsPopupPresented = true
            },
            onHelp: {
                preparePhoneMainMenuAction()
                onHelp()
            },
            onExit: {
                preparePhoneMainMenuAction()
                persistCurrentTimelineWorkspace()
                onExit()
            }
        )
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }

    func persistCurrentTimelineWorkspace() {
        onTimelineZoomScaleChanged(timelineZoomState.scale)
        onTimelineViewportContentOffsetXChanged(Double(timelineViewportState.contentOffsetX))
        onTimelineSliceEditTargetChanged(timelineSliceEditTarget)
    }

    private func handlePrimaryVoiceToolbarAction() {
        switch VoiceInputMenuContextResolver.primaryToolbarButtonAction(
            isPremiumActive: isPremiumActive,
            isVoiceScriptModeActive: voiceScriptState.isActive,
            hasActiveSpeechSession: voiceInputSpeechSessionState != nil,
            hasActiveLiveVADSession: voiceInputLiveVADSessionState != nil,
            isVoiceInputPanelPresented: isVoiceInputPanelPresented,
            directTargetSegmentID: directVoiceInputTargetSegmentID
        ) {
        case .presentPremiumPrompt:
            presentPremiumFeaturePrompt(.speechRecognition)
        case .exitCurrentMode:
            cancelVoiceInputPanels()
            onStopVoiceScriptAuthoring()
        case .startDirectInput(let targetSegmentID):
            beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
        case .noTarget:
            break
        }
    }

    private func prepareBottomMenuNavigationAction() {
        prepareMainMenuAction(clearsActiveSubtitleSelectionMove: true)
    }

    private func prepareBottomMenuPopupAction(
        preserving popup: EditorMainMenuPopup,
        clearsActiveSubtitleSelectionMove: Bool
    ) {
        prepareMainMenuAction(
            clearsActiveSubtitleSelectionMove: clearsActiveSubtitleSelectionMove
        )
        dismissTransientMainMenuPopups(except: popup)
    }

    private func prepareBottomMenuAuxiliaryAction() {
        prepareMainMenuAction(clearsActiveSubtitleSelectionMove: false)
        dismissTransientMainMenuPopups()
    }

    private func preparePhoneMainMenuAction() {
        prepareMainMenuAction(clearsActiveSubtitleSelectionMove: true)
        dismissTransientMainMenuPopups()
    }

    private func prepareMainMenuAction(
        clearsActiveSubtitleSelectionMove: Bool
    ) {
        cancelVoiceInputPanels()
        onStopVoiceScriptAuthoring()
        pendingSubtitleSelectionAction = nil
        if clearsActiveSubtitleSelectionMove {
            activeSubtitleSelectionMove = nil
        }
    }

    private func dismissTransientMainMenuPopups(
        except popup: EditorMainMenuPopup? = nil
    ) {
        if popup != .settings {
            isEditorSettingsPopupPresented = false
        }
        if popup != .projectMenu {
            isProjectMenuPopupPresented = false
        }
        if popup != .subtitleStyle {
            isSubtitleStylePopupPresented = false
        }
        if popup != .whisperRecognition {
            isWhisperRecognitionPopupPresented = false
        }
        if popup != .waveformVAD {
            isWaveformVADPopupPresented = false
        }
    }
}
