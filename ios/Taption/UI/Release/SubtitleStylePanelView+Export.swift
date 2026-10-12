import SwiftUI

nonisolated enum SubtitleStyleFooterExportDestination: String, CaseIterable, Sendable {
    case transparentMOV
    case videoWithSubtitles
    /// LLC929F253: hard-cut timeline without burned subtitles — copied
    /// source samples, cut GOPs re-encoded, subtitles as a soft track.
    case smartCutVideo
    case srt
    case webVTT
}

struct SubtitleStyleFooterExportPopupView: View {
    let onExport: (SubtitleStyleFooterExportDestination) -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(
                            size: TaptionTypographyMetrics.standardIconSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)

                    Text(appUILocalization.text(
                        AppUIStrings.subtitleStyleFooterExportAccessibilityTitle
                    ))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    Spacer(minLength: 4)

                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .frame(
                                width: TaptionControlMetrics.minimumTouchTargetHeight,
                                height: TaptionControlMetrics.minimumTouchTargetHeight
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(appUILocalization.text(
                        AppUIStrings.subtitleStyleCancelTitle
                    ))
                }

                Divider()
                    .overlay(editorInterfaceSettings.palette.decorativeDivider)

                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    STTPopupCommandButton(
                        title: AppUIStrings.subtitleStyleExportTransparentMOVTitle,
                        systemImage: "captions.bubble"
                    ) {
                        onExport(.transparentMOV)
                    }
                    .accessibilityIdentifier(
                        "button.subtitle_style.footer_export.transparentMOV"
                    )

                    STTPopupCommandButton(
                        title: AppUIStrings.subtitleStyleExportVideoTitle,
                        systemImage: "film"
                    ) {
                        onExport(.videoWithSubtitles)
                    }
                    .accessibilityIdentifier(
                        "button.subtitle_style.footer_export.videoWithSubtitles"
                    )

                    STTPopupCommandButton(
                        title: AppUIStrings.subtitleStyleExportSmartCutTitle,
                        systemImage: "scissors"
                    ) {
                        onExport(.smartCutVideo)
                    }
                    .accessibilityIdentifier(
                        "button.subtitle_style.footer_export.smartCutVideo"
                    )

                    STTPopupCommandButton(
                        title: AppUIStrings.subtitleStyleExportSRTTitle,
                        systemImage: "doc.text"
                    ) {
                        onExport(.srt)
                    }
                    .accessibilityIdentifier(
                        "button.subtitle_style.footer_export.srt"
                    )

                    STTPopupCommandButton(
                        title: AppUIStrings.subtitleStyleExportWebVTTTitle,
                        systemImage: "captions.bubble"
                    ) {
                        onExport(.webVTT)
                    }
                    .accessibilityIdentifier(
                        "button.subtitle_style.footer_export.webvtt"
                    )
                }
            }
            .padding(TaptionPopupMetrics.contentPadding)
            .frame(width: ProjectMenuPopupPlacement.cardWidth, alignment: .topLeading)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.leading, ProjectMenuPopupPlacement.leadingInset)
            .padding(.bottom, ProjectMenuPopupPlacement.bottomInset)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("menu.subtitle_style.footer_export")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    #if DEBUG
    static func forcesPresentation(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        channelEligible: Bool = HelpScreenshotForceState.isChannelEligible
    ) -> Bool {
        HelpScreenshotForceState.isEnabled(
            "AISS_FORCE_SUBTITLE_STYLE_FOOTER_EXPORT",
            environment: environment,
            channelEligible: channelEligible
        )
    }
    #endif
}
