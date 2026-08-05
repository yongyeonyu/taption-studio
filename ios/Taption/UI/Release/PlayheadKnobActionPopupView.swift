import SwiftUI

/// Owner P5': the action popup opened by a long-press on the timeline playhead
/// knob ("초록콩"). Marker creation and memo editing are one action at the
/// captured playhead frame; the "re-recognize from here" items share the phase-8 R6 partial
/// re-recognition engine, which does not exist yet, so they render disabled.
struct PlayheadKnobActionPopupView: View {
    let frame: Int
    let fps: Double
    let hasMarkerAtPlayhead: Bool
    let movableMarkers: [TimelineMarker]
    let destinationOccupied: Bool
    /// Owner ("편집모드에서 마커 추가 창이 키보드 때문에 가림. 위로 올려줘"): this
    /// popup is the 마커 추가 entry point and used to be centered in the whole
    /// canvas, so in edit mode the software keyboard covered its lower rows. It
    /// now shares the editor's measured keyboard height and the same
    /// keyboard-free placement every other touch-widget popup uses.
    var keyboardHeight: CGFloat = 0
    let onOpenMarkerMemo: () -> Void
    let onMoveMarker: (TimelineMarker) -> Bool
    let onDismiss: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var showsMoveMarkerList = false

    var body: some View {
        GeometryReader { proxy in
        let placementPolicy = TouchWidgetPopupPlacementPolicy(
            containerSize: proxy.size,
            keyboardHeight: keyboardHeight
        )

        ZStack(alignment: .top) {
            Color.black.opacity(TaptionDesignMetrics.markerPopupScrimOpacity)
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
                        Text(projectTimecode(frame: frame))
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

                if !movableMarkers.isEmpty {
                    actionButton(
                        title: appUILocalization.text(AppUIStrings.playheadKnobMoveMarkerTitle),
                        systemImage: "arrow.left.arrow.right",
                        tint: editorInterfaceSettings.palette.markerChapterAccent,
                        action: { showsMoveMarkerList = true },
                        identifier: "button.playhead_knob.move_marker",
                        isEnabled: !destinationOccupied
                    )

                    if destinationOccupied {
                        Text(appUILocalization.text(AppUIStrings.playheadKnobMoveMarkerCollisionMessage))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                            .padding(.leading, 32)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                if showsMoveMarkerList {
                    HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(appUILocalization.text(AppUIStrings.playheadKnobMoveMarkerHint))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(projectTimecode(frame: frame))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            ScrollView(.vertical, showsIndicators: movableMarkers.count > 2) {
                                LazyVStack(alignment: .leading, spacing: 5) {
                                    ForEach(Array(movableMarkers.enumerated()), id: \.element.id) { index, marker in
                                        markerMovePreviewCard(marker, isHighlighted: index == 0)
                                    }
                                }
                            }
                            .frame(width: 156, height: min(156, CGFloat(max(1, movableMarkers.count)) * 48))
                        }
                        .padding(8)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                        )
                        .accessibilityIdentifier("list.playhead_knob.move_marker")
                    }
                }

                Rectangle()
                    .fill(editorInterfaceSettings.palette.chromeInk(0.14))
                    .frame(height: 1)
                    .padding(.vertical, 4)

                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeSubtitlesTitle))
                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeClipBoundariesTitle))
                disabledActionRow(appUILocalization.text(AppUIStrings.playheadKnobReRecognizeVADTitle))
            }
            .padding(16)
            .frame(maxWidth: showsMoveMarkerList ? 490 : 340)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.horizontal, 20)
            .taptionMarkerPopupKeyboardPlacement(placementPolicy)
        }
        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.playhead_knob_action")
        }
    }

    private func actionButton(
        title: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void,
        identifier: String,
        isEnabled: Bool = true
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(TaptionButtonFamily.listRowAction.metrics.font())
                    .foregroundStyle(tint)
                    .frame(width: 22)
                Text(title)
                    .font(TaptionButtonFamily.listRowAction.metrics.font())
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            // Owner (build 38) button audit: this command row measured ~33pt
            // while the project/Auto Caption rows it reads as a sibling of are
            // 44pt. One list-row-action family, one height.
            .frame(
                minHeight: TaptionButtonFamily.listRowAction.metrics.visibleHeight
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.48)
        .accessibilityIdentifier(identifier)
    }

    private func markerMovePreviewCard(
        _ marker: TimelineMarker,
        isHighlighted: Bool
    ) -> some View {
        Button {
            guard !destinationOccupied else { return }
            _ = onMoveMarker(marker)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: TimelineMarker.iconSystemName)
                    .font(.system(
                        size: TaptionTypographyMetrics.compactPreviewFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(
                        editorInterfaceSettings.palette.markerFlagAccent(for: marker.contentKind)
                    )
                    .frame(width: 12)
                VStack(alignment: .leading, spacing: 1) {
                    Text(projectTimecode(frame: marker.frame))
                        .font(TaptionTypographyMetrics.timecodeFont(
                            size: TaptionTypographyMetrics.compactPreviewFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(markerCardText(marker))
                        .font(.system(
                            size: TaptionTypographyMetrics.compactPreviewFontSize,
                            weight: .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(
                isHighlighted
                    ? editorInterfaceSettings.palette.warningPreviewDimmedBackground
                    : editorInterfaceSettings.palette.warningPreviewDimmedBackground.opacity(0.80)
            )
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(
                        isHighlighted
                            ? editorInterfaceSettings.palette.accentPrimary
                            : editorInterfaceSettings.palette.cardBorder,
                        lineWidth: isHighlighted ? 1 : 0.8
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(destinationOccupied)
        .accessibilityIdentifier("button.playhead_knob.move_marker.\(marker.id)")
    }

    private func projectTimecode(frame: Int) -> String {
        SubtitleTimeEditing.displayString(
            for: FrameClockSync.time(for: frame, fps: fps),
            includesCentiseconds: true
        )
    }

    private func markerCardText(_ marker: TimelineMarker) -> String {
        let chapter = marker.chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !chapter.isEmpty { return chapter }
        let memo = marker.label
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return memo.isEmpty ? "—" : memo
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
