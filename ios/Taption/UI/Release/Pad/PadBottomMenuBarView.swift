import SwiftUI

struct PadBottomMenuBarView: View {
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

    private let transportButtonSize: CGFloat = 62 * 0.7
    private let transportIconSize: CGFloat = 44 * 0.7
    // Widened for the 7th transport button (scissors); was 430 (6 buttons).
    private let transportReservedWidth: CGFloat = 646 * 0.7 // 9 buttons incl. pencil + eraser (was 574/8-btn)
    private let transportVerticalLift: CGFloat = 12 * 0.7 + 12
    private let transportHorizontalSpacing: CGFloat = 6 * 0.7
    private let landscapeKeyboardEditingTransportScale: CGFloat = 0.9
    private let menuBottomPadding: CGFloat = 4 + 12

    var body: some View {
        GeometryReader { proxy in
            let safeBottomInset = max(0, proxy.safeAreaInsets.bottom)
            let isAtTop =
                editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
                && !locksPlaybackTransportToKeyboardEdge
            let transportLift: CGFloat = {
                if locksPlaybackTransportToKeyboardEdge {
                    return transportVerticalLift + max(0, safeBottomInset - 2)
                }
                if isAtTop {
                    return transportLiftAdjustment - 6
                }
                return transportVerticalLift + max(0, safeBottomInset - 2)
            }()
            let transportScale = locksPlaybackTransportToKeyboardEdge
                ? landscapeKeyboardEditingTransportScale
                : 1
            let transportOffsetY = locksPlaybackTransportToKeyboardEdge
                ? (transportButtonSize * transportScale) - menuBottomPadding - 2
                : -transportLift
            // Owner 07-29 reposition: both lane offsets, so the dashed guide can
            // mark the destination from either side. Disabled while the
            // transport is locked to the keyboard edge, where the stored
            // position is ignored anyway.
            let bottomLaneOffsetY = -(transportVerticalLift + max(0, safeBottomInset - 2))
            let topLaneOffsetY = -(prospectiveTopTransportLiftAdjustment - 6)
            let repositionPlan: WidgetRepositionDragPlan? = {
                guard !locksPlaybackTransportToKeyboardEdge,
                      let onCommitPlaybackWidgetPosition,
                      abs(topLaneOffsetY - bottomLaneOffsetY) > 1 else {
                    return nil
                }
                let destination: EditorInterfaceSettings.PlaybackWidgetPosition =
                    isAtTop ? .bottomOfTouchpad : .topOfTouchpad
                let destinationOffsetY = isAtTop ? bottomLaneOffsetY : topLaneOffsetY
                return WidgetRepositionDragPlan(
                    destinationOffset: destinationOffsetY - transportOffsetY,
                    commit: { onCommitPlaybackWidgetPosition(destination) }
                )
            }()
            let chromeStyle = editorInterfaceSettings.palette

            ZStack {
                BottomMenuStatusLogView(
                    statusMessage: statusMessage,
                    layout: BottomMenuStatusPresentation.padFooterLayout
                )

                if !locksPlaybackTransportToKeyboardEdge {
                    HStack(alignment: .center, spacing: 18) {
                        leftMenuGroup
                        Spacer(minLength: 20)
                        rightMenuGroup
                    }
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity)
                    .position(
                        x: proxy.size.width / 2,
                        y: BottomMenuItemPresentation.mainMenuCenterY(
                            forContainerHeight: proxy.size.height
                        )
                    )
                }

                FooterVideoTransportControlsView(
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    isClipEditTargetActive: isClipEditTargetActive,
                    compact: false,
                    size: transportButtonSize,
                    iconFontSize: transportIconSize,
                    buttonSpacing: transportHorizontalSpacing,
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
                .scaleEffect(transportScale)
                .frame(width: transportReservedWidth * transportScale, alignment: .center)
                .offset(y: transportOffsetY)
            }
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

    private var leftMenuGroup: some View {
        HStack(spacing: 14) {
            // Owner: leftmost-first "Home" (was rightmost "Exit"); the action
            // still routes handleExitRequest -> the durable save-then-home path.
            footerButton(
                .exit,
                AppUIStrings.editorHomeMenuTitle,
                translationKey: MainMenuTranslationKey.home,
                action: onExit
            )
            footerButton(.openFiles, AppUIStrings.openFilesMenuTitle, translationKey: MainMenuTranslationKey.file, action: onOpenFiles)
            footerButton(.openVideo, AppUIStrings.openVideoMenuTitle, translationKey: MainMenuTranslationKey.video, action: onOpenVideo)
            projectMenu
            footerButton(
                .save,
                AppUIStrings.saveMenuTitle,
                translationKey: MainMenuTranslationKey.save,
                overrideColor: selectedMenuID == .save
                    ? BottomMenuSavePresentation.dirtyColor()
                    : nil,
                action: onSaveSRT
            )
        }
    }

    /// Owner P2 #2: chapters became a two-action menu (jump list + YouTube
    /// copy-out), matching the `projectMenu` / `fcpxmlMenu` grammar already used
    /// in this footer. The copy action is the previous single-tap behaviour,
    /// unchanged.
    private var youTubeChaptersMenu: some View {
        Menu {
            Button(uiText(AppUIStrings.chapterListTitle), action: onShowChapterList)
                .accessibilityIdentifier("button.chapters.list")
            Button(uiText(AppUIStrings.chapterCopyMenuTitle), action: onExportYouTubeChapters)
                .accessibilityIdentifier("button.chapters.copy")
        } label: {
            BottomMenuTextLabel(
                title: uiText(AppUIStrings.youTubeChaptersMenuTitle),
                fontSize: 16,
                minWidth: 44,
                minHeight: 34,
                showsPremiumBadge: false
            )
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isEnabled: true,
                        isSelected: selectedMenuID == .youTubeChapters,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34))
        }
        .accessibilityLabel(uiText(AppUIStrings.youTubeChaptersMenuTitle))
        .accessibilityIdentifier("button.youtube_chapters")
    }

