import SwiftUI

struct TimelineMarkerMemoPopupView: View {
    let marker: TimelineMarker
    let fps: Double
    let keyboardHeight: CGFloat
    let onCancel: () -> Void
    let onSave: (_ memo: String, _ chapterTitle: String) -> Void
    let onDelete: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var memo: String
    @State private var chapterTitle: String
    @State private var isDeleteConfirmationPresented = false
    /// Pairs this card's `ui_popup_lifecycle` present/dismiss rows. Re-seeded
    /// per marker, so reopening the card on another marker is a new presentation
    /// even when SwiftUI reuses the view.
    @State private var presentationToken = UUID().uuidString
    @FocusState private var isMemoFocused: Bool

    init(
        marker: TimelineMarker,
        fps: Double,
        keyboardHeight: CGFloat,
        onCancel: @escaping () -> Void,
        onSave: @escaping (_ memo: String, _ chapterTitle: String) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.marker = marker
        self.fps = fps
        self.keyboardHeight = keyboardHeight
        self.onCancel = onCancel
        self.onSave = onSave
        self.onDelete = onDelete
        _memo = State(initialValue: marker.label)
        _chapterTitle = State(initialValue: marker.chapterTitle)
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        let palette = editorInterfaceSettings.palette
        GeometryReader { proxy in
            let placementPolicy = TouchWidgetPopupPlacementPolicy(
                containerSize: proxy.size,
                keyboardHeight: keyboardHeight
            )

            ZStack(alignment: .top) {
                Color.black.opacity(TaptionDesignMetrics.markerPopupScrimOpacity)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onCancel)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        markerIcon
                        VStack(alignment: .leading, spacing: 2) {
                            Text(appUILocalization.text(AppUIStrings.markerMemoTitle))
                                .font(.system(
                                    size: TaptionControlMetrics.popupTitleFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(palette.primaryText)
                            Text(markerProjectTimecode)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.mutedText)
                        }
                    }

                    // Owner (07-18 round 2): no type tabs — a marker holds BOTH
                    // a chapter title and a memo, in two separate fields. Only
                    // markers with a chapter title feed the YouTube export.
                    VStack(alignment: .leading, spacing: 4) {
                        Text(appUILocalization.text(AppUIStrings.markerChapterFieldTitle))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                        TextField(
                            appUILocalization.text(AppUIStrings.markerChapterPlaceholder),
                            text: $chapterTitle
                        )
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .background(palette.subtleControlFill)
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
                            .stroke(palette.cardBorder, lineWidth: 1)
                        )
                        .onChange(of: chapterTitle) { _, value in
                            guard value.count > 200 else { return }
                            chapterTitle = String(value.prefix(200))
                        }
                        .accessibilityIdentifier("field.timeline_marker.chapter")
                    }

                    Text(appUILocalization.text(AppUIStrings.markerKindMemoTitle))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)

