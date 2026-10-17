import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - UIKit touch collector

/// Claims the touches on the pad so the surrounding ScrollView does not scroll
/// away while the reader practises, and reports every event with its UIKit
/// timestamp. It reads touches only; it never mutates a project.
private final class HelpPracticeTouchRecognizer: UIGestureRecognizer {
    var onBegan: ((Int, CGPoint, TimeInterval) -> Void)?
    var onMoved: ((Int, CGPoint, TimeInterval) -> Void)?
    var onEnded: ((Int, CGPoint, TimeInterval) -> Void)?
    var onCancelled: (() -> Void)?

    private var identifiers: [ObjectIdentifier: Int] = [:]
    private var nextIdentifier = 0
    private var liveCount = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    private func identifier(for touch: UITouch) -> Int {
        let key = ObjectIdentifier(touch)
        if let existing = identifiers[key] { return existing }
        nextIdentifier += 1
        identifiers[key] = nextIdentifier
        return nextIdentifier
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let ordered = touches.sorted { $0.timestamp < $1.timestamp }
        for touch in ordered {
            liveCount += 1
            onBegan?(identifier(for: touch), touch.location(in: view), touch.timestamp)
        }
        if state == .possible { state = .began } else { state = .changed }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            onMoved?(identifier(for: touch), touch.location(in: view), touch.timestamp)
        }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            onEnded?(identifier(for: touch), touch.location(in: view), touch.timestamp)
            identifiers[ObjectIdentifier(touch)] = nil
            liveCount = max(0, liveCount - 1)
        }
        state = liveCount == 0 ? .ended : .changed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches { identifiers[ObjectIdentifier(touch)] = nil }
        liveCount = 0
        onCancelled?()
        state = .cancelled
    }

    override func reset() {
        identifiers = [:]
        liveCount = 0
        super.reset()
    }
}

private struct HelpGesturePracticeTouchView: UIViewRepresentable {
    let onBegan: (Int, CGPoint, TimeInterval) -> Void
    let onMoved: (Int, CGPoint, TimeInterval) -> Void
    let onEnded: (Int, CGPoint, TimeInterval) -> Void
    let onCancelled: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        let recognizer = HelpPracticeTouchRecognizer(target: nil, action: nil)
        view.addGestureRecognizer(recognizer)
        update(recognizer)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let recognizer = uiView.gestureRecognizers?.compactMap({ $0 as? HelpPracticeTouchRecognizer }).first {
            update(recognizer)
        }
    }

    private func update(_ recognizer: HelpPracticeTouchRecognizer) {
        recognizer.onBegan = onBegan
        recognizer.onMoved = onMoved
        recognizer.onEnded = onEnded
        recognizer.onCancelled = onCancelled
    }
}

// MARK: - Pad

