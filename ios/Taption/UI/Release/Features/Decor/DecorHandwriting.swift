import Combine
import FinalierDecorKit
import FinalierDecorRenderKit
import SwiftUI
import UIKit

/// TXTDCR1205: handwriting made with Apple Pencil or a finger becomes a
/// `DecorDrawing`, which keeps the order, speed and pressure it was written
/// with so it can replay as written.
nonisolated enum DecorHandwritingCapture {
    /// One stroke as captured, in the canvas's own points.
    nonisolated struct RawStroke: Equatable, Sendable {
        nonisolated struct Sample: Equatable, Sendable {
            var x: Double
            var y: Double
            /// Seconds since the first touch of the whole drawing.
            var time: Double
            var force: Double
        }

        var tool: DecorDrawing.Tool
        var colorHex: String
        /// Line width in canvas points.
        var width: Double
        var samples: [Sample]
    }

    /// Cuts the page down to the ink. The canvas stands for the whole video
    /// frame, so what was written large stays large. nil when nothing was drawn.
    static func drawing(
        from strokes: [RawStroke], canvasSize: CGSize, playback: DecorDrawing.Playback
    ) -> DecorDrawing? {
        guard canvasSize.width > 1, canvasSize.height > 1 else { return nil }
        return drawing(from: strokes, frameWidth: canvasSize.width, playback: playback)
    }

    /// HWPAD1213: `frameWidth` canvas points stand for the video's width. Ink
    /// wider than that is fitted to the width of the video.
    static func drawing(
        from strokes: [RawStroke],
        frameWidth: CGFloat,
        playback: DecorDrawing.Playback,
        speed: Double = 1,
        backdrop: DecorDrawing.Backdrop? = nil,
        soundEffectID: String? = nil
    ) -> DecorDrawing? {
        let inked = strokes.filter { !$0.samples.isEmpty }
        guard !inked.isEmpty, frameWidth > 1 else { return nil }
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity
        var reach = 0.0
        for stroke in inked {
            reach = max(reach, stroke.width)
            for sample in stroke.samples {
                minX = min(minX, sample.x); maxX = max(maxX, sample.x)
                minY = min(minY, sample.y); maxY = max(maxY, sample.y)
            }
        }
        // Room for the width of the line itself, and never a zero-sized box.
        let pad = max(2, reach)
        minX -= pad; minY -= pad; maxX += pad; maxY += pad
        let width = max(4, maxX - minX)
        let height = max(4, maxY - minY)
        let frame = max(Double(frameWidth), width)
        let toReference = 3_840 / frame
        return DecorDrawing(
            strokes: inked.map { stroke in
                DecorDrawing.Stroke(
                    tool: stroke.tool, colorHex: stroke.colorHex, width: stroke.width * toReference,
                    points: stroke.samples.map { sample in
                        DecorDrawing.Point(
                            x: (sample.x - minX) / width, y: (sample.y - minY) / height,
                            timeMS: Int((max(0, sample.time) * 1_000).rounded()), force: sample.force)
                    })
            },
            widthFraction: width / frame,
            aspectRatio: width / height,
            playback: playback,
            speed: speed,
            backdrop: backdrop,
            soundEffectID: soundEffectID
        ).normalized()
    }
}

