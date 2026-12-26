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
/// every input frame is shown through `DecorCoordinator.previewTransform`; the document,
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
    @Environment(\.appUILocalization) private var localization
    let binding: DecorCanvasBinding
    let currentProjectFrame: Int
    let fps: Double
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let accentColor: Color
    var gridSettings = DecorCanvasGridPolicy.Settings()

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
        view.gridSettings = gridSettings
        view.configureAccessibility(
            label: localization.text(AppUIStrings.decorSelectedTitle),
            grow: localization.text(AppUIStrings.decorScaleUpTitle),
            shrink: localization.text(AppUIStrings.decorScaleDownTitle),
            left: localization.text(AppUIStrings.decorRotateLeftTitle),
            right: localization.text(AppUIStrings.decorRotateRightTitle))
        view.onCommit = binding.onCommit
        view.setFrame(currentProjectFrame)
    }
}

final class DecorCanvasUIView: UIView {
    var fps: Double = 30 { didSet { if fps != oldValue { setNeedsDisplay() } } }
    var calmsMotion = false { didSet { if calmsMotion != oldValue { setNeedsDisplay() } } }
    var isInteractive = true {
        didSet {
            if !isInteractive { cancelInteraction() }
            if isInteractive != oldValue { setNeedsDisplay() }
        }
    }
    var accent: UIColor = .systemBlue {
        didSet {
            guard accent != oldValue else { return }
            rotationInk = UIColor(EditorChromePalette.opaqueFillInk(on: Color(accent)))
            setNeedsDisplay()
        }
    }
    private var rotationInk = UIColor(EditorChromePalette.opaqueFillInk(on: Color(UIColor.systemBlue)))
    var gridSettings = DecorCanvasGridPolicy.Settings()
    var onCommit: (DecorItem) -> Void = { _ in }

    private weak var decor: DecorCoordinator?
    private var cancellables: Set<AnyCancellable> = []
    private var frameIndex = 0
    private var fingers: [UITouch] = []
    private var interaction: Interaction?
    private var activeLayers: [DecorItem] = []

