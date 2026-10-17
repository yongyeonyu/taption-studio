import SwiftUI

/// One page of the guide: title, before/after picture with callouts, the action
/// surface, "what changed" chips and the copy. Every block is optional so a step
/// whose copy or capture is still missing renders what exists, never an empty frame.
struct HelpGuideStepPageView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .title) private var titleSize = TaptionTypographyMetrics.screenTitleFontSize
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var bottomInset: CGFloat = 72
    @ScaledMetric(relativeTo: .body) private var goalSize = HelpLayoutMetrics.sectionTitleFontSize

    let step: HelpGuideStep
    let chapterTitle: String?
    let chapterProgress: HelpGuideProgress?
    let copy: HelpGuideCopy
    let shortcutEntries: [KeyboardShortcutReference.Entry]
    /// Opens the bundled example video in the editor. `nil` hides the button.
    var onOpenSample: (() -> Void)? = nil

    /// The step that offers the example video.
    static let sampleStepID = "guide-01-01-sample"

    @State private var showsAfter = false
    @State private var autoFlips = false

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var title: String {
        copy.text(step.titleKey) ?? step.id
    }

    /// Chips come from captured metrics. Placeholder metrics are example values
    /// for layout review only, so release builds never present them as measured.
    private var chips: [HelpGuideChangeChip] {
        #if DEBUG
        let showsPlaceholderEvidence = true
        #else
        let showsPlaceholderEvidence = false
        #endif
        guard step.captureStatus == .captured || showsPlaceholderEvidence else { return [] }
        return HelpGuideChangeChipBuilder.chips(for: step)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                header
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: TaptionDesignMetrics.standardSpacing * 1.5) {
                        pictureColumn.frame(minWidth: 320, maxWidth: .infinity)
                        textColumn.frame(minWidth: 260, maxWidth: .infinity)
                    }
                    .frame(minWidth: 640)
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                        pictureColumn
                        textColumn
                    }
                }
            }
            .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .padding(.top, TaptionDesignMetrics.standardPadding)
            .padding(.bottom, bottomInset)
        }
        .background(palette.scrollSurface(replacingDark: palette.appBackground))
        .accessibilityIdentifier("panel.help.guide.step.\(step.id)")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                if let chapterTitle {
                    Text(chapterTitle)
                        .font(.system(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.chromeInk(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let chapterProgress {
                    Text(verbatim: "\(chapterProgress.position) / \(chapterProgress.total)")
                        .font(TaptionTypographyMetrics.timecodeFont(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary.opacity(0.85))
                }
                if step.availability == .beta, let beta = copy.text("help.guidebook.beta") {
                    Text(beta)
                        .font(.system(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                        .padding(.vertical, TaptionDesignMetrics.microSpacing)
                        .overlay(Capsule().stroke(palette.accentPrimary.opacity(0.6), lineWidth: 1))
                        .accessibilityIdentifier("badge.help.guide.beta")
                }
            }
            Text(title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("label.help.guide.step_title")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Columns

    private var pictureColumn: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            HelpGuideImageAreaView(
                step: step,
                stepTitle: title,
                copy: copy,
                showsAfter: $showsAfter,
                autoFlips: $autoFlips
            )
            if !step.callouts.isEmpty {
                calloutLegend
            }
        }
    }

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            if step.id == Self.sampleStepID, let onOpenSample {
                sampleButton(onOpenSample)
            }
            HelpGuideActionRowView(step: step, copy: copy, shortcutEntries: shortcutEntries)
            HelpGuideChipRowView(chips: chips, copy: copy)
            goalBlock
            bodyBlock
        }
    }

    private func sampleButton(_ open: @escaping () -> Void) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Button(action: open) {
                HStack(spacing: 8) {
                    Image(systemName: "play.rectangle")
                    Text(copy.text("help.hlpc.sample.button") ?? "")
                }
                .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
                .padding(.horizontal, metrics.horizontalPadding)
                .frame(minHeight: metrics.minimumHitHeight)
                .background(palette.subtleControlFill)
                .taptionSoftControlChrome(border: palette.border)
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.accentPrimary)
            .accessibilityIdentifier("button.help.guide.open_sample")

            Text(copy.text("help.hlpc.sample.note") ?? "")
                .font(.system(size: metaSize, weight: .regular))
                .foregroundStyle(palette.chromeInk(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var calloutLegend: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            ForEach(step.callouts, id: \.number) { callout in
                let label = copy.text(callout.labelKey) ?? ""
                HStack(alignment: .firstTextBaseline, spacing: TaptionDesignMetrics.standardSpacing) {
                    HelpGuideCalloutBadge(number: callout.number)
                    Text(label)
                        .font(.system(size: bodySize, weight: .regular))
                        .foregroundStyle(palette.chromeInk(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(
                    copy.text(
                        "help.guidebook.callout.a11y",
                        replacements: ["{number}": String(callout.number), "{label}": label]
                    ) ?? label
                ))
                .accessibilityIdentifier("row.help.guide.callout.\(callout.number)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var goalBlock: some View {
        if let goal = copy.text(step.goalKey) {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(copy.text("help.guidebook.goal") ?? "")
                    .font(.system(size: metaSize, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary.opacity(0.85))
                Text(goal)
                    .font(.system(size: goalSize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(TaptionDesignMetrics.standardPadding)
            .background(palette.accentPrimary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("panel.help.guide.goal")
        }
    }

    @ViewBuilder
    private var bodyBlock: some View {
        let paragraphs = copy.paragraphs(step.bodyKey)
        if !paragraphs.isEmpty {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.system(size: bodySize, weight: .regular))
                        .foregroundStyle(palette.chromeInk(0.92))
                        .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityIdentifier("panel.help.guide.body")
        }
    }
}
