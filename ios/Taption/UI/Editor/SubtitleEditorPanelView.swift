import SwiftUI
import QuartzCore
import UIKit

struct SubtitleEditorPanelView: View {
    let subtitles: [SubtitleSegment]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let navigationFocusFrame: Int?
    let overlappingSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsSpeakerIcon: Bool
    let onSelectSubtitle: (UUID) -> Void
    let onAssignNextSpeaker: (UUID, Int?, Int?) -> Void
    let onEditText: (UUID, String) -> Void
    let onEditTiming: (UUID, String, String) -> Void
    let onRequestTimeTagEdit: (SubtitleSegment) -> Void
    let onAddRow: () -> Void
    let onDeleteRow: (UUID) -> Void
    let onDeleteSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegment: (SubtitleSegment) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let focusedSubtitleEditorID: UUID?
    let allowsActiveAutoScroll: Bool
    let scrollFollowSource: SubtitleEditorScrollFollowSource
    let keyboardNavigationController: EditorTextInputNavigationController
    let editorLayoutForScrollbarResize: EditorPadLandscapeLayout?
    let onEditorLayoutResizePreferenceChanged: (EditorWidgetLayoutPreference) -> Void
    let onBeginTextEditing: (UUID) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void
    @State private var scrollOffsetY: CGFloat = 0
    @State private var scrollViewportHeight: CGFloat = 0
    @State private var scrollPosition = ScrollPosition(idType: UUID.self)
    @State private var scrollDriver = SubtitleEditorScrollDriver()
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        BorderPanel(title: AppUIStrings.subtitleEditorPanelTitle, showsTitle: false, drawsBorder: false) {
            VStack(spacing: 0) {
                Group {
                    if subtitles.isEmpty {
                        Text(AppUIStrings.emptySubtitlesMessage)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 0) {
                            ScrollViewReader { proxy in
                                GeometryReader { geometry in
                                    ZStack(alignment: .trailing) {
                                        ScrollView(.vertical, showsIndicators: false) {
                                            GeometryReader { offsetProxy in
                                                Color.clear.preference(
                                                    key: SubtitleEditorScrollOffsetPreferenceKey.self,
                                                    value: offsetProxy.frame(
                                                        in: .named(SubtitleEditorScrollCoordinateSpace.name)
                                                    ).minY
                                                )
                                            }
                                            .frame(height: 0)

                                            LazyVStack(alignment: .leading, spacing: 0) {
                                                ForEach(subtitles) { segment in
                                                    let isActive = segment.id == activeSubtitleID || segment.id == selectedSubtitleID
                                                    let isSelected = segment.id == selectedSubtitleID
                                                    let isOverlapping = overlappingSubtitleIDs.contains(segment.id)
                                                    SubtitleEditorRowView(
                                                        segment: segment,
                                                        isActive: isActive,
                                                        isSelected: isSelected,
                                                        isTimingOverlapping: isOverlapping,
                                                        hasUnsavedTimingChange: unsavedSubtitleChanges.hasTimingHighlight(for: segment.id),
                                                        hasUnsavedTextChange: unsavedSubtitleChanges.hasTextChange(for: segment.id),
                                                        subtitleStyleSettings: subtitleStyleSettings,
                                                        isPremiumActive: isPremiumActive,
                                                        showsSpeakerIcon: showsSpeakerIcon,
                                                        onSelectRow: onSelectSubtitle,
                                                        onAssignNextSpeaker: onAssignNextSpeaker,
                                                        onEditText: onEditText,
                                                        onEditTiming: onEditTiming,
                                                        onRequestTimeTagEdit: onRequestTimeTagEdit,
                                                        onDeleteRow: onDeleteRow,
                                                        onDeleteSilenceSegment: onDeleteSilenceSegment,
                                                        onSplitSilenceSegment: onSplitSilenceSegment,
                                                        onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                                                        forceTextFocus: segment.id == focusedSubtitleEditorID,
                                                        keyboardNavigationController: keyboardNavigationController,
                                                        onBeginTextEditing: onBeginTextEditing,
                                                        onTextFocusChanged: onTextFocusChanged
                                                    )
                                                    .id(segment.id)
                                                }
                                            }
                                        }
                                        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows)
                                        .scrollTargetLayout()
                                        .accessibilityIdentifier("list.subtitle_segments")
                                        .coordinateSpace(name: SubtitleEditorScrollCoordinateSpace.name)
                                        .scrollIndicators(.hidden)
                                        .scrollPosition($scrollPosition)
                                        .background(
                                            SubtitleEditorScrollViewResolver(
                                                scrollDriver: scrollDriver,
                                                onScrollOffsetChanged: { offsetY in
                                                    let resolvedOffsetY = max(0, offsetY)
                                                    guard abs(scrollOffsetY - resolvedOffsetY) > 0.5 else {
                                                        return
                                                    }
                                                    scrollOffsetY = resolvedOffsetY
                                                }
                                            )
                                        )
                                        .onPreferenceChange(SubtitleEditorScrollOffsetPreferenceKey.self) { value in
                                            let resolvedOffsetY = max(0, -value)
                                            guard abs(scrollOffsetY - resolvedOffsetY) > 0.5 else {
                                                return
                                            }
                                            scrollOffsetY = resolvedOffsetY
                                        }
                                        .onAppear {
                                            scrollViewportHeight = geometry.size.height
                                            scrollToSelectionOrActive(animated: false)
                                        }
                                        .onChange(of: geometry.size.height) { _, height in
                                            scrollViewportHeight = height
                                        }
                                        .onChange(of: selectedSubtitleID) { _, newValue in
                                            guard let newValue else { return }
                                            scrollTo(
                                                id: newValue,
                                                animated: SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                                                    source: scrollFollowSource
                                                )
                                            )
                                        }
                                        .onChange(of: navigationFocusFrame) { _, _ in
                                            guard SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                                                selectedSubtitleID: selectedSubtitleID,
                                                activeSubtitleID: activeSubtitleID,
                                                isManualScrollActive: scrollDriver.isManualScrollActive,
                                                source: scrollFollowSource
                                            ) else {
                                                return
                                            }
                                            scrollToSelectionOrActive(animated: false)
                                        }
                                        .onChange(of: activeSubtitleID) { previousValue, newValue in
                                            guard selectedSubtitleID == nil else {
                                                return
                                            }
                                            guard !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            guard SubtitleListAutoHighlight.shouldAutoScroll(
                                                previousActiveID: previousValue,
                                                nextActiveID: newValue,
                                                allowsFollow: allowsActiveAutoScroll
                                            ), let newValue else {
                                                return
                                            }
                                            scrollTo(id: newValue, animated: true)
                                        }
                                        .onChange(of: allowsActiveAutoScroll) { _, allowsFollow in
                                            guard selectedSubtitleID == nil else {
                                                return
                                            }
                                            guard !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            guard SubtitleListAutoHighlight.shouldAutoScroll(
                                                previousActiveID: nil,
                                                nextActiveID: activeSubtitleID,
                                                allowsFollow: allowsFollow
                                            ), let activeSubtitleID else {
                                                return
                                            }
                                            scrollTo(id: activeSubtitleID, animated: true)
                                        }
                                        .onChange(of: subtitles.map(\.id)) { _, _ in
                                            guard !scrollDriver.isManualScrollActive else {
                                                return
                                            }
                                            scrollToSelectionOrActive(animated: false)
                                        }

                                        SubtitleEditorScrollbarView(
                                            contentHeight: SubtitleEditorPanelLayoutMetrics.contentHeight(
                                                for: subtitles,
                                                settings: editorInterfaceSettings
                                            ),
                                            viewportHeight: geometry.size.height,
                                            contentOffsetY: scrollOffsetY,
                                            scrollDriver: scrollDriver,
                                            onScrollRequest: { targetOffsetY in
                                                scrollToContentOffset(targetOffsetY, proxy: proxy)
                                            }
                                        )
                                        .frame(
                                            width: SubtitleEditorPanelLayoutMetrics.scrollbarHitWidth,
                                            height: geometry.size.height
                                        )
                                        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.scrollbarTrailingInset)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.subtitle_editor")
    }

    private func scrollToSelectionOrActive(animated: Bool) {
        guard let targetID = selectedSubtitleID ?? activeSubtitleID else {
            return
        }
        scrollTo(id: targetID, animated: animated)
    }

    private func scrollTo(id: UUID, animated: Bool) {
        if animated {
            withAnimation(.easeOut(duration: 0.14)) {
                scrollPosition = ScrollPosition(id: id, anchor: .center)
            }
        } else {
            var transaction = Transaction()
            transaction.animation = nil
            withTransaction(transaction) {
                scrollPosition = ScrollPosition(id: id, anchor: .center)
            }
        }
    }

    private func scrollToContentOffset(_ targetOffsetY: CGFloat, proxy: ScrollViewProxy) {
        let scaledMaximumOffsetY = max(
            0,
            SubtitleEditorPanelLayoutMetrics.contentHeight(
                for: subtitles,
                settings: editorInterfaceSettings
            ) - scrollViewportHeight
        )
        let clampedTarget = min(max(0, targetOffsetY), scaledMaximumOffsetY)
        scrollOffsetY = clampedTarget
        if let rowID = scrollTargetRowID(for: clampedTarget) {
            var rowTransaction = Transaction()
            rowTransaction.animation = nil
            withTransaction(rowTransaction) {
                proxy.scrollTo(rowID, anchor: .top)
            }
        }
        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            scrollPosition = ScrollPosition(idType: UUID.self, y: clampedTarget)
        }
        _ = scrollDriver.scrollTo(y: clampedTarget)
    }

    private func scrollTargetRowID(for targetOffsetY: CGFloat) -> UUID? {
        guard !subtitles.isEmpty else {
            return nil
        }

        var runningOffsetY: CGFloat = 0
        for segment in subtitles {
            let rowHeight = SubtitleEditorPanelLayoutMetrics.rowHeight(
                for: segment,
                settings: editorInterfaceSettings
            )
            if targetOffsetY <= runningOffsetY + rowHeight {
                return segment.id
            }
            runningOffsetY += rowHeight
        }

        return subtitles.last?.id
    }



}

private struct SubtitleEditorRowView: View {
    let segment: SubtitleSegment
    let isActive: Bool
    let isSelected: Bool
    let isTimingOverlapping: Bool
    let hasUnsavedTimingChange: Bool
    let hasUnsavedTextChange: Bool
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsSpeakerIcon: Bool
    let onSelectRow: (UUID) -> Void
    let onAssignNextSpeaker: (UUID, Int?, Int?) -> Void
    let onEditText: (UUID, String) -> Void
    let onEditTiming: (UUID, String, String) -> Void
    let onRequestTimeTagEdit: (SubtitleSegment) -> Void
    let onDeleteRow: (UUID) -> Void
    let onDeleteSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegment: (SubtitleSegment) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let forceTextFocus: Bool
    let keyboardNavigationController: EditorTextInputNavigationController
    let onBeginTextEditing: (UUID) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void

