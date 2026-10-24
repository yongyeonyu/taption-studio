import SwiftUI

/// A trackpad gesture drawn over a recorded tutorial clip, so the reader sees
/// which fingers move and how while the real editor frames play underneath.
nonisolated enum HelpGestureOverlayKind: String, CaseIterable, Equatable, Sendable {
    case oneFingerScrub
    case holdPreciseScrub
    case doubleTapHoldShuttle
    case pinchZoom
    case twoFingerSwipe
    case twoFingerTap
    case threeFingerTap

    var labelKey: String { "help.gesture.overlay.\(rawValue)" }
}

nonisolated enum HelpGestureOverlayPolicy {
    /// Normalized band of the recorded landscape editor capture occupied by the
    /// touch widget (left of the special-button column).
    static let trackpadRegion = CGRect(x: 0.02, y: 0.66, width: 0.86, height: 0.29)
    /// One demonstration of one gesture.
    static let cycleDuration: TimeInterval = 2.4
    /// Pose shown when motion is reduced or playback is paused.
    static let restingProgress: Double = 0.6

    static func kinds(forStepID stepID: String) -> [HelpGestureOverlayKind] {
        switch stepID {
        case "help-tutorial-06-zoom": [.pinchZoom]
        case "help-tutorial-07-scrub": [.oneFingerScrub]
        case "help-tutorial-08-precise-scrub": [.holdPreciseScrub]
        case "help-tutorial-16-split-and-merge": [.twoFingerSwipe]
        case "help-tutorial-19-trackpad-gestures": HelpGestureOverlayKind.allCases
        default: []
        }
    }

    /// The gesture and its 0...1 progress at `elapsed`. A reference step with
    /// several gestures shows them one per cycle, in declaration order.
    static func pose(
        kinds: [HelpGestureOverlayKind],
        elapsed: TimeInterval
    ) -> (kind: HelpGestureOverlayKind, progress: Double)? {
        guard let first = kinds.first else { return nil }
        guard elapsed.isFinite, elapsed > 0 else { return (first, 0) }
        let cycle = Int(elapsed / cycleDuration)
        let progress = elapsed.truncatingRemainder(dividingBy: cycleDuration) / cycleDuration
        return (kinds[cycle % kinds.count], progress)
    }

    /// Rect of an aspect-fit image of `imageSize` inside `container`.
    static func fittedImageRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (container.width - size.width) / 2,
            y: (container.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }
}

struct HelpGestureOverlayView: View {
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kinds: [HelpGestureOverlayKind]
    let imageRect: CGRect
    let isAnimating: Bool
    let language: HelpLanguage

    @State private var startTime = Date.timeIntervalSinceReferenceDate

    private var animates: Bool { isAnimating && !reduceMotion }