/// HWPAD1213 (owner 2026-12-13): the writing pad is a row of character cells
/// on a dot grid. One cell holds one character; the row scrolls sideways, so
/// a word is written one cell after another.
nonisolated enum DecorHandwritingPadLayout {
    /// The video's width holds this many cells, so one written character
    /// becomes a sticker one sixth of the video wide.
    static let cellsPerFrame: CGFloat = 6
    static let maximumCellCount = 40
    /// A cell's side as a fraction of the pad's height.
    static let cellHeightFraction: CGFloat = 0.72
    static let defaultGapPercent = 4
    static func clampedGap(_ percent: Int) -> Int { min(30, max(0, percent)) }
    static let rowGapFraction: CGFloat = 0.12
    /// Dots of the grid along one cell pitch.
    static let dotsPerPitch = 4

    nonisolated struct Metrics: Equatable, Sendable {
        var cell: CGFloat
        var gap: CGFloat
        var top: CGFloat
        var leading: CGFloat
        var pitch: CGFloat { cell + gap }
    }

    /// Convert the editor’s measured touch widget from window coordinates.
    /// A collapsed widget still gets a writing strip above the safe edge.
    /// When `rows >= 2` (EMOHW1226 1C full M×N grid), the pad expands vertically
    /// so every row fits comfortably on one screen without clipping.
    static func trackpad(measured: CGRect?, container: CGRect, rows: Int = 1) -> CGRect {
        let width = max(1, container.width)
        let height = max(1, container.height)
        let strip = measured?.intersection(container) ?? .null
        let useStrip = !strip.isNull && strip.width >= 160 && strip.height >= 40
        let bottom = useStrip ? strip.maxY - container.minY : height - 6
        let baseHeight = useStrip ? strip.height : height * 0.27
        let desiredHeight = rows >= 2 ? max(baseHeight, CGFloat(rows) * 92) : baseHeight
        let maxHeight = rows >= 2 ? max(100, height - 220) : max(1, height - 120)
        let h = min(maxHeight, max(100, desiredHeight))
        return CGRect(x: useStrip ? strip.minX - container.minX : 4,
                      y: min(height - h, max(112, bottom - h)),
                      width: useStrip ? strip.width : max(1, width - 8), height: h)
    }

    /// EMOHW1226 (1C): metrics for a fixed `rows × columns` square cell grid
    /// that fits completely inside `viewport` without horizontal scrolling.
    nonisolated struct GridMetrics: Equatable, Sendable {
        var columns: Int
        var rows: Int
        var cell: CGFloat
        var gap: CGFloat
        var rowPitch: CGFloat
        var originX: CGFloat
        var originY: CGFloat
        var pitch: CGFloat { cell + gap }
    }

    static func gridMetrics(viewport: CGSize, columns: Int, rows: Int,
                            gapPercent: Int = defaultGapPercent) -> GridMetrics {
        let gapFraction = CGFloat(clampedGap(gapPercent)) / 100
        let cols = min(max(1, columns), 20)
        let rws = min(max(1, rows), 5)
        let inset: CGFloat = 10
        let availW = max(16, viewport.width - inset * 2)
        let availH = max(16, viewport.height - inset * 2)
        let denomW = CGFloat(cols) + CGFloat(max(0, cols - 1)) * gapFraction
        let denomH = CGFloat(rws) + CGFloat(max(0, rws - 1)) * rowGapFraction
        let cell = max(16, min(availW / max(1, denomW), availH / max(1, denomH)))
        let gap = cell * gapFraction
        let totalW = CGFloat(cols) * cell + CGFloat(max(0, cols - 1)) * gap
        let totalH = CGFloat(rws) * cell + CGFloat(max(0, rws - 1)) * cell * rowGapFraction
        return GridMetrics(
            columns: cols,
            rows: rws,
            cell: cell,
            gap: gap,
            rowPitch: cell * (1 + rowGapFraction),
            originX: max(inset, (viewport.width - totalW) / 2),
            originY: max(inset, (viewport.height - totalH) / 2)
        )
    }

    static func gridCellRect(row: Int, column: Int, _ metrics: GridMetrics) -> CGRect {
        CGRect(
            x: metrics.originX + CGFloat(column) * metrics.pitch,
            y: metrics.originY + CGFloat(row) * metrics.rowPitch,
            width: metrics.cell,
            height: metrics.cell
        )
    }

    static func gridFrameWidth(_ metrics: GridMetrics) -> CGFloat {
        max(1, CGFloat(metrics.columns) * metrics.pitch - metrics.gap)
    }

    static let trackpadDockRowHeight: CGFloat = 48
    static let trackpadDockRowSpacing: CGFloat = 6
    static let trackpadDockPadGap: CGFloat = 6
    static let trackpadDockHeight: CGFloat = trackpadDockRowHeight * 2 + trackpadDockRowSpacing

    /// HWDOCK1226: keeps all handwriting tools and pinned cancel/done buttons
    /// directly above the writing pad, leaving the upper video area clear.
    static func trackpadDockFrame(pad: CGRect, containerSize: CGSize) -> CGRect {
        let inset: CGFloat = 6
        let width = max(1, containerSize.width - inset * 2)
        let maxY = max(trackpadDockHeight, pad.minY - trackpadDockPadGap)
        let minY = max(0, maxY - trackpadDockHeight)
        return CGRect(x: inset, y: minY, width: width, height: trackpadDockHeight)
    }

    static func metrics(viewport: CGSize, gapPercent: Int = defaultGapPercent) -> Metrics {
        let gapFraction = CGFloat(clampedGap(gapPercent)) / 100
        let cell = max(40, min(viewport.height * cellHeightFraction, viewport.width * 0.8))
        let margin = max(8, (viewport.height - cell) / 2)
        return Metrics(cell: cell, gap: cell * gapFraction, top: (viewport.height - cell) / 2, leading: margin)
    }

    static func cellRect(_ index: Int, _ metrics: Metrics) -> CGRect {
        CGRect(
            x: metrics.leading + CGFloat(index) * metrics.pitch, y: metrics.top,
            width: metrics.cell, height: metrics.cell)
    }

    /// Canvas points that stand for the video's width.
    static func frameWidth(_ metrics: Metrics) -> CGFloat {
        cellsPerFrame * metrics.pitch
    }

    /// Every cell with ink, two empty cells after the last one, and at least
    /// as many as fill the pad.
    static func cellCount(viewportWidth: CGFloat, inkMaxX: CGFloat?, _ metrics: Metrics) -> Int {
        let fills = Int(ceil(max(0, viewportWidth - metrics.leading) / metrics.pitch))
        let inked = inkMaxX.map { Int(floor(max(0, $0 - metrics.leading) / metrics.pitch)) + 1 } ?? 0
        return min(maximumCellCount, max(fills, inked + 2))
    }

    static func contentWidth(cellCount: Int, viewportWidth: CGFloat, _ metrics: Metrics) -> CGFloat {
        max(viewportWidth, metrics.leading * 2 + CGFloat(cellCount) * metrics.pitch - metrics.gap)
    }

    static func clampedOffset(_ offset: CGFloat, contentWidth: CGFloat, viewportWidth: CGFloat) -> CGFloat {
        min(max(0, offset), max(0, contentWidth - viewportWidth))
    }

    /// One press of a scroll button: the pad less one cell, in whole cells,
    /// so the last cell in view stays in view.
    static func pageStep(viewportWidth: CGFloat, _ metrics: Metrics) -> CGFloat {
        max(metrics.pitch, floor((viewportWidth - metrics.cell) / metrics.pitch) * metrics.pitch)
    }

    static func inkMaxX(_ strokes: [DecorHandwritingCapture.RawStroke]) -> CGFloat? {
        var result: Double?
        for stroke in strokes {
            for sample in stroke.samples { result = max(result ?? sample.x, sample.x + stroke.width / 2) }
        }
        return result.map { CGFloat($0) }
    }
}

/// The writing surface: one UIKit view that records every touch sample. It is
/// the size of the pad and draws the part of the cell row that is in view, so
/// a long row costs no more memory than a short one.
final class DecorHandwritingCanvasUIView: UIView {
    var tool: DecorDrawing.Tool = .pen
    var colorHex = "#FFFFFF"
    var lineWidth: Double = 6
    var guideColor = UIColor.white
    var isEraserActive = false
    var showsGuide = true {
        didSet { if showsGuide != oldValue { setNeedsDisplay() } }
    }
    var quickShapeEnabled = true
    var gapPercent = DecorHandwritingPadLayout.defaultGapPercent {
        didSet { if gapPercent != oldValue { invalidateInk() } }
    }
    var gridColumns = 6 {
        didSet { if gridColumns != oldValue { setNeedsDisplay() } }
    }
    var gridRows = 1 {
        didSet { if gridRows != oldValue { setNeedsDisplay() } }
    }
    var usesFixedGrid = false {
        didSet { if usesFixedGrid != oldValue { setOffset(0, animated: false); setNeedsDisplay() } }
    }
    var backdrop: DecorDrawing.Backdrop?
    private var penMonitor: DecorHandwritingPenMonitor?
    var soundEffectID: String? {
        didSet { if soundEffectID != oldValue { preparePenMonitor() } }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        preparePenMonitor()
    }

    private func preparePenMonitor() {
        penMonitor?.stop()
        penMonitor = nil
        if window != nil, let preset = DecorHandwritingSoundCatalog.preset(for: soundEffectID) {
            penMonitor = DecorHandwritingPenMonitor(id: preset.id)
        }
    }

    var contentWidth: CGFloat = 0 {
        didSet { if contentWidth != oldValue { setOffset(offset, animated: false) } }
    }
    weak var previewOwner: DecorCoordinator?
    private var erasedBaseline: [DecorHandwritingCapture.RawStroke]?

    var activeFrameWidth: CGFloat {
        if usesFixedGrid {
            return DecorHandwritingPadLayout.gridFrameWidth(
                DecorHandwritingPadLayout.gridMetrics(viewport: bounds.size, columns: gridColumns, rows: gridRows, gapPercent: gapPercent)
            )
        }
        return DecorHandwritingPadLayout.frameWidth(metrics)
    }

