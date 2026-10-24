import SwiftUI

enum SubtitleVideoExportProgressOperation: Equatable, Sendable {
    case subtitleOnly
    case videoWithSubtitles
    case smartCutVideo
    case fcpxmlIncludeVideo
    case lumaProjectPackage
}

struct SubtitleVideoExportProgressPopupView: View {
    let operation: SubtitleVideoExportProgressOperation
    let outputFormat: EditorInterfaceSettings.VideoExportFormat
    let progress: Double
    let onCancel: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    /// Polled rather than passed in. The render loop reads this same value to
    /// decide how hard to pace itself, and it is the only source that can say
    /// *why* the bar is crawling. A one-second tick matches the governor's own
    /// sampling cadence and is cheap for a phase that lasts minutes.
    @State private var isThermallyPaced = false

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

                if showsThermalNotice, isThermallyPaced {
                    Text(uiText(AppUIStrings.subtitleVideoExportThermalSlowdownMessage))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(chromeStyle.accentPrimaryStroke)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("text.subtitle_video_export_progress.thermal_slowdown")
                }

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
            .padding(TaptionDesignMetrics.roomySpacing)
            .frame(maxWidth: 320, alignment: .leading)
            .taptionMainScreenPopupChrome(palette: chromeStyle)
            .padding(.horizontal, TaptionDesignMetrics.roomySpacing)
            .accessibilityIdentifier("popup.subtitle_video_export_progress")
        }
        .task {
            while !Task.isCancelled {
                isThermallyPaced = SubtitleVideoExportThermalNotice.isPacedForHeat(
                    AdaptiveResourceGovernor.shared.currentThermalState
                )
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private var formatTitle: String {
        switch outputFormat {
        case .mp4:
            return uiText(AppUIStrings.settingsVideoExportFormatMP4Title)
        case .mov:
            return uiText(AppUIStrings.settingsVideoExportFormatMOVTitle)
        case .webmAV1:
            return uiText(AppUIStrings.settingsVideoExportFormatAV1WebMTitle)
        }
    }

    private var progressTitle: String {
        switch operation {
        case .subtitleOnly:
            return uiText(AppUIStrings.subtitleVideoExportProgressTitle)
        case .videoWithSubtitles:
            return uiText(AppUIStrings.videoWithSubtitlesExportProgressTitle)
        case .smartCutVideo:
            return uiText(AppUIStrings.smartCutExportProgressTitle)
        case .fcpxmlIncludeVideo:
            return uiText(AppUIStrings.fcpxmlExportProgressTitle)
        case .lumaProjectPackage:
            return uiText(AppUIStrings.lumaProjectPackagingProgressTitle)
        }
    }

    private var progressDetail: String {
        switch operation {
        case .subtitleOnly:
            return uiText(AppUIStrings.subtitleVideoExportProgressDetail)
        case .videoWithSubtitles:
            return uiText(AppUIStrings.videoWithSubtitlesExportProgressDetail)
        case .smartCutVideo:
            return uiText(AppUIStrings.smartCutExportProgressDetail)
        case .fcpxmlIncludeVideo:
            return uiText(AppUIStrings.fcpxmlExportProgressDetail)
        case .lumaProjectPackage:
            return uiText(AppUIStrings.lumaProjectPackagingProgressDetail)
        }
    }

    private var showsFormatRow: Bool {
        // Smart cut always writes MOV (the soft subtitle track needs it), so
        // the Settings format would be misleading.
        operation != .fcpxmlIncludeVideo && operation != .lumaProjectPackage
            && operation != .smartCutVideo
    }

    private var showsThermalNotice: Bool {
        SubtitleVideoExportThermalNotice.applies(to: operation)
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
