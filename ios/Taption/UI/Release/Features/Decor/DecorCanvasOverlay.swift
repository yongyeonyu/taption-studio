import Combine
import FinalierDecorKit
import FinalierDecorRenderKit
import SwiftUI
import UIKit

/// TXTDCR1205: draws decoration over the video and handles touch on it.
///
/// One UIKit leaf, so the SwiftUI depth of the player does not grow. It draws
/// through `DecorRenderer`, the same path the export uses. During a gesture
/// every input frame is shown through `DecorCoordinator.preview`; the document,
/// Undo and save change once, on release.
/// What the player needs to show and edit decoration.
struct DecorCanvasBinding {
    let decor: DecorCoordinator
    var isInteractive = true
    let onCommit: (DecorItem) -> Void

    var readOnly: DecorCanvasBinding {
        DecorCanvasBinding(decor: decor, isInteractive: false, onCommit: { _ in })
    }
}

struct DecorCanvasOverlay: UIViewRepresentable {
    let binding: DecorCanvasBinding
    let currentProjectFrame: Int
    let fps: Double
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let accentColor: Color

    func makeUIView(context: Context) -> DecorCanvasUIView {
        let view = DecorCanvasUIView()
        view.bind(decor: binding.decor, playTime: playTimePublisher)
        return view
    }

    func updateUIView(_ view: DecorCanvasUIView, context: Context) {
        view.fps = fps
        view.calmsMotion = context.environment.accessibilityReduceMotion
        view.isInteractive = binding.isInteractive
        view.accent = UIColor(accentColor)
        view.onCommit = binding.onCommit
        view.setFrame(currentProjectFrame)
    }
}

final class DecorCanvasUIView: UIView, UIGestureRecognizerDelegate {
    var fps: Double = 30
    var calmsMotion = false { didSet { if calmsMotion != oldValue { setNeedsDisplay() } } }
    var isInteractive = true
    var accent: UIColor = .systemBlue
    var onCommit: (DecorItem) -> Void = { _ in }

