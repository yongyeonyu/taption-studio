import SwiftUI

/// Phone-only main menu shown before Canvas in the video widget. It owns the
/// same project/editor actions as the footer menu, but lives in the topmost
/// video overlay so playback gestures can never intercept its first touch.
struct PhoneVideoOverlayMainMenuButton: View {
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    var onImportProjectFile: () -> Void = {}
    var onPresentProjectExport: () -> Void = {}
    let onSave: () -> Void
    let showsFCPXMLMenu: Bool
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let showsLumaMenu: Bool
    let onExportLuma: () -> Void
    var onExportYouTubeChapters: () -> Void = {}
    var onShowChapterList: () -> Void = {}
    let showsVoiceMenu: Bool
    let isVoiceEnabled: Bool
    let onVoice: () -> Void
    let onStyle: () -> Void
    let onAutoCaption: () -> Void
    let onVideoAnalysis: () -> Void
    let onSettings: () -> Void
    let onHelp: () -> Void
    let onExit: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Menu {
            Button(text(AppUIStrings.openFilesMenuTitle, key: "menu.file"), action: onOpenFiles)
            Button(text(AppUIStrings.openVideoMenuTitle, key: "menu.video"), action: onOpenVideo)
            projectMenu
            Button(text(AppUIStrings.saveMenuTitle, key: "menu.save"), action: onSave)
            if showsFCPXMLMenu {
                Menu(text(AppUIStrings.fcpxmlExportMenuTitle)) {
                    Button(text(AppUIStrings.fcpxmlExportIPadMenuTitle)) { onExportFCPXML(.ipad) }
                    Button(text(AppUIStrings.fcpxmlExportMacBookMenuTitle)) { onExportFCPXML(.macbook) }
                    Button(text(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle)) { onExportFCPXML(.excludeVideo) }
                }
            }
            if showsLumaMenu {
                Button(text(AppUIStrings.lumaMenuTitle), action: onExportLuma)
            }
            Divider()
            if showsVoiceMenu {
                Button(text(AppUIStrings.voiceMenuTitle), action: onVoice)
                    .disabled(!isVoiceEnabled)
            }
            // Owner 07-29: directly after 음성, and never conditional.
            Menu(text(AppUIStrings.youTubeChaptersMenuTitle)) {
                Button(text(AppUIStrings.chapterListTitle), action: onShowChapterList)
                    .accessibilityIdentifier("button.chapters.list")
                Button(text(AppUIStrings.chapterCopyMenuTitle), action: onExportYouTubeChapters)
                    .accessibilityIdentifier("button.chapters.copy")
            }
            .accessibilityIdentifier("button.youtube_chapters")
            Button(text(AppUIStrings.styleMenuTitle, key: "menu.caption"), action: onStyle)
            Button(text(AppUIStrings.sttMenuTitle, key: "menu.stt"), action: onAutoCaption)
            Button(text(AppUIStrings.videoAnalysisMenuTitle), action: onVideoAnalysis)
            Button(
                text(AppUIStrings.editorHomeMenuTitle, key: "menu.home"),
                action: onExit
            )
            Divider()
            Button(text(AppUIStrings.settingsMenuTitle, key: "menu.settings"), action: onSettings)
            Button(text(AppUIStrings.helpMenuTitle, key: "menu.help"), action: onHelp)
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(
                    width: EditorCloseIndicatorVisualContract.hitTargetSize,
                    height: EditorCloseIndicatorVisualContract.hitTargetSize
                )
                .background(editorInterfaceSettings.palette.panelBackground.opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel(appUILocalization.text("Menu"))
        .accessibilityIdentifier("button.phone.video_overlay_menu")
    }

    private func text(_ source: String, key: String? = nil) -> String {
        guard let key else { return appUILocalization.text(source) }
        return appUILocalization.text(key: key, source: source)
    }

    private var projectMenu: some View {
        Menu(text(AppUIStrings.projectMenuTitle, key: "menu.project")) {
            Button(text(AppUIStrings.projectMenuExport), action: onPresentProjectExport)
            Button(text(AppUIStrings.projectMenuImport), action: onImportProjectFile)
            Button(text(AppUIStrings.projectMenuOpen), action: onOpenProjectFile)
        }
    }
}

struct PhoneBottomMenuBarView: View {
    private enum MainMenuTranslationKey {
        static let file = "menu.file"
        static let video = "menu.video"
        static let project = "menu.project"
        static let save = "menu.save"
        static let caption = "menu.caption"
        static let settings = "menu.settings"
        static let help = "menu.help"
        static let exit = "menu.exit"
        static let home = "menu.home"
    }

