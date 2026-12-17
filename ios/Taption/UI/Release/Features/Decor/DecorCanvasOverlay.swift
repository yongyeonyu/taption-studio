import Combine
import CoreText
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
    var fps: Double = 30 { didSet { if fps != oldValue { setNeedsDisplay() } } }
    var calmsMotion = false { didSet { if calmsMotion != oldValue { setNeedsDisplay() } } }
    var isInteractive = true { didSet { if isInteractive != oldValue { setNeedsDisplay() } } }
    var accent: UIColor = .systemBlue { didSet { if accent != oldValue { setNeedsDisplay() } } }
    var onCommit: (DecorItem) -> Void = { _ in }

    private weak var decor: DecorCoordinator?
    private var cancellables: Set<AnyCancellable> = []
    private var frameIndex = 0
    private var gestureStart: DecorItem?
    private var panOrigin = CGPoint.zero
    private var dragSize = CGSize.zero
    private var dragCenters: [(x: Double, y: Double)] = []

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
        // Invalidate synchronously. UIKit draws after the property has changed.
        decor.objectWillChange
            .sink { [weak self] _ in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        decor.inkChanged
            .sink { [weak self] in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(
            for: Notification.Name(kCTFontManagerRegisteredFontsChangedNotification as String))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        playTime
            .sink { [weak self] position in self?.setFrame(position.currentFrame) }
            .store(in: &cancellables)
    }

    func setFrame(_ frame: Int) {
        guard frame != frameIndex else { return }
        let prior = frameIndex
        frameIndex = frame
        // Model and ink updates independently invalidate the view. Only skip
        // a time-only invalidation when both frames have identical static art.
        if let decor, decor.liveItem == nil, decor.handwritingPad == nil,
           DecorFrameReuse.unchanged(decor.document, prior, frame) { return }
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
        var document = decor.presentedDocument
        if let draft = decor.handwritingPad?.previewItem(at: frameIndex) {
            document.items.append(draft)
        }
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

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if recognizer is UIPanGestureRecognizer, recognizer.numberOfTouches == 0 {
            panOrigin = touch.location(in: self)
        }
        return true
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
        updatePan(recognizer.state, from: panOrigin, to: recognizer.location(in: self))
    }

    func updatePan(_ state: UIGestureRecognizer.State, from panOrigin: CGPoint, to point: CGPoint) {
        guard let decor else { return }
        let move = CGPoint(x: point.x - panOrigin.x, y: point.y - panOrigin.y)
        if state == .began {
            // UIKit recognizes a pan after crossing its threshold. Hit-test
            // the touch-down location even for a short flick near an edge.
            guard let id = itemID(at: panOrigin),
                  let start = decor.document.items.first(where: { $0.id == id }),
                  !start.isLocked else { return }
            decor.selectedItemID = id
            gestureStart = start
            dragSize = DecorRenderer.placement(of: start, environment: environment).size
            dragCenters = decor.document.items
                .filter { $0.id != start.id && $0.isActive(atFrame: frameIndex) && !$0.isHidden }
                .map { (x: $0.transform.centerX, y: $0.transform.centerY) }
        }
        guard let start = gestureStart else { return }
        if state == .began || state == .changed || state == .ended {
            let snapped = DecorCanvasSnap.snapped(
                centerX: start.transform.centerX + move.x / max(1, bounds.width),
                centerY: start.transform.centerY + move.y / max(1, bounds.height),
                halfWidth: dragSize.width / 2, halfHeight: dragSize.height / 2,
                otherCenters: dragCenters, tolerance: min(0.012, 3 / max(1, bounds.width, bounds.height)))
            var live = decor.liveItem ?? start
            live.transform.centerX = snapped.centerX
            live.transform.centerY = snapped.centerY
            live.transform = live.transform.normalized()
            decor.preview(live)
        }
        finishGesture(state)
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

nonisolated enum DecorFrameReuse {
    static func unchanged(_ document: DecorDocument, _ prior: Int, _ frame: Int) -> Bool {
        for item in document.items {
            let active = item.isActive(atFrame: frame)
            if active != item.isActive(atFrame: prior) { return false }
            guard active else { continue }
            guard item.animation.loop == .none, item.animation.entrance == .none,
                  item.animation.exit == .none else { return false }
            switch item.content {
            case .shape: break
            case .text(let text):
                if case .image = text.fill { return false }
            case .drawing, .image: return false
            }
        }
        return true
    }
}
