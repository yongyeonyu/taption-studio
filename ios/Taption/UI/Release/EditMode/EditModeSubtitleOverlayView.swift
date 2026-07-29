import SwiftUI

/// Owner 2026-07-29 edit-mode redesign, specs 1-4 and 8-10.
///
/// > "편집모드에서 자막에디터를 터치 위젯 위에 자막이 오버레이 되서 보이게 하자.
/// >  그리고 다른 터치 동작은 일절 없이 표시만 하는거야."
///
/// A **view-only** three-slot subtitle readout that replaces the edit-mode
/// subtitle editor panel. It renders `previous / current / next`, keeps the
/// current line vertically centred at the document edges by reserving the empty
/// neighbour slot, drops the delete "X", and never takes a touch.
///
/// ### Update cost (240Hz budget)
/// The view is `Equatable` and mounted with `.equatable()`. Its identity inputs
/// are the resolved subtitle ids plus `subtitlesRevision` — never the playhead
/// frame — so a playing timeline re-evaluates this body once per subtitle
/// boundary, not once per tick. `activeSubtitleID` itself is already published
/// on boundary crossings only (`playback_active_subtitle_synced`).
struct EditModeSubtitleOverlayView: View, Equatable {
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
    let editingSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let activeSubtitleID: UUID?
    let fps: Double

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    static func == (lhs: EditModeSubtitleOverlayView, rhs: EditModeSubtitleOverlayView) -> Bool {
        lhs.subtitlesRevision == rhs.subtitlesRevision
            && lhs.subtitles.count == rhs.subtitles.count
            && lhs.editingSubtitleID == rhs.editingSubtitleID
            && lhs.selectedSubtitleID == rhs.selectedSubtitleID
            && lhs.activeSubtitleID == rhs.activeSubtitleID
            && lhs.fps == rhs.fps
    }

    // MARK: - Resolved state