    @State private var draftText: String
    @State private var isTextFocused = false
    @State private var pendingTextCommitTask: Task<Void, Never>?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    private let textCommitDebounceNanoseconds: UInt64 = 180_000_000

    init(
        segment: SubtitleSegment,
        isActive: Bool,
        isSelected: Bool,
        isTimingOverlapping: Bool,
        hasUnsavedTimingChange: Bool,
        hasUnsavedTextChange: Bool,
        subtitleStyleSettings: SubtitleStyleSettings,
        isPremiumActive: Bool,
        showsSpeakerIcon: Bool,
        onSelectRow: @escaping (UUID) -> Void,
        onAssignNextSpeaker: @escaping (UUID, Int?, Int?) -> Void,
        onEditText: @escaping (UUID, String) -> Void,
        onEditTiming: @escaping (UUID, String, String) -> Void,
        onRequestTimeTagEdit: @escaping (SubtitleSegment) -> Void,
        onDeleteRow: @escaping (UUID) -> Void,
        onDeleteSilenceSegment: @escaping (SubtitleSegment) -> Void,
        onSplitSilenceSegment: @escaping (SubtitleSegment) -> Void,
        onAddSubtitleFromSilenceSegment: @escaping (SubtitleSegment) -> Void,
        forceTextFocus: Bool,
        keyboardNavigationController: EditorTextInputNavigationController,
        onBeginTextEditing: @escaping (UUID) -> Void,
        onTextFocusChanged: @escaping (UUID, Bool) -> Void
    ) {
        self.segment = segment
        self.isActive = isActive
        self.isSelected = isSelected
        self.isTimingOverlapping = isTimingOverlapping
        self.hasUnsavedTimingChange = hasUnsavedTimingChange
        self.hasUnsavedTextChange = hasUnsavedTextChange
        self.subtitleStyleSettings = subtitleStyleSettings
        self.isPremiumActive = isPremiumActive
        self.showsSpeakerIcon = showsSpeakerIcon
        self.onSelectRow = onSelectRow
        self.onAssignNextSpeaker = onAssignNextSpeaker
        self.onEditText = onEditText
        self.onEditTiming = onEditTiming
        self.onRequestTimeTagEdit = onRequestTimeTagEdit
        self.onDeleteRow = onDeleteRow
        self.onDeleteSilenceSegment = onDeleteSilenceSegment
        self.onSplitSilenceSegment = onSplitSilenceSegment
        self.onAddSubtitleFromSilenceSegment = onAddSubtitleFromSilenceSegment
        self.forceTextFocus = forceTextFocus
        self.keyboardNavigationController = keyboardNavigationController
        self.onBeginTextEditing = onBeginTextEditing
        self.onTextFocusChanged = onTextFocusChanged
        _draftText = State(initialValue: segment.text)
    }

