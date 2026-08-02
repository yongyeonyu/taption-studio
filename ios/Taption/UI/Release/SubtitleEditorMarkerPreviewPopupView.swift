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
                    ForEach(Array(markerLines(for: marker).enumerated()), id: \.offset) { _, line in
                        fieldLine(
                            systemImage: line.systemImage,
                            value: line.value,
                            tint: settings.palette.markerFlagAccent(for: marker.contentKind)
                        )
                    }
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

    /// Compact preview beside the owning subtitle row. When marker data is empty,
    /// show only one placeholder line so the popup keeps a compact height.
    private var markerEmptyPlaceholder: String {
        "—"
    }

    private func markerLines(for marker: TimelineMarker) -> [MarkerPreviewLine] {
        let chapter = normalized(marker.chapterTitle)
        let memo = normalized(marker.label)
        if chapter == markerEmptyPlaceholder && memo == markerEmptyPlaceholder {
            return [MarkerPreviewLine(
                systemImage: TimelineMarker.iconSystemName,
                value: markerEmptyPlaceholder
            )]
        }

        var lines: [MarkerPreviewLine] = []
        if chapter != markerEmptyPlaceholder {
            lines.append(
                MarkerPreviewLine(
                    systemImage: TimelineMarker.iconSystemName,
                    value: chapter
                )
            )
        }
        if memo != markerEmptyPlaceholder {
            lines.append(
                MarkerPreviewLine(
                    systemImage: "note.text",
                    value: memo
                )
            )
        }
        return lines
    }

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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct MarkerPreviewLine {
        let systemImage: String
        let value: String
    }

    private func normalized(_ value: String) -> String {
        let text = value
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "—" : text
    }
}
