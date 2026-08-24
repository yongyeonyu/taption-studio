import SwiftUI

// MARK: - Per-speaker prefix style editor
//
// Owner (build 38): "화자의 접두어 부분만 별도로 글꼴 적용하게 접두어 옆에
// 스타일 버튼 추가", "접두어 스타일은 배경, 글꼴 등 현재 수정 가능한 내용 모두
// 적용."
//
// The card mirrors every span-scoped control the Text/Effect/Background tabs
// expose and reuses their row builders, so a prefix can carry its own font,
// size, weight, color, border, shadow and background box. Alignment, line
// spacing, text height and background width mode stay out: they place the whole
// caption block and cannot apply to one span.
//
// It carries no text field, so it needs no keyboard-aware placement; it is
// presented like the avatar library — scrim plus centred card inside the style
// popup.
extension SubtitleStylePopupView {
    @ViewBuilder
    func speakerPrefixStyleOverlay(for speakerIndex: Int) -> some View {
        let slot = SpeakerPresentation.slots[speakerIndex]
        let accentColor = SpeakerPalette.color(hex: draft.speakerColorHex(for: speakerIndex))
        let style = speakerPrefixStyleBinding(for: speakerIndex)

        editorInterfaceSettings.palette.overlayScrim
            .ignoresSafeArea()
            .onTapGesture {
                activePrefixStyleSpeakerIndex = nil
            }

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(displaySpeakerName(for: speakerIndex, slot: slot))
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(accentColor)
                }
                Spacer()
                Button(uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleDoneTitle)) {
                    activePrefixStyleSpeakerIndex = nil
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .padding(.horizontal, 12)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .accessibilityIdentifier("button.subtitle_style.prefix_style.done")
            }

            Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleDetail))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.64))
                .fixedSize(horizontal: false, vertical: true)

            prefixStylePreview(for: speakerIndex, slot: slot)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    prefixStyleFontSection(style)
                    prefixStyleColorSection(style)
                    prefixStyleEffectSection(style)
                    prefixStyleBackgroundSection(style)
                }
                .padding(.bottom, PopupViewportPolicy.scrollContentBottomInset(
                    overlaidFooterHeight: 0
                ))
            }
            .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))

            Button(uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleResetTitle)) {
                style.wrappedValue = .inherited
            }
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.82))
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 12)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.14)
            )
            .accessibilityIdentifier("button.subtitle_style.prefix_style.reset")
        }
        .padding(16)
        .frame(
            width: horizontalSizeClass == .compact ? 360 : 520,
            height: horizontalSizeClass == .compact ? 430 : 470,
            alignment: .topLeading
        )
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .padding(.horizontal, 18)
        .accessibilityIdentifier("popup.subtitle_style.prefix_style")
    }

    /// The prefix as it will be drawn, over the same checkerboard the main style
    /// preview uses, so a background box reads correctly against transparency.
    func prefixStylePreview(for speakerIndex: Int, slot: SpeakerSlot) -> some View {
        let previewPrefix = draft.speakerPrefix(for: speakerIndex)
        let previewText = previewPrefix.isEmpty
            ? uiText(AppUIStrings.subtitleStyleSpeakerPrefixPlaceholder(speakerIndex + 1))
            : previewPrefix
        var previewSettings = draft.normalized
        previewSettings.setSpeakerPrefix(previewText, for: speakerIndex)
        return StyledSubtitleTextView(
            text: uiText(AppUIStrings.subtitleStyleSpeakerPrefixStylePreviewText),
            settings: previewSettings,
            compact: true,
            speaker: slot.id,
            speakerLineAssignments: [slot.id],
            isPremiumActive: true
        )
        .padding(.horizontal, 12)
        .frame(height: 54)
        .frame(maxWidth: .infinity)
        .background(editorInterfaceSettings.palette.chromeWash(0.05))
        .taptionSoftCardChrome(
            border: editorInterfaceSettings.palette.border
        )
        .accessibilityIdentifier("preview.subtitle_style.prefix_style")
    }

    func speakerPrefixStyleBinding(for index: Int) -> Binding<SubtitlePrefixStyle> {
        Binding<SubtitlePrefixStyle>(
            get: { draft.speakerPrefixStyle(for: index) },
            set: { draft.setSpeakerPrefixStyle($0, for: index) }
        )
    }

    @ViewBuilder
    func prefixStyleFontSection(_ style: Binding<SubtitlePrefixStyle>) -> some View {
        Toggle(
            uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleCustomFontTitle),
            isOn: style.usesCustomFont
        )
        .toggleStyle(.taptionStandard)
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
        .accessibilityIdentifier("toggle.subtitle_style.prefix_style.custom_font")

        if style.wrappedValue.usesCustomFont {
            prefixStyleFontRow(style)
            sliderRow(
                uiText(AppUIStrings.subtitleStyleFontSizeTitle),
                value: style.fontSize,
                range: SubtitleStyleSettings.fontSizeControl.range,
                step: SubtitleStyleSettings.fontSizeControl.step
            )
            Toggle(uiText(AppUIStrings.subtitleStyleBoldTitle), isOn: style.isBold)
                .toggleStyle(.taptionStandard)
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                .accessibilityIdentifier("toggle.subtitle_style.prefix_style.bold")
        } else {
            Text(uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleInheritedDetail))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.52))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    func prefixStyleFontRow(_ style: Binding<SubtitlePrefixStyle>) -> some View {
        controlRow(title: uiText(AppUIStrings.subtitleStyleFontTitle)) {
            Menu {
                ForEach(SubtitleStyleFontCatalog.families(in: customFontLibrarySnapshot), id: \.self) { family in
                    Button(fontDisplayTitle(for: family)) {
                        style.wrappedValue.fontFamily = family
                    }
                    .accessibilityIdentifier("button.subtitle_style.prefix_style.font.\(fontIdentifier(for: family))")
                }
            } label: {
                HStack(spacing: 6) {
                    Text(fontDisplayTitle(for: style.wrappedValue.fontFamily))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Image(systemName: "chevron.down")
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                }
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                .frame(
                    width: horizontalSizeClass == .compact ? 132 : 188,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
            }
            .accessibilityIdentifier("button.subtitle_style.prefix_style.font_menu")
        }
    }

    @ViewBuilder
    func prefixStyleColorSection(_ style: Binding<SubtitlePrefixStyle>) -> some View {
        Toggle(
            uiText(AppUIStrings.subtitleStyleSpeakerPrefixStyleCustomTextColorTitle),
            isOn: style.usesCustomTextColor
        )
        .toggleStyle(.taptionStandard)
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
        .accessibilityIdentifier("toggle.subtitle_style.prefix_style.custom_text_color")

        if style.wrappedValue.usesCustomTextColor {
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleTextColorTitle),
                selection: style.textColorHex,
                recommendations: Self.textColorRecommendations
            )
            .accessibilityIdentifier("row.subtitle_style.prefix_style.text_color")
        }
    }

    @ViewBuilder
    func prefixStyleEffectSection(_ style: Binding<SubtitlePrefixStyle>) -> some View {
        sliderRow(
            uiText(AppUIStrings.subtitleStyleBorderWidthTitle),
            value: style.borderWidth,
            range: SubtitleStyleSettings.borderWidthControl.range,
            step: SubtitleStyleSettings.borderWidthControl.step
        )
        if style.wrappedValue.borderWidth > 0 {
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleBorderColorTitle),
                selection: style.borderColorHex,
                recommendations: Self.effectColorRecommendations
            )
        }

        Toggle(uiText(AppUIStrings.subtitleStyleShadowTitle), isOn: style.isShadowEnabled)
            .toggleStyle(.taptionStandard)
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .accessibilityIdentifier("toggle.subtitle_style.prefix_style.shadow")

        if style.wrappedValue.isShadowEnabled {
            sliderRow(
                uiText(AppUIStrings.subtitleStyleShadowXTitle),
                value: style.shadowOffsetX,
                range: SubtitleStyleSettings.shadowOffsetControl.range,
                step: SubtitleStyleSettings.shadowOffsetControl.step
            )
            sliderRow(
                uiText(AppUIStrings.subtitleStyleShadowYTitle),
                value: style.shadowOffsetY,
                range: SubtitleStyleSettings.shadowOffsetControl.range,
                step: SubtitleStyleSettings.shadowOffsetControl.step
            )
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleShadowColorTitle),
                selection: style.shadowColorHex,
                recommendations: Self.effectColorRecommendations
            )
        }
    }

    @ViewBuilder
    func prefixStyleBackgroundSection(_ style: Binding<SubtitlePrefixStyle>) -> some View {
        Toggle(
            uiText(AppUIStrings.subtitleStyleBackgroundTitle),
            isOn: style.isBackgroundEnabled
        )
        .toggleStyle(.taptionStandard)
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
        .accessibilityIdentifier("toggle.subtitle_style.prefix_style.background")

        if style.wrappedValue.isBackgroundEnabled {
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleBackgroundColorTitle),
                selection: style.backgroundColorHex,
                recommendations: Self.backgroundColorRecommendations
            )
            .accessibilityIdentifier("row.subtitle_style.prefix_style.background_color")
            sliderRow(
                uiText(AppUIStrings.subtitleStyleBackgroundOpacityTitle),
                value: style.backgroundOpacityPercent,
                range: SubtitleStyleSettings.backgroundOpacityControl.range,
                step: SubtitleStyleSettings.backgroundOpacityControl.step
            )
            sliderRow(
                uiText(AppUIStrings.subtitleStyleBackgroundRadiusTitle),
                value: style.backgroundCornerRadius,
                range: SubtitleStyleSettings.backgroundCornerRadiusControl.range,
                step: SubtitleStyleSettings.backgroundCornerRadiusControl.step
            )
            sliderRow(
                uiText(AppUIStrings.subtitleStyleBackgroundMarginTitle),
                value: style.backgroundMargin,
                range: SubtitleStyleSettings.backgroundMarginControl.range,
                step: SubtitleStyleSettings.backgroundMarginControl.step
            )
        }
    }
}