    func previewItem(at frame: Int) -> DecorItem? {
        guard bounds.width > 1, bounds.height > 1,
              let drawing = DecorHandwritingCapture.drawing(
                from: strokes, frameWidth: activeFrameWidth,
                playback: .none, backdrop: backdrop, soundEffectID: soundEffectID) else { return nil }
        return DecorItem(id: "handwriting-preview", startFrame: frame, endFrameExclusive: frame + 1,
                         layer: DecorLimits.maximumLayer, content: .drawing(drawing))
    }

    private func invalidateInk() {
        setNeedsDisplay()
        if let previewOwner, previewOwner.handwritingPad === self {
            previewOwner.inkChanged.send()
        }
    }

    var onChange: ([DecorHandwritingCapture.RawStroke]) -> Void = { _ in }
    /// Two fingers, or a trackpad, moved the row.
    var onScroll: (CGFloat) -> Void = { _ in }
    private(set) var strokes: [DecorHandwritingCapture.RawStroke] = []
    /// How far the row is scrolled, in canvas points.
    private(set) var offset: CGFloat = 0
    private(set) var targetOffset: CGFloat = 0
    private var startTime: TimeInterval?
    private var activeTouch: UITouch?
    private var strokeFilter = DecorHandwritingInkEngine.OneEuroFilter2D()
    private var predictedSamples: [DecorHandwritingCapture.RawStroke.Sample] = []
    private var shapeHoldWorkItem: DispatchWorkItem?
    private var snappedActiveStroke = false
    private var erasedDuringTouch = false
    private var panStartOffset: CGFloat = 0
    private var tween: (from: CGFloat, to: CGFloat, start: CFTimeInterval)?
    private var displayLink: CADisplayLink?
    private(set) lazy var scrollRecognizer: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handleScroll(_:)))
        recognizer.minimumNumberOfTouches = 2
        recognizer.allowedScrollTypesMask = .all
        return recognizer
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        // Two fingers move the row; the stroke is still one touch at a time.
        isMultipleTouchEnabled = true
        contentMode = .redraw
        accessibilityIdentifier = "canvas.decor.handwriting"
        addGestureRecognizer(scrollRecognizer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// `HWSHK1209`: a stroke is not a drag of what holds the canvas. Without
    /// this the sheet's own pan followed every downward stroke and the sheet
    /// shook while writing. Only the pad's own two-finger scroll may begin.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === scrollRecognizer { return true }
        return !(gestureRecognizer is UIPanGestureRecognizer)
    }

    var metrics: DecorHandwritingPadLayout.Metrics {
        DecorHandwritingPadLayout.metrics(viewport: bounds.size, gapPercent: gapPercent)
    }

    func setStrokes(_ next: [DecorHandwritingCapture.RawStroke]) {
        guard activeTouch == nil, next != strokes else { return }
        strokes = next
        if next.isEmpty { startTime = nil }
        invalidateInk()
    }

    func setOffset(_ next: CGFloat, animated: Bool) {
        let clamped = DecorHandwritingPadLayout.clampedOffset(
            next, contentWidth: contentWidth, viewportWidth: bounds.width)
        targetOffset = clamped
        guard animated, abs(clamped - offset) > 0.5, window != nil else {
            stopTween()
            offset = clamped
            invalidateInk()
            return
        }
        tween = (offset, clamped, CACurrentMediaTime())
        if displayLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(stepTween))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    @objc private func stepTween() {
        guard let tween else { return stopTween() }
        let t = min(1, (CACurrentMediaTime() - tween.start) / 0.25)
        let eased = 1 - pow(1 - t, 3)
        offset = tween.from + (tween.to - tween.from) * eased
        invalidateInk()
        if t >= 1 { stopTween() }
    }

    private func stopTween() {
        tween = nil
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func handleScroll(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            cancelActiveStroke()
            stopTween()
            panStartOffset = offset
        case .changed, .ended:
            setOffset(panStartOffset - recognizer.translation(in: self).x, animated: false)
            onScroll(offset)
        default:
            break
        }
    }

    private func cancelShapeHoldTimer() {
        shapeHoldWorkItem?.cancel()
        shapeHoldWorkItem = nil
    }

    private func scheduleShapeHoldTimer() {
        cancelShapeHoldTimer()
        guard quickShapeEnabled, !snappedActiveStroke else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activeTouch != nil, !self.strokes.isEmpty, !self.snappedActiveStroke else { return }
            let lastIndex = self.strokes.count - 1
            guard let snapped = DecorHandwritingInkEngine.snapQuickShape(self.strokes[lastIndex].samples) else { return }
            self.strokes[lastIndex].samples = snapped.samples
            self.predictedSamples = []
            self.snappedActiveStroke = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self.invalidateInk()
        }
        shapeHoldWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38, execute: work)
    }

    private func eraseStroke(at location: CGPoint) {
        let rowPoint = CGPoint(x: location.x + offset, y: location.y)
        if let hitIndex = DecorHandwritingInkEngine.hitStrokeIndex(at: rowPoint, in: strokes) {
            strokes.remove(at: hitIndex)
            erasedDuringTouch = true
            invalidateInk()
        }
    }

    private func append(_ touch: UITouch, event: UIEvent?) {
        guard !strokes.isEmpty, !snappedActiveStroke else { return }
        let start = startTime ?? touch.timestamp
        let lastIndex = strokes.count - 1
        let prior = strokes[lastIndex].samples.last
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            let point = sample.preciseLocation(in: self)
            let rawX = Double(point.x + offset)
            let rawY = Double(point.y)
            let sampleTime = max(0, sample.timestamp - start)
            let filtered = strokeFilter.filter(x: rawX, y: rawY, timestamp: sampleTime)
            let previous = strokes[lastIndex].samples.last
            let force: Double
            if sample.type == .pencil && sample.maximumPossibleForce > 0 {
                let rawForce = min(1, max(0.05, Double(sample.force / sample.maximumPossibleForce) * 1.6))
                force = previous.map { $0.force * 0.45 + rawForce * 0.55 } ?? rawForce
            } else {
                force = DecorHandwritingInkEngine.simulatedPressure(
                    previous: previous, x: filtered.x, y: filtered.y, time: sampleTime, baseWidth: lineWidth)
            }
            strokes[lastIndex].samples.append(.init(
                x: filtered.x, y: filtered.y, time: sampleTime, force: force))
        }
        if let penMonitor, let last = strokes[lastIndex].samples.last {
            if let prior {
                let width = max(1, Double(activeFrameWidth))
                penMonitor.move(.writing(
                    dx: (last.x - prior.x) / width, dy: (last.y - prior.y) / width,
                    seconds: last.time - prior.time, force: (prior.force + last.force) * 0.5))
            } else {
                penMonitor.begin(index: lastIndex, force: last.force)
            }
        }
        // Apple Pencil / touch prediction: ephemeral preview only (never persisted).
        if let predicted = event?.predictedTouches(for: touch), !predicted.isEmpty {
            let lastForce = strokes[lastIndex].samples.last?.force ?? 0.6
            predictedSamples = predicted.map { sample in
                let p = sample.preciseLocation(in: self)
                return .init(
                    x: Double(p.x + offset), y: Double(p.y),
                    time: max(0, sample.timestamp - start), force: lastForce)
            }
        } else {
            predictedSamples = []
        }
        scheduleShapeHoldTimer()
        invalidateInk()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A second finger takes over the row even before UIKit crosses
        // its pan threshold. Never leave a dot or a partial erasure behind.
        let contacts = event?.touches(for: self) ?? touches
        guard contacts.count == 1 else {
            cancelActiveStroke()
            return
        }
        guard activeTouch == nil, let touch = touches.first else { return }
        if tween != nil {
            setOffset(offset, animated: false)
            onScroll(offset)
        }
        activeTouch = touch
        snappedActiveStroke = false
        erasedDuringTouch = false
        erasedBaseline = isEraserActive ? strokes : nil
        predictedSamples = []
        if erasedBaseline != nil {
            eraseStroke(at: touch.preciseLocation(in: self))
            return
        }
        strokeFilter = DecorHandwritingInkEngine.OneEuroFilter2D()
        if startTime == nil { startTime = touch.timestamp }
        strokes.append(.init(tool: tool, colorHex: colorHex, width: lineWidth, samples: []))
        append(touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        if erasedBaseline != nil {
            for sample in event?.coalescedTouches(for: activeTouch) ?? [activeTouch] {
                eraseStroke(at: sample.preciseLocation(in: self))
            }
            return
        }
        append(activeTouch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        cancelShapeHoldTimer()
        predictedSamples = []
        if erasedBaseline != nil {
            eraseStroke(at: touch.preciseLocation(in: self))
            activeTouch = nil
            erasedBaseline = nil
            if erasedDuringTouch {
                onChange(strokes)
            }
            return
        }
        append(touch, event: event)
        penMonitor?.end()
        cancelShapeHoldTimer()
        activeTouch = nil
        if !snappedActiveStroke, !strokes.isEmpty {
            let lastIndex = strokes.count - 1
            if strokes[lastIndex].samples.count > 4 {
                strokes[lastIndex].samples = DecorHandwritingInkEngine.simplifyRDP(
                    strokes[lastIndex].samples, epsilon: 0.7)
            }
        }
        invalidateInk()
        onChange(strokes)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        cancelActiveStroke()
    }

    private func cancelActiveStroke() {
        guard activeTouch != nil else { return }
        if erasedBaseline == nil { penMonitor?.end() }
        cancelShapeHoldTimer()
        predictedSamples = []
        activeTouch = nil
        if let baseline = erasedBaseline {
            strokes = baseline
            erasedBaseline = nil
        } else if !strokes.isEmpty {
            strokes.removeLast()
        }
        if strokes.isEmpty { startTime = nil }
        invalidateInk()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        if showsGuide {
            drawGuide(in: context)
        }
        context.saveGState()
        context.translateBy(x: -offset, y: 0)
        for (index, stroke) in strokes.enumerated() where !stroke.samples.isEmpty {
            let isLiveStroke = (index == strokes.count - 1) && activeTouch != nil && !predictedSamples.isEmpty
            let samples = isLiveStroke ? (stroke.samples + predictedSamples) : stroke.samples
            drawStroke(samples: samples, tool: stroke.tool, colorHex: stroke.colorHex, width: stroke.width, in: context)
        }
        context.restoreGState()
    }

    private func drawStroke(
        samples: [DecorHandwritingCapture.RawStroke.Sample],
        tool: DecorDrawing.Tool,
        colorHex: String,
        width: Double,
        in context: CGContext
    ) {
        let color = UIColor(decorHandwritingHex: colorHex)
        let style = DecorHandwritingInkEngine.StrokeStyle.forTool(tool)
        let fillColor = color.withAlphaComponent(style.alpha).cgColor
        context.setFillColor(fillColor)
        let scaledWidth = width * style.widthScale
        if samples.count == 1 {
            let sample = samples[0]
            let r = max(0.8, scaledWidth * 0.5)
            context.fillEllipse(in: CGRect(x: sample.x - r, y: sample.y - r, width: r * 2, height: r * 2))
            return
        }
        let smoothed = DecorHandwritingInkEngine.catmullRomSmooth(samples, maxSegmentLength: 5.0)
        let polygon = DecorHandwritingInkEngine.outlinePolygon(for: smoothed, baseWidth: width, tool: tool)
        guard polygon.count >= 3 else { return }

        // Smooth closed outline fill using quadratic midpoints (perfect-freehand rendering).
        context.beginPath()
        let firstMid = CGPoint(
            x: (polygon[polygon.count - 1].x + polygon[0].x) * 0.5,
            y: (polygon[polygon.count - 1].y + polygon[0].y) * 0.5
        )
        context.move(to: firstMid)
        for i in 0..<polygon.count {
            let curr = polygon[i]
            let next = polygon[(i + 1) % polygon.count]
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            context.addQuadCurve(to: mid, control: curr)
        }
        context.closePath()
        context.fillPath()

        // Rounded start/end caps so tapered ends remain crisp.
        if let first = smoothed.first {
            let r = max(0.5, scaledWidth * 0.5 * (style.taperStart > 0 ? 0.28 : 1.0))
            context.fillEllipse(in: CGRect(x: first.x - r, y: first.y - r, width: r * 2, height: r * 2))
        }
        if let last = smoothed.last {
            let r = max(0.5, scaledWidth * 0.5 * (style.taperEnd > 0 ? 0.24 : 1.0))
            context.fillEllipse(in: CGRect(x: last.x - r, y: last.y - r, width: r * 2, height: r * 2))
        }
    }

    /// Dots every quarter cell, a rounded square per character and a faint
    /// cross through its middle, so each character lands in its own cell at
    /// the same size.
    private func drawGuide(in context: CGContext) {
        if usesFixedGrid {
            let gm = DecorHandwritingPadLayout.gridMetrics(
                viewport: bounds.size, columns: gridColumns, rows: gridRows, gapPercent: gapPercent
            )
            let verticalSpacing = gm.rowPitch / CGFloat(DecorHandwritingPadLayout.dotsPerPitch)
            let spacing = gm.pitch / CGFloat(DecorHandwritingPadLayout.dotsPerPitch)
            context.saveGState()
            if spacing > 2 {
                context.setFillColor(guideColor.withAlphaComponent(0.16).cgColor)
                let dot: CGFloat = 1.6
                var x = gm.originX.truncatingRemainder(dividingBy: spacing)
                if x < 0 { x += spacing }
                while x <= bounds.width {
                    var y = gm.originY.truncatingRemainder(dividingBy: verticalSpacing)
                    if y < 0 { y += verticalSpacing }
                    while y <= bounds.height {
                        context.fillEllipse(in: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot))
                        y += verticalSpacing
                    }
                    x += spacing
                }
            }
            for row in 0..<gm.rows {
                for col in 0..<gm.columns {
                    let cell = DecorHandwritingPadLayout.gridCellRect(row: row, column: col, gm)
                    let box = UIBezierPath(roundedRect: cell, cornerRadius: max(4, gm.cell * 0.06))
                    context.setFillColor(guideColor.withAlphaComponent(0.035).cgColor)
                    context.addPath(box.cgPath)
                    context.fillPath()
                    context.setStrokeColor(guideColor.withAlphaComponent(0.22).cgColor)
                    context.setLineWidth(1)
                    context.addPath(box.cgPath)
                    context.strokePath()
                    let crossInset = min(6, gm.cell * 0.14)
                    context.setStrokeColor(guideColor.withAlphaComponent(0.12).cgColor)
                    context.setLineDash(phase: 0, lengths: [4, 5])
                    context.move(to: CGPoint(x: cell.midX, y: cell.minY + crossInset))
                    context.addLine(to: CGPoint(x: cell.midX, y: cell.maxY - crossInset))
                    context.move(to: CGPoint(x: cell.minX + crossInset, y: cell.midY))
                    context.addLine(to: CGPoint(x: cell.maxX - crossInset, y: cell.midY))
                    context.strokePath()
                    context.setLineDash(phase: 0, lengths: [])
                }
            }
            context.restoreGState()
            return
        }
        let metrics = metrics
        let pitch = metrics.pitch
        let spacing = pitch / CGFloat(DecorHandwritingPadLayout.dotsPerPitch)
        guard spacing > 2 else { return }
        context.saveGState()
        context.setFillColor(guideColor.withAlphaComponent(0.16).cgColor)
        let dot: CGFloat = 1.6
        var x = (metrics.leading - offset).truncatingRemainder(dividingBy: spacing)
        if x < 0 { x += spacing }
        while x <= bounds.width {
            var y = metrics.top.truncatingRemainder(dividingBy: spacing)
            while y <= bounds.height {
                context.fillEllipse(in: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot))
                y += spacing
            }
            x += spacing
        }
        let count = DecorHandwritingPadLayout.cellCount(
            viewportWidth: bounds.width, inkMaxX: DecorHandwritingPadLayout.inkMaxX(strokes), metrics)
        let first = max(0, Int(floor((offset - metrics.leading) / pitch)))
        let last = min(count - 1, Int(ceil((offset + bounds.width) / pitch)))
        if first <= last {
            for index in first...last {
                let cell = DecorHandwritingPadLayout.cellRect(index, metrics).offsetBy(dx: -offset, dy: 0)
                let box = UIBezierPath(roundedRect: cell, cornerRadius: max(6, metrics.cell * 0.06))
                context.setFillColor(guideColor.withAlphaComponent(0.035).cgColor)
                context.addPath(box.cgPath)
                context.fillPath()
                context.setStrokeColor(guideColor.withAlphaComponent(0.22).cgColor)
                context.setLineWidth(1)
                context.addPath(box.cgPath)
                context.strokePath()
                context.setStrokeColor(guideColor.withAlphaComponent(0.12).cgColor)
                context.setLineDash(phase: 0, lengths: [4, 5])
                context.move(to: CGPoint(x: cell.midX, y: cell.minY + 6))
                context.addLine(to: CGPoint(x: cell.midX, y: cell.maxY - 6))
                context.move(to: CGPoint(x: cell.minX + 6, y: cell.midY))
                context.addLine(to: CGPoint(x: cell.maxX - 6, y: cell.midY))
                context.strokePath()
                context.setLineDash(phase: 0, lengths: [])
            }
        }
        context.restoreGState()
    }
}

