import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SubtitleStylePopupView: View {
    let settings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsUHD: Bool
    let showsSpeakerSettings: Bool
    let showsVideoWithSubtitlesExport: Bool
    let showsCustomFontImport: Bool
    let showsIconAlignment: Bool
    let isSubtitleVideoExportInProgress: Bool
    let subtitleVideoExportOperation: SubtitleVideoExportProgressOperation?
    let onCancel: () -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onExportSubtitleVideo: (SubtitleStyleSettings, SubtitleVideoExportWidthMode, Int?) -> Void
    let onExportVideoWithSubtitles: (SubtitleStyleSettings) -> Void
    let onChange: (SubtitleStyleSettings) -> Void
    let onApply: (SubtitleStyleSettings) -> Void
    let onLoadUserDefault: () -> SubtitleStyleSettings
    let onSaveUserDefault: (SubtitleStyleSettings) -> Void
    /// 화자 목소리 학습 (owner 2026-07-29): the remembered-voice engine, its
    /// project-bundle store and its forget action already existed, but the only
    /// way to reach them was 설정 > 음성. The owner asked for the same control
    /// inside 자막 > 화자, so this popup reads and writes the editor-interface
    /// gate instead of owning any state of its own.
    let isSpeakerRecognitionEnabled: Bool
    let isSpeakerLearningEnabled: Bool
    let onSetSpeakerLearningEnabled: (Bool) -> Void
    let onForgetLearnedSpeakerVoices: () -> Void

    @State var draft: SubtitleStyleSettings
    @State var selectedTab: StyleTab = .text
    @State var avatarLibrarySnapshot = SpeakerAvatarLibrarySnapshot()
    @State var activeAvatarLibrarySpeakerIndex: Int?
    @State var pendingAvatarImportSpeakerIndex: Int?
    @State var isAvatarImporterPresented = false
    @State var avatarImportMessage: String?
    @State var customFontLibrarySnapshot = CustomFontLibrarySnapshot()
    @State var isCustomFontImporterPresented = false
    @State var customFontImportMessage: String?
    @State var isSaveConfirmationPresented = false
    @State var presetLibrary = SubtitleStylePresetLibrary.empty
    @State var isPresetOverlayPresented = false
    @State var presetNameDraft = ""
    @State var presetErrorMessage: String?
    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.appUILocalization) var appUILocalization

    init(
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool = false,
        showsSpeakerSettings: Bool = false,
        showsVideoWithSubtitlesExport: Bool = true,
        showsCustomFontImport: Bool = true,
        showsIconAlignment: Bool = true,
        isSubtitleVideoExportInProgress: Bool = false,
        subtitleVideoExportOperation: SubtitleVideoExportProgressOperation? = nil,
        showsUHD: Bool? = nil,
        onCancel: @escaping () -> Void,
        onRequestPremiumFeature: @escaping (PremiumFeature) -> Void = { _ in },
        onExportSubtitleVideo: @escaping (SubtitleStyleSettings, SubtitleVideoExportWidthMode, Int?) -> Void = { _, _, _ in },
        onExportVideoWithSubtitles: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        onChange: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        onApply: @escaping (SubtitleStyleSettings) -> Void,
        onLoadUserDefault: @escaping () -> SubtitleStyleSettings = { .desktopDefault },
        onSaveUserDefault: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        isSpeakerRecognitionEnabled: Bool = false,
        isSpeakerLearningEnabled: Bool = false,
        onSetSpeakerLearningEnabled: @escaping (Bool) -> Void = { _ in },
        onForgetLearnedSpeakerVoices: @escaping () -> Void = {}
    ) {
        self.settings = settings
        self.isPremiumActive = isPremiumActive
        // Paid app, no feature gating (owner 2026-07-29): UHD subtitle-video
        // export is open to every user. This used to read
        // `isInternalBuild || isPremiumActive` — an admin/premium gate that
        // contradicted the paid-upfront policy.
        self.showsUHD = showsUHD ?? true
        self.showsSpeakerSettings = showsSpeakerSettings
        self.showsVideoWithSubtitlesExport = showsVideoWithSubtitlesExport
        self.showsCustomFontImport = showsCustomFontImport
        self.showsIconAlignment = showsIconAlignment
        self.isSubtitleVideoExportInProgress = isSubtitleVideoExportInProgress
        self.subtitleVideoExportOperation = subtitleVideoExportOperation
        self.onCancel = onCancel
        self.onRequestPremiumFeature = onRequestPremiumFeature
        self.onExportSubtitleVideo = onExportSubtitleVideo
        self.onExportVideoWithSubtitles = onExportVideoWithSubtitles
        self.onChange = onChange
        self.onApply = onApply
        self.onLoadUserDefault = onLoadUserDefault
        self.onSaveUserDefault = onSaveUserDefault
        self.isSpeakerRecognitionEnabled = isSpeakerRecognitionEnabled
        self.isSpeakerLearningEnabled = isSpeakerLearningEnabled
        self.onSetSpeakerLearningEnabled = onSetSpeakerLearningEnabled
        self.onForgetLearnedSpeakerVoices = onForgetLearnedSpeakerVoices
        _draft = State(initialValue: settings.normalized)
        #if DEBUG
        if let forcedTab = Self.forcedInitialStyleTab() {
            _selectedTab = State(initialValue: forcedTab)
        }
        #endif
    }

    static func availableTabIDs(showsSpeakerSettings: Bool) -> [String] {
        availableTabs(showsSpeakerSettings: showsSpeakerSettings).map(\.rawValue)
    }

    #if DEBUG
    /// Help-screenshot force-state seam (DEBUG + internal only). The style popup
    /// always opens on the Text tab; the `help_style_background_effect_tabs` and
    /// `help_style_export_video` slides need it pinned to another tab at launch.
    /// `AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=background|effect|export` selects it.
    /// Pure decision logic (env value -> tab) so it is unit-testable; release
    /// builds never compile this and render exactly as today.
    static func forcedInitialStyleTab(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        channelEligible: Bool = HelpScreenshotForceState.isChannelEligible
    ) -> StyleTab? {
        guard let raw = HelpScreenshotForceState.value(
            "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB",
            environment: environment,
            channelEligible: channelEligible
        ) else { return nil }
        return StyleTab(rawValue: raw)
    }
    #endif

    private static func availableTabs(showsSpeakerSettings: Bool) -> [StyleTab] {
        showsSpeakerSettings
            ? StyleTab.allCases
            : StyleTab.allCases.filter { $0 != .speaker }
    }

    /// Owner (07-25): the "Icon Alignment" row belongs to the speaker menu
    /// only — it must not render while the text/effect/background/export tab
    /// is selected. Pure decision logic so it is unit-testable.
    static func showsIconAlignmentRow(
        featureVisible: Bool,
        selectedTab: StyleTab
    ) -> Bool {
        featureVisible && selectedTab == .speaker
    }

    var body: some View {
        GeometryReader { proxy in
            let panelSize = PopupViewportPolicy.panelSize(
                preferred: CGSize(width: popupWidth, height: popupHeight),
                viewport: proxy.size
            )
            let isViewportConstrained = panelSize.width < popupWidth || panelSize.height < popupHeight
            let resolvedTabContentHeight = max(
                44,
                PopupViewportPolicy.flexibleContentHeight(
                    preferred: tabContentHeight,
                    preferredPanelHeight: popupHeight,
                    resolvedPanelHeight: panelSize.height,
                    minimum: 44
                ) - (isViewportConstrained ? 20 : 0)
            )
            ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    let changed = draft.normalized != settings.normalized
                    if changed {
                        isSaveConfirmationPresented = true
                    } else {
                        onCancel()
                    }
                }

            VStack(alignment: .leading, spacing: isViewportConstrained ? 6 : 12) {
                header
                styleTabs
                preview
                    .frame(height: isViewportConstrained ? 52 : nil)
                    .clipped()
                if Self.showsIconAlignmentRow(
                    featureVisible: showsIconAlignment,
                    selectedTab: selectedTab
                ) {
                    iconAlignmentMenu
                }
                tabContentContainer
                    .frame(height: resolvedTabContentHeight, alignment: .top)
                Spacer(minLength: 0)
                if !isViewportConstrained {
                    footer
                }
            }
            .padding(isViewportConstrained ? 8 : (horizontalSizeClass == .compact ? 14 : 18))
            .frame(width: panelSize.width, height: panelSize.height, alignment: .topLeading)
            .overlay(alignment: .bottom) {
                if isViewportConstrained {
                    footer
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                }
            }
            .background {
                editorInterfaceSettings.palette.floatingPopupSurface
                    .overlay {
                        Color.clear
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(uiText("Subtitle style panel"))
                            .accessibilityIdentifier("panel.subtitle_style")
                    }
            }
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .clipped()
            .shadow(
                color: editorInterfaceSettings.palette.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
            .padding(.horizontal, 18)

            if let activeAvatarLibrarySpeakerIndex {
                speakerAvatarLibraryOverlay(for: activeAvatarLibrarySpeakerIndex)
            }

            if isPresetOverlayPresented {
                presetLibraryOverlay
                    .zIndex(90)
            }

            if isSaveConfirmationPresented {
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .ignoresSafeArea()
                        .onTapGesture {
                            cancelAndDismiss()
                        }

                    VStack(spacing: 20) {
                        Text(uiText("Save changes?"))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                        Button(action: {
                            onSaveUserDefault(draft.normalized)
                            onApply(draft.normalized)
                            isSaveConfirmationPresented = false
                            onCancel()
                        }) {
                            Text(uiText("Save"))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                                .background(editorInterfaceSettings.palette.accentPrimary)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                                        style: .continuous
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                    .frame(width: 240)
                    .background(editorInterfaceSettings.palette.floatingPopupSurface(replacingDark: Color(red: 0.08, green: 0.09, blue: 0.11)))
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                            style: .continuous
                        )
                        .stroke(
                            editorInterfaceSettings.palette.popupBorder,
                            lineWidth: 1
                        )
                    )
                    .shadow(
                        color: editorInterfaceSettings.palette.badgeShadow,
                        radius: TaptionDesignMetrics.popupShadowRadius,
                        x: 0,
                        y: TaptionDesignMetrics.popupShadowOffsetY
                    )
                }
                .zIndex(100)
            }
            }
        }
        .task {
            reloadAvatarLibrarySnapshot()
            reloadCustomFontLibrarySnapshot()
            reloadPresetLibrary()
            onChange(draft.normalized)
        }
        .onChange(of: draft) { _, newValue in
            onChange(newValue.normalized)
        }
        .fileImporter(
            isPresented: $isAvatarImporterPresented,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false,
            onCompletion: handleAvatarImportResult
        )
        .fileImporter(
            isPresented: $isCustomFontImporterPresented,
            allowedContentTypes: customFontImportContentTypes,
            allowsMultipleSelection: false,
            onCompletion: handleCustomFontImportResult
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.subtitle_style")
    }

    private var header: some View {
        HStack {
            Text(uiText(AppUIStrings.subtitleStyleTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
            Spacer()
        }
    }

    // Preset library trigger. Moved from the top-right header to the footer's
    // bottom-left (owner 345). Behavior unchanged: opens the preset overlay
    // which provides save/load (apply-a-preset).
    private var presetsButton: some View {
        Button(uiText(key: "subtitle_style.presets", source: AppUIStrings.subtitleStylePresetsTitle)) {
            presetErrorMessage = nil
            presetNameDraft = ""
            reloadPresetLibrary()
            isPresetOverlayPresented = true
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
        .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
        .padding(.horizontal, 12)
        .background(editorInterfaceSettings.palette.chromeWash(0.05))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.16)
        )
        .accessibilityIdentifier("button.subtitle_style.presets")
    }

    private var styleTabs: some View {
        HStack(spacing: 0) {
            ForEach(Self.availableTabs(showsSpeakerSettings: showsSpeakerSettings), id: \.self) { tab in
                let gatedFeature = premiumFeature(for: tab)
                Button(uiText(tab.title)) {
                    if let gatedFeature, !isPremiumActive {
                        onRequestPremiumFeature(gatedFeature)
                        return
                    }
                    selectedTab = tab
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(
                    selectedTab == tab
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.chromeInk(0.78)
                )
                .frame(maxWidth: .infinity)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(
                    selectedTab == tab
                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                        : editorInterfaceSettings.palette.chromeWash(0.035)
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                        .stroke(
                            selectedTab == tab
                                ? editorInterfaceSettings.palette.accentPrimaryBorder
                                : editorInterfaceSettings.palette.chromeOutline(0.14),
                            lineWidth: 1
                        )
                )
                .overlay(alignment: .topLeading) {
                    if gatedFeature != nil && !isPremiumActive {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: 4, y: 4)
                    }
                }
                .accessibilityIdentifier("button.subtitle_style.tab.\(tab.rawValue)")
            }
        }
        .zIndex(1)
    }

    private var preview: some View {
        ZStack {
            TransparentCheckerboardView(squareSize: horizontalSizeClass == .compact ? 9 : 12)
            GeometryReader { proxy in
                StyledSubtitleTextView(
                    text: "Speaker 1 preview\nSpeaker 2 preview",
                    settings: draft,
                    compact: horizontalSizeClass == .compact,
                    speaker: "00",
                    speakerLineAssignments: ["00", "01"],
                    isPremiumActive: isPremiumActive,
                    backgroundFitReferenceWidth: max(0, proxy.size.width - 44),
                    presentationContainerWidth: max(0, proxy.size.width - 44),
                    presentationContainerHeight: max(0, proxy.size.height - 12)
                )
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(height: horizontalSizeClass == .compact ? 92 : 126)
        .clipped()
        .taptionSoftCardChrome(
            border: editorInterfaceSettings.palette.border
        )
    }

    @ViewBuilder
    var tabContent: some View {
        switch selectedTab {
        case .text:
            textControls
        case .effect:
            effectControls
        case .background:
            backgroundControls
        case .export:
            exportControls
        case .speaker:
            speakerControls
        }
    }

    var tabContentContainer: some View {
        ScrollView(.vertical, showsIndicators: false) {
            tabContent
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))
        .clipped()
    }

    func colorSelector(
        title: String,
        selection: Binding<String>,
        recommendations: [String]
    ) -> some View {
        controlRow(title: title) {
            HStack(spacing: 7) {
                ColorPicker(
                    "",
                    selection: colorPickerBinding(selection),
                    supportsOpacity: false
                )
                .labelsHidden()
                .frame(width: 30, height: 30)
                .accessibilityIdentifier("picker.subtitle_style.color.palette")

                Text(selection.wrappedValue.uppercased())
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(SpeakerPalette.color(hex: selection.wrappedValue))
                    .frame(width: 70, alignment: .leading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(recommendations, id: \.self) { hex in
                            Button {
                                selection.wrappedValue = hex
                            } label: {
                                SpeakerPalette.color(hex: hex)
                                    .frame(width: 28, height: 28)
                                    .clipShape(
                                        RoundedRectangle(
                                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                            style: .continuous
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(
                                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                            style: .continuous
                                        )
                                        .stroke(
                                            editorInterfaceSettings.palette.chromeOutline(
                                                selection.wrappedValue.uppercased() == hex.uppercased()
                                                    ? 0.92
                                                    : 0.22
                                            ),
                                            lineWidth: selection.wrappedValue.uppercased() == hex.uppercased()
                                                ? 2
                                                : 1
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("button.subtitle_style.color.\(hex.replacingOccurrences(of: "#", with: ""))")
                        }
                    }
                }
            }
        }
    }

    func colorPickerBinding(_ selection: Binding<String>) -> Binding<Color> {
        Binding<Color>(
            get: {
                SpeakerPalette.color(hex: selection.wrappedValue)
            },
            set: { color in
                selection.wrappedValue = Self.hexString(from: color)
            }
        )
    }

    func controlRow<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                .frame(width: horizontalSizeClass == .compact ? 112 : 170, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    /// Footer relabel repair (07-30, build 668 sweep — owner asked "오른쪽으로
    /// 이동 이건 뭐냐?"). The 345 batch (d3ee2b94f) took the owner note
    /// "Save→오른쪽으로 이동" literally and RENAMED the save button to "Move
    /// Right"; it was a position instruction. Restored contract — every label
    /// states exactly what its callback does:
    ///   1. reset  → factory defaults        ("Load Defaults")
    ///   2. load   → onLoadUserDefault()     ("Load Saved Default")
    ///   3. save   → onSaveUserDefault(...)  ("Save"), pinned to the trailing
    ///      edge after the Spacer — the move the 345 note actually asked for.
    /// `SubtitleStyleFooterButtonContractTests` pins each key↔callback pair.
    var footer: some View {
        HStack(spacing: 10) {
            presetsButton

            Button(uiText(key: "subtitle_style.load_defaults", source: AppUIStrings.subtitleStyleResetTitle)) {
                draft = SubtitleStyleSettings.desktopDefault.normalized
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.8))
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 14)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
            .accessibilityIdentifier("button.subtitle_style.reset")

            Button(uiText(key: "subtitle_style.load_saved_default", source: AppUIStrings.subtitleStyleLoadUserDefaultTitle)) {
                draft = onLoadUserDefault().normalized
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.8))
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 14)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
            .accessibilityIdentifier("button.subtitle_style.load")

            Spacer()

            Button(uiText(key: "subtitle_style.save", source: AppUIStrings.subtitleStyleSaveTitle)) {
                onSaveUserDefault(draft.normalized)
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 14)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.16)
            )
            .accessibilityIdentifier("button.subtitle_style.save_user_default")
        }
    }

    nonisolated static let textColorRecommendations = [
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF5C8A",
        "#FF3B30",
        "#B8E986",
        "#FFD6A5",
        "#CDB4DB",
        "#000000"
    ]

    nonisolated static let effectColorRecommendations = [
        "#000000",
        "#1F2937",
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF3B30",
        "#8E44AD",
        "#2ECC71",
        "#F39C12"
    ]

    nonisolated static let backgroundColorRecommendations = [
        "#FFF3B0",
        "#FFD6A5",
        "#FFCAD4",
        "#F4C2C2",
        "#F6D6AD",
        "#F7C6C7",
        "#CDE7BE",
        "#BFE3EC",
        "#D8C4F2",
        "#C9D6FF"
    ]

    static let srtColorRecommendations = [
        "#579DFF",
        "#75C76B",
        "#FF9F2F",
        "#D682FF",
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF3B30",
        "#FF5C8A",
        "#B8E986",
        "#FFD6A5",
        "#CDB4DB",
        "#2EC4B6",
        "#F72585",
        "#000000"
    ]

    private static func hexString(from color: Color) -> String {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "#FFFFFF"
        }
        return String(
            format: "#%02X%02X%02X",
            Int(round(red * 255)),
            Int(round(green * 255)),
            Int(round(blue * 255))
        )
    }

    var popupWidth: CGFloat {
        horizontalSizeClass == .compact ? 390 : 620
    }

    var popupHeight: CGFloat {
        horizontalSizeClass == .compact ? 638 : 724
    }

    var tabContentHeight: CGFloat {
        horizontalSizeClass == .compact ? 326 : 364
    }

    func cancelAndDismiss() {
        onChange(settings.normalized)
        onCancel()
    }

    func stepperRow(
        _ title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int,
        valueLabel: ((Int) -> String)? = nil
    ) -> some View {
        controlRow(title: title) {
            HStack(spacing: 8) {
                Button("-") {
                    value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.16)
                )

                Text(valueLabel?(value.wrappedValue) ?? "\(value.wrappedValue)")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.9))
                    .frame(width: 52, height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(editorInterfaceSettings.palette.chromeWash(0.035))
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.accentPrimary.opacity(0.18)
                    )

                Button("+") {
                    value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.16)
                )
            }
        }
    }

    func sliderRow(
        _ title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int,
        valueLabel: ((Int) -> String)? = nil
    ) -> some View {
        controlRow(title: title) {
            HStack(spacing: 8) {
                Text("\(range.lowerBound)")
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.5))

                Slider(
                    value: Binding<Double>(
                        get: { Double(value.wrappedValue) },
                        set: { value.wrappedValue = Int($0.rounded()) }
                    ),
                    in: Double(range.lowerBound)...Double(range.upperBound),
                    step: Double(step)
                )
                .tint(editorInterfaceSettings.palette.accentPrimary)

                Text("\(range.upperBound)")
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.5))

                Text(valueLabel?(value.wrappedValue) ?? "\(value.wrappedValue)")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.9))
                    .frame(width: 52, height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(editorInterfaceSettings.palette.chromeWash(0.035))
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.accentPrimary.opacity(0.18)
                    )
            }
        }
    }

    var iconAlignmentMenu: some View {
        controlRow(title: uiText(AppUIStrings.subtitleStyleIconAlignmentTitle)) {
            HStack(spacing: 6) {
                iconAlignmentButton(
                    title: uiText(AppUIStrings.subtitleStyleIconAlignmentOffTitle),
                    mode: .off,
                    width: 70
                )
                iconAlignmentButton(
                    title: uiText(AppUIStrings.subtitleStyleIconAlignmentLongestLineTitle),
                    mode: .longestLine,
                    width: horizontalSizeClass == .compact ? 116 : 132
                )
            }
        }
    }

    func iconAlignmentButton(
        title: String,
        mode: SubtitleIconAlignmentMode,
        width: CGFloat
    ) -> some View {
        Button(title) {
            draft.iconAlignmentMode = mode
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(draft.iconAlignmentMode == mode ? editorInterfaceSettings.palette.accentOnPrimary : editorInterfaceSettings.palette.chromeInk(0.78))
        .frame(width: width, height: TaptionControlMetrics.minimumTouchTargetHeight)
        .background(draft.iconAlignmentMode == mode ? editorInterfaceSettings.palette.accentPrimaryStrongFill : editorInterfaceSettings.palette.chromeWash(0.045))
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .accessibilityIdentifier("button.subtitle_style.icon_alignment.\(mode.rawValue)")
    }

    func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    // Key-based localization for controls whose English source is (or may be)
    // shared with other controls, so they must not collide in the flat .strings
    // source keyspace. English falls back to `source`.
    func uiText(key: String, source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}

enum StyleTab: String, CaseIterable {
    case text
    case effect
    case background
    case export
    case speaker

    var title: String {
        switch self {
        case .text:
            return AppUIStrings.subtitleStyleTextTabTitle
        case .effect:
            return AppUIStrings.subtitleStyleEffectTabTitle
        case .background:
            return AppUIStrings.subtitleStyleBackgroundTabTitle
        case .export:
            return AppUIStrings.subtitleStyleExportTabTitle
        case .speaker:
            return AppUIStrings.subtitleStyleSpeakerTabTitle
        }
    }
}

private struct TransparentCheckerboardView: View {
    let squareSize: CGFloat

    var body: some View {
        Canvas { context, size in
            let tileSize = max(4, squareSize)
            let columns = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.08, green: 0.085, blue: 0.09)))

            for row in 0...rows {
                for column in 0...columns {
                    let isLightTile = (row + column).isMultiple(of: 2)
                    let rect = CGRect(
                        x: CGFloat(column) * tileSize,
                        y: CGFloat(row) * tileSize,
                        width: tileSize,
                        height: tileSize
                    )
                    let color = isLightTile
                        ? Color.white.opacity(0.20)
                        : Color.black.opacity(0.18)
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .overlay(
            LinearGradient(
                colors: [
                    Color.black.opacity(0.22),
                    Color.black.opacity(0.04),
                    Color.black.opacity(0.24)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .accessibilityHidden(true)
    }
}