    private var projectMenu: some View {
        Menu {
            Button(uiText(AppUIStrings.projectMenuExport)) { onPresentProjectExport() }
            Button(uiText(AppUIStrings.projectMenuImport)) { onImportProjectFile() }
            Button(uiText(AppUIStrings.projectMenuOpen)) { onOpenProjectFile() }
        } label: {
            BottomMenuTextLabel(
                title: uiText(AppUIStrings.projectMenuTitle),
                fontSize: 16,
                minWidth: 44,
                minHeight: 34,
                showsPremiumBadge: false
            )
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isEnabled: true,
                        isSelected: selectedMenuID == .openProject,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34))
        }
        .accessibilityLabel(uiText(AppUIStrings.projectMenuTitle))
        .accessibilityIdentifier("button.project_menu")
    }

    private var fcpxmlMenu: some View {
        Menu {
            Button(uiText(AppUIStrings.fcpxmlExportIPadMenuTitle)) {
                onExportFCPXML(.ipad)
            }
            Button(uiText(AppUIStrings.fcpxmlExportMacBookMenuTitle)) {
                onExportFCPXML(.macbook)
            }
            Button(uiText(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle)) {
                onExportFCPXML(.excludeVideo)
            }
        } label: {
            BottomMenuTextLabel(
                title: uiText(AppUIStrings.fcpxmlExportMenuTitle),
                fontSize: 16,
                minWidth: 44,
                minHeight: 34,
                showsPremiumBadge: !isPremiumActive
            )
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isEnabled: true,
                        isSelected: selectedMenuID == .fcpxml,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34))
        }
        .accessibilityLabel(uiText(AppUIStrings.fcpxmlExportMenuTitle))
        .accessibilityIdentifier("button.fcpxml")
    }

    private var lumaMenu: some View {
        BottomMenuTextButton(
            itemID: .luma,
            title: uiText(AppUIStrings.lumaMenuTitle),
            showsPremiumBadge: !isPremiumActive,
            selectedMenuID: selectedMenuID,
            accessibilityID: "button.luma",
            compactMenuFontSize: 16,
            minHeight: 34,
            action: onExportLuma
        )
    }

    private var rightMenuGroup: some View {
        HStack(spacing: 14) {
            if showsVoiceMenu {
                footerButton(
                    .voice,
                    AppUIStrings.voiceMenuTitle,
                    isEnabled: isVoiceEnabled,
                    overrideColor: voiceIndicatorColor,
                    showsPremiumBadge: !isPremiumActive,
                    action: onVoice
                )
            }
            // Owner 07-29: chapters sits immediately right of 음성 and is
            // always present — it is the only place the feature is explained,
            // so it may not be gated on a chapter already existing.
            youTubeChaptersMenu
            footerButton(
                .style,
                AppUIStrings.styleMenuTitle,
                translationKey: MainMenuTranslationKey.caption,
                action: onStyle
            )
            STTRecognitionMenuButton(
                state: whisperRecognitionMenuState,
                showsSTT2CandidateControls: showsSTT2CandidateControls,
                selectedMenuID: selectedMenuID,
                showsInlineProgress: BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: false),
                onPresentMenu: onSTTRecognitionMenu
            )
            footerButton(
                .vad,
                AppUIStrings.videoAnalysisMenuTitle,
                // Progress is shown by the label text filling blue left→right
                // (progressTint below); keep the base text neutral while running
                // so the fill reads (a solid-blue base would hide it).
                progressFraction: clipAnalysisProgress,
                progressAccessibilityID: "progress.video_analysis",
                progressTint: editorInterfaceSettings.palette.accentPrimary,
                action: onVADMenu
            )
            footerButton(.settings, AppUIStrings.settingsMenuTitle, translationKey: MainMenuTranslationKey.settings, action: onSettings)
            footerButton(.help, AppUIStrings.helpMenuTitle, translationKey: MainMenuTranslationKey.help, action: onHelp)
        }
    }

    private func footerButton(
        _ itemID: BottomMenuItemID,
        _ title: String,
        translationKey: String? = nil,
        isEnabled: Bool = true,
        overrideColor: Color? = nil,
        showsPremiumBadge: Bool = false,
        backgroundColor: Color? = nil,
        borderColor: Color? = nil,
        progressFraction: Double? = nil,
        progressAccessibilityID: String? = nil,
        // Default argument expressions cannot reach the SwiftUI environment,
        // so this reads the process-wide theme mirror like BottomMenuTextButton does.
        progressTint: Color = EditorAccentThemeRuntime.currentTheme.darkAccent,
        action: @escaping () -> Void
    ) -> some View {
        BottomMenuTextButton(
            itemID: itemID,
            title: uiText(title, key: translationKey),
            isEnabled: isEnabled,
            overrideColor: overrideColor,
            showsPremiumBadge: showsPremiumBadge,
            selectedMenuID: selectedMenuID,
            accessibilityID: "button.\(itemID.rawValue)",
            compactMenuFontSize: 16,
            minHeight: 34,
            backgroundColor: backgroundColor,
            borderColor: borderColor,
            progressFraction: progressFraction,
            progressAccessibilityID: progressAccessibilityID,
            progressTint: progressTint,
            action: action
        )
    }

    private func uiText(_ source: String, key: String? = nil) -> String {
        guard let key else { return appUILocalization.text(source) }
        return appUILocalization.text(key: key, source: source)
    }

    private var voiceIndicatorColor: Color? {
        guard isVoiceScriptModeActive else { return nil }
        let base = editorInterfaceSettings.palette.accentAlert
        guard isVoiceScriptRecordingActive else {
            return base
        }
        return base.opacity(voiceBlinkActive ? 0.98 : 0.52)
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
