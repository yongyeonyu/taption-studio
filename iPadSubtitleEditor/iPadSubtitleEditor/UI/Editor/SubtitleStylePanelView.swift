import SwiftUI

struct StyledSubtitleTextView: View {
    let text: String
    let settings: SubtitleStyleSettings
    var compact = false
    var speaker: String? = nil
    var isPremiumActive: Bool = false

    private func speakerColor(for speakerID: String?) -> Color {
        let slot = SpeakerPresentation.slot(for: speakerID)
        return SpeakerPalette.color(hex: slot.colorHex)
    }

    private func isEmoji(_ string: String) -> Bool {
        guard let firstScalar = string.unicodeScalars.first else { return false }
        return firstScalar.properties.isEmoji && (firstScalar.value > 0x238C || string.count > 1)
    }

    var body: some View {
        let normalized = settings.normalized
        let (speakerPrefix, speakerImage): (String, String) = {
            if isPremiumActive, let speaker {
                let normalizedSpeaker = SpeakerPresentation.normalizedID(speaker) ?? speaker
                if normalizedSpeaker == "00" {
                    return (normalized.speakerS1Prefix, normalized.speakerS1Image)
                } else if normalizedSpeaker == "01" {
                    return (normalized.speakerS2Prefix, normalized.speakerS2Image)
                } else if normalizedSpeaker == "02" {
                    return (normalized.speakerS3Prefix, normalized.speakerS3Image)
                } else {
                    return ("", "")
                }
            } else {
                return ("", "")
            }
        }()

        let displayedText = (speakerPrefix.isEmpty ? "" : speakerPrefix + " ") + (text.isEmpty ? "Subtitle preview" : text)

        HStack(spacing: compact ? 6 : 8) {
            if !speakerImage.isEmpty {
                ZStack {
                    Circle()
                        .fill(speakerColor(for: speaker).opacity(0.18))
                        .frame(width: compact ? 16 : 22, height: compact ? 16 : 22)
                        .overlay(Circle().stroke(speakerColor(for: speaker).opacity(0.8), lineWidth: 1))

                    if isEmoji(speakerImage) {
                        Text(speakerImage)
                            .font(.system(size: compact ? 10 : 13))
                    } else {
                        Image(systemName: speakerImage)
                            .font(.system(size: compact ? 8 : 11, weight: .bold))
                            .foregroundStyle(speakerColor(for: speaker))
                    }
                }
            }

            Text(displayedText)
                .font(subtitleFont(for: normalized))
                .foregroundStyle(SpeakerPalette.color(hex: normalized.textColorHex))
                .multilineTextAlignment(textAlignment(for: normalized.alignment))
                .lineSpacing(CGFloat(normalized.lineSpacing) * (compact ? 0.08 : 0.14))
                .fixedSize(horizontal: false, vertical: true)
                .subtitleTextOutline(
                    color: SpeakerPalette.color(hex: normalized.borderColorHex),
                    width: normalized.borderWidth
                )
                .subtitleTextShadow(settings: normalized)
        }
        .frame(minWidth: backgroundMinimumWidth(for: normalized), alignment: frameAlignment(for: normalized.alignment))
        .padding(.horizontal, normalized.isBackgroundEnabled ? backgroundHorizontalPadding(for: normalized) : 0)
        .padding(.vertical, normalized.isBackgroundEnabled ? backgroundVerticalPadding(for: normalized) : 0)
        .background {
            if normalized.isBackgroundEnabled {
                RoundedRectangle(cornerRadius: backgroundCornerRadius(for: normalized), style: .continuous)
                    .fill(
                        SpeakerPalette.color(hex: normalized.backgroundColorHex)
                            .opacity(Double(normalized.backgroundOpacityPercent) / 100.0)
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment(for: normalized.alignment))
        .offset(y: CGFloat(-normalized.verticalOffset) * (compact ? 0.08 : 0.12) * 5.0)
        .accessibilityIdentifier("preview.subtitle_style")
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
        let scale = compact ? 0.28 : 0.34
        return max(compact ? 12 : 14, min(compact ? 26 : 34, CGFloat(settings.fontSize) * scale))
    }

    private func backgroundHorizontalPadding(for settings: SubtitleStyleSettings) -> CGFloat {
        max(8, min(28, CGFloat(settings.backgroundMargin) * 0.7))
    }

    private func backgroundVerticalPadding(for settings: SubtitleStyleSettings) -> CGFloat {
        max(5, min(18, CGFloat(settings.backgroundMargin) * 0.36))
    }

    private func backgroundCornerRadius(for settings: SubtitleStyleSettings) -> CGFloat {
        max(0, min(compact ? 20 : 30, CGFloat(settings.backgroundCornerRadius) * (compact ? 0.22 : 0.32)))
    }

    private func backgroundMinimumWidth(for settings: SubtitleStyleSettings) -> CGFloat? {
        guard settings.isBackgroundEnabled, settings.backgroundWidth > 0 else {
            return nil
        }
        let scale: CGFloat = compact ? 0.62 : 0.78
        return max(0, min(compact ? 220 : 360, CGFloat(settings.backgroundWidth) * scale))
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
    let onPurchase: () -> Void
    let onRestore: () -> Void
    let onCancel: () -> Void
    let onApply: (SubtitleStyleSettings) -> Void

    @State private var draft: SubtitleStyleSettings
    @State private var selectedTab: StyleTab = .text
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool = false,
        onPurchase: @escaping () -> Void = {},
        onRestore: @escaping () -> Void = {},
        onCancel: @escaping () -> Void,
        onApply: @escaping (SubtitleStyleSettings) -> Void
    ) {
        self.settings = settings
        self.isPremiumActive = isPremiumActive
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onCancel = onCancel
        self.onApply = onApply
        _draft = State(initialValue: settings.normalized)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(alignment: .leading, spacing: 12) {
                header
                styleTabs
                preview
                tabContentContainer
                footer
            }
            .padding(horizontalSizeClass == .compact ? 14 : 18)
            .frame(width: popupWidth, height: popupHeight, alignment: .topLeading)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.cyan.opacity(0.74), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.55), radius: 28, x: 0, y: 18)
            .padding(.horizontal, 18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.subtitle_style")
    }

    private var header: some View {
        HStack {
            Text(AppUIStrings.subtitleStyleTitle)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.white)
            Spacer()
        }
    }

