import SwiftUI
import TaptionBottomMenuKit

/// Phone bottom bar, Phase 1 of the owner-approved portrait restructure
/// (batch 2026-08-04 #10): the overflow/exit row is replaced by a tab bar —
/// 파일·음성·챕터·자막·자동 + 더보기 — whose action set and identifiers come
/// from `PhoneTabBarCatalog`. 더보기 opens the in-canvas
/// `PhoneMoreMenuPopupView`, which absorbed 영상 분석·설정·도움말·저장 and every
/// item of the retired video-overlay hamburger (1:1 reachability pinned by
/// `PhoneTabBarCatalogTests`). The persistent status log left this bar too:
/// phone status messages ride the shared center-toast lane. Phase 2 folds the
/// transport into ONE floating pill anchored above the timeline whenever
/// `phoneAnchoredPillLift` is supplied (`PhoneTransportPillPlacement`); the
/// legacy two-lane math below survives only for phone landscape and
/// keyboard-edge editing.
struct PhoneBottomMenuBarView: View {
    private enum TabTranslationKey {
        static let file = "menu.file"
        static let voice = "menu.voice"
        static let caption = "menu.caption"
        static let stt = "menu.stt"
        static let more = "menu.more"
    }

    let onOpenFiles: () -> Void
    let onVoice: () -> Void
    var onShowChapterList: () -> Void = {}
    let onStyle: () -> Void
    let onSTTRecognitionMenu: () -> Void
    var onMoreMenu: () -> Void = {}
    /// PHNCHR1105: portrait undo and redo live in the touch widget's key
    /// column. The pill shows this undo only while the keyboard covers that
    /// column. Landscape has no key column, so the tab row carries both.
    var onUndo: (() -> Void)? = nil
    /// IPHN019A1 stage 4: quick icons next to 더보기 (owner: 저장/내보내기).
    /// Same actions as the More menu.
    var onSave: (() -> Void)? = nil
    var onExport: (() -> Void)? = nil
    var onRedo: (() -> Void)? = nil
    @ObservedObject private var phoneToolsStore = PhoneEditorToolsExpansionStore.shared
    var isVideoAnalysisRunning = false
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
    let transportLiftAdjustment: CGFloat
    var prospectiveTopTransportLiftAdjustment: CGFloat = 0
    /// Phase 2 (batch 2026-08-04 #10): the ONE floating pill's anchored lift,
    /// computed by `PhoneTransportPillPlacement` at the canvas call site from
    /// widget frames. Non-nil folds the two legacy lanes into the single
    /// anchored placement (reposition disabled); nil keeps the legacy lane
    /// math untouched (phone landscape, missing frames).
    var phoneAnchoredPillLift: CGFloat? = nil
    var isMainPlaybackWidgetVisible = true
    var onCommitPlaybackWidgetPosition: ((EditorInterfaceSettings.PlaybackWidgetPosition) -> Void)? = nil
    let locksPlaybackTransportToKeyboardEdge: Bool
    var selectedMenuID: BottomMenuItemID?
    /// IPHNUX1107: on iPhone portrait the category/tool dock replaces the tab
    /// row; Save, Export, Undo, Redo and Home moved to the top bar.
    var phoneToolDock: PhoneToolDockActions? = nil

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var voiceBlinkActive = false
    @State private var voiceBlinkTimer: Timer?

