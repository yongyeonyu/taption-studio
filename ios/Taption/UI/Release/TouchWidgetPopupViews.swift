import SwiftUI

struct EditorTapDismissOverlay: View {
    let onDismiss: () -> Void

    var body: some View {
        Color.black.opacity(0.001)
            .contentShape(Rectangle())
            .onTapGesture(perform: onDismiss)
            .accessibilityHidden(true)
    }
}

struct SubtitleSplitPopupInteractionFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect?

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        guard let next = nextValue() else { return }
        value = value.map { $0.union(next) } ?? next
    }
}

extension View {
    /// Owner ("편집모드에서 마커 추가 창이 키보드 때문에 가림. 위로 올려줘"): the
    /// marker popups opened from the ruler and the playhead knob are laid out in
    /// the SAME keyboard-free rect `TouchWidgetPopupContainer` already uses, so a
    /// card opened while the edit-mode keyboard is up is clamped to that rect and
    /// centered in it — its bottom edge clears the keyboard's top edge by
    /// `keyboardGap` instead of sliding behind it.
    ///
    /// `availableRect` is the whole container when no software keyboard is
    /// measured, so the resting placement is unchanged.
    func taptionMarkerPopupKeyboardPlacement(
        _ policy: TouchWidgetPopupPlacementPolicy
    ) -> some View {
        frame(maxHeight: policy.contentMaxSize.height)
            .position(x: policy.availableRect.midX, y: policy.availableRect.midY)
    }
}

struct PlayheadSliceActionState: Identifiable, Equatable, Sendable {
    let id: UUID
    let segmentID: UUID
    let playheadFrame: Int
    let canSplitClip: Bool

    init(
        segmentID: UUID,
        playheadFrame: Int,
        canSplitClip: Bool,
        id: UUID = UUID()
    ) {
        self.id = id
        self.segmentID = segmentID
        self.playheadFrame = playheadFrame
        self.canSplitClip = canSplitClip
    }
}

struct TouchWidgetEditPopupLayer: View {
    let subtitleSplitDraft: SubtitleSplitDraftState?
    let subtitleMergeProposal: SubtitleSegmentMergeProposal?
    var subtitleMergeKeyboardSelection: SubtitleMergeProposalKeyboardSelection = .mergeSingle
    var showsSubtitleMergeKeyboardNavigation = false
    let subtitleSelectionActionState: SubtitleSegmentSelectionActionState?
    /// Phase 3 (A4 #9 올가미): resolved by the editor only while a selection is
    /// pending, so the row scan never runs when the popup is not presented.
    var subtitleSelectionRangeStepAvailability: SubtitleSegmentSelectionActionState.RangeStepAvailability = .none
    var onStepSubtitleSelectionRange: (Int) -> Void = { _ in }
    let playheadSliceActionState: PlayheadSliceActionState?
    let nleClipMergeProposal: NLEMulticlipTimelinePlanner.ClipMergeProposal?
    let keyboardHeight: CGFloat
    let placementSource: String
    let logsLayout: Bool
    let onCancelSubtitleSplit: () -> Void
    let onSubtitleSplitCursorChanged: (Int) -> Void
    let onConfirmSubtitleSplit: (String, String) -> Void
    let onCancelSubtitleMergeProposal: () -> Void
    let onConfirmSubtitleMerge: (SubtitleMergeStyle) -> Void
    let onConfirmSubtitleOverwrite: () -> Void
    let onConfirmDeleteSubtitleMergeProposal: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onConfirmSubtitleSelectionMerge: (SubtitleMergeStyle) -> Void
    let onConfirmSubtitleSelectionOverwrite: () -> Void
    let onConfirmDeleteSubtitleSelection: () -> Void
    let onCancelPlayheadSliceAction: () -> Void
    let onConfirmPlayheadSliceSubtitleDelete: () -> Void
    let onConfirmPlayheadSliceClipSplit: () -> Void
    let onCancelNLEClipMergeProposal: () -> Void
    let onConfirmNLEClipMerge: () -> Void
    let onConfirmDeleteNLEClipMergeProposal: () -> Void

    var body: some View {
        if let draft = subtitleSplitDraft {
            TouchWidgetPopupContainer(
                kind: "split",
                keyboardHeight: keyboardHeight,
                placementSource: placementSource,
                logsLayout: logsLayout,
                onCancel: onCancelSubtitleSplit
            ) {
                SubtitleSplitPopupView(
                    draft: draft,
                    onCancel: onCancelSubtitleSplit,
                    onCursorChanged: onSubtitleSplitCursorChanged,
                    onSplit: onConfirmSubtitleSplit
                )
            }
        } else if let proposal = subtitleMergeProposal {
            TouchWidgetPopupContainer(
                kind: proposal.presentation == .segmentLongPress ? "selection_merge" : "merge",
                keyboardHeight: keyboardHeight,
                placementSource: placementSource,
                logsLayout: logsLayout,
                onCancel: onCancelSubtitleMergeProposal
            ) {
                SubtitleMergeProposalPopupView(
                    proposal: proposal,
                    keyboardSelection: subtitleMergeKeyboardSelection,
                    showsKeyboardNavigation: showsSubtitleMergeKeyboardNavigation,
                    onMerge: onConfirmSubtitleMerge,
                    onOverwrite: onConfirmSubtitleOverwrite,
                    onDelete: onConfirmDeleteSubtitleMergeProposal,
                    onCancel: onCancelSubtitleMergeProposal
                )
            }
        } else if let selection = subtitleSelectionActionState {
            TouchWidgetPopupContainer(
                kind: "selection_action",
                keyboardHeight: keyboardHeight,
                placementSource: placementSource,
                logsLayout: logsLayout,
                onCancel: onCancelSubtitleSelectionAction
            ) {
                SubtitleSelectionActionPopupView(
                    selection: selection,
                    rangeStepAvailability: subtitleSelectionRangeStepAvailability,
                    onStepRange: onStepSubtitleSelectionRange,
                    onMerge: onConfirmSubtitleSelectionMerge,
                    onOverwrite: onConfirmSubtitleSelectionOverwrite,
                    onDelete: onConfirmDeleteSubtitleSelection
                )
            }
        } else if let actionState = playheadSliceActionState {
            TouchWidgetPopupContainer(
                kind: "playhead_slice_action",
                keyboardHeight: keyboardHeight,
                placementSource: placementSource,
                logsLayout: logsLayout,
                onCancel: onCancelPlayheadSliceAction
            ) {
                PlayheadSliceActionPopupView(
                    actionState: actionState,
                    onDeleteSubtitle: onConfirmPlayheadSliceSubtitleDelete,
                    onSplitClip: onConfirmPlayheadSliceClipSplit
                )
            }
        } else if let proposal = nleClipMergeProposal {
            TouchWidgetPopupContainer(
                kind: "nle_clip_merge",
                keyboardHeight: keyboardHeight,
                placementSource: placementSource,
                logsLayout: logsLayout,
                onCancel: onCancelNLEClipMergeProposal
            ) {
                NLEClipMergeProposalPopupView(
                    proposal: proposal,
                    onMerge: onConfirmNLEClipMerge,
                    onDelete: onConfirmDeleteNLEClipMergeProposal
                )
            }
        }
    }
}

