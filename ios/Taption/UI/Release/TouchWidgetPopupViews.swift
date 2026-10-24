import SwiftUI
import UIKit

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
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            HStack {
                Text(appUILocalization.text(AppUIStrings.splitSubtitleTitle))
                    .taptionPopupTextStyle(.title, palette: editorInterfaceSettings.palette)
                    .accessibilityIdentifier("popup.subtitle_split")
                Spacer()
            }

            SubtitleTextSliceControlView(
                originalText: draft.originalText,
                cursor: $cursor,
                controlHeight: 68
            )
                .disabled(draft.originalText.count <= 1)

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Button("<") {
                    moveCursor(by: -1)
                }
                .buttonStyle(.plain)
                .font(TaptionPopupTextRole.action.font)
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
                .font(TaptionPopupTextRole.action.font)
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
                    .font(TaptionPopupTextRole.action.font)
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
                    .padding(.horizontal, TaptionPopupMetrics.contentPadding)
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
                .font(TaptionPopupTextRole.primaryAction.font)
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .padding(.horizontal, TaptionPopupMetrics.contentPadding)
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
                .taptionDisabledAppearance(currentParts.left.isEmpty && currentParts.right.isEmpty)
                .accessibilityIdentifier("button.subtitle_split.confirm")
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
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
                        .padding(.trailing, TaptionDesignMetrics.snugSpacing)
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
                        (isKeyboardFocused
                            ? editorInterfaceSettings.palette.popupButtonSelectionStroke(on: background)
                            : editorInterfaceSettings.palette.chromeOutline(1)).opacity(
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
                    size: TaptionPopupMetrics.iconSlotWidth,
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
            .foregroundStyle(palette.accentOnPrimary)
            .background(background.opacity(active ? 0.78 : 1))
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
                    .stroke(
                        palette.popupButtonSelectionStroke(on: background).opacity(active ? 1 : 0),
                        lineWidth: 2
                    )
            )
            .scaleEffect(active ? 0.96 : 1)
            .brightness(active ? -0.06 : 0)
            .taptionDisabledAppearance(!enabled)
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
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
            .padding(TaptionPopupMetrics.contentPadding)
            .frame(maxWidth: TaptionPopupMetrics.compactCardWidth)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .contentShape(Rectangle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.subtitle_overwrite_sweep")
        } else {
            VStack(spacing: TaptionPopupMetrics.rowSpacing) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
            .padding(TaptionPopupMetrics.contentPadding)
            .frame(maxWidth: TaptionPopupMetrics.compactCardWidth)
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
        VStack(spacing: TaptionPopupMetrics.rowSpacing) {
            // 올가미 range control + live selection count. The lasso special
            // button seeds a two-row range and the popup is modal, so this row
            // is the only place the range can be grown / shrunk after entering
            // the interaction; it doubles as the "N selected" readout for both
            // the button path and the long-press drag path.
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
                    size: TaptionPopupMetrics.bodyFontSize,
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
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.compactCardWidth)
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
        VStack(spacing: TaptionPopupMetrics.rowSpacing) {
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
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.compactCardWidth)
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
        VStack(spacing: TaptionPopupMetrics.rowSpacing) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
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
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.compactCardWidth)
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
    var movesPreviousSubtitles = false
    var movesFollowingSubtitles = true
}