    var body: some View {
        TimelineView(.animation(paused: !animates)) { timeline in
            let elapsed = animates
                ? timeline.date.timeIntervalSinceReferenceDate - startTime
                : HelpGestureOverlayPolicy.restingProgress * HelpGestureOverlayPolicy.cycleDuration
            if let pose = HelpGestureOverlayPolicy.pose(kinds: kinds, elapsed: elapsed) {
                let region = trackpadRect
                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in
                        draw(pose.kind, progress: pose.progress, in: region, context: &context)
                    }
                    Text(AppUILocalization(language: language).text(key: pose.kind.labelKey, source: ""))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(settings.palette.primaryText)
                        .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(settings.palette.cardBackground.opacity(0.92)))
                        .overlay(Capsule().stroke(settings.palette.accentPrimary, lineWidth: 1))
                        .offset(x: region.minX + 6, y: region.minY + 6)
                }
            }
        }
        .onChange(of: animates) { _, active in
            if active { startTime = Date.timeIntervalSinceReferenceDate }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var trackpadRect: CGRect {
        let band = HelpGestureOverlayPolicy.trackpadRegion
        return CGRect(
            x: imageRect.minX + imageRect.width * band.minX,
            y: imageRect.minY + imageRect.height * band.minY,
            width: imageRect.width * band.width,
            height: imageRect.height * band.height
        )
    }

    // MARK: Drawing

    private func draw(
        _ kind: HelpGestureOverlayKind,
        progress u: Double,
        in r: CGRect,
        context: inout GraphicsContext
    ) {
        let fingerRadius = max(6, r.height * 0.09)
        func p(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y)
        }
        func phase(_ from: Double, _ to: Double) -> Double {
            min(1, max(0, (u - from) / (to - from)))
        }
        switch kind {
        case .oneFingerScrub:
            let x = 0.30 + 0.40 * ease(phase(0.1, 0.9))
            arrow(from: p(0.30, 0.5), to: p(0.72, 0.5), context: &context)
            finger(at: p(x, 0.5), radius: fingerRadius, context: &context)
        case .holdPreciseScrub:
            let hold = phase(0.0, 0.35)
            let x = 0.34 + 0.24 * ease(phase(0.35, 0.95))
            if hold < 1 {
                ring(at: p(0.34, 0.5), radius: fingerRadius * (1.3 + 0.9 * hold), opacity: 1 - hold, context: &context)
            }
            for step in 0...6 {
                let tickX = 0.34 + 0.04 * Double(step)
                tick(at: p(tickX, 0.72), height: r.height * 0.12, context: &context)
            }
            arrow(from: p(0.34, 0.5), to: p(0.60, 0.5), context: &context)
            finger(at: p(x, 0.5), radius: fingerRadius, context: &context)
        case .doubleTapHoldShuttle:
            let tapOne = phase(0.0, 0.15)
            let tapTwo = phase(0.15, 0.30)
            if u < 0.15 { ring(at: p(0.30, 0.5), radius: fingerRadius * (1 + tapOne), opacity: 1 - tapOne, context: &context) }
            if u >= 0.15, u < 0.30 { ring(at: p(0.30, 0.5), radius: fingerRadius * (1 + tapTwo), opacity: 1 - tapTwo, context: &context) }
            let x = 0.30 + 0.46 * phase(0.30, 1.0) * phase(0.30, 1.0)
            arrow(from: p(0.30, 0.5), to: p(0.78, 0.5), context: &context)
            arrow(from: p(0.36, 0.5), to: p(0.84, 0.5), context: &context)
            finger(at: p(x, 0.5), radius: fingerRadius, opacity: u < 0.3 ? 0.55 : 1, context: &context)
        case .pinchZoom:
            let spread = 0.05 + 0.15 * ease(phase(0.1, 0.9))
            arrow(from: p(0.45, 0.5), to: p(0.28, 0.5), context: &context)
            arrow(from: p(0.55, 0.5), to: p(0.72, 0.5), context: &context)
            finger(at: p(0.5 - spread, 0.5), radius: fingerRadius, context: &context)
            finger(at: p(0.5 + spread, 0.5), radius: fingerRadius, context: &context)
        case .twoFingerSwipe:
            let y = 0.18 + 0.64 * ease(phase(0.1, 0.9))
            var catchLine = Path()
            catchLine.move(to: p(0.36, 0.5))
            catchLine.addLine(to: p(0.64, 0.5))
            context.stroke(catchLine, with: .color(settings.palette.accentPrimary.opacity(0.6)),
                           style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            arrow(from: p(0.5, 0.18), to: p(0.5, 0.86), context: &context)
            finger(at: p(0.45, y), radius: fingerRadius, context: &context)
            finger(at: p(0.55, y), radius: fingerRadius, context: &context)
        case .twoFingerTap, .threeFingerTap:
            let offsets: [Double] = kind == .twoFingerTap ? [-0.05, 0.05] : [-0.08, 0, 0.08]
            let tap = phase(0.2, 0.6)
            for offset in offsets {
                if tap > 0, tap < 1 {
                    ring(at: p(0.5 + offset, 0.5), radius: fingerRadius * (1 + tap), opacity: 1 - tap, context: &context)
                }
                finger(at: p(0.5 + offset, 0.5), radius: fingerRadius,
                       opacity: u < 0.2 || u > 0.6 ? 0.45 : 1, context: &context)
            }
        }
    }

    private func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    private func finger(at c: CGPoint, radius: CGFloat, opacity: Double = 1, context: inout GraphicsContext) {
        let rect = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(settings.palette.accentPrimary.opacity(0.35 * opacity)))
        context.stroke(Path(ellipseIn: rect), with: .color(settings.palette.accentPrimary.opacity(opacity)), lineWidth: 2)
    }

    private func ring(at c: CGPoint, radius: CGFloat, opacity: Double, context: inout GraphicsContext) {
        let rect = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: rect), with: .color(settings.palette.accentPrimary.opacity(max(0, opacity))), lineWidth: 1.5)
    }

    private func tick(at c: CGPoint, height: CGFloat, context: inout GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - height / 2))
        path.addLine(to: CGPoint(x: c.x, y: c.y + height / 2))
        context.stroke(path, with: .color(settings.palette.accentPrimary.opacity(0.6)), lineWidth: 1)
    }

    private func arrow(from start: CGPoint, to end: CGPoint, context: inout GraphicsContext) {
        let color = settings.palette.accentPrimary.opacity(0.75)
        var shaft = Path()
        shaft.move(to: start)
        shaft.addLine(to: end)
        context.stroke(shaft, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 4]))
        let angle = atan2(end.y - start.y, end.x - start.x)
        let head: CGFloat = 8
        var tip = Path()
        tip.move(to: CGPoint(x: end.x - head * cos(angle - .pi / 6), y: end.y - head * sin(angle - .pi / 6)))
        tip.addLine(to: end)
        tip.addLine(to: CGPoint(x: end.x - head * cos(angle + .pi / 6), y: end.y - head * sin(angle + .pi / 6)))
        context.stroke(tip, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }
}