/// An optional "Try it" panel: touch the pad and see what the touch widget
/// would have recognised, or why not. It uses the same pure policy functions as
/// the editor (through `HelpGesturePracticeClassifier`) and changes nothing.
struct HelpGesturePracticePad: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize
    @ScaledMetric(relativeTo: .body) private var padHeight: CGFloat = 190

    let copy: HelpGuideCopy

    @State private var recorder = HelpPracticeSessionRecorder()
    @State private var liveSession: HelpPracticeSession?
    @State private var finalResult: HelpPracticeResult?
    @State private var previousTap: HelpPracticePreviousTap?
    @State private var isExpanded = false

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "hand.draw")
                        .foregroundStyle(palette.accentPrimary)
                        .accessibilityHidden(true)
                    Text(copy.text("help.guidebook.practice.header") ?? "")
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(Text(copy.text(isExpanded ? "help.guidebook.gesture.ui.on" : "help.guidebook.gesture.ui.off") ?? ""))
            .accessibilityIdentifier("button.help.practice.toggle")

            if isExpanded {
                if let hint = copy.text("help.guidebook.practice.hint") {
                    Text(hint)
                        .font(.system(size: metaSize))
                        .foregroundStyle(palette.chromeInk(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                pad
                resultView
                Button {
                    reset()
                } label: {
                    Text(copy.text("help.guidebook.practice.reset") ?? "")
                        .font(.system(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.help.practice.reset")
            }
        }
        .padding(TaptionDesignMetrics.standardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius, style: .continuous)
                .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.standardBorderWidth)
        )
        .accessibilityIdentifier("panel.help.practice")
    }

    // MARK: Pad surface

    private var isTouching: Bool {
        liveSession != nil && !(liveSession?.isFinished ?? true)
    }

    private var pad: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isTouching)) { _ in
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(palette.touchWidgetBase)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(palette.touchWidgetBorder, lineWidth: 1)
                Canvas { context, size in
                    drawTrails(in: &context, size: size)
                }
                .allowsHitTesting(false)
                if liveSession == nil, finalResult == nil,
                   let idle = copy.text("help.guidebook.practice.idle") {
                    Text(idle)
                        .font(.system(size: bodySize, weight: .regular))
                        .foregroundStyle(palette.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(16)
                        .allowsHitTesting(false)
                }
                HelpGesturePracticeTouchView(
                    onBegan: { id, point, time in
                        recorder.touchBegan(id: id, at: point, time: time)
                        liveSession = recorder.session
                    },
                    onMoved: { id, point, time in
                        recorder.touchMoved(id: id, to: point, time: time)
                        liveSession = recorder.session
                    },
                    onEnded: { id, point, time in
                        if let finished = recorder.touchEnded(id: id, at: point, time: time) {
                            finish(finished)
                        } else {
                            liveSession = recorder.session
                        }
                    },
                    onCancelled: {
                        recorder.cancel()
                        liveSession = nil
                    }
                )
            }
            .frame(height: padHeight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(copy.text("help.guidebook.practice.a11y") ?? ""))
        .accessibilityIdentifier("pad.help.practice")
    }

    private func finish(_ session: HelpPracticeSession) {
        let result = HelpGesturePracticeClassifier.classify(
            session, now: session.endTime ?? 0, previous: previousTap
        )
        previousTap = HelpGesturePracticeClassifier.previousTap(after: session, result: result)
        finalResult = result
        liveSession = session
    }

    private func reset() {
        recorder = HelpPracticeSessionRecorder()
        liveSession = nil
        finalResult = nil
        previousTap = nil
    }

    private func drawTrails(in context: inout GraphicsContext, size: CGSize) {
        guard let session = liveSession else { return }
        let peak = session.peakTouchCount
        for index in 0..<max(1, peak) {
            var path = Path()
            var started = false
            for frame in session.frames where index < frame.points.count {
                if started { path.addLine(to: frame.points[index]) } else {
                    path.move(to: frame.points[index])
                    started = true
                }
            }
            context.stroke(
                path,
                with: .color(palette.accentPrimary.opacity(0.55)),
                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            )
        }
        if !session.isFinished, let last = session.frames.last {
            for point in last.points {
                let rect = CGRect(x: point.x - 18, y: point.y - 18, width: 36, height: 36)
                context.fill(Path(ellipseIn: rect), with: .color(palette.accentTrackpadTouchFill))
                context.stroke(Path(ellipseIn: rect), with: .color(palette.accentPrimary), lineWidth: 2.5)
            }
            // Slow-search hold ring around where a single finger landed.
            if peak == 1, let origin = session.frames.first?.points.first {
                let elapsed = max(0, CACurrentMediaTime() - session.startTime)
                let progress = min(1, elapsed / HelpGestureConstants.slowSearchHold)
                let radius = HelpGestureConstants.slowSearchStationary
                let stationary = CGRect(x: origin.x - radius, y: origin.y - radius, width: radius * 2, height: radius * 2)
                context.stroke(
                    Path(ellipseIn: stationary),
                    with: .color(palette.secondaryText.opacity(0.8)),
                    style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
                )
                var arc = Path()
                arc.addArc(
                    center: origin, radius: 30,
                    startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * progress),
                    clockwise: false
                )
                context.stroke(
                    arc,
                    with: .color(progress >= 1 ? palette.accentWarning : palette.accentPrimary),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
            }
        }
    }

    // MARK: Result

    private var resultView: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !isTouching)) { _ in
            let result = currentResult()
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol(for: result))
                    .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
                    .foregroundStyle(color(for: result))
                    .accessibilityHidden(true)
                Text(message(for: result))
                    .font(.system(size: bodySize, weight: .regular))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 48, alignment: .top)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(message(for: result)))
            .accessibilityIdentifier("label.help.practice.result")
        }
    }

    private func currentResult() -> HelpPracticeResult? {
        if let session = liveSession, !session.isFinished {
            return HelpGesturePracticeClassifier.classify(session, now: CACurrentMediaTime(), previous: previousTap)
        }
        return finalResult
    }

    private func message(for result: HelpPracticeResult?) -> String {
        guard let result else { return copy.text("help.guidebook.practice.result.none") ?? "" }
        return copy.text(result.messageKey, replacements: result.replacements) ?? ""
    }

    private func symbol(for result: HelpPracticeResult?) -> String {
        guard let result else { return "circle.dashed" }
        switch result.kind {
        case .waiting: return "ellipsis.circle"
        case .notRecognized: return "xmark.circle.fill"
        default: return "checkmark.circle.fill"
        }
    }

    private func color(for result: HelpPracticeResult?) -> Color {
        guard let result else { return palette.secondaryText }
        switch result.kind {
        case .waiting: return palette.secondaryText
        case .notRecognized: return palette.accentWarning
        default: return palette.accentPrimary
        }
    }
}