    let statusMessage: String
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    var onImportProjectFile: () -> Void = {}
    var onPresentProjectExport: () -> Void = {}
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    let showsSTT2CandidateControls: Bool
    let onSTTRecognitionMenu: () -> Void
    let onVADMenu: () -> Void
    var isVideoAnalysisRunning = false
    /// Determinate clip-analysis progress, forwarded from the shared bottom bar
    /// for parity with the iPad layout. The phone surfaces Video Analysis inside
    /// the overflow menu (as it does Auto Caption), so there is no inline button
    /// to host a bar; `isVideoAnalysisRunning` drives the blue menu-icon tint
    /// instead.
    var clipAnalysisProgress: Double? = nil
    let onVoice: () -> Void
    let onSettings: () -> Void
    let isVoiceEnabled: Bool
    let showsVoiceMenu: Bool
    let showsFCPXMLMenu: Bool
    let showsLumaMenu: Bool
    let isVoiceScriptModeActive: Bool
    let isVoiceScriptRecordingActive: Bool
    let isVideoLoaded: Bool
    let isPlaying: Bool
    var isClipEditTargetActive = false
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTabTiming: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    var onSlice: () -> Void = {}
    var isSliceEnabled: Bool = false
    var onToggleSliceTarget: (() -> Void)? = nil
    var isEditActionEnabled: Bool = false
    var isEditModeActive: Bool = false
    var onToggleEditMode: (() -> Void)? = nil
    var isEraseClipActionEnabled: Bool = false
    var isEraseSubtitleActionEnabled: Bool = false
    var onEraseClipSegment: (() -> Void)? = nil
    var onEraseSubtitleSegment: (() -> Void)? = nil
    let onSaveSRT: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: () -> Void
    var onExportYouTubeChapters: () -> Void = {}
    var onShowChapterList: () -> Void = {}
    let onStyle: () -> Void
    let isPremiumActive: Bool
    let transportLiftAdjustment: CGFloat
    var prospectiveTopTransportLiftAdjustment: CGFloat = 0
    var onCommitPlaybackWidgetPosition: ((EditorInterfaceSettings.PlaybackWidgetPosition) -> Void)? = nil
    let locksPlaybackTransportToKeyboardEdge: Bool
    var selectedMenuID: BottomMenuItemID?
    let onHelp: () -> Void
    let onExit: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var voiceBlinkActive = false
    @State private var voiceBlinkTimer: Timer?

