import SwiftUI

nonisolated enum SubtitleProofreadingPendingCommitCancellation {
    static let name = Notification.Name(
        "com.taption.subtitle-proofreading.cancel-pending-text-commit"
    )
    private static let segmentIDKey = "segment_id"

    @MainActor
    static func post(segmentID: UUID) {
        NotificationCenter.default.post(
            name: name,
            object: nil,
            userInfo: [segmentIDKey: segmentID]
        )
    }

    static func segmentID(from notification: Notification) -> UUID? {
        notification.userInfo?[segmentIDKey] as? UUID
    }
}

nonisolated enum SubtitleEditorRowWarningPresentation {
    enum Severity: Equatable {
        case warning
        case critical
    }

    static let iconPointSize: CGFloat = 9
    static let reservedWidth: CGFloat = 14
    /// Long localized diagnostics wrap at this ceiling; short messages keep
    /// their natural width instead of opening a mostly empty fixed-size card.
    static let maximumPopoverWidth: CGFloat = 340

    @MainActor
    static func messageFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        EditorTextScaleMetrics.editorFontSize(for: settings) - 2
    }

    static func severity(
        isTimingOverlapping: Bool,
        details: [SubtitleWarningDetail] = []
    ) -> Severity {
        isTimingOverlapping || details.contains(where: \.isAdjacentDuplicate) ? .critical : .warning
    }

    enum Advice { case timing, general, none }

    static func advice(isTimingOverlapping: Bool, hasDuplicate: Bool) -> Advice {
        if isTimingOverlapping { return .timing }
        return hasDuplicate ? .none : .general
    }

    static func statusMessage(
        displayIndex: Int,
        warningMessages: [String]
    ) -> String? {
        guard !warningMessages.isEmpty else { return nil }
        return "Subtitle \(displayIndex) warning: "
            + warningMessages.joined(separator: " • ")
    }
}

/// Owner-approved commercial-NLE UX candidate: segment context menu.
/// Surfaces the per-subtitle actions in one place. Attached to the subtitle
/// EDITOR list row (not the timeline block) — a non-gesture-contested
/// surface for the shared context card, unlike the timeline where
/// long-press is already owned by merge-drag.
enum SubtitleEditorRowContextAction: Equatable, Sendable {
    case splitAtPlayhead
    case addMarker
    case deleteMarker
    /// JAM1125A01: the jamo typing effect for this line.
    case addTypingEffect
    case removeTypingEffect
    /// Opens the typing-effect settings popup. The row handles it; it never
    /// reaches the editor dispatcher.
    case openTypingEffectSettings
    case setTypingEffectSpeed(SubtitleTypingEffectSpeedPreset)
    /// EMPHDS1213 stage 5: removes every emphasis of this line. The row
    /// handles it through the emphasis bridge.
    case removeEmphasis
    case delete
}

