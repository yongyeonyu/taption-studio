import SwiftUI
import TaptionBottomMenuKit
import UIKit

enum PadBottomMenuOpticalSpacing {
    struct ItemMetrics: Equatable {
        let layoutWidth: CGFloat
        let leadingInkInset: CGFloat
        let trailingInkInset: CGFloat
        let horizontalHitInset: CGFloat
    }

    static let baseVisibleGap: CGFloat = 24
    static let iconSize: CGFloat = 22.5
    static let minimumHorizontalHitInset: CGFloat = 10
    private static let rasterScale: CGFloat = 4
    private static let cachedMetrics = Dictionary(
        uniqueKeysWithValues: BottomMenuItemID.allCases.map {
            ($0, resolveMetrics(for: $0))
        }
    )

    static func metrics(for itemID: BottomMenuItemID) -> ItemMetrics {
        cachedMetrics[itemID] ?? resolveMetrics(for: itemID)
    }

    private static func resolveMetrics(
        for itemID: BottomMenuItemID
    ) -> ItemMetrics {
        let descriptor = BottomMenuIconCatalog.descriptor(
            for: itemID,
            isSelected: false
        )
        let alphaMetrics = alphaMetrics(for: descriptor)
        return ItemMetrics(
            layoutWidth: alphaMetrics.layoutWidth,
            leadingInkInset: alphaMetrics.leadingInkInset,
            trailingInkInset: alphaMetrics.trailingInkInset,
            horizontalHitInset: max(
                minimumHorizontalHitInset,
                (TaptionButtonFamily.menuBarItem.metrics.minimumHitWidth
                    - alphaMetrics.layoutWidth) / 2
            )
        )
    }

    static func resolvedVisibleGap(
        groups: [[BottomMenuItemID]]
    ) -> CGFloat {
        var gap = baseVisibleGap
        for itemIDs in groups where !itemIDs.isEmpty {
            if let first = itemIDs.first {
                let metrics = metrics(for: first)
                gap = max(
                    gap,
                    metrics.leadingInkInset + metrics.horizontalHitInset
                )
            }
            if let last = itemIDs.last {
                let metrics = metrics(for: last)
                gap = max(
                    gap,
                    metrics.trailingInkInset + metrics.horizontalHitInset
                )
            }
            for index in itemIDs.indices.dropFirst() {
                let previous = metrics(for: itemIDs[index - 1])
                let current = metrics(for: itemIDs[index])
                gap = max(
                    gap,
                    previous.trailingInkInset
                        + current.leadingInkInset
                        + previous.horizontalHitInset
                        + current.horizontalHitInset
                )
            }
        }
        return gap
    }

    static func spacerWidth(
        from previousID: BottomMenuItemID,
        to currentID: BottomMenuItemID,
        visibleGap: CGFloat
    ) -> CGFloat {
        let previous = metrics(for: previousID)
        let current = metrics(for: currentID)
        return max(
            previous.horizontalHitInset + current.horizontalHitInset,
            visibleGap
                - previous.trailingInkInset
                - current.leadingInkInset
        )
    }

    static func leadingPadding(
        for itemID: BottomMenuItemID,
        visibleGap: CGFloat
    ) -> CGFloat {
        let metrics = metrics(for: itemID)
        return max(
            metrics.horizontalHitInset,
            visibleGap - metrics.leadingInkInset
        )
    }

    static func trailingPadding(
        for itemID: BottomMenuItemID,
        visibleGap: CGFloat
    ) -> CGFloat {
        let metrics = metrics(for: itemID)
        return max(
            metrics.horizontalHitInset,
            visibleGap - metrics.trailingInkInset
        )
    }