    // Compact button size/spacing and the bar's bottom content inset are
    // shared with the Phase 2 pill anchor math (`PhoneTransportPillPlacement`)
    // so the anchored lift and the rendered chrome cannot drift apart.
    private let compactTransportButtonSize: CGFloat =
        PhoneTransportPillPlacement.compactTransportButtonSize
    private let expandedTransportButtonSize: CGFloat = 62 * 0.7
    private let compactTransportIconSize: CGFloat = 42 * 0.62
    private let expandedTransportIconSize: CGFloat = 44 * 0.7
    private let compactBarVerticalPadding: CGFloat = 2
    private let compactBarBottomPadding: CGFloat =
        PhoneTransportPillPlacement.barBottomContentInset
    private let expandedBarBottomPadding: CGFloat =
        PhoneTransportPillPlacement.barBottomContentInset
    /// Raised 10 pt so the tab row clears the home-indicator gesture strip
    /// (owner: the bottom row collided with the iPhone's bottom-bar gestures).
    private static let tabRowRaise: CGFloat = 10
    private let compactMenuBottomPadding: CGFloat = 4 + 12
    private let expandedMenuBottomPadding: CGFloat = 4 + 12
    private let expandedBarVerticalPadding: CGFloat = 2
    // Widened per button: 406/430 (6) -> 474/502 (7, scissors) -> 542/574
    // (8, pencil — review C1) -> 610/646 (9, eraser mode button).
    private let expandedTransportReserveWidth: CGFloat = 646 * 0.7
    private let compactTransportVerticalLift: CGFloat = 8 * 0.7 + 12
    private let expandedTransportVerticalLift: CGFloat = 12 * 0.7 + 12
    private let compactTransportHorizontalSpacing: CGFloat =
        PhoneTransportPillPlacement.compactTransportButtonSpacing
    private let expandedTransportHorizontalSpacing: CGFloat = 6 * 0.7
    private let tabFontSize: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 520
            let compactGeometry = PhoneTransportPillPlacement.compactGeometry(
                containerWidth: proxy.size.width,
                buttonCount: PhoneTransportCompactActions.buttonCount(
                    isExpanded: phoneToolsStore.isExpanded,
                    keepsUndo: locksPlaybackTransportToKeyboardEdge
                )
            )
            let outerHorizontalInset: CGFloat = compact
                ? compactGeometry.barInset : 28
            let tabQuickIcons = quickIcons(showsHistory: !compact)
            let tabRowHorizontalInset: CGFloat = compact ? (tabQuickIcons.isEmpty ? 12 : 0) : 16
            let tabItemWidth = PhoneTabBarLayoutPolicy.itemWidth(
                containerWidth: proxy.size.width,
                horizontalInset: outerHorizontalInset + tabRowHorizontalInset,
                itemCount: visibleTabActionIDs.count + tabQuickIcons.count + 1
            )
            let transportReservedWidth: CGFloat = compact
                ? min(compactGeometry.intrinsicWidth, max(0, proxy.size.width - outerHorizontalInset * 2))
                : expandedTransportReserveWidth
            let transportButtonSize: CGFloat = compact ? compactTransportButtonSize : expandedTransportButtonSize
            let transportIconSize: CGFloat = compact ? compactTransportIconSize : expandedTransportIconSize
            let barVerticalPadding: CGFloat = compact ? compactBarVerticalPadding : expandedBarVerticalPadding
            let barBottomPadding: CGFloat = compact ? compactBarBottomPadding : expandedBarBottomPadding
            let menuBottomPadding: CGFloat = compact ? compactMenuBottomPadding : expandedMenuBottomPadding
            let safeBottomInset = max(0, proxy.safeAreaInsets.bottom)
            // Phase 2: while the anchored pill placement is viable, the single
            // anchored lift replaces BOTH legacy lanes. While the keyboard is
            // up the caller measures this lift from the keyboard's top edge.
            let anchoredPillLift = phoneAnchoredPillLift
            let playbackWidgetPosition = editorInterfaceSettings.playbackWidgetPosition
            let usesTopPlaybackLane = anchoredPillLift != nil
                || (playbackWidgetPosition.usesTopPlaybackLane
                    && !locksPlaybackTransportToKeyboardEdge)
            // Owner 08-15: the five centres derive from the two shipped lane
            // anchors plus exact half/full rendered-widget-height steps.
            let resolvedTopLiftAdjustment = prospectiveTopTransportLiftAdjustment > 0
                ? prospectiveTopTransportLiftAdjustment
                : transportLiftAdjustment
            let topLaneLift = max(
                0,
                resolvedTopLiftAdjustment
                    - TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
            )
            let bottomLaneLift = max(
                (compact ? compactTransportVerticalLift : expandedTransportVerticalLift)
                    + max(0, safeBottomInset - 2),
                proxy.size.height
                    - barBottomPadding
                    + TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
            )
            let playbackWidgetHeight = WidgetRepositionGesturePolicy.playbackWidgetHeight(
                buttonSize: transportButtonSize
            )
            let topLaneOffsetY = -topLaneLift
            let bottomLaneOffsetY = -bottomLaneLift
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
            // Anchored phone portrait and keyboard-edge editing intentionally
            // ignore the stored lane. All other phone layouts use the same five
            // offsets as iPad.
            let transportOffsetY: CGFloat = {
                if let anchoredPillLift { return -anchoredPillLift }
                if locksPlaybackTransportToKeyboardEdge { return bottomLaneOffsetY }
                return selectedPositionOffsetY
            }()
            let transportVerticalLift = -transportOffsetY
            let repositionPlan: WidgetRepositionDragPlan? = {
                // One anchored pill = no lane choice left to reposition into
                // (owner batch #10; the 07-29 two-lane drag stays iPad-only
                // and phone-landscape-only).
                guard anchoredPillLift == nil,
                      !locksPlaybackTransportToKeyboardEdge,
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

            ZStack {
                // Phase 1 tab bar spans the full width, so unlike the old
                // File/Exit corner buttons it stays UNDER the lifted transport:
                // where the nine compact transport buttons overlap the band on
                // short devices, playback keeps the touch.
                Group {
                    if let phoneToolDock, compact {
                        PhoneToolDockRow(actions: phoneToolDock, showsVoiceCategory: showsVoiceMenu)
                    } else {
                        tabBarRow(itemWidth: tabItemWidth, quickIcons: tabQuickIcons)
                    }
                }
                    .padding(.horizontal, tabRowHorizontalInset)
                    .padding(.top, TaptionDesignMetrics.hairlineSpacing)
                    .padding(.bottom, menuBottomPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    // The bar frame is only 42 pt, so the raise is a visual
                    // offset (hit regions move with it) rather than padding.
                    .offset(y: compact ? -Self.tabRowRaise : 0)

                if isMainPlaybackWidgetVisible {
                    FooterVideoTransportControlsView(
                        isVideoLoaded: isVideoLoaded,
                        isPlaying: isPlaying,
                        isClipEditTargetActive: isClipEditTargetActive,
                        compact: compact,
                        size: transportButtonSize,
                        iconFontSize: transportIconSize,
                        buttonSpacing: compact ? compactGeometry.buttonSpacing : expandedTransportHorizontalSpacing,
                        maximumWidth: compact ? transportReservedWidth : nil,
                        horizontalPadding: compact ? compactGeometry.innerPadding : nil,
                        outerPadding: compact ? compactGeometry.outerPadding : nil,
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
                        shuttleGuidePlacement: usesTopPlaybackLane ? .below : .above,
                        repositionPlan: repositionPlan,
                        phoneCompactActions: compact,
                        onUndo: locksPlaybackTransportToKeyboardEdge ? onUndo : nil
                    )
                    // Floating content must not enlarge the bottom-menu lane.
                    .frame(width: transportReservedWidth, height: 0, alignment: .bottom)
                    .offset(y: -transportVerticalLift)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            .padding(.horizontal, outerHorizontalInset)
            .padding(.top, barVerticalPadding)
            .padding(.bottom, barBottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(chromeStyle.bottomMenuBackground)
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

    /// 파일·음성·챕터·자막·자동 + 더보기. Every tab is a quiet text button on
    /// the shared bottom-menu chrome: the ACTIVE tab promotes to primary ink
    /// with the 2pt palette-accent underline (batch #9d polish), and every hit
    /// target spans at least `TaptionControlMetrics.minimumTouchTargetHeight`.
    private var visibleTabActionIDs: [PhoneTabBarActionID] {
        PhoneTabBarCatalog.tabActionIDs.filter { actionID in
            actionID != .voice || showsVoiceMenu
        }
    }

    private func tabBarRow(itemWidth: CGFloat, quickIcons: [QuickIcon]) -> some View {
        HStack(spacing: 0) {
            ForEach(visibleTabActionIDs, id: \.rawValue) { actionID in
                phoneTabItem(actionID)
                    .frame(width: itemWidth)
            }
            quickIconButtons(quickIcons, itemWidth: itemWidth)
            moreTabButton
                .frame(width: itemWidth)
        }
    }

    private static let saveQuickIconID = "button.phone.tab.save"

    private typealias QuickIcon = (symbol: String, label: String, hint: String, id: String, action: () -> Void)

    private func quickIcons(showsHistory: Bool) -> [QuickIcon] {
        var icons: [(String, String, String, String, () -> Void)] = []
        if let onSave { icons.append(("square.and.arrow.down", appUILocalization.text("Save"), appUILocalization.text("Saves the project."), "button.phone.tab.save", onSave)) }
        if let onExport { icons.append(("square.and.arrow.up", appUILocalization.text("Export"), appUILocalization.text("Opens the export options."), "button.phone.tab.export", onExport)) }
        if showsHistory, let onUndo { icons.append(("arrow.uturn.backward", appUILocalization.text("Undo"), appUILocalization.text("Reverts the last edit."), "button.phone.tab.undo", onUndo)) }
        if showsHistory, let onRedo { icons.append(("arrow.uturn.forward", appUILocalization.text("Redo"), appUILocalization.text("Reapplies the edit you undid."), "button.phone.tab.redo", onRedo)) }
        return icons.map { (symbol: $0.0, label: $0.1, hint: $0.2, id: $0.3, action: $0.4) }
    }

    /// Icon-only buttons (no visible captions); meaning lives in the label.
    /// Same glyph, size and finger slot as the tabs beside them.
    private func quickIconButtons(_ quickIcons: [QuickIcon], itemWidth: CGFloat) -> some View {
        ForEach(quickIcons, id: \.id) { icon in
            Button(action: icon.action) {
                BottomMenuTextLabel(
                    title: icon.label,
                    iconDescriptor: .system(icon.symbol),
                    fontSize: tabFontSize,
                    minWidth: 44,
                    minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .foregroundStyle(
                    icon.id == Self.saveQuickIconID && selectedMenuID == .save
                        ? BottomMenuSavePresentation.dirtyColor()
                        : BottomMenuItemPresentation.foregroundColor(
                            isSelected: false,
                            whiteModeEnabled: editorInterfaceSettings.palette.usesLightControlAppearance
                        ).opacity(BottomMenuItemPresentation.foregroundOpacity(isEnabled: true))
                )
            }
            .buttonStyle(.plain)
            .frame(width: itemWidth)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(icon.label)
            .accessibilityHint(icon.hint)
            .accessibilityIdentifier(icon.id)
        }
    }

    /// The package fixes action order; this adapter keeps localized labels,
    /// feature gates and concrete closures in the app.
    @ViewBuilder
    private func phoneTabItem(_ actionID: PhoneTabBarActionID) -> some View {
        switch actionID {
        case .openFiles:
            tabButton(
                .openFiles,
                title: uiText(
                    AppUIStrings.openFilesMenuTitle,
                    key: TabTranslationKey.file
                ),
                action: onOpenFiles
            )
        case .voice:
            tabButton(
                .voice,
                title: uiText(
                    AppUIStrings.voiceMenuTitle,
                    key: TabTranslationKey.voice
                ),
                isEnabled: isVoiceEnabled,
                overrideColor: voiceIndicatorColor,
                action: onVoice
            )
        case .youTubeChapters:
            tabButton(
                .youTubeChapters,
                title: uiText(AppUIStrings.youTubeChaptersMenuTitle),
                action: onShowChapterList
            )
        case .style:
            tabButton(
                .style,
                title: uiText(
                    AppUIStrings.styleMenuTitle,
                    key: TabTranslationKey.caption
                ),
                action: onStyle
            )
        case .stt:
            tabButton(
                .stt,
                title: uiText(AppUIStrings.sttMenuTitle, key: TabTranslationKey.stt),
                overrideColor: isVideoAnalysisRunning
                    ? editorInterfaceSettings.palette.accentPrimary
                    : nil,
                action: onSTTRecognitionMenu
            )
            .helpCoreTutorialAnchor(.autoCaption)
        case .openVideo, .projectExport, .projectImport, .projectOpen,
             .save, .subtitleExport,
             .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo,
             .luma, .exit, .settings, .help:
            EmptyView()
        }
    }

    private func tabButton(
        _ actionID: PhoneTabBarActionID,
        title: String,
        isEnabled: Bool = true,
        overrideColor: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        BottomMenuTextButton(
            itemID: PhoneTabBarCatalog.bottomMenuItemID(for: actionID),
            title: title,
            isEnabled: isEnabled,
            overrideColor: overrideColor,
            selectedMenuID: selectedMenuID,
            accessibilityID: PhoneTabBarCatalog.accessibilityID(for: actionID),
            compactMenuFontSize: tabFontSize,
            minHeight: TaptionControlMetrics.minimumTouchTargetHeight,
            diagnosticSurface: "phone_bottom_menu",
            action: action
        )
        .frame(maxWidth: .infinity)
    }

    /// 더보기 lights up while any popup it absorbed is the active bottom-menu
    /// selection, and inherits the old hamburger's activity tints (video
    /// analysis running, dirty save).
    private var moreTabButton: some View {
        Button(action: onMoreMenu) {
            BottomMenuTextLabel(
                title: uiText(AppUIStrings.moreMenuTitle, key: TabTranslationKey.more),
                iconDescriptor: .system(
                    isMoreSelected ? "ellipsis.circle.fill" : "ellipsis.circle"
                ),
                fontSize: tabFontSize,
                minWidth: 44,
                minHeight: TaptionControlMetrics.minimumTouchTargetHeight
            )
            .foregroundStyle(
                moreOverrideColor
                    ?? BottomMenuItemPresentation.foregroundColor(
                        isSelected: isMoreSelected,
                        whiteModeEnabled: editorInterfaceSettings.palette.usesLightControlAppearance
                    ).opacity(BottomMenuItemPresentation.foregroundOpacity(isEnabled: true))
            )
            .overlay(alignment: .bottom) {
                if isMoreSelected {
                    Capsule(style: .continuous)
                        .fill(editorInterfaceSettings.palette.accentPrimary)
                        .frame(height: BottomMenuItemPresentation.activeUnderlineThickness)
                        .padding(.horizontal, BottomMenuItemPresentation.activeUnderlineHorizontalInset)
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(uiText(AppUIStrings.moreMenuTitle, key: TabTranslationKey.more))
        .accessibilityIdentifier(PhoneTabBarCatalog.moreButtonAccessibilityID)
        .accessibilityValue(isMoreSelected ? "selected" : "normal")
        .accessibilityHint(
            BottomMenuNavigationHint.text(
                title: uiText(AppUIStrings.moreMenuTitle, key: TabTranslationKey.more),
                localization: appUILocalization
            )
        )
    }

    private var isMoreSelected: Bool {
        guard let selectedMenuID else { return false }
        // The tab row's Save icon carries the unsaved state when it is shown.
        if selectedMenuID == .save, onSave != nil { return false }
        return PhoneTabBarCatalog.moreMenuHighlightSelectionIDs.contains(selectedMenuID)
    }

    private var voiceIndicatorColor: Color? {
        guard isVoiceScriptModeActive else { return nil }
        let base = editorInterfaceSettings.palette.accentAlert
        guard isVoiceScriptRecordingActive else {
            return base
        }
        return base.opacity(voiceBlinkActive ? 0.98 : 0.52)
    }

    private var moreOverrideColor: Color? {
        if selectedMenuID == .save, onSave == nil {
            return BottomMenuSavePresentation.dirtyColor()
        }
        return nil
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

nonisolated enum PhoneTabBarLayoutPolicy {
    static func itemWidth(
        containerWidth: CGFloat,
        horizontalInset: CGFloat,
        itemCount: Int
    ) -> CGFloat {
        guard itemCount > 0 else { return 0 }
        return max(
            0,
            (containerWidth - horizontalInset * 2) / CGFloat(itemCount)
        )
    }
}
