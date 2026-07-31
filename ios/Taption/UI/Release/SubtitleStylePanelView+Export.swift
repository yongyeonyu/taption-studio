import SwiftUI

// MARK: - Export Tab Controls
extension SubtitleStylePopupView {
    /// Owner (07-30, build 668 sweep): the export tab dropped two blocks.
    /// 1. The "Current Video" name/resolution info row — "필요 없어".
    /// 2. The "Render Width" picker (Auto / HD / FHD / UHD) — the render width
    ///    is no longer a user choice: every subtitle-video export renders at
    ///    the loaded video's own width (`.matchLoadedVideo`). The selection was
    ///    per-open `@State` (never persisted), so there is no stored user
    ///    preference to migrate; a project with no loaded video keeps the
    ///    existing `missingLoadedVideoWidth` validation error.
    var exportControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(uiText(AppUIStrings.subtitleVideoExportTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

            Button {
                onExportSubtitleVideo(
                    draft.normalized,
                    subtitleVideoExportFixedWidthMode,
                    subtitleVideoExportFixedCustomWidth
                )
            } label: {
                HStack {
                    Spacer()
                    if isSubtitleVideoExportInProgress && subtitleVideoExportOperation == .subtitleOnly {
                        ProgressView()
                            .controlSize(.small)
                            .tint(editorInterfaceSettings.palette.accentOnPrimary)
                    }
                    Text(uiText(AppUIStrings.subtitleVideoExportButtonTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    Spacer()
                }
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.subtitle_style.export_subtitle_video")

            if showsVideoWithSubtitlesExport {
                Button {
                    if !isPremiumActive {
                        onRequestPremiumFeature(.videoWithSubtitlesExport)
                        return
                    }
                    onExportVideoWithSubtitles(draft.normalized)
                } label: {
                    HStack {
                        Spacer()
                        if isSubtitleVideoExportInProgress && subtitleVideoExportOperation == .videoWithSubtitles {
                            ProgressView()
                                .controlSize(.small)
                                .tint(editorInterfaceSettings.palette.accentOnPrimary)
                        }
                        Text(uiText(AppUIStrings.videoWithSubtitlesExportButtonTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                        Spacer()
                    }
                    .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.14)
                    )
                    .overlay(alignment: .topLeading) {
                        if !isPremiumActive {
                            PremiumCrownBadgeView(compact: true)
                                .offset(x: 5, y: 5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.subtitle_style.export_video_with_subtitles")
            }
        }
    }

    /// Owner (07-30): render width is fixed — always the loaded video's width.
    /// Kept as named members (instead of inlined literals at the call site) so
    /// a source-level test can pin the export request to `.matchLoadedVideo`.
    var subtitleVideoExportFixedWidthMode: SubtitleVideoExportWidthMode {
        .matchLoadedVideo
    }

    var subtitleVideoExportFixedCustomWidth: Int? {
        nil
    }
}
