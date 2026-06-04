import SwiftUI

enum SubtitleVideoExportProgressOperation: Equatable, Sendable {
    case subtitleOnly
    case videoWithSubtitles
    case fcpxmlIncludeVideo
}

struct SubtitleVideoExportProgressPopupView: View {
    let operation: SubtitleVideoExportProgressOperation
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let progress: Double
    let onCancel: () -> Void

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
                        .tint(chromeStyle.accentPrimaryStroke)

                    Text(progressTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(chromeStyle.primaryText)
                }

                Text(progressDetail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(chromeStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: clampedProgress, total: 1)
                        .tint(chromeStyle.accentPrimaryStroke)

                    HStack {
                        Spacer()
                        Text(progressPercentLabel)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(chromeStyle.accentPrimaryStroke)
                    }
                }

                if showsFormatRow {
                    HStack(spacing: 8) {
                        Text(uiText(AppUIStrings.subtitleVideoExportProgressFormatTitle))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(chromeStyle.primaryText)

                        Text(formatTitle)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(chromeStyle.accentPrimaryStroke)
                    }
                }

                HStack {
                    Spacer()
                    OutlineButton(
                        title: uiText(AppUIStrings.subtitleVideoExportProgressCancelTitle),
                        isCompact: true,
                        accessibilityID: "button.subtitle_video_export_progress.cancel",
                        action: onCancel
                    )
                }
                .padding(.top, 4)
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
        case .fcpxmlIncludeVideo:
            return uiText(AppUIStrings.fcpxmlExportProgressTitle)
        }
    }

    private var progressDetail: String {
        switch operation {
        case .subtitleOnly:
            return uiText(AppUIStrings.subtitleVideoExportProgressDetail)
        case .videoWithSubtitles:
            return uiText(AppUIStrings.videoWithSubtitlesExportProgressDetail)
        case .fcpxmlIncludeVideo:
            return uiText(AppUIStrings.fcpxmlExportProgressDetail)
        }
    }

    private var showsFormatRow: Bool {
        operation != .fcpxmlIncludeVideo
    }

    private var clampedProgress: Double {
        max(0, min(progress, 1))
    }

    private var progressPercentLabel: String {
        "\(Int((clampedProgress * 100).rounded()))%"
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
