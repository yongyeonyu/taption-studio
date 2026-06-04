import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct StyledSubtitleTextView: View {
    let text: String
    let settings: SubtitleStyleSettings
    var compact = false
    var speaker: String? = nil
    var speakerLineAssignments: [String?]? = nil
    var isPremiumActive: Bool = false
    var backgroundFitReferenceWidth: CGFloat? = nil
    var presentationContainerWidth: CGFloat? = nil
    var presentationContainerHeight: CGFloat? = nil

    @State private var measuredLineWidths: [Int: CGFloat] = [:]

    private var usesFitBackgroundWidth: Bool {
        settings.normalized.isBackgroundEnabled && settings.normalized.backgroundWidthMode == .fit
    }

    private var effectiveAlignment: SubtitleStyleAlignment {
        usesFitBackgroundWidth ? .center : settings.normalized.alignment
    }

    private func speakerColor(for speakerID: String?) -> Color {
        let hex = settings.normalized.speakerColorHex(forSpeakerID: speakerID)
            ?? SpeakerPresentation.slot(for: speakerID).colorHex
        return SpeakerPalette.color(hex: hex)
    }

    var body: some View {
        let normalized = settings.normalized
        let resolvedText = text.isEmpty ? "Subtitle preview" : text
        let decoratedLines = SpeakerDecoratedTextLayout.lines(
            text: resolvedText,
            speakerLineAssignments: speakerLineAssignments,
            fallbackSpeaker: speaker,
            settings: normalized,
            isPremiumActive: isPremiumActive
        )
        let horizontalPadding = normalized.isBackgroundEnabled ? backgroundHorizontalPadding(for: normalized) : 0
        let verticalPadding = normalized.isBackgroundEnabled ? backgroundVerticalPadding(for: normalized) : 0
        let fitBackgroundWidth = fitBackgroundWidth(for: normalized)
        let lineFrameWidth = longestLineFrameWidth(for: decoratedLines, settings: normalized)
        subtitleContent(
            settings: normalized,
            decoratedLines: decoratedLines,
            lineFrameWidth: lineFrameWidth
        )
        .multilineTextAlignment(textAlignment(for: effectiveAlignment))
        .padding(.horizontal, fitBackgroundWidth == nil ? horizontalPadding : 0)
        .padding(.vertical, verticalPadding)
        .background {
            if normalized.isBackgroundEnabled {
                RoundedRectangle(cornerRadius: backgroundCornerRadius(for: normalized), style: .continuous)
                    .fill(
                        SpeakerPalette.color(hex: normalized.backgroundColorHex)
                            .opacity(Double(normalized.backgroundOpacityPercent) / 100.0)
                    )
                    .frame(width: fitBackgroundWidth)
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: fitBackgroundWidth == nil ? frameAlignment(for: effectiveAlignment) : .center
        )
        .offset(y: -resolvedVerticalOffset(for: normalized))
        .accessibilityIdentifier("preview.subtitle_style")
    }

    @ViewBuilder
    private func subtitleContent(
        settings: SubtitleStyleSettings,
        decoratedLines: [SpeakerDecoratedTextLine],
        lineFrameWidth: CGFloat?
    ) -> some View {
        VStack(
            alignment: frameHorizontalAlignment(for: effectiveAlignment),
            spacing: resolvedLineSpacing(for: settings)
        ) {
            ForEach(decoratedLines, id: \.index) { line in
                subtitleLine(
                    line,
                    settings: settings
                )
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: SubtitleLineWidthPreferenceKey.self,
                            value: [line.index: proxy.size.width]
                        )
                    }
                )
                .frame(width: lineFrameWidth, alignment: frameAlignment(for: effectiveAlignment))
            }
        }
        .onPreferenceChange(SubtitleLineWidthPreferenceKey.self) { nextWidths in
            measuredLineWidths = nextWidths
        }
    }

    private func subtitleFont(for settings: SubtitleStyleSettings) -> Font {
        let size = overlayFontSize(for: settings)
        let weight: Font.Weight = settings.isBold ? .bold : .regular
        if settings.fontFamily == "System" {
            return .system(size: size, weight: weight)
        }
        return .custom(settings.fontFamily, size: size).weight(weight)
    }

    private func overlayFontSize(for settings: SubtitleStyleSettings) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.fontSize(
                baseFontSize: settings.fontSize,
                containerWidth: presentationContainerWidth,
                containerHeight: presentationContainerHeight
            )
        }
        let scale = compact ? 0.28 : 0.34
        return max(compact ? 12 : 14, min(compact ? 26 : 34, CGFloat(settings.fontSize) * scale))
    }

    private func avatarSize(for settings: SubtitleStyleSettings) -> CGFloat {
        max(compact ? 14 : 18, overlayFontSize(for: settings) * (compact ? 0.92 : 1.04))
    }

    private func backgroundHorizontalPadding(for settings: SubtitleStyleSettings) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return max(
                8,
                SubtitleOverlayPresentationMetrics.backgroundMargin(
                    baseMargin: settings.backgroundMargin,
                    containerWidth: presentationContainerWidth,
                    containerHeight: presentationContainerHeight
                ) * 0.7
            ) + manualBackgroundAdditionalInset(for: settings)
        }
        return max(8, min(28, CGFloat(settings.backgroundMargin) * 0.7))
            + manualBackgroundAdditionalInset(for: settings)
    }

    private func backgroundVerticalPadding(for settings: SubtitleStyleSettings) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return max(
                5,
                SubtitleOverlayPresentationMetrics.backgroundMargin(
                    baseMargin: settings.backgroundMargin,
                    containerWidth: presentationContainerWidth,
                    containerHeight: presentationContainerHeight
                ) * 0.5
            )
        }
        return max(5, min(18, CGFloat(settings.backgroundMargin) * 0.36))
    }

    private func backgroundCornerRadius(for settings: SubtitleStyleSettings) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return max(
                0,
                SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
                    baseCornerRadius: settings.backgroundCornerRadius,
                    containerWidth: presentationContainerWidth,
                    containerHeight: presentationContainerHeight
                )
            )
        }
        return max(0, min(compact ? 20 : 30, CGFloat(settings.backgroundCornerRadius) * (compact ? 0.22 : 0.32)))
    }

    private func manualBackgroundAdditionalInset(for settings: SubtitleStyleSettings) -> CGFloat {
        guard
            settings.isBackgroundEnabled,
            settings.backgroundWidthMode == .manual,
            settings.backgroundWidth > 0
        else {
            return 0
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            let totalAdditionalWidth = SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
                baseWidth: settings.backgroundWidth,
                containerWidth: presentationContainerWidth,
                containerHeight: presentationContainerHeight
            )
            return max(0, totalAdditionalWidth / 2)
        }
        let totalAdditionalWidthScale: CGFloat = compact ? 0.62 : 0.78
        let totalAdditionalWidth = min(
            compact ? 220 : 360,
            CGFloat(settings.backgroundWidth) * totalAdditionalWidthScale
        )
        return max(0, totalAdditionalWidth / 2)
    }

    private func resolvedLineSpacing(for settings: SubtitleStyleSettings) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.lineSpacing(
                baseLineSpacing: settings.lineSpacing,
                containerWidth: presentationContainerWidth,
                containerHeight: presentationContainerHeight
            )
        }
        return CGFloat(settings.lineSpacing) * (compact ? 0.08 : 0.14)
    }

    private func resolvedVerticalOffset(for settings: SubtitleStyleSettings) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.verticalOffset(
                baseOffset: settings.verticalOffset,
                containerWidth: presentationContainerWidth,
                containerHeight: presentationContainerHeight ?? presentationContainerWidth
            )
        }
        return CGFloat(settings.verticalOffset) * (compact ? 0.08 : 0.12) * 5.0
    }

    private func fitBackgroundWidth(for settings: SubtitleStyleSettings) -> CGFloat? {
        guard
            settings.isBackgroundEnabled,
            settings.backgroundWidthMode == .fit,
            let backgroundFitReferenceWidth,
            backgroundFitReferenceWidth > 0,
            let fitFraction = settings.backgroundFitFraction
        else {
            return nil
        }
        return max(24, backgroundFitReferenceWidth * fitFraction)
    }

    private func longestLineFrameWidth(
        for lines: [SpeakerDecoratedTextLine],
        settings: SubtitleStyleSettings
    ) -> CGFloat? {
        guard SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
            lineCount: lines.count,
            iconAlignmentMode: settings.iconAlignmentMode
        ) else {
            return nil
        }

        let measuredWidth = lines.compactMap { measuredLineWidths[$0.index] }.max() ?? 0
        let estimatedWidth = lines
            .map { estimatedLineWidth(for: $0, settings: settings) }
            .max() ?? 0
        let contentWidth = max(24, measuredWidth, estimatedWidth)
        let maximumWidth = maxLineFrameWidth()
        return min(maximumWidth, contentWidth)
    }

    private func estimatedLineWidth(
        for line: SpeakerDecoratedTextLine,
        settings: SubtitleStyleSettings
    ) -> CGFloat {
        let fontSize = overlayFontSize(for: settings)
        let textCharacterCount = max(1, line.text.count + (line.prefixText?.count ?? 0))
        let textWidth = CGFloat(textCharacterCount) * fontSize * 0.56
        let avatarWidth = line.avatarToken == nil ? 0 : avatarSize(for: settings) + (compact ? 6 : 8)
        let prefixGap = line.prefixText == nil ? 0 : fontSize * 0.34
        return ceil(textWidth + avatarWidth + prefixGap)
    }

    private func maxLineFrameWidth() -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return max(24, presentationContainerWidth)
        }
        return compact ? 320 : 520
    }

    @ViewBuilder
    private func subtitleLine(
        _ line: SpeakerDecoratedTextLine,
        settings: SubtitleStyleSettings
    ) -> some View {
        HStack(spacing: compact ? 6 : 8) {
            if let avatarToken = line.avatarToken {
                SpeakerAvatarBadgeView(
                    token: avatarToken,
                    accentColor: speakerColor(for: line.speakerID),
                    size: avatarSize(for: settings),
                    cropMode: line.avatarCropMode ?? .circle,
                    showsBorder: line.avatarShowsBorder ?? true
                )
            }

            if let prefixText = line.prefixText, !prefixText.isEmpty {
                Text(prefixText + " ")
                    .font(subtitleFont(for: settings))
                    .foregroundStyle(speakerColor(for: line.speakerID))
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text(line.text.isEmpty ? " " : line.text)
                .font(subtitleFont(for: settings))
                .foregroundStyle(SpeakerPalette.color(hex: settings.textColorHex))
                .fixedSize(horizontal: true, vertical: false)
                .subtitleTextOutline(
                    color: SpeakerPalette.color(hex: settings.borderColorHex),
                    width: settings.borderWidth
                )
                .subtitleTextShadow(settings: settings)
        }
    }

    private func textAlignment(for alignment: SubtitleStyleAlignment) -> TextAlignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }

    private func frameAlignment(for alignment: SubtitleStyleAlignment) -> Alignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }

    private func frameHorizontalAlignment(for alignment: SubtitleStyleAlignment) -> HorizontalAlignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }
}

private struct SubtitleLineWidthPreferenceKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private extension View {
    func subtitleTextOutline(color: Color, width: Int) -> some View {
        modifier(SubtitleTextOutlineModifier(color: color, width: width))
    }

    func subtitleTextShadow(settings: SubtitleStyleSettings) -> some View {
        modifier(SubtitleTextShadowModifier(settings: settings))
    }
}

private struct SubtitleTextOutlineModifier: ViewModifier {
    let color: Color
    let width: Int

    func body(content: Content) -> some View {
        let offset = CGFloat(max(0, min(4, width))) * 0.45
        content
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: offset, y: 0)
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: -offset, y: 0)
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: 0, y: offset)
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: 0, y: -offset)
    }
}

private struct SubtitleTextShadowModifier: ViewModifier {
    let settings: SubtitleStyleSettings

    func body(content: Content) -> some View {
        content.shadow(
            color: settings.isShadowEnabled ? SpeakerPalette.color(hex: settings.shadowColorHex).opacity(0.78) : .clear,
            radius: 0,
            x: CGFloat(settings.shadowOffsetX) * 0.28,
            y: CGFloat(settings.shadowOffsetY) * 0.28
        )
    }
}

struct SubtitleStylePopupView: View {
    let settings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsUHD: Bool
    let showsSpeakerSettings: Bool
    let showsVideoWithSubtitlesExport: Bool
    let showsCustomFontImport: Bool
    let showsIconAlignment: Bool
    let currentVideoName: String
    let currentVideoResolution: CGSize
    let isSubtitleVideoExportInProgress: Bool
    let subtitleVideoExportOperation: SubtitleVideoExportProgressOperation?
    let onPurchase: () -> Void
    let onRestore: () -> Void
    let onCancel: () -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onExportSubtitleVideo: (SubtitleStyleSettings, SubtitleVideoExportWidthMode, Int?) -> Void
    let onExportVideoWithSubtitles: (SubtitleStyleSettings) -> Void
    let onChange: (SubtitleStyleSettings) -> Void
    let onApply: (SubtitleStyleSettings) -> Void
    let onLoadUserDefault: () -> SubtitleStyleSettings
    let onSaveUserDefault: (SubtitleStyleSettings) -> Void