struct SubtitleEditorRowView: View, Equatable {
    let segment: SubtitleSegment
    let subtitlesRevision: Int
    let accentTheme: EditorAccentTheme
    let paletteIdentity: String
    let displayIndex: Int
    let textLayoutCache: SubtitleEditorRowTextLayoutCache
    let textLayoutWidth: CGFloat
    let textLayoutDisplayScale: CGFloat
    let isActive: Bool
    let isSelected: Bool
    let isTimingOverlapping: Bool
    let warningDetails: [SubtitleWarningDetail]
    let isLowConfidence: Bool
    let hasUnsavedTimingChange: Bool
    let hasUnsavedTextChange: Bool
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsSpeakerIcon: Bool
    /// Speaker attribution remains available in overview/read-only timeline
    /// mode, while the rest of the row's editing controls remain gated.
    let allowsContentEditing: Bool
    let showsTimeTags: Bool
    /// Owner (07-29) 1-A: edit mode pins the time tag to the start time alone,
    /// independent of the interface settings.
    let usesEditModeRowPresentation: Bool
    /// SOLGAP1127: this gap is the editor's only row, so its "+" is drawn
    /// active without a selection (`SoleSilenceRowAddPolicy`).
    let isSoleSilenceRow: Bool
    /// Owner (07-29) 1-B: this row currently holds the playhead subtitle in
    /// edit mode, so it paints the in-place untruncated text overlay.
    let showsHighlightFullTextOverlay: Bool
    let onSelectRow: (UUID) -> Void
    let onEditText: (UUID, String) -> Void
    let onRequestTimeTagEdit: (SubtitleSegment) -> Void
    let onDeleteRow: (UUID) -> Void
    let onDeleteSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegment: (SubtitleSegment) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let activeEditingSubtitleEditorID: UUID?
    let forceTextFocus: Bool
    let suppressTextFocus: Bool
    let keyboardNavigationController: EditorTextInputNavigationController
    let onDismissEditingTouch: () -> Void
    let onBeginTextEditing: (UUID) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void
    let onKeyboardEscapePressed: () -> Void
    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): Enter commits AND fully
    /// exits the session, symmetric with ESC.
    let onKeyboardReturnCommit: () -> Void
    let onTabPressed: (() -> Void)?
    // Owner-approved commercial-NLE UX candidate: segment context menu.
    var onContextAction: (SubtitleSegment, SubtitleEditorRowContextAction) -> Void = { _, _ in }
    var proofreadingFindings: [SubtitleProofreadingFinding] = []
    var onRequestProofreading: (SubtitleProofreadingRequest) -> Void = { _ in }
    var onRequestScribbleCandidateChips: (ScribbleCandidateChipsRequest) -> Void = { _ in }
    var onProofreadingSourceTextChanged: (UUID, String) -> Void = { _, _ in }
    var onShowWarnings: (UUID, Int, [String]) -> Void = { _, _, _ in }
    // Owner P2/P3/P4: user marker frames that fall inside this segment. When
    // non-empty the row shows a checkered flag; a tap jumps the playhead to the
    // earliest marker, a long-press opens the delete confirmation.
    let markerFramesInSegment: [Int]
    /// The earliest marker represented by the row flag.  Its trimmed content
    /// owns the semantic flag color across the shipping and retained surfaces.
    var markerForSegment: TimelineMarker? = nil
    var onMarkerFlagTap: (Int) -> Void = { _ in }
    var onMarkerFlagDelete: (SubtitleSegment) -> Void = { _ in }
    // Owner B2: timeline fps, used to render row time labels as frame numbers
    // when the interface setting selects the frame format.
    let fps: Double

    @State var draftText: String
    @State var isTextFocused: Bool
    @State var isMarkerDeleteDialogPresented = false
    @State var isWarningPopoverPresented = false
    @State var isContextActionDialogPresented = false
    @State var isTypingEffectSettingsPresented = false

    /// Owner (07-29) 2: `.highlightedRow` takes the whole caption's frame, so
    /// the popup is centered on the caption the user is reading. The legacy
    /// `.warningTriangle` anchor is kept as a named alternative rather than a
    /// magic literal, so flipping the policy is a one-token change.
    var warningPopoverAttachmentAnchor: PopoverAttachmentAnchor {
        switch SubtitleEditorRowWarningPopoverPlacement.anchor {
        case .highlightedRow:
            return .rect(.bounds)
        case .warningTriangle:
            return .point(.trailing)
        }
    }

    /// `.top` puts the arrow on the anchor's top edge, i.e. the popup opens
    /// ABOVE the highlighted caption.
    var warningPopoverArrowEdge: Edge {
        switch SubtitleEditorRowWarningPopoverPlacement.arrowEdge {
        case .top:
            return .top
        case .bottom:
            return .bottom
        case .leading:
            return .leading
        case .trailing:
            return .trailing
        }
    }

    // Owner (07-26): which line's speaker badge currently presents the
    // speaker-selection popover; nil when no picker is open.
    @State var speakerPickerLineIndex: Int?
    @State private var hasDeferredEmptyDraft = false
    @State var pendingTextCommitTask: Task<Void, Never>?
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.subtitleTypingEffect) var subtitleTypingEffect
    @Environment(\.subtitleEmphasis) var subtitleEmphasis
    @Environment(\.proposedChapterMarkers) var subtitleEmphasisBridge
    let textCommitDebounceNanoseconds: UInt64 = 180_000_000

    init(
        segment: SubtitleSegment,
        subtitlesRevision: Int = 0,
        accentTheme: EditorAccentTheme,
        paletteIdentity: String,
        displayIndex: Int,
        textLayoutCache: SubtitleEditorRowTextLayoutCache,
        textLayoutWidth: CGFloat,
        textLayoutDisplayScale: CGFloat,
        isActive: Bool,
        isSelected: Bool,
        isTimingOverlapping: Bool,
        warningDetails: [SubtitleWarningDetail],
        isLowConfidence: Bool = false,
        hasUnsavedTimingChange: Bool,
        hasUnsavedTextChange: Bool,
        subtitleStyleSettings: SubtitleStyleSettings,
        isPremiumActive: Bool,
        showsSpeakerIcon: Bool,
        allowsContentEditing: Bool,
        showsTimeTags: Bool = true,
        usesEditModeRowPresentation: Bool = false,
        isSoleSilenceRow: Bool = false,
        showsHighlightFullTextOverlay: Bool = false,
        onSelectRow: @escaping (UUID) -> Void,
        onEditText: @escaping (UUID, String) -> Void,
        onRequestTimeTagEdit: @escaping (SubtitleSegment) -> Void,
        onDeleteRow: @escaping (UUID) -> Void,
        onDeleteSilenceSegment: @escaping (SubtitleSegment) -> Void,
        onSplitSilenceSegment: @escaping (SubtitleSegment) -> Void,
        onAddSubtitleFromSilenceSegment: @escaping (SubtitleSegment) -> Void,
        activeEditingSubtitleEditorID: UUID?,
        forceTextFocus: Bool,
        suppressTextFocus: Bool,
        keyboardNavigationController: EditorTextInputNavigationController,
        onDismissEditingTouch: @escaping () -> Void,
        onBeginTextEditing: @escaping (UUID) -> Void,
        onTextFocusChanged: @escaping (UUID, Bool) -> Void,
        onKeyboardEscapePressed: @escaping () -> Void = {},
        onKeyboardReturnCommit: @escaping () -> Void = {},
        onTabPressed: (() -> Void)? = nil,
        onContextAction: @escaping (SubtitleSegment, SubtitleEditorRowContextAction) -> Void = { _, _ in },
        proofreadingFindings: [SubtitleProofreadingFinding] = [],
        onRequestProofreading: @escaping (SubtitleProofreadingRequest) -> Void = { _ in },
        onRequestScribbleCandidateChips: @escaping (ScribbleCandidateChipsRequest) -> Void = { _ in },
        onProofreadingSourceTextChanged: @escaping (UUID, String) -> Void = { _, _ in },
        onShowWarnings: @escaping (UUID, Int, [String]) -> Void = { _, _, _ in },
        markerFramesInSegment: [Int] = [],
        markerForSegment: TimelineMarker? = nil,
        onMarkerFlagTap: @escaping (Int) -> Void = { _ in },
        onMarkerFlagDelete: @escaping (SubtitleSegment) -> Void = { _ in },
        fps: Double = FrameClockSync.defaultFPS
    ) {
        self.segment = segment
        self.subtitlesRevision = subtitlesRevision
        self.accentTheme = accentTheme
        self.paletteIdentity = paletteIdentity
        self.displayIndex = displayIndex
        self.textLayoutCache = textLayoutCache
        self.textLayoutWidth = textLayoutWidth
        self.textLayoutDisplayScale = textLayoutDisplayScale
        self.isActive = isActive
        self.isSelected = isSelected
        self.isTimingOverlapping = isTimingOverlapping
        self.warningDetails = warningDetails
        self.isLowConfidence = isLowConfidence
        self.hasUnsavedTimingChange = hasUnsavedTimingChange
        self.hasUnsavedTextChange = hasUnsavedTextChange
        self.subtitleStyleSettings = subtitleStyleSettings
        self.isPremiumActive = isPremiumActive
        self.showsSpeakerIcon = showsSpeakerIcon
        self.allowsContentEditing = allowsContentEditing
        self.showsTimeTags = showsTimeTags
        self.usesEditModeRowPresentation = usesEditModeRowPresentation
        self.isSoleSilenceRow = isSoleSilenceRow
        self.showsHighlightFullTextOverlay = showsHighlightFullTextOverlay
        self.onSelectRow = onSelectRow
        self.onEditText = onEditText
        self.onRequestTimeTagEdit = onRequestTimeTagEdit
        self.onDeleteRow = onDeleteRow
        self.onDeleteSilenceSegment = onDeleteSilenceSegment
        self.onSplitSilenceSegment = onSplitSilenceSegment
        self.onAddSubtitleFromSilenceSegment = onAddSubtitleFromSilenceSegment
        self.activeEditingSubtitleEditorID = activeEditingSubtitleEditorID
        self.forceTextFocus = forceTextFocus
        self.suppressTextFocus = suppressTextFocus
        self.keyboardNavigationController = keyboardNavigationController
        self.onDismissEditingTouch = onDismissEditingTouch
        self.onBeginTextEditing = onBeginTextEditing
        self.onTextFocusChanged = onTextFocusChanged
        self.onKeyboardEscapePressed = onKeyboardEscapePressed
        self.onKeyboardReturnCommit = onKeyboardReturnCommit
        self.onTabPressed = onTabPressed
        self.onContextAction = onContextAction
        self.proofreadingFindings = proofreadingFindings
        self.onRequestProofreading = onRequestProofreading
        self.onRequestScribbleCandidateChips = onRequestScribbleCandidateChips
        self.onProofreadingSourceTextChanged = onProofreadingSourceTextChanged
        self.onShowWarnings = onShowWarnings
        self.markerFramesInSegment = markerFramesInSegment
        self.markerForSegment = markerForSegment
        self.onMarkerFlagTap = onMarkerFlagTap
        self.onMarkerFlagDelete = onMarkerFlagDelete
        self.fps = fps
        _draftText = State(initialValue: segment.text)
        // Pencil entry can materialize this row after the focus UUID was
        // already published. Seed the local binding from that value so the
        // first UIView update requests first responder immediately instead of
        // waiting for a later drag to create another force-focus transition.
        _isTextFocused = State(initialValue: forceTextFocus)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.segment == rhs.segment &&
            lhs.subtitlesRevision == rhs.subtitlesRevision &&
            lhs.accentTheme == rhs.accentTheme &&
            lhs.paletteIdentity == rhs.paletteIdentity &&
            lhs.displayIndex == rhs.displayIndex &&
            lhs.textLayoutWidth == rhs.textLayoutWidth &&
            lhs.textLayoutDisplayScale == rhs.textLayoutDisplayScale &&
            ObjectIdentifier(lhs.textLayoutCache) == ObjectIdentifier(rhs.textLayoutCache) &&
            lhs.isActive == rhs.isActive &&
            lhs.isSelected == rhs.isSelected &&
            lhs.isTimingOverlapping == rhs.isTimingOverlapping &&
            lhs.warningDetails == rhs.warningDetails &&
            lhs.isLowConfidence == rhs.isLowConfidence &&
            lhs.hasUnsavedTimingChange == rhs.hasUnsavedTimingChange &&
            lhs.hasUnsavedTextChange == rhs.hasUnsavedTextChange &&
            lhs.subtitleStyleSettings == rhs.subtitleStyleSettings &&
            lhs.isPremiumActive == rhs.isPremiumActive &&
            lhs.showsSpeakerIcon == rhs.showsSpeakerIcon &&
            lhs.allowsContentEditing == rhs.allowsContentEditing &&
            lhs.showsTimeTags == rhs.showsTimeTags &&
            lhs.usesEditModeRowPresentation == rhs.usesEditModeRowPresentation &&
            lhs.isSoleSilenceRow == rhs.isSoleSilenceRow &&
            lhs.showsHighlightFullTextOverlay == rhs.showsHighlightFullTextOverlay &&
            lhs.activeEditingSubtitleEditorID == rhs.activeEditingSubtitleEditorID &&
            lhs.forceTextFocus == rhs.forceTextFocus &&
            lhs.suppressTextFocus == rhs.suppressTextFocus &&
            lhs.proofreadingFindings == rhs.proofreadingFindings &&
            lhs.markerFramesInSegment == rhs.markerFramesInSegment &&
            lhs.markerForSegment == rhs.markerForSegment &&
            lhs.fps == rhs.fps &&
            (lhs.onTabPressed != nil) == (rhs.onTabPressed != nil) &&
            ObjectIdentifier(lhs.keyboardNavigationController) == ObjectIdentifier(rhs.keyboardNavigationController)
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        Group {
            if showsIdleSilenceRow {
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
                .onTapGesture(count: 2) {
                    guard allowsContentEditing, !segment.isGap else { return }
                    isContextActionDialogPresented = true
                }
                .allowsHitTesting(!isEditingText)
                // Owner B7 (07-18): the alternating / gap / overlap fill reaches the
                // panel's physical leading edge (through the gutter before the time
                // tags), matching the selection chrome. Cancels the row content's
                // `rowContentLeadingPadding` the same way the selected fill does.
                .padding(.leading, -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow)
        )
        .background {
            if selectionChromeRole == .selected {
                if segment.isGap {
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                    .fill(editorInterfaceSettings.palette.subtitleEditorSelectionFill)
                    .padding(.leading, -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow)
                    .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
                } else {
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.subtitleEditorSelectionFill)
                        .padding(.leading, -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow)
                        .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                        .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
                }
            }
        }
        .overlay {
            if selectionChromeRole == .overlapDimmed || selectionChromeRole == .overlapSelected {
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(
                        overlapAccent.opacity(selectionChromeRole == .overlapSelected ? 1.0 : 0.5),
                        lineWidth: SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
                    )
                    .padding(.leading, -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow)
                    .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
            } else if selectionChromeRole == .selected && segment.isGap {
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(
                        editorInterfaceSettings.palette.subtitleEditorSelectionStroke,
                        lineWidth: SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
                    )
                    .padding(.leading, -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow)
                    .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset)
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
            } else if selectionChromeRole == .selected {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.subtitleEditorSelectionStroke)
                    .frame(
                        width: SubtitleEditorPanelLayoutMetrics
                            .selectionLeadingAccentWidth
                    )
                    .padding(.vertical, SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(
                        .leading,
                        -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow
                            + SubtitleEditorPanelLayoutMetrics
                                .selectionSafeHorizontalInset
                    )
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.decorativeDivider)
                .frame(height: 1)
                .padding(.leading, -SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow)
        }
        // Owner (07-29) 1-B: the in-place full-text overlay. It is attached
        // after the row's own chrome so it paints over the truncated lines,
        // and it never takes touches — row tap, scroll and keyboard behaviour
        // are unchanged.
        .overlay(alignment: .center) {
            if rendersHighlightFullTextOverlay {
                subtitleHighlightFullTextOverlay
            }
        }
        .padding(.leading, SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding)
        .padding(.trailing, SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding)
        // Owner (07-29) 2: the warning popup hangs off the ROW, not off the
        // 14pt triangle, and its arrow attaches to the anchor's TOP edge — so
        // it opens directly above the highlighted caption. Attaching it here
        // (after the row padding) means `.rect(.bounds)` is the caption's own
        // visible frame.
        .popover(
            isPresented: $isWarningPopoverPresented,
            attachmentAnchor: warningPopoverAttachmentAnchor,
            arrowEdge: warningPopoverArrowEdge
        ) {
            SubtitleEditorRowWarningPopover(
                warningDetails: warningDetails,
                isTimingOverlapping: isTimingOverlapping,
                severity: SubtitleEditorRowWarningPresentation.severity(
                    isTimingOverlapping: isTimingOverlapping,
                    details: warningDetails
                )
            )
            .presentationCompactAdaptation(.popover)
        }
        .accessibilityIdentifier("row.subtitle_segment.\(displayIndex)")
        // CMP015C-D A11Y-01: the raw English "ok / active / overlap" value is
        // gone. The state is spoken in the UI language, and the row's own text
        // element (`subtitleRowAccessibilityElement`) carries the same value. It
        // still starts with the English word "active" for the playhead row so
        // the device UI lane that identifies that row keeps working.
        .accessibilityValue(accessibilityRowValue)
        .taptionConfirmationMenu(
            appUILocalization.text(AppUIStrings.segmentContextMenuSplitTitle),
            isPresented: $isContextActionDialogPresented,
            titleVisibility: .hidden
        ) {
            Button(appUILocalization.text(AppUIStrings.segmentContextMenuSplitTitle)) {
                onContextAction(segment, .splitAtPlayhead)
            }
            Button(appUILocalization.text(AppUIStrings.segmentContextMenuAddMarkerTitle)) {
                onContextAction(segment, .addMarker)
            }
            if !markerFramesInSegment.isEmpty {
                Button(
                    appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle),
                    role: .destructive
                ) {
                    onContextAction(segment, .deleteMarker)
                }
            }
            Button(
                SubtitleEditorRowAccessibility.contextActionName(.openTypingEffectSettings, appUILocalization)
            ) {
                performRowContextAction(.openTypingEffectSettings)
            }
            if hasSubtitleEmphasis {
                Button(SubtitleEditorRowAccessibility.contextActionName(.removeEmphasis, appUILocalization)) {
                    performRowContextAction(.removeEmphasis)
                }
            }
            Button(
                appUILocalization.text(AppUIStrings.segmentContextMenuDeleteTitle),
                role: .destructive
            ) {
                onContextAction(segment, .delete)
            }
            Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {}
        }
        // JAM1125A01: the typing-effect settings, shared with the speaker
        // popup and the timeline segment's typewriter icon.
        .taptionConfirmationMenu(
            appUILocalization.text(AppUIStrings.segmentContextMenuTypingEffectTitle),
            isPresented: $isTypingEffectSettingsPresented,
            identifier: "typing_effect_settings_menu"
        ) {
            SubtitleTypingEffectSettingsMenuContent(
                isEnabled: subtitleTypingEffect.contains(segment.id),
                speed: subtitleTypingEffect.speed,
                onAction: { performRowContextAction($0) }
            )
        }
        .taptionConfirmationMenu(
            appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle),
            isPresented: $isMarkerDeleteDialogPresented,
            titleVisibility: .visible
        ) {
            Button(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle), role: .destructive) {
                onMarkerFlagDelete(segment)
            }
            Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {}
        }
        .onDisappear {
            flushPendingTextCommit()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionCommitPendingSubtitleTextEdits
            )
        ) { _ in
            flushPendingTextCommit()
        }
        .onChange(of: isTextFocused) { _, focused in
            let _ = logKeyboardLifecycleFunction(
                "subtitle_editor_row_focus_binding_changed",
                fields: [
                    "segment_id": .string(segment.id.uuidString),
                    "focused": .bool(focused),
                    "force_text_focus": .bool(forceTextFocus),
                    "suppresses_text_focus": .bool(shouldSuppressTextFocus),
                    "explicit_hide_active": .bool(
                        keyboardNavigationController.isExplicitKeyboardHideSuppressionActive
                    )
                ],
                flush: true,
                minimumInterval: 0
            )
            if !focused {
                flushPendingTextCommit()
            }
            if focused && !shouldSuppressTextFocus {
                onSelectRow(segment.id)
            }
            onTextFocusChanged(segment.id, focused)
        }
        .onChange(of: forceTextFocus) { _, shouldFocus in
            if shouldFocus {
                requestTextFocus()
            } else if isTextFocused {
                if shouldSuppressTextFocus
                    || activeEditingSubtitleEditorID == nil
                    || !keyboardNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segment.id) {
                    isTextFocused = false
                }
            }
        }
        .onChange(of: suppressTextFocus) { _, suppresses in
            guard suppresses, !forceTextFocus, isTextFocused else {
                return
            }
            isTextFocused = false
        }
        .onChange(of: activeEditingSubtitleEditorID) { _, activeTimelineEditingID in
            guard !forceTextFocus else { return }
            if activeTimelineEditingID != segment.id {
                isTextFocused = false
            }
        }
        .onAppear {
            if shouldSuppressTextFocus || (!forceTextFocus && isTextFocused) {
                isTextFocused = false
            }
            guard forceTextFocus else { return }
            requestTextFocus()
        }
        .onChange(of: segment.text) { _, newValue in
            if draftText != newValue {
                draftText = newValue
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: SubtitleProofreadingPendingCommitCancellation.name
            )
        ) { notification in
            guard SubtitleProofreadingPendingCommitCancellation.segmentID(
                from: notification
            ) == segment.id else {
                return
            }
            pendingTextCommitTask?.cancel()
            pendingTextCommitTask = nil
            hasDeferredEmptyDraft = false
        }
    }

    func requestTextFocus() {
        let _ = logKeyboardLifecycleFunction(
            "subtitle_editor_row_focus_requested",
            fields: [
                "segment_id": .string(segment.id.uuidString),
                "force_text_focus": .bool(forceTextFocus),
                "suppresses_text_focus": .bool(shouldSuppressTextFocus),
                "explicit_hide_active": .bool(
                    keyboardNavigationController.isExplicitKeyboardHideSuppressionActive
                )
            ],
            flush: true,
            minimumInterval: 0
        )
        guard !shouldSuppressTextFocus || forceTextFocus else {
            let _ = logKeyboardLifecycleFunction(
                "subtitle_editor_row_focus_rejected_suppressed",
                fields: ["segment_id": .string(segment.id.uuidString)],
                flush: true,
                minimumInterval: 0
            )
            return
        }
        // Owner ABSOLUTE hide rule: never re-acquire focus (which re-raises the
        // keyboard) while an explicit keyboard-hide is latched. This is the
        // single chokepoint for every row focus request, so a stray already-
        // queued focus after a user hide cannot reopen the keyboard. A deliberate
        // return-to-edit clears the latch first (resumeTextEditingAfterExplicit
        // KeyboardHide), so legitimate re-entry is unaffected. Re-checked inside
        // the async hop because the latch can flip between scheduling and firing.
        guard !keyboardNavigationController.isExplicitKeyboardHideSuppressionActive else {
            let _ = logKeyboardLifecycleFunction(
                "subtitle_editor_row_focus_rejected_explicit_hide",
                fields: ["segment_id": .string(segment.id.uuidString)],
                flush: true,
                minimumInterval: 0
            )
            return
        }
        DispatchQueue.main.async {
            guard !keyboardNavigationController.isExplicitKeyboardHideSuppressionActive else {
                let _ = logKeyboardLifecycleFunction(
                    "subtitle_editor_row_focus_async_rejected_explicit_hide",
                    fields: ["segment_id": .string(segment.id.uuidString)],
                    flush: true,
                    minimumInterval: 0
                )
                return
            }
            let _ = logKeyboardLifecycleFunction(
                "subtitle_editor_row_focus_binding_set_true",
                fields: [
                    "segment_id": .string(segment.id.uuidString),
                    "force_text_focus": .bool(forceTextFocus),
                    "suppresses_text_focus": .bool(shouldSuppressTextFocus)
                ],
                flush: true,
                minimumInterval: 0
            )
            isTextFocused = true
        }
    }

    func scheduleTextCommit(for newValue: String) {
        pendingTextCommitTask?.cancel()
        // Select-all + replacement may leave the draft empty for longer
        // than the debounce. Only a flush should close an empty draft.
        hasDeferredEmptyDraft = SubtitleSegment.isVacant(newValue)
        guard !hasDeferredEmptyDraft else {
            pendingTextCommitTask = nil
            return
        }
        pendingTextCommitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: textCommitDebounceNanoseconds)
            guard !Task.isCancelled, draftText == newValue else { return }
            pendingTextCommitTask = nil
            onEditText(segment.id, newValue)
        }
    }

    func flushPendingTextCommit() {
        guard isEditingText || pendingTextCommitTask != nil || hasDeferredEmptyDraft else { return }
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = nil
        hasDeferredEmptyDraft = false
        defer {
            NotificationCenter.default.post(name: .taptionWordCorrectionEditCommitted, object: segment.id)
        }
        guard draftText != segment.text else { return }
        onEditText(segment.id, draftText)
    }

    var isEditingText: Bool {
        forceTextFocus
            || activeEditingSubtitleEditorID == segment.id
            || (isTextFocused && !shouldSuppressTextFocus && activeEditingSubtitleEditorID == nil)
    }

    var shouldSuppressTextFocus: Bool {
        suppressTextFocus && !forceTextFocus
    }

    var showsIdleSilenceRow: Bool {
        segment.isGap && !isEditingText && activeEditingSubtitleEditorID != segment.id
    }

    /// Owner (build 38): the time tag survives the triangle-zoom gate — see
    /// `SubtitleEditorTimeTagInteractionPolicy`. Derived from values the row
    /// already stores and already compares in `==`, so no new stored property
    /// and no change to the row's equatable identity.
    var allowsTimeTagInteraction: Bool {
        SubtitleEditorTimeTagInteractionPolicy.isAvailable(
            showsTimeTags: showsTimeTags,
            isGap: segment.isGap
        )
    }

    func handleTimeTagTap() {
        guard allowsContentEditing || allowsTimeTagInteraction else { return }
        switch SubtitleEditorTapGesturePolicy.timeTagIntent(
            hasActiveEditingSession: hasAnyActiveEditingSession
        ) {
        case .beginTextEditing:
            onBeginTextEditing(segment.id)
        case .requestTimeTagEdit:
            onSelectRow(segment.id)
            onRequestTimeTagEdit(segment)
        }
    }

    func selectRowIfDisplayMode() {
        guard allowsContentEditing else {
            onSelectRow(segment.id)
            return
        }
        applyTapIntent(
            SubtitleEditorTapGesturePolicy.intent(
                target: .rowChrome,
                tapCount: 1,
                isGap: segment.isGap,
                isTextEditing: isEditingText,
                // An edit session can retain the software keyboard while its
                // visible text view is temporarily unfocused (playback/scrub
                // hand-off). A tap on that row must reacquire editing too, not
                // fall back to selection-only just because it is already the
                // logical target.
                hasActiveEditingSession: hasAnyActiveEditingSession
            )
        )
    }

    func handleSubtitleTextTap(count: Int) {
        guard allowsContentEditing else {
            onSelectRow(segment.id)
            return
        }
        applyTapIntent(
            SubtitleEditorTapGesturePolicy.intent(
                target: .subtitleText,
                tapCount: count,
                isGap: segment.isGap,
                isTextEditing: isEditingText,
                hasActiveEditingSession: hasAnyActiveEditingSession
            )
        )
    }

    func applyTapIntent(_ intent: SubtitleEditorTapIntent) {
        switch intent {
        case .none:
            return
        case .select:
            dismissActiveEditingIfNeeded()
            onSelectRow(segment.id)
        case .beginTextEditing:
            onBeginTextEditing(segment.id)
        }
    }

    func dismissActiveEditingIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard let activeEditingSubtitleEditorID,
              activeEditingSubtitleEditorID != segment.id else {
            return
        }
        onDismissEditingTouch()
    }

    var hasActiveEditingSessionOnAnotherRow: Bool {
        guard let activeEditingSubtitleEditorID else { return false }
        return activeEditingSubtitleEditorID != segment.id
    }

    var hasAnyActiveEditingSession: Bool {
        activeEditingSubtitleEditorID != nil
    }

}