    private weak var decor: DecorCoordinator?
    private var cancellables: Set<AnyCancellable> = []
    private var frameIndex = 0
    private var gestureStart: DecorItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = false
        accessibilityIdentifier = "video_player.decor_canvas"
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        let rotate = UIRotationGestureRecognizer(target: self, action: #selector(handleRotation(_:)))
        for recognizer in [tap, pan, pinch, rotate] as [UIGestureRecognizer] {
            recognizer.delegate = self
            addGestureRecognizer(recognizer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func bind(
        decor: DecorCoordinator,
        playTime: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    ) {
        self.decor = decor
        cancellables.removeAll()
        // Publishers fire before the value is stored; redraw on the next turn.
        decor.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        playTime
            .sink { [weak self] position in self?.setFrame(position.currentFrame) }
            .store(in: &cancellables)
    }

    func setFrame(_ frame: Int) {
        guard frame != frameIndex else { return }
        frameIndex = frame
        // Nothing to draw and nothing drawn: skip the redraw during playback.
        if let decor, decor.document.items.isEmpty { return }
        setNeedsDisplay()
    }

    private var environment: DecorRenderEnvironment {
        let rate = fps
        return DecorRenderEnvironment(
            canvasSize: bounds.size,
            framesPerSecond: rate,
            calmsMotion: calmsMotion,
            image: { source, elapsed in
                DecorImageProvider.shared.image(for: source, elapsedFrames: elapsed, framesPerSecond: rate)
            },
            fillImage: { sha256 in
                DecorImageProvider.shared.image(
                    for: .blob(sha256: sha256, byteSize: 0, typeIdentifier: "public.png"),
                    elapsedFrames: 0, framesPerSecond: rate)
            }
        )
    }

    override func draw(_ rect: CGRect) {
        guard let decor, bounds.width > 1, bounds.height > 1,
              let context = UIGraphicsGetCurrentContext() else { return }
        let document = decor.presentedDocument
        guard !document.items.isEmpty else { return }
        let environment = environment
        DecorRenderer.draw(document, atFrame: frameIndex, in: context, environment: environment)
        if isInteractive, let selected = decor.selectedItem, selected.isActive(atFrame: frameIndex), !selected.isHidden {
            drawSelection(of: selected, in: context, environment: environment)
        }
    }

    private func drawSelection(of item: DecorItem, in context: CGContext, environment: DecorRenderEnvironment) {
        let placement = DecorRenderer.placement(of: item, environment: environment)
        let size = CGSize(
            width: placement.size.width * bounds.width + 12, height: placement.size.height * bounds.height + 12)
        context.saveGState()
        context.translateBy(x: placement.center.x * bounds.width, y: placement.center.y * bounds.height)
        context.rotate(by: placement.rotationDegrees * .pi / 180)
        let box = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(3)
        context.stroke(box)
        context.setStrokeColor(accent.cgColor)
        context.setLineWidth(1.5)
        context.setLineDash(phase: 0, lengths: item.isLocked ? [2, 4] : [])
        context.stroke(box)
        context.restoreGState()
    }

    // MARK: Touch

    private func normalized(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x / max(1, bounds.width), y: point.y / max(1, bounds.height))
    }

    private func itemID(at point: CGPoint) -> String? {
        guard let decor else { return nil }
        return DecorRenderer.hitTest(
            decor.presentedDocument, atFrame: frameIndex, point: normalized(point), environment: environment,
            slop: 24 / max(0.01, environment.referenceScale))
    }

    /// Touches fall through to the player unless they land on decoration.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard isInteractive, let decor, !decor.document.items.isEmpty else { return false }
        return itemID(at: point) != nil
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        // Pinch and rotate work together; nothing else combines.
        (gestureRecognizer is UIPinchGestureRecognizer && other is UIRotationGestureRecognizer)
            || (gestureRecognizer is UIRotationGestureRecognizer && other is UIPinchGestureRecognizer)
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard let decor else { return }
        decor.selectedItemID = itemID(at: recognizer.location(in: self))
        setNeedsDisplay()
    }

    private func beginGesture(at point: CGPoint) -> DecorItem? {
        guard let decor else { return nil }
        if let gestureStart { return gestureStart }
        if let id = itemID(at: point), id != decor.selectedItemID { decor.selectedItemID = id }
        guard let item = decor.selectedItem, !item.isLocked else { return nil }
        gestureStart = item
        return item
    }

    private func finishGesture(_ state: UIGestureRecognizer.State) {
        guard state == .ended || state == .cancelled || state == .failed else { return }
        guard let decor, gestureStart != nil else { return }
        gestureStart = nil
        if state == .ended, let live = decor.liveItem {
            onCommit(live)
        } else {
            decor.cancelPreview()
        }
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        guard let decor, let start = beginGesture(at: recognizer.location(in: self)) else { return }
        if recognizer.state == .changed {
            let move = recognizer.translation(in: self)
            let environment = environment
            let placement = DecorRenderer.placement(of: start, environment: environment)
            let others = decor.document.items
                .filter { $0.id != start.id && $0.isActive(atFrame: frameIndex) && !$0.isHidden }
                .map { (x: $0.transform.centerX, y: $0.transform.centerY) }
            let snapped = DecorCanvasSnap.snapped(
                centerX: start.transform.centerX + move.x / max(1, bounds.width),
                centerY: start.transform.centerY + move.y / max(1, bounds.height),
                halfWidth: placement.size.width / 2, halfHeight: placement.size.height / 2,
                otherCenters: others)
            var live = decor.liveItem ?? start
            live.transform.centerX = snapped.centerX
            live.transform.centerY = snapped.centerY
            decor.preview(live.normalized())
        }
        finishGesture(recognizer.state)
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard let decor, let start = beginGesture(at: recognizer.location(in: self)) else { return }
        if recognizer.state == .changed {
            var live = decor.liveItem ?? start
            live.transform.scale = start.transform.scale * recognizer.scale
            decor.preview(live.normalized())
        }
        finishGesture(recognizer.state)
    }

    @objc private func handleRotation(_ recognizer: UIRotationGestureRecognizer) {
        guard let decor, let start = beginGesture(at: recognizer.location(in: self)) else { return }
        if recognizer.state == .changed {
            var degrees = start.transform.rotationDegrees + recognizer.rotation * 180 / .pi
            // Rest on the nearest right angle when within three degrees of it.
            let nearest = (degrees / 90).rounded() * 90
            if abs(degrees - nearest) < 3 { degrees = nearest }
            var live = decor.liveItem ?? start
            live.transform.rotationDegrees = degrees
            decor.preview(live.normalized())
        }
        finishGesture(recognizer.state)
    }
}
