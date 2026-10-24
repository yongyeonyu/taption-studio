import SwiftUI

/// Reports the natural, wrapped height of the preview contents before its
/// safe viewport cap is applied.  Keeping this measurement local to the popup
/// lets a warning card grow and shrink without changing its panel anchor.
private struct SubtitleEditorMarkerPreviewContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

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
    @ScaledMetric(relativeTo: .caption2) private var dynamicTypeScale: CGFloat = 1
    @State private var measuredContentHeight: CGFloat =
        SubtitleEditorMarkerPreviewPopupPolicy.minimumContentViewportHeight

    var body: some View {
        let contentViewportHeight =
            SubtitleEditorMarkerPreviewPopupPolicy.resolvedContentViewportHeight(
                measuredContentHeight: measuredContentHeight,
                maximumCardHeight: maximumContentHeight
            )
        let requiresInternalScroll =
            SubtitleEditorMarkerPreviewPopupPolicy.requiresInternalScroll(
                measuredContentHeight: measuredContentHeight,
                maximumCardHeight: maximumContentHeight
            )

        ScrollView(.vertical, showsIndicators: requiresInternalScroll) {
            ViewThatFits(in: .horizontal) {
                previewContent(hugsTextWidth: true)
                previewContent(hugsTextWidth: false)
                    .frame(
                        maxWidth: SubtitleEditorMarkerPreviewPopupPolicy.maximumPopupWidth,
                        alignment: .leading
                    )
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: SubtitleEditorMarkerPreviewContentHeightKey.self,
                        value: proxy.size.height
                    )
                }
            }
        }
        .frame(
            maxWidth: SubtitleEditorMarkerPreviewPopupPolicy.maximumPopupWidth,
            alignment: .leading
        )
        .frame(height: contentViewportHeight, alignment: .topLeading)
        .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
        .padding(.vertical, SubtitleEditorMarkerPreviewPopupPolicy.verticalContentInset)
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
        .onPreferenceChange(SubtitleEditorMarkerPreviewContentHeightKey.self) { nextHeight in
            guard nextHeight > 0,
                  abs(nextHeight - measuredContentHeight) > 0.5 else {
                return
            }
            measuredContentHeight = nextHeight
        }
        .accessibilityElement(children: .combine)
        // CMP015C-D A11Y-16: the preview opens the marker memo on tap, so it
        // is announced and activated as a button.
        .accessibilityAddTraits(marker != nil ? .isButton : [])
        .accessibilityHint(
            marker != nil
                ? appUILocalization.subtitleEditorA11yText(.markerHint)
                : ""
        )
        .accessibilityAction {
            guard marker != nil else { return }
            onTap()
        }
        .accessibilityIdentifier("popup.subtitle_editor_marker_preview")
    }

    /// Try the intrinsic text width first. Long diagnostics fall through to a
    /// constrained second candidate, where Text wraps at the policy ceiling
    /// instead of forcing the otherwise compact preview to a fixed width.
    private func previewContent(hugsTextWidth: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let marker {
                ForEach(Array(markerLines(for: marker).enumerated()), id: \.offset) { _, line in
                    fieldLine(
                        systemImage: line.systemImage,
                        value: line.value,
                        tint: settings.palette.markerFlagAccent(for: marker.contentKind),
                        hugsTextWidth: hugsTextWidth
                    )
                }
            }
            ForEach(Array(warningDetails.enumerated()), id: \.offset) { _, detail in
                diagnosticLine(detail, hugsTextWidth: hugsTextWidth)
            }
        }
        .fixedSize(horizontal: hugsTextWidth, vertical: true)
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

    private func fieldLine(
        systemImage: String,
        value: String,
        tint: Color,
        hugsTextWidth: Bool
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 9 * dynamicTypeScale, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 12 * dynamicTypeScale)
            Text(normalized(value))
                .font(.system(
                    size: TaptionTypographyMetrics.compactPreviewFontSize
                        * dynamicTypeScale,
                    weight: .medium
                ))
                .foregroundStyle(settings.palette.primaryText)
                .lineLimit(nil)
                .fixedSize(horizontal: hugsTextWidth, vertical: true)
        }
    }

    private func diagnosticLine(
        _ detail: SubtitleWarningDetail,
        hugsTextWidth: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 9 * dynamicTypeScale, weight: .bold))
                .foregroundStyle(
                    isCriticalWarning
                        ? settings.palette.destructiveAccent
                        : settings.palette.clipEmphasisAccent
                )
                .frame(width: 12 * dynamicTypeScale)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(detail.localizedTitle(using: appUILocalization))
                    .font(.system(
                        size: TaptionTypographyMetrics.compactPreviewFontSize
                            * dynamicTypeScale,
                        weight: .semibold
                    ))
                    .foregroundStyle(settings.palette.primaryText)
                Text(detail.localizedDetail(using: appUILocalization))
                    .font(.system(
                        size: TaptionTypographyMetrics.compactPreviewFontSize
                            * dynamicTypeScale,
                        weight: .regular
                    ))
                    .foregroundStyle(settings.palette.secondaryText)
            }
            .lineLimit(nil)
            .fixedSize(horizontal: hugsTextWidth, vertical: true)
            .accessibilityElement(children: .combine)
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
