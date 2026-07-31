import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var speakerSettingsSection: some View {
        if showsSpeakerSettings {
            subtitleSaveFormatRow
        }
    }

    /// Owner request: one on/off menu for speaker recognition. It lives in the
    /// speech category next to VAD because it gates the `영상 분석` speaker pass,
    /// not the subtitle-save appearance.
    var speakerRecognitionToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsSpeakerRecognitionTitle),
            detail: uiText(AppUIStrings.settingsSpeakerRecognitionDetail),
            isOn: settings.speakerRecognitionEnabled,
            accessibilityID: "toggle.settings.speaker_recognition_enabled"
        ) {
            onChange(
                settings.updatingSpeakerRecognitionEnabled(!settings.speakerRecognitionEnabled)
            )
        }
    }

    /// 화자학습. Sits under the recognition toggle because a remembered voice is
    /// only ever produced by a recognition run, and carries its own forget button
    /// — a feature that stores voice data needs a visible way to drop it.
    var speakerLearningToggle: some View {
        settingCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    settingLabelCell(
                        title: uiText(AppUIStrings.settingsSpeakerLearningTitle),
                        detail: uiText(AppUIStrings.settingsSpeakerLearningDetail)
                    )

                    Spacer(minLength: 8)

                    Button {
                        onChange(
                            settings.updatingSpeakerLearningEnabled(!settings.speakerLearningEnabled)
                        )
                    } label: {
                        ZStack {
                            Capsule()
                                .fill(
                                    settings.speakerLearningEnabled
                                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                        : editorInterfaceSettings.palette.subtleControlFill
                                )
                                .frame(width: 44, height: 24)
                            Circle()
                                .fill(
                                    settings.speakerLearningEnabled
                                        ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                                        : editorInterfaceSettings.palette.primaryText
                                )
                                .frame(width: 18, height: 18)
                                .offset(x: settings.speakerLearningEnabled ? 9 : -9)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!settings.speakerRecognitionEnabled)
                    .opacity(settings.speakerRecognitionEnabled ? 1 : 0.4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(uiText(AppUIStrings.settingsSpeakerLearningTitle))
                    .accessibilityHint(uiText(AppUIStrings.settingsSpeakerLearningDetail))
                    .accessibilityValue(settings.resolvedSpeakerLearningEnabled ? "on" : "off")
                    .accessibilityIdentifier("toggle.settings.speaker_learning_enabled")

                    Button(uiText(AppUIStrings.settingsSpeakerLearningResetTitle)) {
                        onResetLearnedSpeakerProfiles()
                    }
                    .buttonStyle(.plain)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(height: 28)
                    .padding(.horizontal, 10)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.border
                    )
                    .accessibilityIdentifier("button.settings.speaker_learning.reset")
                }
            }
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
                        .padding(.horizontal, 10)
                            .frame(height: 32)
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
