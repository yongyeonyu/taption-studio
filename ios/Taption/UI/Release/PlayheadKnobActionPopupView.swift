import SwiftUI

/// Owner P5': the action popup opened by a long-press on the timeline playhead
/// knob ("초록콩"). Marker add/delete and memo act at the captured playhead
/// frame; the "re-recognize from here" items share the phase-8 R6 partial
/// re-recognition engine, which does not exist yet, so they render disabled.
struct PlayheadKnobActionPopupView: View {
    let frame: Int
    let hasMarkerAtPlayhead: Bool
    let onToggleMarker: () -> Void
    let onEditMemo: () -> Void
    let onDismiss: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Image(systemName: TimelineMarker.iconSystemName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appUILocalization.text(AppUIStrings.playheadKnobActionTitle))
                            .font(.system(size: TaptionControlMetrics.popupTitleFontSize, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text(appUILocalization.text("Frame \(frame)"))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 6)

                actionButton(
                    title: hasMarkerAtPlayhead
                        ? appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle)
                        : appUILocalization.text(AppUIStrings.segmentContextMenuAddMarkerTitle),
                    systemImage: TimelineMarker.iconSystemName,
                    tint: hasMarkerAtPlayhead
                        ? editorInterfaceSettings.palette.destructiveAccent
                        : Color.white,
                    action: onToggleMarker,
                    identifier: "button.playhead_knob.toggle_marker"
                )
                actionButton(
                    title: appUILocalization.text(AppUIStrings.playheadKnobMemoTitle),
                    systemImage: "note.text",
                    tint: Color.white,
                    action: onEditMemo,
                    identifier: "button.playhead_knob.memo"
                )

                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 1)
                    .padding(.vertical, 4)

                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeSubtitlesTitle))
                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeClipBoundariesTitle))
                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeVADTitle))
            }
            .padding(16)
            .frame(maxWidth: 340)
            .background(EditorChromePalette.darkPopupSurface)
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentWarning.opacity(0.72), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.52), radius: 26, x: 0, y: 16)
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
                    .foregroundStyle(Color.white.opacity(0.92))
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
                .foregroundStyle(Color.white.opacity(0.3))
                .frame(width: 22)
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.32))
            Spacer(minLength: 0)
            Text(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeUnavailableHint))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.28))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }
}