private struct TouchWidgetPopupContainer<Content: View>: View {
    let kind: String
    let keyboardHeight: CGFloat
    let placementSource: String
    let logsLayout: Bool
    let onCancel: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    /// Identity of THIS presentation. Each `kind` occupies its own structural
    /// branch of `TouchWidgetEditPopupLayer`, so the state is created once when
    /// that popup comes on screen and destroyed when it leaves — which makes the
    /// token the pairing key for the ledger's `presented`/`dismissed` rows.
    @State private var presentationToken = UUID().uuidString

    var body: some View {
        GeometryReader { proxy in
            let policy = TouchWidgetPopupPlacementPolicy(
                containerSize: proxy.size,
                keyboardHeight: keyboardHeight
            )
            let availableRect = policy.availableRect
            let contentMaxSize = policy.contentMaxSize(for: kind)

            ZStack(alignment: .top) {
                if kind != "split" {
                    editorInterfaceSettings.palette.overlayScrim
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onCancel)
                }

                content()
                    .padding(.horizontal, TouchWidgetPopupPlacementPolicy.horizontalInset)
                    .padding(.vertical, TouchWidgetPopupPlacementPolicy.verticalInset)
                    .frame(
                        maxWidth: contentMaxSize.width,
                        maxHeight: contentMaxSize.height
                    )
                    .clipped()
                    .position(
                        x: availableRect.midX,
                        y: availableRect.midY
                    )
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panel.touch_widget_popup")
            .onAppear {
                UIPopupLifecycleLedger.shared.recordPresented(
                    popupKind: kind,
                    presentationToken: presentationToken,
                    keyboardHeight: keyboardHeight
                )
                logLayout(
                    reason: "appear",
                    policy: policy,
                    contentMaxSize: contentMaxSize
                )
            }
            .onDisappear {
                UIPopupLifecycleLedger.shared.recordDismissed(
                    popupKind: kind,
                    presentationToken: presentationToken,
                    keyboardHeight: keyboardHeight
                )
            }
            .onChange(of: layoutSignature(policy: policy, contentMaxSize: contentMaxSize)) { _, _ in
                logLayout(
                    reason: "changed",
                    policy: policy,
                    contentMaxSize: contentMaxSize
                )
            }
        }
    }

    private func layoutSignature(
        policy: TouchWidgetPopupPlacementPolicy,
        contentMaxSize: CGSize
    ) -> String {
        [
            kind,
            placementSource,
            String(format: "%.1f", policy.containerSize.width),
            String(format: "%.1f", policy.containerSize.height),
            String(format: "%.1f", policy.keyboardHeight),
            String(format: "%.1f", policy.availableRect.height),
            String(format: "%.1f", contentMaxSize.width),
            String(format: "%.1f", contentMaxSize.height)
        ].joined(separator: "|")
    }

    private func logLayout(
        reason: String,
        policy: TouchWidgetPopupPlacementPolicy,
        contentMaxSize: CGSize
    ) {
        guard logsLayout else { return }
        AutomationLogger.shared.log(
            "touch_widget_popup_layout",
            fields: [
                "reason": .string(reason),
                "popup_kind": .string(kind),
                "placement_source": .string(placementSource),
                "keyboard_height": .double(Double(policy.keyboardHeight)),
                "effective_keyboard_height": .double(Double(policy.sanitizedKeyboardHeight)),
                "container_already_keyboard_reduced": .bool(policy.treatsContainerAsAlreadyKeyboardReduced),
                "container_width": .double(Double(policy.containerSize.width)),
                "container_height": .double(Double(policy.containerSize.height)),
                "available_rect_x": .double(Double(policy.availableRect.origin.x)),
                "available_rect_y": .double(Double(policy.availableRect.origin.y)),
                "available_rect_width": .double(Double(policy.availableRect.size.width)),
                "available_rect_height": .double(Double(policy.availableRect.size.height)),
                "popup_rect_x": .double(Double(max(0, (policy.availableRect.width - contentMaxSize.width) / 2))),
                "popup_rect_y": .double(Double(max(0, (policy.availableRect.height - contentMaxSize.height) / 2))),
                "popup_rect_width": .double(Double(contentMaxSize.width)),
                "popup_rect_height": .double(Double(contentMaxSize.height)),
                "clamped_by_keyboard": .bool(policy.isClampedByKeyboard)
            ]
        )
    }
}

struct SubtitleSplitPopupView: View {
    let draft: SubtitleSplitDraftState
    let onCancel: () -> Void
    let onCursorChanged: (Int) -> Void
    let onSplit: (String, String) -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var cursor: Int