    private let compactTransportButtonSize: CGFloat = 58 * 0.7
    private let expandedTransportButtonSize: CGFloat = 62 * 0.7
    private let compactTransportIconSize: CGFloat = 42 * 0.7
    private let expandedTransportIconSize: CGFloat = 44 * 0.7
    private let compactBarVerticalPadding: CGFloat = 2
    private let expandedBarVerticalPadding: CGFloat = 2
    private let compactBarBottomPadding: CGFloat = 4 + 12
    private let expandedBarBottomPadding: CGFloat = 4 + 12
    private let compactMenuBottomPadding: CGFloat = 4 + 12
    private let expandedMenuBottomPadding: CGFloat = 4 + 12
    // Widened per button: 406/430 (6) -> 474/502 (7, scissors) -> 542/574
    // (8, pencil — review C1) -> 610/646 (9, eraser menu).
    private let compactTransportReserveWidth: CGFloat = 610 * 0.7
    private let expandedTransportReserveWidth: CGFloat = 646 * 0.7
    private let compactTransportVerticalLift: CGFloat = 8 * 0.7 + 12
    private let expandedTransportVerticalLift: CGFloat = 12 * 0.7 + 12
    private let compactTransportHorizontalSpacing: CGFloat = 5 * 0.7
    private let expandedTransportHorizontalSpacing: CGFloat = 6 * 0.7
    private let footerSideButtonSize: CGFloat = 30

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 520
            let transportReservedWidth: CGFloat = compact ? compactTransportReserveWidth : expandedTransportReserveWidth
            let transportButtonSize: CGFloat = compact ? compactTransportButtonSize : expandedTransportButtonSize
            let transportIconSize: CGFloat = compact ? compactTransportIconSize : expandedTransportIconSize
            let barVerticalPadding: CGFloat = compact ? compactBarVerticalPadding : expandedBarVerticalPadding
            let barBottomPadding: CGFloat = compact ? compactBarBottomPadding : expandedBarBottomPadding
            let menuBottomPadding: CGFloat = compact ? compactMenuBottomPadding : expandedMenuBottomPadding
            let safeBottomInset = max(0, proxy.safeAreaInsets.bottom)
            // The top-of-touchpad transport already uses the complete trackpad
            // lift. Applying the home-indicator inset again pulls it upward over
            // the global canvas. Bottom/keyboard-edge placement still keeps the
            // original safe-area lift.
            let usesTopPlaybackLane = transportLiftAdjustment > 0
                && !locksPlaybackTransportToKeyboardEdge
            let safeAreaTransportLift = usesTopPlaybackLane
                ? 0
                : max(0, safeBottomInset - 2)
            let baseTransportLift = usesTopPlaybackLane
                ? 0
                : (compact ? compactTransportVerticalLift : expandedTransportVerticalLift)
            let placementTransportLift: CGFloat = {
                guard !locksPlaybackTransportToKeyboardEdge else { return 0 }
                guard usesTopPlaybackLane else { return transportLiftAdjustment }
                return max(
                    0,
                    transportLiftAdjustment
                        - TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
                )
            }()
            let transportVerticalLift = baseTransportLift
                + placementTransportLift
                + safeAreaTransportLift
            // Owner 07-29 reposition: rebuild BOTH lane lifts with the same
            // formula above so the dashed destination rule is exact from either
            // side. The transport is offset by `-lift`, so a larger lift is a
            // smaller (higher) y.
            let topLaneLift = max(
                0,
                prospectiveTopTransportLiftAdjustment
                    - TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
            )
            let bottomLaneLift = (compact ? compactTransportVerticalLift : expandedTransportVerticalLift)
                + max(0, safeBottomInset - 2)
            let repositionPlan: WidgetRepositionDragPlan? = {
                guard !locksPlaybackTransportToKeyboardEdge,
                      let onCommitPlaybackWidgetPosition,
                      abs(topLaneLift - bottomLaneLift) > 1 else {
                    return nil
                }
                let destination: EditorInterfaceSettings.PlaybackWidgetPosition =
                    usesTopPlaybackLane ? .bottomOfTouchpad : .topOfTouchpad
                let destinationLift = usesTopPlaybackLane ? bottomLaneLift : topLaneLift
                return WidgetRepositionDragPlan(
                    destinationOffset: transportVerticalLift - destinationLift,
                    commit: { onCommitPlaybackWidgetPosition(destination) }
                )
            }()
            let chromeStyle = editorInterfaceSettings.palette

