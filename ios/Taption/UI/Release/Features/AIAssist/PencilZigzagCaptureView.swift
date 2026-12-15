import SwiftUI
import TaptionSpeechPolicy
import UIKit

/// UIKit Apple Pencil stroke capture surface (`ZIGZAG1130`, `ZIGZAG1215`).
///
/// - Accepts `.pencil` touches only when `isCaptureEnabled` is `true`; all
///   finger/indirect touches pass through untouched.
/// - Collects coalesced real touch samples only — never `predictedTouches`,
///   per `PencilStrokeClassificationPolicy`.
/// - Draws a lightweight live preview path during the stroke and emits one
///   classified intent on lift (`touchesEnded`).
final class PencilZigzagCaptureUIView: UIView {
    var isCaptureEnabled = false {
        didSet {
            if !isCaptureEnabled {
                cancelActiveStroke()
            }
        }
    }
    var originX: Double = 0
    var pointsPerFrame: Double = 1
    var totalFrames: Int = 0
    var previewStrokeColor: UIColor = .systemRed
    var onZigzagFrames: (SpeechCleanupFrameRange) -> Void = { _ in }
    var onVerticalCut: ((Double, Bool) -> Void)?

    private var activeTouch: UITouch?
    private(set) var samples: [PencilStrokeSample] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        accessibilityIdentifier = "overlay.pencil.zigzag_capture"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    static func shouldAccept(touchType: UITouch.TouchType, isCaptureEnabled: Bool) -> Bool {
        PencilZigzagCapturePolicy.isEnabled && isCaptureEnabled && touchType == .pencil
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard PencilZigzagCapturePolicy.isEnabled, isCaptureEnabled else { return nil }
        guard self.point(inside: point, with: event) else { return nil }
        if let touches = event?.allTouches, !touches.isEmpty {
            let hasPencil = touches.contains { $0.type == .pencil }
            return hasPencil ? self : nil
        }
        return self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first,
              Self.shouldAccept(touchType: touch.type, isCaptureEnabled: isCaptureEnabled),
              activeTouch == nil else {
            super.touchesBegan(touches, with: event)
            return
        }
        activeTouch = touch
        samples = []
        appendSamples(from: touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else {
            super.touchesMoved(touches, with: event)
            return
        }
        appendSamples(from: activeTouch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else {
            super.touchesEnded(touches, with: event)
            return
        }
        appendSamples(from: activeTouch, event: event)
        self.activeTouch = nil
        let laneHeight = Double(max(1, bounds.height))
        _ = completeStroke(laneHeight: laneHeight)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else {
            super.touchesCancelled(touches, with: event)
            return
        }
        cancelActiveStroke()
    }

    /// Deterministic entry point for behavior tests (mirrors `touchesEnded`).
    func ingestSamples(_ newSamples: [PencilStrokeSample]) {
        guard PencilZigzagCapturePolicy.isEnabled, isCaptureEnabled else { return }
        samples.append(contentsOf: newSamples)
        setNeedsDisplay()
    }

    @discardableResult
    func completeStroke(laneHeight: Double) -> PencilStrokeIntent {
        defer {
            samples = []
            setNeedsDisplay()
        }
        guard PencilZigzagCapturePolicy.isEnabled, isCaptureEnabled else {
            return .unrecognized
        }
        let intent = PencilStrokeClassificationPolicy.classify(samples, laneHeight: laneHeight)
        switch intent {
        case .zigzag(let xRange):
            if let frameRange = PencilStrokeClassificationPolicy.scrubFrameRange(
                covering: xRange,
                originX: originX,
                pointsPerFrame: pointsPerFrame,
                totalFrames: totalFrames
            ) {
                onZigzagFrames(frameRange)
            }
        case .verticalCut(let x, let angleCorrected):
            onVerticalCut?(x, angleCorrected)
        case .unrecognized:
            break
        }
        return intent
    }

    func cancelActiveStroke() {
        activeTouch = nil
        if !samples.isEmpty {
            samples = []
            setNeedsDisplay()
        }
    }

    private func appendSamples(from touch: UITouch, event: UIEvent?) {
        // Real coalesced touches only; never pass `predictedTouches` into the classifier.
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        for item in coalesced {
            let location = item.preciseLocation(in: self)
            samples.append(
                PencilStrokeSample(
                    time: item.timestamp,
                    x: Double(location.x),
                    y: Double(location.y)
                )
            )
        }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard samples.count >= 2, let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.setStrokeColor(previewStrokeColor.withAlphaComponent(0.75).cgColor)
        context.setLineWidth(2.25)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.beginPath()
        context.move(to: CGPoint(x: samples[0].x, y: samples[0].y))
        for sample in samples.dropFirst() {
            context.addLine(to: CGPoint(x: sample.x, y: sample.y))
        }
        context.strokePath()
        context.restoreGState()
    }
}

/// SwiftUI wrapper that mounts `PencilZigzagCaptureUIView` behind a setting.
/// When `isEnabled` is `false`, hit testing is disabled completely.
struct PencilZigzagCaptureOverlay: UIViewRepresentable {
    let isEnabled: Bool
    let originX: Double
    let pointsPerFrame: Double
    let totalFrames: Int
    let previewStrokeColor: Color
    let onZigzagFrames: (SpeechCleanupFrameRange) -> Void
    var onVerticalCut: ((Double, Bool) -> Void)? = nil

    func makeUIView(context: Context) -> PencilZigzagCaptureUIView {
        PencilZigzagCaptureUIView()
    }

    func updateUIView(_ view: PencilZigzagCaptureUIView, context: Context) {
        view.isCaptureEnabled = isEnabled
        view.originX = originX
        view.pointsPerFrame = pointsPerFrame
        view.totalFrames = totalFrames
        view.previewStrokeColor = UIColor(previewStrokeColor)
        view.onZigzagFrames = onZigzagFrames
        view.onVerticalCut = onVerticalCut
    }
}
