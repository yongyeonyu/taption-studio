import SwiftUI

struct TimelineMarkerMemoPopupView: View {
    let marker: TimelineMarker
    let keyboardHeight: CGFloat
    let onCancel: () -> Void
    let onSave: (_ memo: String, _ chapterTitle: String) -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var memo: String
    @State private var chapterTitle: String
    @FocusState private var isMemoFocused: Bool

    init(
        marker: TimelineMarker,
        keyboardHeight: CGFloat,
        onCancel: @escaping () -> Void,
        onSave: @escaping (_ memo: String, _ chapterTitle: String) -> Void
    ) {
        self.marker = marker
        self.keyboardHeight = keyboardHeight
        self.onCancel = onCancel
        self.onSave = onSave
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
            let availableRect = placementPolicy.availableRect

            ZStack(alignment: .top) {
                palette.overlayScrim.opacity(0.55)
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
                            Text(
                                appUILocalization.text(
                                    "Frame \(marker.frame)"
                                )
                            )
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
                                .padding(.vertical, 10)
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
                    .frame(minHeight: 112, maxHeight: 170)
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
                        Spacer(minLength: 0)
                        Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), action: onCancel)
                            .buttonStyle(.plain)
                            .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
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
                            .accessibilityIdentifier("button.timeline_marker.memo.cancel")

                        Button {
                            onSave(memo, chapterTitle)
                        } label: {
                            Text(appUILocalization.text(AppUIStrings.markerMemoSaveTitle))
                                .font(.system(
                                    size: TaptionControlMetrics.textButtonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(palette.accentOnPrimary)
                                .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                                .background(palette.accentPrimaryStrongFill)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                                        style: .continuous
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("button.timeline_marker.memo.save")
                    }
                }
                .padding(16)
                .frame(maxWidth: 420)
                .background(palette.floatingPopupSurface)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                        style: .continuous
                    )
                    .stroke(palette.cardBorder, lineWidth: 1)
                )
                .shadow(
                    color: palette.floatingCardShadow,
                    radius: TaptionDesignMetrics.popupShadowRadius,
                    x: 0,
                    y: TaptionDesignMetrics.popupShadowOffsetY
                )
                .padding(.horizontal, 20)
                .frame(
                    width: availableRect.width,
                    height: availableRect.height,
                    alignment: .center
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.timeline_marker.memo")
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                isMemoFocused = true
            }
        }
    }

    private var markerIcon: some View {
        // Owner P6: same checkered-flag glyph as the ruler pin / editor-row
        // flag; P1 keeps the tint red.
        Image(systemName: TimelineMarker.iconSystemName)
            .font(.system(
                size: TaptionTypographyMetrics.standardIconSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.markerInformationAccent)
            .frame(width: 30, height: 30)
    }
}