    private var styleTabs: some View {
        HStack(spacing: 0) {
            ForEach(StyleTab.allCases, id: \.self) { tab in
                Button(tab.title) {
                    selectedTab = tab
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(selectedTab == tab ? Color.black : Color.white.opacity(0.78))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(selectedTab == tab ? Color.cyan.opacity(0.92) : Color.white.opacity(0.035))
                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                .accessibilityIdentifier("button.subtitle_style.tab.\(tab.rawValue)")
            }
        }
    }

    private var preview: some View {
        ZStack {
            TransparentCheckerboardView(squareSize: horizontalSizeClass == .compact ? 9 : 12)
            VStack {
                Spacer()
                StyledSubtitleTextView(
                    text: horizontalSizeClass == .compact
                        ? "Subtitle preview"
                        : "Subtitle preview ABC 123\nSecond line preview",
                    settings: draft,
                    compact: horizontalSizeClass == .compact,
                    speaker: "00",
                    isPremiumActive: isPremiumActive
                )
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            }
        }
        .frame(height: horizontalSizeClass == .compact ? 92 : 126)
        .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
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
            stepperRow(AppUIStrings.subtitleStyleFontSizeTitle, value: $draft.fontSize, range: 10...100, step: 1)
            alignmentRow
            stepperRow(AppUIStrings.subtitleStyleLineSpacingTitle, value: $draft.lineSpacing, range: 0...50, step: 1)
            stepperRow(AppUIStrings.subtitleStyleVerticalPositionTitle, value: $draft.verticalOffset, range: -80...80, step: 5)
            Toggle(AppUIStrings.subtitleStyleBoldTitle, isOn: $draft.isBold)
                .toggleStyle(.switch)
                .foregroundStyle(Color.white.opacity(0.86))
            colorSwatches(title: AppUIStrings.subtitleStyleTextColorTitle, selection: $draft.textColorHex)
        }
    }

