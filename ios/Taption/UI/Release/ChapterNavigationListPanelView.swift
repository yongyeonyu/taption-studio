import SwiftUI

/// Owner P2 #2: the chapter *navigation* surface.
///
/// Owner 07-30: also the *only* copy-out. There used to be a separate
/// `ChapterExportPopupView` reached from a second bottom-menu row — a modal box
/// showing the same block with its own Copy button. Two surfaces, one action;
/// the owner called it duplicate and it is gone. This panel uses the same
/// primary-editor popup chrome and dismissal policy as the other editor menus.
/// The subtitle editor panel is owner-frozen, so this never touches it.
struct ChapterNavigationListPanelView: View {
    let entries: [ChapterNavigationEntry]
    let currentIndex: Int?
    let onSelect: (ChapterNavigationEntry) -> Void
    /// Opens this exact chapter marker in the shared marker memo editor. The
    /// list intentionally stays mounted underneath it so Cancel returns one
    /// navigation level at a time instead of skipping straight back to Home.
    let onEditChapter: (ChapterNavigationEntry) -> Void
    /// Applies only after this panel's deliberate confirmation dialog. The
    /// host still owns the marker/document mutation and keeps the list open.
    let onDeleteChapter: (ChapterNavigationEntry) -> Void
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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var deleteConfirmationEntry: ChapterNavigationEntry?

