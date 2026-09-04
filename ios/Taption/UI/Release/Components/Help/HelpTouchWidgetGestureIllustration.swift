import Foundation
import SwiftUI

enum HelpGestureHandAssets {
    static let oneFinger = "HelpGestureHandOne"
    static let twoFingers = "HelpGestureHandTwo"
    static let threeFingers = "HelpGestureHandThree"
    static let all = [oneFinger, twoFingers, threeFingers]
}

struct HelpTouchWidgetGestureIllustration: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var illustrationHeight = 96

    let slideID: String

    @State private var isOnScreen = false
    @State private var animationStartTime: TimeInterval = 0
    @State private var reducedMotionPlaybackID = 0
    @State private var isReducedMotionPlaying = false
    @State private var reducedMotionCompleted = false

    private var palette: EditorChromePalette {
        editorInterfaceSettings.palette
    }

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: HelpGestureAnimationPolicy.frameDuration,
                paused: !timelineIsActive
            )
        ) { timeline in
            let animationFrame = HelpGestureAnimationPolicy.frame(
                at: timelineIsActive
                    ? timeline.date.timeIntervalSinceReferenceDate - animationStartTime
                    : 0,
                duration: animationDuration,
                loops: timelineIsActive && !reduceMotion,
                isPlaying: timelineIsActive && isReducedMotionPlaying,
                completed: isOnScreen && scenePhase == .active && reducedMotionCompleted
            )

            Canvas { context, size in
                let bounds = CGRect(origin: .zero, size: size)
                let card = bounds.insetBy(dx: 1, dy: 1)
                context.fill(
                    Path(roundedRect: card, cornerRadius: 10),
                    with: .color(palette.touchWidgetBase)
                )
                context.stroke(
                    Path(roundedRect: card, cornerRadius: 10),
                    with: .color(palette.touchWidgetBorder),
                    lineWidth: 1
                )

                switch slideID {
                case "help-touch-widget-slide-1":
                    let x = 0.34 + 0.42 * animationFrame.progress
                    drawFinger(in: &context, at: point(x, 0.50, size))
                    drawArrow(in: &context, from: point(0.45, 0.50, size), to: point(0.76, 0.50, size))
                case "help-touch-widget-slide-2":
                    let x = 0.32 + 0.40 * animationFrame.progress
                    drawHoldRing(in: &context, at: point(x, 0.50, size), progress: animationFrame.progress)
                    drawFinger(in: &context, at: point(x, 0.50, size))
                    drawArrow(in: &context, from: point(0.44, 0.50, size), to: point(0.72, 0.50, size))
                case "help-touch-widget-slide-3":
                    let x = 0.30 + 0.48 * animationFrame.progress
                    drawTapRings(in: &context, at: point(0.30, 0.50, size), count: 2, progress: animationFrame.progress)
                    drawFinger(in: &context, at: point(x, 0.50, size))
                    drawArrow(in: &context, from: point(0.43, 0.50, size), to: point(0.78, 0.50, size), isFast: true)
                case "help-touch-widget-slide-4":
                    let spread = 0.04 + 0.16 * animationFrame.progress
                    let leftContact = point(0.50 - spread, 0.45, size)
                    let rightContact = point(0.50 + spread, 0.45, size)
                    drawContact(in: &context, at: leftContact)
                    drawContact(in: &context, at: rightContact)
                    drawHand(
                        in: &context,
                        at: point(0.50, 0.45, size),
                        fingerCount: 2,
                        widthScale: 0.82 + 0.36 * animationFrame.progress
                    )
                case "help-touch-widget-slide-5":
                    drawTapCluster(in: &context, center: point(0.50, 0.5, size), fingers: 2, taps: 2, progress: animationFrame.progress)
                case "help-touch-widget-slide-6":
                    drawSplitHandle(in: &context, size: size)
                    let x = 0.38 + 0.27 * animationFrame.progress
                    drawFinger(in: &context, at: point(x, 0.68, size))
                    drawArrow(in: &context, from: point(0.45, 0.68, size), to: point(0.65, 0.68, size))
                case "help-touch-widget-slide-7":
                    drawKeyboard(in: &context, size: size)
                    let x = 0.25 + 0.40 * animationFrame.progress
                    drawFinger(in: &context, at: point(x, 0.35, size))
                    drawArrow(in: &context, from: point(0.35, 0.35, size), to: point(0.65, 0.35, size))
                case "help-touch-widget-slide-8":
                    drawButtonRail(in: &context, size: size, count: 1, highlighted: 0)
                    drawFinger(in: &context, at: point(0.50, 0.50, size))
                    drawTapRings(in: &context, at: point(0.50, 0.50, size), count: 1, progress: animationFrame.progress)
                case "help-touch-widget-slide-9":
                    drawDirectionalButton(in: &context, size: size, progress: animationFrame.progress)
                case "help-touch-widget-slide-11":
                    drawVerticalMarker(in: &context, x: size.width * 0.5, size: size)
                    let y = 0.28 + 0.40 * animationFrame.progress
                    drawFinger(in: &context, at: point(0.50, y, size))
                    drawArrow(in: &context, from: point(0.50, 0.36, size), to: point(0.50, 0.72, size))
                case "help-touch-widget-slide-12":
                    drawVerticalMarker(in: &context, x: size.width * 0.5, size: size)
                    let y = 0.72 - 0.40 * animationFrame.progress
                    drawFinger(in: &context, at: point(0.50, y, size))
                    drawArrow(in: &context, from: point(0.50, 0.64, size), to: point(0.50, 0.28, size))
                case "help-touch-widget-slide-13":
                    drawTapCluster(in: &context, center: point(0.50, 0.5, size), fingers: 2, taps: 1, progress: animationFrame.progress)
                case "help-touch-widget-slide-14":
                    drawTapCluster(in: &context, center: point(0.50, 0.5, size), fingers: 3, taps: 1, progress: animationFrame.progress)
                case "help-touch-widget-slide-15":
                    drawPopupAction(in: &context, size: size, highlighted: 1, progress: animationFrame.progress)
                    drawFinger(in: &context, at: point(0.66, 0.50, size))
                    drawTapRings(in: &context, at: point(0.66, 0.50, size), count: 1, progress: animationFrame.progress)
                case "help-touch-widget-slide-16":
                    drawPopupAction(in: &context, size: size, highlighted: 0, progress: animationFrame.progress)
                    drawFinger(in: &context, at: point(0.34, 0.50, size))
                    drawTapRings(in: &context, at: point(0.34, 0.50, size), count: 1, progress: animationFrame.progress)
                case "help-touch-widget-slide-17":
                    drawSpecialAction(in: &context, size: size, slideID: slideID, progress: animationFrame.progress, hold: true)
                case "help-touch-widget-slide-18":
                    drawSpecialAction(in: &context, size: size, slideID: slideID, progress: animationFrame.progress, hold: true)
                case "help-touch-widget-slide-19":
                    drawPlaybackMenuGuides(in: &context, size: size, progress: animationFrame.progress)
                case "help-touch-widget-slide-20":
                    drawDirectionalSpecialAction(in: &context, size: size, progress: animationFrame.progress)
                case "help-touch-widget-slide-21",
                     "help-touch-widget-slide-22",
                     "help-touch-widget-slide-23",
                     "help-touch-widget-slide-24",
                     "help-touch-widget-slide-25",
                     "help-touch-widget-slide-26",
                     "help-touch-widget-slide-27",
                     "help-touch-widget-slide-28",
                     "help-touch-widget-slide-29",
                     "help-touch-widget-slide-30",
                     "help-touch-widget-slide-31",
                     "help-touch-widget-slide-32",
                     "help-touch-widget-slide-33",
                     "help-touch-widget-slide-34":
                    drawSpecialAction(in: &context, size: size, slideID: slideID, progress: animationFrame.progress)
                default:
                    drawZoomControls(in: &context, size: size)
                    drawTapRings(in: &context, at: point(0.66, 0.51, size), count: 1, progress: animationFrame.progress)
                    drawFinger(in: &context, at: point(0.66, 0.51, size))
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: illustrationHeight)
        .contentShape(Rectangle())
        .onTapGesture(perform: replayReducedMotion)
        .onAppear {
            isOnScreen = true
            animationStartTime = Date().timeIntervalSinceReferenceDate
            reducedMotionCompleted = false
        }
        .onDisappear {
            isOnScreen = false
            isReducedMotionPlaying = false
            reducedMotionPlaybackID += 1
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                guard isOnScreen else { return }
                animationStartTime = Date().timeIntervalSinceReferenceDate
                isReducedMotionPlaying = false
                reducedMotionCompleted = false
                reducedMotionPlaybackID += 1
            } else {
                isReducedMotionPlaying = false
                reducedMotionPlaybackID += 1
            }
        }
        .onChange(of: reduceMotion) { _, _ in
            animationStartTime = Date().timeIntervalSinceReferenceDate
            isReducedMotionPlaying = false
            reducedMotionCompleted = false
            reducedMotionPlaybackID += 1
        }
        .task(id: reducedMotionPlaybackID) {
            guard reduceMotion, isReducedMotionPlaying else { return }
            do {
                try await Task.sleep(
                    nanoseconds: UInt64(animationDuration * 1_000_000_000)
                )
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            isReducedMotionPlaying = false
            reducedMotionCompleted = true
        }
        .accessibilityHidden(true)
    }

    private var animationDuration: TimeInterval {
        HelpGestureAnimationPolicy.spec(for: slideID)?.durationSeconds ?? 1
    }

    private var timelineIsActive: Bool {
        isOnScreen && scenePhase == .active && (!reduceMotion || isReducedMotionPlaying)
    }

    private func replayReducedMotion() {
        guard reduceMotion, isOnScreen, scenePhase == .active else { return }
        animationStartTime = Date().timeIntervalSinceReferenceDate
        isReducedMotionPlaying = true
        reducedMotionCompleted = false
        reducedMotionPlaybackID += 1
    }

    private func point(_ x: CGFloat, _ y: CGFloat, _ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * x, y: size.height * y)
    }

    private func drawFinger(
        in context: inout GraphicsContext,
        at center: CGPoint
    ) {
        drawContact(in: &context, at: center)
        drawHand(in: &context, at: center, fingerCount: 1)
    }

    private func drawContact(
        in context: inout GraphicsContext,
        at center: CGPoint
    ) {
        let radius: CGFloat = 9
        let rect = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        context.fill(Path(ellipseIn: rect), with: .color(palette.accentPrimary.opacity(0.24)))
        context.stroke(Path(ellipseIn: rect), with: .color(palette.accentPrimary), lineWidth: 2)
    }

    private func drawHand(
        in context: inout GraphicsContext,
        at contactCenter: CGPoint,
        fingerCount: Int,
        widthScale: Double = 1
    ) {
        let assetName: String
        let horizontalAnchor: CGFloat
        switch fingerCount {
        case 2:
            assetName = HelpGestureHandAssets.twoFingers
            horizontalAnchor = 0.34
        case 3:
            assetName = HelpGestureHandAssets.threeFingers
            horizontalAnchor = 0.36
        default:
            assetName = HelpGestureHandAssets.oneFinger
            horizontalAnchor = 0.29
        }

        let image = context.resolve(Image(assetName))
        let defaultHeight: CGFloat = fingerCount == 1 ? 56 : 50
        let height = min(defaultHeight, max(34, contactCenter.y / 0.91))
        let aspectRatio = image.size.width / max(image.size.height, 1)
        let width = height * aspectRatio * CGFloat(widthScale)
        let rect = CGRect(
            x: contactCenter.x - width * horizontalAnchor,
            y: contactCenter.y - height * 0.91,
            width: width,
            height: height
        )
        context.draw(image, in: rect)
    }

    private func drawArrow(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        isFast: Bool = false
    ) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        path.move(to: end)
        path.addLine(to: CGPoint(x: end.x - 8, y: end.y - 5))
        path.move(to: end)
        path.addLine(to: CGPoint(x: end.x - 8, y: end.y + 5))
        context.stroke(
            path,
            with: .color(palette.accentSecondary),
            style: StrokeStyle(lineWidth: isFast ? 3 : 2, lineCap: .round, lineJoin: .round)
        )
        if isFast {
            var second = Path()
            let offset: CGFloat = 9
            second.move(to: CGPoint(x: start.x, y: start.y + offset))
            second.addLine(to: CGPoint(x: end.x, y: end.y + offset))
            context.stroke(second, with: .color(palette.accentSecondary.opacity(0.55)), lineWidth: 2)
        }
    }

    private func drawHoldRing(
        in context: inout GraphicsContext,
        at center: CGPoint,
        progress: Double
    ) {
        let radius = 11 + 6 * progress
        let rect = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        context.stroke(
            Path(ellipseIn: rect),
            with: .color(palette.accentWarning.opacity(0.55 + 0.35 * progress)),
            lineWidth: 2
        )
    }

    private func drawTapRings(
        in context: inout GraphicsContext,
        at center: CGPoint,
        count: Int,
        progress: Double
    ) {
        for index in 0..<count {
            let radius = CGFloat(10 + index * 7) + CGFloat(progress) * 8
            let rect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(palette.accentSecondary.opacity(0.75 - Double(index) * 0.2)),
                lineWidth: 1.5
            )
        }
    }

    private func drawTapCluster(
        in context: inout GraphicsContext,
        center: CGPoint,
        fingers: Int,
        taps: Int,
        progress: Double
    ) {
        let spacing: CGFloat = 20
        let firstX = center.x - CGFloat(fingers - 1) * spacing / 2
        for finger in 0..<fingers {
            let fingerCenter = CGPoint(x: firstX + CGFloat(finger) * spacing, y: center.y)
            drawContact(in: &context, at: fingerCenter)
            drawTapRings(in: &context, at: fingerCenter, count: taps, progress: progress)
        }
        drawHand(in: &context, at: center, fingerCount: fingers)
    }

    private func drawVerticalMarker(
        in context: inout GraphicsContext,
        x: CGFloat,
        size: CGSize
    ) {
        var marker = Path()
        marker.move(to: CGPoint(x: x, y: size.height * 0.18))
        marker.addLine(to: CGPoint(x: x, y: size.height * 0.82))
        context.stroke(marker, with: .color(palette.accentWarning), lineWidth: 2)
    }

    private func drawSplitHandle(in context: inout GraphicsContext, size: CGSize) {
        drawVerticalMarker(in: &context, x: size.width * 0.5, size: size)
        let diamond = Path { path in
            path.move(to: point(0.50, 0.30, size))
            path.addLine(to: point(0.54, 0.40, size))
            path.addLine(to: point(0.50, 0.50, size))
            path.addLine(to: point(0.46, 0.40, size))
            path.closeSubpath()
        }
        context.fill(diamond, with: .color(palette.accentPrimary))
    }

    private func drawKeyboard(in context: inout GraphicsContext, size: CGSize) {
        let keyboard = CGRect(
            x: size.width * 0.18,
            y: size.height * 0.56,
            width: size.width * 0.64,
            height: size.height * 0.28
        )
        context.fill(Path(roundedRect: keyboard, cornerRadius: 5), with: .color(palette.chromeWash(0.14)))
        for row in 0..<2 {
            for column in 0..<7 {
                let key = CGRect(
                    x: keyboard.minX + 7 + CGFloat(column) * (keyboard.width - 14) / 7,
                    y: keyboard.minY + 6 + CGFloat(row) * 13,
                    width: 9,
                    height: 7
                )
                context.fill(Path(roundedRect: key, cornerRadius: 1), with: .color(palette.chromeInk(0.55)))
            }
        }
    }

    private func drawButtonRail(
        in context: inout GraphicsContext,
        size: CGSize,
        count: Int,
        highlighted: Int
    ) {
        let gap: CGFloat = 4
        let width = min(26, (size.width - 48 - CGFloat(count - 1) * gap) / CGFloat(count))
        let total = CGFloat(count) * width + CGFloat(count - 1) * gap
        let startX = (size.width - total) / 2
        for index in 0..<count {
            let rect = CGRect(x: startX + CGFloat(index) * (width + gap), y: size.height * 0.34, width: width, height: size.height * 0.34)
            context.fill(
                Path(roundedRect: rect, cornerRadius: 4),
                with: .color(index == highlighted ? palette.accentPrimary.opacity(0.28) : palette.chromeWash(0.10))
            )
            context.stroke(Path(roundedRect: rect, cornerRadius: 4), with: .color(palette.chromeInk(0.28)), lineWidth: 1)
        }
    }

    private func drawDirectionalButton(
        in context: inout GraphicsContext,
        size: CGSize,
        progress: Double
    ) {
        let totalWidth = min(size.width * 0.60, 116)
        let gap: CGFloat = 4
        let width = (totalWidth - gap) / 2
        let y = size.height * 0.34
        let left = CGRect(x: (size.width - totalWidth) / 2, y: y, width: width, height: size.height * 0.34)
        let right = CGRect(x: left.maxX + gap, y: y, width: width, height: left.height)
        for (index, rect) in [left, right].enumerated() {
            context.fill(
                Path(roundedRect: rect, cornerRadius: 5),
                with: .color(index == 1 ? palette.accentPrimary.opacity(0.28) : palette.chromeWash(0.10))
            )
            context.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.chromeInk(0.28)), lineWidth: 1)
            drawChevron(
                in: &context,
                center: CGPoint(x: rect.midX, y: rect.midY),
                direction: index == 0 ? -1 : 1
            )
        }
        let x = left.midX + (right.midX - left.midX) * CGFloat(progress)
        drawFinger(in: &context, at: CGPoint(x: x, y: size.height * 0.50))
        drawTapRings(in: &context, at: CGPoint(x: x, y: size.height * 0.50), count: 1, progress: progress)
    }

    private func drawChevron(
        in context: inout GraphicsContext,
        center: CGPoint,
        direction: CGFloat
    ) {
        var path = Path()
        path.move(to: CGPoint(x: center.x - direction * 5, y: center.y - 6))
        path.addLine(to: CGPoint(x: center.x + direction * 4, y: center.y))
        path.addLine(to: CGPoint(x: center.x - direction * 5, y: center.y + 6))
        context.stroke(path, with: .color(palette.accentPrimary), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private func drawPopupAction(
        in context: inout GraphicsContext,
        size: CGSize,
        highlighted: Int,
        progress: Double
    ) {
        let count = 2
        let gap: CGFloat = 7
        let width: CGFloat = 54
        let startX = (size.width - width * 2 - gap) / 2
        for index in 0..<count {
            let rect = CGRect(x: startX + CGFloat(index) * (width + gap), y: size.height * 0.34, width: width, height: size.height * 0.32)
            context.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(index == highlighted ? palette.accentPrimary.opacity(0.30) : palette.chromeWash(0.10)))
            context.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.chromeInk(0.30)), lineWidth: 1)
            if index == 0 {
                drawX(in: &context, rect: rect)
            } else {
                drawCheck(in: &context, rect: rect)
            }
        }
        _ = progress
    }

    private func drawPlaybackMenuGuides(
        in context: inout GraphicsContext,
        size: CGSize,
        progress: Double
    ) {
        let spacing = size.width * 0.12
        let startX = size.width * 0.26
        for index in 0..<5 {
            let x = startX + CGFloat(index) * spacing
            var guide = Path()
            guide.move(to: CGPoint(x: x, y: size.height * 0.23))
            guide.addLine(to: CGPoint(x: x, y: size.height * 0.78))
            context.stroke(guide, with: .color(index == 2 ? palette.accentPrimary : palette.chromeInk(0.26)), lineWidth: index == 2 ? 3 : 1)
        }
        let x = startX + CGFloat(progress) * spacing * 2
        drawFinger(in: &context, at: CGPoint(x: x, y: size.height * 0.50))
        drawHoldRing(in: &context, at: CGPoint(x: x, y: size.height * 0.50), progress: progress)
    }

    private func drawDirectionalSpecialAction(
        in context: inout GraphicsContext,
        size: CGSize,
        progress: Double
    ) {
        drawDirectionalButton(in: &context, size: size, progress: progress)
    }

    private func drawSpecialAction(
        in context: inout GraphicsContext,
        size: CGSize,
        slideID: String,
        progress: Double,
        hold: Bool = false
    ) {
        let symbols: [String: String] = [
            "help-touch-widget-slide-21": "playpause.fill",
            "help-touch-widget-slide-22": "repeat",
            "help-touch-widget-slide-24": "scissors",
            "help-touch-widget-slide-25": "scissors",
            "help-touch-widget-slide-26": "eraser",
            "help-touch-widget-slide-27": "lasso",
            "help-touch-widget-slide-30": "pencil",
            "help-touch-widget-slide-31": "square.and.arrow.down",
            "help-touch-widget-slide-32": "mic.fill",
            "help-touch-widget-slide-33": "arrow.uturn.backward",
            "help-touch-widget-slide-34": "arrow.uturn.forward"
        ]
        let rect = CGRect(x: size.width * 0.34, y: size.height * 0.30, width: size.width * 0.32, height: size.height * 0.40)
        context.fill(Path(roundedRect: rect, cornerRadius: 7), with: .color(palette.accentPrimary.opacity(0.24)))
        context.stroke(Path(roundedRect: rect, cornerRadius: 7), with: .color(palette.accentPrimary.opacity(0.75)), lineWidth: 1.5)
        if let symbol = symbols[slideID] {
            let image = context.resolve(Image(systemName: symbol))
            context.draw(image, in: rect.insetBy(dx: 12, dy: 12))
        } else {
            drawAbstractGlyph(in: &context, rect: rect, slideID: slideID)
        }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        drawFinger(in: &context, at: center)
        if hold {
            drawHoldRing(in: &context, at: center, progress: progress)
        } else {
            drawTapRings(in: &context, at: center, count: 1, progress: progress)
        }
    }

    private func drawAbstractGlyph(
        in context: inout GraphicsContext,
        rect: CGRect,
        slideID: String
    ) {
        var glyph = Path()
        if slideID == "help-touch-widget-slide-23" {
            glyph.move(to: CGPoint(x: rect.midX, y: rect.minY + 12))
            glyph.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 12))
        } else if slideID == "help-touch-widget-slide-28" {
            for index in 0..<3 {
                let x = rect.minX + 16 + CGFloat(index) * 10
                glyph.addEllipse(in: CGRect(x: x, y: rect.midY - 3, width: 6, height: 6))
            }
        } else {
            glyph.move(to: CGPoint(x: rect.minX + 14, y: rect.midY - 5))
            glyph.addLine(to: CGPoint(x: rect.maxX - 14, y: rect.midY - 5))
            glyph.move(to: CGPoint(x: rect.minX + 14, y: rect.midY + 5))
            glyph.addLine(to: CGPoint(x: rect.maxX - 14, y: rect.midY + 5))
        }
        context.stroke(glyph, with: .color(palette.accentPrimary), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private func drawX(in context: inout GraphicsContext, rect: CGRect) {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 16, y: rect.minY + 10))
        path.addLine(to: CGPoint(x: rect.maxX - 16, y: rect.maxY - 10))
        path.move(to: CGPoint(x: rect.maxX - 16, y: rect.minY + 10))
        path.addLine(to: CGPoint(x: rect.minX + 16, y: rect.maxY - 10))
        context.stroke(path, with: .color(palette.accentWarning), lineWidth: 2)
    }

    private func drawCheck(in context: inout GraphicsContext, rect: CGRect) {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 14, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX - 2, y: rect.maxY - 12))
        path.addLine(to: CGPoint(x: rect.maxX - 12, y: rect.minY + 10))
        context.stroke(path, with: .color(palette.accentPrimary), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private func drawButtonGrid(in context: inout GraphicsContext, size: CGSize) {
        let cell = CGSize(width: 42, height: 24)
        let gap: CGFloat = 7
        let startX = (size.width - cell.width * 2 - gap) / 2
        let startY = (size.height - cell.height * 3 - gap * 2) / 2
        for row in 0..<3 {
            for column in 0..<2 {
                let rect = CGRect(
                    x: startX + CGFloat(column) * (cell.width + gap),
                    y: startY + CGFloat(row) * (cell.height + gap),
                    width: cell.width,
                    height: cell.height
                )
                context.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.accentPrimary.opacity(0.14)))
                context.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.accentPrimary.opacity(0.6)), lineWidth: 1)
            }
        }
    }

    private func drawZoomControls(in context: inout GraphicsContext, size: CGSize) {
        drawButtonRail(in: &context, size: size, count: 4, highlighted: 2)
        let center = point(0.5, 0.51, size)
        var cross = Path()
        cross.move(to: CGPoint(x: center.x - 6, y: center.y))
        cross.addLine(to: CGPoint(x: center.x + 6, y: center.y))
        cross.move(to: CGPoint(x: center.x, y: center.y - 6))
        cross.addLine(to: CGPoint(x: center.x, y: center.y + 6))
        context.stroke(cross, with: .color(palette.accentPrimary), lineWidth: 2)
    }
}
