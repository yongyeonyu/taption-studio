import SwiftUI
import UIKit

/// FINALiER "F." launch splash (owner, 2026-11-06).
///
/// Sequence: the three capsule bars drop in blue → green → red order and land
/// upright (0°) as an F; the overlaps light up yellow and magenta. The F then
/// leans to 9°, the period pops in past the end of the green bar, and the mark
/// shrinks to the left while the "FINALiER" wordmark fades in on its baseline.
/// There is no plate behind the mark: the screen is the app background colour.
/// Reduce Motion shows the finished lockup only.
///
/// Geometry is authored on the app icon's 1024 grid so the splash's final frame
/// matches `AppIcon` exactly; every frame is drawn from `FrameState(at:)`.
struct TaptionLaunchSplashView: View {
    let onFinished: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate: Date?
    @State private var isFadingOut = false

    /// The splash is shown before the editor environment exists, so it reads
    /// the theme runtime mirror for the app background / text roles.
    private let palette = EditorChromePalette.runtimeMirror

    var body: some View {
        let wordmark = appUILocalization.text("FINALiER")
        let textColor = palette.primaryText
        let dotColors = palette.isWhiteModeEnabled
            ? (Self.hex(0x3A3A40), Self.hex(0x0E0E11))
            : (Self.hex(0xFFFFFF), Self.hex(0xD9DBE3))
        let startDate = startDate
        let reduceMotion = reduceMotion
        TimelineView(.animation(minimumInterval: nil, paused: isFadingOut)) { timeline in
            Canvas { context, size in
                let elapsed = startDate.map {
                    timeline.date.timeIntervalSince($0) * Timing.playbackSpeed
                } ?? 0
                let time = reduceMotion ? Timing.end : min(max(elapsed, 0), Timing.end)
                Self.draw(
                    in: &context,
                    size: size,
                    state: FrameState(at: time),
                    wordmark: wordmark,
                    textColor: textColor,
                    dotColors: dotColors
                )
            }
        }
        .background(palette.appBackground)
        .opacity(isFadingOut ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wordmark)
        .accessibilityIdentifier("overlay.launch_splash")
        .onAppear(perform: runSequence)
    }

    /// Wall-clock seconds from appearance to the start of the fade-out.
    static func visibleSeconds(reduceMotion: Bool) -> Double {
        (reduceMotion ? Timing.reducedMotionHold : Timing.end + Timing.hold)
            / Timing.playbackSpeed
    }

    /// Wall-clock seconds of the fade-out.
    static var fadeOutSeconds: Double { Timing.fadeOut / Timing.playbackSpeed }

    private func runSequence() {
        startDate = Date()
        let visible = Self.visibleSeconds(reduceMotion: reduceMotion)
        let fadeOut = Self.fadeOutSeconds
        DispatchQueue.main.asyncAfter(deadline: .now() + visible) {
            withAnimation(.easeIn(duration: fadeOut)) {
                isFadingOut = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + fadeOut) {
                onFinished()
            }
        }
    }
}

// MARK: - Timing

private enum Timing {
    /// Owner 2026-11-30 (SPLFST1130): the splash runs 100x faster. The
    /// authored timeline below stays in its original seconds; wall-clock time
    /// is authored time divided by this factor.
    static let playbackSpeed: Double = 100
    static let drop: Double = 0.42
    static let stagger: Double = 0.18
    static let tilt: ClosedRange<Double> = 0.95...1.30
    static let dot: ClosedRange<Double> = 1.20...1.50
    static let lockup: ClosedRange<Double> = 1.65...2.15
    static let wordmark: ClosedRange<Double> = 1.95...2.40
    static let end: Double = 2.40
    static let hold: Double = 0.7
    static let reducedMotionHold: Double = 1.0
    static let fadeOut: Double = 0.4

