import GameController
import SwiftUI

/// Focused Help (HLPTW1029A): two chapter cards, then one chapter's pages.
///
/// iPad (regular): page list on the left, page on the right.
/// iPhone (compact): the page, with the list in a sheet.
/// Legal documents keep their buttons under the cards and the page list and
/// open in the page area, as in the guide.
struct HelpFocusedView<Footer: View, DetailOverride: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .title) private var titleSize = TaptionTypographyMetrics.screenTitleFontSize
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var fontSize = TaptionTypographyMetrics.buttonFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44
    @ScaledMetric(relativeTo: .title) private var cardIconSize: CGFloat = 34

    let isCompact: Bool
    let localization: AppUILocalization
    let shortcutOverrides: [KeyboardShortcutCatalog.Override]
    /// When true the page area shows `detailOverride` (legal documents).
    let hasDetailOverride: Bool
    /// Called after the reader navigates, so the host can clear its override.
    let onNavigate: () -> Void
    let onOpenTutorial: (() -> Void)?
    /// Starts or resumes one hands-on chapter over the sample (HLPLND1103).
    let onOpenPractice: ((HelpTourChapter) -> Void)?
    let onOpenShortcuts: (() -> Void)?
    let footer: Footer
    let detailOverride: DetailOverride

    @State private var chapter: HelpFocusedChapter?
    @State private var selectedPageID = ""
    @State private var showsPageSheet = false
    @State private var homeTab = HomeTab.start
    /// Bumped after Start over so the chapter rows re-read the progress store.
    @State private var progressGeneration = 0

    init(
        isCompact: Bool,
        localization: AppUILocalization,
        shortcutOverrides: [KeyboardShortcutCatalog.Override] = [],
        hasDetailOverride: Bool = false,
        onNavigate: @escaping () -> Void = {},
        onOpenTutorial: (() -> Void)? = nil,
        onOpenPractice: ((HelpTourChapter) -> Void)? = nil,
        onOpenShortcuts: (() -> Void)? = nil,
        @ViewBuilder footer: () -> Footer,
        @ViewBuilder detailOverride: () -> DetailOverride
    ) {
        self.isCompact = isCompact
        self.localization = localization
        self.shortcutOverrides = shortcutOverrides
        self.hasDetailOverride = hasDetailOverride
        self.onNavigate = onNavigate
        self.onOpenTutorial = onOpenTutorial
        self.onOpenPractice = onOpenPractice
        self.onOpenShortcuts = onOpenShortcuts
        self.footer = footer()
        self.detailOverride = detailOverride()
        // Internal-channel seam: capture automation opens an exact page
        // (`AISS_HELP_FOCUSED_PAGE=<page id>`); inert in App Store builds.
        if let pageID = HelpScreenshotForceState.value("AISS_HELP_FOCUSED_PAGE"),
           let chapter = HelpFocusedCatalog.chapter(containing: pageID) {
            _chapter = State(initialValue: chapter)
            _selectedPageID = State(initialValue: pageID)
        }
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    /// The three home tabs: the core tour, the touch widget chapter, shortcuts.
    enum HomeTab: String, CaseIterable, Identifiable {
        case start, touchpad, shortcuts

        var id: String { rawValue }
        var titleKey: String {
            switch self {
            case .start: return "help.home.tab.start"
            case .touchpad: return "help.home.tab.touchpad"
            case .shortcuts: return "help.home.tab.shortcuts"
            }
        }
    }

    var body: some View {
        let copy = HelpGuideCopy(localization: localization)
        Group {
            if let chapter {
                chapterView(chapter, copy: copy)
            } else if hasDetailOverride {
                detailOverride
            } else {
                home(copy: copy)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.help.focused")
        .onChange(of: hasDetailOverride) { _, isShowing in
            if isShowing { showsPageSheet = false }
        }
    }

    // MARK: Home

    private func home(copy: HelpGuideCopy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                homeTabs(copy: copy)
                switch homeTab {
                case .start:
                    if let onOpenTutorial {
                        homeAction("help.tutorial.core.replay", systemImage: "play.circle", copy: copy, action: onOpenTutorial)
                    }
                case .touchpad:
                    if let onOpenPractice {
                        chapterChecklist(copy: copy, onOpen: onOpenPractice)
                    }
                case .shortcuts:
                    if let onOpenShortcuts {
                        homeAction("help.home.tab.shortcuts", systemImage: "keyboard", copy: copy, action: onOpenShortcuts)
                    }
                }
                footer
            }
            .padding(TaptionPopupMetrics.contentPadding)
        }
    }

    private func homeTabs(copy: HelpGuideCopy) -> some View {
        HStack(spacing: TaptionDesignMetrics.standardSpacing) {
            ForEach(HomeTab.allCases) { tab in
                let selected = tab == homeTab
                Button {
                    homeTab = tab
                } label: {
                    Text(copy.text(tab.titleKey) ?? "")
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(selected ? palette.accentOnPrimary : palette.accentPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                        .taptionSoftControlChrome(border: selected ? palette.accentPrimaryStrongFill : palette.border)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("button.help.home.tab.\(tab.rawValue)")
            }
        }
    }

    private func homeAction(
        _ key: String,
        systemImage: String,
        copy: HelpGuideCopy,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(copy.text(key) ?? "", systemImage: systemImage)
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(minHeight: 44)
                .background(palette.subtleControlFill)
                .taptionSoftControlChrome(border: palette.border)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.help.home.action.\(key)")
    }

    // MARK: Chapter checklist

    /// The hands-on chapters this device can do, with what the reader has really done
    /// (`HelpTourProgressStore`: a step counts only when its check passed, never on Skip).
    private var tourChapters: [HelpTourChapterProgress] {
        let steps = HelpTourCatalog.available(
            HelpTourCatalog.practice,
            isPad: UIDevice.current.userInterfaceIdiom == .pad,
            hasHardwareKeyboard: GCKeyboard.coalesced != nil
        )
        return HelpTourProgressStore.chapters(steps: steps, completed: HelpTourProgressStore.completedStepIDs())
    }

    @ViewBuilder
    private func chapterChecklist(copy: HelpGuideCopy, onOpen: @escaping (HelpTourChapter) -> Void) -> some View {
        let chapters = tourChapters
        let hasProgress = chapters.contains { $0.doneCount > 0 }
        let resume = HelpTourProgressStore.resumeChapter(in: chapters)
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            ForEach(chapters) { progress in
                chapterRow(progress, copy: copy) { onOpen(progress.chapter) }
            }
            if hasProgress {
                HelpGuideFlowLayout(spacing: 8, lineSpacing: 8) {
                    if let resume {
                        homeAction("help.practice.resume", systemImage: "play.circle", copy: copy) {
                            onOpen(resume.chapter)
                        }
                    }
                    homeAction("help.practice.restart", systemImage: "arrow.counterclockwise", copy: copy) {
                        HelpTourProgressStore.reset()
                        progressGeneration += 1
                        if let first = chapters.first { onOpen(first.chapter) }
                    }
                }
                .padding(.top, TaptionDesignMetrics.compactSpacing)
            }
        }
        .id(progressGeneration)
    }

    private func chapterRow(
        _ progress: HelpTourChapterProgress,
        copy: HelpGuideCopy,
        action: @escaping () -> Void
    ) -> some View {
        let count = "\(progress.doneCount)/\(progress.total)"
        let countLabel = (copy.text("help.practice.chapterProgress.accessibility") ?? "{done}/{total}")
            .replacingOccurrences(of: "{done}", with: "\(progress.doneCount)")
            .replacingOccurrences(of: "{total}", with: "\(progress.total)")
        return Button(action: action) {
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                Image(systemName: progress.isComplete ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(progress.isComplete ? palette.accentPrimary : palette.secondaryText)
                    .accessibilityHidden(true)
                Text(copy.text(progress.titleKey) ?? progress.chapter.rawValue)
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                Text(verbatim: count)
                    .font(.system(size: metaSize, weight: .semibold).monospacedDigit())
                    .foregroundStyle(progress.isComplete ? palette.accentPrimary : palette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .frame(maxWidth: .infinity, minHeight: minimumHit, alignment: .leading)
            .background(progress.isComplete ? palette.accentPrimary.opacity(0.12) : palette.subtleControlFill)
            .taptionSoftControlChrome(border: palette.border)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(countLabel))
        .accessibilityAddTraits(progress.isComplete ? .isSelected : [])
        .accessibilityIdentifier("button.help.chapter.\(progress.chapter.rawValue)")
    }

    private func card(_ chapter: HelpFocusedChapter, copy: HelpGuideCopy) -> some View {
        Button {
            open(chapter)
        } label: {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                Image(systemName: chapter.systemImage)
                    .font(.system(size: cardIconSize, weight: .regular))
                    .foregroundStyle(palette.accentPrimary)
                    .accessibilityHidden(true)
                Text(copy.text(chapter.titleKey) ?? chapter.rawValue)
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(copy.text(chapter.summaryKey) ?? "")
                    .font(.system(size: bodySize))
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(TaptionDesignMetrics.largeSpacing)
            .frame(maxWidth: .infinity, minHeight: 180, alignment: .topLeading)
            .background(palette.subtleControlFill)
            .taptionSoftControlChrome(border: palette.border)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("button.help.focused.chapter.\(chapter.rawValue)")
    }

    // MARK: Chapter

    @ViewBuilder
    private func chapterView(_ chapter: HelpFocusedChapter, copy: HelpGuideCopy) -> some View {
        let pages = HelpFocusedCatalog.pages(in: chapter)
        let current = pages.first { $0.id == selectedPageID } ?? pages.first
        if isCompact {
            VStack(spacing: 0) {
                compactTopBar(chapter, copy: copy)
                DividerLine()
                pageColumn(pages: pages, current: current, copy: copy)
            }
            .sheet(isPresented: $showsPageSheet) {
                pageSheet(chapter, current: current, copy: copy)
            }
        } else {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    backButton(copy: copy)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(TaptionPopupMetrics.rowSpacing)
                    pageList(chapter, current: current, copy: copy)
                }
                .frame(width: 300)
                DividerLine()
                    .frame(width: 1)
                pageColumn(pages: pages, current: current, copy: copy)
            }
        }
    }

    private func compactTopBar(_ chapter: HelpFocusedChapter, copy: HelpGuideCopy) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return HelpGuideFlowLayout(spacing: 8, lineSpacing: 8) {
            backButton(copy: copy)
            Button {
                showsPageSheet = true
            } label: {
                Label(copy.text(chapter.titleKey) ?? "", systemImage: "list.bullet")
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, metrics.horizontalPadding)
                    .frame(minHeight: minimumHit)
                    .background(palette.subtleControlFill)
                    .taptionSoftControlChrome(border: palette.border)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.help.focused.pages")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TaptionPopupMetrics.contentPadding)
        .padding(.vertical, TaptionPopupMetrics.rowSpacing)
    }

    private func backButton(copy: HelpGuideCopy) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return Button {
            chapter = nil
            onNavigate()
        } label: {
            Label(copy.text("help.focused.back") ?? "", systemImage: "chevron.left")
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, metrics.horizontalPadding)
                .frame(minHeight: minimumHit)
                .background(palette.subtleControlFill)
                .taptionSoftControlChrome(border: palette.border)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.help.focused.back")
    }

    private func pageSheet(_ chapter: HelpFocusedChapter, current: HelpFocusedPage?, copy: HelpGuideCopy) -> some View {
        VStack(spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Button {
                    showsPageSheet = false
                } label: {
                    Text(copy.text("help.guidebook.close") ?? "")
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: minimumHit)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.help.focused.pages_close")
            }
            .padding(.horizontal, 12)
            pageList(chapter, current: current, copy: copy)
        }
        .background(palette.appBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func pageList(_ chapter: HelpFocusedChapter, current: HelpFocusedPage?, copy: HelpGuideCopy) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text(copy.text(chapter.titleKey) ?? "")
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    .padding(.bottom, TaptionDesignMetrics.compactSpacing)
                    .accessibilityAddTraits(.isHeader)
                ForEach(chapter.sections, id: \.self) { section in
                    Text(copy.text(section.titleKey) ?? "")
                        .font(.system(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                        .padding(.top, TaptionDesignMetrics.standardSpacing)
                        .padding(.bottom, TaptionDesignMetrics.microSpacing)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(HelpFocusedCatalog.pages(in: section)) { page in
                        pageRow(page, selected: page.id == current?.id, copy: copy)
                    }
                }
                footer
            }
        }
    }

    private func pageRow(_ page: HelpFocusedPage, selected: Bool, copy: HelpGuideCopy) -> some View {
        Button {
            select(page.id)
            showsPageSheet = false
        } label: {
            Text(copy.text(page.titleKey) ?? page.id)
                // Selection is colour + fill (+ the selected trait), as in the guide contents.
                .font(.system(size: bodySize, weight: .regular))
                .foregroundStyle(selected ? palette.accentPrimary : palette.chromeInk(0.85))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, TaptionDesignMetrics.largeSpacing)
                .padding(.vertical, TaptionDesignMetrics.microSpacing)
                .frame(maxWidth: .infinity, minHeight: minimumHit, alignment: .leading)
                .background(selected ? palette.accentPrimary.opacity(0.12) : Color.clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("button.help.focused.page.\(page.id)")
    }

    // MARK: Page

    private func pageColumn(pages: [HelpFocusedPage], current: HelpFocusedPage?, copy: HelpGuideCopy) -> some View {
        let index = current.flatMap { page in pages.firstIndex(of: page) }
        return VStack(spacing: 0) {
            if hasDetailOverride {
                detailOverride
                    .frame(maxHeight: .infinity)
            } else if let current {
                page(current, copy: copy)
                    .id(current.id)
                    .frame(maxHeight: .infinity)
                HelpGuideNavigationBarView(
                    progress: index.map { HelpGuideProgress(position: $0 + 1, total: pages.count) },
                    hasPrevious: (index ?? 0) > 0,
                    hasNext: (index ?? pages.count) < pages.count - 1,
                    copy: copy,
                    onPrevious: { if let index, index > 0 { select(pages[index - 1].id) } },
                    onNext: { if let index, index < pages.count - 1 { select(pages[index + 1].id) } }
                )
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func page(_ page: HelpFocusedPage, copy: HelpGuideCopy) -> some View {
        switch page.content {
        case .gesture(let specID):
            if let spec = HelpGestureSpecCatalog.spec(for: specID) {
                ScrollView {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                        Text(copy.text(spec.titleKey) ?? spec.id)
                            .font(.system(size: titleSize, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        HelpGestureAnimationView(spec: spec, copy: copy)
                    }
                    .padding(TaptionPopupMetrics.contentPadding)
                }
            }
        case .segmentScene(let id):
            if let spec = HelpSegmentSpecCatalog.spec(forStep: id) {
                HelpFocusedSegmentPageView(
                    title: copy.text(page.titleKey) ?? id,
                    spec: spec,
                    step: nil,
                    bodyKey: HelpFocusedPage.pageKey(id, "body"),
                    copy: copy,
                    shortcutEntries: []
                )
            }
        case .splitComparison:
            pageScroll(title: copy.text(page.titleKey)) {
                HelpSplitComparisonView(copy: copy)
            }
        case .widgetMap:
            pageScroll(title: copy.text(page.titleKey)) {
                HelpWidgetMapView(copy: copy, onOpen: select)
            }
        case .summary:
            pageScroll(title: copy.text(page.titleKey)) {
                HelpGestureSummaryView(copy: copy, onOpen: select)
            }
        case .mistake(let id):
            if let mistake = HelpGestureMistakeCatalog.mistake(for: id) {
                pageScroll(title: copy.text(page.titleKey)) {
                    HelpGestureMistakeView(mistake: mistake, copy: copy)
                }
            }
        case .guideStep(let stepID):
            let step = HelpGuideManifestLoader.bundled?.steps.first(where: { $0.id == stepID })
            if let spec = HelpSegmentSpecCatalog.spec(forStep: stepID) {
                HelpFocusedSegmentPageView(
                    title: copy.text(HelpGuideCopyKeys.title(stepID: stepID)) ?? stepID,
                    spec: spec,
                    step: step,
                    bodyKey: HelpGuideCopyKeys.body(stepID: stepID),
                    copy: copy,
                    shortcutEntries: step.map(shortcutEntries(for:)) ?? []
                )
            } else if let step = HelpGuideManifestLoader.bundled?.steps.first(where: { $0.id == stepID }) {
                HelpGuideStepPageView(
                    step: step,
                    chapterTitle: nil,
                    chapterProgress: nil,
                    copy: copy,
                    shortcutEntries: shortcutEntries(for: step)
                )
            }
        }
    }

    private func pageScroll<Content: View>(title: String?, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                if let title {
                    Text(title)
                        .font(.system(size: titleSize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                content()
            }
            .padding(TaptionPopupMetrics.contentPadding)
        }
    }

    // MARK: Navigation

    private func open(_ next: HelpFocusedChapter) {
        chapter = next
        selectedPageID = HelpFocusedCatalog.pages(in: next).first?.id ?? ""
        onNavigate()
    }

    private func select(_ pageID: String) {
        selectedPageID = pageID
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