    private struct Interaction {
        let original: DecorItem
        let geometry: DecorCanvasTransform
        let otherCenters: [(x: Double, y: Double)]
        var base: DecorTransform
        var origin: CGPoint
        var handle: DecorCanvasTransform.Handle?
        var pair: DecorCanvasTransform.Pair?
        var hasMoved = false
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = false
        accessibilityIdentifier = "video_player.decor_canvas"
        isMultipleTouchEnabled = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func bind(
        decor: DecorCoordinator,
        playTime: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    ) {
        cancelInteraction()
        self.decor = decor
        cancellables.removeAll()
        // Invalidate synchronously. UIKit draws after the property has changed.
        decor.objectWillChange
            .sink { [weak self] _ in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        decor.canvasTextChanged
            .sink { [weak self] in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        decor.canvasTransformChanged
            .sink { [weak self] in self?.setNeedsDisplay() }
            .store(in: &cancellables)
        // A project switch, Undo or independent edit supersedes this gesture.
        decor.$document.dropFirst()
            .sink { [weak self] _ in self?.cancelInteraction() }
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
        if let interaction, let decor {
            if interaction.original.isActive(atFrame: frame) {
                activeLayers = DecorTimeline.activeItems(in: decor.document, atFrame: frame)
            } else {
                cancelInteraction()
            }
        }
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
        let environment = environment
        if let interaction, let live = decor.liveItem, live.id == interaction.original.id, decor.handwritingPad == nil {
            // Keep z-order intact. Transforming one item never changes the
            // order, and the renderer still samples animation at this frame.
            for item in activeLayers {
                let current = decor.canvasItem(item.id == live.id ? live : item)
                DecorRenderer.draw(current, atFrame: frameIndex, in: context, environment: environment)
            }
        } else {
            var document = decor.presentedDocument
            if let draft = decor.handwritingPad?.previewItem(at: frameIndex) {
                document.items.append(draft)
            }
            DecorRenderer.draw(document, atFrame: frameIndex, in: context, environment: environment)
        }
        if isInteractive, let selected = decor.selectedItem, selected.isActive(atFrame: frameIndex), !selected.isHidden {
            drawSelection(of: selected, in: context)
        }
    }

    func geometry(for item: DecorItem) -> DecorCanvasTransform {
        if let interaction, interaction.original.id == item.id { return interaction.geometry }
        let natural = DecorRenderer.naturalSize(of: decor?.canvasItem(item).content ?? item.content)
        let scale = environment.referenceScale
        return DecorCanvasTransform(
            canvas: bounds.size,
            naturalSize: CGSize(width: natural.width * scale, height: natural.height * scale))
    }

    private func drawSelection(of item: DecorItem, in context: CGContext) {
        let selection = geometry(for: item).selection(item.transform)
        context.saveGState()
        defer { context.restoreGState() }
        let outline = CGMutablePath()
        outline.addLines(between: selection.corners)
        outline.closeSubpath()
        if !item.isLocked {
            outline.move(to: selection.rotationStem)
            outline.addLine(to: selection.rotationKnob)
        }
        context.setLineJoin(.round)
        context.setLineDash(phase: 0, lengths: item.isLocked ? [2, 4] : [])
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.5).cgColor)
        context.setLineWidth(3)
        context.addPath(outline)
        context.strokePath()
        context.setStrokeColor(accent.cgColor)
        context.setLineWidth(1.5)
        context.addPath(outline)
        context.strokePath()
        guard !item.isLocked else { return }

        // UIKit points remain constant regardless of the sticker's scale.
        context.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.5).cgColor)
        context.setLineWidth(2)
        for point in selection.corners {
            let dot = CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: dot)
            context.strokeEllipse(in: dot)
        }
        let knob = selection.rotationKnob
        let circle = CGRect(x: knob.x - 12, y: knob.y - 12, width: 24, height: 24)
        context.setFillColor(accent.cgColor)
        context.fillEllipse(in: circle)
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.setStrokeColor(UIColor.white.cgColor)
        context.strokeEllipse(in: circle)
        context.setStrokeColor(rotationInk.cgColor)
        context.translateBy(x: knob.x, y: knob.y)
        context.setLineCap(.round)
        context.addArc(center: .zero, radius: 6, startAngle: 0.55, endAngle: 2 * .pi - 0.35, clockwise: false)
        context.strokePath()
        context.addLines(between: [CGPoint(x: 2, y: -2), CGPoint(x: 6, y: -1), CGPoint(x: 7, y: -5)])
        context.strokePath()
    }

    // MARK: VoiceOver

    private lazy var selectionElement = UIAccessibilityElement(accessibilityContainer: self)

    func configureAccessibility(label: String, grow: String, shrink: String, left: String, right: String) {
        guard selectionElement.accessibilityLabel != label
            || selectionElement.accessibilityCustomActions?.first?.name != grow else { return }
        selectionElement.accessibilityLabel = label
        func action(_ name: String, factor: Double = 1, degrees: Double = 0) -> UIAccessibilityCustomAction {
            UIAccessibilityCustomAction(name: name) { [weak self] _ in
                self?.adjustSelection(factor: factor, degrees: degrees) ?? false
            }
        }
        selectionElement.accessibilityCustomActions = [
            action(grow, factor: 1.1), action(shrink, factor: 1 / 1.1),
            action(left, degrees: -15), action(right, degrees: 15)
        ]
    }

    override var accessibilityElements: [Any]? {
        get {
            guard isInteractive, let item = decor?.selectedItem, !item.isLocked,
                  item.isActive(atFrame: frameIndex), !item.isHidden else { return nil }
            let selection = geometry(for: item).selection(item.transform)
            let rect = selection.corners.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
            selectionElement.accessibilityFrameInContainerSpace = rect.intersection(bounds)
            let scale = Int((item.transform.scale * 100).rounded())
            let angle = Int(item.transform.rotationDegrees.rounded())
            selectionElement.accessibilityValue = "\(scale)% · \(angle)°"
            return [selectionElement]
        }
        set { super.accessibilityElements = newValue }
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

    private func selectedHandle(at point: CGPoint) -> DecorCanvasTransform.Handle? {
        guard let item = decor?.selectedItem, !item.isLocked, !item.isHidden,
              item.isActive(atFrame: frameIndex) else { return nil }
        return geometry(for: item).selection(item.transform).handle(at: point)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard isInteractive, let decor, !decor.document.items.isEmpty else { return false }
        // The first finger claims the item. A second finger can then land
        // anywhere on the video, even when the selection is tiny.
        if interaction != nil, fingers.count == 1, bounds.contains(point) { return true }
        return selectedHandle(at: point) != nil || itemID(at: point) != nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { cancelInteraction() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let interaction, interaction.geometry.canvas != bounds.size { cancelInteraction() }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) where fingers.count < 2 {
            let point = touch.location(in: self)
            if fingers.isEmpty {
                updatePan(.began, from: point, to: point)
                guard interaction != nil else { continue }
                fingers.append(touch)
            } else {
                fingers.append(touch)
                beginPair(first: fingers[0].location(in: self), second: point)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard fingers.contains(where: touches.contains) else { return }
        sampleTouches()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard fingers.contains(where: touches.contains) else { return }
        sampleTouches()
        fingers.removeAll { touches.contains($0) }
        if let remaining = fingers.first {
            continueMoving(at: remaining.location(in: self))
        } else {
            finishInteraction()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if fingers.contains(where: touches.contains) { cancelInteraction() }
    }

    private func sampleTouches() {
        guard let first = fingers.first, let interaction else { return }
        if fingers.count == 2 {
            updatePair(first: first.location(in: self), second: fingers[1].location(in: self))
        } else {
            updatePan(.changed, from: interaction.origin, to: first.location(in: self))
        }
    }

    // MARK: One editing transaction, including transitions between one and two fingers

    func updatePan(_ state: UIGestureRecognizer.State, from panOrigin: CGPoint, to point: CGPoint) {
        guard isInteractive, let decor else { return }
        if state == .failed || state == .cancelled { cancelInteraction(); return }
        if state == .began {
            guard interaction == nil, bounds.width > 1, bounds.height > 1 else { return }
            let handle = selectedHandle(at: panOrigin)
            guard let id = handle == nil ? itemID(at: panOrigin) : decor.selectedItemID,
                  let item = decor.document.items.first(where: { $0.id == id }),
                  !item.isHidden, item.isActive(atFrame: frameIndex) else { return }
            if decor.selectedItemID != id { decor.selectedItemID = id }
            guard !item.isLocked else { return }
            activeLayers = DecorTimeline.activeItems(in: decor.document, atFrame: frameIndex)
            let centers = activeLayers.filter { $0.id != id && !$0.isHidden }
                .map { (x: $0.transform.centerX, y: $0.transform.centerY) }
            interaction = Interaction(
                original: item, geometry: geometry(for: item), otherCenters: centers,
                base: item.transform, origin: panOrigin, handle: handle)
        }
        guard let session = interaction, session.pair == nil else { return }
        let delta = CGPoint(x: point.x - session.origin.x, y: point.y - session.origin.y)
        // A stationary tap selects without quantizing an off-grid item.
        if session.hasMoved || hypot(delta.x, delta.y) >= 2 {
            interaction?.hasMoved = true
            var transform = session.base
            switch session.handle {
            case .corner(let index):
                transform = session.geometry.resize(session.base, corner: index, delta: delta)
            case .rotation:
                transform = session.geometry.rotate(session.base, from: session.origin, to: point)
            case nil:
                transform.centerX += delta.x / bounds.width
                transform.centerY += delta.y / bounds.height
                transform = snapped(transform, in: session)
            }
            publish(transform, in: session)
        }
        if state == .ended { finishInteraction() }
    }

    func beginPair(first: CGPoint, second: CGPoint) {
        guard let session = interaction else { return }
        interaction?.base = decor?.liveItem?.transform ?? session.original.transform
        interaction?.pair = .init(first: first, second: second)
    }

    func updatePair(first: CGPoint, second: CGPoint) {
        guard let session = interaction, let origin = session.pair else { return }
        let pair = DecorCanvasTransform.Pair(first: first, second: second)
        guard pair.distance > 2 else { return }
        if origin.distance <= 2 { interaction?.pair = pair; return }
        var transform = session.geometry.combined(session.base, from: origin, to: pair)
        if gridSettings.isVisible, origin.midpoint != pair.midpoint {
            transform = snapped(transform, in: session)
        }
        publish(transform, in: session)
    }

    func continueMoving(at point: CGPoint) {
        guard let session = interaction else { return }
        interaction?.base = decor?.liveItem?.transform ?? session.base
        interaction?.origin = point
        interaction?.handle = nil
        interaction?.pair = nil
        interaction?.hasMoved = false
    }

    private func snapped(_ value: DecorTransform, in session: Interaction) -> DecorTransform {
        var next = value
        if gridSettings.isVisible {
            let snapped = DecorCanvasGridPolicy.snappedCenter(
                CGPoint(x: value.centerX, y: value.centerY), size: bounds.size, spacing: gridSettings.spacing)
            next.centerX = snapped.x
            next.centerY = snapped.y
        } else {
            let size = session.geometry.naturalSize
            let snapped = DecorCanvasSnap.snapped(
                centerX: value.centerX, centerY: value.centerY,
                halfWidth: size.width * value.scale / (2 * bounds.width),
                halfHeight: size.height * value.scale / (2 * bounds.height),
                otherCenters: session.otherCenters, tolerance: min(0.012, 3 / max(1, bounds.width, bounds.height)))
            next.centerX = snapped.centerX
            next.centerY = snapped.centerY
        }
        return next.normalized()
    }

    private func publish(_ transform: DecorTransform, in session: Interaction) {
        guard let decor, decor.selectedItemID == session.original.id else { cancelInteraction(); return }
        var live = session.original
        live.transform = transform
        guard (decor.liveItem?.transform ?? session.original.transform) != transform else { return }
        decor.previewTransform(live)
    }

    func adjustSelection(factor: Double, degrees: Double) -> Bool {
        guard isInteractive, interaction == nil, let decor, decor.liveItem == nil,
              var item = decor.selectedItem, !item.isLocked, !item.isHidden,
              item.isActive(atFrame: frameIndex) else { return false }
        let original = item.transform
        item.transform.scale *= factor
        item.transform.rotationDegrees += degrees
        item.transform = item.transform.normalized()
        guard item.transform != original else { return false }
        onCommit(item)
        return true
    }

    func finishInteraction() {
        guard let session = interaction else { return }
        interaction = nil
        activeLayers = []
        fingers.removeAll()
        guard let decor, isInteractive, decor.selectedItemID == session.original.id,
              let live = decor.liveItem, live.id == session.original.id,
              live.transform != session.original.transform,
              decor.document.items.first(where: { $0.id == live.id }) == session.original else {
            decor?.cancelCanvasPreview()
            return
        }
        onCommit(live)
        decor.cancelCanvasPreview()
    }

    func cancelInteraction() {
        guard interaction != nil else { return }
        interaction = nil
        activeLayers = []
        fingers.removeAll()
        decor?.cancelCanvasPreview()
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