            ZStack {
                BottomMenuStatusLogView(statusMessage: statusMessage)

                if compact {
                    ZStack {
                        HStack {
                            overflowMenuButton
                            Spacer(minLength: 0)
                            footerExitButton
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 2)
                        .padding(.bottom, menuBottomPadding)
                        // Nine compact transport buttons span beneath the side
                        // controls on narrow phones. Keep File / Exit as the
                        // touch owner where those frames overlap.
                        .zIndex(1)

                        FooterVideoTransportControlsView(
                            isVideoLoaded: isVideoLoaded,
                            isPlaying: isPlaying,
                            isClipEditTargetActive: isClipEditTargetActive,
                            compact: true,
                            size: transportButtonSize,
                            iconFontSize: transportIconSize,
                            buttonSpacing: compact ? compactTransportHorizontalSpacing : expandedTransportHorizontalSpacing,
                            onJumpBackward: onJumpBackward,
                            onStepBackwardFrame: onStepBackwardFrame,
                            onTogglePlayback: onTogglePlayback,
                            onTabTiming: onTabTiming,
                            onStepForwardFrame: onStepForwardFrame,
                            onJumpForward: onJumpForward,
                            onSlice: onSlice,
                            isSliceEnabled: isSliceEnabled,
                            onToggleSliceTarget: onToggleSliceTarget,
                            isEditActionEnabled: isEditActionEnabled,
                            isEditModeActive: isEditModeActive,
                            onToggleEditMode: onToggleEditMode,
                            isEraseClipActionEnabled: isEraseClipActionEnabled,
                            isEraseSubtitleActionEnabled: isEraseSubtitleActionEnabled,
                            onEraseClipSegment: onEraseClipSegment,
                            onEraseSubtitleSegment: onEraseSubtitleSegment,
                            repositionPlan: repositionPlan
                        )
                        .frame(width: transportReservedWidth, alignment: .center)
                        .offset(y: -transportVerticalLift)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                } else {
                    ZStack {
                        HStack {
                            overflowMenuButton
                            Spacer(minLength: 0)
                            footerExitButton
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                        .padding(.bottom, menuBottomPadding)
                        .frame(maxWidth: .infinity, alignment: .bottom)
                        .zIndex(1)

                        FooterVideoTransportControlsView(
                            isVideoLoaded: isVideoLoaded,
                            isPlaying: isPlaying,
                            isClipEditTargetActive: isClipEditTargetActive,
                            compact: false,
                            size: transportButtonSize,
                            iconFontSize: transportIconSize,
                            buttonSpacing: compact ? compactTransportHorizontalSpacing : expandedTransportHorizontalSpacing,
                            onJumpBackward: onJumpBackward,
                            onStepBackwardFrame: onStepBackwardFrame,
                            onTogglePlayback: onTogglePlayback,
                            onTabTiming: onTabTiming,
                            onStepForwardFrame: onStepForwardFrame,
                            onJumpForward: onJumpForward,
                            onSlice: onSlice,
                            isSliceEnabled: isSliceEnabled,
                            onToggleSliceTarget: onToggleSliceTarget,
                            isEditActionEnabled: isEditActionEnabled,
                            isEditModeActive: isEditModeActive,
                            onToggleEditMode: onToggleEditMode,
                            isEraseClipActionEnabled: isEraseClipActionEnabled,
                            isEraseSubtitleActionEnabled: isEraseSubtitleActionEnabled,
                            onEraseClipSegment: onEraseClipSegment,
                            onEraseSubtitleSegment: onEraseSubtitleSegment,
                            repositionPlan: repositionPlan
                        )
                        .frame(width: transportReservedWidth, alignment: .center)
                        .offset(y: -transportVerticalLift)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            .padding(.horizontal, compact ? 14 : 28)
            .padding(.top, barVerticalPadding)
            .padding(.bottom, barBottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(chromeStyle.panelBackground)
        }
        .onAppear(perform: updateVoiceBlinking)
        .onChange(of: isVoiceScriptModeActive) { _, _ in
            updateVoiceBlinking()
        }
        .onChange(of: isVoiceScriptRecordingActive) { _, _ in
            updateVoiceBlinking()
        }
        .onDisappear {
            voiceBlinkTimer?.invalidate()
            voiceBlinkTimer = nil
            voiceBlinkActive = false
        }
    }

    private func uiText(_ source: String, key: String? = nil) -> String {
        guard let key else { return appUILocalization.text(source) }
        return appUILocalization.text(key: key, source: source)
    }

    private var overflowMenuButton: some View {
        Menu {
            Button(uiText(AppUIStrings.openFilesMenuTitle, key: MainMenuTranslationKey.file), action: onOpenFiles)
            Button(uiText(AppUIStrings.openVideoMenuTitle, key: MainMenuTranslationKey.video), action: onOpenVideo)
            Menu(uiText(AppUIStrings.projectMenuTitle, key: MainMenuTranslationKey.project)) {
                Button(uiText(AppUIStrings.projectMenuExport), action: onPresentProjectExport)
                Button(uiText(AppUIStrings.projectMenuImport), action: onImportProjectFile)
                Button(uiText(AppUIStrings.projectMenuOpen), action: onOpenProjectFile)
            }
            Button(uiText(AppUIStrings.saveMenuTitle, key: MainMenuTranslationKey.save), action: onSaveSRT)
            if showsFCPXMLMenu {
                Menu(uiText(AppUIStrings.fcpxmlExportMenuTitle)) {
                    Button(uiText(AppUIStrings.fcpxmlExportIPadMenuTitle)) {
                        onExportFCPXML(.ipad)
                    }
                    Button(uiText(AppUIStrings.fcpxmlExportMacBookMenuTitle)) {
                        onExportFCPXML(.macbook)
                    }
                    Button(uiText(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle)) {
                        onExportFCPXML(.excludeVideo)
                    }
                }
            }
            if showsLumaMenu {
                Button(uiText(AppUIStrings.lumaMenuTitle), action: onExportLuma)
            }
            Divider()
            if showsVoiceMenu {
                Button(uiText(AppUIStrings.voiceMenuTitle), action: onVoice)
                    .disabled(!isVoiceEnabled)
            }
            // Owner 07-29: directly after 음성, and never conditional.
            Menu(uiText(AppUIStrings.youTubeChaptersMenuTitle)) {
                Button(uiText(AppUIStrings.chapterListTitle), action: onShowChapterList)
                    .accessibilityIdentifier("button.chapters.list")
                Button(uiText(AppUIStrings.chapterCopyMenuTitle), action: onExportYouTubeChapters)
                    .accessibilityIdentifier("button.chapters.copy")
            }
            .accessibilityIdentifier("button.youtube_chapters")
            Button(uiText(AppUIStrings.styleMenuTitle, key: MainMenuTranslationKey.caption), action: onStyle)
            Button(uiText(AppUIStrings.sttMenuTitle, key: "menu.stt"), action: onSTTRecognitionMenu)
            Button(uiText(AppUIStrings.videoAnalysisMenuTitle), action: onVADMenu)
            Button(
                uiText(AppUIStrings.editorHomeMenuTitle, key: MainMenuTranslationKey.home),
                action: onExit
            )
            Divider()
            Button(uiText(AppUIStrings.settingsMenuTitle, key: MainMenuTranslationKey.settings), action: onSettings)
            Button(uiText(AppUIStrings.helpMenuTitle, key: MainMenuTranslationKey.help), action: onHelp)
        } label: {
            VStack(spacing: 1) {
                Image(systemName: "folder")
                    .font(.system(size: 14, weight: .semibold))
                Text(uiText(AppUIStrings.openFilesMenuTitle, key: MainMenuTranslationKey.file))
                    .font(.system(size: 8, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(menuIconAccentColor ?? editorInterfaceSettings.palette.primaryText)
            .frame(width: 44, height: footerSideButtonSize)
            .contentShape(Rectangle())
        } primaryAction: {
            onOpenFiles()
        }
        .accessibilityLabel(uiText(AppUIStrings.openFilesMenuTitle, key: MainMenuTranslationKey.file))
        .accessibilityIdentifier(AppUIStrings.openFilesMenuTitle)
    }

    private func sttRecognitionMenuButton(compact: Bool) -> some View {
        STTRecognitionMenuButton(
            state: whisperRecognitionMenuState,
            showsSTT2CandidateControls: showsSTT2CandidateControls,
            selectedMenuID: selectedMenuID,
            compact: compact,
            showsInlineProgress: BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: true),
            onPresentMenu: onSTTRecognitionMenu
        )
    }

    private var footerExitButton: some View {
        BottomMenuTextButton(
            itemID: .exit,
            title: uiText(AppUIStrings.editorHomeMenuTitle, key: MainMenuTranslationKey.home),
            selectedMenuID: selectedMenuID,
            accessibilityID: "button.exit",
            compactMenuFontSize: 15,
            minHeight: footerSideButtonSize,
            action: onExit
        )
    }

    private var voiceIndicatorColor: Color? {
        guard isVoiceScriptModeActive else { return nil }
        let base = editorInterfaceSettings.palette.accentAlert
        guard isVoiceScriptRecordingActive else {
            return base
        }
        return base.opacity(voiceBlinkActive ? 0.98 : 0.52)
    }

    private var menuIconAccentColor: Color? {
        if isVoiceScriptModeActive {
            return voiceIndicatorColor
        }
        if isVideoAnalysisRunning {
            return editorInterfaceSettings.palette.accentPrimary
        }
        if selectedMenuID == .save {
            return BottomMenuSavePresentation.dirtyColor()
        }
        guard let selectedMenuID, selectedMenuID != .exit else { return nil }
        return BottomMenuItemPresentation.selectedColor(
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
    }

    private func updateVoiceBlinking() {
        voiceBlinkTimer?.invalidate()
        voiceBlinkTimer = nil
        guard isVoiceScriptModeActive, isVoiceScriptRecordingActive else {
            voiceBlinkActive = false
            return
        }
        voiceBlinkActive = true
        voiceBlinkTimer = Timer.scheduledTimer(withTimeInterval: 0.62, repeats: true) { _ in
            voiceBlinkActive.toggle()
        }
    }
}
