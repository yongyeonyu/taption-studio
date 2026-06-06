import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var voiceSettingsCompactSection: some View {
        if showsVoiceSettings {
            recordingQualityRow
            recordingFormatRow
            voiceInputMicrophoneGainRow
        }
    }

    @ViewBuilder
    var voiceSettingsLeftSection: some View {
        if showsVoiceSettings {
            recordingQualityRow
            voiceInputMicrophoneGainRow
        }
    }

    @ViewBuilder
    var voiceSettingsRightSection: some View {
        if showsVoiceSettings {
            recordingFormatRow
        }
    }

    var recordingQualityRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsRecordingQualityTitle),
                detail: uiText(AppUIStrings.settingsRecordingQualityDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsRecordingQualityTitle),
                selection: Binding(
                    get: { settings.recordingQuality },
                    set: { onChange(settings.updatingRecordingQuality($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsRecordingQualityLowTitle))
                    .tag(EditorInterfaceSettings.RecordingQuality.low)
                Text(uiText(AppUIStrings.settingsRecordingQualityStandardTitle))
                    .tag(EditorInterfaceSettings.RecordingQuality.standard)
                Text(uiText(AppUIStrings.settingsRecordingQualityHighTitle))
                    .tag(EditorInterfaceSettings.RecordingQuality.high)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.recording_quality")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var recordingFormatRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsRecordingFormatTitle),
                detail: uiText(AppUIStrings.settingsRecordingFormatDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsRecordingFormatTitle),
                selection: Binding(
                    get: { settings.recordingFormat },
                    set: { onChange(settings.updatingRecordingFormat($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsRecordingFormatM4ATitle))
                    .tag(EditorInterfaceSettings.RecordingFormat.m4a)
                Text(uiText(AppUIStrings.settingsRecordingFormatWAVTitle))
                    .tag(EditorInterfaceSettings.RecordingFormat.wav)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.recording_format")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var voiceInputMicrophoneGainRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsVoiceInputMicrophoneGainTitle),
            detail: uiText(AppUIStrings.settingsVoiceInputMicrophoneGainDetail),
            valueText: microphoneGainDisplayValue,
            decreaseAccessibilityID: "button.settings.voice_input_microphone_gain.decrease",
            increaseAccessibilityID: "button.settings.voice_input_microphone_gain.increase",
            isDecreaseEnabled: settings.voiceInputMicrophoneGainDecibels > EditorInterfaceSettings.minimumVoiceInputMicrophoneGainDecibels,
            isIncreaseEnabled: settings.voiceInputMicrophoneGainDecibels < EditorInterfaceSettings.maximumVoiceInputMicrophoneGainDecibels
        ) {
            onChange(
                settings.steppingVoiceInputMicrophoneGain(
                    -EditorInterfaceSettings.voiceInputMicrophoneGainStepDecibels
                )
            )
        } onIncrease: {
            onChange(
                settings.steppingVoiceInputMicrophoneGain(
                    EditorInterfaceSettings.voiceInputMicrophoneGainStepDecibels
                )
            )
        }
    }

    var microphoneGainDisplayValue: String {
        let gain = settings.voiceInputMicrophoneGainDecibels
        guard abs(gain) >= 0.0001 else { return "0 dB" }
        return "\(String(format: "%+.0f", gain)) dB"
    }
}
