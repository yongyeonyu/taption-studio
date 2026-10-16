import SwiftUI

/// The chapter list: chapters in book order, each expanding to its steps. The
/// same view is the iPad contents column and the iPhone chapter sheet body.
struct HelpGuideContentsView<Footer: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    let navigation: HelpGuideNavigation
    let currentStepID: String
    let copy: HelpGuideCopy
    let onSelect: (String) -> Void
    let footer: Footer

    @State private var expandedChapterIDs: Set<String> = []

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var currentChapterID: String? {
        navigation.section(containing: currentStepID)?.id
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    Text(copy.text("help.guidebook.contents") ?? "")
                        .font(.system(size: metaSize, weight: .bold))
                        .foregroundStyle(palette.chromeInk(0.6))
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .accessibilityAddTraits(.isHeader)

                    ForEach(navigation.sections) { section in
                        chapterHeader(section)
                        if isExpanded(section.id) {
                            ForEach(section.steps) { step in
                                stepRow(step)
                            }
                        }
                    }
                    footer
                }
                .padding(.bottom, 12)
            }
            .onAppear {
                if let currentChapterID { expandedChapterIDs.insert(currentChapterID) }
                proxy.scrollTo(currentStepID, anchor: .center)
            }
            .onChange(of: currentStepID) { _, _ in
                if let currentChapterID { expandedChapterIDs.insert(currentChapterID) }
            }
        }
        .accessibilityIdentifier("list.help.guide.contents")
    }

    private func isExpanded(_ chapterID: String) -> Bool {
        expandedChapterIDs.contains(chapterID)
    }

    private func chapterHeader(_ section: HelpGuideChapterSection) -> some View {
        let expanded = isExpanded(section.id)
        let isCurrent = section.id == currentChapterID
        return Button {
            if expanded {
                expandedChapterIDs.remove(section.id)
            } else {
                expandedChapterIDs.insert(section.id)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                    .font(.system(size: metaSize, weight: .bold))
                    .frame(width: 14)
                    .accessibilityHidden(true)
                Text(copy.text(section.chapter.titleKey) ?? section.chapter.id)
                    .font(.system(size: bodySize, weight: .bold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text(verbatim: "\(section.steps.count)")
                    .font(.system(size: metaSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.chromeInk(0.5))
            }
            .foregroundStyle(isCurrent ? palette.accentPrimary : palette.primaryText)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: minimumHit, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(Text(verbatim: "\(section.steps.count)"))
        .accessibilityIdentifier("button.help.guide.chapter.\(section.id)")
    }

    private func stepRow(_ step: HelpGuideStep) -> some View {
        let selected = step.id == currentStepID
        let position = navigation.index(of: step.id).map { $0 + 1 } ?? 0
        return Button {
            onSelect(step.id)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "\(position)")
                    .font(.system(size: metaSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(selected ? palette.accentPrimary : palette.chromeInk(0.5))
                    .frame(minWidth: 26, alignment: .trailing)
                Text(copy.text(step.titleKey) ?? step.id)
                    .font(.system(size: bodySize, weight: selected ? .bold : .regular))
                    .foregroundStyle(selected ? palette.accentPrimary : palette.chromeInk(0.85))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.leading, 26)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: minimumHit, alignment: .leading)
            .background(selected ? palette.accentPrimary.opacity(0.12) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(step.id)
        .accessibilityIdentifier("button.help.guide.step.\(step.id)")
    }
}

/// Previous / progress / next. One order for every layout.
struct HelpGuideNavigationBarView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var fontSize = TaptionTypographyMetrics.buttonFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    let progress: HelpGuideProgress?
    let hasPrevious: Bool
    let hasNext: Bool
    let copy: HelpGuideCopy
    let onPrevious: () -> Void
    let onNext: () -> Void

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var progressAccessibilityLabel: String {
        guard let progress else { return "" }
        return copy.text(
            "help.guidebook.progress.a11y",
            replacements: ["{position}": String(progress.position), "{total}": String(progress.total)]
        ) ?? "\(progress.position) / \(progress.total)"
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                previousButton
                Spacer(minLength: 0)
                progressView
                Spacer(minLength: 0)
                nextButton
            }
            VStack(spacing: TaptionDesignMetrics.compactSpacing) {
                progressView
                HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                    previousButton
                    Spacer(minLength: 0)
                    nextButton
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(palette.appBackground)
        .overlay(alignment: .top) { DividerLine() }
    }

    @ViewBuilder
    private var progressView: some View {
        if let progress {
            HelpGuideProgressView(progress: progress, accessibilityLabel: progressAccessibilityLabel)
        }
    }

    private var previousButton: some View {
        navButton(
            title: copy.text("help.guidebook.previous") ?? "",
            symbol: "chevron.backward",
            symbolLeading: true,
            enabled: hasPrevious,
            identifier: "button.help.guide.previous",
            action: onPrevious
        )
    }

    private var nextButton: some View {
        navButton(
            title: copy.text("help.guidebook.next") ?? "",
            symbol: "chevron.forward",
            symbolLeading: false,
            enabled: hasNext,
            identifier: "button.help.guide.next",
            action: onNext
        )
    }

    private func navButton(
        title: String,
        symbol: String,
        symbolLeading: Bool,
        enabled: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return Button(action: action) {
            HStack(spacing: 6) {
                if symbolLeading { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title)
                if !symbolLeading { Image(systemName: symbol).accessibilityHidden(true) }
            }
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(enabled ? palette.accentPrimary : palette.chromeInk(0.25))
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(minHeight: minimumHit)
            .background(palette.chromeWash(0.04))
            .overlay(
                RoundedRectangle(cornerRadius: metrics.cornerRadius)
                    .stroke(
                        enabled ? palette.accentPrimary.opacity(0.35) : palette.chromeInk(0.1),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(identifier)
    }
}