                    ZStack(alignment: .topLeading) {
                        if memo.isEmpty {
                            Text(appUILocalization.text(AppUIStrings.markerMemoPlaceholder))
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(palette.mutedText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, TaptionDesignMetrics.snugSpacing)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $memo)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(palette.primaryText)
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                            .focused($isMemoFocused)
                            .onChange(of: memo) { _, value in
                                guard value.count > 2_000 else { return }
                                memo = String(value.prefix(2_000))
                            }
                            .accessibilityLabel(appUILocalization.text(AppUIStrings.markerMemoTitle))
                            .accessibilityIdentifier("field.timeline_marker.memo")
                    }
                    // The memo box is the card's only flexible row, so it is what
                    // yields height when the keyboard-free rect is short: the
                    // title, both fields and the action row stay visible above
                    // the keyboard while the caret keeps a readable box.
                    .frame(minHeight: 64, maxHeight: 170)
                    .padding(4)
                    .background(palette.subtleControlFill)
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
                        .stroke(palette.cardBorder, lineWidth: 1)
                    )

                    HStack(spacing: 10) {
                        Button {
                            isDeleteConfirmationPresented = true
                        } label: {
                            Text(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle))
                                .font(TaptionButtonFamily.touchWidgetAction.metrics.font())
                                .foregroundStyle(palette.destructiveAccent)
                                .frame(
                                    minWidth: 82,
                                    minHeight: TaptionButtonFamily.touchWidgetAction
                                        .metrics.visibleHeight
                                )
                                .background(palette.subtleControlFill)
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
                                    .stroke(palette.cardBorder, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .taptionButtonFamilyHitTarget(.touchWidgetAction)
                        .accessibilityIdentifier("button.timeline_marker.memo.delete")

                        Spacer(minLength: 0)
                        Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), action: onCancel)
                            .buttonStyle(.plain)
                            .font(TaptionButtonFamily.touchWidgetAction.metrics.font())
                            .foregroundStyle(palette.primaryText)
                            .frame(
                                    minWidth: 82,
                                    minHeight: TaptionButtonFamily.touchWidgetAction
                                        .metrics.visibleHeight
                                )
                            .background(palette.subtleControlFill)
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
                                .stroke(palette.cardBorder, lineWidth: 1)
                            )
                            .taptionButtonFamilyHitTarget(.touchWidgetAction)
                            .accessibilityIdentifier("button.timeline_marker.memo.cancel")

                        Button {
                            onSave(memo, chapterTitle)
                        } label: {
                            Text(appUILocalization.text(AppUIStrings.markerMemoSaveTitle))
                                .font(TaptionButtonFamily.touchWidgetAction.metrics.font())
                                .foregroundStyle(palette.accentOnPrimary)
                                .frame(
                                    minWidth: 82,
                                    minHeight: TaptionButtonFamily.touchWidgetAction
                                        .metrics.visibleHeight
                                )
                                .background(palette.accentPrimaryStrongFill)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                                        style: .continuous
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                        .taptionButtonFamilyHitTarget(.touchWidgetAction)
                        .accessibilityIdentifier("button.timeline_marker.memo.save")
                    }
                }
                .padding(16)
                .frame(maxWidth: 420)
                .taptionMainScreenPopupChrome(palette: palette)
                .padding(.horizontal, 20)
                .taptionMarkerPopupKeyboardPlacement(placementPolicy)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .taptionConfirmationMenu(
            appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle),
            isPresented: $isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(
                appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle),
                role: .destructive,
                action: onDelete
            )
            Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {}
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.timeline_marker.memo")
        .onAppear {
            UIPopupLifecycleLedger.shared.recordPresented(
                popupKind: Self.popupKind,
                presentationToken: presentationToken,
                keyboardHeight: keyboardHeight
            )
        }
        .onChange(of: marker.id) { _, _ in
            // Both tokens are read locally: the closed pair must use the token
            // that opened it, never whatever the `@State` box happens to hold
            // after the reseed.
            let closedToken = presentationToken
            let openedToken = UUID().uuidString
            presentationToken = openedToken
            UIPopupLifecycleLedger.shared.recordDismissed(
                popupKind: Self.popupKind,
                presentationToken: closedToken,
                keyboardHeight: keyboardHeight
            )
            UIPopupLifecycleLedger.shared.recordPresented(
                popupKind: Self.popupKind,
                presentationToken: openedToken,
                keyboardHeight: keyboardHeight
            )
        }
        .onDisappear {
            UIPopupLifecycleLedger.shared.recordDismissed(
                popupKind: Self.popupKind,
                presentationToken: presentationToken,
                keyboardHeight: keyboardHeight
            )
        }
    }

    /// Stable `ui_popup_lifecycle` name of this card.
    static let popupKind = "marker_memo"

    private var markerIcon: some View {
        // Owner P6: same checkered-flag glyph as the ruler pin / editor-row
        // flag; P1 keeps the tint red.
        Image(systemName: TimelineMarker.iconSystemName)
            .font(.system(
                size: TaptionTypographyMetrics.standardIconSize,
                weight: .semibold
            ))
            .foregroundStyle(
                editorInterfaceSettings.palette.markerFlagAccent(for: marker.contentKind)
            )
            .frame(width: 30, height: 30)
            // WCAG 1.4.1 (UXD015H cue 5): the same kind badge as the timeline.
            .overlay(alignment: .bottomTrailing) {
                TimelineMarkerKindCueBadge(
                    kind: marker.contentKind,
                    color: editorInterfaceSettings.palette.markerFlagAccent(for: marker.contentKind),
                    size: 6
                )
            }
    }

    private var markerProjectTimecode: String {
        SubtitleTimeEditing.displayString(
            for: FrameClockSync.time(for: marker.frame, fps: fps),
            includesCentiseconds: true
        )
    }
}
