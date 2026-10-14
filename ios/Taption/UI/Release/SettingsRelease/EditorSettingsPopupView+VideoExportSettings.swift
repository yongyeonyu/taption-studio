import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var videoExportSettingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            videoExportFormatRow
            if settings.videoExportFormat == .webmAV1 {
                av1VideoProfileRow
            }
            videoExportLoudnessNormalizationRow
            if settings.videoExportLoudnessNormalizationEnabled {
                videoExportLoudnessTargetRow
            }
        }
    }

    var videoExportFormatRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsVideoExportFormatTitle),
            detail: uiText(AppUIStrings.settingsVideoExportFormatDetail),
            selection: Binding(
                get: { settings.videoExportFormat },
                set: { onChange(settings.updatingVideoExportFormat($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .mp4,
                    title: uiText(AppUIStrings.settingsVideoExportFormatMP4Title)
                ),
                SettingsSegmentedOption(
                    value: .mov,
                    title: uiText(AppUIStrings.settingsVideoExportFormatMOVTitle)
                ),
                SettingsSegmentedOption(
                    value: .webmAV1,
                    title: uiText(AppUIStrings.settingsVideoExportFormatAV1WebMTitle)
                )
            ],
            accessibilityID: "picker.settings.video_export_format",
            maxControlWidth: 210
        )
    }

    var av1VideoProfileRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsAV1ProfileTitle),
            detail: uiText(AppUIStrings.settingsAV1ProfileDetail),
            selection: Binding(
                get: { settings.videoExportAV1Profile },
                set: { onChange(settings.updatingVideoExportAV1Profile($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .main8Bit420SDR,
                    title: uiText(AppUIStrings.settingsAV1ProfileMain8Bit420SDRTitle)
                ),
                SettingsSegmentedOption(
                    value: .main10Bit420SDR,
                    title: uiText(AppUIStrings.settingsAV1ProfileMain10Bit420SDRTitle)
                ),
                SettingsSegmentedOption(
                    value: .main10Bit420HLG,
                    title: uiText(AppUIStrings.settingsAV1ProfileMain10Bit420HLGTitle)
                ),
                SettingsSegmentedOption(
                    value: .main10Bit420PQ,
                    title: uiText(AppUIStrings.settingsAV1ProfileMain10Bit420PQTitle)
                ),
                SettingsSegmentedOption(
                    value: .professional12Bit420,
                    title: uiText(AppUIStrings.settingsAV1ProfileProfessional12Bit420Title)
                )
            ],
            accessibilityID: "picker.settings.av1_video_profile",
            maxControlWidth: 390
        )
    }

    var videoExportLoudnessNormalizationRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsVideoExportLoudnessTitle),
            detail: uiText(AppUIStrings.settingsVideoExportLoudnessDetail),
            isOn: settings.videoExportLoudnessNormalizationEnabled,
            accessibilityID: "toggle.settings.video_export_loudness_normalization"
        ) {
            onChange(settings.updatingVideoExportLoudnessNormalization(
                !settings.videoExportLoudnessNormalizationEnabled
            ))
        }
    }

    var videoExportLoudnessTargetRow: some View {
        sliderValueRow(
            title: uiText(AppUIStrings.settingsVideoExportLoudnessTargetTitle),
            detail: uiText(AppUIStrings.settingsVideoExportLoudnessDetail),
            value: Binding(
                get: { settings.videoExportTargetLUFS },
                set: { onChange(settings.updatingVideoExportTargetLUFS($0)) }
            ),
            range: -24 ... -14,
            step: 1,
            valueText: "\(Int(settings.videoExportTargetLUFS)) \(uiText(AppUIStrings.settingsVideoExportLoudnessLUFSUnit))",
            minLabel: "-24", maxLabel: "-14",
            accessibilityID: "slider.settings.video_export_loudness_target_lufs"
        )
    }
}
