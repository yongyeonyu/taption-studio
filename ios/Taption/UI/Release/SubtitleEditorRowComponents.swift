import SwiftUI
import QuartzCore
import UIKit

struct SubtitleEditorTextTapRecognizerOverlay: UIViewRepresentable {
    var gestureKey: String
    var onSingleTap: () -> Void
    var onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            gestureKey: gestureKey,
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

        view.addGestureRecognizer(singleTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.gestureKey = gestureKey
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
    }

    final class Coordinator: NSObject {
        var gestureKey: String
        var onSingleTap: () -> Void
        var onDoubleTap: () -> Void

        init(
            gestureKey: String,
            onSingleTap: @escaping () -> Void,
            onDoubleTap: @escaping () -> Void
        ) {
            self.gestureKey = gestureKey
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            let timestamp = CACurrentMediaTime()
            if SharedDoubleTapLocationFilterStore.shared.shouldTreatTapAsDoubleTap(
                key: gestureKey,
                location: location,
                timestamp: timestamp
            ) {
                onDoubleTap()
                return
            }
            onSingleTap()
        }
    }
}

extension SubtitleEditorRowView {
    var subtitleRow: some View {
        HStack(alignment: .center, spacing: 16) {
            subtitleTimeTagButton
                .frame(width: timeTagColumnWidth, alignment: .leading)

            HStack(alignment: .center, spacing: 12) {
                if showsSpeakerIcon {
                    speakerIconLane
                        .frame(width: speakerIconLaneWidth, alignment: .center)
                }

                Group {
                    if forceTextFocus || isTextFocused {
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
                            accessibilityIdentifier: "field.subtitle_segment_text.\(segment.index)",
                            keyboardNavigationController: keyboardNavigationController,
                            keyboardNavigationMode: .subtitleEditor,
                            keyboardNavigationSegmentID: segment.id,
                            onReturnWithoutShift: {
                                isTextFocused = false
                            },
                            onMoveUp: {
                                keyboardNavigationController.onMoveUp?()
                            },
                            onMoveDown: {
                                keyboardNavigationController.onMoveDown?()
                            },
                            onTabPressed: onTabPressed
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
                            .accessibilityIdentifier("field.subtitle_segment_text.\(segment.index)")
                            .onChange(of: draftText) { _, newValue in
                                scheduleTextCommit(for: newValue)
                            }
                    } else {
                        ZStack(alignment: .leading) {
                            subtitleEditorDisplayText
                            .accessibilityIdentifier("label.subtitle_segment_text.\(segment.index)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .overlay {
                                SubtitleEditorTextTapRecognizerOverlay(
                                    gestureKey: "subtitle-editor-\(segment.id.uuidString)",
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

                            if isSelected {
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
                                    accessibilityIdentifier: "field.subtitle_segment_text.preload.\(segment.index)",
                                    keyboardNavigationController: keyboardNavigationController,
                                    keyboardNavigationMode: .subtitleEditor,
                                    keyboardNavigationSegmentID: segment.id,
                                    onReturnWithoutShift: {
                                        isTextFocused = false
                                    },
                                    onMoveUp: {
                                        keyboardNavigationController.onMoveUp?()
                                    },
                                    onMoveDown: {
                                        keyboardNavigationController.onMoveDown?()
                                    },
                                    onTabPressed: onTabPressed
                                )
                                .frame(width: 1, height: 1)
                                .opacity(0.001)
                                .allowsHitTesting(false)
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

            if let detail = segment.detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 13, weight: .regular, design: .default))
                    .foregroundStyle(isTimingOverlapping ? overlapAccent.opacity(0.86) : Color.white.opacity(0.62))
                    .lineLimit(1)
                    .frame(maxWidth: 120, alignment: .leading)
            }

            Spacer(minLength: 8)

            OutlineButton(
                title: AppUIStrings.silenceSegmentDeleteTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.subtitle_segment_delete.\(segment.index)",
                action: {
                    onDeleteRow(segment.id)
                }
            )
            .padding(.trailing, 2)
        }
    }

    var silenceRow: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .center, spacing: timeTagCellSpacing) {
                Button {
                    onSelectRow(segment.id)
                    onRequestTimeTagEdit(segment)
                } label: {
                    timeTagTextCell(startTimeTagText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
                .accessibilityIdentifier("button.subtitle_gap_start_select.\(segment.index)")

                Button {
                    onSelectRow(segment.id)
                    onRequestTimeTagEdit(segment)
                } label: {
                    HStack(alignment: .center, spacing: timeTagCellSpacing) {
                        timeTagDivider

                        timeTagTextCell(endTimeTagText)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
                .accessibilityIdentifier("button.subtitle_gap_end_select.\(segment.index)")
            }
            .overlay(timeTagPairFrameBorder)
            .frame(width: timeTagColumnWidth, alignment: .leading)

            Spacer(minLength: 8)

            OutlineButton(
                title: AppUIStrings.splitMenuTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.silence_segment_split.\(segment.index)",
                action: { onSplitSilenceSegment(segment) }
            )
            OutlineButton(
                title: silenceAddTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.silence_segment_add_row.\(segment.index)",
                action: { onAddSubtitleFromSilenceSegment(segment) }
            )
            OutlineButton(
                title: AppUIStrings.silenceSegmentDeleteTitle,
                isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                isCompact: true,
                accessibilityID: "button.silence_segment_delete.\(segment.index)",
                action: { onDeleteSilenceSegment(segment) }
            )
            .padding(.trailing, 2)
        }
    }

    var subtitleTimeTagButton: some View {
        Button {
            onSelectRow(segment.id)
            onRequestTimeTagEdit(segment)
        } label: {
            timeTagPairView(startText: startTimeTagText, endText: endTimeTagText)
                .frame(width: timeTagColumnWidth, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)
        .accessibilityIdentifier("button.subtitle_segment_select.\(segment.index)")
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
                        onSelectRow(segment.id)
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
        SubtitleLineDisplayPolicy.displayLines(
            for: draftText,
            maxLines: SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
        ).count
    }

    var subtitleEditorDisplayText: some View {
        let displayLines = SubtitleLineDisplayPolicy.displayLines(
            for: draftText,
            maxLines: SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
        )
        return VStack(alignment: .leading, spacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing) {
            ForEach(Array(displayLines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .foregroundStyle(subtitleTextColor)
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
        if segment.isGap {
            return EditorTextScaleMetrics.editorSingleLineRowHeight(for: editorInterfaceSettings)
        }
        return SubtitleEditorPanelLayoutMetrics.rowHeight(
            forDisplayedLineCount: displayedLineCount,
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
        return segment.index.isMultiple(of: 2) ? Color.clear : editorInterfaceSettings.palette.rowAlternateFill
    }

    var rowPrimaryColor: Color {
        color(for: SubtitleEditorRowColorPolicy.primaryContentRole(isTimingOverlapping: isTimingOverlapping))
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

    var overlapAccent: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.27, blue: 0.23)
    }

    var unsavedTimingAccent: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentSecondary
            : Color(red: 1.0, green: 0.10, blue: 0.78)
    }

    var unsavedTextAccent: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentWarning
            : Color(red: 1.0, green: 0.93, blue: 0.0)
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
        8
    }

    var timeTagDividerWidth: CGFloat {
        0.8
    }

    var timeTagCellWidth: CGFloat {
        max(46, (timeTagColumnWidth - timeTagCellSpacing - timeTagDividerWidth) / 2)
    }

    func timeTagTextCell(_ text: String) -> some View {
        Text(text)
            .font(.system(size: timeTagFontSize, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(timeTagColor)
            .frame(width: timeTagCellWidth, alignment: .leading)
            .lineLimit(1)
    }

    func timeTagPairView(startText: String, endText: String) -> some View {
        HStack(alignment: .center, spacing: timeTagCellSpacing) {
            timeTagTextCell(startText)
            timeTagDivider
            timeTagTextCell(endText)
        }
        .overlay(timeTagPairFrameBorder)
    }

    var timeTagFontSize: CGFloat {
        EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings)
    }

    var timeTagColumnWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: timeTagFontSize,
            hidesCentiseconds: shouldHideTimeTagCentiseconds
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

    var startTimeTagText: String {
        SubtitleTimeEditing.displayString(
            for: segment.start,
            includesCentiseconds: !shouldHideTimeTagCentiseconds
        )
    }

    var endTimeTagText: String {
        SubtitleTimeEditing.displayString(
            for: segment.end,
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
