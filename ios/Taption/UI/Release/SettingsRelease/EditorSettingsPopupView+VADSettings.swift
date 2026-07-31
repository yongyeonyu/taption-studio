import SwiftUI

extension EditorSettingsPopupView {
    var vadSettingsSection: AnyView {
        waveformVADSettingsSection
    }

    var waveformVADSettingsSection: AnyView {
        AnyView(
            settingCard {
                HStack(alignment: .center, spacing: 10) {
                    settingLabelCell(
                        title: uiText(AppUIStrings.settingsWaveformVADTitle),
                        detail: uiText(AppUIStrings.settingsWaveformVADDetail),
                        minWidth: 92
                    )

                    Spacer(minLength: 8)

                    Button {
                        waveformVADDraftEnabled.toggle()
                    } label: {
                        ZStack {
                            Capsule()
                                .fill(
                                    waveformVADDraftEnabled
                                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                        : editorInterfaceSettings.palette.subtleControlFill
                                )
                                .frame(width: 44, height: 24)
                            Circle()
                                .fill(
                                    waveformVADDraftEnabled
                                        ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                                        : editorInterfaceSettings.palette.primaryText
                                )
                                .frame(width: 18, height: 18)
                                .offset(x: waveformVADDraftEnabled ? 9 : -9)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(uiText(AppUIStrings.settingsWaveformVADTitle))
                    .accessibilityHint(uiText(AppUIStrings.settingsWaveformVADDetail))
                    .accessibilityValue(waveformVADDraftEnabled ? "on" : "off")
                    .accessibilityIdentifier("toggle.settings.waveform_vad_enabled")

                    sizeStepButton(
                        title: "-",
                        accessibilityID: "button.settings.waveform_vad.preset.decrease",
                        isEnabled: waveformVADDraftPresetLevel > WaveformVADSensitivitySettings.minimumPresetLevel
                    ) {
                        waveformVADDraftPresetLevel -= 1
                    }

                    Text("\(waveformVADDraftPresetLevel)")
                        .font(.system(
                            size: TaptionTypographyMetrics.timecodeFontSize,
                            weight: .semibold,
                            design: .monospaced
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .frame(minWidth: 40, minHeight: Metrics.valueBadgeHeight)
                        .background(editorInterfaceSettings.palette.badgeBackground)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )

                    sizeStepButton(
                        title: "+",
                        accessibilityID: "button.settings.waveform_vad.preset.increase",
                        isEnabled: waveformVADDraftPresetLevel < WaveformVADSensitivitySettings.maximumPresetLevel
                    ) {
                        waveformVADDraftPresetLevel += 1
                    }
                }
            }
        )
    }

    func restoreWaveformVADDraft(from settings: EditorInterfaceSettings) {
        waveformVADDraftEnabled = settings.waveformVADEnabled
        waveformVADDraftPresetLevel = settings.waveformVADPresetLevel
    }

    func settingsApplyingWaveformVADDraft(to settings: EditorInterfaceSettings) -> EditorInterfaceSettings {
        var copy = settings
        copy.waveformVADEnabled = waveformVADDraftEnabled
        copy.waveformVADPresetLevel = waveformVADDraftPresetLevel
        return copy.normalized
    }

}
