import CoreGraphics
import SwiftUI

/// Palette tokens for the animated miniatures, resolved once per draw so no
/// colour literal ever reaches a slide.
struct HelpSceneStyle {
    let card: Color
    let border: Color
    let accent: Color
    let track: Color
    let ink: Color
    let warning: Color
}

/// Draws one `HelpFeatureScene` into a Canvas.
///
/// Every scene is a miniature of the REAL editor laid out in the same order the
/// user sees it — ruler on top, then the clip lane, then the subtitle lane,
/// then the transport — so the picture is recognisable before it is read.
/// `progress == 0` is the before state, `1` the after state.
enum HelpFeatureSceneDrawing {

    // MARK: - Lane geometry (fractions of the card)

    private static let ruler = (y: 0.10, h: 0.10)
    private static let clip = (y: 0.24, h: 0.20)
    private static let subtitle = (y: 0.50, h: 0.18)
    private static let transport = (y: 0.76, h: 0.16)

    static func draw(
        _ scene: HelpFeatureScene,
        context: inout GraphicsContext,
        size: CGSize,
        progress: Double,
        style: HelpSceneStyle
    ) {
        let p = CGFloat(min(max(progress, 0), 1))
        context.fill(
            Path(roundedRect: rect(0, 0, 1, 1, in: size), cornerRadius: 10),
            with: .color(style.card)
        )
        switch scene {
        case .openMedia: drawOpenMedia(&context, size: size, p: p, style: style)
        case .playbackToggle: drawPlayback(&context, size: size, p: p, style: style)
        case .zoom: drawZoom(&context, size: size, p: p, style: style)
        case .preciseScrub: drawPreciseScrub(&context, size: size, p: p, style: style)
        case .splitSubtitle: drawSplitSubtitle(&context, size: size, p: p, style: style)
        case .boundaryDrag: drawBoundaryDrag(&context, size: size, p: p, style: style)
        case .diamondMerge: drawDiamondMerge(&context, size: size, p: p, style: style)
        case .clipSplitMerge: drawClipSplit(&context, size: size, p: p, style: style)
        case .marker: drawMarker(&context, size: size, p: p, style: style)
        case .styleChange: drawStyle(&context, size: size, p: p, style: style)
        case .exportVideo: drawExport(&context, size: size, p: p, style: style)
        case .autoCaption: drawAutoCaption(&context, size: size, p: p, style: style)
        }
    }

    /// The region the action changes — ringed by the view so the before/after
    /// difference is pointed at rather than left for the reader to find.
    static func highlightRect(_ scene: HelpFeatureScene, size: CGSize) -> CGRect {
        switch scene {
        case .openMedia, .autoCaption:
            return rect(0.06, 0.22, 0.88, 0.48, in: size)
        case .playbackToggle:
            return rect(0.30, 0.72, 0.40, 0.24, in: size)
        case .zoom:
            return rect(0.06, 0.22, 0.88, 0.24, in: size)
        case .preciseScrub:
            return rect(0.28, 0.06, 0.50, 0.66, in: size)
        case .splitSubtitle:
            return rect(0.38, 0.46, 0.24, 0.26, in: size)
        case .boundaryDrag:
            return rect(0.34, 0.46, 0.48, 0.26, in: size)
        case .diamondMerge:
            return rect(0.30, 0.46, 0.44, 0.26, in: size)
        case .clipSplitMerge:
            return rect(0.40, 0.22, 0.22, 0.24, in: size)
        case .marker:
            return rect(0.38, 0.06, 0.26, 0.22, in: size)
        case .styleChange:
            return rect(0.16, 0.46, 0.68, 0.26, in: size)
        case .exportVideo:
            return rect(0.52, 0.70, 0.42, 0.24, in: size)
        }
    }

    // MARK: - Scenes

