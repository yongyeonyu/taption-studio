import SwiftUI

// MARK: - Effect Tab Controls
extension SubtitleStylePopupView {
    var effectControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            stepperRow(uiText(AppUIStrings.subtitleStyleBorderWidthTitle), value: $draft.borderWidth, range: 0...20, step: 1)
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleBorderColorTitle),
                selection: $draft.borderColorHex,
                recommendations: Self.effectColorRecommendations
            )
            Toggle(uiText(AppUIStrings.subtitleStyleShadowTitle), isOn: $draft.isShadowEnabled)
                .toggleStyle(.switch)
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            stepperRow(uiText(AppUIStrings.subtitleStyleShadowXTitle), value: $draft.shadowOffsetX, range: -20...20, step: 1)
            stepperRow(uiText(AppUIStrings.subtitleStyleShadowYTitle), value: $draft.shadowOffsetY, range: -20...20, step: 1)
            colorSelector(
                title: uiText(AppUIStrings.subtitleStyleShadowColorTitle),
                selection: $draft.shadowColorHex,
                recommendations: Self.effectColorRecommendations
            )
        }
    }
}