    var body: some View {
        Group {
            if segment.isGap {
                silenceRow
            } else {
                subtitleRow
            }
        }
        .frame(height: rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            rowBackground
                .contentShape(Rectangle())
                .onTapGesture {
                    selectRowIfDisplayMode()
                }
        )
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                applyTapIntent(
                    SubtitleEditorTapGesturePolicy.intent(
                        target: .rowChrome,
                        tapCount: 2,
                        isGap: segment.isGap,
                        isTextEditing: isEditingText
                    )
                )
            }
        )
        .background {
            if selectionChromeRole == .selected {
                RoundedRectangle(cornerRadius: 0)
                    .fill(editorInterfaceSettings.palette.rowSelectionFill)
                    .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
            }
        }
        .overlay {
            if selectionChromeRole == .overlapDimmed || selectionChromeRole == .overlapSelected {
                RoundedRectangle(cornerRadius: 0)
                    .stroke(
                        overlapAccent.opacity(selectionChromeRole == .overlapSelected ? 1.0 : 0.5),
                        lineWidth: 2
                    )
                    .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
            } else if selectionChromeRole == .selected {
                RoundedRectangle(cornerRadius: 0)
                    .stroke(Color.cyan.opacity(0.95), lineWidth: 2)
                    .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
            }
        }
        .padding(.leading, SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding)
        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding)
        .accessibilityIdentifier("row.subtitle_segment.\(segment.index)")
        .accessibilityValue(
            SubtitleListAutoHighlight.rowAccessibilityValue(
                isActive: isActive,
                isOverlapping: isTimingOverlapping
            )
        )
        .onDisappear {
            flushPendingTextCommit()
            if isTextFocused {
                onTextFocusChanged(segment.id, false)
            }
        }
        .onChange(of: isTextFocused) { _, focused in
            guard !segment.isGap else { return }
            if !focused {
                flushPendingTextCommit()
            }
            if focused {
                onSelectRow(segment.id)
            }
            onTextFocusChanged(segment.id, focused)
        }
        .onChange(of: forceTextFocus) { _, shouldFocus in
            guard !segment.isGap else { return }
            if shouldFocus {
                requestTextFocus()
            } else if isTextFocused,
                      !keyboardNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segment.id) {
                isTextFocused = false
            }
        }
        .onAppear {
            guard forceTextFocus, !segment.isGap else { return }
            requestTextFocus()
        }
        .onChange(of: segment.text) { _, newValue in
            if draftText != newValue {
                draftText = newValue
            }
        }
    }

    private func requestTextFocus() {
        DispatchQueue.main.async {
            isTextFocused = true
        }
    }

    private func scheduleTextCommit(for newValue: String) {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: textCommitDebounceNanoseconds)
            guard !Task.isCancelled, draftText == newValue else { return }
            pendingTextCommitTask = nil
            onEditText(segment.id, newValue)
        }
    }

    private func flushPendingTextCommit() {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = nil
        onEditText(segment.id, draftText)
    }

    private var isEditingText: Bool {
        forceTextFocus || isTextFocused
    }

    private var rowHeight: CGFloat {
        if segment.isGap {
            return EditorTextScaleMetrics.editorSingleLineRowHeight(for: editorInterfaceSettings)
        }
        return SubtitleEditorPanelLayoutMetrics.rowHeight(
            forDisplayedLineCount: displayedLineCount,
            settings: editorInterfaceSettings
        )
    }

    private func selectRowIfDisplayMode() {
        applyTapIntent(
            SubtitleEditorTapGesturePolicy.intent(
                target: .rowChrome,
                tapCount: 1,
                isGap: segment.isGap,
                isTextEditing: isEditingText
            )
        )
    }

    private func handleSubtitleTextTap(count: Int) {
        applyTapIntent(
            SubtitleEditorTapGesturePolicy.intent(
                target: .subtitleText,
                tapCount: count,
                isGap: segment.isGap,
                isTextEditing: isEditingText
            )
        )
    }

    private func applyTapIntent(_ intent: SubtitleEditorTapIntent) {
        switch intent {
        case .none:
            return
        case .select:
            onSelectRow(segment.id)
        case .beginTextEditing:
            onBeginTextEditing(segment.id)
        }
    }

    private var subtitleRow: some View {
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
                            }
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
                        subtitleEditorDisplayText
                        .accessibilityIdentifier("label.subtitle_segment_text.\(segment.index)")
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

    private var subtitleTimeTagButton: some View {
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

    private var speakerIconLane: some View {
        VStack(alignment: .center, spacing: 1) {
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

    private var currentSpeakerAssignments: [String?] {
        segment.resolvedSpeakerLineAssignments(lineCount: displayedLineCount)
    }

    private var displayedLineCount: Int {
        SubtitleLineDisplayPolicy.displayLines(
            for: draftText,
            maxLines: SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
        ).count
    }

    private var subtitleEditorDisplayText: some View {
        let displayLines = SubtitleLineDisplayPolicy.displayLines(
            for: draftText,
            maxLines: SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
        )
        return VStack(alignment: .leading, spacing: 1) {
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

    private var silenceRow: some View {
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
                isCompact: true,
                accessibilityID: "button.silence_segment_split.\(segment.index)",
                action: { onSplitSilenceSegment(segment) }
            )
            OutlineButton(
                title: silenceAddTitle,
                isCompact: true,
                accessibilityID: "button.silence_segment_add_row.\(segment.index)",
                action: { onAddSubtitleFromSilenceSegment(segment) }
            )
            OutlineButton(
                title: AppUIStrings.silenceSegmentDeleteTitle,
                isEnabled: true,
                isCompact: true,
                accessibilityID: "button.silence_segment_delete.\(segment.index)",
                action: { onDeleteSilenceSegment(segment) }
            )
            .padding(.trailing, 2)
        }
    }

    private var rowBackground: Color {
        if segment.isGap {
            return editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.72)
        }
        if isTimingOverlapping {
            return overlapAccent.opacity(0.10)
        }
        return segment.index.isMultiple(of: 2) ? Color.clear : editorInterfaceSettings.palette.rowAlternateFill
    }

    private var rowPrimaryColor: Color {
        color(for: SubtitleEditorRowColorPolicy.primaryContentRole(isTimingOverlapping: isTimingOverlapping))
    }

    private var timeTagColor: Color {
        color(
            for: SubtitleEditorRowColorPolicy.timeTagRole(
                isTimingOverlapping: isTimingOverlapping,
                hasUnsavedTimingChange: hasUnsavedTimingChange,
                isGap: segment.isGap
            )
        )
    }

    private var subtitleTextColor: Color {
        color(
            for: SubtitleEditorRowColorPolicy.subtitleTextRole(
                isTimingOverlapping: isTimingOverlapping,
                hasUnsavedTextChange: hasUnsavedTextChange,
                hasRecognizedVoiceInputText: VoiceInputPlaceholderPolicy.isRecognizedTranscript(segment)
            )
        )
    }

    private var overlapAccent: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.27, blue: 0.23)
    }

    private var unsavedTimingAccent: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentSecondary
            : Color(red: 1.0, green: 0.10, blue: 0.78)
    }

    private var unsavedTextAccent: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentWarning
            : Color(red: 1.0, green: 0.93, blue: 0.0)
    }

    private var selectionChromeRole: SubtitleEditorRowSelectionChromeRole {
        SubtitleEditorRowColorPolicy.selectionChromeRole(
            isActive: isActive,
            isSelected: isSelected,
            isTimingOverlapping: isTimingOverlapping
        )
    }

    private func color(for role: SubtitleEditorRowTextRole) -> Color {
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

    private var silenceAddTitle: String {
        horizontalSizeClass == .compact ? AppUIStrings.addSilenceSubtitleTitle : AppUIStrings.addRowMenuTitle
    }

    private var timeTagPairFrameBorder: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .stroke(editorInterfaceSettings.palette.border.opacity(0.5), lineWidth: 0.8)
    }

    private var timeTagCellSpacing: CGFloat {
        8
    }

    private var timeTagDividerWidth: CGFloat {
        0.8
    }

    private var timeTagCellWidth: CGFloat {
        max(46, (timeTagColumnWidth - timeTagCellSpacing - timeTagDividerWidth) / 2)
    }

    private func timeTagTextCell(_ text: String) -> some View {
        Text(text)
            .font(.system(size: timeTagFontSize, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(timeTagColor)
            .frame(width: timeTagCellWidth, alignment: .leading)
            .lineLimit(1)
    }

    private func timeTagPairView(startText: String, endText: String) -> some View {
        HStack(alignment: .center, spacing: timeTagCellSpacing) {
            timeTagTextCell(startText)
            timeTagDivider
            timeTagTextCell(endText)
        }
        .overlay(timeTagPairFrameBorder)
    }

    private var timeTagFontSize: CGFloat {
        EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings)
    }

    private var timeTagColumnWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: timeTagFontSize,
            hidesCentiseconds: shouldHideTimeTagCentiseconds
        )
    }

    private var speakerIconLaneWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.speakerIconLaneWidth(fontSize: timeTagFontSize)
    }

    private var speakerIconWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.speakerIconWidth(fontSize: timeTagFontSize)
    }

    private var subtitleDisplayLineHeight: CGFloat {
        SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: timeTagFontSize)
    }

    private var shouldHideTimeTagCentiseconds: Bool {
        editorInterfaceSettings.textSizeStep >= 3
    }

    private var startTimeTagText: String {
        SubtitleTimeEditing.displayString(
            for: segment.start,
            includesCentiseconds: !shouldHideTimeTagCentiseconds
        )
    }

    private var endTimeTagText: String {
        SubtitleTimeEditing.displayString(
            for: segment.end,
            includesCentiseconds: !shouldHideTimeTagCentiseconds
        )
    }

    private var timeTagDivider: some View {
        Rectangle()
            .fill(editorInterfaceSettings.palette.mutedText.opacity(0.50))
            .frame(width: timeTagDividerWidth, height: max(22, timeTagFontSize * 1.82))
            .accessibilityHidden(true)
    }
}

