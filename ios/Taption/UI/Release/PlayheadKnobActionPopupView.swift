import SwiftUI

/// Owner P5': the action popup opened by a long-press on the timeline playhead
/// knob ("초록콩"). Marker creation and memo editing are one action at the
/// captured playhead frame; the "re-recognize from here" items share the phase-8 R6 partial
/// re-recognition engine, which does not exist yet, so they render disabled.
struct PlayheadKnobActionPopupView: View {
    let frame: Int
    let hasMarkerAtPlayhead: Bool
    let onOpenMarkerMemo: () -> Void
    let onDismiss: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Image(systemName: TimelineMarker.iconSystemName)
                        .font(.system(
                            size: TaptionTypographyMetrics.standardIconSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.markerInformationAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appUILocalization.text(AppUIStrings.playheadKnobActionTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        Text(appUILocalization.text("Frame \(frame)"))
                            .font(.system(
                                size: TaptionTypographyMetrics.timecodeFontSize,
                                weight: .semibold,
                                design: .monospaced
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 6)

                actionButton(
                    title: hasMarkerAtPlayhead
                        ? appUILocalization.text(AppUIStrings.playheadKnobEditMarkerMemoTitle)
                        : appUILocalization.text(AppUIStrings.playheadKnobAddMarkerMemoTitle),
                    systemImage: TimelineMarker.iconSystemName,
                    tint: editorInterfaceSettings.palette.chromeInk(1),
                    action: onOpenMarkerMemo,
                    identifier: "button.playhead_knob.marker_memo"
                )

                Rectangle()
                    .fill(editorInterfaceSettings.palette.chromeInk(0.14))
                    .frame(height: 1)
                    .padding(.vertical, 4)

                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeSubtitlesTitle))
                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeClipBoundariesTitle))
                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeVADTitle))
            }
            .padding(16)
            .frame(maxWidth: 340)
            .background(editorInterfaceSettings.palette.floatingPopupSurface)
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
                .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(
                color: editorInterfaceSettings.palette.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.playhead_knob_action")
    }

    private func actionButton(
        title: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void,
        identifier: String
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func disabledActionRow(_ title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.badge.magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.3))
                .frame(width: 22)
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.32))
            Spacer(minLength: 0)
            Text(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeUnavailableHint))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.28))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }
}
