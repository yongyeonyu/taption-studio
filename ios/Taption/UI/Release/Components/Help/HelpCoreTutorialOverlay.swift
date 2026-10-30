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
/// dashed arrow to it, and a callout card. Steps without a control show a
/// centered card. The editor underneath is not changed.
struct HelpCoreTutorialOverlay: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @ScaledMetric(relativeTo: .title) private var titleSize = TaptionTypographyMetrics.screenTitleFontSize
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    /// Editor region frames, in the editor's coordinate space.
    let anchors: [HelpCoreTutorialAnchor: CGRect]
    /// Called once when the tour ends, by Done or Skip.
    let onFinish: () -> Void

    @State private var index = 0
    @State private var cardHeight: CGFloat = 200

    private let spotlightInset: CGFloat = 8
    private let arrowLength: CGFloat = 36
    private let edgeMargin: CGFloat = 24

    private var steps: [HelpCoreTutorialStep] { HelpCoreTutorialStep.allCases }
    private var step: HelpCoreTutorialStep { steps[index] }
    private var isLast: Bool { index == steps.count - 1 }
    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let target = targetFrame()
            ZStack {
                spotlight(target: target, size: size)
                if let target {
                    arrow(to: target, size: size)
                }
                card(target: target, size: size)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
    }

    /// The union of the current step's published anchor frames, or nil when none is on screen.
    private func targetFrame() -> CGRect? {
        step.anchors.compactMap { anchors[$0] }.reduce(CGRect?.none) { partial, frame in
            partial?.union(frame) ?? frame
        }
    }

    private func spotlight(target: CGRect?, size: CGSize) -> some View {
        Path { path in
            path.addRect(CGRect(origin: .zero, size: size))
            if let target {
                path.addRoundedRect(
                    in: target.insetBy(dx: -spotlightInset, dy: -spotlightInset),
                    cornerSize: CGSize(width: 14, height: 14)
                )
            }
        }
        // The tour dims more than a modal sheet so the spotlight hole reads clearly.
        .fill(Color.black.opacity(TaptionDesignMetrics.markerPopupScrimOpacity), style: FillStyle(eoFill: true))
    }

    private func arrow(to target: CGRect, size: CGSize) -> some View {
        let cardAbove = target.midY > size.height / 2
        let centerY = cardCenterY(target: target, size: size, cardAbove: cardAbove)
        let headX = target.midX
        let tailX = min(max(headX, cardMinX(size) + edgeMargin), cardMaxX(size) - edgeMargin)
        // The tip lands just inside the spotlight so the arrow visibly reaches the control.
        let tipInset = min(target.height * 0.3, 16)
        let head = CGPoint(
            x: headX,
            y: cardAbove ? target.minY + tipInset : target.maxY - tipInset
        )
        let tail = CGPoint(
            x: tailX,
            y: cardAbove
                ? centerY + cardHeight / 2 + 6
                : centerY - cardHeight / 2 - 6
        )
        // The arrowhead points from the card toward the target.
        let direction: CGFloat = cardAbove ? 1 : -1
        return Path { path in
            path.move(to: tail)
            path.addQuadCurve(
                to: head,
                control: CGPoint(x: tail.x, y: (tail.y + head.y) / 2)
            )
            path.move(to: CGPoint(x: head.x - 7, y: head.y - 9 * direction))
            path.addLine(to: head)
            path.addLine(to: CGPoint(x: head.x + 7, y: head.y - 9 * direction))
        }
        .stroke(
            palette.accentPrimary,
            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [6, 6])
        )
    }

    private func card(target: CGRect?, size: CGSize) -> some View {
        let cardAbove = target.map { $0.midY > size.height / 2 } ?? false
        let centerY = target.map { cardCenterY(target: $0, size: size, cardAbove: cardAbove) }
            ?? size.height / 2
        return VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            Text(appUILocalization.text(key: "help.tutorial.core.stepCount", source: "")
                .replacingOccurrences(of: "{current}", with: "\(index + 1)")
                .replacingOccurrences(of: "{total}", with: "\(steps.count)"))
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .accessibilityIdentifier("label.help.tutorial.core.progress")
            Text(appUILocalization.text(key: step.titleKey, source: ""))
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(appUILocalization.text(key: step.bodyKey, source: ""))
                .font(.system(size: bodySize))
                .foregroundStyle(palette.chromeInk(0.9))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                textButton("help.tutorial.core.skip", identifier: "button.help.tutorial.core.skip") {
                    onFinish()
                }
                Spacer(minLength: 0)
                if index > 0 {
                    textButton("help.tutorial.core.back", identifier: "button.help.tutorial.core.back") {
                        index -= 1
                    }
                }
                if isLast {
                    textButton("help.tutorial.core.finish", identifier: "button.help.tutorial.core.finish", prominent: true) {
                        onFinish()
                    }
                } else {
                    textButton("help.tutorial.core.next", identifier: "button.help.tutorial.core.next", prominent: true) {
                        index += 1
                    }
                }
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(width: cardWidth(size), alignment: .leading)
        .background(palette.popupBackground)
        .taptionSoftControlChrome(border: palette.border)
        .background {
            GeometryReader { card in
                Color.clear
                    .onChange(of: card.size.height) { _, height in
                        cardHeight = height
                    }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.help.tutorial.core")
        .position(x: size.width / 2, y: centerY)
    }

    private func cardWidth(_ size: CGSize) -> CGFloat {
        min(size.width - edgeMargin * 2, 360)
    }

    private func cardMinX(_ size: CGSize) -> CGFloat {
        (size.width - cardWidth(size)) / 2
    }

    private func cardMaxX(_ size: CGSize) -> CGFloat {
        cardMinX(size) + cardWidth(size)
    }

    /// Places the card on the side of the target with more room, clear of the arrow.
    private func cardCenterY(target: CGRect, size: CGSize, cardAbove: Bool) -> CGFloat {
        let halfHeight = cardHeight / 2
        if cardAbove {
            let y = target.minY - spotlightInset - arrowLength - halfHeight
            return max(y, halfHeight + edgeMargin)
        }
        let y = target.maxY + spotlightInset + arrowLength + halfHeight
        return min(y, size.height - halfHeight - edgeMargin)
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
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(minHeight: minimumHit)
                .background(prominent ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                .taptionSoftControlChrome(border: prominent ? palette.accentPrimaryStrongFill : palette.border)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
