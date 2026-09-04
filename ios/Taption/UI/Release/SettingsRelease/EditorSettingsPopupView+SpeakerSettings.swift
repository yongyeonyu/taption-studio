import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var speakerSettingsSection: some View {
        if showsSpeakerSettings {
            subtitleSaveFormatRow
        }
    }

    // 화자 인식 / 화자 학습 moved to the merged 자동 자막 menu's 화자 인식 tab
    // (owner). Only the subtitle-save appearance below still belongs to
    // Settings; the persisted speaker keys themselves are untouched.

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
                        HStack(spacing: TaptionSettingsDropdownMetrics.horizontalPadding) {
                            Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPremiumLockedTitle))
                                .font(.system(
                                    size: TaptionTypographyMetrics.panelTitleFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                            PremiumCrownBadgeView(compact: true)

                            Text(
                                settings.subtitleSaveFormat == .speakerColorTags
                                    ? uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle)
                                    : uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle)
                            )
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .medium
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        }
                        .padding(.horizontal, TaptionSettingsDropdownMetrics.horizontalPadding)
                            .frame(height: TaptionSettingsDropdownMetrics.standardVisibleHeight)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .taptionSoftControlChrome(
                                border: editorInterfaceSettings.palette.border
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.subtitle_save_format.locked")
                }
            }
        }
    }
}