    private static func alphaMetrics(
        for descriptor: BottomMenuIconDescriptor
    ) -> (
        layoutWidth: CGFloat,
        leadingInkInset: CGFloat,
        trailingInkInset: CGFloat
    ) {
        let image: UIImage?
        let layoutSize: CGSize
        switch descriptor {
        case .system(let name):
            image = UIImage(
                systemName: name,
                withConfiguration: UIImage.SymbolConfiguration(
                    pointSize: iconSize,
                    weight: .thin
                )
            )
            layoutSize = image?.size ?? CGSize(width: iconSize, height: iconSize)
        case .templateAsset(let name):
            image = UIImage(named: name)
            layoutSize = CGSize(width: iconSize, height: iconSize)
        }
        guard let image,
              image.size.width > 0,
              image.size.height > 0 else {
            return (layoutSize.width, 0, 0)
        }

        let pixelWidth = max(1, Int(ceil(layoutSize.width * rasterScale)))
        let pixelHeight = max(1, Int(ceil(layoutSize.height * rasterScale)))
        var pixels = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        return pixels.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                    data: baseAddress,
                    width: pixelWidth,
                    height: pixelHeight,
                    bitsPerComponent: 8,
                    bytesPerRow: pixelWidth * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else {
                return (layoutSize.width, 0, 0)
            }
            let sourceAspect = image.size.width / image.size.height
            let destinationAspect = layoutSize.width / layoutSize.height
            let drawRect: CGRect
            if sourceAspect > destinationAspect {
                let height = layoutSize.width / sourceAspect
                drawRect = CGRect(
                    x: 0,
                    y: (layoutSize.height - height) / 2,
                    width: layoutSize.width,
                    height: height
                )
            } else {
                let width = layoutSize.height * sourceAspect
                drawRect = CGRect(
                    x: (layoutSize.width - width) / 2,
                    y: 0,
                    width: width,
                    height: layoutSize.height
                )
            }
            context.scaleBy(x: rasterScale, y: rasterScale)
            UIGraphicsPushContext(context)
            image.draw(in: drawRect)
            UIGraphicsPopContext()

            let bytes = buffer.bindMemory(to: UInt8.self)
            var minimumX = pixelWidth
            var maximumX = -1
            for y in 0..<pixelHeight {
                for x in 0..<pixelWidth
                where bytes[(y * pixelWidth + x) * 4 + 3] > 8 {
                    minimumX = min(minimumX, x)
                    maximumX = max(maximumX, x)
                }
            }
            guard maximumX >= minimumX else {
                return (layoutSize.width, 0, 0)
            }
            let leading = CGFloat(minimumX) / rasterScale
            let trailing = max(
                0,
                layoutSize.width
                    - CGFloat(maximumX + 1) / rasterScale
            )
            return (layoutSize.width, leading, trailing)
        }
    }
}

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
    var statusMessageStore: EditorStatusMessageStore? = nil
    var statusMessageOverride: String? = nil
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
    var isClipAnalysisRunStageActive = false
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
    var isMainPlaybackWidgetVisible = true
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
    private let transportHorizontalSpacing: CGFloat = 6 * 0.7
    private let landscapeKeyboardEditingTransportScale: CGFloat = 0.9
    private let menuBottomPadding: CGFloat = 4 + 12

    var body: some View {
        GeometryReader { proxy in
            let playbackWidgetPosition = editorInterfaceSettings.playbackWidgetPosition
            let isAtTop = playbackWidgetPosition.usesTopPlaybackLane
                && !locksPlaybackTransportToKeyboardEdge
            let transportScale = locksPlaybackTransportToKeyboardEdge
                ? landscapeKeyboardEditingTransportScale
                : 1
            let resolvedTopLiftAdjustment = prospectiveTopTransportLiftAdjustment > 0
                ? prospectiveTopTransportLiftAdjustment
                : transportLiftAdjustment
            let topLaneOffsetY = -(resolvedTopLiftAdjustment - 6)
            let playbackWidgetHeight = WidgetRepositionGesturePolicy.playbackWidgetHeight(
                buttonSize: transportButtonSize
            )
            // The bottom lane lives inside the touchpad. Its trailing edge uses
            // the same 10 pt surface inset as the top lane's authored lift.
            let bottomLaneOffsetY = -(
                proxy.size.height / 2
                    + playbackWidgetHeight / 2
                    + TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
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
            let rightItemIDs = PadBottomMenuCatalog.visibleRightItemIDs(
                showsVoiceMenu: showsVoiceMenu
            )
            let menuItemVisibleGap = PadBottomMenuOpticalSpacing
                .resolvedVisibleGap(
                    groups: [PadBottomMenuCatalog.leftItemIDs, rightItemIDs]
                )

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
                    statusMessageStore: statusMessageStore,
                    statusMessageOverride: statusMessageOverride,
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
                        menuGroup(
                            PadBottomMenuCatalog.leftItemIDs,
                            visibleGap: menuItemVisibleGap,
                            includesLeadingEdge: true,
                            includesTrailingEdge: false
                        )
                        Spacer(minLength: 20)
                        menuGroup(
                            rightItemIDs,
                            visibleGap: menuItemVisibleGap,
                            includesLeadingEdge: false,
                            includesTrailingEdge: true
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .position(
                        x: proxy.size.width / 2,
                        y: BottomMenuItemPresentation.mainMenuCenterY(
                            forContainerHeight: proxy.size.height
                        )
                    )
                }

                if isMainPlaybackWidgetVisible {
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

    private func menuGroup(
        _ itemIDs: [BottomMenuItemID],
        visibleGap: CGFloat,
        includesLeadingEdge: Bool,
        includesTrailingEdge: Bool
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(itemIDs.indices, id: \.self) { index in
                if index > 0 {
                    Color.clear
                        .frame(width: PadBottomMenuOpticalSpacing.spacerWidth(
                            from: itemIDs[index - 1],
                            to: itemIDs[index],
                            visibleGap: visibleGap
                        ))
                        .allowsHitTesting(false)
                }
                padMenuItem(itemIDs[index])
            }
        }
        .padding(
            .leading,
            includesLeadingEdge
                ? itemIDs.first.map {
                    PadBottomMenuOpticalSpacing.leadingPadding(
                        for: $0,
                        visibleGap: visibleGap
                    )
                } ?? 0
                : 0
        )
        .padding(
            .trailing,
            includesTrailingEdge
                ? itemIDs.last.map {
                    PadBottomMenuOpticalSpacing.trailingPadding(
                        for: $0,
                        visibleGap: visibleGap
                    )
                } ?? 0
                : 0
        )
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
                minWidth: 0,
                minHeight: TaptionButtonFamily.menuBarItem.metrics.visibleHeight,
                horizontalHitInset: PadBottomMenuOpticalSpacing.metrics(
                    for: .youTubeChapters
                ).horizontalHitInset,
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
        .bottomMenuItemAffordance(
            itemID: .youTubeChapters,
            title: uiText(AppUIStrings.youTubeChaptersMenuTitle),
            localization: appUILocalization
        )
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
                minWidth: 0,
                minHeight: TaptionButtonFamily.menuBarItem.metrics.visibleHeight,
                horizontalHitInset: PadBottomMenuOpticalSpacing.metrics(
                    for: .openProject
                ).horizontalHitInset,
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
        .helpCoreTutorialAnchor(.openProject)
        .bottomMenuItemAffordance(
            itemID: .openProject,
            title: uiText(AppUIStrings.projectMenuTitle),
            localization: appUILocalization
        )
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
                isClipAnalysisRunning: isClipAnalysisRunStageActive
                    || isVideoAnalysisRunning,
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
            minWidth: 0,
            minHeight: TaptionButtonFamily.menuBarItem.metrics.visibleHeight,
            horizontalHitInset: PadBottomMenuOpticalSpacing.metrics(
                for: itemID
            ).horizontalHitInset,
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
