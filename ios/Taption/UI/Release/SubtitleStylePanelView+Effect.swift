import SwiftUI

// MARK: - Effect Tab Controls
extension SubtitleStylePopupView {
    var effectControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            CompactPopupSegmentedControl(
                items: SubtitleStyleEffectTab.allCases,
                selectedItem: selectedEffectTab,
                title: { uiText($0.title) },
                showsPremiumBadge: { _ in false },
                accessibilityIdentifier: {
                    "button.subtitle_style.effect_tab.\($0.rawValue)"
                },
                usesAccentUnderline: true,
                onSelect: { selectedEffectTab = $0 }
            )

            switch selectedEffectTab {
            case .text:
                textControls
            case .border:
                sliderRow(
                    uiText(AppUIStrings.subtitleStyleBorderWidthTitle),
                    value: $draft.borderWidth,
                    range: SubtitleStyleSettings.borderWidthControl.range,
                    step: SubtitleStyleSettings.borderWidthControl.step
                )
                colorSelector(
                    title: uiText(AppUIStrings.subtitleStyleBorderColorTitle),
                    selection: $draft.borderColorHex,
                    recommendations: Self.effectColorRecommendations
                )
            case .shadow:
                Toggle(uiText(AppUIStrings.subtitleStyleShadowTitle), isOn: $draft.isShadowEnabled)
                    .toggleStyle(.taptionStandard)
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                    .accessibilityIdentifier("toggle.subtitle_style.shadow")
                VStack(alignment: .leading, spacing: 10) {
                    sliderRow(
                        uiText(AppUIStrings.subtitleStyleShadowXTitle),
                        value: $draft.shadowOffsetX,
                        range: SubtitleStyleSettings.shadowOffsetControl.range,
                        step: SubtitleStyleSettings.shadowOffsetControl.step
                    )
                    sliderRow(
                        uiText(AppUIStrings.subtitleStyleShadowYTitle),
                        value: $draft.shadowOffsetY,
                        range: SubtitleStyleSettings.shadowOffsetControl.range,
                        step: SubtitleStyleSettings.shadowOffsetControl.step
                    )
                    colorSelector(
                        title: uiText(AppUIStrings.subtitleStyleShadowColorTitle),
                        selection: $draft.shadowColorHex,
                        recommendations: Self.effectColorRecommendations
                    )
                }
                .disabled(!draft.isShadowEnabled)
                .opacity(draft.isShadowEnabled ? 1 : 0.4)
            }
        }
    }
}
