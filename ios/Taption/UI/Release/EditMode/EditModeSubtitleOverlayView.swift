import SwiftUI
import UIKit

/// Owner 2026-07-29, **second pass** (device build 667). The morning build made
/// this overlay view-only; the owner reversed that after seeing it on device:
///
/// > "자막 프롬프트는 로그처럼 텍스트만 나오게 해줘. 배경이나 이런거
/// >  필요없어. 마치 vscode같은 코드편집기처럼 텍스트가 보이고 이 텍스트도
/// >  선택되서 편집되게 하는거야."
///
/// So: **no card, no border, no fill** — glyphs on the touch widget. The
/// current subtitle stays in the second row, with one previous row above and as
/// many following rows as fit below. Each subtitle shows its complete wrapped
/// text with authored line breaks and its time tag beside the first baseline.
/// Tapping a glyph places the caret; Return splits the subtitle at the caret;
/// Backspace at column 0 merges it into the row above. Tapping another row
/// moves the playhead to it.
///
/// ### What this view does *not* own
/// Nothing structural. Return and Backspace only ask
/// `EditModeSubtitleOverlayEditingPolicy` what they mean and then call the
/// shipped split / merge engines through the host. There is no second split
/// implementation and no second undo path.
///
/// ### Update cost (240Hz budget)
/// Still `Equatable` and mounted with `.equatable()`: identity inputs are the
/// resolved subtitle ids plus `subtitlesRevision`, never the playhead frame, so
/// a playing timeline re-evaluates this body once per subtitle boundary. The
/// closures are deliberately excluded from `==` (same convention as
/// `SegmentTimelineBlockView`) — they are re-created every parent pass and
/// comparing them would defeat the gate.
struct EditModeSubtitleOverlayView: View, Equatable {
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
    let sourceName: String
    let isPlaying: Bool
    let editingSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let activeSubtitleID: UUID?
    let focusedEditingSubtitleID: UUID?
    let fps: Double
    let keyboardNavigationController: EditorTextInputNavigationController
    let keyboardNavigationMode: KeyboardNavigationOverlayMode?
    let suppressesTextFocusAcquisition: Bool

    var onSelectRow: (UUID) -> Void = { _ in }
    var onBeginTextEditing: (UUID) -> Void = { _ in }
    var onEditText: (UUID, String) -> Void = { _, _ in }
    var onTextFocusChanged: (UUID, Bool) -> Void = { _, _ in }
    var onSplitAtCursor: (UUID, Int, String) -> Bool = { _, _, _ in false }
    var onMergeWithPrevious: (UUID) -> Bool = { _ in false }
    var onEscapePressed: () -> Void = {}
    var onKeyboardReturnCommit: () -> Void = {}

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    @State private var draftText = ""
    @State private var draftSegmentID: UUID?
    @State private var isTextFocused = false
    @State private var pendingTextCommitTask: Task<Void, Never>?
    @State private var liveActiveSubtitleID: UUID?
    @State private var liveActiveSubtitleSource: ActiveSubtitleVisualTransactionSource?

    private static let textCommitDebounceNanoseconds: UInt64 = 220_000_000
    private static let rowSpacing: CGFloat = 1
    private static let topPadding: CGFloat = 8
    /// The overlay never grows past this, so the touch widget keeps most of its
    /// horizontal surface even when every fitted row is hit-testable.
    private static let maximumRowWidth: CGFloat = 460

    static func == (lhs: EditModeSubtitleOverlayView, rhs: EditModeSubtitleOverlayView) -> Bool {
        lhs.subtitlesRevision == rhs.subtitlesRevision
            && lhs.subtitles.count == rhs.subtitles.count
            && lhs.sourceName == rhs.sourceName
            && lhs.isPlaying == rhs.isPlaying
            && lhs.editingSubtitleID == rhs.editingSubtitleID
            && lhs.selectedSubtitleID == rhs.selectedSubtitleID
            && lhs.activeSubtitleID == rhs.activeSubtitleID
            && lhs.focusedEditingSubtitleID == rhs.focusedEditingSubtitleID
            && lhs.fps == rhs.fps
            && lhs.keyboardNavigationMode == rhs.keyboardNavigationMode
            && lhs.suppressesTextFocusAcquisition == rhs.suppressesTextFocusAcquisition
    }