private struct SubtitleEditorTextTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: () -> Void
    var onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSingleTap: onSingleTap, onDoubleTap: onDoubleTap)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2

        // 삭제 금지: 딜레이 없는 즉시 자막 선택을 위해 require(toFail:)을 사용하지 않음
        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
    }

    final class Coordinator: NSObject {
        var onSingleTap: () -> Void
        var onDoubleTap: () -> Void
        private var doubleTapFilter = DoubleTapLocationFilter()

        init(onSingleTap: @escaping () -> Void, onDoubleTap: @escaping () -> Void) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            doubleTapFilter.recordSingleTap(at: location, timestamp: CACurrentMediaTime())
            onSingleTap()
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            guard doubleTapFilter.shouldAcceptDoubleTap(
                at: location,
                timestamp: CACurrentMediaTime()
            ) else {
                return
            }
            // 삭제 금지: 편집 더블탭은 같은 위치 재탭일 때만 허용한다.
            onDoubleTap()
        }
    }
}

private enum SubtitleEditorScrollCoordinateSpace {
    static let name = "subtitle-editor-scroll"
}

private struct SubtitleEditorScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct SubtitleEditorScrollbarView: UIViewRepresentable {
    let contentHeight: CGFloat
    let viewportHeight: CGFloat
    let contentOffsetY: CGFloat
    let scrollDriver: SubtitleEditorScrollDriver
    let onScrollRequest: (CGFloat) -> Void

