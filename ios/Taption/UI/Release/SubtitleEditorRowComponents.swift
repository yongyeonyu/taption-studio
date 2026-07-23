import SwiftUI
import UIKit

struct SubtitleEditorTextTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: () -> Void
    var onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onSingleTap: onSingleTap,
            onDoubleTap: onDoubleTap
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.delegate = context.coordinator
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = context.coordinator
        singleTap.require(toFail: doubleTap)

        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onSingleTap: () -> Void
        var onDoubleTap: () -> Void

        init(
            onSingleTap: @escaping () -> Void,
            onDoubleTap: @escaping () -> Void
        ) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
        }

        // A palm resting on a row arrives as `.direct`, byte-identical to a
        // deliberate finger tap, so touch type is the only thing that separates
        // them — double tap opens text editing, which a palm must never do.
        // Asked per touch rather than pinned via `allowedTouchTypes`, because the
        // policy can arm mid-session and a static array would not hear about it.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            {
                // Owner (07-18): navigation surface — never palm-gated;
                // noting keeps the editing-canvas window fresh.
                PencilInputPolicy.noteTouches([touch])
                return true
            }()
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            onSingleTap()
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            onDoubleTap()
        }
    }
}

extension SubtitleEditorRowView {
    var subtitleRow: some View {
        HStack(alignment: .center, spacing: 16) {
            if showsTimeTags {
                subtitleTimeTagButton
                    .frame(width: timeTagColumnWidth, alignment: .leading)
            }

            HStack(alignment: .center, spacing: 12) {
                if showsSpeakerIcon {
                    speakerIconLane
                        .frame(width: speakerIconLaneWidth, alignment: .center)
                }

                Group {
                    if isEditingText {
                        SubtitleMultilineTextInputView(
                            text: $draftText,
                            isFocused: $isTextFocused,
                            font: .systemFont(
                                ofSize: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
                                weight: .regular
                            ),
                            textColor: subtitleTextColor,
                            textAlignment: SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(
                                isEditing: isEditingText
                            ),
                            accessibilityIdentifier: "field.subtitle_segment_text.\(displayIndex)",
                            keyboardNavigationController: keyboardNavigationController,
                            keyboardNavigationMode: .subtitleEditor,
                            keyboardNavigationSegmentID: segment.id,
                            onTextChanged: { newValue in
                                scheduleTextCommit(for: newValue)
                            },
                            onReturnWithoutShift: {
                                // Owner (07-18): Enter = save + full exit
                                // (KEYBOARD_INPUT_SCENES.md). The local flush
                                // guarantees the draft lands even before the
                                // commit broadcast reaches this row.
                                flushPendingTextCommit()
                                onKeyboardReturnCommit()
                            },
                            onMoveUp: {
                                keyboardNavigationController.onMoveUp?()
                            },
                            onMoveDown: {
                                keyboardNavigationController.onMoveDown?()
                            },
                            onEscapePressed: onKeyboardEscapePressed,
                            onTabPressed: onTabPressed,
                            onFocusRequested: {
                                onBeginTextEditing(segment.id)
                            },
                            allowsFocusAcquisition: isEditingText && !shouldSuppressTextFocus,
                            keepsKeyboardLocked: false
                        )
                            .frame(
                                maxWidth: .infinity,
                                minHeight: 20,
                                maxHeight: EditorTextScaleMetrics.editorTextInputMaxHeight(
                                    for: editorInterfaceSettings,
                                    lineCount: displayedLineCount
                                ),
                                alignment: SubtitleSegmentEditingPresentationPolicy.editorFrameAlignment(
                                    isEditing: isEditingText
                                )
                            )
                            .accessibilityIdentifier("field.subtitle_segment_text.\(displayIndex)")
                    } else {
                        ZStack(alignment: .leading) {
                            subtitleEditorDisplayText
                            .accessibilityIdentifier("label.subtitle_segment_text.\(displayIndex)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .overlay {
                                SubtitleEditorTextTapRecognizerOverlay(
                                    onSingleTap: {
                                        handleSubtitleTextTap(count: 1)
                                    },
                                    onDoubleTap: {
                                        handleSubtitleTextTap(count: 2)
                                    }
                                )
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .allowsHitTesting(true)
                            }

                        }
                    }
                }
                    .frame(
                        maxWidth: .infinity,
                        alignment: SubtitleSegmentEditingPresentationPolicy.editorFrameAlignment(
                            isEditing: isEditingText
                        )
                    )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let editLogText = SubtitleEditLogDisplayPolicy.displayText(
                forSource: segment.detail,
                hasUnsavedTimingChange: hasUnsavedTimingChange,
                hasUnsavedTextChange: hasUnsavedTextChange
            ) {
                Text(appUILocalization.text(editLogText))
                    .font(.system(size: 13, weight: .regular, design: .default))
                    .foregroundStyle(isTimingOverlapping ? overlapAccent.opacity(0.86) : Color.white.opacity(0.62))
                    .lineLimit(1)
                    .frame(maxWidth: 120, alignment: .leading)
                    .accessibilityIdentifier("label.subtitle_segment_edit_log.\(displayIndex)")
            }

            Spacer(minLength: 8)

            markerFlagBadge

            if !segment.isGap && !warningMessages.isEmpty {
                Button {
                    onShowWarnings(segment.id, displayIndex, warningMessages)
                    isWarningPopoverPresented = true
                } label: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(
                            size: SubtitleEditorRowWarningPresentation.iconPointSize,
                            weight: .bold
                        ))
                        .foregroundStyle(
                            SubtitleEditorRowWarningPresentation.severity(
                                isTimingOverlapping: isTimingOverlapping
                            ) == .critical
                                ? overlapAccent
                                : editorInterfaceSettings.palette.clipEmphasisAccent
                        )
                        .frame(width: SubtitleEditorRowWarningPresentation.reservedWidth)
                }
                .buttonStyle(.plain)
                .popover(
                    isPresented: $isWarningPopoverPresented,
                    attachmentAnchor: .rect(.bounds),
                    arrowEdge: .trailing
                ) {
                    SubtitleEditorRowWarningPopover(
                        warningMessages: warningMessages,
                        severity: SubtitleEditorRowWarningPresentation.severity(
                            isTimingOverlapping: isTimingOverlapping
                        )
                    )
                    .presentationCompactAdaptation(.popover)
                }
                .accessibilityLabel(
                    appUILocalization.text(AppUIStrings.showSubtitleWarningsAccessibilityTitle)
                )
                .accessibilityValue(warningMessages.joined(separator: " "))
                .accessibilityIdentifier("warning.subtitle_segment.\(displayIndex)")
            }

            OutlineButton(
                title: AppUIStrings.silenceSegmentDeleteTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                // Owner B8 (07-18): Del height follows the (possibly multiline) row
                // height; its width stays the intrinsic one-line "Del" width.
                fillsAvailableHeight: true,
                accessibilityID: "button.subtitle_segment_delete.\(displayIndex)",
                action: {
                    onDeleteRow(segment.id)
                }
            )
            .padding(.trailing, 2)
        }
    }

    /// Owner P2/P4 + 07-17: a checkered-flag badge shown on the trailing edge
    /// of a subtitle row that contains one or more markers. A tap opens the
    /// earliest marker's memo (owner 07-17 — replaced the P3 playhead jump);
    /// a long-press opens the delete confirmation (P4). Multiple markers
    /// collapse onto one flag with a count badge (P2).
    @ViewBuilder
    var markerFlagBadge: some View {
        if !markerFramesInSegment.isEmpty {
            let badgeCount = SubtitleRowMarkerPresentationPolicy.badgeCount(
                forMarkerFrames: markerFramesInSegment
            )
            HStack(spacing: 2) {
                Image(systemName: TimelineMarker.iconSystemName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                if let badgeCount {
                    Text("\(badgeCount)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(editorInterfaceSettings.palette.destructiveAccent))
                }
            }
            // The flag owns the same fixed trailing column as the overlap/lint
            // warning, so either icon lands on one vertical center line.
            .fixedSize(horizontal: true, vertical: false)
            .frame(width: SubtitleEditorRowWarningPresentation.reservedWidth)
            .frame(minHeight: 30)
            .contentShape(Rectangle())
            // The row background also owns a selection tap. Give the marker
            // flag an exclusive high-priority gesture so a flag on a second
            // row opens its memo directly instead of being consumed as another
            // subtitle-row selection.
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.45)
                    .exclusively(before: TapGesture())
                    .onEnded { result in
                        switch result {
                        case .first:
                            isMarkerDeleteDialogPresented = true
                        case .second:
                            guard let frame = SubtitleRowMarkerPresentationPolicy.primaryMarkerFrame(
                                forMarkerFrames: markerFramesInSegment
                            ) else { return }
                            AutomationLogger.shared.log(
                                "timeline_marker_flag_tapped",
                                fields: [
                                    "frame": .int(frame),
                                    "marker_count_in_segment": .int(markerFramesInSegment.count),
                                    "subtitle_index": .int(displayIndex)
                                ]
                            )
                            onMarkerFlagTap(frame)
                        }
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleRowMarkerFlagTitle))
            .accessibilityIdentifier("button.subtitle_segment_marker_flag.\(displayIndex)")
        }
    }

    var silenceRow: some View {
        let display = timeLabelDisplay
        return HStack(alignment: .center, spacing: 8) {
            if showsTimeTags {
                HStack(alignment: .center, spacing: timeTagCellSpacing) {
                    if let startText = display.startText {
                        Button {
                            handleTimeTagTap()
                        } label: {
                            timeTagTextCell(startText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
                        .accessibilityIdentifier("button.subtitle_gap_start_select.\(displayIndex)")
                    }

                    if let endText = display.endText {
                        Button {
                            handleTimeTagTap()
                        } label: {
                            HStack(alignment: .center, spacing: timeTagCellSpacing) {
                                if display.showsDivider {
                                    timeTagDivider
                                }

                                timeTagTextCell(endText)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
                        .accessibilityIdentifier("button.subtitle_gap_end_select.\(displayIndex)")
                    }
                }
                .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset)
                .frame(width: timeTagColumnWidth, alignment: .center)
                .overlay {
                    if display.showsAnyLabel {
                        timeTagPairFrameBorder
                    }
                }
            }

            Spacer(minLength: 8)

            OutlineButton(
                title: AppUIStrings.splitMenuTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.silence_segment_split.\(displayIndex)",
                action: { onSplitSilenceSegment(segment) }
            )
            OutlineButton(
                title: silenceAddTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.silence_segment_add_row.\(displayIndex)",
                action: { onAddSubtitleFromSilenceSegment(segment) }
            )
            OutlineButton(
                title: AppUIStrings.silenceSegmentDeleteTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.silence_segment_delete.\(displayIndex)",
                action: { onDeleteSilenceSegment(segment) }
            )
            .padding(.trailing, 2)
        }
    }

    var subtitleTimeTagButton: some View {
        Button {
            handleTimeTagTap()
        } label: {
            timeTagPairView
                .frame(width: timeTagColumnWidth, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
        .accessibilityIdentifier("button.subtitle_segment_select.\(displayIndex)")
    }

    var speakerIconLane: some View {
        VStack(alignment: .center, spacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing) {
            ForEach(Array(currentSpeakerAssignments.enumerated()), id: \.offset) { index, speakerID in
                SpeakerLineAssignmentIconView(
                    lineIndex: index,
                    speaker: speakerID,
                    isActive: isActive,
                    iconWidth: speakerIconWidth,
                    lineHeight: subtitleDisplayLineHeight,
                    action: {
                        selectRowPreservingEditingIfNeeded()
                        onAssignNextSpeaker(segment.id, index, currentSpeakerAssignments.count)
                    }
                )
            }
        }
        .frame(width: speakerIconLaneWidth, alignment: .center)
    }

    var currentSpeakerAssignments: [String?] {
        segment.resolvedSpeakerLineAssignments(lineCount: displayedLineCount)
    }

    var displayedLineCount: Int {
        subtitleEditorTextLayout.displayLines.count
    }

    var subtitleEditorDisplayMaxLineCount: Int {
        SubtitleEditorSpeakerLaneLayout.displayMaxLineCount(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        )
    }

    var subtitleEditorDisplayText: some View {
        let displayLines = subtitleEditorTextLayout.displayLines
        let showsLowConfidence = showsLowConfidenceHighlight
        return VStack(alignment: .leading, spacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing) {
            ForEach(Array(displayLines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .underline(showsLowConfidence, pattern: .dot)
                    .foregroundStyle(showsLowConfidence ? lowConfidenceTextColor : subtitleTextColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, minHeight: subtitleDisplayLineHeight, alignment: .leading)
            }
        }
        .font(
            .system(
                size: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
                weight: .regular,
                design: .default
            )
        )
    }

    var rowHeight: CGFloat {
        subtitleEditorTextLayout.rowHeight
    }

    var subtitleEditorTextLayout: SubtitleEditorRowTextLayout {
        textLayoutCache.resolve(
            text: draftText,
            width: textLayoutWidth,
            fontSize: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
            displayScale: textLayoutDisplayScale,
            maxLines: subtitleEditorDisplayMaxLineCount,
            isGap: segment.isGap,
            settings: editorInterfaceSettings
        )
    }

    var rowBackground: Color {
        if segment.isGap {
            return editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.72)
        }
        if isTimingOverlapping {
            return overlapAccent.opacity(0.10)
        }
        return displayIndex.isMultiple(of: 2) ? Color.clear : editorInterfaceSettings.palette.rowAlternateFill
    }

    var timeTagColor: Color {
        color(
            for: SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: isTimingOverlapping,
                hasUnsavedTimingChange: hasUnsavedTimingChange,
                isGap: segment.isGap
            )
        )
    }

    var subtitleTextColor: Color {
        color(
            for: SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: isTimingOverlapping,
                hasUnsavedTextChange: hasUnsavedTextChange,
                hasRecognizedVoiceInputText: VoiceInputPlaceholderPolicy.isRecognizedTranscript(segment)
            )
        )
    }

    /// R5 — the grey/dotted low-confidence review treatment applies only to an
    /// untouched, non-overlapping recognized row, so it never masks the overlap
    /// or unsaved-edit colors, which carry more urgent meaning.
    var showsLowConfidenceHighlight: Bool {
        isLowConfidence
            && !segment.isGap
            && !isTimingOverlapping
            && !hasUnsavedTextChange
    }

    var lowConfidenceTextColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color(red: 0.42, green: 0.45, blue: 0.50)
            : Color.white.opacity(0.45)
    }

    var overlapAccent: Color {
        editorInterfaceSettings.palette.destructiveAccent
    }

    var unsavedTimingAccent: Color {
        editorInterfaceSettings.palette.timingEditAccent
    }

    var unsavedTextAccent: Color {
        editorInterfaceSettings.palette.accentWarning
    }

    var selectionChromeRole: SubtitleEditorRowSelectionChromeRole {
        SubtitleEditorRowColorPolicy.selectionChromeRole(
            isActive: isActive,
            isSelected: isSelected,
            isTimingOverlapping: isTimingOverlapping
        )
    }

    func color(for role: SubtitleEditorRowTextRole) -> Color {
        switch role {
        case .base:
            return segment.isGap ? editorInterfaceSettings.palette.mutedText : editorInterfaceSettings.palette.rowBaseText
        case .silenceTimeTag:
            return editorInterfaceSettings.whiteModeEnabled
                ? Color(red: 0.300, green: 0.330, blue: 0.390)
                : Color.white.opacity(0.42)
        case .overlap:
            return overlapAccent.opacity(0.96)
        case .unsavedTiming:
            return unsavedTimingAccent
        case .unsavedText:
            return unsavedTextAccent
        case .recognizedVoiceInputText:
            return editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
        }
    }

    var silenceAddTitle: String {
        horizontalSizeClass == .compact ? AppUIStrings.addSilenceSubtitleTitle : AppUIStrings.addRowMenuTitle
    }

    var timeTagPairFrameBorder: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .stroke(editorInterfaceSettings.palette.border.opacity(0.5), lineWidth: 0.8)
    }

    var timeTagCellSpacing: CGFloat {
        SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing
    }

    var timeTagDividerWidth: CGFloat {
        0.8
    }

    var timeTagCellWidth: CGFloat {
        SubtitleEditorPanelLayoutMetrics.timeTagCellWidth(
            columnWidth: timeTagColumnWidth,
            visibleCellCount: visibleTimeTagCellCount,
            spacing: timeTagCellSpacing,
            dividerWidth: timeTagDividerWidth
        )
    }

    func timeTagTextCell(_ text: String) -> some View {
        Text(text)
            // Render the timestamp 2pt smaller than the editor row text so the
            // start/end times fit their reserved column instead of truncating
            // to "…" (owner 349). The -2 is applied only to the glyph; the cell
            // width still derives from the full timeTagFontSize, so the smaller
            // digits gain headroom.
            .font(.system(size: timeTagFontSize - 2, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(timeTagColor)
            .frame(width: timeTagCellWidth, alignment: .center)
            .lineLimit(1)
    }

    var timeTagPairView: some View {
        let display = timeLabelDisplay
        return HStack(alignment: .center, spacing: timeTagCellSpacing) {
            if let startText = display.startText {
                timeTagTextCell(startText)
            }
            if display.showsDivider {
                timeTagDivider
            }
            if let endText = display.endText {
                timeTagTextCell(endText)
            }
        }
        .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset)
        .frame(width: timeTagColumnWidth, alignment: .center)
        .overlay {
            if display.showsAnyLabel {
                timeTagPairFrameBorder
            }
        }
    }

    var timeTagFontSize: CGFloat {
        EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings)
    }

    var visibleTimeTagCellCount: Int {
        let display = timeLabelDisplay
        return [display.startText, display.endText].compactMap { $0 }.count
    }

    var timeTagColumnWidth: CGFloat {
        // Owner B2: when the user hides both start and end, the time column
        // collapses so the text/edit lane reclaims the space. Follow-up: with
        // only one cell shown the column narrows to a single cell instead of
        // leaving the hidden cell's width as a dead gap.
        let cellCount = visibleTimeTagCellCount
        guard cellCount > 0 else { return 0 }
        let baseWidth = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: timeTagFontSize,
            hidesCentiseconds: shouldHideTimeTagCentiseconds,
            visibleCellCount: cellCount
        )
        return SubtitleEditorPanelLayoutMetrics.tightenedTimeTagColumnWidth(
            baseWidth: baseWidth,
            visibleCellCount: cellCount
        )
    }

    var speakerIconLaneWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.speakerIconLaneWidth(fontSize: timeTagFontSize)
    }

    var speakerIconWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.speakerIconWidth(fontSize: timeTagFontSize)
    }

    var subtitleDisplayLineHeight: CGFloat {
        SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: timeTagFontSize)
    }

    var shouldHideTimeTagCentiseconds: Bool {
        editorInterfaceSettings.textSizeStep >= 3
    }

    // Owner B2: resolves which start/end cells to show and whether each reads
    // as a clock or a frame number, driven by the interface settings.
    var timeLabelDisplay: SubtitleRowTimeLabelPolicy.Display {
        SubtitleRowTimeLabelPolicy.display(
            startSeconds: segment.start,
            endSeconds: segment.end,
            fps: fps,
            showsStart: showsTimeTags && editorInterfaceSettings.showsSubtitleStartTime,
            showsEnd: showsTimeTags && editorInterfaceSettings.showsSubtitleEndTime,
            format: editorInterfaceSettings.subtitleTimeDisplayFormat,
            includesCentiseconds: !shouldHideTimeTagCentiseconds
        )
    }

    var timeTagDivider: some View {
        Rectangle()
            .fill(editorInterfaceSettings.palette.mutedText.opacity(0.50))
            .frame(width: timeTagDividerWidth, height: max(22, timeTagFontSize * 1.82))
            .accessibilityHidden(true)
    }
}

