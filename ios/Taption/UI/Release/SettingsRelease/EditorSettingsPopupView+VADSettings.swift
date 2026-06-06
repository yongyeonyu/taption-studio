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

                    waveformVADSelectionButton(
                        title: uiText(AppUIStrings.settingsWaveformVADPresetTitle),
                        isSelected: waveformVADDraftSelectionMode == .preset,
                        accessibilityID: "button.settings.waveform_vad.preset"
                    ) {
                        waveformVADDraftSelectionMode = .preset
                    }

                    sizeStepButton(
                        title: "-",
                        accessibilityID: "button.settings.waveform_vad.preset.decrease",
                        isEnabled: waveformVADDraftPresetLevel > WaveformVADSensitivitySettings.minimumPresetLevel
                    ) {
                        waveformVADDraftSelectionMode = .preset
                        waveformVADDraftPresetLevel -= 1
                    }

                    Text("\(waveformVADDraftPresetLevel)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .frame(minWidth: 40, minHeight: Metrics.valueBadgeHeight)
                        .background(editorInterfaceSettings.palette.badgeBackground)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))

                    sizeStepButton(
                        title: "+",
                        accessibilityID: "button.settings.waveform_vad.preset.increase",
                        isEnabled: waveformVADDraftPresetLevel < WaveformVADSensitivitySettings.maximumPresetLevel
                    ) {
                        waveformVADDraftSelectionMode = .preset
                        waveformVADDraftPresetLevel += 1
                    }

                    waveformVADSelectionButton(
                        title: uiText(AppUIStrings.settingsWaveformVADCustomTitle),
                        isSelected: waveformVADDraftSelectionMode == .custom,
                        accessibilityID: "button.settings.waveform_vad.custom"
                    ) {
                        waveformVADDraftSelectionMode = .custom
                    }

                    settingsFooterButton(
                        title: uiText(AppUIStrings.settingsWaveformVADAdvancedTitle),
                        accessibilityID: "button.settings.waveform_vad.advanced",
                        isProminent: false
                    ) {
                        waveformVADDraftSettings = waveformVADDraftSettings.normalized
                        isWaveformVADAdvancedPresented = true
                    }
                }
            }
        )
    }

    func waveformCompactStepper(
        title: String,
        detail: String,
        valueText: String,
        decreaseAccessibilityID: String,
        increaseAccessibilityID: String,
        isDecreaseEnabled: Bool,
        isIncreaseEnabled: Bool,
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 8) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: decreaseAccessibilityID,
                    isEnabled: isDecreaseEnabled,
                    action: onDecrease
                )

                Text(valueText)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 52, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))

                sizeStepButton(
                    title: "+",
                    accessibilityID: increaseAccessibilityID,
                    isEnabled: isIncreaseEnabled,
                    action: onIncrease
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var waveformVADPresetDisplayValue: String {
        "\(settings.waveformVADPresetLevel)"
    }

    func restoreWaveformVADDraft(from settings: EditorInterfaceSettings) {
        waveformVADDraftEnabled = settings.waveformVADEnabled
        waveformVADDraftSelectionMode = settings.waveformVADSelectionMode
        waveformVADDraftPresetLevel = settings.waveformVADPresetLevel
        waveformVADDraftSettings = settings.waveformVADCustomSettings.normalized
    }

    func settingsApplyingWaveformVADDraft(to settings: EditorInterfaceSettings) -> EditorInterfaceSettings {
        var copy = settings
        copy.waveformVADEnabled = waveformVADDraftEnabled
        copy.waveformVADSelectionMode = waveformVADDraftSelectionMode
        copy.waveformVADPresetLevel = waveformVADDraftPresetLevel
        copy.waveformVADCustomSettings = waveformVADDraftSettings.normalized
        return copy.normalized
    }

    func commitWaveformVADDraftChanges() {
        let applied = settingsApplyingWaveformVADDraft(to: settings)
        guard applied.normalized != settings.normalized else { return }
        onChange(applied)
    }
}