    func makeUIView(context: Context) -> ScrollbarTouchView {
        let view = ScrollbarTouchView()
        view.onScrollRequest = onScrollRequest
        view.scrollDriver = scrollDriver
        return view
    }

    func updateUIView(_ uiView: ScrollbarTouchView, context: Context) {
        uiView.contentHeight = contentHeight
        uiView.viewportHeight = viewportHeight
        uiView.contentOffsetY = contentOffsetY
        uiView.onScrollRequest = onScrollRequest
        uiView.scrollDriver = scrollDriver
        uiView.updateScrollbarAppearance()
    }

    final class ScrollbarTouchView: UIView {
        var contentHeight: CGFloat = 0
        var viewportHeight: CGFloat = 0
        var contentOffsetY: CGFloat = 0
        var onScrollRequest: ((CGFloat) -> Void)?
        var scrollDriver: SubtitleEditorScrollDriver? {
            didSet {
                scrollDriver?.onScrollOffsetChangedForScrollbar = { [weak self] offsetY in
                    guard let self else { return }
                    self.contentOffsetY = offsetY
                    self.updateScrollbarAppearance()
                }
            }
        }

        private let trackView = UIView()
        private let thumbView = UIView()
        private var activeThumbGrabOffsetY: CGFloat?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = true
            accessibilityIdentifier = "scrollbar.subtitle_editor"
            accessibilityLabel = "Subtitle editor scrollbar"
            accessibilityTraits = .adjustable
            backgroundColor = .clear
            clipsToBounds = false
            isMultipleTouchEnabled = false