    private var hasExportableChapters: Bool {
        entries.contains { $0.isChapter }
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = PopupViewportPolicy.primaryEditorLayout(
                compact: horizontalSizeClass == .compact,
                viewport: proxy.size,
                phoneSheet: UIDevice.current.userInterfaceIdiom == .phone
            )
            ZStack {
            PrimaryEditorPopupScrim(
                color: editorInterfaceSettings.palette.overlayScrim,
                onDismiss: onClose
            )

            VStack(alignment: .leading, spacing: layout.stackSpacing) {
                Text(appUILocalization.text(AppUIStrings.chapterListTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                if entries.isEmpty {
                    Text(appUILocalization.text(AppUIStrings.chapterListEmptyMessage))
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity,
                            alignment: .topLeading
                        )
                        .padding(.vertical, TaptionDesignMetrics.relaxedSpacing)
                        .accessibilityIdentifier("label.chapters.empty")
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(entries) { entry in
                                row(for: entry)
                            }
                        }
                    }
                    .frame(minHeight: 140, maxHeight: .infinity)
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

                HStack(spacing: 8) {
                    chapterFooterButton(
                        title: appUILocalization.text(AppUIStrings.chapterListAddAtPlayheadTitle),
                        accessibilityID: "button.chapters.add_at_playhead",
                        isProminent: false,
                        action: onAddChapterAtPlayhead
                    )
                    Spacer(minLength: 0)
                    // Disabled rather than hidden when no chapter markers exist:
                    // plain and memo markers stay visible for navigation, while
                    // copy-out remains strictly limited to chapter-titled rows.
                    chapterFooterButton(
                        title: appUILocalization.text(AppUIStrings.chapterExportCopyTitle),
                        accessibilityID: "button.chapters.copy",
                        isEnabled: hasExportableChapters,
                        isProminent: true,
                        titleColor: !hasExportableChapters
                            ? .black.opacity(0.38)
                            : .black,
                        action: onCopyChapters
                    )
                }
            }
            .padding(layout.panelInset)
            .frame(
                width: layout.panelSize.width,
                height: layout.panelSize.height,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .taptionPhoneSheetPlacement(
                isActive: UIDevice.current.userInterfaceIdiom == .phone,
                palette: editorInterfaceSettings.palette,
                onDismiss: onClose
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .taptionConfirmationMenu(
            appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle),
            isPresented: Binding(
                get: { deleteConfirmationEntry != nil },
                set: { if !$0 { deleteConfirmationEntry = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(
                appUILocalization.text(AppUIStrings.projectBrowserDeleteTitle),
                role: .destructive
            ) {
                if let entry = deleteConfirmationEntry {
                    onDeleteChapter(entry)
                }
                deleteConfirmationEntry = nil
            }
            .accessibilityIdentifier("button.chapter.delete_confirm")

            Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {
                deleteConfirmationEntry = nil
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.chapters")
    }

    private var chapterRowHint: String {
        appUILocalization.text(
            key: "uxd.c3.chapter.row_hint",
            source: "Moves the playhead to this chapter"
        )
    }

    private func chapterFooterButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool = true,
        isProminent: Bool,
        titleColor: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let resolvedTitleColor = titleColor ?? (
            isEnabled
                ? (isProminent
                    ? editorInterfaceSettings.palette.accentOnPrimary
                    : editorInterfaceSettings.palette.chromeInk(0.8))
                : editorInterfaceSettings.palette.mutedText
        )
        return Button(action: action) {
            Text(title)
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(resolvedTitleColor)
                .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
                .padding(
                    .horizontal,
                    TaptionButtonFamily.listRowAction.metrics.horizontalPadding
                )
                .background(
                    isProminent
                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                        : Color.clear
                )
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(
                        isProminent ? 0.16 : 0.14
                    )
                )
        }
        .buttonStyle(.plain)
        .taptionButtonFamilyHitTarget(.touchWidgetAction)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    @ViewBuilder
    private func row(for entry: ChapterNavigationEntry) -> some View {
        let isCurrent = entry.index == currentIndex
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button {
                onSelect(entry)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: TimelineMarker.iconSystemName)
                        .font(.system(
                            size: TaptionTypographyMetrics.compactPreviewFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(
                            editorInterfaceSettings.palette.markerFlagAccent(for: entry.contentKind)
                        )
                        .frame(width: 14)
                        .overlay(alignment: .bottomTrailing) {
                            TimelineMarkerKindCueBadge(
                                kind: entry.contentKind,
                                color: editorInterfaceSettings.palette.markerFlagAccent(for: entry.contentKind),
                                size: 4
                            )
                            .offset(x: 3, y: 2)
                        }
                        .accessibilityHidden(true)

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

                    // Owner 2026-08-05: "챕터 목록에 하단에 메모내용도 표시. 회색으로".
                    // Title on top, the marker's memo under it in the theme's
                    // secondary ink. `entry.memo` already encodes the rule —
                    // full memo when the title came from the marker's chapter
                    // field, only the untitled remainder when the title WAS the
                    // memo (see `ChapterNavigationList.memoLine`), and `""`
                    // when there is nothing to add. An empty memo builds no
                    // view at all, so a memo-less row keeps its exact height.
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: isCurrent ? .semibold : .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(isCurrent ? 1.0 : 0.88))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if !entry.memo.isEmpty {
                            Text(entry.memo)
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                .lineLimit(2)
                                .truncationMode(.tail)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("label.chapter.memo.\(entry.index)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("row.chapter.\(entry.index)")
            .accessibilityLabel(
                entry.memo.isEmpty
                    ? "\(entry.timestamp) \(entry.title)"
                    : "\(entry.timestamp) \(entry.title), \(entry.memo)"
            )
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
            .accessibilityHint(chapterRowHint)
            .help(chapterRowHint)

            HStack(spacing: 4) {
                Button {
                    onEditChapter(entry)
                } label: {
                    Text(appUILocalization.text(AppUIStrings.videoCanvasEditTitle))
                        .font(TaptionButtonFamily.listRowAction.metrics.font())
                        .foregroundStyle(editorInterfaceSettings.palette.clipEmphasisAccent)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 44, minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.55)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.chapter.edit.\(entry.index)")

                Button {
                    deleteConfirmationEntry = entry
                } label: {
                    Text(appUILocalization.text(AppUIStrings.projectBrowserDeleteTitle))
                        .font(TaptionButtonFamily.listRowAction.metrics.font())
                        .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 44, minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.destructiveAccent.opacity(0.55)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.chapter.delete.\(entry.index)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isCurrent
                ? editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.18)
                : Color.clear
        )
    }
}

private struct ChapterNavigationListPresentationModifier: ViewModifier {
    @Binding var isPresented: Bool
    let entries: () -> [ChapterNavigationEntry]
    let currentFrame: () -> Int
    let onSelect: (ChapterNavigationEntry) -> Void
    let onEditChapter: (ChapterNavigationEntry) -> Void
    let onDeleteChapter: (ChapterNavigationEntry) -> Void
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
                    onEditChapter: onEditChapter,
                    onDeleteChapter: onDeleteChapter,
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
        onEditChapter: @escaping (ChapterNavigationEntry) -> Void,
        onDeleteChapter: @escaping (ChapterNavigationEntry) -> Void,
        onAddChapterAtPlayhead: @escaping () -> Void,
        onCopyChapters: @escaping () -> Void
    ) -> some View {
        modifier(
            ChapterNavigationListPresentationModifier(
                isPresented: isPresented,
                entries: entries,
                currentFrame: currentFrame,
                onSelect: onSelect,
                onEditChapter: onEditChapter,
                onDeleteChapter: onDeleteChapter,
                onAddChapterAtPlayhead: onAddChapterAtPlayhead,
                onCopyChapters: onCopyChapters
            )
        )
    }
}