    init(
        draft: SubtitleSplitDraftState,
        onCancel: @escaping () -> Void,
        onCursorChanged: @escaping (Int) -> Void,
        onSplit: @escaping (String, String) -> Void
    ) {
        self.draft = draft
        self.onCancel = onCancel
        self.onCursorChanged = onCursorChanged
        self.onSplit = onSplit
        _cursor = State(initialValue: draft.textCursor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(appUILocalization.text(AppUIStrings.splitSubtitleTitle))
                    .font(.system(
                        size: TaptionControlMetrics.popupTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    .accessibilityIdentifier("popup.subtitle_split")
                Spacer()
            }

            SubtitleTextSliceControlView(
                originalText: draft.originalText,
                cursor: $cursor,
                controlHeight: 68
            )
                .disabled(draft.originalText.count <= 1)

            HStack {
                Button("<") {
                    moveCursor(by: -1)
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(canMoveLeft ? 0.92 : 0.26))
                .frame(width: 44, height: TaptionControlMetrics.textButtonVisibleHeight)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                    .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                )
                .padding(.vertical, (TaptionControlMetrics.minimumTouchTargetHeight - TaptionControlMetrics.textButtonVisibleHeight) / 2)
                .disabled(!canMoveLeft)

                Button(">") {
                    moveCursor(by: 1)
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(canMoveRight ? 0.92 : 0.26))
                .frame(width: 44, height: TaptionControlMetrics.textButtonVisibleHeight)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                    .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                )
                .padding(.vertical, (TaptionControlMetrics.minimumTouchTargetHeight - TaptionControlMetrics.textButtonVisibleHeight) / 2)
                .disabled(!canMoveRight)

                Spacer()
                Button(appUILocalization.text("Cancel"), action: onCancel)
                    .buttonStyle(.plain)
                    .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
                    .padding(.horizontal, TaptionControlMetrics.textButtonHorizontalPadding)
                    .frame(height: TaptionControlMetrics.textButtonVisibleHeight)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                            .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                    )
                    .padding(
                        .vertical,
                        (TaptionControlMetrics.minimumTouchTargetHeight
                            - TaptionControlMetrics.textButtonVisibleHeight) / 2
                    )
                    .accessibilityIdentifier("button.subtitle_split.cancel")

                Button(appUILocalization.text(AppUIStrings.splitSubtitleConfirmTitle)) {
                    onSplit(currentParts.left, currentParts.right)
                }
                .buttonStyle(.plain)
                .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .padding(.horizontal, TaptionControlMetrics.textButtonHorizontalPadding)
                .frame(height: TaptionControlMetrics.textButtonVisibleHeight)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .padding(.vertical, (TaptionControlMetrics.minimumTouchTargetHeight - TaptionControlMetrics.textButtonVisibleHeight) / 2)
                .disabled(currentParts.left.isEmpty && currentParts.right.isEmpty)
                .opacity((currentParts.left.isEmpty && currentParts.right.isEmpty) ? 0.55 : 1)
                .accessibilityIdentifier("button.subtitle_split.confirm")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .contentShape(Rectangle())
        .background {
            GeometryReader { popupProxy in
                Color.clear.preference(
                    key: SubtitleSplitPopupInteractionFramePreferenceKey.self,
                    value: popupProxy.frame(in: .global)
                )
            }
        }
        .accessibilityElement(children: .contain)
        .onChange(of: cursor) { _, _ in
            onCursorChanged(cursor)
        }
        .onChange(of: draft.textCursor) { _, newCursor in
            if cursor != newCursor {
                cursor = newCursor
            }
        }
    }

    private var currentParts: SubtitleTextSliceParts {
        SubtitleTextSlice.parts(in: draft.originalText, at: cursor)
    }

    private var canMoveLeft: Bool {
        cursor > 0
    }

    private var canMoveRight: Bool {
        cursor < draft.originalText.count
    }

    private func moveCursor(by offset: Int) {
        cursor = SubtitleTextSlice.characterSplitIndex(in: draft.originalText, near: cursor + offset)
    }
}

struct SubtitleActionGridButton: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let title: String
    let background: Color
    let enabled: Bool
    let accessibilityID: String
    var showsKeyboardBorder = false
    var isKeyboardFocused = false
    let action: () -> Void

    @State private var isProcessing = false

    var body: some View {
        Button(action: performAction) {
            ZStack {
                Text(title)
                    .font(TaptionButtonFamily.touchWidgetAction.metrics.font())
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                if isProcessing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(editorInterfaceSettings.palette.accentOnPrimary)
                        .scaleEffect(0.62)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 10)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
        }
            .buttonStyle(
                SubtitleActionGridButtonStyle(
                    palette: editorInterfaceSettings.palette,
                    background: background,
                    enabled: enabled,
                    isProcessing: isProcessing
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(
                        editorInterfaceSettings.palette.chromeOutline(1).opacity(
                            isKeyboardFocused ? 1 : (showsKeyboardBorder ? 0.48 : 0)
                        ),
                        lineWidth: isKeyboardFocused ? 3 : 1
                    )
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            // Owner (build 38) button audit: the split popup's own Cancel/OK
            // already bought a 44pt finger target with symmetric outer padding
            // while these grid actions — the same family, in the same popups —
            // shipped a 36pt one. One family, one target.
            .taptionButtonFamilyHitTarget(.touchWidgetAction)
            .disabled(!enabled || isProcessing)
            .accessibilityIdentifier(accessibilityID)
    }

    private func performAction() {
        guard enabled, !isProcessing else { return }
        withAnimation(.easeOut(duration: 0.08)) {
            isProcessing = true
        }
        action()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 120_000_000)
            isProcessing = false
        }
    }
}

/// Phase 3 (A4 #9 올가미): compact chevron control that moves the moving edge of
/// a multi-segment selection one row. Reuses `SubtitleActionGridButtonStyle` so
/// it reads as part of the existing selection popup rather than new chrome.
private struct SubtitleSelectionRangeStepButton: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let systemName: String
    let background: Color
    let enabled: Bool
    let accessibilityLabel: String
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: performAction) {
            Image(systemName: systemName)
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .semibold
                ))
                .frame(width: 56)
                .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
        }
        .buttonStyle(
            SubtitleActionGridButtonStyle(
                palette: editorInterfaceSettings.palette,
                background: background,
                enabled: enabled,
                isProcessing: false
            )
        )
        .taptionButtonFamilyHitTarget(.touchWidgetAction)
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityID)
    }

    private func performAction() {
        guard enabled else { return }
        action()
    }
}

private struct SubtitleActionGridButtonStyle: ButtonStyle {
    let palette: EditorChromePalette
    let background: Color
    let enabled: Bool
    let isProcessing: Bool

    func makeBody(configuration: Configuration) -> some View {
        let active = configuration.isPressed || isProcessing
        configuration.label
            .foregroundStyle(palette.accentOnPrimary.opacity(enabled ? 1 : 0.5))
            .background(background.opacity(enabled ? (active ? 0.78 : 1) : 0.48))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(palette.chromeOutline(0.95).opacity(active ? 1 : 0), lineWidth: 2)
            )
            .scaleEffect(active ? 0.96 : 1)
            .brightness(active ? -0.06 : 0)
            .opacity(enabled ? 1 : 0.62)
            .animation(.easeOut(duration: 0.08), value: active)
    }
}