private struct SubtitleEditorRowWarningPopover: View {
    let warningMessages: [String]
    let severity: SubtitleEditorRowWarningPresentation.Severity

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var accent: Color {
        severity == .critical
            ? editorInterfaceSettings.palette.destructiveAccent
            : editorInterfaceSettings.palette.clipEmphasisAccent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(appUILocalization.text(AppUIStrings.subtitleWarningTitle))
                    .font(.system(size: 14, weight: .bold))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(accent)
            }

            Text(SubtitleEditorRowWarningPresentation.numberedDetails(warningMessages))
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(
            width: SubtitleEditorRowWarningPresentation.popoverWidth,
            alignment: .leading
        )
        .background(editorInterfaceSettings.palette.popupBackground)
        .presentationBackground(editorInterfaceSettings.palette.popupBackground)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("popover.subtitle_warning")
    }
}

/// Owner-approved commercial-NLE UX candidate: segment context menu.
/// Long-press on a subtitle editor row surfaces split / add-marker / delete
/// in one place. Attached only to real subtitle rows (gaps keep their own
/// silence controls). No-op during text editing so it never contends with
/// the keyboard/selection.
struct SubtitleEditorRowContextMenuModifier: ViewModifier {
    @Environment(\.appUILocalization) private var appUILocalization
    let segment: SubtitleSegment
    let isEditingText: Bool
    // Owner P4: when a marker sits inside this segment the context menu also
    // offers a "Delete marker" entry alongside the flag's long-press dialog.
    let hasMarker: Bool
    let onContextAction: (SubtitleSegment, SubtitleEditorRowContextAction) -> Void

    func body(content: Content) -> some View {
        if segment.isGap || isEditingText {
            content
        } else {
            content.contextMenu {
                Button {
                    onContextAction(segment, .splitAtPlayhead)
                } label: {
                    Label(appUILocalization.text(AppUIStrings.segmentContextMenuSplitTitle), systemImage: "scissors")
                }
                Button {
                    onContextAction(segment, .addMarker)
                } label: {
                    Label(appUILocalization.text(AppUIStrings.segmentContextMenuAddMarkerTitle), systemImage: TimelineMarker.iconSystemName)
                }
                if hasMarker {
                    Button(role: .destructive) {
                        onContextAction(segment, .deleteMarker)
                    } label: {
                        Label(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle), systemImage: TimelineMarker.iconSystemName)
                    }
                }
                Divider()
                Button(role: .destructive) {
                    onContextAction(segment, .delete)
                } label: {
                    Label(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteTitle), systemImage: "trash")
                }
            }
        }
    }
}
