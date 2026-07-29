import SwiftUI

// MARK: - Export Tab Controls
extension SubtitleStylePopupView {
    var exportControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(uiText(AppUIStrings.subtitleVideoExportTitle))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

            controlRow(title: uiText(AppUIStrings.subtitleVideoExportCurrentVideoTitle)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(currentVideoDisplayName))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(currentVideoWidth > 0 ? 0.88 : 0.56))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text(currentVideoDetailText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.84))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            controlRow(title: uiText(AppUIStrings.subtitleVideoExportRenderWidthTitle)) {
                VStack(alignment: .leading, spacing: 8) {
                    exportWidthSelectionButton(
                        title: autoButtonTitle,
                        selection: .matchLoadedVideo,
                        requiresPremium: false,
                        width: showsUHD ? 222 : 146
                    )

                     HStack(spacing: 6) {
                        exportWidthSelectionButton(
                            title: uiText(AppUIStrings.subtitleVideoExportPresetHDTitle),
                            selection: .hd,
                            width: 70
                        )
                        exportWidthSelectionButton(
                            title: uiText(AppUIStrings.subtitleVideoExportPresetFHDTitle),
                            selection: .fhd,
                            requiresPremium: false,
                            width: 70
                        )
                        if showsUHD {
                            exportWidthSelectionButton(
                                title: uiText(AppUIStrings.subtitleVideoExportPresetUHDTitle),
                                selection: .uhd,
                                requiresPremium: !isPremiumActive,
                                width: 70
                            )
                        }
                    }
                }
            }

            Button {
                if selectedSubtitleVideoExportRequiresPremium && !isPremiumActive {
                    onRequestPremiumFeature(.subtitleVideoExport)
                    return
                }
                let exportRequest = selectedSubtitleVideoExportRequest
                onExportSubtitleVideo(
                    draft.normalized,
                    exportRequest.widthMode,
                    exportRequest.customWidth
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
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    Spacer()
                }
                .frame(height: 38)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.14), lineWidth: 1))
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
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                        Spacer()
                    }
                    .frame(height: 38)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.14), lineWidth: 1))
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

    var currentVideoWidth: Int {
        max(Int(currentVideoResolution.width.rounded()), 0)
    }

    var currentVideoHeight: Int {
        max(Int(currentVideoResolution.height.rounded()), 0)
    }

    var currentVideoDisplayName: String {
        let trimmed = currentVideoName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AppUIStrings.subtitleVideoExportCurrentVideoUnavailable : trimmed
    }

    var currentVideoDetailText: String {
        guard currentVideoWidth > 0, currentVideoHeight > 0 else {
            return AppUIStrings.subtitleVideoExportCurrentVideoUnavailable
        }
        return "\(currentVideoWidth)x\(currentVideoHeight)"
    }

    var autoButtonTitle: String {
        guard currentVideoWidth > 0 else {
            return "Auto"
        }
        if !isPremiumActive && currentVideoWidth > 1920 {
            return "Auto [\(currentVideoWidth) -> 1920]"
        } else {
            return "Auto [\(currentVideoWidth)]"
        }
    }

    var matchLoadedVideoRequiresPremium: Bool {
        false
    }

    var selectedSubtitleVideoExportRequest: (widthMode: SubtitleVideoExportWidthMode, customWidth: Int?) {
        switch subtitleVideoExportWidthSelection {
        case .matchLoadedVideo:
            return (.matchLoadedVideo, nil)
        case .hd:
            return (.custom, 1280)
        case .fhd:
            return (.custom, 1920)
        case .uhd:
            if !showsUHD {
                return (.custom, 1920)
            }
            return (.custom, 3840)
        }
    }

    var selectedSubtitleVideoExportRequiresPremium: Bool {
        let exportRequest = selectedSubtitleVideoExportRequest
        return SubtitleVideoExportRenderer.requiresPremium(
            widthMode: exportRequest.widthMode,
            customWidth: exportRequest.customWidth,
            loadedVideoWidth: currentVideoWidth > 0 ? currentVideoWidth : nil
        )
    }

    func exportWidthSelectionButton(
        title: String,
        selection: SubtitleVideoExportWidthSelection,
        requiresPremium: Bool = false,
        width: CGFloat
    ) -> some View {
        Button(title) {
            if requiresPremium && !isPremiumActive {
                onRequestPremiumFeature(.subtitleVideoExport)
                return
            }
            subtitleVideoExportWidthSelection = selection
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(
            subtitleVideoExportWidthSelection == selection
                ? editorInterfaceSettings.palette.accentOnPrimary
                : editorInterfaceSettings.palette.chromeInk(0.78)
        )
        .frame(width: width, height: 30)
        .background(
            subtitleVideoExportWidthSelection == selection
                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                : editorInterfaceSettings.palette.chromeWash(0.045)
        )
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.14), lineWidth: 1))
        .overlay(alignment: .topLeading) {
            if requiresPremium && !isPremiumActive {
                PremiumCrownBadgeView(compact: true)
                    .offset(x: 3, y: 3)
            }
        }
    }
}
