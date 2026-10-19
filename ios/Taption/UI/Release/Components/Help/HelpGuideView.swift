import SwiftUI

/// The Help guide: one linear book with ONE previous/next order.
///
/// iPad (regular): contents column on the left, page on the right.
/// iPhone (compact): the page, with the contents in a chapter sheet.
/// Both lay out the same `HelpGuideNavigation`, so step order, progress and
/// prev/next cannot differ between devices.
struct HelpGuideView<TopBarLeading: View, Footer: View, DetailOverride: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var fontSize = TaptionTypographyMetrics.buttonFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    let manifest: HelpGuideManifest
    let filter: HelpGuideAvailabilityFilter
    @Binding var selectedStepID: String
    let isCompact: Bool
    let localization: AppUILocalization
    let shortcutOverrides: [KeyboardShortcutCatalog.Override]
    /// Opens the bundled example video; `nil` hides the entry.
    let onOpenSample: (() -> Void)?
    /// When true the page area shows `detailOverride` (legal documents) instead
    /// of the current step.
    let hasDetailOverride: Bool
    /// Called after the reader navigates, so the host can clear its override.
    let onNavigate: () -> Void
    /// Shown before the Chapters button on the compact top bar (the host's Shortcuts button).
    let topBarLeading: TopBarLeading
    let footer: Footer
    let detailOverride: DetailOverride

    @State private var showsChapterSheet = false

    init(
        manifest: HelpGuideManifest,
        filter: HelpGuideAvailabilityFilter = .all,
        selectedStepID: Binding<String>,
        isCompact: Bool,
        localization: AppUILocalization,
        shortcutOverrides: [KeyboardShortcutCatalog.Override] = [],
        onOpenSample: (() -> Void)? = nil,
        hasDetailOverride: Bool = false,
        onNavigate: @escaping () -> Void = {},
        @ViewBuilder topBarLeading: () -> TopBarLeading,
        @ViewBuilder footer: () -> Footer,
        @ViewBuilder detailOverride: () -> DetailOverride
    ) {
        self.manifest = manifest
        self.filter = filter
        self._selectedStepID = selectedStepID
        self.isCompact = isCompact
        self.localization = localization
        self.shortcutOverrides = shortcutOverrides
        self.onOpenSample = onOpenSample
        self.hasDetailOverride = hasDetailOverride
        self.onNavigate = onNavigate
        self.topBarLeading = topBarLeading()
        self.footer = footer()
        self.detailOverride = detailOverride()
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        let navigation = HelpGuideNavigation(manifest: manifest, filter: filter)
        let copy = HelpGuideCopy(localization: localization)
        let currentID = navigation.resolvedStepID(selectedStepID) ?? ""
        Group {
            if isCompact {
                compactLayout(navigation: navigation, copy: copy, currentID: currentID)
            } else {
                regularLayout(navigation: navigation, copy: copy, currentID: currentID)
            }
        }
        .accessibilityIdentifier("screen.help.guide")
        .onChange(of: hasDetailOverride) { _, isShowing in
            if isShowing { showsChapterSheet = false }
        }
    }

    // MARK: Layouts

    private func regularLayout(
        navigation: HelpGuideNavigation,
        copy: HelpGuideCopy,
        currentID: String
    ) -> some View {
        HStack(spacing: 0) {
            HelpGuideContentsView(
                navigation: navigation,
                currentStepID: currentID,
                copy: copy,
                onSelect: { select($0) },
                footer: footer
            )
            .frame(width: 300)

            DividerLine()
                .frame(width: 1)

            pageColumn(navigation: navigation, copy: copy, currentID: currentID)
        }
    }

    private func compactLayout(
        navigation: HelpGuideNavigation,
        copy: HelpGuideCopy,
        currentID: String
    ) -> some View {
        VStack(spacing: 0) {
            compactTopBar(copy: copy)
            DividerLine()
            pageColumn(navigation: navigation, copy: copy, currentID: currentID)
        }
        .sheet(isPresented: $showsChapterSheet) {
            chapterSheet(navigation: navigation, copy: copy, currentID: currentID)
        }
    }

    private func compactTopBar(copy: HelpGuideCopy) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return HelpGuideFlowLayout(spacing: 8, lineSpacing: 8) {
            topBarLeading
            Button {
                showsChapterSheet = true
            } label: {
                Label(copy.text("help.guidebook.chapters") ?? "", systemImage: "list.bullet")
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, metrics.horizontalPadding)
                    .frame(minHeight: minimumHit)
                    .background(palette.subtleControlFill)
                    .taptionSoftControlChrome(border: palette.border)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.help.guide.chapters")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TaptionPopupMetrics.contentPadding)
        .padding(.vertical, TaptionPopupMetrics.rowSpacing)
    }

    private func chapterSheet(
        navigation: HelpGuideNavigation,
        copy: HelpGuideCopy,
        currentID: String
    ) -> some View {
        VStack(spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Button {
                    showsChapterSheet = false
                } label: {
                    Text(copy.text("help.guidebook.close") ?? "")
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: minimumHit)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.help.guide.chapters_close")
            }
            .padding(.horizontal, 12)
            HelpGuideContentsView(
                navigation: navigation,
                currentStepID: currentID,
                copy: copy,
                onSelect: { id in
                    select(id)
                    showsChapterSheet = false
                },
                footer: footer
            )
        }
        .background(palette.appBackground)
        .presentationDetents([.medium, .large])
        // IPHN019A1: the same visible grabber as the editor's phone sheets.
        .presentationDragIndicator(.visible)
    }

    // MARK: Page + navigation

    private func pageColumn(
        navigation: HelpGuideNavigation,
        copy: HelpGuideCopy,
        currentID: String
    ) -> some View {
        VStack(spacing: 0) {
            if hasDetailOverride {
                detailOverride
                    .frame(maxHeight: .infinity)
            } else if let step = navigation.step(id: currentID) {
                HelpGuideStepPageView(
                    step: step,
                    chapterTitle: navigation.section(containing: step.id)
                        .flatMap { copy.text($0.chapter.titleKey) },
                    chapterProgress: navigation.chapterProgress(of: step.id),
                    copy: copy,
                    shortcutEntries: shortcutEntries(for: step),
                    onOpenSample: onOpenSample
                )
                .id(step.id)
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }

            if !hasDetailOverride {
                HelpGuideNavigationBarView(
                    progress: navigation.progress(of: currentID),
                    hasPrevious: navigation.previousStepID(of: currentID) != nil,
                    hasNext: navigation.nextStepID(of: currentID) != nil,
                    copy: copy,
                    onPrevious: {
                        if let id = navigation.previousStepID(of: currentID) { select(id) }
                    },
                    onNext: {
                        if let id = navigation.nextStepID(of: currentID) { select(id) }
                    }
                )
            }
        }
    }

    private func select(_ stepID: String) {
        selectedStepID = stepID
        onNavigate()
    }

    /// The catalog's own rows (keys reflect the reader's remaps) for the step's
    /// `shortcutIDs`, in the manifest's order. Unknown ids are skipped.
    private func shortcutEntries(for step: HelpGuideStep) -> [KeyboardShortcutReference.Entry] {
        guard !step.shortcutIDs.isEmpty else { return [] }
        let entries = KeyboardShortcutCatalog.helpSections(overrides: shortcutOverrides)
            .flatMap(\.entries)
        let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return step.shortcutIDs.compactMap { byID[$0] }
    }
}