private struct DecorHandwritingCanvas: UIViewRepresentable {
    @Binding var strokes: [DecorHandwritingCapture.RawStroke]
    @Binding var offset: CGFloat
    let contentWidth: CGFloat
    let tool: DecorDrawing.Tool
    let colorHex: String
    let lineWidth: Double
    let guideColor: UIColor
    let isEraserActive: Bool
    let showsGuide: Bool
    let quickShapeEnabled: Bool
    let gapPercent: Int
    let gridColumns: Int
    let gridRows: Int
    let usesFixedGrid: Bool
    let backdrop: DecorDrawing.Backdrop?
    let soundEffectID: String?
    let previewOwner: DecorCoordinator?
    let onStrokesCommitted: ([DecorHandwritingCapture.RawStroke]) -> Void

    func makeUIView(context: Context) -> DecorHandwritingCanvasUIView {
        DecorHandwritingCanvasUIView()
    }

    func updateUIView(_ view: DecorHandwritingCanvasUIView, context: Context) {
        view.previewOwner = previewOwner
        previewOwner?.handwritingPad = view
        view.tool = tool
        view.colorHex = colorHex
        view.lineWidth = lineWidth
        view.isEraserActive = isEraserActive
        view.showsGuide = showsGuide
        view.quickShapeEnabled = quickShapeEnabled
        view.gapPercent = gapPercent
        view.gridColumns = gridColumns
        view.gridRows = gridRows
        view.usesFixedGrid = usesFixedGrid
        view.backdrop = backdrop
        view.soundEffectID = soundEffectID
        if view.guideColor != guideColor {
            view.guideColor = guideColor
            view.setNeedsDisplay()
        }
        view.contentWidth = contentWidth
        view.onChange = { next in onStrokesCommitted(next) }
        view.onScroll = { next in offset = next }
        view.setStrokes(strokes)
        // A scroll button moved the binding: glide there.
        if abs(view.targetOffset - offset) > 0.5 { view.setOffset(offset, animated: true) }
    }
}

