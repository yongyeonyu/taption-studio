import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var videoExportSettingsSection: some View {
        videoExportFormatRow
    }

    var videoExportFormatRow: some View {
        Group {
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.settingsVideoExportFormatTitle),
                        detail: uiText(AppUIStrings.settingsVideoExportFormatDetail)
                    )

                    videoExportFormatPicker
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    settingHeader(
                        title: uiText(AppUIStrings.settingsVideoExportFormatTitle),
                        detail: uiText(AppUIStrings.settingsVideoExportFormatDetail)
                    )

                    videoExportFormatPicker
                        .frame(maxWidth: 172)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var videoExportFormatPicker: some View {
        Picker(
            uiText(AppUIStrings.settingsVideoExportFormatTitle),
            selection: Binding(
                get: { settings.videoExportFormat },
                set: { onChange(settings.updatingVideoExportFormat($0)) }
            )
        ) {
            Text(uiText(AppUIStrings.settingsVideoExportFormatMP4Title))
                .tag(EditorInterfaceSettings.VideoExportFormat.mp4)
            Text(uiText(AppUIStrings.settingsVideoExportFormatMOVTitle))
                .tag(EditorInterfaceSettings.VideoExportFormat.mov)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("picker.settings.video_export_format")
    }
}
