import Foundation
import SwiftUI
import TaptionBottomMenuKit
import UIKit

private enum EditorMainMenuPopup: Equatable {
    case settings
    case projectMenu
    case subtitleStyleExport
    case subtitleStyle
    /// The merged 자동 자막 menu (Auto Caption + VAD + 컷 분석 + 화자 인식).
    case whisperRecognition
    case chapterList
    /// Phone Phase 1 (batch 2026-08-04 #10): the tab bar's 더보기 popup.
    case phoneMoreMenu
}

extension EditorCanvasView {
    /// Top of the touch widget in canvas coordinates, from the measured widget
    /// height and the bottom bar's top edge (the widget ends where the bar
    /// begins). Height-only, so it needs no global-to-canvas conversion. nil
    /// until the panel has reported its frame. The phone transport pill rides
    /// the lane directly above it.
    func phoneTouchWidgetTopInCanvas(bottomMenuFrame: CGRect?) -> CGFloat? {
        guard let frame = touchWidgetTrackpadInteractionFrame, frame.height > 1,
              let bottomMenuFrame else { return nil }
        return bottomMenuFrame.minY - frame.height
    }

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
        let locksPlaybackTransportToKeyboardEdge = PhoneTransportPillPlacement.locksToKeyboardEdge(
            keyboardHeight: layoutKeyboardHeight,
            isEditingTimelineSubtitle: editingTimelineSubtitleID != nil,
            isEditingSubtitleEditor: editingSubtitleEditorID != nil,
            isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone
        )
        let playbackSubtitleSegmentsFrame = widgetFrame(
            for: .subtitleSegments,
            from: renderedSpecs,
            topReservedHeight: topReservedHeight
        )
        let isMainPlaybackWidgetVisible = true
        let playbackTransportLiftAdjustment = isMainPlaybackWidgetVisible
            ? transportLiftAdjustment(
                subtitleSegmentsFrame: playbackSubtitleSegmentsFrame,
                bottomMenuFrame: bottomMenuCanvasFrame,
                containerHeight: containerHeight
            )
            : 0
        // Owner 07-29: the reposition guide needs the top lane's lift even while
        // the transport sits in the bottom lane.
        let prospectiveTopPlaybackTransportLiftAdjustment = isMainPlaybackWidgetVisible
            ? prospectiveTopTransportLiftAdjustment(
                subtitleSegmentsFrame: playbackSubtitleSegmentsFrame,
                bottomMenuFrame: bottomMenuCanvasFrame,
                containerHeight: containerHeight
            )
            : 0
        // Phase 2 (batch 2026-08-04 #10): iPhone portrait anchors the ONE
        // floating transport pill above the timeline stack. The branch lives
        // HERE at the call site — the trackpad-derived transportLiftAdjustment
        // math above is an iPad contract and must keep returning 0 for the
        // bottom lane (PhoneBottomMenuBarView infers the lane from that zero).
        let phoneAnchoredPillLift: CGFloat? = {
            if isMainPlaybackWidgetVisible,
               PhoneTransportPillPlacement.usesKeyboardEdgeLift(
                   locksToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
                   isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
                   editorUIMode: editorUIMode
               ),
               let bottomMenuCanvasFrame {
                return PhoneTransportPillPlacement.keyboardEdgeLift(
                    bottomMenuFrame: bottomMenuCanvasFrame,
                    containerHeight: containerHeight,
                    keyboardHeight: layoutKeyboardHeight
                )
            }
            guard isMainPlaybackWidgetVisible,
                  PhoneTransportPillPlacement.isActive(
                isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
                editorUIMode: editorUIMode
            ) else { return nil }
            return PhoneTransportPillPlacement.transportLift(
                waveformFrame: widgetFrame(
                    for: .waveform,
                    from: renderedSpecs,
                    topReservedHeight: topReservedHeight
                ),
                bottomMenuFrame: bottomMenuCanvasFrame,
                buttonCount: PhoneTransportCompactActions.buttonCount(
                    isExpanded: phoneToolsStore.isExpanded
                ),
                trackpadTopY: phoneTouchWidgetTopInCanvas(bottomMenuFrame: bottomMenuCanvasFrame)
            ).map { lift in
                // The bar's content rests above the home-indicator inset, which
                // the frame-based lift does not include; without it the pill
                // landed one inset too low and covered the lane/list.
                phoneTouchWidgetTopInCanvas(bottomMenuFrame: bottomMenuCanvasFrame) == nil
                    ? lift
                    : lift + PhoneTransportPillPlacement.homeIndicatorInset
            }
        }()

