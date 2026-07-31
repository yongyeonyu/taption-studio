import SwiftUI

/// Owner P2 #2: the chapter *navigation* surface.
///
/// Owner 07-30: also the *only* copy-out. There used to be a separate
/// `ChapterExportPopupView` reached from a second bottom-menu row — a modal box
/// showing the same block with its own Copy button. Two surfaces, one action;
/// the owner called it duplicate and it is gone. This panel keeps its light
/// scrim because it is a jump list you leave open while the video plays.
/// The subtitle editor panel is owner-frozen, so this never touches it.
struct ChapterNavigationListPanelView: View {
    let entries: [ChapterNavigationEntry]
    let currentIndex: Int?
    let onSelect: (ChapterNavigationEntry) -> Void
    /// Owner 07-29: the empty state must not be a dead end. This drops a
    /// titled chapter marker at the playhead so the panel immediately shows a
    /// row — the feature demonstrates itself instead of describing itself.
    var onAddChapterAtPlayhead: () -> Void = {}
    /// Owner 07-30: the only YouTube copy-out in the app. Copies the
    /// `YouTubeChapterExport` block straight to the clipboard.
    var onCopyChapters: () -> Void = {}
    let onClose: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            // Lighter than the export popup's 0.58: the point of this surface is
            // to watch the playhead land while it stays open.
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: 12) {
                Text(appUILocalization.text(AppUIStrings.chapterListTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                if entries.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(appUILocalization.text(AppUIStrings.chapterListEmptyMessage))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("label.chapters.empty")

                        Button(
                            appUILocalization.text(AppUIStrings.chapterListAddAtPlayheadTitle),
                            action: onAddChapterAtPlayhead
                        )
                            .buttonStyle(.plain)
                            .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                            .frame(
                                minWidth: 160,
                                minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                            )
                            .background(editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.24))
                            .taptionSoftControlChrome(
                                border: editorInterfaceSettings.palette
                                    .clipEmphasisAccent.opacity(0.72)
                            )
                            .accessibilityIdentifier("button.chapters.add_at_playhead")
                    }
                    .padding(.vertical, 14)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(entries) { entry in
                                row(for: entry)
                            }
                        }
                    }
                    .frame(minHeight: 140, maxHeight: 320)
                    .background(
                        editorInterfaceSettings.palette.scrollSurface(
                            replacingDark: editorInterfaceSettings.palette.chromeWash(0.055)
                        )
                    )
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                            style: .continuous
                        )
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("list.chapters")
                }

                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    // Disabled rather than hidden while empty: the reader can
                    // see that copying is what this panel is for, and the
                    // "add chapter here" action sits directly above it.
                    Button(appUILocalization.text(AppUIStrings.chapterExportCopyTitle), action: onCopyChapters)
                        .buttonStyle(.plain)
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(
                            entries.isEmpty
                                ? editorInterfaceSettings.palette.chromeInk(0.38)
                                : editorInterfaceSettings.palette.accentOnPrimary
                        )
                        .frame(
                            minWidth: 82,
                            minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        .background(
                            editorInterfaceSettings.palette.clipEmphasisAccent
                                .opacity(entries.isEmpty ? 0.22 : 1)
                        )
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                                style: .continuous
                            )
                        )
                        .disabled(entries.isEmpty)
                        .accessibilityIdentifier("button.chapters.copy")

                    Button(appUILocalization.text(AppUIStrings.chapterExportCloseTitle), action: onClose)
                        .buttonStyle(.plain)
                        .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                        .frame(
                            minWidth: 82,
                            minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                        )
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.chromeOutline(0.20)
                        )
                        .accessibilityIdentifier("button.chapters.list_close")
                }
            }
            .padding(16)
            .frame(maxWidth: 460)
            .background(editorInterfaceSettings.palette.floatingPopupSurface)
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
                .stroke(
                    editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.72),
                    lineWidth: 1
                )
            )
            .shadow(
                color: editorInterfaceSettings.palette.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.chapters")
    }

    @ViewBuilder
    private func row(for entry: ChapterNavigationEntry) -> some View {
        let isCurrent = entry.index == currentIndex
        Button {
            onSelect(entry)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(entry.timestamp)
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(
                        isCurrent
                            ? editorInterfaceSettings.palette.clipEmphasisAccent
                            : editorInterfaceSettings.palette.chromeInk(0.62)
                    )
                    .frame(minWidth: 62, alignment: .leading)

                Text(entry.title)
                    .font(.system(
                        size: TaptionTypographyMetrics.bodyFontSize,
                        weight: isCurrent ? .semibold : .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(isCurrent ? 1.0 : 0.88))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isCurrent
                    ? editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.18)
                    : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("row.chapter.\(entry.index)")
        .accessibilityLabel("\(entry.timestamp) \(entry.title)")
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
    }
}

private struct ChapterNavigationListPresentationModifier: ViewModifier {
    @Binding var isPresented: Bool
    let entries: () -> [ChapterNavigationEntry]
    let currentFrame: () -> Int
    let onSelect: (ChapterNavigationEntry) -> Void
    let onAddChapterAtPlayhead: () -> Void
    let onCopyChapters: () -> Void

    func body(content: Content) -> some View {
        content.overlay {
            if isPresented {
                // Built only while presented so the list never costs anything on
                // the editor's hot render path.
                let rows = entries()
                ChapterNavigationListPanelView(
                    entries: rows,
                    currentIndex: ChapterNavigationList.currentIndex(
                        entries: rows,
                        frame: currentFrame()
                    ),
                    onSelect: onSelect,
                    onAddChapterAtPlayhead: onAddChapterAtPlayhead,
                    onCopyChapters: onCopyChapters,
                    onClose: { isPresented = false }
                )
                .transition(.opacity)
            }
        }
    }
}

extension View {
    func chapterNavigationListPresentation(
        isPresented: Binding<Bool>,
        entries: @escaping () -> [ChapterNavigationEntry],
        currentFrame: @escaping () -> Int,
        onSelect: @escaping (ChapterNavigationEntry) -> Void,
        onAddChapterAtPlayhead: @escaping () -> Void,
        onCopyChapters: @escaping () -> Void
    ) -> some View {
        modifier(
            ChapterNavigationListPresentationModifier(
                isPresented: isPresented,
                entries: entries,
                currentFrame: currentFrame,
                onSelect: onSelect,
                onAddChapterAtPlayhead: onAddChapterAtPlayhead,
                onCopyChapters: onCopyChapters
            )
        )
    }
}
