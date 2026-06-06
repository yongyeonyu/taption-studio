import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var speakerSettingsSection: some View {
        if showsSpeakerSettings {
            subtitleSaveFormatRow
        }
    }

    var subtitleSaveFormatRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsSubtitleSaveFormatTitle),
                detail: uiText(AppUIStrings.settingsSubtitleSaveFormatDetail)
            )

            if isPremiumActive {
                Picker(
                    uiText(AppUIStrings.settingsSubtitleSaveFormatTitle),
                    selection: Binding(
                        get: { settings.subtitleSaveFormat },
                        set: { onChange(settings.updatingSubtitleSaveFormat($0)) }
                    )
                ) {
                    Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle))
                        .tag(EditorInterfaceSettings.SubtitleSaveFormat.plain)
                    Text(uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle))
                        .tag(EditorInterfaceSettings.SubtitleSaveFormat.speakerColorTags)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("picker.settings.subtitle_save_format")
            } else {
                Button {
                    onRequestPremiumFeature(.speakerSettings)
                } label: {
                    HStack(spacing: 10) {
                        Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPremiumLockedTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                        Spacer(minLength: 6)

                        PremiumCrownBadgeView(compact: true)

                        Text(
                            settings.subtitleSaveFormat == .speakerColorTags
                                ? uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle)
                                : uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle)
                        )
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.settings.subtitle_save_format.locked")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }
}