            trackView.isUserInteractionEnabled = false
            trackView.backgroundColor = UIColor(
                red: 17 / 255,
                green: 24 / 255,
                blue: 28 / 255,
                alpha: SubtitleEditorPanelLayoutMetrics.scrollbarTrackOpacity
            )
            trackView.layer.cornerRadius = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth / 2
            trackView.layer.cornerCurve = .continuous
            addSubview(trackView)

            thumbView.isUserInteractionEnabled = false
            thumbView.backgroundColor = UIColor(
                red: 0 / 255,
                green: 200 / 255,
                blue: 255 / 255,
                alpha: 0.98
            )
            thumbView.layer.cornerRadius = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth / 2
            thumbView.layer.cornerCurve = .continuous
            addSubview(thumbView)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            let touchCaptureWidth: CGFloat = 16
            return point.x >= bounds.width - touchCaptureWidth && point.y >= 0 && point.y <= bounds.height
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            updateScrollbarAppearance()
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            scrollDriver?.isScrollbarDragging = true
            beginTrackingTouches(touches)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            handleTouches(touches)
            activeThumbGrabOffsetY = nil
            scrollDriver?.isScrollbarDragging = false
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            activeThumbGrabOffsetY = nil
            scrollDriver?.isScrollbarDragging = false
        }