struct SubtitleMergeProposalPopupView: View {
    let proposal: SubtitleSegmentMergeProposal
    var keyboardSelection: SubtitleMergeProposalKeyboardSelection = .mergeSingle
    var showsKeyboardNavigation = false
    let onMerge: (SubtitleMergeStyle) -> Void
    let onOverwrite: () -> Void
    let onDelete: () -> Void
    var onCancel: () -> Void = {}

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let menuState = SubtitleMergeProposalActionMenuState.resolve(from: proposal)
        if proposal.presentation == .overwriteSweep {
            HStack(spacing: 8) {
                SubtitleActionGridButton(
                    title: AppUIStrings.segmentSelectionActionOverwriteTitle,
                    background: editorInterfaceSettings.palette.accentWarning.opacity(0.92),
                    enabled: menuState.overwriteEnabled,
                    accessibilityID: "button.subtitle_merge.overwrite",
                    showsKeyboardBorder: showsKeyboardNavigation,
                    isKeyboardFocused: showsKeyboardNavigation,
                    action: onOverwrite
                )
                SubtitleActionGridButton(
                    title: AppUIStrings.subtitleStyleCancelTitle,
                    background: editorInterfaceSettings.palette.toolbarBackground,
                    enabled: true,
                    accessibilityID: "button.subtitle_merge.cancel",
                    showsKeyboardBorder: false,
                    isKeyboardFocused: false,
                    action: onCancel
                )
            }
            .padding(16)
            .frame(maxWidth: 360)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .contentShape(Rectangle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.subtitle_overwrite_sweep")
        } else {
            VStack(spacing: 8) {
            HStack(spacing: 8) {
                SubtitleActionGridButton(
                    title: AppUIStrings.mergeProposalMerge1Title,
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill,
                    enabled: menuState.mergeEnabled,
                    accessibilityID: "button.subtitle_merge.merge1",
                    showsKeyboardBorder: showsKeyboardNavigation,
                    isKeyboardFocused: showsKeyboardNavigation && keyboardSelection == .mergeSingle,
                    action: { onMerge(.singleLine) }
                )
                SubtitleActionGridButton(
                    title: AppUIStrings.segmentSelectionActionOverwriteTitle,
                    background: editorInterfaceSettings.palette.accentWarning.opacity(0.92),
                    enabled: menuState.overwriteEnabled,
                    accessibilityID: "button.subtitle_merge.overwrite",
                    showsKeyboardBorder: showsKeyboardNavigation,
                    isKeyboardFocused: showsKeyboardNavigation && keyboardSelection == .overwrite,
                    action: onOverwrite
                )
            }
            HStack(spacing: 8) {
                SubtitleActionGridButton(
                    title: AppUIStrings.mergeProposalMerge2Title,
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill,
                    enabled: menuState.mergeEnabled,
                    accessibilityID: "button.subtitle_merge.merge2",
                    showsKeyboardBorder: showsKeyboardNavigation,
                    isKeyboardFocused: showsKeyboardNavigation && keyboardSelection == .mergeMulti,
                    action: { onMerge(.multiLine) }
                )
                SubtitleActionGridButton(
                    title: AppUIStrings.segmentSelectionActionDeleteTitle,
                    background: editorInterfaceSettings.palette.destructiveAccent.opacity(0.92),
                    enabled: menuState.deleteEnabled,
                    accessibilityID: "button.subtitle_merge.delete",
                    showsKeyboardBorder: showsKeyboardNavigation,
                    isKeyboardFocused: showsKeyboardNavigation && keyboardSelection == .delete,
                    action: onDelete
                )
            }
        }
            .padding(16)
            .frame(maxWidth: 360)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .contentShape(Rectangle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.subtitle_merge")
        }
    }

}

enum SubtitleMergeProposalKeyboardSelection: Int, CaseIterable, Equatable, Sendable {
    case mergeSingle
    case overwrite
    case mergeMulti
    case delete

    private var row: Int {
        switch self {
        case .mergeSingle, .overwrite: return 0
        case .mergeMulti, .delete: return 1
        }
    }

    private var column: Int {
        switch self {
        case .mergeSingle, .mergeMulti: return 0
        case .overwrite, .delete: return 1
        }
    }

    static func selection(row: Int, column: Int) -> Self {
        switch (row, column) {
        case (0, 1): return .overwrite
        case (1, 0): return .mergeMulti
        case (1, 1): return .delete
        default: return .mergeSingle
        }
    }

    func moved(
        horizontal: Int,
        vertical: Int,
        menuState: SubtitleMergeProposalActionMenuState
    ) -> Self {
        let next = Self.selection(
            row: min(1, max(0, row + vertical.signum())),
            column: min(1, max(0, column + horizontal.signum()))
        )
        return menuState.isEnabled(next) ? next : self
    }
}

struct SubtitleMergeProposalActionMenuState: Equatable, Sendable {
    let mergeEnabled: Bool
    let overwriteEnabled: Bool
    let deleteEnabled: Bool

    static func resolve(from proposal: SubtitleSegmentMergeProposal) -> SubtitleMergeProposalActionMenuState {
        SubtitleMergeProposalActionMenuState(
            mergeEnabled: proposal.allowsMerge,
            overwriteEnabled: proposal.allowsOverwrite,
            deleteEnabled: proposal.allowsDelete
        )
    }