    private var currentSegmentID: UUID? {
        EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
            editingSubtitleID: editingSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: activeSubtitleID
        )
    }

    private var window: EditModeSubtitleOverlayWindowPolicy.Window {
        EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitles.map(\.id),
            currentSegmentID: currentSegmentID
        )
    }

    private var side: EditModeSubtitleOverlayPlacementPolicy.Side {
        EditModeSubtitleOverlayPlacementPolicy.overlaySide(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide
        )
    }

    private var isEmphasised: Bool {
        EditModeSubtitleOverlayWindowPolicy.emphasisesCurrentLine(
            editingSubtitleID: editingSubtitleID
        )
    }

    private var containerAlignment: Alignment {
        side == .leading ? .topLeading : .topTrailing
    }

    private var textAlignment: TextAlignment {
        EditModeSubtitleOverlayPlacementPolicy.textAlignment(for: side) == .leading
            ? .leading
            : .trailing
    }

    private var stackAlignment: HorizontalAlignment {
        side == .leading ? .leading : .trailing
    }

    private var fontSize: CGFloat {
        EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings)
    }

    private var rowHeight: CGFloat {
        // One reserved height for every slot, including the empty boundary
        // slots, so the current line never shifts vertically (spec 10).
        max(
            26,
            fontSize * CGFloat(EditModeSubtitleOverlayTextPolicy.maximumRenderedLinesPerSubtitle)
                * 1.25 + 10
        )
    }

    // MARK: - Body

    var body: some View {
        VStack(alignment: stackAlignment, spacing: 2) {
            ForEach(window.entries, id: \.slot) { entry in
                row(for: entry)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(editorInterfaceSettings.palette.popupBackground.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isEmphasised
                                ? editorInterfaceSettings.palette.accentPrimary
                                : editorInterfaceSettings.palette.border,
                            lineWidth: isEmphasised ? 1.5 : 1
                        )
                )
        )
        .frame(maxWidth: 460, alignment: containerAlignment)
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: containerAlignment)
        // Spec 1: "다른 터치 동작은 일절 없이 표시만 하는거야."
        .allowsHitTesting(EditModeSubtitleOverlayWindowPolicy.allowsHitTesting)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overlay.edit_mode.subtitles")
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.editModeSubtitleOverlayTitle)
        )
        .accessibilityValue(isEmphasised ? "editing" : "viewing")
        .opacity(window.isEmpty ? 0 : 1)
    }

    @ViewBuilder
    private func row(for entry: EditModeSubtitleOverlayWindowPolicy.Entry) -> some View {
        let segment = entry.segmentIndex.flatMap { index in
            subtitles.indices.contains(index) ? subtitles[index] : nil
        }
        let isCurrent = entry.slot == .current

        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if side == .leading {
                timeTagView(for: segment, isCurrent: isCurrent)
                textView(for: segment, isCurrent: isCurrent)
            } else {
                textView(for: segment, isCurrent: isCurrent)
                timeTagView(for: segment, isCurrent: isCurrent)
            }
        }
        .frame(
            maxWidth: .infinity,
            minHeight: rowHeight,
            alignment: side == .leading ? .topLeading : .topTrailing
        )
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    isCurrent
                        ? editorInterfaceSettings.palette.rowSelectionFill
                            .opacity(isEmphasised ? 1 : 0.55)
                        : Color.clear
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(
            "overlay.edit_mode.subtitle_row.\(entry.slot.accessibilitySuffix)"
        )
    }

    @ViewBuilder
    private func textView(for segment: SubtitleSegment?, isCurrent: Bool) -> some View {
        // Spec 9: authored line breaks are preserved; overflow elides with "…"
        // (the timeline block raster uses `.byClipping`, which cannot).
        Text(segment.map { EditModeSubtitleOverlayTextPolicy.displayText(for: $0.text) } ?? " ")
            .font(.system(size: fontSize, weight: isCurrent && isEmphasised ? .semibold : .regular))
            .foregroundStyle(textColor(isCurrent: isCurrent, isGap: segment?.isGap ?? false))
            .multilineTextAlignment(textAlignment)
            .lineLimit(EditModeSubtitleOverlayTextPolicy.maximumRenderedLinesPerSubtitle)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: side == .leading ? .leading : .trailing)
    }

    @ViewBuilder
    private func timeTagView(for segment: SubtitleSegment?, isCurrent: Bool) -> some View {
        // Spec 2: "타임태그 시작/종료는 기존 설정에 맞게" — the same
        // `EditorInterfaceSettings` switches the normal-mode rows read.
        if let segment {
            let display = SubtitleRowTimeLabelPolicy.display(
                startSeconds: segment.start,
                endSeconds: segment.end,
                fps: fps,
                showsStart: editorInterfaceSettings.showsSubtitleStartTime,
                showsEnd: editorInterfaceSettings.resolvedShowsSubtitleEndTime,
                format: editorInterfaceSettings.subtitleTimeDisplayFormat,
                includesCentiseconds: editorInterfaceSettings.textSizeStep < 3
            )
            if display.showsAnyLabel {
                VStack(alignment: side == .leading ? .leading : .trailing, spacing: 0) {
                    if let startText = display.startText {
                        Text(startText)
                    }
                    if let endText = display.endText {
                        Text(endText)
                    }
                }
                .font(.system(size: max(9, fontSize - 3), design: .monospaced))
                .foregroundStyle(
                    isCurrent
                        ? editorInterfaceSettings.palette.secondaryText
                        : editorInterfaceSettings.palette.faintText
                )
                .fixedSize()
            }
        }
    }

    private func textColor(isCurrent: Bool, isGap: Bool) -> Color {
        if isGap {
            return editorInterfaceSettings.palette.faintText
        }
        if isCurrent {
            return isEmphasised
                ? editorInterfaceSettings.palette.primaryText
                : editorInterfaceSettings.palette.secondaryText
        }
        return editorInterfaceSettings.palette.mutedText
    }
}
