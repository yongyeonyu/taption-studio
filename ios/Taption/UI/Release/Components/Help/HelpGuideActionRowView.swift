import SwiftUI

/// "Do this": the action kind plus the operator surface for the step. Key caps
/// come from `KeyboardShortcutCatalog` (so remaps and Help stay in step); the
/// keyboard picture is `HelpKeyboardVisualView`; a gesture step shows
/// `HelpGestureAnimationView` (driven by its `HelpGestureSpec`), an optional
/// "Try it" pad and the gesture reference. `HelpTouchWidgetGestureIllustration`
/// remains only as the fallback for a spec id without a spec.
struct HelpGuideActionRowView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var symbolSize: CGFloat = 18

    let step: HelpGuideStep
    let copy: HelpGuideCopy
    /// Catalog entries (already reflecting remaps) for `step.shortcutIDs`, in order.
    let shortcutEntries: [KeyboardShortcutReference.Entry]

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    /// Whether the row has anything to show.
    var hasContent: Bool {
        !shortcutEntries.isEmpty
            || step.gestureSpecID != nil
            || step.actionKind == .tap
            || step.actionKind == .menu
    }

    var body: some View {
        if hasContent {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                header
                if step.actionKind == .shortcut, !shortcutEntries.isEmpty {
                    HelpKeyboardVisualView(keyStrings: shortcutEntries.flatMap(\.keys), copy: copy)
                }
                if !shortcutEntries.isEmpty {
                    ForEach(shortcutEntries) { entry in
                        shortcutRow(entry)
                    }
                }
                gestureContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(TaptionDesignMetrics.standardPadding)
            .background(palette.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius, style: .continuous)
                    .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.standardBorderWidth)
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panel.help.guide.action")
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .font(.system(size: symbolSize, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(copy.text("help.guidebook.action.header") ?? "")
                    .font(.system(size: metaSize, weight: .semibold))
                    .foregroundStyle(palette.chromeInk(0.6))
                if let kind = copy.text("help.guidebook.action.\(step.actionKind.rawValue)") {
                    Text(kind)
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var gestureContent: some View {
        if let gestureID = step.gestureSpecID {
            if let spec = HelpGestureSpecCatalog.spec(for: gestureID) {
                HelpGestureAnimationView(spec: spec, copy: copy)
                if spec.category == .fingerGesture {
                    HelpGesturePracticePad(copy: copy)
                    HelpGestureReferenceSection(currentSpecID: spec.id, copy: copy)
                }
            } else {
                HelpTouchWidgetGestureIllustration(slideID: gestureID)
                    .frame(maxWidth: 220)
                    .accessibilityHidden(true)
            }
        }
    }

    private var symbolName: String {
        switch step.actionKind {
        case .tap: return "hand.tap"
        case .menu: return "list.bullet"
        case .gesture: return "hand.draw"
        case .shortcut: return "keyboard"
        case .none: return "circle"
        }
    }

    private func shortcutRow(_ entry: KeyboardShortcutReference.Entry) -> some View {
        let title = copy.text(entry.localizationKey) ?? entry.fallbackLabel
        return VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            HelpGuideKeyCapRowView(keys: entry.keys)
            Text(title)
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(HelpGuideKeyCapParser.spokenText(for: entry.keys))"))
        .accessibilityIdentifier("row.help.guide.shortcut.\(entry.id)")
    }
}

/// "What changed" chips generated from captured metrics.
struct HelpGuideChipRowView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var fontSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize

    let chips: [HelpGuideChangeChip]
    let copy: HelpGuideCopy

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        if !chips.isEmpty {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                Text(copy.text("help.guidebook.changed.header") ?? "")
                    .font(.system(size: metaSize, weight: .semibold))
                    .foregroundStyle(palette.chromeInk(0.6))
                    .accessibilityAddTraits(.isHeader)
                HelpGuideFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(chips) { chip in
                        chipView(chip)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("panel.help.guide.chips")
        }
    }

    private func chipView(_ chip: HelpGuideChangeChip) -> some View {
        // UXD015H C31: a result badge, not a control. Neutral wash, no accent
        // pill outline, so it does not read as a tappable chip.
        HStack(spacing: TaptionDesignMetrics.microSpacing) {
            Image(systemName: symbol(for: chip.direction))
                .font(.system(size: fontSize, weight: .semibold))
                .accessibilityHidden(true)
            Text(chip.text(localize: copy.localize))
                .font(.system(size: fontSize, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.chromeInk(0.8))
        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
        .padding(.vertical, TaptionDesignMetrics.microSpacing)
        .background(palette.chromeWash(0.06))
        .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(chip.accessibilityText(localize: copy.localize)))
        .accessibilityIdentifier("chip.help.guide.\(chip.metric)")
    }

    private func symbol(for direction: HelpGuideChangeChip.Direction) -> String {
        switch direction {
        case .increased: return "arrow.up"
        case .decreased: return "arrow.down"
        case .changed: return "arrow.right"
        case .unchanged: return "equal"
        }
    }
}
