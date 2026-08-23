import SwiftUI

// MARK: - Background Tab Controls
extension SubtitleStylePopupView {
    var backgroundControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(uiText(AppUIStrings.subtitleStyleBackgroundTitle))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                Spacer(minLength: 0)
                Toggle("", isOn: $draft.isBackgroundEnabled)
                    .labelsHidden()
                    .toggleStyle(.taptionStandard)
                    .accessibilityLabel(uiText(AppUIStrings.subtitleStyleBackgroundTitle))
                    .accessibilityIdentifier("toggle.subtitle_style.background")
            }

            VStack(alignment: .leading, spacing: 10) {
                colorSelector(
                    title: uiText(AppUIStrings.subtitleStyleBackgroundColorTitle),
                    selection: $draft.backgroundColorHex,
                    recommendations: Self.backgroundColorRecommendations
                )
                sliderRow(
                    uiText(AppUIStrings.subtitleStyleBackgroundOpacityTitle),
                    value: $draft.backgroundOpacityPercent,
                    range: SubtitleStyleSettings.backgroundOpacityControl.range,
                    step: SubtitleStyleSettings.backgroundOpacityControl.step
                )
                sliderRow(
                    uiText(AppUIStrings.subtitleStyleBackgroundRadiusTitle),
                    value: $draft.backgroundCornerRadius,
                    range: SubtitleStyleSettings.backgroundCornerRadiusControl.range,
                    step: SubtitleStyleSettings.backgroundCornerRadiusControl.step
                )
                sliderRow(
                    uiText(AppUIStrings.subtitleStyleBackgroundMarginTitle),
                    value: $draft.backgroundMargin,
                    range: SubtitleStyleSettings.backgroundMarginControl.range,
                    step: SubtitleStyleSettings.backgroundMarginControl.step
                )
                sliderRow(
                    uiText(AppUIStrings.subtitleStyleBackgroundHeightTitle),
                    value: $draft.backgroundHeight,
                    range: SubtitleStyleSettings.backgroundSizeControl.range,
                    step: SubtitleStyleSettings.backgroundSizeControl.step
                )
                if draft.backgroundWidthMode == .manual {
                    sliderRow(
                        uiText(AppUIStrings.subtitleStyleBackgroundWidthTitle),
                        value: $draft.backgroundWidth,
                        range: SubtitleStyleSettings.backgroundSizeControl.range,
                        step: SubtitleStyleSettings.backgroundSizeControl.step
                    )
                } else {
                    backgroundFitRow
                }
            }
            .disabled(!draft.isBackgroundEnabled)
            .opacity(draft.isBackgroundEnabled ? 1 : 0.4)
        }
    }

    var backgroundFitRow: some View {
        let presetBinding = Binding<Int>(
            get: { draft.backgroundFitPreset.rawValue },
            set: { nextValue in
                if let preset = SubtitleBackgroundFitPreset(rawValue: nextValue) {
                    draft.backgroundFitPreset = preset
                }
            }
        )

        return sliderRow(
            uiText(AppUIStrings.subtitleStyleBackgroundFitTitle),
            value: presetBinding,
            range: SubtitleStyleSettings.backgroundFitControl.range,
            step: SubtitleStyleSettings.backgroundFitControl.step,
            valueLabel: { "\($0)%" }
        )
    }

}
