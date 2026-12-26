import SwiftUI

nonisolated enum SubtitleStyleFooterExportDestination: String, CaseIterable, Sendable {
    case transparentMOV
    case videoWithSubtitles
    /// LLC929F253: hard-cut timeline without burned subtitles — copied
    /// source samples, cut GOPs re-encoded, subtitles as a soft track.
    case smartCutVideo
    case srt
    case translatedSRT
    case webVTT
    /// CMP-003: display-only transcript text built from the current subtitles.
    case transcriptText
    case transcriptMarkdown
    /// CMP-007: read-only QC report from the editor's existing lint findings.
    case qcReportCSV
    case qcReportText

    /// Transcript and QC report destinations never touch SRT/style settings.
    var isTextReportExport: Bool {
        switch self {
        case .transcriptText, .transcriptMarkdown, .qcReportCSV, .qcReportText:
            true
        case .transparentMOV, .videoWithSubtitles, .smartCutVideo, .srt, .translatedSRT, .webVTT:
            false
        }
    }

    /// Destinations that write a file from the subtitle snapshot without a
    /// video render or project save.
    var isDirectSubtitleFileExport: Bool {
        switch self {
        case .srt, .translatedSRT, .webVTT, .transcriptText, .transcriptMarkdown, .qcReportCSV, .qcReportText:
            true
        case .transparentMOV, .videoWithSubtitles, .smartCutVideo:
            false
        }
    }
}

struct SubtitleStyleFooterExportPopupView: View {
    var isTranslatedSRTEnabled: Bool = false
    let onExport: (SubtitleStyleFooterExportDestination) -> Void
    let onDismiss: () -> Void

    private var isPhoneSheet: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    var body: some View {
        GeometryReader { proxy in
        ZStack(alignment: .bottomLeading) {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)
                // CMP015C-D A11Y-20: decorative; the close button dismisses.
                .accessibilityHidden(true)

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
                        .accessibilityAddTraits(.isHeader)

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
                        AppUIStrings.chapterExportCloseTitle
                    ))
                }

                Divider()
                    .overlay(editorInterfaceSettings.palette.decorativeDivider)

                // The list grows with the transcript/report rows; scroll only
                // when a short phone window cannot show every row.
                ViewThatFits(in: .vertical) {
                    exportRows
                    ScrollView(.vertical, showsIndicators: false) {
                        exportRows
                    }
                }
            }
            .padding(TaptionPopupMetrics.contentPadding)
            // Same width rule as the Open Files card (PHNCHR1105 review).
            // IPHNUX1107: on iPhone the card is a full-width bottom sheet.
            .frame(
                width: isPhoneSheet
                    ? proxy.size.width
                    : ProjectMenuPopupPlacement.cardWidth(containerWidth: proxy.size.width),
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.leading, isPhoneSheet ? 0 : ProjectMenuPopupPlacement.leadingInset)
            .padding(.bottom, isPhoneSheet ? 0 : ProjectMenuPopupPlacement.bottomInset)
            .taptionPhoneSheetPlacement(
                isActive: isPhoneSheet,
                palette: editorInterfaceSettings.palette,
                onDismiss: onDismiss
            )
            .transition(
                accessibilityReduceMotion
                    ? .opacity
                    : .move(edge: .bottom).combined(with: .opacity)
            )
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, onDismiss)
            .accessibilityIdentifier("menu.subtitle_style.footer_export")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { FinalierAnalytics.screen(.export) }
        }
    }

    private var exportRows: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            sectionTitle(videoSectionTitle)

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

            sectionTitle(captionFilesSectionTitle)
                .padding(.top, TaptionPopupMetrics.rowSpacing)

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
                title: AppUIStrings.subtitleStyleExportTranslatedSRTTitle,
                systemImage: "doc.on.doc",
                isEnabled: isTranslatedSRTEnabled
            ) {
                onExport(.translatedSRT)
            }
            .disabled(!isTranslatedSRTEnabled)
            .taptionDisabledAppearance(!isTranslatedSRTEnabled)
            .accessibilityIdentifier(
                "button.subtitle_style.footer_export.translatedSRT"
            )

            STTPopupCommandButton(
                title: AppUIStrings.subtitleStyleExportWebVTTTitle,
                systemImage: "doc.plaintext"
            ) {
                onExport(.webVTT)
            }
            .accessibilityIdentifier(
                "button.subtitle_style.footer_export.webvtt"
            )

            sectionTitle(transcriptSectionTitle)
                .padding(.top, TaptionPopupMetrics.rowSpacing)

            STTPopupCommandButton(
                title: "Export Transcript (Text)",
                systemImage: "text.alignleft"
            ) {
                onExport(.transcriptText)
            }
            .accessibilityIdentifier(
                "button.subtitle_style.footer_export.transcriptText"
            )

            STTPopupCommandButton(
                title: "Export Transcript (Markdown)",
                systemImage: "text.badge.checkmark"
            ) {
                onExport(.transcriptMarkdown)
            }
            .accessibilityIdentifier(
                "button.subtitle_style.footer_export.transcriptMarkdown"
            )

            STTPopupCommandButton(
                title: "Export QC Report (CSV)",
                systemImage: "checklist"
            ) {
                onExport(.qcReportCSV)
            }
            .accessibilityIdentifier(
                "button.subtitle_style.footer_export.qcReportCSV"
            )

            STTPopupCommandButton(
                title: "Export QC Report (Text)",
                systemImage: "list.bullet.rectangle"
            ) {
                onExport(.qcReportText)
            }
            .accessibilityIdentifier(
                "button.subtitle_style.footer_export.qcReportText"
            )
        }
    }

    private var videoSectionTitle: String {
        appUILocalization.text(key: "uxd.c3.export.section.video", source: "Video")
    }

    private var transcriptSectionTitle: String {
        appUILocalization.text(
            key: "cmp.a.export.section.transcript_reports",
            source: "Transcript and reports"
        )
    }

    private var captionFilesSectionTitle: String {
        appUILocalization.text(
            key: "uxd.c3.export.section.caption_files",
            source: "Caption files"
        )
    }

    /// UXD015H C12: the menu mixes rendered videos and plain caption files, so
    /// two captioned groups say which is which.
    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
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
