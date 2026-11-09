import SwiftUI

/// Frames of the editor regions the tour can point at, published by the canvas.
struct HelpCoreTutorialAnchorKey: PreferenceKey {
    static let defaultValue: [HelpCoreTutorialAnchor: CGRect] = [:]

    static func reduce(
        value: inout [HelpCoreTutorialAnchor: CGRect],
        nextValue: () -> [HelpCoreTutorialAnchor: CGRect]
    ) {
        value.merge(nextValue()) { _, next in next }
    }
}

/// Global frames of individual controls, published by the controls themselves.
/// `EditorCanvasView` converts them into the root space the tour reads.
struct HelpCoreTutorialGlobalFrameKey: PreferenceKey {
    static let defaultValue: [HelpCoreTutorialAnchor: CGRect] = [:]

    static func reduce(
        value: inout [HelpCoreTutorialAnchor: CGRect],
        nextValue: () -> [HelpCoreTutorialAnchor: CGRect]
    ) {
        value.merge(nextValue()) { _, next in next }
    }
}

extension View {
    /// Publishes this control's global frame as a tour anchor. A nil anchor adds nothing.
    func helpCoreTutorialAnchor(_ anchor: HelpCoreTutorialAnchor?) -> some View {
        background {
            if let anchor {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: HelpCoreTutorialGlobalFrameKey.self,
                        value: [anchor: proxy.frame(in: .global)]
                    )
                }
            }
        }
    }
}

/// The core tour over the editor: a spotlight on the control a step is about, a
/// connector to it, and a callout card. The scrim, spotlight and connector are
/// `HelpTourChrome`, shared with the hands-on coach. Steps without a control show a
/// centered card. The editor underneath is not changed.
struct HelpCoreTutorialOverlay: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @ScaledMetric(relativeTo: .title) private var titleSize = TaptionTypographyMetrics.screenTitleFontSize
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    /// Editor region frames, in the editor's coordinate space.
    let anchors: [HelpCoreTutorialAnchor: CGRect]
    /// Owned by the host: opening the example leaves Home, which rebuilds this view.
    @Binding var index: Int
    /// Opens the example project; false keeps the tour on this step.
    var onOpenExample: () -> Bool = { true }
    /// The last card's primary action: hands on to the touch widget practice (owner
    /// 2026-11-06). The tour still ends through `onFinish` first.
    var onPracticeTouchWidget: (() -> Void)? = nil
    /// Called once when the tour ends, by Done or Skip.
    let onFinish: () -> Void

    @State private var cardHeight: CGFloat = 200

    private let chromeMetrics = HelpTourChromeMetrics.standard
    /// Room the card placement leaves for the connector beyond the spotlight.
    private let arrowLength: CGFloat = 36
    private let edgeMargin: CGFloat = 24

    private var steps: [HelpTourStep] { HelpTourCatalog.coreTour }
    private var step: HelpTourStep { steps[index] }
    private var isLast: Bool { index == steps.count - 1 }
    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let target = targetFrame()
            let layout = cardLayout(target: target, size: size)
            ZStack {
                HelpTourChrome(
                    target: target,
                    card: layout.frame,
                    side: layout.side,
                    size: size,
                    dim: .tour,
                    palette: palette,
                    metrics: chromeMetrics
                )
                card(layout: layout)
                targetProbe(target: target)
            }
            .frame(width: size.width, height: size.height)
            // The video stage's tap and pan live on the window, above every SwiftUI
            // control, so a card over the video lost its taps without this.
            .background(VideoSurfaceControlExclusion())
        }
        .ignoresSafeArea()
    }

    /// The union of the current step's published anchor frames, or nil when none is on screen.
    private func targetFrame() -> CGRect? {
        step.anchors.regions.compactMap { anchors[$0] }.reduce(CGRect?.none) { partial, frame in
            partial?.union(frame) ?? frame
        }
    }

    /// Automation-only: the spotlight is drawn, so a UI test reads its frame here.
    @ViewBuilder
    private func targetProbe(target: CGRect?) -> some View {
        if ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1" {
            let label: String = target.map {
                String(format: "%.1f|%.1f|%.1f|%.1f", locale: Locale(identifier: "en_US_POSIX"), $0.minX, $0.minY, $0.width, $0.height)
            } ?? "none"
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("probe.help.tutorial.core.target")
                .accessibilityLabel(Text(verbatim: label))
        }
    }

    private func card(layout: HelpCoreTutorialCardLayout) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            Text(appUILocalization.text(key: "help.tutorial.core.stepCount", source: "")
                .replacingOccurrences(of: "{current}", with: "\(index + 1)")
                .replacingOccurrences(of: "{total}", with: "\(steps.count)"))
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .accessibilityIdentifier("label.help.tutorial.core.progress")
            Text(appUILocalization.text(key: step.headlineKey, source: ""))
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(appUILocalization.text(
                key: UIDevice.current.userInterfaceIdiom == .phone ? step.phoneDetailKey : step.detailKey,
                source: ""
            ))
                .font(.system(size: bodySize))
                .foregroundStyle(palette.chromeInk(0.9))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                if isLast, onPracticeTouchWidget != nil {
                    textButton("help.tutorial.core.finish", identifier: "button.help.tutorial.core.finish") {
                        onFinish()
                    }
                } else {
                    textButton("help.tutorial.core.skip", identifier: "button.help.tutorial.core.skip") {
                        onFinish()
                    }
                }
                Spacer(minLength: 0)
                if index > 0 {
                    textButton("help.tutorial.core.back", identifier: "button.help.tutorial.core.back") {
                        index -= 1
                    }
                }
                if isLast, let onPracticeTouchWidget {
                    textButton(
                        "help.tutorial.core.practiceTouchWidget",
                        identifier: "button.help.tutorial.core.practiceTouchWidget",
                        prominent: true
                    ) {
                        onFinish()
                        onPracticeTouchWidget()
                    }
                } else if isLast {
                    textButton("help.tutorial.core.finish", identifier: "button.help.tutorial.core.finish", prominent: true) {
                        onFinish()
                    }
                } else if step.id == HelpTourCatalog.exampleOpenStepID {
                    textButton("help.tutorial.core.openExample", identifier: "button.help.tutorial.core.next", prominent: true) {
                        if onOpenExample() { index += 1 }
                    }
                } else {
                    textButton("help.tutorial.core.next", identifier: "button.help.tutorial.core.next", prominent: true) {
                        index += 1
                    }
                }
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(width: layout.frame.width, alignment: .leading)
        .background(palette.popupBackground)
        .taptionSoftControlChrome(border: palette.border)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
            cardHeight = height
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.help.tutorial.core")
        .position(x: layout.frame.midX, y: layout.frame.midY)
    }

    private func cardWidth(_ size: CGSize) -> CGFloat {
        min(size.width - edgeMargin * 2, 360)
    }

    private func cardLayout(target: CGRect?, size: CGSize) -> HelpCoreTutorialCardLayout {
        HelpCoreTutorialCardLayout.place(
            target: target,
            cardSize: CGSize(width: cardWidth(size), height: cardHeight),
            in: size,
            margin: edgeMargin,
            gap: chromeMetrics.spotlightInset + arrowLength,
            prefersLeading: step.prefersLeadingCard
        )
    }

    private func textButton(
        _ key: String,
        identifier: String,
        prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(appUILocalization.text(key: key, source: ""))
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(prominent ? palette.accentOnPrimary : palette.accentPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(minHeight: minimumHit)
                .background(prominent ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                .taptionSoftControlChrome(border: prominent ? palette.accentPrimaryStrongFill : palette.border)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
