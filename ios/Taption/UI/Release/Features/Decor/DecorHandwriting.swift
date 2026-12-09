import FinalierDecorKit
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
        let inked = strokes.filter { !$0.samples.isEmpty }
        guard !inked.isEmpty, canvasSize.width > 1, canvasSize.height > 1 else { return nil }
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
        let toReference = 3_840 / Double(canvasSize.width)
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
            widthFraction: width / Double(canvasSize.width),
            aspectRatio: width / height,
            playback: playback
        ).normalized()
    }
}

/// The writing surface: one UIKit view that records every touch sample.
final class DecorHandwritingCanvasUIView: UIView {
    var tool: DecorDrawing.Tool = .pen
    var colorHex = "#FFFFFF"
    var lineWidth: Double = 6
    var onChange: ([DecorHandwritingCapture.RawStroke]) -> Void = { _ in }
    private(set) var strokes: [DecorHandwritingCapture.RawStroke] = []
    private var startTime: TimeInterval?
    private var activeTouch: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        contentMode = .redraw
        accessibilityIdentifier = "canvas.decor.handwriting"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// `HWSHK1209`: a stroke is not a drag of what holds the canvas. Without
    /// this the sheet's own pan followed every downward stroke and the sheet
    /// shook while writing.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        !(gestureRecognizer is UIPanGestureRecognizer)
    }

    func setStrokes(_ next: [DecorHandwritingCapture.RawStroke]) {
        guard next != strokes else { return }
        strokes = next
        if next.isEmpty { startTime = nil }
        setNeedsDisplay()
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
                x: Double(point.x), y: Double(point.y), time: sample.timestamp - start, force: force))
        }
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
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
        // A cancelled stroke (a palm, a system gesture) was not meant.
        if !strokes.isEmpty { strokes.removeLast() }
        setNeedsDisplay()
        onChange(strokes)
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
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
    }
}

private struct DecorHandwritingCanvas: UIViewRepresentable {
    @Binding var strokes: [DecorHandwritingCapture.RawStroke]
    @Binding var canvasSize: CGSize
    let tool: DecorDrawing.Tool
    let colorHex: String
    let lineWidth: Double

    func makeUIView(context: Context) -> DecorHandwritingCanvasUIView {
        DecorHandwritingCanvasUIView()
    }

    func updateUIView(_ view: DecorHandwritingCanvasUIView, context: Context) {
        view.tool = tool
        view.colorHex = colorHex
        view.lineWidth = lineWidth
        view.onChange = { next in
            strokes = next
            canvasSize = view.bounds.size
        }
        view.setStrokes(strokes)
    }
}

/// The handwriting sheet: write, then add it to the video as a sticker.
struct DecorHandwritingSheet: View {
    let onDone: (DecorDrawing) -> Void
    let onCancel: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var strokes: [DecorHandwritingCapture.RawStroke] = []
    @State private var canvasSize = CGSize.zero
    @State private var tool = DecorDrawing.Tool.pen
    @State private var colorHex = "#FFFFFF"
    @State private var lineWidth = 6.0
    @State private var replaysAsWritten = true

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    static let tools: [(DecorDrawing.Tool, String, String)] = [
        (.pen, "pencil.tip", AppUIStrings.decorHandwritingPenTitle),
        (.pencil, "pencil", AppUIStrings.decorHandwritingPencilTitle),
        (.marker, "paintbrush.pointed", AppUIStrings.decorHandwritingMarkerTitle),
        (.crayon, "scribble", AppUIStrings.decorHandwritingCrayonTitle),
        (.highlighter, "highlighter", AppUIStrings.decorHandwritingHighlighterTitle),
    ]

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                icon("xmark", AppUIStrings.decorHandwritingCancelTitle, "cancel", action: onCancel)
                Spacer(minLength: 0)
                icon("arrow.uturn.backward", AppUIStrings.decorHandwritingUndoStrokeTitle, "undo") {
                    if !strokes.isEmpty { strokes.removeLast() }
                }
                .disabled(strokes.isEmpty)
                icon("trash", AppUIStrings.decorHandwritingClearTitle, "clear") { strokes = [] }
                    .disabled(strokes.isEmpty)
                icon("checkmark", AppUIStrings.decorHandwritingDoneTitle, "done") {
                    if let drawing = DecorHandwritingCapture.drawing(
                        from: strokes, canvasSize: canvasSize,
                        playback: replaysAsWritten ? .asWritten : .none) {
                        onDone(drawing)
                    } else {
                        onCancel()
                    }
                }
                .disabled(strokes.isEmpty)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.78))
                DecorHandwritingCanvas(
                    strokes: $strokes, canvasSize: $canvasSize, tool: tool, colorHex: colorHex,
                    lineWidth: lineWidth)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            HStack(spacing: 4) {
                ForEach(Self.tools, id: \.0) { choice in
                    icon(choice.1, choice.2, "tool.\(choice.0.rawValue)", isSelected: tool == choice.0) {
                        tool = choice.0
                    }
                }
                Spacer(minLength: 8)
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
            HStack(spacing: 12) {
                Text(text(AppUIStrings.decorHandwritingWidthTitle))
                    .font(.system(size: 13))
                    .foregroundStyle(palette.chromeInk(0.86))
                Slider(value: $lineWidth, in: 2...24)
                    .accessibilityLabel(text(AppUIStrings.decorHandwritingWidthTitle))
                    .accessibilityIdentifier("slider.decor.handwriting.width")
                Toggle(text(AppUIStrings.decorHandwritingReplayTitle), isOn: $replaysAsWritten)
                    .toggleStyle(.taptionStandard)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.chromeInk(0.86))
                    .fixedSize()
                    .accessibilityIdentifier("toggle.decor.handwriting.replay")
            }
        }
        .padding(16)
        .background(palette.panelBackground.ignoresSafeArea())
        // Closing is the X button; a swipe down is a stroke here.
        .interactiveDismissDisabled()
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
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text(label))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("button.decor.handwriting.\(id)")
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
