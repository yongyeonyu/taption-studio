import SwiftUI

nonisolated enum SubtitleStyleFooterExportDestination: String, CaseIterable, Sendable {
    case srt
    case transparentMOV
    case videoWithSubtitles
}

// MARK: - Export Tab Controls
extension SubtitleStylePopupView {
    var footerExportMenuOverlay: some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    isFooterExportMenuPresented = false
                }

            VStack(spacing: 0) {
                footerExportMenuButton(
                    title: AppUIStrings.subtitleStyleExportSRTTitle,
                    systemName: "doc.plaintext",
                    destination: .srt
                )
                footerExportMenuDivider
                footerExportMenuButton(
                    title: AppUIStrings.subtitleStyleExportTransparentMOVTitle,
                    systemName: "captions.bubble",
                    destination: .transparentMOV
                )
                footerExportMenuDivider
                footerExportMenuButton(
                    title: AppUIStrings.subtitleStyleExportVideoTitle,
                    systemName: "film",
                    destination: .videoWithSubtitles
                )
            }
            .frame(width: 320)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("menu.subtitle_style.footer_export")
        }
    }

    private var footerExportMenuDivider: some View {
        Divider()
            .overlay(editorInterfaceSettings.palette.chromeOutline(0.16))
    }

    private func footerExportMenuButton(
        title: String,
        systemName: String,
        destination: SubtitleStyleFooterExportDestination
    ) -> some View {
        Button {
            let snapshot = draft.normalized
            let saveFormat = draftSubtitleSaveFormat
            isFooterExportMenuPresented = false
            onSaveAndExport(destination, snapshot, saveFormat)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 24)
                Text(uiText(title))
                    .font(TaptionButtonFamily.listRowAction.metrics.font())
                Spacer(minLength: 0)
            }
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
            .padding(.horizontal, 16)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.subtitle_style.footer_export.\(destination.rawValue)")
    }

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
