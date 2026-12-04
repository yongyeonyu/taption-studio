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
/// matches `AppIcon`. Every motion is a Core Animation keyframe sampled from
/// `FrameState(at:)`, so it keeps running in the render server while the main
/// thread builds Home.
struct TaptionLaunchSplashView: View {
    /// The first frame has been handed to the render server.
    let onStarted: () -> Void
    /// The logo has played and still covers the screen.
    let onPlayed: () -> Void
    let onFinished: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFadingOut = false

    /// The splash is shown before the editor environment exists, so it reads
    /// the theme runtime mirror for the app background / text roles.
    private let palette = EditorChromePalette.runtimeMirror

    var body: some View {
        let wordmark = appUILocalization.text("FINALiER")
        LaunchSplashMark(
            wordmark: wordmark,
            textColor: UIColor(palette.primaryText),
            isLightTheme: palette.isWhiteModeEnabled,
            reduceMotion: reduceMotion,
            onStarted: start
        )
        .background(palette.appBackground)
        .opacity(isFadingOut ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wordmark)
        .accessibilityIdentifier("overlay.launch_splash")
    }

    /// Wall-clock seconds from appearance to the start of the fade-out.
    static func visibleSeconds(reduceMotion: Bool) -> Double {
        (reduceMotion ? Timing.reducedMotionHold : Timing.end + Timing.hold)
            / Timing.playbackSpeed
    }

    /// The logo keeps covering the screen this long after it has played, so the
    /// first-start card finishes its own appearance behind it.
    static let coverSeconds = HelpWelcomeView.appearSeconds

    /// Wall-clock seconds of the fade-out.
    static var fadeOutSeconds: Double { Timing.fadeOut / Timing.playbackSpeed }

    private func start() {
        onStarted()
        let fadeOut = Self.fadeOutSeconds
        // On the main queue: if Home is still being built, the logo stays.
        let cover = Self.coverSeconds
        DispatchQueue.main.asyncAfter(
            deadline: .now() + Self.visibleSeconds(reduceMotion: reduceMotion) - cover
        ) {
            onPlayed()
            DispatchQueue.main.asyncAfter(deadline: .now() + cover) {
                withAnimation(.easeIn(duration: fadeOut)) {
                    isFadingOut = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + fadeOut) {
                    onFinished()
                }
            }
        }
    }
}

private struct LaunchSplashMark: UIViewRepresentable {
    let wordmark: String
    let textColor: UIColor
    let isLightTheme: Bool
    let reduceMotion: Bool
    let onStarted: () -> Void

    func makeUIView(context: Context) -> LaunchSplashLayerView {
        LaunchSplashLayerView(
            wordmark: wordmark, textColor: textColor, isLightTheme: isLightTheme,
            reduceMotion: reduceMotion, onStarted: onStarted
        )
    }

    func updateUIView(_ uiView: LaunchSplashLayerView, context: Context) {}
}

// MARK: - Timing

private enum Timing {
    /// Owner 2026-12-04 (SPLFST1130): keep the logo assembly visible (100x hid
    /// it) while Home loads behind it. The authored timeline below stays in its
    /// original seconds; wall-clock time is authored time divided by this.
    static let playbackSpeed: Double = 3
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

// MARK: - Layers

final class LaunchSplashLayerView: UIView {
    /// Layers that carry the assembly; tests check what drives them.
    private(set) var animatedLayers: [CALayer] = []
    private let label = UILabel()
    private let wordmark: String
    private let textColor: UIColor
    private let isLightTheme: Bool
    private let reduceMotion: Bool
    private let onStarted: () -> Void
    private var mark: CALayer?
    private var builtSize = CGSize.zero
    private var startTime: CFTimeInterval?
    private var displayLink: CADisplayLink?
    private var tickCount = 0