    func isEnabled(_ selection: SubtitleMergeProposalKeyboardSelection) -> Bool {
        switch selection {
        case .mergeSingle, .mergeMulti:
            return mergeEnabled
        case .overwrite:
            return overwriteEnabled
        case .delete:
            return deleteEnabled
        }
    }
}

struct SubtitleSelectionActionPopupView: View {
    let selection: SubtitleSegmentSelectionActionState
    /// Phase 3 (A4 #9 올가미): whether the moving edge of the range can still
    /// travel one more row left / right. Resolved by the presenting editor,
    /// which owns the subtitle rows.
    var rangeStepAvailability: SubtitleSegmentSelectionActionState.RangeStepAvailability = .none
    var onStepRange: (Int) -> Void = { _ in }
    let onMerge: (SubtitleMergeStyle) -> Void
    let onOverwrite: () -> Void
    let onDelete: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let menuState = SubtitleSelectionActionMenuState.resolve(from: selection)
        VStack(spacing: 8) {
            // 올가미 range control + live selection count. The lasso special
            // button seeds a two-row range and the popup is modal, so this row
            // is the only place the range can be grown / shrunk after entering
            // the interaction; it doubles as the "N selected" readout for both
            // the button path and the long-press drag path.
            HStack(spacing: 8) {
                SubtitleSelectionRangeStepButton(
                    systemName: "chevron.left",
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill.opacity(0.72),
                    enabled: rangeStepAvailability.canStepBackward,
                    accessibilityLabel: appUILocalization.text(
                        AppUIStrings.segmentSelectionActionRangeBackwardTitle
                    ),
                    accessibilityID: "button.subtitle_selection_action.range_backward",
                    action: { onStepRange(-1) }
                )
                Text(
                    appUILocalization.text(
                        AppUIStrings.segmentSelectionActionCountFormat,
                        replacements: ["{count}": String(selection.selectionCount)]
                    )
                )
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("label.subtitle_selection_action.count")
                .accessibilityValue(String(selection.selectionCount))
                SubtitleSelectionRangeStepButton(
                    systemName: "chevron.right",
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill.opacity(0.72),
                    enabled: rangeStepAvailability.canStepForward,
                    accessibilityLabel: appUILocalization.text(
                        AppUIStrings.segmentSelectionActionRangeForwardTitle
                    ),
                    accessibilityID: "button.subtitle_selection_action.range_forward",
                    action: { onStepRange(1) }
                )
            }
            HStack(spacing: 8) {
                SubtitleActionGridButton(
                    title: AppUIStrings.mergeProposalMerge1Title,
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill,
                    enabled: menuState.mergeEnabled,
                    accessibilityID: "button.subtitle_selection_action.merge1",
                    action: { onMerge(.singleLine) }
                )
                SubtitleActionGridButton(
                    title: AppUIStrings.segmentSelectionActionOverwriteTitle,
                    background: editorInterfaceSettings.palette.accentWarning.opacity(0.92),
                    enabled: menuState.overwriteEnabled,
                    accessibilityID: "button.subtitle_selection_action.overwrite",
                    action: onOverwrite
                )
            }
            HStack(spacing: 8) {
                SubtitleActionGridButton(
                    title: AppUIStrings.mergeProposalMerge2Title,
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill,
                    enabled: menuState.mergeEnabled,
                    accessibilityID: "button.subtitle_selection_action.merge2",
                    action: { onMerge(.multiLine) }
                )
                SubtitleActionGridButton(
                    title: AppUIStrings.segmentSelectionActionDeleteTitle,
                    background: editorInterfaceSettings.palette.destructiveAccent.opacity(0.92),
                    enabled: menuState.deleteEnabled,
                    accessibilityID: "button.subtitle_selection_action.delete",
                    action: onDelete
                )
            }
        }
        .padding(16)
        .frame(maxWidth: 360)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.subtitle_selection_actions")
    }
}

struct SubtitleSelectionActionMenuState: Equatable, Sendable {
    let mergeEnabled: Bool
    let overwriteEnabled: Bool
    let deleteEnabled: Bool

    static func resolve(from selection: SubtitleSegmentSelectionActionState) -> SubtitleSelectionActionMenuState {
        SubtitleSelectionActionMenuState(
            mergeEnabled: selection.allowsMerge,
            overwriteEnabled: selection.allowsOverwrite,
            deleteEnabled: !selection.orderedDeleteSegmentIDs.isEmpty
        )
    }
}

struct PlayheadSliceActionPopupView: View {
    let actionState: PlayheadSliceActionState
    let onDeleteSubtitle: () -> Void
    let onSplitClip: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(spacing: 8) {
            SubtitleActionGridButton(
                title: AppUIStrings.playheadSliceActionDeleteSubtitleTitle,
                background: editorInterfaceSettings.palette.destructiveAccent.opacity(0.92),
                enabled: true,
                accessibilityID: "button.playhead_slice_action.delete_subtitle",
                action: onDeleteSubtitle
            )
            SubtitleActionGridButton(
                title: AppUIStrings.playheadSliceActionSplitClipTitle,
                background: editorInterfaceSettings.palette.accentPrimaryStrongFill,
                enabled: actionState.canSplitClip,
                accessibilityID: "button.playhead_slice_action.split_clip",
                action: onSplitClip
            )
        }
        .padding(16)
        .frame(maxWidth: 320)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.playhead_slice_actions")
    }
}

struct NLEClipMergeProposalPopupView: View {
    let proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal
    let onMerge: () -> Void
    let onDelete: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let menuState = NLEClipMergeProposalActionMenuState.resolve(from: proposal)
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SubtitleActionGridButton(
                    title: AppUIStrings.mergeProposalMerge1Title,
                    background: editorInterfaceSettings.palette.accentPrimaryStrongFill,
                    enabled: menuState.mergeEnabled,
                    accessibilityID: "button.nle_clip_merge.merge",
                    action: onMerge
                )
                SubtitleActionGridButton(
                    title: AppUIStrings.segmentSelectionActionDeleteTitle,
                    background: editorInterfaceSettings.palette.destructiveAccent.opacity(0.92),
                    enabled: menuState.deleteEnabled,
                    accessibilityID: "button.nle_clip_merge.delete",
                    action: onDelete
                )
            }
        }
        .padding(16)
        .frame(maxWidth: 360)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.nle_clip_merge")
    }
}

nonisolated struct NLEClipMergeProposalActionMenuState: Equatable, Sendable {
    let mergeEnabled: Bool
    let deleteEnabled: Bool

    static func resolve(
        from proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal
    ) -> NLEClipMergeProposalActionMenuState {
        NLEClipMergeProposalActionMenuState(
            mergeEnabled: proposal.allowsMerge,
            deleteEnabled: true
        )
    }
}

struct SubtitleTimeEditDraftState: Equatable {
    let segmentID: UUID
    let segmentIndex: Int?
    let startTime: TimeInterval
    let endTime: TimeInterval
    let fps: Double
    let totalFrames: Int
    let displayFormat: EditorInterfaceSettings.SubtitleTimeDisplayFormat
}