    private var effectControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            stepperRow(AppUIStrings.subtitleStyleBorderWidthTitle, value: $draft.borderWidth, range: 0...20, step: 1)
            colorSwatches(title: AppUIStrings.subtitleStyleBorderColorTitle, selection: $draft.borderColorHex)
            Toggle(AppUIStrings.subtitleStyleShadowTitle, isOn: $draft.isShadowEnabled)
                .toggleStyle(.switch)
                .foregroundStyle(Color.white.opacity(0.86))
            stepperRow(AppUIStrings.subtitleStyleShadowXTitle, value: $draft.shadowOffsetX, range: -20...20, step: 1)
            stepperRow(AppUIStrings.subtitleStyleShadowYTitle, value: $draft.shadowOffsetY, range: -20...20, step: 1)
            colorSwatches(title: AppUIStrings.subtitleStyleShadowColorTitle, selection: $draft.shadowColorHex)
        }
    }

    private var backgroundControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(AppUIStrings.subtitleStyleBackgroundTitle, isOn: $draft.isBackgroundEnabled)
                .toggleStyle(.switch)
                .foregroundStyle(Color.white.opacity(0.86))
            colorSwatches(title: AppUIStrings.subtitleStyleBackgroundColorTitle, selection: $draft.backgroundColorHex)
            stepperRow(AppUIStrings.subtitleStyleBackgroundOpacityTitle, value: $draft.backgroundOpacityPercent, range: 0...100, step: 5)
            stepperRow(AppUIStrings.subtitleStyleBackgroundRadiusTitle, value: $draft.backgroundCornerRadius, range: 0...80, step: 1)
            stepperRow(AppUIStrings.subtitleStyleBackgroundMarginTitle, value: $draft.backgroundMargin, range: 0...100, step: 2)
            stepperRow(
                AppUIStrings.subtitleStyleBackgroundWidthTitle,
                value: $draft.backgroundWidth,
                range: 0...320,
                step: 10,
                valueLabel: { $0 == 0 ? AppUIStrings.subtitleStyleBackgroundWidthAutoTitle : "\($0)" }
            )
        }
    }

    private var fontRow: some View {
        controlRow(title: AppUIStrings.subtitleStyleFontTitle) {
            Menu {
                ForEach(SubtitleStyleFontCatalog.families, id: \.self) { family in
                    Button(family) {
                        draft.fontFamily = family
                    }
                    .accessibilityIdentifier("button.subtitle_style.font.\(fontIdentifier(for: family))")
                }
            } label: {
                HStack(spacing: 6) {
                    Text(draft.fontFamily)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text("v")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.86))
                .frame(width: horizontalSizeClass == .compact ? 150 : 190, height: 30)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
            .accessibilityIdentifier("button.subtitle_style.font_menu")
        }
    }

    private var alignmentRow: some View {
        controlRow(title: AppUIStrings.subtitleStyleAlignmentTitle) {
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

    private func fontIdentifier(for family: String) -> String {
        family
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }

    private func colorSwatches(title: String, selection: Binding<String>) -> some View {
        controlRow(title: title) {
            HStack(spacing: 7) {
                ForEach(Self.swatches, id: \.self) { hex in
                    Button {
                        selection.wrappedValue = hex
                    } label: {
                        SpeakerPalette.color(hex: hex)
                            .frame(width: 28, height: 28)
                            .overlay(Rectangle().stroke(Color.white.opacity(selection.wrappedValue == hex ? 0.92 : 0.22), lineWidth: selection.wrappedValue == hex ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.subtitle_style.color.\(hex.replacingOccurrences(of: "#", with: ""))")
                }
            }
        }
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
            Button(AppUIStrings.subtitleStyleResetTitle) {
                draft = .desktopDefault
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.8))
            .frame(height: 34)
            .padding(.horizontal, 14)
            .overlay(Rectangle().stroke(Color.white.opacity(0.14), lineWidth: 1))
            .accessibilityIdentifier("button.subtitle_style.reset")

            Spacer()

            Button(AppUIStrings.subtitleStyleApplyTitle) {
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

    private static let swatches = [
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF3B30",
        "#000000"
    ]

    private var popupWidth: CGFloat {
        horizontalSizeClass == .compact ? 390 : 620
    }

    private var popupHeight: CGFloat {
        horizontalSizeClass == .compact ? 510 : 586
    }

    private var tabContentHeight: CGFloat {
        horizontalSizeClass == .compact ? 236 : 264
    }

    private var speakerControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !isPremiumActive {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.cyan)
                        Text("Premium Speaker Customization")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.white)
                    }

                    Text("Attach custom prefixes (e.g. '[John]:') or beautiful avatar icons to S1, S2, and S3 speakers to make your subtitles pop!")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 8) {
                        Button(action: onPurchase) {
                            Text("Unlock Premium & Remove Ads")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Color.cyan.opacity(0.95))
                                .accessibilityIdentifier("button.speaker_custom.purchase")
                        }
                        .buttonStyle(.plain)

                        Button(action: onRestore) {
                            Text("Restore Purchase")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.72))
                                .padding(.vertical, 4)
                                .accessibilityIdentifier("button.speaker_custom.restore")
                        }
                        .buttonStyle(.plain)
                    }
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
                                    .fill(SpeakerPalette.color(hex: slot.colorHex))
                                    .frame(width: 8, height: 8)
                                Text(slotName)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(SpeakerPalette.color(hex: slot.colorHex))
                            }

                            HStack(spacing: 12) {
                                Text("Prefix")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                TextField("e.g. [S\(index + 1)] or Name: ", text: Binding(
                                    get: {
                                        if index == 0 { return draft.speakerS1Prefix }
                                        else if index == 1 { return draft.speakerS2Prefix }
                                        else { return draft.speakerS3Prefix }
                                    },
                                    set: { val in
                                        if index == 0 { draft.speakerS1Prefix = val }
                                        else if index == 1 { draft.speakerS2Prefix = val }
                                        else { draft.speakerS3Prefix = val }
                                    }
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
                                Text("Avatar")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                    .frame(width: 50, alignment: .leading)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        Button {
                                            setSpeakerImage(for: index, to: "")
                                        } label: {
                                            Text("None")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(speakerImage(for: index).isEmpty ? Color.black : Color.white.opacity(0.7))
                                                .frame(width: 26, height: 26)
                                                .background(speakerImage(for: index).isEmpty ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
                                                .clipShape(Circle())
                                                .overlay(Circle().stroke(Color.white.opacity(speakerImage(for: index).isEmpty ? 0.9 : 0.2), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)

                                        ForEach(Self.avatarPresets, id: \.self) { preset in
                                            Button {
                                                setSpeakerImage(for: index, to: preset)
                                            } label: {
                                                ZStack {
                                                    Circle()
                                                        .fill(speakerImage(for: index) == preset ? Color.cyan.opacity(0.92) : Color.white.opacity(0.045))
                                                        .frame(width: 26, height: 26)
                                                        .overlay(Circle().stroke(Color.white.opacity(speakerImage(for: index) == preset ? 0.9 : 0.2), lineWidth: 1))

                                                    if isEmoji(preset) {
                                                        Text(preset)
                                                            .font(.system(size: 13))
                                                    } else {
                                                        Image(systemName: preset)
                                                            .font(.system(size: 10, weight: .bold))
                                                            .foregroundStyle(speakerImage(for: index) == preset ? Color.black : Color.white)
                                                    }
                                                }
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 2)
                                }
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.015))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.06), lineWidth: 1))
                    }
                }
            }
        }
    }

    private func speakerImage(for index: Int) -> String {
        if index == 0 { return draft.speakerS1Image }
        else if index == 1 { return draft.speakerS2Image }
        else { return draft.speakerS3Image }
    }

    private func setSpeakerImage(for index: Int, to preset: String) {
        if index == 0 { draft.speakerS1Image = preset }
        else if index == 1 { draft.speakerS2Image = preset }
        else { draft.speakerS3Image = preset }
    }

    private static let avatarPresets = [
        "👤", "🎙️", "🦊", "🦁", "🤖", "🌟",
        "person.fill", "mic.fill", "star.fill", "waveform"
    ]

    private func isEmoji(_ string: String) -> Bool {
        guard let firstScalar = string.unicodeScalars.first else { return false }
        return firstScalar.properties.isEmoji && (firstScalar.value > 0x238C || string.count > 1)
    }
}

private enum StyleTab: String, CaseIterable {
    case text
    case effect
    case background
    case speaker

    var title: String {
        switch self {
        case .text:
            return AppUIStrings.subtitleStyleTextTabTitle
        case .effect:
            return AppUIStrings.subtitleStyleEffectTabTitle
        case .background:
            return AppUIStrings.subtitleStyleBackgroundTabTitle
        case .speaker:
            return "Speaker"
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