    init(
        wordmark: String, textColor: UIColor, isLightTheme: Bool,
        reduceMotion: Bool, onStarted: @escaping () -> Void
    ) {
        self.wordmark = wordmark
        self.textColor = textColor
        self.isLightTheme = isLightTheme
        self.reduceMotion = reduceMotion
        self.onStarted = onStarted
        super.init(frame: .zero)
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != builtSize else { return }
        builtSize = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        build()
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        guard window != nil, tickCount < 2 else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    /// The second tick comes after the first frame was committed.
    @objc private func tick() {
        guard mark != nil else { return }
        tickCount += 1
        guard tickCount >= 2 else { return }
        displayLink?.invalidate()
        displayLink = nil
        onStarted()
    }

    private func build() {
        mark?.removeFromSuperlayer()
        animatedLayers = []
        label.layer.removeAllAnimations()
        let start = startTime ?? CACurrentMediaTime()
        startTime = start
        let layout = LockupLayout(size: bounds.size, wordmark: wordmark)

        let mark = CALayer()
        mark.anchorPoint = .zero
        self.mark = mark
        layer.insertSublayer(mark, at: 0)
        drive(mark, "transform", from: start) { state in
            NSValue(caTransform3D: CATransform3DMakeAffineTransform(layout.toView(state)))
        }

        let dotColors: (UInt32, UInt32) = isLightTheme ? (0x3A3A40, 0x0E0E11) : (0xFFFFFF, 0xD9DBE3)
        let pieces: [Piece] = [.middle, .top, .stem, .dot]
        for piece in pieces { add(shadowLayer(piece), piece, to: mark, start) }
        add(fill(.stem, Jewel.red), .stem, to: mark, start)
        // The arms float just above the stem: soft contact shadow on it.
        let contact = stemClip(in: mark, start)
        contact.opacity = 0.45
        for piece in [Piece.top, .middle] { add(contactLayer(piece), piece, to: contact, start) }
        add(fill(.top, Jewel.green), .top, to: mark, start)
        add(fill(.middle, Jewel.blue), .middle, to: mark, start)
        // Where two bars cross, the mixed light: red+green = yellow, red+blue = magenta.
        let mixed = stemClip(in: mark, start)
        add(fill(.top, Jewel.yellow), .top, to: mixed, start)
        add(fill(.middle, Jewel.magenta), .middle, to: mixed, start)
        drive(mixed, "opacity", from: start) { $0.showsRed ? 1 : 0 }
        add(fill(.dot, dotColors), .dot, to: mark, start)
        for piece in pieces { add(lightLayer(piece), piece, to: mark, start) }

        label.text = wordmark
        label.font = layout.font
        label.textColor = textColor
        label.sizeToFit()
        label.frame.origin = layout.wordmarkOrigin
        let restX = label.layer.position.x
        drive(label.layer, "opacity", from: start) { $0.wordmark }
        drive(label.layer, "position.x", from: start) { restX + (1 - $0.wordmark) * 14 }
    }

    /// Plays the sampled motion in the render server; the layer itself already
    /// holds the final value. Reduce Motion gets the final value only.
    private func drive(
        _ target: CALayer, _ keyPath: String, from start: CFTimeInterval,
        _ value: (FrameState) -> Any
    ) {
        target.setValue(value(FrameState(at: Timing.end)), forKeyPath: keyPath)
        guard !reduceMotion else { return }
        let samples = 72
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = (0...samples).map {
            value(FrameState(at: Timing.end * Double($0) / Double(samples)))
        }
        animation.duration = Timing.end / Timing.playbackSpeed
        animation.beginTime = target.convertTime(start, from: nil)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        target.add(animation, forKey: "launch." + keyPath)
        if !animatedLayers.contains(where: { $0 === target }) { animatedLayers.append(target) }
    }

    private func add(_ child: CALayer, _ piece: Piece, to parent: CALayer, _ start: CFTimeInterval) {
        parent.addSublayer(child)
        drive(child, "position", from: start) { NSValue(cgPoint: piece.center($0)) }
        switch piece {
        case .stem, .dot:
            drive(child, "transform", from: start) {
                NSValue(caTransform3D: CATransform3DMakeAffineTransform(piece.transform($0)))
            }
        case .top, .middle:
            break
        }
        drive(child, "opacity", from: start) { piece.isShown($0) ? 1 : 0 }
    }

    /// A container clipped to the stem as it falls and leans.
    private func stemClip(in parent: CALayer, _ start: CFTimeInterval) -> CALayer {
        let container = CALayer()
        container.frame = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        parent.addSublayer(container)
        let clip = CALayer()
        clip.bounds = CGRect(origin: .zero, size: Piece.stem.size)
        clip.cornerRadius = Mark.stroke / 2
        clip.backgroundColor = UIColor.black.cgColor
        container.mask = clip
        drive(clip, "position", from: start) { NSValue(cgPoint: Piece.stem.center($0)) }
        drive(clip, "transform", from: start) {
            NSValue(caTransform3D: CATransform3DMakeAffineTransform(Piece.stem.transform($0)))
        }
        return container
    }

    private func sized(_ layer: CALayer, _ piece: Piece) -> CALayer {
        layer.bounds = CGRect(origin: .zero, size: piece.size)
        layer.cornerRadius = min(piece.size.width, piece.size.height) / 2
        return layer
    }

    private func fill(_ piece: Piece, _ colors: (UInt32, UInt32)) -> CALayer {
        let gradient = CAGradientLayer()
        gradient.colors = [Jewel.color(colors.0), Jewel.color(colors.1)]
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        return sized(gradient, piece)
    }

    private func shadowLayer(_ piece: Piece) -> CALayer {
        let shadow = sized(CALayer(), piece)
        shadow.shadowPath = piece.path
        shadow.shadowColor = UIColor.black.cgColor
        shadow.shadowOpacity = 0.55
        shadow.shadowRadius = 22
        shadow.shadowOffset = CGSize(width: 0, height: piece == .dot ? 20 : 26)
        return shadow
    }

    private func contactLayer(_ piece: Piece) -> CALayer {
        let shadow = sized(CALayer(), piece)
        shadow.shadowPath = piece.path
        shadow.shadowColor = UIColor.black.cgColor
        shadow.shadowOpacity = 1
        shadow.shadowRadius = 9
        shadow.shadowOffset = CGSize(width: 0, height: 12)
        return shadow
    }

    /// Sheen over the piece and a bright rim.
    private func lightLayer(_ piece: Piece) -> CALayer {
        let sheen = CAGradientLayer()
        sheen.colors = [
            UIColor(white: 1, alpha: 0.22).cgColor, UIColor(white: 1, alpha: 0).cgColor,
            UIColor(white: 0, alpha: 0.16).cgColor
        ]
        sheen.locations = [0, 0.5, 1]
        let rim = CAGradientLayer()
        rim.frame = CGRect(origin: .zero, size: piece.size).insetBy(dx: -2, dy: -2)
        rim.colors = [0.6, 0, 0.12].map { UIColor(white: 1, alpha: $0).cgColor }
        rim.locations = [0, 0.3, 1]
        let stroke = CAShapeLayer()
        stroke.path = piece.path
        stroke.position = CGPoint(x: 2, y: 2)
        stroke.fillColor = nil
        stroke.strokeColor = UIColor.black.cgColor
        stroke.lineWidth = 4
        rim.mask = stroke
        sheen.addSublayer(rim)
        return sized(sheen, piece)
    }
}

// MARK: - Pieces (1024 icon grid)

private enum Piece {
    case stem, top, middle, dot