        return BottomMenuBarView(
            statusMessage: statusMessageOverride ?? "",
            statusMessageStore: statusMessageStore,
            statusMessageOverride: statusMessageOverride,
            isPortraitMode: editorUIMode?.isPortrait == true,
            onOpenFiles: {
                prepareBottomMenuAction(.openFiles)
                onOpenFiles()
            },
            onOpenVideo: {
                prepareBottomMenuAction(.openVideo)
                onOpenVideo()
            },
            onOpenProjectFile: {
                prepareBottomMenuNavigationAction()
                onOpenProjectFile()
            },
            onProjectMenuPopup: {
                prepareNonTextPopupPresentation("project_menu")
                prepareBottomMenuAction(.openProject)
                isProjectMenuPopupPresented = true
            },
            onImportProjectFile: {
                prepareBottomMenuNavigationAction()
                onImportProjectFile()
            },
            onPresentProjectExport: {
                prepareNonTextPopupPresentation("project_export")
                prepareBottomMenuNavigationAction()
                onPresentProjectExport()
            },
            whisperRecognitionMenuState: whisperRecognitionMenuState,
            showsSTT2CandidateControls: showsSTT2CandidateControls,
            onSTTRecognitionMenu: {
                prepareNonTextPopupPresentation("stt_recognition")
                prepareBottomMenuAction(.stt)
                onPrewarmWhisperRecognitionModel()
                autoCaptionMenuInitialTab = .autoCaption
                isWhisperRecognitionPopupPresented = true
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
            isClipAnalysisRunStageActive: autoCaptionMenuRunState.activeStage
                == .cutAnalysis,
            clipAnalysisProgress: clipAnalysisProgress,
            onVoice: {
                prepareBottomMenuAction(.voice)
                handlePrimaryVoiceToolbarAction()
            },
            onSettings: {
                prepareNonTextPopupPresentation("editor_settings")
                prepareBottomMenuAction(.settings)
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
            isSliceMergeAction: playheadExactClipMergeFrame != nil,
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
                onApplyEditorInterfaceSettings(
                    editorInterfaceSettings.updatingPlayheadEraserTarget(target)
                )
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
                prepareBottomMenuAction(.save)
                persistCurrentTimelineWorkspace()
                onSaveSRT()
            },
            onSubtitleStyleExport: {
                prepareNonTextPopupPresentation("subtitle_style_export")
                prepareBottomMenuAction(.subtitleExport)
                isSubtitleStyleExportPopupPresented = true
            },
            onExportFCPXML: { mode in
                prepareBottomMenuAction(.fcpxml)
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.finalCutProjectExport)
                    return
                }
                persistCurrentTimelineWorkspace()
                onExportFCPXML(mode)
            },
            onExportLuma: {
                prepareBottomMenuAction(.luma)
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.lumaTools)
                    return
                }
                onExportLuma()
            },
            onShowChapterList: {
                prepareNonTextPopupPresentation("chapter_list")
                prepareBottomMenuAction(.youTubeChapters)
                onShowYouTubeChapterList()
            },
            onStyle: {
                prepareNonTextPopupPresentation("subtitle_style")
                prepareBottomMenuAction(.style)
                isSubtitleStylePopupPresented = true
            },
            onPhoneMoreMenu: {
                prepareNonTextPopupPresentation("phone_more_menu")
                applyBottomMenuPreparation(
                    BottomMenuActionPreparationPolicy.phoneMoreMenuPreparation
                )
                isPhoneMoreMenuPopupPresented = true
            },
            onPhoneUndo: { _ = onUndoSubtitleEdit() },
            onPhoneRedo: { _ = onRedoSubtitleEdit() },
            phoneToolDock: usesPhoneToolDock ? phoneToolDockActions : nil,
            isPremiumActive: isPremiumActive,
            transportLiftAdjustment: playbackTransportLiftAdjustment,
            prospectiveTopTransportLiftAdjustment: prospectiveTopPlaybackTransportLiftAdjustment,
            phoneAnchoredPillLift: phoneAnchoredPillLift,
            isMainPlaybackWidgetVisible: isMainPlaybackWidgetVisible,
            onCommitPlaybackWidgetPosition: { position in
                onApplyEditorInterfaceSettings(
                    editorInterfaceSettings.updatingPlaybackWidgetPosition(position)
                )
            },
            locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
            selectedMenuID: bottomMenuSelectionID,
            onHelp: {
                prepareBottomMenuAction(.help)
                onHelp()
            },
            onExit: {
                prepareBottomMenuAction(.exit)
                persistCurrentTimelineWorkspace()
                onExit()
            }
        )
        .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
    }

    func persistCurrentTimelineWorkspace() {
        onTimelineZoomScaleChanged(timelineZoomState.scale)
        onTimelineViewportContentOffsetXChanged(Double(timelineViewportState.contentOffsetX))
        onTimelineSliceEditTargetChanged(timelineSliceEditTarget)
    }

    func handlePrimaryVoiceToolbarAction() {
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
            let message = VoiceInputMenuContextResolver.noTargetStatusMessage(
                subtitles: timelineSubtitles
            )
            EditorStatusEventCenter.post(message)
            presentCenterToast(message)
        }
    }

    /// TaptionBottomMenuKit owns the action class and popup-preservation rule;
    /// this adapter performs the app-specific cleanup without moving feature
    /// execution or popup state into the package.
    func prepareBottomMenuAction(_ itemID: BottomMenuItemID) {
        applyBottomMenuPreparation(
            BottomMenuActionPreparationPolicy.preparation(for: itemID)
        )
    }

    private func applyBottomMenuPreparation(
        _ preparation: BottomMenuActionPreparation
    ) {
        switch preparation {
        case .navigation:
            prepareBottomMenuNavigationAction()
        case .popup(let popupID, let clearsActiveSubtitleSelectionMove):
            guard let popup = editorMainMenuPopup(for: popupID) else { return }
            prepareBottomMenuPopupAction(
                preserving: popup,
                clearsActiveSubtitleSelectionMove: clearsActiveSubtitleSelectionMove
            )
        case .direct:
            break
        case .auxiliary:
            prepareBottomMenuAuxiliaryAction()
        }
    }

    private func editorMainMenuPopup(
        for popupID: BottomMenuPopupID
    ) -> EditorMainMenuPopup? {
        switch popupID {
        case .settings: return .settings
        case .projectMenu: return .projectMenu
        case .subtitleExport: return .subtitleStyleExport
        case .subtitleStyle: return .subtitleStyle
        case .autoCaption: return .whisperRecognition
        case .chapterList: return .chapterList
        case .phoneMoreMenu: return .phoneMoreMenu
        }
    }

    func prepareBottomMenuNavigationAction() {
        prepareMainMenuAction(clearsActiveSubtitleSelectionMove: true)
        dismissTransientMainMenuPopups()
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
        if popup != .subtitleStyleExport {
            isSubtitleStyleExportPopupPresented = false
        }
        if popup != .subtitleStyle {
            isSubtitleStylePopupPresented = false
        }
        if popup != .whisperRecognition {
            isWhisperRecognitionPopupPresented = false
        }
        if popup != .phoneMoreMenu {
            isPhoneMoreMenuPopupPresented = false
        }
        if popup != .chapterList {
            onDismissChapterNavigationList()
        }
    }
}
