import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var speakerSettingsSection: some View {
        if showsSpeakerSettings {
            subtitleSaveFormatRow
        }
    }

    var subtitleSaveFormatRow: some View {
        settingCard {
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(
                    title: uiText(AppUIStrings.settingsSubtitleSaveFormatTitle),
                    detail: uiText(AppUIStrings.settingsSubtitleSaveFormatDetail)
                )

                Spacer(minLength: 8)

                if isPremiumActive {
                    settingsSegmentedControl(
                        selection: Binding(
                            get: { settings.subtitleSaveFormat },
                            set: { onChange(settings.updatingSubtitleSaveFormat($0)) }
                        ),
                        options: [
                            SettingsSegmentedOption(
                                value: .plain,
                                title: uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle)
                            ),
                            SettingsSegmentedOption(
                                value: .speakerColorTags,
                                title: uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle)
                            )
                        ],
                        accessibilityID: "picker.settings.subtitle_save_format"
                    )
                    .frame(maxWidth: 210)
                } else {
                    Button {
                        onRequestPremiumFeature(.speakerSettings)
                    } label: {
                        HStack(spacing: 10) {
                            Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPremiumLockedTitle))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                            PremiumCrownBadgeView(compact: true)

                            Text(
                                settings.subtitleSaveFormat == .speakerColorTags
                                    ? uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle)
                                    : uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle)
                            )
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.subtitle_save_format.locked")
                }
            }
        }
    }
}