    static func stemX(_ y: CGFloat, _ state: FrameState) -> CGFloat {
        Mark.pivotX + tan(state.slantDegrees * .pi / 180) * (Mark.stemBottomY - y)
    }

    var size: CGSize {
        switch self {
        case .stem: CGSize(width: Mark.stroke, height: Mark.stemBottomY - Mark.topArmY + Mark.stroke)
        case .top: CGSize(width: Mark.topArm, height: Mark.stroke)
        case .middle: CGSize(width: Mark.middleArm, height: Mark.stroke)
        case .dot: CGSize(width: 2 * Mark.dotRadius, height: 2 * Mark.dotRadius)
        }
    }

    var path: CGPath {
        let radius = min(size.width, size.height) / 2
        return CGPath(
            roundedRect: CGRect(origin: .zero, size: size),
            cornerWidth: radius, cornerHeight: radius, transform: nil
        )
    }

    func isShown(_ state: FrameState) -> Bool {
        switch self {
        case .stem: state.showsRed
        case .top: state.showsGreen
        case .middle: state.showsBlue
        case .dot: state.dotScale > 0.001
        }
    }

    func center(_ state: FrameState) -> CGPoint {
        switch self {
        case .stem:
            CGPoint(
                x: (Self.stemX(Mark.stemBottomY, state) + Self.stemX(Mark.topArmY, state)) / 2,
                y: (Mark.stemBottomY + Mark.topArmY) / 2 + state.dropRed
            )
        case .top:
            CGPoint(
                x: Self.stemX(Mark.topArmY, state) + (Mark.topArm - Mark.stroke) / 2,
                y: Mark.topArmY + state.dropGreen
            )
        case .middle:
            CGPoint(
                x: Self.stemX(Mark.middleArmY, state) + (Mark.middleArm - Mark.stroke) / 2,
                y: Mark.middleArmY + state.dropBlue
            )
        case .dot:
            CGPoint(
                x: Self.stemX(Mark.topArmY, state) - Mark.stroke / 2 + Mark.topArm
                    - Mark.dotInset - Mark.dotRadius,
                y: Mark.capTop + Mark.capHeight - Mark.dotRadius
            )
        }
    }