/// The negative-check switch of HWDONE1213: false restores the pre-fix sheet.
nonisolated enum DecorHandwritingStageInputPolicy {
    /// The video stage's tap and pan recognizers sit on the window, so a touch
    /// on the handwriting screen inside the stage's rect also toggled
    /// playback (owner 2026-12-13: 완료 체크를 누르면 뒤의 미리보기가 재생/멈춤).
    /// The whole screen opts out of them.
    static let shieldsVideoStage = true
}

/// HWDOCK1226: reports key handwriting toolbar control frames in global coordinates.
struct DecorHandwritingControlFramePreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// The handwriting screen: nearly full-screen edge-to-edge drawing canvas
/// (Procreate / Apple Notes / Freeform style) with floating compact tool pills,
/// full Undo/Redo, stroke eraser, toggleable character grid, QuickShape snap,
/// and collapsible live replay preview.
struct DecorHandwritingSheet: View {
    let onDone: (DecorDrawing) -> Void
    let onCancel: () -> Void
    var previewOwner: DecorCoordinator? = nil
    var trackpadFrame: CGRect? = nil
    @ObservedObject var preferences: DecorHandwritingPreferencesStore = .shared

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var strokes: [DecorHandwritingCapture.RawStroke] = []
    @State private var undoHistory: [[DecorHandwritingCapture.RawStroke]] = []
    @State private var redoHistory: [[DecorHandwritingCapture.RawStroke]] = []
    @State private var padSize = CGSize.zero
    @State private var offset: CGFloat = 0
    @State private var tool = DecorDrawing.Tool.pen
    @State private var isEraserActive = false
    @State private var showsGuide = true
    @State private var quickShapeEnabled = true
    @State private var showsPreview = true
    @State private var colorHex = "#FFFFFF"
    @State private var lineWidth = 6.0
    @State private var replaysAsWritten = true
    @State private var speedIndex = Double(SubtitleTypingEffectSpeedSliderPolicy.index(of: .normal))

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    static let tools: [(DecorDrawing.Tool, String, String)] = [
        (.pen, "pencil.tip", AppUIStrings.decorHandwritingPenTitle),
        (.pencil, "pencil", AppUIStrings.decorHandwritingPencilTitle),
        (.marker, "paintbrush.pointed", AppUIStrings.decorHandwritingMarkerTitle),
        (.crayon, "scribble", AppUIStrings.decorHandwritingCrayonTitle),
        (.highlighter, "highlighter", AppUIStrings.decorHandwritingHighlighterTitle),
    ]

