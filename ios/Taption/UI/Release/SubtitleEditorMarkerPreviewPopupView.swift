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
    let index: Int

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            fieldLine(
                title: appUILocalization.text(AppUIStrings.markerChapterFieldTitle),
                value: marker.chapterTitle
            )
            fieldLine(
                title: appUILocalization.text(AppUIStrings.markerKindMemoTitle),
                value: marker.label
            )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(
            width: SubtitleEditorMarkerPreviewPopupPolicy.popupWidth,
            alignment: .leading
        )
        .background(settings.palette.surfaceRecessed.opacity(0.92))
        .cornerRadius(SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius)
        .overlay(
            RoundedRectangle(
                cornerRadius: SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius
            )
            .stroke(settings.palette.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 3, y: 1)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("popup.subtitle_editor_marker_preview.\(index)")
    }

    /// Owner-fixed two-line template. The label is always rendered, even when
    /// the field is empty:
    /// ```
    /// * Chapter :
    /// * Memo    :
    /// ```
    private func fieldLine(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(SubtitleEditorMarkerPreviewPopupPolicy.fieldLabel(title))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(settings.palette.secondaryText)
                .lineLimit(1)
                // Fixed label column so both colons line up regardless of the
                // localized label length.
                .frame(
                    width: SubtitleEditorMarkerPreviewPopupPolicy.fieldLabelColumnWidth,
                    alignment: .leading
                )
            Text(value)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(settings.palette.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
