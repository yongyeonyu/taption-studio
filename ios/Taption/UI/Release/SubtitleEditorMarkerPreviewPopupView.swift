import SwiftUI

/// Owner (07-29) 1-E: in NORMAL mode, a playhead resting inside a subtitle
/// segment that carries markers or warnings shows this preview just OUTSIDE the
/// subtitle editor frame, one point off its outer edge, vertically aligned with
/// the highlighted row.
///
/// Visual language is lifted from the playhead subtitle preview widget
/// (`widget.playhead.subtitle_preview`) — the component the owner named — so
/// the two read as the same family: raised card surface, compact radius,
/// low-emphasis border and the same drop shadow.
///
/// Tapping the compact preview opens the marker memo popup. The popup itself
/// decides when a field receives focus, so opening this preview never summons
/// the software keyboard.
struct SubtitleEditorMarkerPreviewPopupView: View {
    let marker: TimelineMarker?
    let warningDetails: [SubtitleWarningDetail]
    let isCriticalWarning: Bool
    var maximumContentHeight: CGFloat = .greatestFiniteMagnitude
    let onTap: () -> Void

    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 4) {
                if let marker {
                    fieldLine(
                        systemImage: TimelineMarker.iconSystemName,
                        value: marker.chapterTitle,
                        tint: settings.palette.markerFlagAccent(for: marker.contentKind)
                    )
                    fieldLine(
                        systemImage: "note.text",
                        value: marker.label,
                        tint: settings.palette.markerFlagAccent(for: marker.contentKind)
                    )
                }
                ForEach(Array(warningDetails.enumerated()), id: \.offset) { _, detail in
                    diagnosticLine(detail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .frame(width: SubtitleEditorMarkerPreviewPopupPolicy.popupWidth, alignment: .leading)
        .frame(maxHeight: maximumContentHeight, alignment: .topLeading)
        .background(settings.palette.warningPreviewDimmedBackground)
        .clipShape(
            RoundedRectangle(
                cornerRadius: SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius,
                style: .continuous
            )
            .stroke(settings.palette.cardBorder, lineWidth: 1)
        )
        .shadow(color: settings.palette.floatingCardShadow, radius: 3, y: 1)
        .contentShape(Rectangle())
        .onTapGesture {
            guard marker != nil else { return }
            onTap()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("popup.subtitle_editor_marker_preview")
    }

    /// Compact two-line preview beside the owning subtitle row. Empty values
    /// keep their line with an em dash so the popup does not resize.
    private func fieldLine(systemImage: String, value: String, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 12)
            Text(normalized(value))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(settings.palette.primaryText)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func diagnosticLine(_ detail: SubtitleWarningDetail) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(
                    isCriticalWarning
                        ? settings.palette.destructiveAccent
                        : settings.palette.clipEmphasisAccent
                )
                .frame(width: 12)
            Text(
                appUILocalization.text(
                    detail.source,
                    replacements: detail.replacements
                )
            )
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(settings.palette.primaryText)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func normalized(_ value: String) -> String {
        let text = value
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "—" : text
    }
}
