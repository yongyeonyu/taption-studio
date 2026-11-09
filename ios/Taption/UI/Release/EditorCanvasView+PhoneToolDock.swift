import Foundation
import SwiftUI
import TaptionBottomMenuKit
import UIKit

extension Notification.Name {
    /// IPHNUX1107: the iPhone dock's Search tool opens the subtitle list's
    /// search overlay, whose state stays inside `SubtitleEditorPanelView`.
    static let taptionPresentSubtitleSearch = Notification.Name("taptionPresentSubtitleSearch")
}

/// IPHNUX1107: the iPhone dock and top bar run the same closures the old tab
/// bar, More menu and transport used (preparation, premium gates, workspace
/// persistence), so only the surface moved.
extension EditorCanvasView {
    /// Every iPhone orientation uses the top bar and the dock (phase 4 brought
    /// landscape over from the earlier tab row).
    var usesPhoneToolDock: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }

    var phoneToolDockActions: PhoneToolDockActions {
        PhoneToolDockActions(
            perform: { performPhoneTool($0) },
            isAvailable: { tool in
                switch tool {
                case .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo:
                    return featureAccessSnapshot.finalCutProjectExport.isVisible
                case .luma:
                    return featureAccessSnapshot.lumaTools.isVisible
                case .voiceInput:
                    return featureAccessSnapshot.voiceTools.isVisible
                default:
                    return true
                }
            },
            isEnabled: { tool in
                switch tool {
                case .slice:
                    return playheadSliceEnabled
                case .erase:
                    return editorInterfaceSettings.playheadEraserTarget == .clip
                        ? playheadEraseResolution.isClipDeleteEnabled
                        : playheadEraseResolution.isSubtitleDeleteEnabled
                case .pencil:
                    return isVideoLoaded || !editorSubtitles.isEmpty
                case .splitClip, .trimClipStart, .trimClipEnd, .moveClipPrevious, .moveClipNext,
                     .marker, .voiceActivity, .cutAnalysis:
                    return isVideoLoaded
                case .voiceInput:
                    return featureAccessSnapshot.voiceTools.isEnabled
                case .settings, .subtitleStyle, .search:
                    return !isDocumentEditingBlocked
                case .closeVideo:
                    return canClosePhoneVideoOrHideClip
                default:
                    return true
                }
            },
            labelOverride: { tool in
                tool == .closeVideo && videoPlayerClipHideTarget != nil
                    ? AppUIStrings.deleteNLEClipButtonTitle
                    : nil
            },
            activeCategoryColor: { category in
                switch category {
                case .voice where voiceScriptState.isActive || voiceInputSpeechSessionState != nil:
                    return effectiveEditorInterfaceSettings.palette.accentAlert
                case .auto where clipAnalysisProgress != nil:
                    return effectiveEditorInterfaceSettings.palette.accentPrimary
                default:
                    return nil
                }
            }
        )
    }

    func phoneTopBar() -> AnyView? {
        guard usesPhoneToolDock else { return nil }
        let trimmed = projectDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? videoState.sourceName : trimmed
        return AnyView(
            PhoneEditorTopBarView(
                title: title,
                // Same rule the key column had: history waits for clip reorder to end.
                canUndo: canUndoSubtitleEdit && !clipReorderModePresentation.isActive,
                canRedo: canRedoSubtitleEdit && !clipReorderModePresentation.isActive,
                hasUnsavedChanges: hasUnsavedPersistenceMetadataChanges,
                onAction: { performPhoneTopBarAction($0) },
                onTitle: isVideoLoaded ? { requestVideoInfo() } : nil
            )
            .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
        )
    }

    func performPhoneTopBarAction(_ action: PhoneTopBarActionID) {
        switch action {
        case .home:
            prepareBottomMenuAction(.exit)
            persistCurrentTimelineWorkspace()
            onExit()
        case .undo:
            _ = onUndoSubtitleEdit()
        case .redo:
            _ = onRedoSubtitleEdit()
        case .save:
            NotificationCenter.default.post(name: .taptionCommitPendingSubtitleTextEdits, object: nil)
            prepareBottomMenuAction(.save)
            persistCurrentTimelineWorkspace()
            onSaveSRT()
        case .export:
            guard !isDocumentEditingBlocked else { return }
            prepareNonTextPopupPresentation("subtitle_style_export")
            prepareBottomMenuAction(.subtitleExport)
            isSubtitleStyleExportPopupPresented = true
        }
    }

    func performPhoneTool(_ tool: PhoneToolID) {
        switch tool {
        case .slice:
            performPlayheadSlice()
        case .erase:
            if editorInterfaceSettings.playheadEraserTarget == .clip {
                performPlayheadEraseClip()
            } else {
                performPlayheadEraseSubtitle()
            }
        case .pencil:
            handlePencilEditModeButtonPressed(
                entrySurface: phoneVerticalSizeClassIsRegular ? .subtitleEditor : .timeline
            )
        case .tabTiming:
            requestTrackpadTabTiming(source: "phone_tool_dock")
        case .splitClip:
            handleNLEClipKeyboardCommand(.splitAtPlayhead)
        case .trimClipStart:
            handleNLEClipKeyboardCommand(.trimLeadingToPlayhead)
        case .trimClipEnd:
            handleNLEClipKeyboardCommand(.trimTrailingToPlayhead)
        case .moveClipPrevious:
            handleNLEClipKeyboardCommand(.movePrevious)
        case .moveClipNext:
            handleNLEClipKeyboardCommand(.moveNext)
        case .marker:
            if let marker = onCreateTimelineMarkerAtFrame(videoState.currentFrame) {
                pendingTimelineMarkerMemo = marker
            }
        case .search:
            NotificationCenter.default.post(name: .taptionPresentSubtitleSearch, object: nil)
        case .chapters:
            prepareNonTextPopupPresentation("chapter_list")
            prepareBottomMenuAction(.youTubeChapters)
            onShowYouTubeChapterList()
        case .autoCaption:
            openAutoCaptionMenu(on: .autoCaption)
        case .voiceActivity:
            openAutoCaptionMenu(on: .vad)
        case .cutAnalysis:
            openAutoCaptionMenu(on: .cut)
        case .speakers:
            openAutoCaptionMenu(on: .speaker)
        case .translation:
            openAutoCaptionMenu(on: .translation)
        case .subtitleStyle:
            guard !isDocumentEditingBlocked else { return }
            prepareNonTextPopupPresentation("subtitle_style")
            prepareBottomMenuAction(.style)
            isSubtitleStylePopupPresented = true
        case .avatarPacks:
            prepareProjectToolSheet("avatar_packs")
            NotificationCenter.default.post(name: .taptionPresentAvatarPackManager, object: nil)
        case .voiceInput:
            prepareBottomMenuAction(.voice)
            handlePrimaryVoiceToolbarAction()
        case .openFiles:
            prepareBottomMenuAction(.openFiles)
            onOpenFiles()
        case .openVideo:
            prepareBottomMenuAction(.openVideo)
            onOpenVideo()
        case .projectOpen:
            prepareBottomMenuNavigationAction()
            onOpenProjectFile()
        case .projectExport:
            prepareNonTextPopupPresentation("project_export")
            prepareBottomMenuNavigationAction()
            onPresentProjectExport()
        case .mediaManager:
            prepareProjectToolSheet("media_manager")
            NotificationCenter.default.post(name: .taptionPresentFinalierMediaManager, object: nil)
        case .reviewPackage:
            prepareProjectToolSheet("review_package")
            NotificationCenter.default.post(name: .taptionPresentReviewPackage, object: nil)
        case .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo:
            prepareBottomMenuAction(.fcpxml)
            guard isPremiumActive else {
                presentPremiumFeaturePrompt(.finalCutProjectExport)
                return
            }
            persistCurrentTimelineWorkspace()
            onExportFCPXML(tool == .fcpxmlIPad ? .ipad : (tool == .fcpxmlMacBook ? .macbook : .excludeVideo))
        case .luma:
            prepareBottomMenuAction(.luma)
            guard isPremiumActive else {
                presentPremiumFeaturePrompt(.lumaTools)
                return
            }
            onExportLuma()
        case .closeVideo:
            guard canClosePhoneVideoOrHideClip else { return }
            _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
            if videoPlayerClipHideTarget != nil {
                onDeleteNLEClipFromVideoPlayer()
            } else {
                onCloseVideo()
            }
        case .settings:
            guard !isDocumentEditingBlocked else { return }
            prepareNonTextPopupPresentation("editor_settings")
            prepareBottomMenuAction(.settings)
            editorSettingsInitialCategory = .control
            onRefreshTemporaryWorkspaceUsage()
            isEditorSettingsPopupPresented = true
        case .help:
            prepareBottomMenuAction(.help)
            onHelp()
        }
    }

    /// PHNCLS1108: the iPad video panel's close button rules, which the iPhone
    /// top bar replaced: hide the focused clip, or close the last one.
    private var canClosePhoneVideoOrHideClip: Bool {
        isVideoLoaded && !isDocumentEditingBlocked
            && (videoPlayerClipHideTarget != nil || allowsVideoPlayerClose)
    }

    /// The cleanup the Project menu ran before opening these sheets, so the
    /// keyboard does not stay up over a bottom sheet.
    private func prepareProjectToolSheet(_ popupName: String) {
        prepareNonTextPopupPresentation(popupName)
        prepareBottomMenuAction(.openProject)
    }

    private func openAutoCaptionMenu(on tab: WaveformVADRunPopupView.Tab) {
        prepareNonTextPopupPresentation("stt_recognition")
        prepareBottomMenuAction(.stt)
        onPrewarmWhisperRecognitionModel()
        autoCaptionMenuInitialTab = tab
        isWhisperRecognitionPopupPresented = true
    }
}
