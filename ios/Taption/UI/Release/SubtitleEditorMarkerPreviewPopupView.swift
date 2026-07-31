import SwiftUI

/// Owner (07-29) 1-E: in NORMAL mode, a playhead resting inside a subtitle
/// segment that carries markers shows this preview just OUTSIDE the subtitle
/// editor frame, one point off its outer edge, vertically aligned with the
/// highlighted row.
///
/// Visual language is lifted from the playhead subtitle preview widget
/// (`widget.playhead.subtitle_preview`) — the component the owner named — so
/// the two read as the same family: recessed surface at 0.92, 4pt corner,
/// 1pt border, the same drop shadow.
///
/// It never takes touches; the tap-driven `TimelineMarkerMemoPopupView` keeps
/// owning marker editing.
struct SubtitleEditorMarkerPreviewPopupView: View {
    let marker: TimelineMarker

    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            fieldLine(
                systemImage: TimelineMarker.iconSystemName,
                value: marker.chapterTitle
            )
            fieldLine(
                systemImage: "note.text",
                value: marker.label
            )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .frame(
            width: SubtitleEditorMarkerPreviewPopupPolicy.popupWidth,
            alignment: .leading
        )
        .background(settings.palette.popupBackground.opacity(0.96))
        .cornerRadius(SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius)
        .overlay(
            RoundedRectangle(
                cornerRadius: SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius
            )
            .stroke(settings.palette.destructiveAccent.opacity(0.72), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 3, y: 1)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("popup.subtitle_editor_marker_preview")
    }

    /// Compact two-line preview beside the owning subtitle row. Empty values
    /// keep their line with an em dash so the popup does not resize.
    private func fieldLine(systemImage: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(settings.palette.destructiveAccent)
                .frame(width: 12)
            Text(normalized(value))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(settings.palette.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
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