    private var metrics: DecorHandwritingPadLayout.Metrics {
        DecorHandwritingPadLayout.metrics(viewport: padSize, gapPercent: preferences.gapPercent)
    }

    private var usesFixedGrid: Bool {
        preferences.maxRows > 1 || preferences.maxColumns != 6
    }

    private var gridMetrics: DecorHandwritingPadLayout.GridMetrics {
        DecorHandwritingPadLayout.gridMetrics(
            viewport: padSize, columns: preferences.maxColumns, rows: preferences.maxRows,
            gapPercent: preferences.gapPercent
        )
    }

    private var contentWidth: CGFloat {
        if usesFixedGrid { return max(1, padSize.width) }
        let count = DecorHandwritingPadLayout.cellCount(
            viewportWidth: padSize.width, inkMaxX: DecorHandwritingPadLayout.inkMaxX(strokes), metrics)
        return DecorHandwritingPadLayout.contentWidth(
            cellCount: count, viewportWidth: padSize.width, metrics)
    }

    private var speed: SubtitleTypingEffectSpeedPreset {
        SubtitleTypingEffectSpeedSliderPolicy.preset(atSliderValue: speedIndex)
    }

    /// What ✓ adds, and what the preview shows.
    private var drawing: DecorDrawing? {
        guard padSize.width > 1 else { return nil }
        let frameWidth = usesFixedGrid
            ? DecorHandwritingPadLayout.gridFrameWidth(gridMetrics)
            : DecorHandwritingPadLayout.frameWidth(metrics)
        return DecorHandwritingCapture.drawing(
            from: strokes,
            frameWidth: frameWidth,
            playback: replaysAsWritten ? .asWritten : .none,
            speed: speed.speed,
            backdrop: preferences.backdrop,
            soundEffectID: preferences.soundEffectID
        )
    }

    private func commitStrokes(_ next: [DecorHandwritingCapture.RawStroke]) {
        guard next != strokes else { return }
        undoHistory.append(strokes)
        redoHistory.removeAll()
        strokes = next
    }

    private func undoStroke() {
        if let previous = undoHistory.popLast() {
            redoHistory.append(strokes)
            strokes = previous
        } else if !strokes.isEmpty {
            redoHistory.append(strokes)
            strokes.removeLast()
        }
    }

