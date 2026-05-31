import SwiftUI

enum SubtitleVideoExportProgressOperation: Equatable, Sendable {
    case subtitleOnly
    case videoWithSubtitles
}

struct SubtitleVideoExportProgressPopupView: View {
    let operation: SubtitleVideoExportProgressOperation
    let outputFormat: EditorInterfaceSettings.VideoExportFormat

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette

        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(Color.cyan.opacity(0.92))

                    Text(progressTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(chromeStyle.primaryText)
                }

                Text(progressDetail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(chromeStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Text(uiText(AppUIStrings.subtitleVideoExportProgressFormatTitle))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(chromeStyle.primaryText)

                    Text(formatTitle)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.cyan.opacity(0.9))
                }
            }
            .padding(18)
            .frame(maxWidth: 320, alignment: .leading)
            .background(chromeStyle.popupBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(chromeStyle.popupBorder, lineWidth: 1))
            .shadow(color: chromeStyle.badgeShadow, radius: 22, x: 0, y: 12)
            .padding(.horizontal, 18)
            .accessibilityIdentifier("popup.subtitle_video_export_progress")
        }
    }

    private var formatTitle: String {
        switch outputFormat {
        case .mp4:
            return uiText(AppUIStrings.settingsVideoExportFormatMP4Title)
        case .mov:
            return uiText(AppUIStrings.settingsVideoExportFormatMOVTitle)
        }
    }

    private var progressTitle: String {
        switch operation {
        case .subtitleOnly:
            return uiText(AppUIStrings.subtitleVideoExportProgressTitle)
        case .videoWithSubtitles:
            return uiText(AppUIStrings.videoWithSubtitlesExportProgressTitle)
        }
    }

    private var progressDetail: String {
        switch operation {
        case .subtitleOnly:
            return uiText(AppUIStrings.subtitleVideoExportProgressDetail)
        case .videoWithSubtitles:
            return uiText(AppUIStrings.videoWithSubtitlesExportProgressDetail)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