    @State private var draft: SubtitleStyleSettings
    @State private var selectedTab: StyleTab = .text
    @State private var subtitleVideoExportWidthSelection: SubtitleVideoExportWidthSelection
    @State private var avatarLibrarySnapshot = SpeakerAvatarLibrarySnapshot()
    @State private var activeAvatarLibrarySpeakerIndex: Int?
    @State private var pendingAvatarImportSpeakerIndex: Int?
    @State private var isAvatarImporterPresented = false
    @State private var avatarImportMessage: String?
    @State private var customFontLibrarySnapshot = CustomFontLibrarySnapshot()
    @State private var isCustomFontImporterPresented = false
    @State private var customFontImportMessage: String?
    @State private var isSaveConfirmationPresented = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.appUILocalization) private var appUILocalization

    init(
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool = false,
        showsSpeakerSettings: Bool = false,
        showsVideoWithSubtitlesExport: Bool = true,
        showsCustomFontImport: Bool = true,
        showsIconAlignment: Bool = true,
        currentVideoName: String = "",
        currentVideoResolution: CGSize = .zero,
        isSubtitleVideoExportInProgress: Bool = false,
        subtitleVideoExportOperation: SubtitleVideoExportProgressOperation? = nil,
        showsUHD: Bool? = nil,
        onPurchase: @escaping () -> Void = {},
        onRestore: @escaping () -> Void = {},
        onCancel: @escaping () -> Void,
        onRequestPremiumFeature: @escaping (PremiumFeature) -> Void = { _ in },
        onExportSubtitleVideo: @escaping (SubtitleStyleSettings, SubtitleVideoExportWidthMode, Int?) -> Void = { _, _, _ in },
        onExportVideoWithSubtitles: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        onChange: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        onApply: @escaping (SubtitleStyleSettings) -> Void,
        onLoadUserDefault: @escaping () -> SubtitleStyleSettings = { .desktopDefault },
        onSaveUserDefault: @escaping (SubtitleStyleSettings) -> Void = { _ in }
    ) {
        self.settings = settings
        self.isPremiumActive = isPremiumActive
        self.showsUHD = showsUHD ?? (AppEnvironment.current.isInternalBuild || isPremiumActive)
        self.showsSpeakerSettings = showsSpeakerSettings
        self.showsVideoWithSubtitlesExport = showsVideoWithSubtitlesExport
        self.showsCustomFontImport = showsCustomFontImport
        self.showsIconAlignment = showsIconAlignment
        self.currentVideoName = currentVideoName
        self.currentVideoResolution = currentVideoResolution
        self.isSubtitleVideoExportInProgress = isSubtitleVideoExportInProgress
        self.subtitleVideoExportOperation = subtitleVideoExportOperation
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onCancel = onCancel
        self.onRequestPremiumFeature = onRequestPremiumFeature
        self.onExportSubtitleVideo = onExportSubtitleVideo
        self.onExportVideoWithSubtitles = onExportVideoWithSubtitles
        self.onChange = onChange
        self.onApply = onApply
        self.onLoadUserDefault = onLoadUserDefault
        self.onSaveUserDefault = onSaveUserDefault
        _draft = State(initialValue: settings.normalized)
        let initialVideoWidth = max(Int(currentVideoResolution.width.rounded()), 0)
        let initialWidthSelection: SubtitleVideoExportWidthSelection
        if initialVideoWidth > 0 {
            initialWidthSelection = .matchLoadedVideo
        } else {
            initialWidthSelection = isPremiumActive ? .fhd : .hd
        }
        _subtitleVideoExportWidthSelection = State(
            initialValue: initialWidthSelection
        )
    }

    static func availableTabIDs(showsSpeakerSettings: Bool) -> [String] {
        availableTabs(showsSpeakerSettings: showsSpeakerSettings).map(\.rawValue)
    }

    private static func availableTabs(showsSpeakerSettings: Bool) -> [StyleTab] {
        showsSpeakerSettings
            ? StyleTab.allCases
            : StyleTab.allCases.filter { $0 != .speaker }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture {
                    let changed = draft.normalized != settings.normalized
                    if changed {
                        isSaveConfirmationPresented = true
                    } else {
                        onCancel()
                    }
                }

            VStack(alignment: .leading, spacing: 12) {
                header
                styleTabs
                preview
                if showsIconAlignment {
                    iconAlignmentMenu
                }
                tabContentContainer
                Spacer(minLength: 0)
                footer
            }
            .padding(horizontalSizeClass == .compact ? 14 : 18)
            .frame(width: popupWidth, height: popupHeight, alignment: .topLeading)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.55), radius: 28, x: 0, y: 18)
            .padding(.horizontal, 18)

            if let activeAvatarLibrarySpeakerIndex {
                speakerAvatarLibraryOverlay(for: activeAvatarLibrarySpeakerIndex)
            }

            if isSaveConfirmationPresented {
                ZStack {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .onTapGesture {
                            cancelAndDismiss()
                        }

                    VStack(spacing: 20) {
                        Text("Save changes?")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)

                        Button(action: {
                            onSaveUserDefault(draft.normalized)
                            onApply(draft.normalized)
                            isSaveConfirmationPresented = false
                            onCancel()
                        }) {
                            Text("Save")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Color.cyan)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                    .frame(width: 240)
                    .background(Color(red: 0.08, green: 0.09, blue: 0.11))
                    .border(Color.white.opacity(0.12), width: 1)
                    .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 6)
                }
                .zIndex(100)
            }
        }
        .task {
            reloadAvatarLibrarySnapshot()
            reloadCustomFontLibrarySnapshot()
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
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.white)
            Spacer()
        }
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
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(
                    selectedTab == tab
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : Color.white.opacity(0.78)
                )
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(
                    selectedTab == tab
                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                        : Color.white.opacity(0.035)
                )
                .overlay(
                    Rectangle()
                        .stroke(
                            selectedTab == tab
                                ? editorInterfaceSettings.palette.accentPrimaryBorder
                                : Color.white.opacity(0.14),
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
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    @ViewBuilder
    private var tabContent: some View {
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

    private var tabContentContainer: some View {
        ScrollView(.vertical, showsIndicators: false) {
            tabContent
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(height: tabContentHeight, alignment: .top)
        .clipped()
    }

    private var textControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            fontRow
            sliderRow(uiText(AppUIStrings.subtitleStyleFontSizeTitle), value: $draft.fontSize, range: 10...100, step: 1)
            alignmentRow
            stepperRow(uiText(AppUIStrings.subtitleStyleLineSpacingTitle), value: $draft.lineSpacing, range: 0...50, step: 1)
            stepperRow(uiText(AppUIStrings.subtitleStyleVerticalPositionTitle), value: $draft.verticalOffset, range: -80...80, step: 5)
            Toggle(uiText(AppUIStrings.subtitleStyleBoldTitle), isOn: $draft.isBold)
                .toggleStyle(.switch)
                .foregroundStyle(Color.white.opacity(0.86))
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleTextColorTitle),
                selection: $draft.textColorHex,
                recommendations: Self.textColorRecommendations
            )
        }
    }

    private var effectControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            stepperRow(uiText(AppUIStrings.subtitleStyleBorderWidthTitle), value: $draft.borderWidth, range: 0...20, step: 1)
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleBorderColorTitle),
                selection: $draft.borderColorHex,
                recommendations: Self.effectColorRecommendations
            )
            Toggle(uiText(AppUIStrings.subtitleStyleShadowTitle), isOn: $draft.isShadowEnabled)
                .toggleStyle(.switch)
                .foregroundStyle(Color.white.opacity(0.86))
            stepperRow(uiText(AppUIStrings.subtitleStyleShadowXTitle), value: $draft.shadowOffsetX, range: -20...20, step: 1)
            stepperRow(uiText(AppUIStrings.subtitleStyleShadowYTitle), value: $draft.shadowOffsetY, range: -20...20, step: 1)
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleShadowColorTitle),
                selection: $draft.shadowColorHex,
                recommendations: Self.effectColorRecommendations
            )
        }
    }

    private var backgroundControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(uiText(AppUIStrings.subtitleStyleBackgroundTitle), isOn: $draft.isBackgroundEnabled)
                .toggleStyle(.switch)
                .foregroundStyle(Color.white.opacity(0.86))
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleBackgroundColorTitle),
                selection: $draft.backgroundColorHex,
                recommendations: Self.backgroundColorRecommendations
            )
            stepperRow(uiText(AppUIStrings.subtitleStyleBackgroundOpacityTitle), value: $draft.backgroundOpacityPercent, range: 0...100, step: 5)
            stepperRow(uiText(AppUIStrings.subtitleStyleBackgroundRadiusTitle), value: $draft.backgroundCornerRadius, range: 0...80, step: 1)
            stepperRow(uiText(AppUIStrings.subtitleStyleBackgroundMarginTitle), value: $draft.backgroundMargin, range: 0...100, step: 2)
            backgroundWidthModeRow
            if draft.backgroundWidthMode == .manual {
                stepperRow(
                    uiText(AppUIStrings.subtitleStyleBackgroundWidthTitle),
                    value: $draft.backgroundWidth,
                    range: 0...320,
                    step: 10
                )
            } else {
                backgroundFitRow
            }
        }
    }

    private var backgroundWidthModeRow: some View {
        controlRow(title: uiText(AppUIStrings.subtitleStyleBackgroundWidthModeTitle)) {
            HStack(spacing: 6) {
                backgroundModeButton(
                    title: uiText(AppUIStrings.subtitleStyleBackgroundWidthModeManualTitle),
                    mode: .manual,
                    width: 82
                )
                backgroundModeButton(
                    title: uiText(AppUIStrings.subtitleStyleBackgroundWidthModeFitTitle),
                    mode: .fit,
                    width: 82
                )
            }
        }
    }

    private var backgroundFitRow: some View {
        let presetBinding = Binding<Int>(
            get: { draft.backgroundFitPreset.rawValue },
            set: { nextValue in
                if let preset = SubtitleBackgroundFitPreset(rawValue: nextValue) {
                    draft.backgroundFitPreset = preset
                }
            }
        )

        return stepperRow(
            uiText(AppUIStrings.subtitleStyleBackgroundFitTitle),
            value: presetBinding,
            range: 50...100,
            step: 10,
            valueLabel: { "\($0)%" }
        )
    }

    private var exportControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(uiText(AppUIStrings.subtitleVideoExportTitle))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.white)

            controlRow(title: uiText(AppUIStrings.subtitleVideoExportCurrentVideoTitle)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(currentVideoDisplayName))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(currentVideoWidth > 0 ? Color.white.opacity(0.88) : Color.white.opacity(0.56))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text(currentVideoDetailText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.cyan.opacity(0.84))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            controlRow(title: uiText(AppUIStrings.subtitleVideoExportRenderWidthTitle)) {
                VStack(alignment: .leading, spacing: 8) {
                    exportWidthSelectionButton(
                        title: autoButtonTitle,
                        selection: .matchLoadedVideo,
                        requiresPremium: false,
                        width: showsUHD ? 222 : 146
                    )

                     HStack(spacing: 6) {
                        exportWidthSelectionButton(
                            title: uiText(AppUIStrings.subtitleVideoExportPresetHDTitle),
                            selection: .hd,
                            width: 70
                        )
                        exportWidthSelectionButton(
                            title: uiText(AppUIStrings.subtitleVideoExportPresetFHDTitle),
                            selection: .fhd,
                            requiresPremium: false,
                            width: 70
                        )
                        if showsUHD {
                            exportWidthSelectionButton(
                                title: uiText(AppUIStrings.subtitleVideoExportPresetUHDTitle),
                                selection: .uhd,
                                requiresPremium: !isPremiumActive,
                                width: 70
                            )
                        }
                    }
                }
            }

            Text(uiText(AppUIStrings.subtitleVideoExportAutoWidthDetail))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.56))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                if selectedSubtitleVideoExportRequiresPremium && !isPremiumActive {
                    onRequestPremiumFeature(.subtitleVideoExport)
                    return
                }
                let exportRequest = selectedSubtitleVideoExportRequest
                onExportSubtitleVideo(
                    draft.normalized,
                    exportRequest.widthMode,
                    exportRequest.customWidth
                )
            } label: {
                HStack {
                    Spacer()
                    if isSubtitleVideoExportInProgress && subtitleVideoExportOperation == .subtitleOnly {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Color.black)
                    }
                    Text(uiText(AppUIStrings.subtitleVideoExportButtonTitle))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.black)
                    Spacer()
                }
                .frame(height: 38)
                .background(Color.cyan.opacity(0.95))
                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.subtitle_style.export_subtitle_video")

            if showsVideoWithSubtitlesExport {
                Button {
                    if !isPremiumActive {
                        onRequestPremiumFeature(.videoWithSubtitlesExport)
                        return
                    }
                    onExportVideoWithSubtitles(draft.normalized)
                } label: {
                    HStack {
                        Spacer()
                        if isSubtitleVideoExportInProgress && subtitleVideoExportOperation == .videoWithSubtitles {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color.black)
                        }
                        Text(uiText(AppUIStrings.videoWithSubtitlesExportButtonTitle))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.black)
                        Spacer()
                    }
                    .frame(height: 38)
                    .background(Color.cyan.opacity(0.95))
                    .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .overlay(alignment: .topLeading) {
                        if !isPremiumActive {
                            PremiumCrownBadgeView(compact: true)
                                .offset(x: 5, y: 5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.subtitle_style.export_video_with_subtitles")
            }
        }
    }

    private var fontRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            controlRow(title: uiText(AppUIStrings.subtitleStyleFontTitle)) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(SubtitleStyleFontCatalog.families(in: customFontLibrarySnapshot), id: \.self) { family in
                            Button(fontDisplayTitle(for: family)) {
                                draft.fontFamily = family
                            }
                            .accessibilityIdentifier("button.subtitle_style.font.\(fontIdentifier(for: family))")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(fontDisplayTitle(for: draft.fontFamily))
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                            Text("v")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.86))
                        .frame(width: horizontalSizeClass == .compact ? 112 : 168, height: 30)
                        .background(Color.white.opacity(0.045))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .accessibilityIdentifier("button.subtitle_style.font_menu")

                    if showsCustomFontImport {
                        Button {
                            guard isPremiumActive else {
                                onRequestPremiumFeature(.customFontImport)
                                return
                            }
                            customFontImportMessage = nil
                            isCustomFontImporterPresented = true
                        } label: {
                            Text(uiText(AppUIStrings.subtitleStyleFontAddTitle))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(isPremiumActive ? Color.black : Color.white.opacity(0.86))
                                .frame(width: 54, height: 30)
                                .background(isPremiumActive ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
                                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                                .overlay(alignment: .topTrailing) {
                                    if !isPremiumActive {
                                        PremiumCrownBadgeView(compact: true)
                                            .offset(x: 4, y: -6)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("button.subtitle_style.font_add")
                    }
                }
            }

            if showsCustomFontImport,
               let customFontImportMessage,
               !customFontImportMessage.isEmpty {
                Text(customFontImportMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .padding(.leading, horizontalSizeClass == .compact ? 124 : 182)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var alignmentRow: some View {
        controlRow(title: uiText(AppUIStrings.subtitleStyleAlignmentTitle)) {
            HStack(spacing: 6) {
                ForEach(SubtitleStyleAlignment.allCases, id: \.self) { alignment in
                    Button(alignment.displayName) {
                        draft.alignment = alignment
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(draft.alignment == alignment ? Color.black : Color.white.opacity(0.78))
                    .frame(width: 70, height: 30)
                    .background(draft.alignment == alignment ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
                    .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .accessibilityIdentifier("button.subtitle_style.align.\(alignment.rawValue)")
                }
            }
        }
    }

    private var iconAlignmentMenu: some View {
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

    private func iconAlignmentButton(
        title: String,
        mode: SubtitleIconAlignmentMode,
        width: CGFloat
    ) -> some View {
        Button(title) {
            draft.iconAlignmentMode = mode
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(draft.iconAlignmentMode == mode ? Color.black : Color.white.opacity(0.78))
        .frame(width: width, height: 30)
        .background(draft.iconAlignmentMode == mode ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
        .accessibilityIdentifier("button.subtitle_style.icon_alignment.\(mode.rawValue)")
    }

    private func stepperRow(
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
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white)
                .frame(width: 34, height: 30)
                .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))

                Text(valueLabel?(value.wrappedValue) ?? "\(value.wrappedValue)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.9))
                    .frame(width: 46, height: 30)
                    .background(Color.white.opacity(0.035))
                    .overlay(Rectangle().stroke(Color.cyan.opacity(0.18), lineWidth: 1))

                Button("+") {
                    value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
                }
                .buttonStyle(.plain)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white)
                .frame(width: 34, height: 30)
                .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int,
        valueLabel: ((Int) -> String)? = nil
    ) -> some View {
        controlRow(title: title) {
            HStack(spacing: 8) {
                Text("\(range.lowerBound)")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.5))

                Slider(
                    value: Binding<Double>(
                        get: { Double(value.wrappedValue) },
                        set: { value.wrappedValue = Int($0.rounded()) }
                    ),
                    in: Double(range.lowerBound)...Double(range.upperBound),
                    step: Double(step)
                )
                .tint(Color.cyan)

                Text("\(range.upperBound)")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.5))

                Text(valueLabel?(value.wrappedValue) ?? "\(value.wrappedValue)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.9))
                    .frame(width: 46, height: 30)
                    .background(Color.white.opacity(0.035))
                    .overlay(Rectangle().stroke(Color.cyan.opacity(0.18), lineWidth: 1))
            }
        }
    }

    private func backgroundModeButton(
        title: String,
        mode: SubtitleBackgroundWidthMode,
        width: CGFloat
    ) -> some View {
        Button(title) {
            draft.backgroundWidthMode = mode
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(
            draft.backgroundWidthMode == mode
                ? Color.black
                : Color.white.opacity(0.78)
        )
        .frame(width: width, height: 30)
        .background(
            draft.backgroundWidthMode == mode
                ? Color.cyan.opacity(0.92)
                : Color.white.opacity(0.045)
        )
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
        .accessibilityIdentifier("button.subtitle_style.background_width_mode.\(mode.rawValue)")
    }

    private func exportWidthSelectionButton(
        title: String,
        selection: SubtitleVideoExportWidthSelection,
        requiresPremium: Bool = false,
        width: CGFloat
    ) -> some View {
        Button(title) {
            if requiresPremium && !isPremiumActive {
                onRequestPremiumFeature(.subtitleVideoExport)
                return
            }
            subtitleVideoExportWidthSelection = selection
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(
            subtitleVideoExportWidthSelection == selection
                ? Color.black
                : Color.white.opacity(0.78)
        )
        .frame(width: width, height: 30)
        .background(
            subtitleVideoExportWidthSelection == selection
                ? Color.cyan.opacity(0.92)
                : Color.white.opacity(0.045)
        )
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
        .overlay(alignment: .topLeading) {
            if requiresPremium && !isPremiumActive {
                PremiumCrownBadgeView(compact: true)
                    .offset(x: 3, y: 3)
            }
        }
    }

    private var currentVideoWidth: Int {
        max(Int(currentVideoResolution.width.rounded()), 0)
    }

    private var currentVideoHeight: Int {
        max(Int(currentVideoResolution.height.rounded()), 0)
    }

    private var currentVideoDisplayName: String {
        let trimmed = currentVideoName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AppUIStrings.subtitleVideoExportCurrentVideoUnavailable : trimmed
    }

    private var currentVideoDetailText: String {
        guard currentVideoWidth > 0, currentVideoHeight > 0 else {
            return AppUIStrings.subtitleVideoExportCurrentVideoUnavailable
        }
        return "\(currentVideoWidth)x\(currentVideoHeight)"
    }

    private var autoButtonTitle: String {
        guard currentVideoWidth > 0 else {
            return "Auto"
        }
        if !isPremiumActive && currentVideoWidth > 1920 {
            return "Auto [\(currentVideoWidth) -> 1920]"
        } else {
            return "Auto [\(currentVideoWidth)]"
        }
    }

    private var matchLoadedVideoRequiresPremium: Bool {
        false
    }

    private var selectedSubtitleVideoExportRequest: (widthMode: SubtitleVideoExportWidthMode, customWidth: Int?) {
        switch subtitleVideoExportWidthSelection {
        case .matchLoadedVideo:
            return (.matchLoadedVideo, nil)
        case .hd:
            return (.custom, 1280)
        case .fhd:
            return (.custom, 1920)
        case .uhd:
            if !showsUHD {
                return (.custom, 1920)
            }
            return (.custom, 3840)
        }
    }

    private var selectedSubtitleVideoExportRequiresPremium: Bool {
        let exportRequest = selectedSubtitleVideoExportRequest
        return SubtitleVideoExportRenderer.requiresPremium(
            widthMode: exportRequest.widthMode,
            customWidth: exportRequest.customWidth,
            loadedVideoWidth: currentVideoWidth > 0 ? currentVideoWidth : nil
        )
    }

    private func fontIdentifier(for family: String) -> String {
        family
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }

    private var customFontImportContentTypes: [UTType] {
        let fontTypes = [
            UTType(filenameExtension: "ttf"),
            UTType(filenameExtension: "otf")
        ].compactMap { $0 }
        return fontTypes.isEmpty ? [.data] : fontTypes
    }

    private func fontDisplayTitle(for family: String) -> String {
        if let asset = customFontLibrarySnapshot.normalized.importedFonts.first(where: { font in
            font.postScriptName == family || font.familyName == family
        }) {
            return asset.displayName
        }
        return family
    }

    private func colorSelector(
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
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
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
                                    .overlay(Rectangle().stroke(Color.white.opacity(selection.wrappedValue.uppercased() == hex.uppercased() ? 0.92 : 0.22), lineWidth: selection.wrappedValue.uppercased() == hex.uppercased() ? 2 : 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("button.subtitle_style.color.\(hex.replacingOccurrences(of: "#", with: ""))")
                        }
                    }
                }
            }
        }
    }

    private func colorPickerBinding(_ selection: Binding<String>) -> Binding<Color> {
        Binding<Color>(
            get: {
                SpeakerPalette.color(hex: selection.wrappedValue)
            },
            set: { color in
                selection.wrappedValue = Self.hexString(from: color)
            }
        )
    }

    private func controlRow<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.62))
                .frame(width: horizontalSizeClass == .compact ? 112 : 170, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(uiText(AppUIStrings.subtitleStyleResetTitle)) {
                draft = SubtitleStyleSettings.desktopDefault.normalized
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.8))
            .frame(height: 34)
            .padding(.horizontal, 14)
            .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            .accessibilityIdentifier("button.subtitle_style.reset")

            Button("Load") {
                draft = onLoadUserDefault().normalized
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.8))
            .frame(height: 34)
            .padding(.horizontal, 14)
            .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            .accessibilityIdentifier("button.subtitle_style.load")

            Button(uiText(AppUIStrings.subtitleStyleSaveTitle)) {
                onSaveUserDefault(draft.normalized)
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.86))
            .frame(height: 34)
            .padding(.horizontal, 14)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            .accessibilityIdentifier("button.subtitle_style.save_user_default")

            Spacer()

            Button(uiText(AppUIStrings.subtitleStyleApplyTitle)) {
                onApply(draft.normalized)
            }
            .buttonStyle(.plain)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Color.black)
            .frame(height: 36)
            .padding(.horizontal, 24)
            .background(Color.cyan.opacity(0.95))
            .accessibilityIdentifier("button.subtitle_style.apply")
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

    private static let srtColorRecommendations = [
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

    private var popupWidth: CGFloat {
        horizontalSizeClass == .compact ? 390 : 620
    }

    private var popupHeight: CGFloat {
        horizontalSizeClass == .compact ? 638 : 724
    }

    private var tabContentHeight: CGFloat {
        horizontalSizeClass == .compact ? 326 : 364
    }

    private var speakerControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !isPremiumActive {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.cyan)
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerCustomizationTitle))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.white)
                    }

                    Text(uiText(AppUIStrings.subtitleStyleSpeakerCustomizationDetail))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: {
                        onRequestPremiumFeature(.speakerSettings)
                    }) {
                        Text(uiText(AppUIStrings.premiumFeatureUnlockTitle))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(Color.cyan.opacity(0.95))
                            .accessibilityIdentifier("button.speaker_custom.purchase")
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(14)
                .background(Color.white.opacity(0.03))
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.12), lineWidth: 1))
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(0..<3, id: \.self) { index in
                        let slot = SpeakerPresentation.slots[index]
                        let slotName = "S\(index + 1) (\(slot.name))"

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(SpeakerPalette.color(hex: draft.speakerColorHex(for: index)))
                                    .frame(width: 8, height: 8)
                                Text(slotName)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(SpeakerPalette.color(hex: draft.speakerColorHex(for: index)))
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                TextField(uiText(AppUIStrings.subtitleStyleSpeakerPrefixPlaceholder(index + 1)), text: Binding(
                                    get: { draft.speakerPrefix(for: index) },
                                    set: { draft.setSpeakerPrefix($0, for: index) }
                                ))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .background(Color.white.opacity(0.045))
                                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        speakerAvatarMainPickerButton(
                                            token: nil,
                                            speakerIndex: index
                                        )
                                        ForEach(avatarLibrarySnapshot.favoriteTokensForPicker(including: speakerImage(for: index)), id: \.self) { token in
                                            speakerAvatarMainPickerButton(
                                                token: token,
                                                speakerIndex: index
                                            )
                                        }
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 2)
                                }
                            }

                            HStack(spacing: 8) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoritesTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 8) {
                                    Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarMoreTitle)) {
                                        activeAvatarLibrarySpeakerIndex = index
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .frame(height: 28)
                                    .padding(.horizontal, 10)
                                    .background(Color.white.opacity(0.045))
                                    .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))

                                    Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                                        pendingAvatarImportSpeakerIndex = index
                                        isAvatarImporterPresented = true
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.black)
                                    .frame(height: 28)
                                    .padding(.horizontal, 10)
                                    .background(Color.cyan.opacity(0.92))
                                }
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarCropTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 6) {
                                    speakerAvatarCropModeButton(
                                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarCircleTitle),
                                        mode: .circle,
                                        speakerIndex: index
                                    )
                                    speakerAvatarCropModeButton(
                                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarOriginalTitle),
                                        mode: .original,
                                        speakerIndex: index
                                    )
                                }
                            }

                            HStack(spacing: 12) {
                                Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderTitle))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                HStack(spacing: 6) {
                                    speakerAvatarBorderButton(
                                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderOnTitle),
                                        showsBorder: true,
                                        speakerIndex: index
                                    )
                                    speakerAvatarBorderButton(
                                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarBorderOffTitle),
                                        showsBorder: false,
                                        speakerIndex: index
                                    )
                                }
                            }

                            if let avatarImportMessage, !avatarImportMessage.isEmpty {
                                Text(avatarImportMessage)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.66))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.015))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.06), lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.white)

                        Text(uiText(AppUIStrings.subtitleStyleSpeakerColorMappingDetail))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.62))
                            .fixedSize(horizontal: false, vertical: true)

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(SpeakerPresentation.directAssignmentSlots.enumerated()), id: \.offset) { offset, slot in
                                colorSelector(
                                    title: "S\(offset + 1)",
                                    selection: speakerColorBinding(for: offset),
                                    recommendations: Self.srtColorRecommendations
                                )
                                .accessibilityIdentifier("row.subtitle_style.speaker_color.\(slot.id)")
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.02))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
        }
    }

    private func speakerImage(for index: Int) -> String {
        draft.speakerImage(for: index)
    }

    private func setSpeakerImage(for index: Int, to preset: String) {
        draft.setSpeakerImage(preset, for: index)
    }

    private func speakerColorBinding(for index: Int) -> Binding<String> {
        Binding<String>(
            get: { draft.speakerColorHex(for: index) },
            set: { draft.setSpeakerColorHex($0, for: index) }
        )
    }

    private func speakerAvatarCropMode(for index: Int) -> SpeakerAvatarCropMode {
        draft.speakerAvatarCropMode(for: index)
    }

    private func setSpeakerAvatarCropMode(_ mode: SpeakerAvatarCropMode, for index: Int) {
        draft.setSpeakerAvatarCropMode(mode, for: index)
    }

    private func speakerAvatarShowsBorder(for index: Int) -> Bool {
        draft.speakerAvatarShowsBorder(for: index)
    }

    private func setSpeakerAvatarShowsBorder(_ showsBorder: Bool, for index: Int) {
        draft.setSpeakerAvatarShowsBorder(showsBorder, for: index)
    }

    private func speakerAvatarMainPickerButton(
        token: String?,
        speakerIndex: Int
    ) -> some View {
        let selectedToken = speakerImage(for: speakerIndex)
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let isSelected = (token ?? "") == selectedToken
        return Button {
            setSpeakerImage(for: speakerIndex, to: token ?? "")
        } label: {
            Group {
                if let token, !token.isEmpty {
                    SpeakerAvatarBadgeView(
                        token: token,
                        accentColor: isSelected ? Color.black : accentColor,
                        size: 26,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: speakerAvatarShowsBorder(for: speakerIndex)
                    )
                } else {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.74))
                        .frame(width: 26, height: 26)
                        .background(isSelected ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(isSelected ? 0.92 : 0.2), lineWidth: 1)
                        )
                }
            }
            .padding(2)
            .frame(minWidth: 30, minHeight: 30)
            .background(isSelected && token != nil ? Color.cyan.opacity(0.92) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.white.opacity(isSelected && token != nil ? 0.92 : 0.14), lineWidth: token == nil ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func speakerAvatarCropModeButton(
        title: String,
        mode: SpeakerAvatarCropMode,
        speakerIndex: Int
    ) -> some View {
        let isSelected = speakerAvatarCropMode(for: speakerIndex) == mode
        return Button(title) {
            setSpeakerAvatarCropMode(mode, for: speakerIndex)
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
        .frame(width: 86, height: 28)
        .background(isSelected ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func speakerAvatarBorderButton(
        title: String,
        showsBorder: Bool,
        speakerIndex: Int
    ) -> some View {
        let isSelected = speakerAvatarShowsBorder(for: speakerIndex) == showsBorder
        return Button(title) {
            setSpeakerAvatarShowsBorder(showsBorder, for: speakerIndex)
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
        .frame(width: 86, height: 28)
        .background(isSelected ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    @ViewBuilder
    private func speakerAvatarLibraryOverlay(for speakerIndex: Int) -> some View {
        let slot = SpeakerPresentation.slots[speakerIndex]
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let selectedToken = speakerImage(for: speakerIndex)
        let importedAssets = avatarLibrarySnapshot.normalized.importedAssets

        Color.black.opacity(0.52)
            .ignoresSafeArea()
            .onTapGesture {
                activeAvatarLibrarySpeakerIndex = nil
            }

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarLibraryTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(slot.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(accentColor)
                }
                Spacer()
                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarDoneTitle)) {
                    activeAvatarLibrarySpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(height: 30)
                .padding(.horizontal, 12)
                .background(Color.cyan.opacity(0.92))
            }

            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarLibraryDetail))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.64))

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoritesTitle),
                        tokens: avatarLibrarySnapshot.favoriteTokensForPicker(including: selectedToken),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarMenTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .male).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarWomenTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .female).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarCharactersTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .character).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    avatarLibrarySection(
                        title: uiText(AppUIStrings.subtitleStyleSpeakerAvatarAnimalsTitle),
                        tokens: SpeakerAvatarCatalog.builtInAvatars(in: .animal).map(\.token),
                        speakerIndex: speakerIndex
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedTitle))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.86))

                        if importedAssets.isEmpty {
                            Text(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportedEmptyDetail))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.52))
                        } else {
                            LazyVGrid(columns: avatarLibraryColumns, alignment: .leading, spacing: 10) {
                                ForEach(importedAssets) { asset in
                                    avatarLibraryTile(
                                        token: asset.token,
                                        label: asset.displayName,
                                        speakerIndex: speakerIndex
                                    )
                                }
                            }
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarNoneTitle)) {
                    setSpeakerImage(for: speakerIndex, to: "")
                    activeAvatarLibrarySpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.82))
                .frame(height: 30)
                .padding(.horizontal, 12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))

                Button(uiText(AppUIStrings.subtitleStyleSpeakerAvatarImportTitle)) {
                    pendingAvatarImportSpeakerIndex = speakerIndex
                    isAvatarImporterPresented = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(height: 30)
                .padding(.horizontal, 12)
                .background(Color.cyan.opacity(0.92))
            }
        }
        .padding(16)
        .frame(width: horizontalSizeClass == .compact ? 360 : 520, height: horizontalSizeClass == .compact ? 430 : 470, alignment: .topLeading)
        .background(Color(red: 0.05, green: 0.053, blue: 0.058))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.6), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.48), radius: 24, x: 0, y: 16)
        .padding(.horizontal, 18)
    }

    private func avatarLibrarySection(
        title: String,
        tokens: [String],
        speakerIndex: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.86))

            LazyVGrid(columns: avatarLibraryColumns, alignment: .leading, spacing: 10) {
                ForEach(tokens, id: \.self) { token in
                    avatarLibraryTile(
                        token: token,
                        label: avatarLabel(for: token),
                        speakerIndex: speakerIndex
                    )
                }
            }
        }
    }

    private func avatarLibraryTile(
        token: String,
        label: String,
        speakerIndex: Int
    ) -> some View {
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let isSelected = speakerImage(for: speakerIndex) == token
        let isFavorite = avatarLibrarySnapshot.normalized.favoriteTokens.contains(token)
        return ZStack(alignment: .topLeading) {
            Button {
                setSpeakerImage(for: speakerIndex, to: token)
                activeAvatarLibrarySpeakerIndex = nil
            } label: {
                VStack(spacing: 6) {
                    SpeakerAvatarBadgeView(
                        token: token,
                        accentColor: isSelected ? Color.black : accentColor,
                        size: 34,
                        cropMode: speakerAvatarCropMode(for: speakerIndex),
                        showsBorder: speakerAvatarShowsBorder(for: speakerIndex)
                    )
                    Text(label)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.78))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 86)
                .background(isSelected ? Color.cyan.opacity(0.92) : Color.white.opacity(0.04))
                .overlay(Rectangle().stroke(Color.white.opacity(isSelected ? 0.88 : 0.14), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                avatarLibrarySnapshot.toggleFavorite(token: token)
                persistAvatarLibrarySnapshot()
            } label: {
                Image(systemName: isFavorite ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isFavorite ? Color.yellow.opacity(0.96) : Color.white.opacity(0.72))
                    .frame(width: 22, height: 22)
                    .background(Color.black.opacity(0.58))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                isFavorite
                    ? uiText(AppUIStrings.subtitleStyleSpeakerAvatarUnfavoriteTitle)
                    : uiText(AppUIStrings.subtitleStyleSpeakerAvatarFavoriteTitle)
            )
            .padding(5)
        }
    }

    private var avatarLibraryColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: 10), count: horizontalSizeClass == .compact ? 4 : 5)
    }

    private func avatarLabel(for token: String) -> String {
        if let assetID = SpeakerAvatarCatalog.assetID(for: token),
           let asset = avatarLibrarySnapshot.importedAssets.first(where: { $0.id == assetID }) {
            return asset.displayName
        }
        return SpeakerAvatarCatalog.displayName(for: token) ?? token
    }

    private func cancelAndDismiss() {
        onChange(settings.normalized)
        onCancel()
    }

    private func reloadAvatarLibrarySnapshot() {
        do {
            avatarLibrarySnapshot = try SpeakerAvatarCatalog.sharedStore.loadSnapshot()
            avatarImportMessage = nil
        } catch {
            avatarLibrarySnapshot = SpeakerAvatarLibrarySnapshot()
            avatarImportMessage = localizedAvatarSaveFailedMessage(error.localizedDescription)
        }
    }

    private func reloadCustomFontLibrarySnapshot() {
        customFontLibrarySnapshot = CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)
        if !customFontLibrarySnapshot.containsFontName(draft.fontFamily),
           !SubtitleStyleFontCatalog.families.contains(draft.fontFamily) {
            draft.fontFamily = SubtitleStyleFontCatalog.defaultFontFamily
        }
    }

    private func persistAvatarLibrarySnapshot() {
        do {
            try SpeakerAvatarCatalog.sharedStore.saveSnapshot(avatarLibrarySnapshot)
        } catch {
            avatarImportMessage = localizedAvatarSaveFailedMessage(error.localizedDescription)
        }
    }

    private func handleAvatarImportResult(_ result: Result<[URL], Error>) {
        guard let speakerIndex = pendingAvatarImportSpeakerIndex else { return }
        defer { pendingAvatarImportSpeakerIndex = nil }

        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let asset = try SpeakerAvatarCatalog.sharedStore.importImage(from: url)
                avatarLibrarySnapshot.upsertImportedAsset(asset)
                avatarLibrarySnapshot.toggleFavorite(token: asset.token)
                try SpeakerAvatarCatalog.sharedStore.saveSnapshot(avatarLibrarySnapshot)
                setSpeakerImage(for: speakerIndex, to: asset.token)
                avatarImportMessage = nil
            } catch {
                avatarImportMessage = localizedAvatarImportFailedMessage(error.localizedDescription)
            }
        case .failure(let error):
            avatarImportMessage = localizedAvatarImportFailedMessage(error.localizedDescription)
        }
    }

    private func handleCustomFontImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                var snapshot = CustomFontLibraryCatalog.registeredSnapshot()
                let font = try CustomFontLibraryCatalog.sharedStore.importFont(from: url)
                snapshot.upsertImportedFont(font)
                try CustomFontLibraryCatalog.sharedStore.saveSnapshot(snapshot)
                customFontLibrarySnapshot = snapshot.normalized
                CustomFontLibraryCatalog.updateCachedSnapshot(customFontLibrarySnapshot)
                draft.fontFamily = font.fontName
                customFontImportMessage = localizedFontImportSuccessMessage(font.displayName)
            } catch {
                customFontImportMessage = localizedFontImportFailedMessage(error.localizedDescription)
            }
        case .failure(let error):
            customFontImportMessage = localizedFontImportFailedMessage(error.localizedDescription)
        }
    }

    private func localizedAvatarImportFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate,
            replacements: ["{reason}": reason]
        )
    }

    private func localizedAvatarSaveFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleSpeakerAvatarSaveFailedTemplate,
            replacements: ["{reason}": reason]
        )
    }

    private func localizedFontImportSuccessMessage(_ font: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleFontImportSuccessTemplate,
            replacements: ["{font}": font]
        )
    }

    private func localizedFontImportFailedMessage(_ reason: String) -> String {
        appUILocalization.text(
            AppUIStrings.subtitleStyleFontImportFailedTemplate,
            replacements: ["{reason}": reason]
        )
    }

    private func premiumFeature(for tab: StyleTab) -> PremiumFeature? {
        switch tab {
        case .text, .effect, .background, .export:
            return nil
        case .speaker:
            return .speakerSettings
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

private enum StyleTab: String, CaseIterable {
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

private enum SubtitleVideoExportWidthSelection: String, CaseIterable {
    case matchLoadedVideo = "match_loaded_video"
    case hd
    case fhd
    case uhd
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
