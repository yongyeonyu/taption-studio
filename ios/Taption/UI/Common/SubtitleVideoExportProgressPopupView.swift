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
            chromeStyle.overlayScrim
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(chromeStyle.accentPrimaryStroke)

                    Text(progressTitle)
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(chromeStyle.primaryText)
                }

                Text(progressDetail)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(chromeStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: clampedProgress, total: 1)
                        .tint(chromeStyle.accentPrimaryStroke)

                    HStack {
                        Spacer()
                        Text(progressPercentLabel)
                            .font(.system(
                                size: TaptionTypographyMetrics.timecodeFontSize,
                                weight: .semibold,
                                design: .monospaced
                            ))
                            .foregroundStyle(chromeStyle.accentPrimaryStroke)
                    }
                }

                if showsFormatRow {
                    HStack(spacing: 8) {
                        Text(uiText(AppUIStrings.subtitleVideoExportProgressFormatTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(chromeStyle.primaryText)

                        Text(formatTitle)
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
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
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
                .stroke(chromeStyle.popupBorder, lineWidth: 1)
            )
            .shadow(
                color: chromeStyle.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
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
