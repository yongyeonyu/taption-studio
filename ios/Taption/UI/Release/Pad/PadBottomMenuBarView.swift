import SwiftUI
import TaptionBottomMenuKit

struct PadBottomMenuBarView: View {
    private enum MainMenuTranslationKey {
        static let file = "menu.file"
        static let video = "menu.video"
        static let save = "menu.save"
        static let caption = "menu.caption"
        static let settings = "menu.settings"
        static let help = "menu.help"
        static let home = "menu.home"
    }

    let statusMessage: String
    var isPortraitMode = false
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    let onProjectMenuPopup: () -> Void
    var onImportProjectFile: () -> Void = {}
    var onPresentProjectExport: () -> Void = {}
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    let showsSTT2CandidateControls: Bool
    /// Opens the merged 자동 자막 menu; the standalone 영상 분석 button it
    /// replaced is gone.
    let onSTTRecognitionMenu: () -> Void
    var isVideoAnalysisRunning = false
    var clipAnalysisProgress: Double? = nil
    let onVoice: () -> Void
    let onSettings: () -> Void
    let isVoiceEnabled: Bool
    let showsVoiceMenu: Bool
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
    var isSliceMergeAction = false
    var onToggleSliceTarget: (() -> Void)? = nil
    var isEditActionEnabled: Bool = false
    var isEditModeActive: Bool = false
    var onToggleEditMode: (() -> Void)? = nil
    var isEraseClipActionEnabled: Bool = false
    var isEraseSubtitleActionEnabled: Bool = false
    var onEraseClipSegment: (() -> Void)? = nil
    var onEraseSubtitleSegment: (() -> Void)? = nil
    var onEraserTargetChanged: ((TimelineSliceEditTarget) -> Void)? = nil
    let onSaveSRT: () -> Void
    let onSubtitleStyleExport: () -> Void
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
            let playbackWidgetPosition = editorInterfaceSettings.playbackWidgetPosition
            let isAtTop = playbackWidgetPosition.usesTopPlaybackLane
                && !locksPlaybackTransportToKeyboardEdge
            let transportScale = locksPlaybackTransportToKeyboardEdge
                ? landscapeKeyboardEditingTransportScale
                : 1
            // Owner 07-29 reposition: both lane offsets, so the dashed guide can
            // mark every destination from either side. The three new offsets
            // are exact half/full rendered-widget-height steps.
            let bottomLaneOffsetY = -(transportVerticalLift + max(0, safeBottomInset - 2))
            let resolvedTopLiftAdjustment = prospectiveTopTransportLiftAdjustment > 0
                ? prospectiveTopTransportLiftAdjustment
                : transportLiftAdjustment
            let topLaneOffsetY = -(resolvedTopLiftAdjustment - 6)
            let playbackWidgetHeight = WidgetRepositionGesturePolicy.playbackWidgetHeight(
                buttonSize: transportButtonSize
            )
            let absolutePositionOffsets = Dictionary(uniqueKeysWithValues:
                EditorInterfaceSettings.PlaybackWidgetPosition.allCases.map { position in
                    (
                        position,
                        WidgetRepositionGesturePolicy.playbackWidgetOffset(
                            slot: position.repositionSlot,
                            topLaneOffset: topLaneOffsetY,
                            bottomLaneOffset: bottomLaneOffsetY,
                            widgetHeight: playbackWidgetHeight
                        )
                    )
                }
            )
            let supportsFivePlaybackSlots = WidgetRepositionGesturePolicy
                .supportsFivePlaybackSlots(
                    topLaneOffset: topLaneOffsetY,
                    bottomLaneOffset: bottomLaneOffsetY,
                    widgetHeight: playbackWidgetHeight
                )
            let selectedPositionOffsetY = supportsFivePlaybackSlots
                ? (absolutePositionOffsets[playbackWidgetPosition] ?? topLaneOffsetY)
                : (playbackWidgetPosition.usesTopPlaybackLane
                    ? topLaneOffsetY
                    : bottomLaneOffsetY)
            let transportOffsetY = locksPlaybackTransportToKeyboardEdge
                ? (transportButtonSize * transportScale) - menuBottomPadding - 2
                : selectedPositionOffsetY
            let repositionPlan: WidgetRepositionDragPlan? = {
                guard !locksPlaybackTransportToKeyboardEdge,
                      supportsFivePlaybackSlots,
                      let onCommitPlaybackWidgetPosition,
                      topLaneOffsetY != bottomLaneOffsetY else {
                    return nil
                }
                return WidgetRepositionDragPlan(
                    currentPosition: playbackWidgetPosition,
                    positionOffsets: absolutePositionOffsets.mapValues {
                        $0 - transportOffsetY
                    },
                    commit: onCommitPlaybackWidgetPosition
                )
            }()
            let chromeStyle = editorInterfaceSettings.palette