    private func redoStroke() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append(strokes)
        strokes = next
    }

    private func clearAllStrokes() {
        guard !strokes.isEmpty else { return }
        undoHistory.append(strokes)
        redoHistory.removeAll()
        strokes = []
        offset = 0
    }

    var body: some View {
        if previewOwner != nil {
            trackpadEditor
        } else {
            fullScreenEditor
        }
    }

    private var fullScreenEditor: some View {
        ZStack {
            // Full-bleed edge-to-edge drawing surface (nearly 100% width & height).
            pad
                .padding(.horizontal, 4)
                .padding(.vertical, 4)

            // Floating top & bottom compact toolbars (icon-only, never shrinking canvas).
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                if showsPreview, !strokes.isEmpty {
                    HStack {
                        Spacer(minLength: 0)
                        DecorHandwritingPreview(drawing: drawing)
                            .frame(height: 92)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }
                ViewThatFits(in: .horizontal) {
                    bottomDock
                    ScrollView(.horizontal, showsIndicators: false) { bottomDock }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .frame(height: DecorHandwritingPadLayout.trackpadDockRowHeight)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
        }
        .background(palette.panelBackground.ignoresSafeArea())
        .background {
            if DecorHandwritingStageInputPolicy.shieldsVideoStage {
                VideoSurfaceControlExclusion().ignoresSafeArea()
            }
        }
        // Closing is the X button; a swipe down is a stroke here.
        .interactiveDismissDisabled()
        .accessibilityIdentifier("screen.decor.handwriting")
    }

    private func floatingPill<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 2) {
            content()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule(style: .continuous)
                .fill(palette.panelBackground.opacity(0.86))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.chromeInk(0.14), lineWidth: 1)
                )
        )
    }

    private var penTools: some View {
        floatingPill {
            ForEach(Self.tools, id: \.0) { choice in
                icon(
                    choice.1, choice.2, "tool.\(choice.0.rawValue)",
                    isSelected: !isEraserActive && tool == choice.0
                ) {
                    tool = choice.0
                    isEraserActive = false
                }
            }
            icon(
                "eraser", AppUIStrings.decorHandwritingEraserTitle, "eraser",
                isSelected: isEraserActive
            ) {
                isEraserActive.toggle()
            }
            Rectangle()
                .fill(palette.chromeInk(0.16))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 4)
                .accessibilityHidden(true)
            icon(
                "grid", AppUIStrings.decorHandwritingGuideToggleTitle, "guide",
                isSelected: showsGuide
            ) {
                showsGuide.toggle()
            }
            icon(
                "wand.and.stars", AppUIStrings.decorHandwritingQuickShapeTitle, "quick_shape",
                isSelected: quickShapeEnabled
            ) {
                quickShapeEnabled.toggle()
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            floatingPill {
                icon("xmark", AppUIStrings.decorHandwritingCancelTitle, "cancel", action: onCancel)
                icon("arrow.uturn.backward", AppUIStrings.decorHandwritingUndoStrokeTitle, "undo", action: undoStroke)
                    .disabled(strokes.isEmpty && undoHistory.isEmpty)
                icon("arrow.uturn.forward", AppUIStrings.decorHandwritingRedoStrokeTitle, "redo", action: redoStroke)
                    .disabled(redoHistory.isEmpty)
                icon("trash", AppUIStrings.decorHandwritingClearTitle, "clear", action: clearAllStrokes)
                    .disabled(strokes.isEmpty)
            }

            Spacer(minLength: 4)

            ViewThatFits(in: .horizontal) {
                penTools
                ScrollView(.horizontal, showsIndicators: false) {
                    penTools
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight + 4)

            Spacer(minLength: 4)

            floatingPill {
                icon(
                    showsPreview ? "play.rectangle.fill" : "play.rectangle",
                    AppUIStrings.decorHandwritingPreviewToggleTitle, "preview_toggle",
                    isSelected: showsPreview
                ) {
                    showsPreview.toggle()
                }
                Button {
                    if let drawing { onDone(drawing) } else { onCancel() }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.panelBackground)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(
                            strokes.isEmpty ? palette.chromeInk(0.25) : palette.menuSelectionAccent))
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(strokes.isEmpty)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: DecorHandwritingControlFramePreferenceKey.self,
                            value: ["done": proxy.frame(in: .global)]
                        )
                    }
                )
                .accessibilityLabel(text(AppUIStrings.decorHandwritingDoneTitle))
                .accessibilityIdentifier("button.decor.handwriting.done")
            }
        }
    }

    private var trackpadEditor: some View {
        GeometryReader { proxy in
            let area = DecorHandwritingPadLayout.trackpad(
                measured: trackpadFrame, container: proxy.frame(in: .global), rows: preferences.maxRows)
            let dock = DecorHandwritingPadLayout.trackpadDockFrame(
                pad: area, containerSize: proxy.size)
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle()).onTapGesture {}
                pad
                    .frame(width: area.width, height: area.height)
                    .position(x: area.midX, y: area.midY)
                VStack(spacing: DecorHandwritingPadLayout.trackpadDockRowSpacing) {
                    topBar
                        .frame(height: DecorHandwritingPadLayout.trackpadDockRowHeight)
                    ViewThatFits(in: .horizontal) {
                        bottomDock
                        ScrollView(.horizontal, showsIndicators: false) {
                            bottomDock
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    .frame(height: DecorHandwritingPadLayout.trackpadDockRowHeight)
                }
                .frame(width: dock.width, height: dock.height)
                .position(x: dock.midX, y: dock.midY)
                if showsPreview, !strokes.isEmpty, dock.minY >= 96 {
                    DecorHandwritingPreview(drawing: drawing)
                        .frame(width: 144, height: 81)
                        .position(x: proxy.size.width - 80, y: dock.minY - 48.5)
                        .allowsHitTesting(false)
                }
            }
        }
        .background(VideoSurfaceControlExclusion().ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("screen.decor.handwriting")
    }

    private var pad: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.chromeInk(0.12), lineWidth: 0.75)
                )
            GeometryReader { proxy in
                DecorHandwritingCanvas(
                    strokes: $strokes, offset: $offset, contentWidth: contentWidth, tool: tool,
                    colorHex: colorHex, lineWidth: lineWidth, guideColor: .white,
                    isEraserActive: isEraserActive, showsGuide: showsGuide,
                    quickShapeEnabled: quickShapeEnabled,
                    gapPercent: preferences.gapPercent,
                    gridColumns: preferences.maxColumns,
                    gridRows: preferences.maxRows,
                    usesFixedGrid: usesFixedGrid,
                    backdrop: preferences.backdrop,
                    soundEffectID: replaysAsWritten ? preferences.soundEffectID : nil,
                    previewOwner: previewOwner,
                    onStrokesCommitted: commitStrokes)
                    .onAppear { padSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in padSize = size }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack {
                scrollButton(
                    "chevron.left", AppUIStrings.decorHandwritingScrollBackTitle, "scroll_back", by: -1,
                    isShown: offset > 0.5)
                Spacer(minLength: 0)
                scrollButton(
                    "chevron.right", AppUIStrings.decorHandwritingScrollForwardTitle, "scroll_forward", by: 1,
                    isShown: offset + padSize.width < contentWidth - 0.5)
            }
            .padding(.horizontal, 4)
            scrollIndicator
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scrollIndicator: some View {
        GeometryReader { proxy in
            let total = max(contentWidth, 1)
            let visible = min(1, padSize.width / total)
            if visible < 0.999 {
                let track = proxy.size.width - 48
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: max(24, track * visible), height: 3)
                    .offset(x: 24 + track * (offset / total), y: proxy.size.height - (previewOwner == nil ? 62 : 6))
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(false)
    }

    private func scrollButton(
        _ systemName: String, _ label: String, _ id: String, by direction: CGFloat, isShown: Bool
    ) -> some View {
        Button {
            let step = DecorHandwritingPadLayout.pageStep(viewportWidth: padSize.width, metrics)
            withAnimation(.easeOut(duration: 0.25)) {
                offset = DecorHandwritingPadLayout.clampedOffset(
                    offset + direction * step, contentWidth: contentWidth, viewportWidth: padSize.width)
            }
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.12)))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text(label))
        .accessibilityIdentifier("button.decor.handwriting.\(id)")
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
    }

    private var bottomDock: some View {
        floatingPill {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(UIColor(decorHandwritingHex: colorHex)))
                    .frame(width: max(4, min(20, lineWidth * 0.85)), height: max(4, min(20, lineWidth * 0.85)))
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Slider(value: $lineWidth, in: 2...24)
                    .tint(palette.menuSelectionAccent)
                    .frame(width: 112)
                    .accessibilityLabel(text(AppUIStrings.decorHandwritingWidthTitle))
                    .accessibilityIdentifier("slider.decor.handwriting.width")
            }
            .padding(.leading, 6)

            Menu {
                Picker(text(AppUIStrings.decorHandwritingGapTitle), selection: $preferences.gapPercent) {
                    ForEach(0...15, id: \.self) { step in
                        Text(verbatim: "\(step * 2)%").tag(step * 2)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "arrow.left.and.right")
                    .foregroundStyle(palette.chromeInk(0.95))
                    .frame(width: 44, height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(text(AppUIStrings.decorHandwritingGapTitle))
            .accessibilityValue("\(preferences.gapPercent)%")
            .accessibilityIdentifier("menu.decor.handwriting.gap")

            Rectangle()
                .fill(palette.chromeInk(0.16))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 6)
                .accessibilityHidden(true)

            HStack(spacing: 0) {
                ForEach(DecorTabView.colorChoices, id: \.self) { hex in
                    Button {
                        colorHex = hex
                        isEraserActive = false
                    } label: {
                        Circle()
                            .fill(Color(UIColor(decorHandwritingHex: hex)))
                            .frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(
                                !isEraserActive && colorHex == hex ? palette.menuSelectionAccent : palette.chromeInk(0.35),
                                lineWidth: !isEraserActive && colorHex == hex ? 3 : 1))
                            .frame(
                                width: 38,
                                height: TaptionControlMetrics.minimumTouchTargetHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(text(AppUIStrings.decorColorTitle) + " " + hex)
                    .accessibilityAddTraits(!isEraserActive && colorHex == hex ? .isSelected : [])
                    .accessibilityIdentifier("button.decor.handwriting.color.\(hex.dropFirst())")
                }
            }

            Rectangle()
                .fill(palette.chromeInk(0.16))
                .frame(width: 1, height: 22)
                .padding(.horizontal, 6)
                .accessibilityHidden(true)

            HStack(spacing: 4) {
                icon(
                    replaysAsWritten ? "hand.draw.fill" : "hand.draw",
                    AppUIStrings.decorHandwritingReplayTitle, "replay", isSelected: replaysAsWritten
                ) {
                    replaysAsWritten.toggle()
                }
                DecorHandwritingSpeedSlider(index: $speedIndex)
                    .frame(width: 116)
                    .disabled(!replaysAsWritten)
                    .opacity(replaysAsWritten ? 1 : 0.35)
            }
            .padding(.trailing, 4)
        }
    }

    private func icon(
        _ systemName: String, _ label: String, _ id: String, isSelected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(isSelected ? palette.menuSelectionAccent : palette.chromeInk(0.9))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? palette.menuSelectionAccent.opacity(0.14) : .clear)
                        .padding(4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            GeometryReader { proxy in
                if id == "cancel" {
                    Color.clear.preference(
                        key: DecorHandwritingControlFramePreferenceKey.self,
                        value: ["cancel": proxy.frame(in: .global)]
                    )
                }
            }
        )
        .accessibilityLabel(text(label))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("button.decor.handwriting.\(id)")
    }
}