    // MARK: - Resolved state

    private var followsLiveActiveSubtitle: Bool {
        isPlaying || liveActiveSubtitleSource?.isTimelineScrub == true
    }

    private var effectiveActiveSubtitleID: UUID? {
        if followsLiveActiveSubtitle, liveActiveSubtitleSource != nil {
            return liveActiveSubtitleID
        }
        return activeSubtitleID
    }

    private var currentSegmentID: UUID? {
        EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
            followsLivePlayhead: followsLiveActiveSubtitle,
            editingSubtitleID: editingSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: effectiveActiveSubtitleID
        )
    }

    private func window(
        visibleRowCount: Int
    ) -> EditModeSubtitleOverlayWindowPolicy.Window {
        EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitles.map(\.id),
            currentSegmentID: currentSegmentID,
            visibleRowCount: visibleRowCount
        )
    }

    private var hasVisibleWindow: Bool {
        guard let currentSegmentID else { return false }
        return subtitles.contains(where: { $0.id == currentSegmentID })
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

    private var rowAlignment: Alignment {
        side == .leading ? .leading : .trailing
    }

    private var stackAlignment: HorizontalAlignment {
        side == .leading ? .leading : .trailing
    }

    private var textAlignment: TextAlignment {
        EditModeSubtitleOverlayPlacementPolicy.textAlignment(for: side) == .leading
            ? .leading
            : .trailing
    }

    private var fontSize: CGFloat {
        EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings)
    }

    /// Minimum reserved height for every slot, including empty boundary slots.
    /// Text-bearing rows grow from their complete wrapped content.
    private var rowHeight: CGFloat {
        max(22, fontSize * 1.3 + 6)
    }

    private func segment(for entry: EditModeSubtitleOverlayWindowPolicy.Entry) -> SubtitleSegment? {
        entry.segmentIndex.flatMap { index in
            subtitles.indices.contains(index) ? subtitles[index] : nil
        }
    }

    private func hostsTextEditor(for segment: SubtitleSegment) -> Bool {
        KeyboardNavigationOverlayPolicy.shouldRenderEditModeOverlayTextInput(
            editingSubtitleID: editingSubtitleID,
            segmentID: segment.id,
            keyboardNavigationMode: keyboardNavigationMode,
            hostsEditModeSubtitleOverlayEditor: true
        )
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { proxy in
            let rowWidth = max(
                120,
                min(Self.maximumRowWidth, proxy.size.width - 24)
            )
            let visibleRowCount = EditModeSubtitleOverlayWindowPolicy
                .visibleRowCount(
                    availableHeight: proxy.size.height,
                    rowHeight: rowHeight,
                    topPadding: Self.topPadding,
                    rowSpacing: Self.rowSpacing
                )
            let visibleWindow = window(visibleRowCount: visibleRowCount)
            VStack(alignment: stackAlignment, spacing: Self.rowSpacing) {
                ForEach(visibleWindow.entries, id: \.relativeOffset) { entry in
                    row(for: entry)
                        .frame(
                            minWidth: rowWidth,
                            maxWidth: rowWidth,
                            minHeight: rowHeight,
                            alignment: rowAlignment
                        )
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, Self.topPadding)
            // Owner: "배경이나 이런거 필요없어." No card, no border, no fill —
            // the only concession to legibility over video is the palette-token
            // halo each glyph carries (see `textShadowColor`).
            .frame(
                width: proxy.size.width,
                height: proxy.size.height,
                alignment: containerAlignment
            )
        }
        // The overlay is an editor now, so it does take touches — but only the
        // rows do. The `GeometryReader`/`VStack`/`.frame` chain above draws
        // nothing and therefore hit-tests nothing; every hit target below is a
        // row that actually holds a subtitle.
        .allowsHitTesting(EditModeSubtitleOverlayWindowPolicy.allowsHitTesting)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overlay.edit_mode.subtitles")
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.editModeSubtitleOverlayTitle)
        )
        .accessibilityValue(isEmphasised ? "editing" : "viewing")
        .opacity(hasVisibleWindow ? 1 : 0)
        .onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher) { transaction in
            guard transaction.sourceName == sourceName,
                  EditModeSubtitleOverlayRefreshPolicy
                    .acceptsVisualTransaction(
                        isPlaying: isPlaying,
                        isTimelineScrub: transaction.presentationSource.isTimelineScrub
                    ) else {
                return
            }
            #if DEBUG
            guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
                .subtitleEditor,
                transaction: transaction
            ) else { return }
            #endif
            if !EditModeSubtitleOverlayRefreshPolicy.retainsLiveOverride(
                isTimelineScrub: transaction.presentationSource.isTimelineScrub,
                isFinal: transaction.isFinal
            ) {
                resetLiveActiveSubtitleOverride()
                return
            }
            let renderedSegmentID = liveActiveSubtitleSource != nil
                ? liveActiveSubtitleID
                : activeSubtitleID
            guard liveActiveSubtitleSource != transaction.presentationSource
                    || EditModeSubtitleOverlayRefreshPolicy.shouldRefresh(
                        renderedSegmentID: renderedSegmentID,
                        incomingSegmentID: transaction.activeSubtitleID
                    ) else {
                return
            }
            liveActiveSubtitleID = transaction.activeSubtitleID
            liveActiveSubtitleSource = transaction.presentationSource
        }
        .onChange(of: sourceName) { _, _ in
            resetLiveActiveSubtitleOverride()
        }
        .onChange(of: isPlaying) { _, playing in
            if !playing, liveActiveSubtitleSource == .playback {
                resetLiveActiveSubtitleOverride()
            }
        }
        .onChange(of: editingSubtitleID) { _, newValue in
            syncDraft(to: newValue)
        }
        .onChange(of: focusedEditingSubtitleID) { _, newValue in
            isTextFocused = newValue == editingSubtitleID
                && !suppressesTextFocusAcquisition
        }
        .onChange(of: subtitlesRevision) { _, _ in
            syncDraftTextFromDocumentIfIdle()
        }
        .onAppear { syncDraft(to: editingSubtitleID) }
        .onDisappear {
            pendingTextCommitTask?.cancel()
            pendingTextCommitTask = nil
            resetLiveActiveSubtitleOverride()
        }
    }

    @ViewBuilder
    private func row(for entry: EditModeSubtitleOverlayWindowPolicy.Entry) -> some View {
        let resolved = segment(for: entry)
        let isCurrent = entry.slot == .current

        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if side == .leading {
                timeTagView(for: resolved, isCurrent: isCurrent)
                textLane(for: resolved, isCurrent: isCurrent)
            } else {
                textLane(for: resolved, isCurrent: isCurrent)
                timeTagView(for: resolved, isCurrent: isCurrent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: rowAlignment)
        // An empty boundary slot stays reserved for layout but must not steal a
        // touch from the trackpad underneath it.
        .contentShape(EditModeSubtitleOverlayRowHitShape(isActive: resolved != nil))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(
            "overlay.edit_mode.subtitle_row.\(entry.accessibilitySuffix)"
        )
    }

    private func resetLiveActiveSubtitleOverride() {
        guard liveActiveSubtitleSource != nil else { return }
        liveActiveSubtitleID = nil
        liveActiveSubtitleSource = nil
    }

    @ViewBuilder
    private func textLane(for segment: SubtitleSegment?, isCurrent: Bool) -> some View {
        if let segment, hostsTextEditor(for: segment) {
            editableText(for: segment)
        } else if let segment {
            staticText(for: segment, isCurrent: isCurrent)
        } else {
            Color.clear
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func staticText(for segment: SubtitleSegment, isCurrent: Bool) -> some View {
        Text(EditModeSubtitleOverlayTextPolicy.displayText(for: segment.text))
            .font(.system(size: fontSize, weight: isCurrent && isEmphasised ? .semibold : .regular))
            .foregroundStyle(textColor(isCurrent: isCurrent, isGap: segment.isGap))
            .multilineTextAlignment(textAlignment)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: textShadowColor, radius: 1.5, x: 0, y: 0)
            .frame(maxWidth: .infinity, alignment: rowAlignment)
            .contentShape(Rectangle())
            .accessibilityIdentifier("text.edit_mode_overlay.\(segment.index)")
            .onTapGesture {
                handleRowTap(segment)
            }
    }

    @ViewBuilder
    private func editableText(for segment: SubtitleSegment) -> some View {
        let visibleDraftText = draftSegmentID == segment.id ? draftText : segment.text
        ZStack(alignment: rowAlignment) {
            Text(EditModeSubtitleOverlayTextPolicy.displayText(for: visibleDraftText))
                .font(.system(size: fontSize, weight: .medium))
                .multilineTextAlignment(textAlignment)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: rowAlignment)
                .hidden()
                .accessibilityHidden(true)

            SubtitleMultilineTextInputView(
                text: Binding(
                    get: { draftSegmentID == segment.id ? draftText : segment.text },
                    set: { draftText = $0 }
                ),
                isFocused: Binding(
                    get: { isTextFocused },
                    set: { newValue in
                        guard isTextFocused != newValue else { return }
                        isTextFocused = newValue
                        onTextFocusChanged(segment.id, newValue)
                    }
                ),
                font: .systemFont(ofSize: fontSize, weight: .medium),
                textColor: editorInterfaceSettings.palette.primaryText,
                textAlignment: side == .leading ? .left : .right,
                accessibilityIdentifier: "field.edit_mode_overlay_text.\(segment.index)",
                keyboardNavigationController: keyboardNavigationController,
                keyboardNavigationMode: .timeline,
                keyboardNavigationSegmentID: segment.id,
                textInputSurface: .editModeOverlay,
                editEntryCorrelationID: PencilEditEntryDiagnostics
                    .correlationID(for: segment.id),
                onTextChanged: { newValue in
                    scheduleTextCommit(segmentID: segment.id, text: newValue)
                },
                onReturnWithoutShift: {
                    // The terminal exit can unmount this debounced editor now.
                    pendingTextCommitTask?.cancel()
                    pendingTextCommitTask = nil
                    if draftSegmentID == segment.id, draftText != segment.text {
                        onEditText(segment.id, draftText)
                    }
                    onKeyboardReturnCommit()
                },
                onReturnAtSelection: { range in
                    handleReturn(segment: segment, range: range)
                },
                onDeleteBackwardAtDocumentStart: {
                    handleMergeWithPrevious(segment: segment)
                },
                onEscapePressed: onEscapePressed,
                onFocusRequested: { onBeginTextEditing(segment.id) },
                allowsFocusAcquisition: !suppressesTextFocusAcquisition
            )
            .onAppear {
                PencilEditEntryDiagnostics.recordEditingRowMounted(
                    segmentID: segment.id,
                    surface: "timeline",
                    accessibilityID: "field.edit_mode_overlay_text.\(segment.index)"
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight - 6, alignment: rowAlignment)
        .shadow(color: textShadowColor, radius: 1.5, x: 0, y: 0)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.editModeSubtitleOverlayEditHint))
    }

    @ViewBuilder
    private func timeTagView(for segment: SubtitleSegment?, isCurrent: Bool) -> some View {
        // Owner: "기존 시간태그 설정을 따름" — the same `EditorInterfaceSettings`
        // switches the normal-mode rows read. The start and end remain beside
        // the subtitle's first baseline instead of stacking into another row.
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
                HStack(spacing: 3) {
                    if let startText = display.startText {
                        Text(startText)
                    }
                    if display.showsDivider {
                        // Same hairline rule the normal-mode rows draw
                        // (`SubtitleEditorRowComponents.timeTagDivider`), not a
                        // dash glyph — so start and end read as two cells of one
                        // line instead of a hyphenated string.
                        Rectangle()
                            .fill(editorInterfaceSettings.palette.mutedText.opacity(0.5))
                            .frame(width: 0.8, height: max(9, fontSize - 3) * 1.2)
                            .accessibilityHidden(true)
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
                .shadow(color: textShadowColor, radius: 1.5, x: 0, y: 0)
                .lineLimit(1)
                .fixedSize()
            }
        }
    }

    // MARK: - Colour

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

    /// With the card gone the glyphs sit straight on video and waveform, so each
    /// one carries a one-and-a-half point halo in the palette's own popup
    /// background. That token is dark in the dark themes and light in the light
    /// ones — the same direction the text colour flips — so contrast survives in
    /// both without a single colour literal.
    private var textShadowColor: Color {
        editorInterfaceSettings.palette.popupBackground
    }

    // MARK: - Interaction

    private func handleRowTap(_ segment: SubtitleSegment) {
        if EditModeSubtitleOverlayEditingPolicy.movesPlayheadForTappedRow(
            tappedSegmentID: segment.id,
            currentSegmentID: currentSegmentID
        ) {
            // Owner: "재생 중 아닌 줄 편집 시 → 그 자막으로 플레이헤드 이동."
            // `onSelectRow` is the host's `selectTimelineSubtitleSegment`, which
            // reaches `seek(toFrame:exact:clearsSelection:)` — the path fixed on
            // 2026-07-29 so a discrete seek publishes on the live position bus.
            onSelectRow(segment.id)
        }
        guard !segment.isGap else { return }
        onBeginTextEditing(segment.id)
    }

    private func handleReturn(segment: SubtitleSegment, range: NSRange) -> Bool {
        let text = draftSegmentID == segment.id ? draftText : segment.text
        let length = (text as NSString).length
        switch EditModeSubtitleOverlayEditingPolicy.returnKeyEdit(
            cursor: range.location,
            selectionLength: range.length,
            textLength: length
        ) {
        case .splitAtCursor(let cursor):
            // Hand the *live* text over rather than flushing a separate text
            // commit first: the split engine takes both halves as arguments, so
            // one engine call carries the pending keystrokes and the structural
            // change into a single undo entry.
            pendingTextCommitTask?.cancel()
            pendingTextCommitTask = nil
            return onSplitAtCursor(segment.id, characterCursor(in: text, utf16Offset: cursor), text)
        case .mergeWithPrevious, .none:
            return false
        }
    }

    private func handleMergeWithPrevious(segment: SubtitleSegment) -> Bool {
        switch EditModeSubtitleOverlayEditingPolicy.backspaceEdit(
            cursor: 0,
            selectionLength: 0,
            hasPreviousSubtitle: EditModeSubtitleOverlayEditingPolicy.mergeTargetIndex(
                in: subtitles,
                currentSegmentID: segment.id
            ) != nil
        ) {
        case .mergeWithPrevious:
            pendingTextCommitTask?.cancel()
            pendingTextCommitTask = nil
            return onMergeWithPrevious(segment.id)
        case .splitAtCursor, .none:
            return false
        }
    }

    /// `NSRange` is UTF-16; `SubtitleTextSlice` counts `Character`s. Converting
    /// once here keeps every downstream policy in one unit.
    private func characterCursor(in text: String, utf16Offset: Int) -> Int {
        guard let index = String.Index(
            String.UTF16View.Index(utf16Offset: utf16Offset, in: text),
            within: text
        ) else {
            return min(max(0, utf16Offset), text.count)
        }
        return text.distance(from: text.startIndex, to: index)
    }

    // MARK: - Draft plumbing

    private func syncDraft(to segmentID: UUID?) {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = nil
        guard let segmentID,
              let segment = subtitles.first(where: { $0.id == segmentID }) else {
            draftSegmentID = nil
            draftText = ""
            return
        }
        draftSegmentID = segment.id
        draftText = segment.text
        // Requirement 4: the caret's row has to be the one that is visible, so
        // the overlay claims focus for the segment the host just opened instead
        // of waiting for a second tap.
        isTextFocused = !suppressesTextFocusAcquisition
    }

    private func syncDraftTextFromDocumentIfIdle() {
        guard pendingTextCommitTask == nil,
              let draftSegmentID,
              let segment = subtitles.first(where: { $0.id == draftSegmentID }),
              segment.text != draftText else {
            return
        }
        draftText = segment.text
    }

    private func scheduleTextCommit(segmentID: UUID, text: String) {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.textCommitDebounceNanoseconds)
            guard !Task.isCancelled, draftText == text else { return }
            pendingTextCommitTask = nil
            onEditText(segmentID, text)
        }
    }
}

/// A reserved-but-empty overlay row keeps its layout height (so the current line
/// never shifts vertically at a document boundary) while covering nothing, so it
/// cannot steal a touch from the trackpad underneath.
private struct EditModeSubtitleOverlayRowHitShape: Shape {
    let isActive: Bool

    func path(in rect: CGRect) -> Path {
        isActive ? Path(rect) : Path()
    }
}