            let statusLogLayout = BottomMenuStatusPresentation.padFooterLayout
            // The transport's own rect in this band's space. It is the one
            // control that can reach down onto the strip, and only while it is
            // locked to the keyboard edge, so the strip yields to the measured
            // rect rather than to a re-derived lane guess.
            let transportRenderedHeight = transportButtonSize * transportScale
            let transportTopY = proxy.size.height / 2
                + transportOffsetY
                - transportRenderedHeight / 2
            let statusLogStripCenterY = BottomMenuStatusPresentation.touchWidgetStripCenterY(
                layout: statusLogLayout,
                bandHeight: proxy.size.height,
                transportTopY: transportTopY,
                transportBottomY: transportTopY + transportRenderedHeight
            )
            let statusLogStripLane = BottomMenuStatusPresentation.touchWidgetStripPlacementLane(
                layout: statusLogLayout,
                bandHeight: proxy.size.height,
                transportTopY: transportTopY,
                transportBottomY: transportTopY + transportRenderedHeight
            )

            ZStack {
                // Owner (build 36 revision): the log is back inside this band —
                // horizontally centered, anchored to the band's BOTTOM edge
                // (가운데 아래). It is the first child of the ZStack, so the menu
                // labels and the transport always draw over it, and the centered
                // column it occupies is the bar's own empty gap between the left
                // and right menu groups.
                BottomMenuStatusLogView(
                    statusMessage: statusMessage,
                    isPortraitMode: isPortraitMode,
                    layout: statusLogLayout
                )
                .frame(
                    width: BottomMenuStatusPresentation.touchWidgetStripWidth(
                        bandWidth: proxy.size.width
                    ),
                    height: BottomMenuStatusPresentation.touchWidgetStripHeight(
                        layout: statusLogLayout
                    )
                )
                .position(
                    x: BottomMenuStatusPresentation.touchWidgetStripCenterX(
                        bandWidth: proxy.size.width
                    ),
                    y: statusLogStripCenterY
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
                    isSliceMergeAction: isSliceMergeAction,
                    onToggleSliceTarget: onToggleSliceTarget,
                    isEditActionEnabled: isEditActionEnabled,
                    isEditModeActive: isEditModeActive,
                    onToggleEditMode: onToggleEditMode,
                    isEraseClipActionEnabled: isEraseClipActionEnabled,
                    isEraseSubtitleActionEnabled: isEraseSubtitleActionEnabled,
                    onEraseClipSegment: onEraseClipSegment,
                    onEraseSubtitleSegment: onEraseSubtitleSegment,
                    onEraserTargetChanged: onEraserTargetChanged,
                    shuttleGuidePlacement: isAtTop ? .below : .above,
                    repositionPlan: repositionPlan
                )
                .scaleEffect(transportScale)
                .frame(width: transportReservedWidth * transportScale, alignment: .center)
                .offset(y: transportOffsetY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(chromeStyle.bottomMenuBackground)
            // Owner 10-step items 7+8: one row per LANE change of the status
            // log. `onAppear` + `onChange` are the dedupe, so a resting layout
            // pass never reaches the writer at all.
            .onAppear {
                recordStatusLogStripPlacement(
                    lane: statusLogStripLane,
                    bandHeight: proxy.size.height,
                    stripCenterY: statusLogStripCenterY,
                    layout: statusLogLayout,
                    transportTopY: transportTopY,
                    transportBottomY: transportTopY + transportRenderedHeight
                )
            }
            .onChange(of: statusLogStripLane) { _, lane in
                recordStatusLogStripPlacement(
                    lane: lane,
                    bandHeight: proxy.size.height,
                    stripCenterY: statusLogStripCenterY,
                    layout: statusLogLayout,
                    transportTopY: transportTopY,
                    transportBottomY: transportTopY + transportRenderedHeight
                )
            }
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

    private func recordStatusLogStripPlacement(
        lane: BottomMenuStatusPresentation.StripPlacementLane,
        bandHeight: CGFloat,
        stripCenterY: CGFloat,
        layout: BottomMenuStatusPresentation.Layout,
        transportTopY: CGFloat,
        transportBottomY: CGFloat
    ) {
        BottomMenuStatusStripPlacementDiagnostics.shared.recordPlacement(
            lane: lane,
            bandHeight: bandHeight,
            stripCenterY: stripCenterY,
            stripHeight: BottomMenuStatusPresentation.touchWidgetStripHeight(
                layout: layout
            ),
            transportTopY: transportTopY,
            transportBottomY: transportBottomY,
            surface: "pad_bottom_menu"
        )
    }

    private var leftMenuGroup: some View {
        HStack(spacing: 14) {
            ForEach(PadBottomMenuCatalog.leftItemIDs, id: \.rawValue) { itemID in
                padMenuItem(itemID)
            }
        }
    }

    /// Owner 07-30: "챕터에 유튜브용 복사 메뉴는 삭제. 중복" — the YouTube
    /// copy-out moved into the chapter list itself, so this stopped being a
    /// two-action menu and became a one-tap button onto that list. The list is
    /// now the single place chapters are read, jumped to and copied from.
    private var youTubeChaptersMenu: some View {
        Button {
            BottomMenuTapDiagnostics.recordTap(
                menuID: .youTubeChapters,
                isEnabled: true,
                isSelected: selectedMenuID == .youTubeChapters,
                surface: "pad_bottom_menu"
            )
            onShowChapterList()
        } label: {
            BottomMenuTextLabel(
                title: uiText(AppUIStrings.youTubeChaptersMenuTitle),
                iconDescriptor: BottomMenuIconCatalog.descriptor(
                    for: .youTubeChapters,
                    isSelected: selectedMenuID == .youTubeChapters
                ),
                fontSize: TaptionButtonFamily.menuBarItem.metrics.fontSize,
                minWidth: TaptionControlMetrics.minimumTouchTargetHeight,
                minHeight: TaptionButtonFamily.menuBarItem.metrics.visibleHeight,
                showsPremiumBadge: false
            )
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isSelected: selectedMenuID == .youTubeChapters,
                        whiteModeEnabled: editorInterfaceSettings.palette.usesLightControlAppearance
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .overlay(alignment: .bottom) {
                    quietMenuActiveUnderline(isActive: selectedMenuID == .youTubeChapters)
                }
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34))
        }
        .accessibilityLabel(uiText(AppUIStrings.youTubeChaptersMenuTitle))
        .accessibilityIdentifier("button.youtube_chapters")
    }