/// HWFX1213: the writing speed, the same four steps as the typing effect,
/// slow at the tortoise and very fast at the hare.
struct DecorHandwritingSpeedSlider: View {
    @Binding var index: Double
    /// Called once when the finger lifts, so a sticker's speed is one Undo step.
    var onRelease: () -> Void = {}
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let presets = SubtitleTypingEffectSpeedPreset.allCases
        let preset = SubtitleTypingEffectSpeedSliderPolicy.preset(atSliderValue: index)
        let palette = editorInterfaceSettings.palette
        HStack(spacing: 8) {
            Image(systemName: "tortoise")
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.6))
                .accessibilityHidden(true)
            Slider(
                value: $index, in: 0...Double(presets.count - 1), step: 1,
                onEditingChanged: { editing in
                    if !editing { onRelease() }
                })
                .tint(palette.menuSelectionAccent)
                .accessibilityLabel(appUILocalization.text(AppUIStrings.decorHandwritingSpeedTitle))
                .accessibilityValue(SubtitleEditorRowAccessibility.typingEffectSpeedName(preset, appUILocalization))
                .accessibilityIdentifier("slider.decor.handwriting.speed")
            Image(systemName: "hare")
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.6))
                .accessibilityHidden(true)
        }
    }
}

/// The sticker as it will sit on the video: its size against a 16:9 frame,
/// and its replay at the chosen speed, drawn by the export renderer.
struct DecorHandwritingPreview: View {
    let drawing: DecorDrawing?
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    static let framesPerSecond = 30.0
    /// The finished drawing stays this long before the replay starts again.
    static let holdFrames = 45

    /// Frame of the looping replay `elapsed` seconds after it started.
    static func frame(of drawing: DecorDrawing, elapsed: TimeInterval) -> Int {
        guard drawing.playback != .none else { return 0 }
        let replay = DecorDrawingPlayback.replayFrames(drawing, framesPerSecond: framesPerSecond)
        let cycle = replay + holdFrames
        return Int(max(0, elapsed) * framesPerSecond) % max(1, cycle)
    }

    var body: some View {
        let animates = drawing?.playback == .asWritten && !reduceMotion
        TimelineView(.animation(paused: !animates)) { timeline in
            Canvas { context, size in
                guard let drawing else { return }
                let frame = animates
                    ? Self.frame(of: drawing, elapsed: timeline.date.timeIntervalSince(start))
                    : DecorDrawingPlayback.replayFrames(drawing, framesPerSecond: Self.framesPerSecond)
                let item = DecorItem(
                    id: "handwriting.preview", startFrame: 0,
                    endFrameExclusive: DecorDrawingPlayback.replayFrames(
                        drawing, framesPerSecond: Self.framesPerSecond) + Self.holdFrames + 1,
                    content: .drawing(drawing))
                context.withCGContext { cg in
                    DecorRenderer.draw(
                        item, atFrame: frame, in: cg,
                        environment: DecorRenderEnvironment(canvasSize: size, framesPerSecond: Self.framesPerSecond))
                }
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onChange(of: drawing) { _, _ in start = Date() }
        .accessibilityElement()
        .accessibilityLabel(appUILocalization.text(AppUIStrings.decorHandwritingPreviewTitle))
        .accessibilityIdentifier("preview.decor.handwriting")
    }
}

extension UIColor {
    convenience init(decorHandwritingHex hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = UInt32(digits.prefix(6), radix: 16) ?? 0xFFFFFF
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}


extension EditorCanvasView {
    func handwritingBinding(_ original: DecorTabBinding) -> DecorTabBinding {
        guard isVideoLoaded else { return original }
        var binding = original
        binding.openTrackpad = {
            guard !isDocumentEditingBlocked, !isAppModalInputBlocked else { return }
            if isPlaying { onPausePlaybackForTimelineInteraction() }
            isWritingOnTrackpad = true
        }
        return binding
    }

    @ViewBuilder var handwritingTrackpadOverlay: some View {
        if isWritingOnTrackpad, let binding = decorTab {
            DecorHandwritingSheet(
                onDone: { drawing in
                    guard isWritingOnTrackpad, !isDocumentEditingBlocked else { return }
                    isWritingOnTrackpad = false
                    binding.decor.detachHandwritingPad()
                    binding.addDrawing(drawing)
                },
                onCancel: {
                    isWritingOnTrackpad = false
                    binding.decor.detachHandwritingPad()
                },
                previewOwner: binding.decor,
                trackpadFrame: touchWidgetTrackpadInteractionFrame)
            .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
            .onReceive(binding.decor.handwritingSessionEnded) { isWritingOnTrackpad = false }
            .onDisappear { binding.decor.detachHandwritingPad() }
        }
    }
}
