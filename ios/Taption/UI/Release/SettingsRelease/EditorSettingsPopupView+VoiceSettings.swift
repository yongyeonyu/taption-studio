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
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsRecordingQualityTitle),
            detail: uiText(AppUIStrings.settingsRecordingQualityDetail),
            selection: Binding(
                get: { settings.recordingQuality },
                set: { onChange(settings.updatingRecordingQuality($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .low,
                    title: uiText(AppUIStrings.settingsRecordingQualityLowTitle)
                ),
                SettingsSegmentedOption(
                    value: .standard,
                    title: uiText(AppUIStrings.settingsRecordingQualityStandardTitle)
                ),
                SettingsSegmentedOption(
                    value: .high,
                    title: uiText(AppUIStrings.settingsRecordingQualityHighTitle)
                )
            ],
            accessibilityID: "picker.settings.recording_quality",
            maxControlWidth: 210
        )
    }

    var recordingFormatRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsRecordingFormatTitle),
            detail: uiText(AppUIStrings.settingsRecordingFormatDetail),
            selection: Binding(
                get: { settings.recordingFormat },
                set: { onChange(settings.updatingRecordingFormat($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .m4a,
                    title: uiText(AppUIStrings.settingsRecordingFormatM4ATitle)
                ),
                SettingsSegmentedOption(
                    value: .wav,
                    title: uiText(AppUIStrings.settingsRecordingFormatWAVTitle)
                )
            ],
            accessibilityID: "picker.settings.recording_format",
            maxControlWidth: 160
        )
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
