import SwiftUI

// Segment-editing chapter pages (HLPTW1029A): a drawn scene with method tabs,
// and the split-rule comparison.

enum HelpFocusedMethod: String, CaseIterable, Identifiable {
    /// The drawn timeline scene.
    case timeline
    /// The step's touch-widget gesture (`gestureSpecID` in the guide manifest).
    case widget
    /// The step's keyboard shortcuts (`shortcutIDs` in the guide manifest).
    case keyboard

    var id: String { rawValue }
    var titleKey: String { "help.focused.method.\(rawValue)" }
    var systemImage: String {
        switch self {
        case .timeline: return "rectangle.split.3x1"
        case .widget: return "hand.point.up.left"
        case .keyboard: return "keyboard"
        }
    }
}

/// One segment page: title, method tabs, the chosen method's animation or keys,
/// then the page's own body copy.
struct HelpFocusedSegmentPageView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .title) private var titleSize = TaptionTypographyMetrics.screenTitleFontSize
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    let title: String
    let spec: HelpGestureSpec
    /// The guide step the page reuses; `nil` for a page with its own copy.
    let step: HelpGuideStep?
    let bodyKey: String
    let copy: HelpGuideCopy
    let shortcutEntries: [KeyboardShortcutReference.Entry]

    @State private var method = HelpFocusedMethod.timeline

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var widgetSpec: HelpGestureSpec? {
        step?.gestureSpecID.flatMap(HelpGestureSpecCatalog.spec(for:))
    }

    private var methods: [HelpFocusedMethod] {
        var result: [HelpFocusedMethod] = [.timeline]
        if widgetSpec != nil { result.append(.widget) }
        if !shortcutEntries.isEmpty { result.append(.keyboard) }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                Text(title)
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if methods.count > 1 { tabs }
                methodContent
                ForEach(copy.paragraphs(bodyKey), id: \.self) { paragraph in
                    Text(paragraph)
                        .font(.system(size: bodySize))
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(TaptionPopupMetrics.contentPadding)
        }
    }

    private var tabs: some View {
        HelpGuideFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(methods) { item in
                let selected = item == method
                Button {
                    method = item
                } label: {
                    Label(copy.text(item.titleKey) ?? "", systemImage: item.systemImage)
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(selected ? palette.accentOnPrimary : palette.accentPrimary)
                        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                        .frame(minHeight: minimumHit)
                        .background(selected ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                        .taptionSoftControlChrome(border: selected ? palette.accentPrimaryStrongFill : palette.border)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("button.help.focused.method.\(item.rawValue)")
            }
        }
    }

    @ViewBuilder
    private var methodContent: some View {
        switch method {
        case .timeline:
            HelpGestureAnimationView(spec: spec, copy: copy)
        case .widget:
            if let widgetSpec {
                HelpGestureAnimationView(spec: widgetSpec, copy: copy)
                if widgetSpec.category == .fingerGesture {
                    HelpGesturePracticePad(copy: copy)
                }
            }
        case .keyboard:
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                HelpKeyboardVisualView(keyStrings: shortcutEntries.flatMap(\.keys), copy: copy)
                ForEach(shortcutEntries) { entry in
                    let label = copy.text(entry.localizationKey) ?? entry.fallbackLabel
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        HelpGuideKeyCapRowView(keys: entry.keys)
                        Text(label)
                            .font(.system(size: bodySize, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(label), \(HelpGuideKeyCapParser.spokenText(for: entry.keys))"))
                }
            }
        }
    }
}

/// The two ways to split or merge at the playhead, played together: two
/// fingers decide by how far they push; the handle decides by how long it waits.
struct HelpSplitComparisonView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize

    let copy: HelpGuideCopy

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            if let push = HelpGestureSpecCatalog.spec(for: "help-touch-widget-slide-12") {
                label("arrow.up.to.line", key: "help.focused.compare.push")
                HelpGestureAnimationView(spec: push, copy: copy)
            }
            if let dwell = HelpGestureSpecCatalog.spec(for: HelpGestureSpecCatalog.handleDragID) {
                label("timer", key: "help.focused.compare.dwell")
                HelpGestureAnimationView(spec: dwell, copy: copy)
            }
        }
    }

    private func label(_ symbol: String, key: String) -> some View {
        Label(copy.text(key) ?? "", systemImage: symbol)
            .font(.system(size: bodySize, weight: .semibold))
            .foregroundStyle(palette.accentPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