struct SubtitleTimeEditPopupView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let draft: SubtitleTimeEditDraftState
    let onPreview: (
        _ startFrame: Int,
        _ endFrame: Int,
        _ movesFollowingSegments: Bool,
        _ lastEditedEdge: SubtitleTimeEditedEdge
    ) -> Void
    let onApply: (
        _ startFrame: Int,
        _ endFrame: Int,
        _ movesFollowingSegments: Bool,
        _ lastEditedEdge: SubtitleTimeEditedEdge
    ) -> Void

    @State private var startMinutesText: String
    @State private var startSecondsText: String
    @State private var startCentisecondsText: String
    @State private var endMinutesText: String
    @State private var endSecondsText: String
    @State private var endCentisecondsText: String
    @State private var startFrameText: String
    @State private var endFrameText: String
    @State private var displayFormat: EditorInterfaceSettings.SubtitleTimeDisplayFormat
    @State private var startIsNegative: Bool
    @State private var endIsNegative: Bool
    @State private var lastEditedEdge: SubtitleTimeEditedEdge = .start
    // Owner M: when on, Apply moves the selected segment as a whole and shifts
    // every following subtitle by the same delta (ripple).
    @State private var movesFollowingSegments = false

    init(
        draft: SubtitleTimeEditDraftState,
        onPreview: @escaping (
            _ startFrame: Int,
            _ endFrame: Int,
            _ movesFollowingSegments: Bool,
            _ lastEditedEdge: SubtitleTimeEditedEdge
        ) -> Void,
        onApply: @escaping (
            _ startFrame: Int,
            _ endFrame: Int,
            _ movesFollowingSegments: Bool,
            _ lastEditedEdge: SubtitleTimeEditedEdge
        ) -> Void
    ) {
        self.draft = draft
        self.onPreview = onPreview
        self.onApply = onApply
        let startParts = SubtitleTimeEditing.split(abs(draft.startTime))
        let endParts = SubtitleTimeEditing.split(abs(draft.endTime))
        _startMinutesText = State(initialValue: String(startParts.minutes))
        _startSecondsText = State(initialValue: String(startParts.seconds))
        _startCentisecondsText = State(initialValue: String(startParts.centiseconds))
        _endMinutesText = State(initialValue: String(endParts.minutes))
        _endSecondsText = State(initialValue: String(endParts.seconds))
        _endCentisecondsText = State(initialValue: String(endParts.centiseconds))
        _startFrameText = State(
            initialValue: String(SubtitleTimeEditing.signedFrame(
                for: draft.startTime,
                fps: draft.fps
            ))
        )
        _endFrameText = State(
            initialValue: String(SubtitleTimeEditing.signedFrame(
                for: draft.endTime,
                fps: draft.fps
            ))
        )
        _displayFormat = State(initialValue: draft.displayFormat)
        _startIsNegative = State(initialValue: draft.startTime < 0)
        _endIsNegative = State(initialValue: draft.endTime < 0)
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = PopupViewportPolicy.subtitleTimeEditLayout(
                compact: horizontalSizeClass == .compact,
                viewport: proxy.size
            )
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.vertical, showsIndicators: layout.contentScrolls) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(appUILocalization.text(AppUIStrings.subtitleTimeEditTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.screenTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                            .padding(.bottom, 2)

                        if let segmentIndex = draft.segmentIndex {
                            Text("\(appUILocalization.text(AppUIStrings.voiceInputSpeechSegmentTitle)) #\(segmentIndex)")
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.76))
                        }

                        HStack(spacing: 0) {
                            displayFormatButton(
                                title: appUILocalization.text(AppUIStrings.subtitleTimeEditTimeModeTitle),
                                format: .clock
                            )
                            displayFormatButton(
                                title: appUILocalization.text(AppUIStrings.subtitleTimeEditFrameModeTitle),
                                format: .frame
                            )
                        }
                        .accessibilityIdentifier("picker.subtitle_time_edit.format")

                        Group {
                            if layout.usesVerticalEditorRows {
                                VStack(alignment: .leading, spacing: 12) {
                                    timeEditorRows
                                }
                            } else {
                                HStack(alignment: .top, spacing: 20) {
                                    timeEditorRows
                                }
                            }
                        }

                        Button {
                            movesFollowingSegments.toggle()
                            publishPreview()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: movesFollowingSegments ? "checkmark.square.fill" : "square")
                                    .font(.system(
                                        size: TaptionTypographyMetrics.standardIconSize,
                                        weight: .semibold
                                    ))
                                    .foregroundStyle(movesFollowingSegments ? editorInterfaceSettings.palette.accentPrimary : editorInterfaceSettings.palette.chromeInk(0.6))
                                Text(appUILocalization.text(AppUIStrings.subtitleTimeEditRippleToggleTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.bodyFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleTimeEditRippleToggleTitle))
                        .accessibilityValue(movesFollowingSegments ? "on" : "off")
                        .accessibilityIdentifier("toggle.subtitle_time_edit.ripple")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Button(appUILocalization.text(AppUIStrings.subtitleTimeEditApplyTitle)) {
                    apply()
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.accentPrimary.opacity(0.96))
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .accessibilityIdentifier("button.subtitle_time_edit.apply")
            }
            .padding(layout.panelInset)
            .frame(
                width: layout.panelSize.width,
                height: layout.panelSize.height,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            // Keep the card's input region bounded to the visible card. The
            // surrounding full-screen scrim must receive outside taps so it
            // can cancel the live draft without creating Undo/save history.
            .contentShape(Rectangle())
            .onTapGesture {}
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.subtitle_time_edit")
            .onAppear(perform: publishPreview)
            .onChange(of: startMinutesText) { _, _ in
                clockFieldChanged(edge: .start)
            }
            .onChange(of: startSecondsText) { _, _ in
                clockFieldChanged(edge: .start)
            }
            .onChange(of: startCentisecondsText) { _, _ in
                clockFieldChanged(edge: .start)
            }
            .onChange(of: endMinutesText) { _, _ in
                clockFieldChanged(edge: .end)
            }
            .onChange(of: endSecondsText) { _, _ in
                clockFieldChanged(edge: .end)
            }
            .onChange(of: endCentisecondsText) { _, _ in
                clockFieldChanged(edge: .end)
            }
            .onChange(of: startFrameText) { _, _ in
                frameFieldChanged(edge: .start)
            }
            .onChange(of: endFrameText) { _, _ in
                frameFieldChanged(edge: .end)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    @ViewBuilder
    private var timeEditorRows: some View {
        if displayFormat == .clock {
            timeEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditStartTitle),
                edge: .start,
                isNegative: $startIsNegative,
                minuteText: $startMinutesText,
                secondText: $startSecondsText,
                centiText: $startCentisecondsText,
                onChangeMinute: { delta in
                    applyStartCentisecondDelta(delta * 6_000)
                },
                onChangeSecond: { delta in
                    applyStartCentisecondDelta(delta * 100)
                },
                onChangeCenti: { delta in
                    applyStartCentisecondDelta(delta)
                }
            )

            timeEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditEndTitle),
                edge: .end,
                isNegative: $endIsNegative,
                minuteText: $endMinutesText,
                secondText: $endSecondsText,
                centiText: $endCentisecondsText,
                onChangeMinute: { delta in
                    applyEndCentisecondDelta(delta * 6_000)
                },
                onChangeSecond: { delta in
                    applyEndCentisecondDelta(delta * 100)
                },
                onChangeCenti: { delta in
                    applyEndCentisecondDelta(delta)
                }
            )
        } else {
            frameEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditStartTitle),
                valueText: $startFrameText,
                onChange: { delta in
                    applyFrameDelta(delta, to: $startFrameText, edge: .start)
                }
            )
            frameEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditEndTitle),
                valueText: $endFrameText,
                onChange: { delta in
                    applyFrameDelta(delta, to: $endFrameText, edge: .end)
                }
            )
        }
    }

    private func displayFormatButton(
        title: String,
        format: EditorInterfaceSettings.SubtitleTimeDisplayFormat
    ) -> some View {
        Button {
            switchDisplayFormat(to: format)
        } label: {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(
                    displayFormat == format
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.chromeInk(0.78)
                )
                .frame(maxWidth: .infinity)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(
                    displayFormat == format
                        ? editorInterfaceSettings.palette.accentPrimary
                        : editorInterfaceSettings.palette.chromeWash(0.055)
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    Rectangle()
                        .stroke(
                            editorInterfaceSettings.palette.accentPrimary.opacity(0.45),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(
            format == .clock
                ? "button.subtitle_time_edit.format.time"
                : "button.subtitle_time_edit.format.frame"
        )
    }

    private func switchDisplayFormat(
        to nextFormat: EditorInterfaceSettings.SubtitleTimeDisplayFormat
    ) {
        guard nextFormat != displayFormat else { return }
        switch nextFormat {
        case .frame:
            startFrameText = String(frameFromClock(edge: .start))
            endFrameText = String(frameFromClock(edge: .end))
        case .clock:
            setStartComponents(
                fromTime: SubtitleTimeEditing.signedTime(
                    for: Int(startFrameText) ?? 0,
                    fps: draft.fps
                )
            )
            setEndComponents(
                fromTime: SubtitleTimeEditing.signedTime(
                    for: Int(endFrameText) ?? 0,
                    fps: draft.fps
                )
            )
        }
        displayFormat = nextFormat
        // Mode conversion rewrites the backing fields programmatically. Their
        // onChange handlers are gated by the previous mode during this update,
        // so publish the converted draft explicitly for the retained segment
        // surfaces before the next user input.
        publishPreview()
    }

    private func frameEditRow(
        title: String,
        valueText: Binding<String>,
        onChange: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

            timeStepperField(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditFrameModeTitle)
                    .uppercased(),
                valueText: valueText,
                maxDigits: 10,
                allowsSign: true,
                onIncrease: { onChange(1) },
                onDecrease: { onChange(-1) }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func timeEditRow(
        title: String,
        edge: SubtitleTimeEditedEdge,
        isNegative: Binding<Bool>,
        minuteText: Binding<String>,
        secondText: Binding<String>,
        centiText: Binding<String>,
        onChangeMinute: @escaping (Int) -> Void,
        onChangeSecond: @escaping (Int) -> Void,
        onChangeCenti: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

            HStack(spacing: 8) {
                Button {
                    isNegative.wrappedValue.toggle()
                    lastEditedEdge = edge
                    publishPreview()
                } label: {
                    Text(isNegative.wrappedValue ? "−" : "+")
                        .font(.system(
                            size: TaptionTypographyMetrics.timecodeFontSize,
                            weight: .bold,
                            design: .monospaced
                        ))
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        .background(editorInterfaceSettings.palette.chromeWash(0.045))
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.accentPrimary.opacity(0.24)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(isNegative.wrappedValue ? "-" : "+")
                timeStepperField(
                    title: "MM",
                    valueText: minuteText,
                    maxDigits: 4,
                    onIncrease: { onChangeMinute(1) },
                    onDecrease: { onChangeMinute(-1) }
                )
                timeStepperField(
                    title: "SS",
                    valueText: secondText,
                    maxDigits: 2,
                    onIncrease: { onChangeSecond(1) },
                    onDecrease: { onChangeSecond(-1) }
                )
                timeStepperField(
                    title: "CC",
                    valueText: centiText,
                    maxDigits: 2,
                    onIncrease: { onChangeCenti(1) },
                    onDecrease: { onChangeCenti(-1) }
                )
            }
        }
    }

    private func timeStepperField(
        title: String,
        valueText: Binding<String>,
        maxDigits: Int,
        allowsSign: Bool = false,
        onIncrease: @escaping () -> Void,
        onDecrease: @escaping () -> Void
    ) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return VStack(spacing: 4) {
            RepeatingStepperButton(systemName: "chevron.up", action: onIncrease)

            TextField(title, text: valueText)
                .font(.system(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.96))
                .multilineTextAlignment(.center)
                .keyboardType(allowsSign ? .numbersAndPunctuation : .numberPad)
                .textFieldStyle(.plain)
                .frame(
                    width: 56,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.accentPrimary.opacity(0.24)
                )
                .onChange(of: valueText.wrappedValue) { _, newValue in
                    valueText.wrappedValue = Self.filterNumericInput(
                        newValue,
                        maxDigits: maxDigits,
                        allowsSign: allowsSign
                    )
                }

            RepeatingStepperButton(systemName: "chevron.down", action: onDecrease)

            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                .frame(height: 12)
        }
    }

    private func apply() {
        let frames = resolvedFrames()
        onApply(
            frames.start,
            frames.end,
            movesFollowingSegments,
            lastEditedEdge
        )
    }

    private func clampComponents(minutes: Int, seconds: Int, centiseconds: Int) -> SubtitleTimeEditing.TimeComponents {
        SubtitleTimeEditing.components(minutes: minutes, seconds: seconds, centiseconds: centiseconds)
    }

    private func centiseconds(for components: SubtitleTimeEditing.TimeComponents) -> Int {
        (components.minutes * 6_000) + (components.seconds * 100) + components.centiseconds
    }

    private func applyStartCentisecondDelta(_ delta: Int) {
        let current = currentStartTimeCentiseconds()
        lastEditedEdge = .start
        setStartComponents(fromSignedCentiseconds: current + delta)
        publishPreview()
    }

    private func applyEndCentisecondDelta(_ delta: Int) {
        let current = currentEndTimeCentiseconds()
        lastEditedEdge = .end
        setEndComponents(fromSignedCentiseconds: current + delta)
        publishPreview()
    }

    private func currentStartTimeCentiseconds() -> Int {
        let magnitude = centiseconds(
            for: currentStartComponents()
        )
        return startIsNegative ? -magnitude : magnitude
    }

    private func currentEndTimeCentiseconds() -> Int {
        let magnitude = centiseconds(
            for: currentEndComponents()
        )
        return endIsNegative ? -magnitude : magnitude
    }

    private func currentStartComponents() -> SubtitleTimeEditing.TimeComponents {
        clampComponents(
            minutes: Int(startMinutesText) ?? 0,
            seconds: Int(startSecondsText) ?? 0,
            centiseconds: Int(startCentisecondsText) ?? 0
        )
    }

    private func currentEndComponents() -> SubtitleTimeEditing.TimeComponents {
        clampComponents(
            minutes: Int(endMinutesText) ?? 0,
            seconds: Int(endSecondsText) ?? 0,
            centiseconds: Int(endCentisecondsText) ?? 0
        )
    }

    private func setStartComponents(fromSignedCentiseconds totalCentiseconds: Int) {
        startIsNegative = totalCentiseconds < 0
        let normalized = SubtitleTimeEditing.components(
            minutes: 0,
            seconds: 0,
            centiseconds: abs(totalCentiseconds)
        )
        startMinutesText = String(normalized.minutes)
        startSecondsText = String(normalized.seconds)
        startCentisecondsText = String(normalized.centiseconds)
    }

    private func setEndComponents(fromSignedCentiseconds totalCentiseconds: Int) {
        endIsNegative = totalCentiseconds < 0
        let normalized = SubtitleTimeEditing.components(
            minutes: 0,
            seconds: 0,
            centiseconds: abs(totalCentiseconds)
        )
        endMinutesText = String(normalized.minutes)
        endSecondsText = String(normalized.seconds)
        endCentisecondsText = String(normalized.centiseconds)
    }

    private func setStartComponents(fromTime time: TimeInterval) {
        startIsNegative = time < 0
        let normalized = SubtitleTimeEditing.split(abs(time))
        startMinutesText = String(normalized.minutes)
        startSecondsText = String(normalized.seconds)
        startCentisecondsText = String(normalized.centiseconds)
    }

    private func setEndComponents(fromTime time: TimeInterval) {
        endIsNegative = time < 0
        let normalized = SubtitleTimeEditing.split(abs(time))
        endMinutesText = String(normalized.minutes)
        endSecondsText = String(normalized.seconds)
        endCentisecondsText = String(normalized.centiseconds)
    }

    private func applyFrameDelta(
        _ delta: Int,
        to binding: Binding<String>,
        edge: SubtitleTimeEditedEdge
    ) {
        lastEditedEdge = edge
        let current = Int(binding.wrappedValue) ?? 0
        binding.wrappedValue = String(current + delta)
        publishPreview()
    }

    private static func filterNumericInput(
        _ raw: String,
        maxDigits: Int,
        allowsSign: Bool = false
    ) -> String {
        let isNegative = allowsSign && raw.hasPrefix("-")
        let digits = raw.filter { $0.isNumber }
        guard !digits.isEmpty else { return isNegative ? "-" : "0" }
        let limited = String(digits.prefix(maxDigits))
        let value = limited.isEmpty ? "0" : limited
        return isNegative ? "-\(value)" : value
    }

    private func frameFromClock(edge: SubtitleTimeEditedEdge) -> Int {
        let centiseconds = edge == .start
            ? currentStartTimeCentiseconds()
            : currentEndTimeCentiseconds()
        let seconds = Double(centiseconds) / 100
        return SubtitleTimeEditing.signedFrame(for: seconds, fps: draft.fps)
    }

    private func resolvedFrames() -> (start: Int, end: Int) {
        let start = displayFormat == .frame
            ? (Int(startFrameText) ?? 0)
            : frameFromClock(edge: .start)
        let requestedEnd = displayFormat == .frame
            ? (Int(endFrameText) ?? (start + 1))
            : frameFromClock(edge: .end)
        return (start, max(start + 1, requestedEnd))
    }

    private func publishPreview() {
        let frames = resolvedFrames()
        onPreview(
            frames.start,
            frames.end,
            movesFollowingSegments,
            lastEditedEdge
        )
    }

    private func clockFieldChanged(edge: SubtitleTimeEditedEdge) {
        guard displayFormat == .clock else { return }
        lastEditedEdge = edge
        publishPreview()
    }

    private func frameFieldChanged(edge: SubtitleTimeEditedEdge) {
        guard displayFormat == .frame else { return }
        let binding = edge == .start ? $startFrameText : $endFrameText
        let filtered = Self.filterNumericInput(
            binding.wrappedValue,
            maxDigits: 10,
            allowsSign: true
        )
        if binding.wrappedValue != filtered {
            binding.wrappedValue = filtered
            return
        }
        lastEditedEdge = edge
        publishPreview()
    }
}

private struct RepeatingStepperButton: View {
    let systemName: String
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var timer: Timer?
    @State private var repeatStartWorkItem: DispatchWorkItem?
    @State private var isPressed = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(
                size: TaptionTypographyMetrics.standardIconSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
            .frame(
                width: TaptionControlMetrics.minimumTouchTargetHeight,
                height: TaptionControlMetrics.minimumTouchTargetHeight
            )
            .background(isPressed ? editorInterfaceSettings.palette.chromeWash(0.18) : Color.clear)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.24)
            )
            .contentShape(Rectangle())
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.easeOut(duration: 0.1), value: isPressed)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed {
                            isPressed = true
                            action() // First tap action
                            startRepeating()
                        }
                    }
                    .onEnded { _ in
                        stopRepeating()
                    }
            )
            .onDisappear {
                stopRepeating()
            }
    }

    private func startRepeating() {
        timer?.invalidate()
        repeatStartWorkItem?.cancel()
        let newTimer = Timer(timeInterval: 0.08, repeats: true) { _ in
            action()
        }
        self.timer = newTimer
        let workItem = DispatchWorkItem {
            guard isPressed else {
                newTimer.invalidate()
                return
            }
            RunLoop.main.add(newTimer, forMode: .common)
            repeatStartWorkItem = nil
        }
        repeatStartWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: workItem)
    }

    private func stopRepeating() {
        isPressed = false
        repeatStartWorkItem?.cancel()
        repeatStartWorkItem = nil
        timer?.invalidate()
        timer = nil
    }
}
