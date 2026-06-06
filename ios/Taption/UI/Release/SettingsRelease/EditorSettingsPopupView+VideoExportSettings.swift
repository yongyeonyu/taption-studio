import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var videoExportSettingsSection: some View {
        videoExportFormatRow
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
                )
            ],
            accessibilityID: "picker.settings.video_export_format",
            maxControlWidth: 170
        )
    }
}
