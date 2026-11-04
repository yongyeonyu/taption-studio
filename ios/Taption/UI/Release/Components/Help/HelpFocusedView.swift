import GameController
import SwiftUI

struct HelpFocusedLegalTab: Hashable {
    let id: String
    let title: String
    /// The tab label where five full titles do not fit (iPhone).
    let compactTitleKey: String?
}

/// Help's tabs and their content (HLPTW1029A, HLPLND1103, HLPPOP1104).
///
/// Get Started replays the core tour, Touch Widget lists the hands-on chapters with
/// what the reader has really done, Shortcuts is the keyboard reference, and each
/// legal document has its own tab.
struct HelpFocusedView<Shortcuts: View, LegalDocument: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    let localization: AppUILocalization
    let stackSpacing: CGFloat
    let legalTopics: [HelpFocusedLegalTab]
    let onOpenTutorial: (() -> Void)?
    /// Starts or resumes one hands-on chapter over the sample (HLPLND1103).
    let onOpenPractice: ((HelpTourChapter) -> Void)?
    let shortcuts: Shortcuts
    let legalDocument: (String) -> LegalDocument

    @State private var selectedTab = HomeTab.start
    /// Bumped after Start over so the chapter rows re-read the progress store.
    @State private var progressGeneration = 0

    init(
        localization: AppUILocalization,
        stackSpacing: CGFloat,
        legalTopics: [HelpFocusedLegalTab],
        onOpenTutorial: (() -> Void)? = nil,
        onOpenPractice: ((HelpTourChapter) -> Void)? = nil,
        @ViewBuilder shortcuts: () -> Shortcuts,
        @ViewBuilder legalDocument: @escaping (String) -> LegalDocument
    ) {
        self.localization = localization
        self.stackSpacing = stackSpacing
        self.legalTopics = legalTopics
        self.onOpenTutorial = onOpenTutorial
        self.onOpenPractice = onOpenPractice
        self.shortcuts = shortcuts()
        self.legalDocument = legalDocument
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    enum HomeTab: Hashable {
        case start, touchpad, shortcuts
        case legal(HelpFocusedLegalTab)
    }

    private var tabs: [HomeTab] {
        [.start, .touchpad, .shortcuts] + legalTopics.map(HomeTab.legal)
    }

    private func tabTitle(_ tab: HomeTab, copy: HelpGuideCopy) -> String {
        switch tab {
        case .start: return copy.text("help.home.tab.start") ?? ""
        case .touchpad: return copy.text("help.home.tab.touchpad") ?? ""
        case .shortcuts: return copy.text("help.home.tab.shortcuts") ?? ""
        case .legal(let topic):
            if horizontalSizeClass == .compact, let key = topic.compactTitleKey, let short = copy.text(key) {
                return short
            }
            return topic.title
        }
    }

    private func tabIdentifier(_ tab: HomeTab) -> String {
        switch tab {
        case .start: return "button.help.home.tab.start"
        case .touchpad: return "button.help.home.tab.touchpad"
        case .shortcuts: return "button.help.home.tab.shortcuts"
        case .legal(let topic): return "button.help.legal.\(topic.id)"
        }
    }

    var body: some View {
        let copy = HelpGuideCopy(localization: localization)
        VStack(alignment: .leading, spacing: stackSpacing) {
            CompactPopupSegmentedControl(
                items: tabs,
                selectedItem: selectedTab,
                title: { tabTitle($0, copy: copy) },
                showsPremiumBadge: { _ in false },
                accessibilityIdentifier: { tabIdentifier($0) },
                onSelect: { selectedTab = $0 }
            )
            .frame(maxWidth: .infinity, alignment: .center)

            tabContent(copy: copy)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.help.focused")
    }

    @ViewBuilder
    private func tabContent(copy: HelpGuideCopy) -> some View {
        switch selectedTab {
        case .start:
            if let onOpenTutorial {
                homeAction("help.tutorial.core.replay", systemImage: "play.circle", copy: copy, action: onOpenTutorial)
            }
        case .touchpad:
            if let onOpenPractice {
                // Fits the panel without scrolling; larger text or a phone can still scroll.
                ScrollView {
                    chapterChecklist(copy: copy, onOpen: onOpenPractice)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        case .shortcuts:
            shortcuts
        case .legal(let topic):
            legalDocument(topic.id)
        }
    }

    private func homeAction(
        _ key: String,
        systemImage: String,
        copy: HelpGuideCopy,
        action: @escaping () -> Void
    ) -> some View {
        TaptionPopupCommandRow(title: copy.text(key) ?? "", systemImage: systemImage, action: action)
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
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            ForEach(chapters) { progress in
                chapterRow(progress, copy: copy) { onOpen(progress.chapter) }
            }
            if hasProgress {
                HStack(spacing: TaptionPopupMetrics.rowSpacing) {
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
            .frame(maxWidth: .infinity, minHeight: max(minimumHit, TaptionPopupMetrics.rowHeight), alignment: .leading)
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
}
