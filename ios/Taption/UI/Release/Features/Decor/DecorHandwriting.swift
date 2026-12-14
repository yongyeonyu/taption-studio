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
        from strokes: [RawStroke], frameWidth: CGFloat, playback: DecorDrawing.Playback, speed: Double = 1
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
            speed: speed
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
    /// Space between cells as a fraction of a cell.
    static let gapFraction: CGFloat = 0.12
    /// Dots of the grid along one cell pitch.
    static let dotsPerPitch = 4

    nonisolated struct Metrics: Equatable, Sendable {
        var cell: CGFloat
        var gap: CGFloat
        var top: CGFloat
        var leading: CGFloat
        var pitch: CGFloat { cell + gap }
    }

    static func metrics(viewport: CGSize) -> Metrics {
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
    var contentWidth: CGFloat = 0 {
        didSet { if contentWidth != oldValue { setOffset(offset, animated: false) } }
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
        DecorHandwritingPadLayout.metrics(viewport: bounds.size)
    }

    func setStrokes(_ next: [DecorHandwritingCapture.RawStroke]) {
        guard next != strokes else { return }
        strokes = next
        if next.isEmpty { startTime = nil }
        setNeedsDisplay()
    }

    func setOffset(_ next: CGFloat, animated: Bool) {
        let clamped = DecorHandwritingPadLayout.clampedOffset(
            next, contentWidth: contentWidth, viewportWidth: bounds.width)
        targetOffset = clamped
        guard animated, abs(clamped - offset) > 0.5, window != nil else {
            stopTween()
            offset = clamped
            setNeedsDisplay()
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
        setNeedsDisplay()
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
            stopTween()
            panStartOffset = offset
        case .changed, .ended:
            setOffset(panStartOffset - recognizer.translation(in: self).x, animated: false)
            onScroll(offset)
        default:
            break
        }
    }

    private func append(_ touch: UITouch, event: UIEvent?) {
        guard !strokes.isEmpty else { return }
        let start = startTime ?? touch.timestamp
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            let point = sample.preciseLocation(in: self)
            let force: Double = sample.type == .pencil && sample.maximumPossibleForce > 0
                ? min(1, max(0.05, Double(sample.force / sample.maximumPossibleForce) * 1.6))
                : 1
            strokes[strokes.count - 1].samples.append(.init(
                x: Double(point.x + offset), y: Double(point.y), time: sample.timestamp - start, force: force))
        }
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first,
              (event?.allTouches?.count ?? 1) == 1 else { return }
        activeTouch = touch
        if startTime == nil { startTime = touch.timestamp }
        strokes.append(.init(tool: tool, colorHex: colorHex, width: lineWidth, samples: []))
        append(touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        append(activeTouch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        append(touch, event: event)
        activeTouch = nil
        onChange(strokes)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        // A cancelled stroke (a palm, a system gesture, a two-finger scroll)
        // was not meant.
        if !strokes.isEmpty { strokes.removeLast() }
        setNeedsDisplay()
        onChange(strokes)
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        drawGuide(in: context)
        context.saveGState()
        context.translateBy(x: -offset, y: 0)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for stroke in strokes where !stroke.samples.isEmpty {
            let color = UIColor(decorHandwritingHex: stroke.colorHex)
            let scale: CGFloat = switch stroke.tool {
            case .pen: 1
            case .pencil: 0.6
            case .marker: 1.6
            case .crayon: 1.4
            case .highlighter: 2.4
            }
            context.setStrokeColor(
                color.withAlphaComponent(stroke.tool == .highlighter ? 0.45 : 1).cgColor)
            context.setFillColor(color.cgColor)
            let width = CGFloat(stroke.width) * scale
            if stroke.samples.count == 1 {
                let sample = stroke.samples[0]
                context.fillEllipse(in: CGRect(
                    x: sample.x - Double(width) / 2, y: sample.y - Double(width) / 2,
                    width: Double(width), height: Double(width)))
                continue
            }
            let followsPressure = stroke.tool == .pen || stroke.tool == .pencil
            for index in 1..<stroke.samples.count {
                let from = stroke.samples[index - 1], to = stroke.samples[index]
                let force = followsPressure ? (from.force + to.force) / 2 : 1
                context.setLineWidth(width * (followsPressure ? 0.35 + 0.65 * force : 1))
                context.move(to: CGPoint(x: from.x, y: from.y))
                context.addLine(to: CGPoint(x: to.x, y: to.y))
                context.strokePath()
            }
        }
        context.restoreGState()
    }

    /// Dots every quarter cell, a rounded square per character and a faint
    /// cross through its middle, so each character lands in its own cell at
    /// the same size.
    private func drawGuide(in context: CGContext) {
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

    func makeUIView(context: Context) -> DecorHandwritingCanvasUIView {
        DecorHandwritingCanvasUIView()
    }

    func updateUIView(_ view: DecorHandwritingCanvasUIView, context: Context) {
        view.tool = tool
        view.colorHex = colorHex
        view.lineWidth = lineWidth
        if view.guideColor != guideColor {
            view.guideColor = guideColor
            view.setNeedsDisplay()
        }
        view.contentWidth = contentWidth
        view.onChange = { next in strokes = next }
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

/// The handwriting screen: write in the cells, watch the preview, then add it
/// to the video as a sticker.
struct DecorHandwritingSheet: View {
    let onDone: (DecorDrawing) -> Void
    let onCancel: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var strokes: [DecorHandwritingCapture.RawStroke] = []
    @State private var padSize = CGSize.zero
    @State private var offset: CGFloat = 0
    @State private var tool = DecorDrawing.Tool.pen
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
        DecorHandwritingPadLayout.metrics(viewport: padSize)
    }

    private var contentWidth: CGFloat {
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
        return DecorHandwritingCapture.drawing(
            from: strokes, frameWidth: DecorHandwritingPadLayout.frameWidth(metrics),
            playback: replaysAsWritten ? .asWritten : .none, speed: speed.speed)
    }

    var body: some View {
        VStack(spacing: 14) {
            topBar
            pad
            toolRow
            bottomRow
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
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

    private var topBar: some View {
        HStack(spacing: 4) {
            icon("xmark", AppUIStrings.decorHandwritingCancelTitle, "cancel", action: onCancel)
            Spacer(minLength: 0)
            icon("arrow.uturn.backward", AppUIStrings.decorHandwritingUndoStrokeTitle, "undo") {
                if !strokes.isEmpty { strokes.removeLast() }
            }
            .disabled(strokes.isEmpty)
            icon("trash", AppUIStrings.decorHandwritingClearTitle, "clear") {
                strokes = []
                offset = 0
            }
            .disabled(strokes.isEmpty)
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
            .accessibilityLabel(text(AppUIStrings.decorHandwritingDoneTitle))
            .accessibilityIdentifier("button.decor.handwriting.done")
        }
    }

    private var pad: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.82))
            GeometryReader { proxy in
                DecorHandwritingCanvas(
                    strokes: $strokes, offset: $offset, contentWidth: contentWidth, tool: tool,
                    colorHex: colorHex, lineWidth: lineWidth, guideColor: .white)
                    .onAppear { padSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in padSize = size }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                    .offset(x: 24 + track * (offset / total), y: proxy.size.height - 10)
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

    private var toolRow: some View {
        HStack(spacing: 4) {
            ForEach(Self.tools, id: \.0) { choice in
                icon(choice.1, choice.2, "tool.\(choice.0.rawValue)", isSelected: tool == choice.0) {
                    tool = choice.0
                }
            }
            Spacer(minLength: 12)
            ForEach(DecorTabView.colorChoices, id: \.self) { hex in
                Button {
                    colorHex = hex
                } label: {
                    Circle()
                        .fill(Color(UIColor(decorHandwritingHex: hex)))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(
                            colorHex == hex ? palette.menuSelectionAccent : palette.chromeInk(0.35),
                            lineWidth: colorHex == hex ? 3 : 1))
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text(AppUIStrings.decorColorTitle) + " " + hex)
                .accessibilityAddTraits(colorHex == hex ? .isSelected : [])
                .accessibilityIdentifier("button.decor.handwriting.color.\(hex.dropFirst())")
            }
        }
    }

    private var bottomRow: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "line.diagonal")
                        .font(.system(size: 12, weight: .light))
                        .foregroundStyle(palette.chromeInk(0.6))
                        .accessibilityHidden(true)
                    Slider(value: $lineWidth, in: 2...24)
                        .tint(palette.menuSelectionAccent)
                        .accessibilityLabel(text(AppUIStrings.decorHandwritingWidthTitle))
                        .accessibilityIdentifier("slider.decor.handwriting.width")
                    Image(systemName: "line.diagonal")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(palette.chromeInk(0.6))
                        .accessibilityHidden(true)
                }
                HStack(spacing: 10) {
                    icon(
                        replaysAsWritten ? "hand.draw.fill" : "hand.draw",
                        AppUIStrings.decorHandwritingReplayTitle, "replay", isSelected: replaysAsWritten
                    ) {
                        replaysAsWritten.toggle()
                    }
                    DecorHandwritingSpeedSlider(index: $speedIndex)
                        .disabled(!replaysAsWritten)
                        .opacity(replaysAsWritten ? 1 : 0.35)
                }
            }
            .frame(maxWidth: 380)
            Spacer(minLength: 0)
            DecorHandwritingPreview(drawing: drawing)
                .frame(height: 132)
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
