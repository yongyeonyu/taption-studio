import SwiftUI

// MARK: - Background Tab Controls
extension SubtitleStylePopupView {
    var backgroundControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(uiText(AppUIStrings.subtitleStyleBackgroundTitle), isOn: $draft.isBackgroundEnabled)
                .toggleStyle(.switch)
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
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

    var backgroundWidthModeRow: some View {
        controlRow(title: uiText(AppUIStrings.subtitleStyleBackgroundWidthModeTitle)) {
            HStack(spacing: 6) {
                backgroundWidthModeButton(
                    title: uiText(AppUIStrings.subtitleStyleBackgroundWidthModeManualTitle),
                    mode: .manual,
                    width: 82
                )
                backgroundWidthModeButton(
                    title: uiText(AppUIStrings.subtitleStyleBackgroundWidthModeFitTitle),
                    mode: .fit,
                    width: 82
                )
            }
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

        return stepperRow(
            uiText(AppUIStrings.subtitleStyleBackgroundFitTitle),
            value: presetBinding,
            range: 50...100,
            step: 10,
            valueLabel: { "\($0)%" }
        )
    }

    func backgroundWidthModeButton(
        title: String,
        mode: SubtitleBackgroundWidthMode,
        width: CGFloat
    ) -> some View {
        Button(title) {
            draft.backgroundWidthMode = mode
        }
        .buttonStyle(.plain)
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .foregroundStyle(
            draft.backgroundWidthMode == mode
                ? editorInterfaceSettings.palette.accentOnPrimary
                : editorInterfaceSettings.palette.chromeInk(0.78)
        )
        .frame(
            width: width,
            height: TaptionControlMetrics.minimumTouchTargetHeight
        )
        .background(
            draft.backgroundWidthMode == mode
                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                : editorInterfaceSettings.palette.chromeWash(0.045)
        )
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .accessibilityIdentifier("button.subtitle_style.background_width_mode.\(mode.rawValue)")
    }
}
