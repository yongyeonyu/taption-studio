import SwiftUI

nonisolated enum SubtitleStyleFooterExportDestination: String, CaseIterable, Sendable {
    case transparentMOV
    case videoWithSubtitles
}

extension SubtitleStylePopupView {
    var footerExportMenuOverlay: some View {
        ZStack(alignment: .bottomLeading) {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    isFooterExportMenuPresented = false
                }

            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(
                            size: TaptionTypographyMetrics.standardIconSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)

                    Text(uiText(AppUIStrings.subtitleStyleFooterExportAccessibilityTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    Spacer(minLength: 4)

                    Button {
                        isFooterExportMenuPresented = false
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
                    .accessibilityLabel(uiText(AppUIStrings.subtitleStyleCancelTitle))
                }

                Divider()
                    .overlay(editorInterfaceSettings.palette.decorativeDivider)

                STTPopupCommandButton(
                    title: AppUIStrings.subtitleStyleExportTransparentMOVTitle,
                    systemImage: "captions.bubble"
                ) {
                    requestFooterExport(.transparentMOV)
                }
                .accessibilityIdentifier(
                    "button.subtitle_style.footer_export.transparentMOV"
                )

                STTPopupCommandButton(
                    title: AppUIStrings.subtitleStyleExportVideoTitle,
                    systemImage: "film"
                ) {
                    requestFooterExport(.videoWithSubtitles)
                }
                .accessibilityIdentifier(
                    "button.subtitle_style.footer_export.videoWithSubtitles"
                )
            }
            .padding(TaptionDesignMetrics.standardPadding)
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

    private func requestFooterExport(_ destination: SubtitleStyleFooterExportDestination) {
        let snapshot = draft.normalized
        let saveFormat = draftSubtitleSaveFormat
        isFooterExportMenuPresented = false
        onSaveAndExport(destination, snapshot, saveFormat)
    }

}