    private var projectMenu: some View {
        Button {
            BottomMenuTapDiagnostics.recordTap(
                menuID: .openProject,
                isEnabled: true,
                isSelected: selectedMenuID == .openProject,
                surface: "pad_bottom_menu"
            )
            onProjectMenuPopup()
        } label: {
            BottomMenuTextLabel(
                title: uiText(AppUIStrings.projectMenuTitle),
                iconDescriptor: BottomMenuIconCatalog.descriptor(
                    for: .openProject,
                    isSelected: selectedMenuID == .openProject
                ),
                fontSize: TaptionButtonFamily.menuBarItem.metrics.fontSize,
                minWidth: TaptionControlMetrics.minimumTouchTargetHeight,
                minHeight: TaptionButtonFamily.menuBarItem.metrics.visibleHeight,
                showsPremiumBadge: false
            )
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isSelected: selectedMenuID == .openProject,
                        whiteModeEnabled: editorInterfaceSettings.palette.usesLightControlAppearance
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .overlay(alignment: .bottom) {
                    quietMenuActiveUnderline(isActive: selectedMenuID == .openProject)
                }
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(uiText(AppUIStrings.projectMenuTitle))
        .accessibilityIdentifier("button.project_menu")
    }

    private var rightMenuGroup: some View {
        HStack(spacing: 14) {
            ForEach(
                PadBottomMenuCatalog.visibleRightItemIDs(
                    showsVoiceMenu: showsVoiceMenu
                ),
                id: \.rawValue
            ) { itemID in
                padMenuItem(itemID)
            }
        }
    }

    /// Labels and concrete closures stay app-owned; the package owns which
    /// identities appear and their order.
    @ViewBuilder
    private func padMenuItem(_ itemID: BottomMenuItemID) -> some View {
        switch itemID {
        case .exit:
            footerButton(
                .exit,
                AppUIStrings.editorHomeMenuTitle,
                translationKey: MainMenuTranslationKey.home,
                action: onExit
            )
        case .openFiles:
            footerButton(
                .openFiles,
                AppUIStrings.openFilesMenuTitle,
                translationKey: MainMenuTranslationKey.file,
                action: onOpenFiles
            )
        case .openVideo:
            footerButton(
                .openVideo,
                AppUIStrings.openVideoMenuTitle,
                translationKey: MainMenuTranslationKey.video,
                action: onOpenVideo
            )
        case .openProject:
            projectMenu
        case .save:
            footerButton(
                .save,
                AppUIStrings.saveMenuTitle,
                translationKey: MainMenuTranslationKey.save,
                overrideColor: selectedMenuID == .save
                    ? BottomMenuSavePresentation.dirtyColor()
                    : nil,
                action: onSaveSRT
            )
        case .subtitleExport:
            footerButton(
                .subtitleExport,
                AppUIStrings.subtitleStyleFooterExportAccessibilityTitle,
                action: onSubtitleStyleExport
            )
        case .voice:
            footerButton(
                .voice,
                AppUIStrings.voiceMenuTitle,
                isEnabled: isVoiceEnabled,
                overrideColor: voiceIndicatorColor,
                showsPremiumBadge: !isPremiumActive,
                action: onVoice
            )
        case .youTubeChapters:
            youTubeChaptersMenu
        case .style:
            footerButton(
                .style,
                AppUIStrings.styleMenuTitle,
                translationKey: MainMenuTranslationKey.caption,
                action: onStyle
            )
        case .stt:
            STTRecognitionMenuButton(
                state: whisperRecognitionMenuState,
                showsSTT2CandidateControls: showsSTT2CandidateControls,
                selectedMenuID: selectedMenuID,
                showsInlineProgress: BottomMenuProgressPresentation
                    .showsInlineSTTProgress(isPhone: false),
                clipAnalysisProgress: clipAnalysisProgress,
                onPresentMenu: onSTTRecognitionMenu
            )
        case .settings:
            footerButton(
                .settings,
                AppUIStrings.settingsMenuTitle,
                translationKey: MainMenuTranslationKey.settings,
                action: onSettings
            )
        case .help:
            footerButton(
                .help,
                AppUIStrings.helpMenuTitle,
                translationKey: MainMenuTranslationKey.help,
                action: onHelp
            )
        case .fcpxml, .luma:
            EmptyView()
        }
    }

    /// Owner batch 2026-08-04 #9d: the two custom-labeled menu buttons above
    /// share the exact quiet-style active underline the shared
    /// `BottomMenuTextButtonStyle` draws, so every bottom-menu item marks its
    /// active state identically. Overlay only — no geometry or hit change.
    @ViewBuilder
    private func quietMenuActiveUnderline(isActive: Bool) -> some View {
        if isActive {
            Capsule(style: .continuous)
                .fill(editorInterfaceSettings.palette.accentPrimary)
                .frame(height: BottomMenuItemPresentation.activeUnderlineThickness)
                .padding(.horizontal, BottomMenuItemPresentation.activeUnderlineHorizontalInset)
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
            compactMenuFontSize: TaptionButtonFamily.menuBarItem.metrics.fontSize,
            minHeight: TaptionButtonFamily.menuBarItem.metrics.visibleHeight,
            backgroundColor: backgroundColor,
            borderColor: borderColor,
            progressFraction: progressFraction,
            progressAccessibilityID: progressAccessibilityID,
            progressTint: progressTint,
            diagnosticSurface: "pad_bottom_menu",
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