        override func accessibilityIncrement() {
            let step = max(1, effectiveMaximumContentOffset * 0.1)
            onScrollRequest?(min(effectiveMaximumContentOffset, contentOffsetY + step))
        }

        override func accessibilityDecrement() {
            let step = max(1, effectiveMaximumContentOffset * 0.1)
            onScrollRequest?(max(0, contentOffsetY - step))
        }

        func updateScrollbarAppearance() {
            let height = effectiveViewportHeight
            let metrics = SubtitleEditorScrollbarMetrics.resolve(
                contentHeight: contentHeight,
                viewportHeight: height,
                contentOffsetY: contentOffsetY
            )
            let trackWidth = SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth
            let trackX = max(0, bounds.width - trackWidth)
            trackView.frame = CGRect(x: trackX, y: 0, width: trackWidth, height: bounds.height)
            thumbView.frame = CGRect(
                x: trackX,
                y: metrics.thumbOffsetY,
                width: trackWidth,
                height: metrics.thumbHeight
            )

            let progress = effectiveMaximumContentOffset > 0
                ? min(max(0, contentOffsetY / effectiveMaximumContentOffset), 1)
                : 0
            accessibilityValue = "\(Int(progress * 100)) percent"
        }

        private var effectiveViewportHeight: CGFloat {
            max(1, max(viewportHeight, bounds.height))
        }

        private var effectiveMaximumContentOffset: CGFloat {
            max(0, contentHeight - effectiveViewportHeight)
        }

        private func handleTouches(_ touches: Set<UITouch>) {
            guard let touch = touches.first else {
                return
            }
            let location = touch.location(in: self)
            let metrics = SubtitleEditorScrollbarMetrics.resolve(
                contentHeight: contentHeight,
                viewportHeight: effectiveViewportHeight,
                contentOffsetY: contentOffsetY
            )
            let locationY = location.y
            let thumbGrabOffsetY = activeThumbGrabOffsetY ?? (metrics.thumbHeight / 2)
            let targetOffsetY = SubtitleEditorScrollbarMetrics.contentOffset(
                forThumbOffsetY: locationY - thumbGrabOffsetY,
                contentHeight: contentHeight,
                viewportHeight: effectiveViewportHeight
            )
            onScrollRequest?(targetOffsetY)
        }

        private func beginTrackingTouches(_ touches: Set<UITouch>) {
            guard let touch = touches.first else {
                return
            }
            let location = touch.location(in: self)
            if thumbView.frame.contains(location) {
                activeThumbGrabOffsetY = location.y - thumbView.frame.minY
            } else {
                activeThumbGrabOffsetY = nil
            }
            handleTouches(touches)
        }
    }
}

