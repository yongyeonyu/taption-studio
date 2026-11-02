import GameController
import SwiftUI

/// Help home (HLPTW1029A, HLPLND1103): three tabs over the catalog-driven
/// tutorial, then the legal documents in the host's footer.
///
/// Get Started replays the core tour, Touchpad lists the hands-on chapters with
/// what the reader has really done, Shortcuts opens the keyboard reference.
/// Legal documents open in place of the home through `detailOverride`.
struct HelpFocusedView<Footer: View, DetailOverride: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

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
            if hasDetailOverride {
                detailOverride
            } else {
                home(copy: copy)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.help.focused")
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
}