    static func progress(_ time: Double, _ range: ClosedRange<Double>) -> Double {
        min(max((time - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    static func easeOutBack(_ x: Double, overshoot s: Double = 1.4) -> Double {
        let u = x - 1
        return 1 + (s + 1) * u * u * u + s * u * u
    }

    static func easeInOutCubic(_ x: Double) -> Double {
        x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }
}

// MARK: - Mark geometry (1024 icon grid)

private enum Mark {
    static let stroke: CGFloat = 136
    static let capHeight: CGFloat = 580
    static let armGap: CGFloat = 96
    static let topArm: CGFloat = 464
    static let middleArm: CGFloat = 356
    static let dotRadius: CGFloat = 46
    /// The period's right edge sits this far inside the green bar's end.
    static let dotInset: CGFloat = 10
    static let slantDegrees: CGFloat = 9
    /// Bars start this far above their slot (glyph units).
    static let fallDistance: CGFloat = 760

    static let capTop = 512 - capHeight / 2
    static let stemBottomY = capTop + capHeight - stroke / 2
    static let topArmY = capTop + stroke / 2
    static let middleArmY = capTop + stroke + armGap + stroke / 2
    /// Visible width of the finished "F." (stem foot to green bar end; the
    /// period sits inside that end).
    static let span = tan(slantDegrees * .pi / 180) * (stemBottomY - topArmY)
        + topArm
    /// Stem foot centre: the pivot the F leans around.
    static let pivotX = 512 - span / 2 + stroke / 2
    /// Drawing box around the glyph (shadow padding included).
    static let box = CGRect(x: 512 - 387, y: 162, width: 774, height: 700)
}

private struct FrameState {
    var slantDegrees: CGFloat
    var dropBlue: CGFloat, dropGreen: CGFloat, dropRed: CGFloat
    var showsBlue: Bool, showsGreen: Bool, showsRed: Bool
    var dotScale: CGFloat
    var lockup: CGFloat
    var wordmark: CGFloat

    init(at time: Double) {
        func drop(_ index: Int) -> (CGFloat, Bool) {
            let u = Timing.progress(time - Double(index) * Timing.stagger, 0...Timing.drop)
            guard time - Double(index) * Timing.stagger > 0 else { return (-Mark.fallDistance, false) }
            return (-Mark.fallDistance * CGFloat(1 - Timing.easeOutBack(u)), true)
        }
        (dropBlue, showsBlue) = drop(0)
        (dropGreen, showsGreen) = drop(1)
        (dropRed, showsRed) = drop(2)
        slantDegrees = Mark.slantDegrees * CGFloat(Timing.easeInOutCubic(Timing.progress(time, Timing.tilt)))
        let dot = Timing.progress(time, Timing.dot)
        dotScale = dot > 0 ? CGFloat(Timing.easeOutBack(dot, overshoot: 2.2)) : 0
        lockup = CGFloat(Timing.easeInOutCubic(Timing.progress(time, Timing.lockup)))
        let text = Timing.progress(time, Timing.wordmark)
        wordmark = CGFloat(1 - pow(1 - text, 3))
    }
}

// MARK: - Drawing

private extension TaptionLaunchSplashView {
    static func hex(_ value: UInt32) -> Color {
        Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    // Jewel RGB, matching AppIcon.
    static let red = (hex(0xFF5A7A), hex(0xE11D48))
    static let green = (hex(0x4AE3A8), hex(0x0FA877))
    static let blue = (hex(0x5B8CFF), hex(0x2B54E0))
    static let yellow = (hex(0xFFE066), hex(0xFFB020))
    static let magenta = (hex(0xFF6AE6), hex(0xC026D3))

    static let wordmarkFontName = "AvenirNext-DemiBold"
    /// Final mark size relative to its entrance size.
    static let lockupScale: CGFloat = 0.34

    static func draw(
        in context: inout GraphicsContext,
        size: CGSize,
        state: FrameState,
        wordmark: String,
        textColor: Color,
        dotColors: (Color, Color)
    ) {
        // Entrance size and lockup layout, in points.
        let boxWidth = min(size.width, size.height) * 0.31
        let boxHeight = boxWidth * Mark.box.height / Mark.box.width
        let unit = boxWidth / Mark.box.width
        let finalGlyphWidth = Mark.span * unit * lockupScale
        let finalGlyphHeight = Mark.capHeight * unit * lockupScale
        let fontSize = 0.5 * finalGlyphHeight / 0.708
        let text = context.resolve(
            Text(wordmark)
                .font(.custom(wordmarkFontName, fixedSize: fontSize))
                .foregroundStyle(textColor)
        )
        let textWidth = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity)).width
        let gap = finalGlyphWidth * 0.18
        let total = finalGlyphWidth + gap + textWidth
        let centerY = size.height * 0.42
        let finalCenterX = size.width / 2 - total / 2 + finalGlyphWidth / 2

        let scale = 1 + (lockupScale - 1) * state.lockup
        let centerX = size.width / 2 + (finalCenterX - size.width / 2) * state.lockup
        let k = unit * scale
        let toView = CGAffineTransform(
            translationX: centerX - boxWidth * scale / 2 - Mark.box.minX * k,
            y: centerY - boxHeight * scale / 2 - Mark.box.minY * k
        ).scaledBy(x: k, y: k)

        drawMark(in: &context, state: state, toView: toView, k: k, dotColors: dotColors)

        if state.wordmark > 0 {
            var textContext = context
            textContext.opacity = Double(state.wordmark)
            let ascender = UIFont(name: wordmarkFontName, size: fontSize)?.ascender ?? fontSize * 0.968
            let baseline = centerY + finalGlyphHeight / 2
            let x = size.width / 2 - total / 2 + finalGlyphWidth + gap + (1 - state.wordmark) * 14
            textContext.draw(text, at: CGPoint(x: x, y: baseline - ascender), anchor: .topLeading)
        }
    }

    static func drawMark(
        in context: inout GraphicsContext,
        state: FrameState,
        toView: CGAffineTransform,
        k: CGFloat,
        dotColors: (Color, Color)
    ) {
        let w = Mark.stroke
        let lean = tan(state.slantDegrees * .pi / 180)
        func stemX(_ y: CGFloat) -> CGFloat { Mark.pivotX + lean * (Mark.stemBottomY - y) }

        let stemCenter = CGPoint(
            x: (stemX(Mark.stemBottomY) + stemX(Mark.topArmY)) / 2,
            y: (Mark.stemBottomY + Mark.topArmY) / 2 + state.dropRed
        )
        let stemLength = hypot(stemX(Mark.topArmY) - stemX(Mark.stemBottomY), Mark.stemBottomY - Mark.topArmY) + w
        let rotation = CGAffineTransform(translationX: stemCenter.x, y: stemCenter.y)
            .rotated(by: state.slantDegrees * .pi / 180)
            .translatedBy(x: -stemCenter.x, y: -stemCenter.y)
        let stem = Path(
            roundedRect: CGRect(x: stemCenter.x - w / 2, y: stemCenter.y - stemLength / 2, width: w, height: stemLength),
            cornerRadius: w / 2, style: .circular
        ).applying(rotation).applying(toView)
        let top = Path(
            roundedRect: CGRect(x: stemX(Mark.topArmY) - w / 2, y: Mark.topArmY - w / 2 + state.dropGreen, width: Mark.topArm, height: w),
            cornerRadius: w / 2, style: .circular
        ).applying(toView)
        let middle = Path(
            roundedRect: CGRect(x: stemX(Mark.middleArmY) - w / 2, y: Mark.middleArmY - w / 2 + state.dropBlue, width: Mark.middleArm, height: w),
            cornerRadius: w / 2, style: .circular
        ).applying(toView)
        let dotRadius = Mark.dotRadius * state.dotScale
        let dotCenter = CGPoint(
            x: stemX(Mark.topArmY) - w / 2 + Mark.topArm - Mark.dotInset - Mark.dotRadius,
            y: Mark.capTop + Mark.capHeight - Mark.dotRadius
        )
        let dot = Path(ellipseIn: CGRect(
            x: dotCenter.x - dotRadius, y: dotCenter.y - dotRadius, width: 2 * dotRadius, height: 2 * dotRadius
        )).applying(toView)

        let pieces: [(path: Path, shown: Bool)] = [(middle, state.showsBlue), (top, state.showsGreen), (stem, state.showsRed)]
        let showsDot = state.dotScale > 0.001

        // Drop shadow under every piece.
        for piece in pieces where piece.shown {
            shadow(piece.path, in: &context, offset: 26 * k, blur: 22 * k, opacity: 0.55)
        }
        if showsDot { shadow(dot, in: &context, offset: 20 * k, blur: 22 * k, opacity: 0.55) }

        if state.showsRed {
            context.fill(stem, with: diagonal(stem, red))
            // The arms float just above the stem: soft contact shadow on it.
            context.drawLayer { layer in
                layer.clip(to: stem)
                layer.opacity = 0.45
                layer.addFilter(.blur(radius: 9 * k))
                layer.translateBy(x: 0, y: 12 * k)
                if state.showsGreen { layer.fill(top, with: .color(.black)) }
                if state.showsBlue { layer.fill(middle, with: .color(.black)) }
            }
        }
        if state.showsGreen { context.fill(top, with: diagonal(top, green)) }
        if state.showsBlue { context.fill(middle, with: diagonal(middle, blue)) }
        if state.showsRed {
            // Where two bars cross, the mixed light: red+green = yellow, red+blue = magenta.
            context.drawLayer { layer in
                layer.clip(to: stem)
                if state.showsGreen { layer.fill(top, with: diagonal(top, yellow)) }
                if state.showsBlue { layer.fill(middle, with: diagonal(middle, magenta)) }
            }
        }
        if showsDot { context.fill(dot, with: diagonal(dot, dotColors)) }

        var lit = pieces.filter { $0.shown }.map { $0.path }
        if showsDot { lit.append(dot) }
        for path in lit {
            context.fill(path, with: vertical(path, sheen))
            context.stroke(path, with: vertical(path, specular), lineWidth: 4 * k)
        }
    }

    static let sheen = Gradient(stops: [
        .init(color: .white.opacity(0.22), location: 0),
        .init(color: .white.opacity(0), location: 0.5),
        .init(color: .black.opacity(0.16), location: 1)
    ])
    static let specular = Gradient(stops: [
        .init(color: .white.opacity(0.6), location: 0),
        .init(color: .white.opacity(0), location: 0.3),
        .init(color: .white.opacity(0.12), location: 1)
    ])

    static func shadow(_ path: Path, in context: inout GraphicsContext, offset: CGFloat, blur: CGFloat, opacity: Double) {
        context.drawLayer { layer in
            layer.opacity = opacity
            layer.addFilter(.blur(radius: blur))
            layer.translateBy(x: 0, y: offset)
            layer.fill(path, with: .color(.black))
        }
    }

    static func diagonal(_ path: Path, _ colors: (Color, Color)) -> GraphicsContext.Shading {
        let r = path.boundingRect
        return .linearGradient(
            Gradient(colors: [colors.0, colors.1]),
            startPoint: CGPoint(x: r.minX, y: r.minY),
            endPoint: CGPoint(x: r.maxX, y: r.maxY)
        )
    }

    static func vertical(_ path: Path, _ gradient: Gradient) -> GraphicsContext.Shading {
        let r = path.boundingRect
        return .linearGradient(gradient, startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY))
    }
}