struct SubtitleTimeEditPopupView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let draft: SubtitleTimeEditDraftState
    /// Software-keyboard overlap of the popup layer (the layer ignores the
    /// keyboard safe area). The card fits above it so Apply never covers the
    /// movement toggles (RVD928V250 #8).
    let keyboardHeight: CGFloat
    let onPreview: (
        _ startFrame: Int,
        _ endFrame: Int,
        _ movesPreviousSubtitles: Bool,
        _ movesFollowingSubtitles: Bool
    ) -> Void
    let onApply: (
        _ startFrame: Int,
        _ endFrame: Int,
        _ movesPreviousSubtitles: Bool,
        _ movesFollowingSubtitles: Bool
    ) -> Void

    @State private var startClockText: String
    @State private var endClockText: String
    @State private var startFrameText: String
    @State private var endFrameText: String
    @State private var durationClockText: String
    @State private var durationFrameText: String
    @State private var displayFormat: EditorInterfaceSettings.SubtitleTimeDisplayFormat
    @State private var movesPreviousSubtitles: Bool
    @State private var movesFollowingSubtitles: Bool

    init(
        draft: SubtitleTimeEditDraftState,
        keyboardHeight: CGFloat = 0,
        onPreview: @escaping (
            _ startFrame: Int,
            _ endFrame: Int,
            _ movesPreviousSubtitles: Bool,
            _ movesFollowingSubtitles: Bool
        ) -> Void,
        onApply: @escaping (
            _ startFrame: Int,
            _ endFrame: Int,
            _ movesPreviousSubtitles: Bool,
            _ movesFollowingSubtitles: Bool
        ) -> Void
    ) {
        self.draft = draft
        self.keyboardHeight = keyboardHeight
        self.onPreview = onPreview
        self.onApply = onApply
        _startClockText = State(initialValue: Self.clockText(for: draft.startTime))
        _endClockText = State(initialValue: Self.clockText(for: draft.endTime))
        let startFrame = SubtitleTimeEditing.signedFrame(
            for: draft.startTime,
            fps: draft.fps
        )
        let endFrame = SubtitleTimeEditing.signedFrame(
            for: draft.endTime,
            fps: draft.fps
        )
        _startFrameText = State(
            initialValue: String(startFrame)
        )
        _endFrameText = State(
            initialValue: String(endFrame)
        )
        let durationFrames = max(1, endFrame - startFrame)
        _durationClockText = State(
            initialValue: Self.clockText(
                for: SubtitleTimeEditing.signedTime(for: durationFrames, fps: draft.fps)
            )
        )
        _durationFrameText = State(initialValue: String(durationFrames))
        _displayFormat = State(initialValue: draft.displayFormat)
        _movesPreviousSubtitles = State(initialValue: draft.movesPreviousSubtitles)
        _movesFollowingSubtitles = State(initialValue: draft.movesFollowingSubtitles)
    }

    var body: some View {
        GeometryReader { proxy in
            let keyboardInset = min(max(0, keyboardHeight - Self.outerVerticalPadding), proxy.size.height)
            let layout = PopupViewportPolicy.subtitleTimeEditLayout(
                compact: horizontalSizeClass == .compact,
                viewport: CGSize(
                    width: proxy.size.width,
                    height: max(0, proxy.size.height - keyboardInset)
                )
            )
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                ScrollView(.vertical, showsIndicators: layout.contentScrolls) {
                    VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                        Text(appUILocalization.text(AppUIStrings.subtitleTimeEditTitle))
                            .taptionPopupTextStyle(.title, palette: editorInterfaceSettings.palette)
                            .padding(.bottom, TaptionDesignMetrics.hairlineSpacing)

                        if let segmentIndex = draft.segmentIndex {
                            Text("\(appUILocalization.text(AppUIStrings.voiceInputSpeechSegmentTitle)) #\(segmentIndex)")
                                .taptionPopupTextStyle(.metadata, palette: editorInterfaceSettings.palette)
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

                        SettingsPopupCard {
                            Group {
                                if layout.usesVerticalEditorRows {
                                    VStack(
                                        alignment: .leading,
                                        spacing: TaptionPopupMetrics.sectionSpacing
                                    ) {
                                        timeEditorRows
                                    }
                                } else {
                                    HStack(
                                        alignment: .top,
                                        spacing: TaptionPopupMetrics.contentPadding
                                    ) {
                                        timeEditorRows
                                    }
                                }
                            }
                        }

                        SettingsPopupCard {
                            durationEditorRow
                        }

                        SettingsPopupCard {
                            VStack(
                                alignment: .leading,
                                spacing: TaptionPopupMetrics.rowSpacing
                            ) {
                                movementCheckbox(
                                    title: appUILocalization.text(
                                        AppUIStrings.subtitleTimeEditMovePreviousTitle
                                    ),
                                    isOn: $movesPreviousSubtitles,
                                    accessibilityID: "toggle.subtitle_time_edit.move_previous"
                                )
                                movementCheckbox(
                                    title: appUILocalization.text(
                                        AppUIStrings.subtitleTimeEditMoveFollowingTitle
                                    ),
                                    isOn: $movesFollowingSubtitles,
                                    accessibilityID: "toggle.subtitle_time_edit.move_following"
                                )
                            }
                        }

                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Button(appUILocalization.text(AppUIStrings.subtitleTimeEditApplyTitle)) {
                    apply()
                }
                .buttonStyle(.plain)
                .taptionPopupTextStyle(.primaryAction, palette: editorInterfaceSettings.palette)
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
            .padding(.bottom, keyboardInset)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.subtitle_time_edit")
            .onAppear(perform: publishPreview)
            // A tap into a time field replaces its value instead of dropping
            // the caret mid-string and mixing old and new digits.
            .onReceive(
                NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)
            ) { notification in
                guard let field = notification.object as? UITextField,
                      field.keyboardType == .numberPad
                        || field.keyboardType == .numbersAndPunctuation else {
                    return
                }
                DispatchQueue.main.async {
                    field.selectAll(nil)
                }
            }
            .onChange(of: startClockText) { _, _ in
                clockFieldChanged(edge: .start)
            }
            .onChange(of: endClockText) { _, _ in
                clockFieldChanged(edge: .end)
            }
            .onChange(of: startFrameText) { _, _ in
                frameFieldChanged(edge: .start)
            }
            .onChange(of: endFrameText) { _, _ in
                frameFieldChanged(edge: .end)
            }
            .onChange(of: movesPreviousSubtitles) { _, _ in
                publishPreview()
            }
            .onChange(of: movesFollowingSubtitles) { _, _ in
                publishPreview()
            }
        }
        .padding(.horizontal, TaptionDesignMetrics.largeSpacing)
        .padding(.vertical, TaptionDesignMetrics.roomySpacing)
    }

    /// Matches the card's outer `.padding(.vertical, TaptionDesignMetrics.roomySpacing)`.
    private static let outerVerticalPadding: CGFloat = 18

    @ViewBuilder
    private var timeEditorRows: some View {
        if displayFormat == .clock {
            timeEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditStartTitle),
                valueText: $startClockText,
                accessibilityID: "field.subtitle_time_edit.start",
                onIncrease: { applyStartCentisecondDelta(1) },
                onDecrease: { applyStartCentisecondDelta(-1) }
            )

            timeEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditEndTitle),
                valueText: $endClockText,
                accessibilityID: "field.subtitle_time_edit.end",
                onIncrease: { applyEndCentisecondDelta(1) },
                onDecrease: { applyEndCentisecondDelta(-1) }
            )
        } else {
            frameEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditStartTitle),
                valueText: $startFrameText,
                accessibilityID: "field.subtitle_time_edit.start",
                onIncrease: { applyFrameDelta(1, edge: .start) },
                onDecrease: { applyFrameDelta(-1, edge: .start) }
            )
            frameEditRow(
                title: appUILocalization.text(AppUIStrings.subtitleTimeEditEndTitle),
                valueText: $endFrameText,
                accessibilityID: "field.subtitle_time_edit.end",
                onIncrease: { applyFrameDelta(1, edge: .end) },
                onDecrease: { applyFrameDelta(-1, edge: .end) }
            )
        }
    }

    private var durationEditorRow: some View {
        timeEditRow(
            title: appUILocalization.text(AppUIStrings.subtitleTimeEditDurationTitle),
            valueText: displayFormat == .clock ? durationClockBinding : durationFrameBinding,
            accessibilityID: "field.subtitle_time_edit.duration",
            allowsSign: false,
            inputFilter: displayFormat == .clock
                ? { Self.filterClockInput($0, allowsSign: false) }
                : { Self.filterNumericInput($0, maxDigits: 10, allowsSign: false) },
            onIncrease: { applyDurationDelta(1) },
            onDecrease: { applyDurationDelta(-1) }
        )
    }

    private func displayFormatButton(
        title: String,
        format: EditorInterfaceSettings.SubtitleTimeDisplayFormat
    ) -> some View {
        Button {
            switchDisplayFormat(to: format)
        } label: {
            Text(title)
                .font(TaptionPopupTextRole.action.font)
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
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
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
        let frames = resolvedFrames()
        switch nextFormat {
        case .frame:
            startFrameText = String(frames.start)
            endFrameText = String(frames.end)
        case .clock:
            setStartComponents(
                fromTime: SubtitleTimeEditing.signedTime(
                    for: frames.start,
                    fps: draft.fps
                )
            )
            setEndComponents(
                fromTime: SubtitleTimeEditing.signedTime(
                    for: frames.end,
                    fps: draft.fps
                )
            )
        }
        displayFormat = nextFormat
        refreshDurationFields()
        // Mode conversion rewrites the backing fields programmatically. Their
        // onChange handlers are gated by the previous mode during this update,
        // so publish the converted draft explicitly for the retained segment
        // surfaces before the next user input.
        publishPreview()
    }

    private func frameEditRow(
        title: String,
        valueText: Binding<String>,
        accessibilityID: String,
        onIncrease: @escaping () -> Void,
        onDecrease: @escaping () -> Void
    ) -> some View {
        timeEditRow(
            title: title,
            valueText: valueText,
            accessibilityID: accessibilityID,
            allowsSign: true,
            inputFilter: { Self.filterNumericInput($0, maxDigits: 10, allowsSign: true) },
            onIncrease: onIncrease,
            onDecrease: onDecrease
        )
    }

    private func timeEditRow(
        title: String,
        valueText: Binding<String>,
        accessibilityID: String,
        allowsSign: Bool = true,
        inputFilter: @escaping (String) -> String = { $0 },
        onIncrease: @escaping () -> Void,
        onDecrease: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(title)
                .font(.system(
                    size: TaptionPopupMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))

            timeStepperField(
                title: title,
                valueText: valueText,
                accessibilityID: accessibilityID,
                allowsSign: allowsSign,
                inputFilter: inputFilter,
                onIncrease: onIncrease,
                onDecrease: onDecrease
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func timeStepperField(
        title: String,
        valueText: Binding<String>,
        accessibilityID: String,
        allowsSign: Bool,
        inputFilter: @escaping (String) -> String,
        onIncrease: @escaping () -> Void,
        onDecrease: @escaping () -> Void
    ) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return HStack(spacing: 6) {
            RepeatingStepperButton(
                systemName: "minus",
                accessibilityID: "\(accessibilityID).decrease",
                action: onDecrease
            )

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
                    minWidth: 120,
                    maxWidth: .infinity
                )
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.accentPrimary.opacity(0.24)
                )
                .accessibilityIdentifier(accessibilityID)
                .onChange(of: valueText.wrappedValue) { _, newValue in
                    let filtered = inputFilter(newValue)
                    if filtered != newValue {
                        valueText.wrappedValue = filtered
                    }
                }

            RepeatingStepperButton(
                systemName: "plus",
                accessibilityID: "\(accessibilityID).increase",
                action: onIncrease
            )
        }
    }

    private func apply() {
        let frames = resolvedFrames()
        onApply(
            frames.start,
            frames.end,
            movesPreviousSubtitles,
            movesFollowingSubtitles
        )
    }

    private func movementCheckbox(
        title: String,
        isOn: Binding<Bool>,
        accessibilityID: String
    ) -> some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            Text(title)
                .font(.system(
                    size: TaptionPopupMetrics.bodyFontSize,
                    weight: .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer(minLength: TaptionPopupMetrics.actionSpacing)
            SettingsPopupToggleControl(
                title: title,
                detail: nil,
                isOn: isOn.wrappedValue,
                isEnabled: true,
                accessibilityID: accessibilityID
            ) {
                isOn.wrappedValue.toggle()
                publishPreview()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
    }

    private func applyStartCentisecondDelta(_ delta: Int) {
        let current = currentStartTimeCentiseconds()
        setStartComponents(fromSignedCentiseconds: current + delta)
        refreshDurationFields()
        publishPreview()
    }

    private func applyEndCentisecondDelta(_ delta: Int) {
        let current = currentEndTimeCentiseconds()
        setEndComponents(fromSignedCentiseconds: current + delta)
        refreshDurationFields()
        publishPreview()
    }

    private func currentStartTimeCentiseconds() -> Int {
        signedCentiseconds(for: startClockText)
    }

    private func currentEndTimeCentiseconds() -> Int {
        signedCentiseconds(for: endClockText)
    }

    private func setStartComponents(fromSignedCentiseconds totalCentiseconds: Int) {
        startClockText = Self.clockText(
            for: Double(totalCentiseconds) / 100
        )
    }

    private func setEndComponents(fromSignedCentiseconds totalCentiseconds: Int) {
        endClockText = Self.clockText(
            for: Double(totalCentiseconds) / 100
        )
    }

    private func setStartComponents(fromTime time: TimeInterval) {
        startClockText = Self.clockText(for: time)
    }

    private func setEndComponents(fromTime time: TimeInterval) {
        endClockText = Self.clockText(for: time)
    }

    private func applyFrameDelta(_ delta: Int, edge: SubtitleTimeEditedEdge) {
        if edge == .start {
            startFrameText = String((Int(startFrameText) ?? 0) + delta)
        } else {
            endFrameText = String((Int(endFrameText) ?? 0) + delta)
        }
        refreshDurationFields()
        publishPreview()
    }

    private func applyDurationDelta(_ delta: Int) {
        let frames = resolvedFrames()
        applyDurationFrameValue(max(1, frames.end - frames.start) + delta)
    }

    private var durationClockBinding: Binding<String> {
        Binding(
            get: { durationClockText },
            set: { newValue in
                let filtered = Self.filterClockInput(newValue, allowsSign: false)
                durationClockText = filtered
                guard let seconds = SubtitleTimeEditing.parse(filtered),
                      seconds.isFinite,
                      seconds >= 0 else {
                    return
                }
                applyDurationFrameValue(
                    max(1, SubtitleTimeEditing.signedFrame(for: seconds, fps: draft.fps))
                )
            }
        )
    }

    private var durationFrameBinding: Binding<String> {
        Binding(
            get: { durationFrameText },
            set: { newValue in
                let filtered = Self.filterNumericInput(
                    newValue,
                    maxDigits: 10,
                    allowsSign: false
                )
                durationFrameText = filtered
                guard let frames = Int(filtered) else { return }
                applyDurationFrameValue(max(1, frames))
            }
        )
    }

    private func applyDurationFrameValue(_ duration: Int) {
        let frames = resolvedFrames()
        let nextDuration = max(1, duration)
        let nextEnd = frames.start + nextDuration
        startFrameText = String(frames.start)
        endFrameText = String(nextEnd)
        if displayFormat == .clock {
            setStartComponents(
                fromTime: SubtitleTimeEditing.signedTime(for: frames.start, fps: draft.fps)
            )
            setEndComponents(
                fromTime: SubtitleTimeEditing.signedTime(for: nextEnd, fps: draft.fps)
            )
        }
        refreshDurationFields()
        publishPreview()
    }

    private func refreshDurationFields() {
        let frames = resolvedFrames()
        let duration = max(1, frames.end - frames.start)
        durationFrameText = String(duration)
        durationClockText = Self.clockText(
            for: SubtitleTimeEditing.signedTime(for: duration, fps: draft.fps)
        )
    }

    private static func clockText(for time: TimeInterval) -> String {
        SubtitleTimeEditing.displayString(for: time, includesCentiseconds: true)
    }

    private func signedCentiseconds(for raw: String) -> Int {
        guard let time = SubtitleTimeEditing.parse(raw), time.isFinite else { return 0 }
        let value = (time * 100).rounded()
        guard value >= Double(Int.min), value <= Double(Int.max) else { return 0 }
        return Int(value)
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

    private static func filterClockInput(_ raw: String, allowsSign: Bool) -> String {
        let isNegative = allowsSign && raw.first == "-"
        var result = ""
        var digitCount = 0
        var hasColon = false
        var hasDecimal = false

        for character in raw {
            if character.isNumber {
                guard digitCount < 10 else { continue }
                result.append(character)
                digitCount += 1
            } else if character == ":", !hasColon, !hasDecimal {
                result.append(character)
                hasColon = true
            } else if (character == "." || character == ","), !hasDecimal {
                result.append(".")
                hasDecimal = true
            }
        }

        guard !result.isEmpty else { return isNegative ? "-" : "0" }
        return isNegative ? "-\(result)" : result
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
            movesPreviousSubtitles,
            movesFollowingSubtitles
        )
    }

    private func clockFieldChanged(edge: SubtitleTimeEditedEdge) {
        guard displayFormat == .clock else { return }
        let binding = edge == .start ? $startClockText : $endClockText
        let filtered = Self.filterClockInput(binding.wrappedValue, allowsSign: true)
        if binding.wrappedValue != filtered {
            binding.wrappedValue = filtered
            return
        }
        guard SubtitleTimeEditing.parse(filtered)?.isFinite == true else { return }
        refreshDurationFields()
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
        refreshDurationFields()
        publishPreview()
    }
}

private struct RepeatingStepperButton: View {
    let systemName: String
    let accessibilityID: String?
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var timer: Timer?
    @State private var repeatStartWorkItem: DispatchWorkItem?
    @State private var isPressed = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(
                size: TaptionPopupMetrics.iconSlotWidth,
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
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(accessibilityID ?? "")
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
