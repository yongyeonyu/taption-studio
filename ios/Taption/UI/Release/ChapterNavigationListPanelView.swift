import SwiftUI

/// Owner P2 #2: the chapter *navigation* surface.
///
/// Deliberately a separate panel from `ChapterExportPopupView` — the export
/// popup is a modal copy-out box, this one is a jump list you keep open while
/// the video plays, so its scrim is light enough to leave the canvas readable.
/// The subtitle editor panel is owner-frozen, so this never touches it.
struct ChapterNavigationListPanelView: View {
    let entries: [ChapterNavigationEntry]
    let currentIndex: Int?
    let onSelect: (ChapterNavigationEntry) -> Void
    /// Owner 07-29: the empty state must not be a dead end. This drops a
    /// titled chapter marker at the playhead so the panel immediately shows a
    /// row — the feature demonstrates itself instead of describing itself.
    var onAddChapterAtPlayhead: () -> Void = {}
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
                    .font(.system(size: TaptionControlMetrics.popupTitleFontSize, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                if entries.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(appUILocalization.text(AppUIStrings.chapterListEmptyMessage))
                            .font(.system(size: 13, weight: .regular))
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
                            .frame(minWidth: 160, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                            .background(editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.24))
                            .overlay(
                                Rectangle().stroke(
                                    editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.72),
                                    lineWidth: 1
                                )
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
                    .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.16), lineWidth: 1))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("list.chapters")
                }

                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Button(appUILocalization.text(AppUIStrings.chapterExportCloseTitle), action: onClose)
                        .buttonStyle(.plain)
                        .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                        .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.20), lineWidth: 1))
                        .accessibilityIdentifier("button.chapters.list_close")
                }
            }
            .padding(16)
            .frame(maxWidth: 460)
            .background(editorInterfaceSettings.palette.floatingPopupSurface)
            .overlay(
                Rectangle().stroke(
                    editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.72),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.52), radius: 26, x: 0, y: 16)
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
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(
                        isCurrent
                            ? editorInterfaceSettings.palette.clipEmphasisAccent
                            : editorInterfaceSettings.palette.chromeInk(0.62)
                    )
                    .frame(minWidth: 62, alignment: .leading)

                Text(entry.title)
                    .font(.system(size: 14, weight: isCurrent ? .bold : .regular))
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
        onAddChapterAtPlayhead: @escaping () -> Void
    ) -> some View {
        modifier(
            ChapterNavigationListPresentationModifier(
                isPresented: isPresented,
                entries: entries,
                currentFrame: currentFrame,
                onSelect: onSelect,
                onAddChapterAtPlayhead: onAddChapterAtPlayhead
            )
        )
    }
}