    /// File/Video opens a clip: the lanes go from empty to drawn.
    private static func drawOpenMedia(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        let revealed = ease(p)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: revealed, style: style)
        for index in 0..<3 {
            let appear = clamp((revealed - CGFloat(index) * 0.18) / 0.4)
            guard appear > 0 else { continue }
            let start = 0.06 + Double(index) * 0.32
            drawSubtitleBar(
                &context, size: size,
                rect: rect(start, subtitle.y, 0.28, subtitle.h, in: size),
                color: style.accent, opacity: 0.35 + 0.65 * appear
            )
        }
    }

    /// Tapping the video toggles play/pause and the playhead advances.
    private static func drawPlayback(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: 1, style: style)
        let advanced = 0.20 + 0.55 * ease(p)
        drawPlayhead(&context, size: size, x: advanced, color: style.accent)

        let box = rect(0.42, transport.y, 0.16, transport.h, in: size)
        if p < 0.5 {
            var triangle = Path()
            triangle.move(to: CGPoint(x: box.minX + box.width * 0.25, y: box.minY))
            triangle.addLine(to: CGPoint(x: box.maxX - box.width * 0.1, y: box.midY))
            triangle.addLine(to: CGPoint(x: box.minX + box.width * 0.25, y: box.maxY))
            triangle.closeSubpath()
            context.fill(triangle, with: .color(style.ink))
        } else {
            let barWidth = box.width * 0.18
            for offset in [0.12, 0.62] {
                context.fill(
                    Path(roundedRect: CGRect(
                        x: box.minX + box.width * offset,
                        y: box.minY,
                        width: barWidth,
                        height: box.height
                    ), cornerRadius: 1),
                    with: .color(style.ink)
                )
            }
        }
    }

    /// Zoom: the same audio drawn at a wider scale.
    private static func drawZoom(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        let zoom = 1 + 2.2 * ease(p)
        drawRulerTicks(&context, size: size, spacing: 0.10 / zoom, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: zoom, coverage: 1, style: style)
        drawPlayhead(&context, size: size, x: 0.5, color: style.accent)
    }

    /// Precise scrub: long-press then drag — one frame per step.
    private static func drawPreciseScrub(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: 1, style: style)
        // Snaps frame by frame instead of gliding.
        let steps: CGFloat = 8
        let x = 0.32 + 0.36 * (CGFloat(Int(ease(p) * steps)) / steps)
        drawRulerTicks(&context, size: size, spacing: 0.06, style: style)
        drawPlayhead(&context, size: size, x: x, color: style.accent)
        let knob = CGRect(
            x: size.width * x - 5,
            y: size.height * (clip.y + clip.h) - 4,
            width: 10, height: 10
        )
        context.fill(Path(roundedRect: knob, cornerRadius: 2), with: .color(style.warning))
    }

    /// Dragging 빨콩 down splits one subtitle into two.
    private static func drawSplitSubtitle(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawPlayhead(&context, size: size, x: 0.5, color: style.accent)
        let gap = 0.012 * ease(clamp((p - 0.45) / 0.35))
        let left = rect(0.10, subtitle.y, 0.40 - gap, subtitle.h, in: size)
        let right = rect(0.50 + gap, subtitle.y, 0.40 - gap, subtitle.h, in: size)
        drawSubtitleBar(&context, size: size, rect: left, color: style.accent, opacity: 1)
        drawSubtitleBar(&context, size: size, rect: right, color: style.accent, opacity: 1)
        if gap > 0.001 {
            var dashed = Path()
            dashed.move(to: CGPoint(x: size.width * 0.5, y: size.height * (subtitle.y - 0.04)))
            dashed.addLine(to: CGPoint(x: size.width * 0.5, y: size.height * (subtitle.y + subtitle.h + 0.04)))
            context.stroke(
                dashed,
                with: .color(style.warning),
                style: StrokeStyle(lineWidth: 2, dash: [3, 3])
            )
        }
    }

    /// Dragging a boundary handle changes the subtitle's length.
    private static func drawBoundaryDrag(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        let end = 0.44 + 0.34 * ease(p)
        drawSubtitleBar(
            &context, size: size,
            rect: rect(0.10, subtitle.y, end - 0.10, subtitle.h, in: size),
            color: style.accent, opacity: 1
        )
        let handle = CGRect(
            x: size.width * end - 4,
            y: size.height * subtitle.y,
            width: 8,
            height: size.height * subtitle.h
        )
        context.fill(Path(roundedRect: handle, cornerRadius: 2), with: .color(style.warning))
        var arrow = Path()
        let y = size.height * (subtitle.y - 0.03)
        arrow.move(to: CGPoint(x: size.width * 0.44, y: y))
        arrow.addLine(to: CGPoint(x: size.width * (end - 0.02), y: y))
        context.stroke(arrow, with: .color(style.warning), lineWidth: 2)
    }

    /// The diamond handle between two subtitles moves the shared boundary.
    private static func drawDiamondMerge(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        let shift = 0.16 * ease(p)
        drawSubtitleBar(
            &context, size: size,
            rect: rect(0.10, subtitle.y, 0.30 + shift, subtitle.h, in: size),
            color: style.accent, opacity: 1
        )
        drawSubtitleBar(
            &context, size: size,
            rect: rect(0.42 + shift, subtitle.y, 0.48 - shift, subtitle.h, in: size),
            color: style.accent, opacity: 1
        )
        let center = CGPoint(x: size.width * (0.42 + shift), y: size.height * (subtitle.y + subtitle.h / 2))
        var diamond = Path()
        diamond.move(to: CGPoint(x: center.x, y: center.y - 6))
        diamond.addLine(to: CGPoint(x: center.x + 6, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + 6))
        diamond.addLine(to: CGPoint(x: center.x - 6, y: center.y))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(style.warning))
    }

    /// Two fingers up on a clip splits it (and further up merges it back).
    private static func drawClipSplit(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: 1, style: style)
        let gap = 0.010 * ease(clamp((p - 0.45) / 0.35))
        drawClipBox(&context, size: size, from: 0.06, to: 0.50 - gap, style: style)
        drawClipBox(&context, size: size, from: 0.50 + gap, to: 0.94, style: style)
        if gap > 0.001 {
            var cut = Path()
            cut.move(to: CGPoint(x: size.width * 0.5, y: size.height * clip.y))
            cut.addLine(to: CGPoint(x: size.width * 0.5, y: size.height * (clip.y + clip.h)))
            context.stroke(cut, with: .color(style.warning), lineWidth: 2)
        }
    }

    /// Tapping empty ruler space (or M) drops a marker you can write a memo on.
    private static func drawMarker(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: 1, style: style)
        let drop = ease(clamp(p / 0.6))
        guard drop > 0 else { return }
        let x = size.width * 0.5
        let top = size.height * (ruler.y + ruler.h) * drop + size.height * 0.04 * (1 - drop)
        var pin = Path()
        pin.move(to: CGPoint(x: x, y: top + 12))
        pin.addLine(to: CGPoint(x: x - 6, y: top))
        pin.addLine(to: CGPoint(x: x + 6, y: top))
        pin.closeSubpath()
        context.fill(pin, with: .color(style.warning))
        let flag = rect(0.52, ruler.y + 0.005, 0.22, ruler.h * 0.7, in: size)
        context.fill(
            Path(roundedRect: flag, cornerRadius: 2),
            with: .color(style.warning.opacity(0.35 * drop))
        )
    }

    /// The Style panel changes how the subtitle looks on the video.
    private static func drawStyle(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        let grow = ease(p)
        let box = rect(0.18, subtitle.y - 0.04 * grow, 0.64, subtitle.h + 0.08 * grow, in: size)
        context.fill(
            Path(roundedRect: box, cornerRadius: 4),
            with: .color(style.accent.opacity(0.18 * grow + 0.06))
        )
        context.stroke(
            Path(roundedRect: box, cornerRadius: 4),
            with: .color(style.accent.opacity(0.5)),
            lineWidth: 1
        )
        let lineHeight = size.height * (0.045 + 0.030 * grow)
        for index in 0..<2 {
            let width = 0.44 + 0.14 * grow - Double(index) * 0.10
            let line = CGRect(
                x: size.width * (0.28 - 0.02 * grow),
                y: box.midY - lineHeight + CGFloat(index) * (lineHeight + 3),
                width: size.width * width,
                height: lineHeight * 0.44
            )
            context.fill(
                Path(roundedRect: line, cornerRadius: line.height / 2),
                with: .color(style.ink.opacity(0.85))
            )
        }
    }

    /// Export writes a file out of the project.
    private static func drawExport(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: 1, style: style)
        let travel = ease(p)
        let chip = rect(0.10 + 0.44 * travel, transport.y, 0.34, transport.h, in: size)
        context.fill(
            Path(roundedRect: chip, cornerRadius: 4),
            with: .color(style.accent.opacity(0.25 + 0.45 * travel))
        )
        context.stroke(
            Path(roundedRect: chip, cornerRadius: 4),
            with: .color(style.accent),
            lineWidth: 1
        )
        var bar = Path()
        bar.move(to: CGPoint(x: chip.minX + 6, y: chip.midY))
        bar.addLine(to: CGPoint(x: chip.minX + 6 + (chip.width - 12) * travel, y: chip.midY))
        context.stroke(bar, with: .color(style.accent), lineWidth: 3)
    }

    /// Auto Caption turns speech into subtitles, sentence by sentence.
    private static func drawAutoCaption(
        _ context: inout GraphicsContext, size: CGSize, p: CGFloat, style: HelpSceneStyle
    ) {
        drawLanes(&context, size: size, style: style)
        drawWaveform(&context, size: size, from: 0.06, to: 0.94, zoom: 1, coverage: 1, style: style)
        for index in 0..<3 {
            let appear = clamp((ease(p) - CGFloat(index) * 0.24) / 0.34)
            guard appear > 0 else { continue }
            let start = 0.08 + Double(index) * 0.30
            drawSubtitleBar(
                &context, size: size,
                rect: rect(start, subtitle.y, 0.26, subtitle.h, in: size),
                color: style.accent, opacity: 0.3 + 0.7 * appear
            )
        }
    }

    // MARK: - Primitives

    private static func drawLanes(
        _ context: inout GraphicsContext, size: CGSize, style: HelpSceneStyle
    ) {
        for lane in [ruler, clip, subtitle] {
            context.fill(
                Path(roundedRect: rect(0.06, lane.y, 0.88, lane.h, in: size), cornerRadius: 3),
                with: .color(style.track.opacity(0.35))
            )
        }
        context.stroke(
            Path(roundedRect: rect(0, 0, 1, 1, in: size), cornerRadius: 10),
            with: .color(style.border),
            lineWidth: 1
        )
    }

    private static func drawWaveform(
        _ context: inout GraphicsContext, size: CGSize,
        from: CGFloat, to: CGFloat, zoom: CGFloat, coverage: CGFloat, style: HelpSceneStyle
    ) {
        let laneY = size.height * clip.y
        let laneH = size.height * clip.h
        let width = size.width * (to - from)
        let barCount = Int(width / max(3.5, 3.5 * zoom))
        guard barCount > 0 else { return }
        let barWidth = max(1.5, width / CGFloat(barCount) * 0.6)
        for index in 0..<barCount {
            let fraction = CGFloat(index) / CGFloat(barCount)
            guard fraction <= coverage else { break }
            let seed = CGFloat(abs(sin(Double(index) * 1.7 + Double(zoom))))
            let height = laneH * (0.22 + 0.72 * seed)
            let bar = CGRect(
                x: size.width * from + width * fraction,
                y: laneY + (laneH - height) / 2,
                width: barWidth,
                height: height
            )
            context.fill(
                Path(roundedRect: bar, cornerRadius: barWidth / 2),
                with: .color(style.accent.opacity(0.75))
            )
        }
    }

    private static func drawRulerTicks(
        _ context: inout GraphicsContext, size: CGSize, spacing: CGFloat, style: HelpSceneStyle
    ) {
        let y = size.height * ruler.y
        let height = size.height * ruler.h
        var x: CGFloat = 0.08
        while x < 0.94 {
            var tick = Path()
            tick.move(to: CGPoint(x: size.width * x, y: y + height * 0.45))
            tick.addLine(to: CGPoint(x: size.width * x, y: y + height))
            context.stroke(tick, with: .color(style.ink.opacity(0.5)), lineWidth: 1)
            x += max(0.02, spacing)
        }
    }

    private static func drawPlayhead(
        _ context: inout GraphicsContext, size: CGSize, x: CGFloat, color: Color
    ) {
        var line = Path()
        line.move(to: CGPoint(x: size.width * x, y: size.height * 0.06))
        line.addLine(to: CGPoint(x: size.width * x, y: size.height * 0.72))
        context.stroke(line, with: .color(color), lineWidth: 2)
    }

    private static func drawSubtitleBar(
        _ context: inout GraphicsContext, size: CGSize, rect: CGRect, color: Color, opacity: Double
    ) {
        context.fill(
            Path(roundedRect: rect, cornerRadius: 3),
            with: .color(color.opacity(0.45 * opacity + 0.15))
        )
        context.stroke(
            Path(roundedRect: rect, cornerRadius: 3),
            with: .color(color.opacity(opacity)),
            lineWidth: 1
        )
    }

    private static func drawClipBox(
        _ context: inout GraphicsContext, size: CGSize, from: CGFloat, to: CGFloat, style: HelpSceneStyle
    ) {
        context.stroke(
            Path(roundedRect: rect(from, clip.y, to - from, clip.h, in: size), cornerRadius: 3),
            with: .color(style.border),
            lineWidth: 1
        )
    }

    private static func rect(
        _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, in size: CGSize
    ) -> CGRect {
        CGRect(x: size.width * x, y: size.height * y, width: size.width * w, height: size.height * h)
    }

    private static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }

    private static func ease(_ value: CGFloat) -> CGFloat {
        let t = clamp(value)
        return t < 0.5 ? 2 * t * t : 1 - (-2 * t + 2) * (-2 * t + 2) / 2
    }
}