extension Notification.Name {
    static let taptionCommitPendingSubtitleTextEdits = Notification.Name(
        "taption.commit_pending_subtitle_text_edits"
    )
}

/// Owner (07-26): the subtitle editor row's speaker badge opens a direct
/// speaker picker. The row cannot reach the view model through the panel's
/// existing callbacks without widening the (concurrently owned) panel
/// signature, so the picked assignment travels over this typed notification;
/// `ContentView` observes it and calls the view model's direct setter.
/// Speaker assignment must never change subtitle timing, text or row count —
/// the payload carries only identity plus the picked speaker.
nonisolated enum SubtitleRowSpeakerAssignmentNotification {
    static let name = Notification.Name("taption.assign_subtitle_row_speaker")
    static let segmentIDKey = "segment_id"
    static let speakerIDKey = "speaker_id"
    static let lineIndexKey = "line_index"
    static let lineCountKey = "line_count"

    struct Payload: Equatable {
        let segmentID: UUID
        let speakerID: String?
        let lineIndex: Int?
        let lineCount: Int?
    }

    static func userInfo(
        segmentID: UUID,
        speakerID: String?,
        lineIndex: Int?,
        lineCount: Int?
    ) -> [String: Any] {
        var userInfo: [String: Any] = [segmentIDKey: segmentID]
        if let speakerID {
            userInfo[speakerIDKey] = speakerID
        }
        if let lineIndex {
            userInfo[lineIndexKey] = lineIndex
        }
        if let lineCount {
            userInfo[lineCountKey] = lineCount
        }
        return userInfo
    }

    static func payload(from userInfo: [AnyHashable: Any]?) -> Payload? {
        guard let userInfo,
              let segmentID = userInfo[segmentIDKey] as? UUID else {
            return nil
        }
        return Payload(
            segmentID: segmentID,
            speakerID: userInfo[speakerIDKey] as? String,
            lineIndex: userInfo[lineIndexKey] as? Int,
            lineCount: userInfo[lineCountKey] as? Int
        )
    }
}