private final class SubtitleEditorScrollDriver {
    weak var scrollView: UIScrollView?
    private var contentOffsetObservation: NSKeyValueObservation?
    private var onScrollOffsetChanged: ((CGFloat) -> Void)?
    var onScrollOffsetChangedForScrollbar: ((CGFloat) -> Void)?
    var isScrollbarDragging: Bool = false

    var isManualScrollActive: Bool {
        if isScrollbarDragging { return true }
        guard let scrollView else { return false }
        return scrollView.isDragging || scrollView.isTracking || scrollView.isDecelerating
    }

    deinit {
        contentOffsetObservation?.invalidate()
    }

    func attach(scrollView: UIScrollView) {
        guard self.scrollView !== scrollView else {
            notifyCurrentContentOffset()
            return
        }
        contentOffsetObservation?.invalidate()
        self.scrollView = scrollView
        contentOffsetObservation = scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scrollView, _ in
            self?.notifyScrollOffset(max(0, scrollView.contentOffset.y))
        }
    }

    @discardableResult
    func scrollTo(y: CGFloat) -> Bool {
        guard let scrollView else {
            return false
        }
        let maximumOffsetY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let clampedTargetY = min(max(0, y), maximumOffsetY)
        scrollView.setContentOffset(CGPoint(x: 0, y: clampedTargetY), animated: false)
        return true
    }

    func setOnScrollOffsetChanged(_ handler: @escaping (CGFloat) -> Void) {
        onScrollOffsetChanged = handler
        notifyCurrentContentOffset()
    }

    private func notifyCurrentContentOffset() {
        guard let scrollView else {
            return
        }
        notifyScrollOffset(max(0, scrollView.contentOffset.y))
    }

    private func notifyScrollOffset(_ offsetY: CGFloat) {
        let notify: () -> Void = { [weak self] in
            self?.onScrollOffsetChanged?(offsetY)
            self?.onScrollOffsetChangedForScrollbar?(offsetY)
        }
        if Thread.isMainThread {
            notify()
        } else {
            DispatchQueue.main.async(execute: notify)
        }
    }
}

private struct SubtitleEditorScrollViewResolver: UIViewRepresentable {
    let scrollDriver: SubtitleEditorScrollDriver
    let onScrollOffsetChanged: (CGFloat) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = ResolverView(frame: .zero)
        scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
        view.isUserInteractionEnabled = false
        view.onResolveScrollView = { scrollView in
            scrollDriver.attach(scrollView: scrollView)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let resolverView = uiView as? ResolverView else {
            return
        }
        scrollDriver.setOnScrollOffsetChanged(onScrollOffsetChanged)
        resolverView.onResolveScrollView = { scrollView in
            scrollDriver.attach(scrollView: scrollView)
        }
        resolverView.resolveIfNeeded()
    }

    private final class ResolverView: UIView {
        var onResolveScrollView: ((UIScrollView) -> Void)?

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            resolveIfNeeded()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolveIfNeeded()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            resolveIfNeeded()
        }

        func resolveIfNeeded() {
            var currentView: UIView? = self
            while let candidate = currentView {
                if let scrollView = candidate as? UIScrollView,
                   isUsableSubtitleListScrollView(scrollView) {
                    onResolveScrollView?(scrollView)
                    return
                }
                if let scrollView = nearestUsableScrollView(in: candidate) {
                    onResolveScrollView?(scrollView)
                    return
                }
                currentView = candidate.superview
            }
        }

        private func nearestUsableScrollView(in root: UIView) -> UIScrollView? {
            var best: (scrollView: UIScrollView, score: CGFloat)?

            func visit(_ view: UIView, depth: Int) {
                if let scrollView = view as? UIScrollView,
                   isUsableSubtitleListScrollView(scrollView) {
                    let area = max(0, scrollView.bounds.width) * max(0, scrollView.bounds.height)
                    let score = area - CGFloat(depth) * 1_000
                    if best == nil || score > best!.score {
                        best = (scrollView, score)
                    }
                }
                for subview in view.subviews {
                    visit(subview, depth: depth + 1)
                }
            }

            visit(root, depth: 0)
            return best?.scrollView
        }

        private func isUsableSubtitleListScrollView(_ scrollView: UIScrollView) -> Bool {
            guard !(scrollView is UITextView) else { return false }
            return scrollView.bounds.height >= 20
        }
    }
}