    func transform(_ state: FrameState) -> CGAffineTransform {
        switch self {
        case .stem:
            let angle = state.slantDegrees * .pi / 180
            // The leaning stem spans the same height, so it is slightly longer.
            let length = (Mark.stemBottomY - Mark.topArmY) / cos(angle) + Mark.stroke
            return CGAffineTransform(rotationAngle: angle).scaledBy(x: 1, y: length / size.height)
        case .dot:
            let scale = max(state.dotScale, 0.001)
            return CGAffineTransform(scaleX: scale, y: scale)
        case .top, .middle:
            return .identity
        }
    }
}

private enum Jewel {
    // Jewel RGB, matching AppIcon.
    static let red: (UInt32, UInt32) = (0xFF5A7A, 0xE11D48)
    static let green: (UInt32, UInt32) = (0x4AE3A8, 0x0FA877)
    static let blue: (UInt32, UInt32) = (0x5B8CFF, 0x2B54E0)
    static let yellow: (UInt32, UInt32) = (0xFFE066, 0xFFB020)
    static let magenta: (UInt32, UInt32) = (0xFF6AE6, 0xC026D3)

    static func color(_ value: UInt32) -> CGColor {
        UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        ).cgColor
    }
}

/// Entrance size and final lockup, in points.
private struct LockupLayout {
    static let wordmarkFontName = "AvenirNext-DemiBold"
    /// Final mark size relative to its entrance size.
    static let lockupScale: CGFloat = 0.34

    let font: UIFont
    let wordmarkOrigin: CGPoint
    private let unit: CGFloat
    private let boxSize: CGSize
    private let startCenterX: CGFloat
    private let finalCenterX: CGFloat
    private let centerY: CGFloat

    init(size: CGSize, wordmark: String) {
        let boxWidth = min(size.width, size.height) * 0.31
        boxSize = CGSize(width: boxWidth, height: boxWidth * Mark.box.height / Mark.box.width)
        unit = boxWidth / Mark.box.width
        let glyphWidth = Mark.span * unit * Self.lockupScale
        let glyphHeight = Mark.capHeight * unit * Self.lockupScale
        let fontSize = 0.5 * glyphHeight / 0.708
        font = UIFont(name: Self.wordmarkFontName, size: fontSize)
            ?? .systemFont(ofSize: fontSize, weight: .semibold)
        let textWidth = (wordmark as NSString).size(withAttributes: [.font: font]).width
        let gap = glyphWidth * 0.18
        let total = glyphWidth + gap + textWidth
        centerY = size.height * 0.42
        startCenterX = size.width / 2
        finalCenterX = size.width / 2 - total / 2 + glyphWidth / 2
        wordmarkOrigin = CGPoint(
            x: size.width / 2 - total / 2 + glyphWidth + gap,
            y: centerY + glyphHeight / 2 - font.ascender
        )
    }

    func toView(_ state: FrameState) -> CGAffineTransform {
        let scale = 1 + (Self.lockupScale - 1) * state.lockup
        let k = unit * scale
        let centerX = startCenterX + (finalCenterX - startCenterX) * state.lockup
        return CGAffineTransform(
            translationX: centerX - boxSize.width * scale / 2 - Mark.box.minX * k,
            y: centerY - boxSize.height * scale / 2 - Mark.box.minY * k
        ).scaledBy(x: k, y: k)
    }
}
