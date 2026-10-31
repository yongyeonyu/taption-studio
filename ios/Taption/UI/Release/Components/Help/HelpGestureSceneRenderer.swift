import SwiftUI

/// Numeric unit suffixes drawn next to guides ("12 pt", "0.18 s"). They come
/// from the localization catalog; the renderer owns no sentences.
struct HelpGestureRenderUnits: Equatable {
    let points: String
    let seconds: String

    func suffix(for unit: HelpGestureUnit) -> String {
        switch unit {
        case .points: return " \(points)"
        case .seconds: return " \(seconds)"
        case .percent: return "%"
        case .multiplier: return "x"
        case .ratio: return ""
        }
    }
}

/// Draws one `HelpGestureFrame` of a `HelpGestureSpec` into a Canvas. Pure
/// drawing: every position, number and timing comes from the spec; colours come
/// from the editor palette tokens.
struct HelpGestureSceneRenderer {
    typealias Layout = HelpGestureStageLayout

    let spec: HelpGestureSpec
    let palette: EditorChromePalette
    let units: HelpGestureRenderUnits

    // MARK: Entry point

    func draw(_ frame: HelpGestureFrame, in context: inout GraphicsContext, size: CGSize) {
        let scale = size.width / spec.stage.width
        var ctx = context
        ctx.scaleBy(x: scale, y: scale)
        let stageRect = CGRect(origin: .zero, size: spec.stage)
        ctx.fill(
            Path(roundedRect: stageRect, cornerRadius: 14),
            with: .color(palette.panelBackgroundAlt)
        )
        ctx.stroke(
            Path(roundedRect: stageRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 14),
            with: .color(palette.touchWidgetBorder.opacity(0.6)),
            lineWidth: 1
        )

        switch spec.scene {
        case .scrub(let keyboardOpen):
            drawStrip(frame, in: &ctx, zoom: 1)
            drawSurface(in: &ctx, rect: keyboardOpen ? keyboardSurface : Layout.widgetSurface)
            if keyboardOpen { drawKeyboardSketch(in: &ctx) }
            drawZones(frame, in: &ctx)
            drawReadouts(frame, in: &ctx)
        case .zoomPinch:
            let zoom = frame.value(.zoom, default: 1)
            drawStrip(frame, in: &ctx, zoom: zoom)
            drawSurface(in: &ctx, rect: Layout.widgetSurface)
            drawZones(frame, in: &ctx)
            drawText("\(Int((zoom * 100).rounded()))%", at: CGPoint(x: 318, y: 18), in: &ctx, color: palette.accentPrimary)
        case .boundaryAlign:
            drawStrip(frame, in: &ctx, zoom: 1, boundaryX: frame.value(.boundaryX, default: 130))
            drawSurface(in: &ctx, rect: Layout.widgetSurface)
            drawZones(frame, in: &ctx)
        case .history(let redo):
            drawStrip(frame, in: &ctx, zoom: 1, historyResult: frame.value(.result), redo: redo)
            drawSurface(in: &ctx, rect: Layout.widgetSurface)
            drawZones(frame, in: &ctx)
        case .slice(let target, let viaHandle):
            drawSlice(frame, in: &ctx, target: target, viaHandle: viaHandle)
        case .buttons(let items, let highlighted, let result):
            drawButtons(frame, in: &ctx, items: items, highlighted: highlighted, result: result)
        case .moveMenu:
            drawMoveMenu(frame, in: &ctx)
        case .segments(let scene):
            drawSegments(frame, scene: scene, in: &ctx)
        }

        drawRings(frame, in: &ctx)
        drawRipples(frame, in: &ctx)
        drawFingers(frame, in: &ctx)
        drawFingerBadge(frame, in: &ctx)
    }

    /// Fingers, zones and readouts only, for stages whose backdrop is the real
    /// app UI (`HelpRealWidgetStage`). Points of the drawn scene are moved onto
    /// the real trackpad and rows through `geometry`.
    func drawOverlay(
        _ frame: HelpGestureFrame,
        in context: inout GraphicsContext,
        size: CGSize,
        geometry: HelpRealStageGeometry
    ) {
        let scale = size.width / spec.stage.width
        var ctx = context
        ctx.scaleBy(x: scale, y: scale)
        let mapped = frame.mapped { geometry.map($0, scene: spec.scene) }
        if case .moveMenu = spec.scene {
            drawMoveMenuGuides(mapped, in: &ctx, leadingLabels: true)
        } else {
            drawZones(mapped, in: &ctx, leadingLabels: true)
        }
        drawReadouts(mapped, in: &ctx)
        if case .slice(let target, _) = spec.scene {
            drawBean(frame, target: target, centerX: geometry.playheadX, mapY: geometry.beanY, in: &ctx)
        }
        if case .segments(let scene) = spec.scene {
            drawSegmentOverlay(frame, scene: scene, geometry: geometry, in: &ctx)
        }
        drawRings(mapped, in: &ctx)
        drawRipples(mapped, in: &ctx)
        drawFingers(mapped, in: &ctx)
        // Keep the count inside the real trackpad's lower-left corner so it never
        // covers the special-button column on the right.
        let badgeCenter = CGPoint(x: geometry.trackpad.minX + 34, y: geometry.trackpad.maxY - 18)
        drawFingerBadge(mapped, in: &ctx, center: badgeCenter)
    }

    // MARK: Primitives

    private var keyboardSurface: CGRect { CGRect(x: 8, y: 84, width: 344, height: 62) }

    private func drawText(
        _ string: String,
        at point: CGPoint,
        in ctx: inout GraphicsContext,
        size: CGFloat = 10,
        weight: Font.Weight = .semibold,
        color: Color,
        anchor: UnitPoint = .center
    ) {
        ctx.draw(
            Text(verbatim: string)
                .font(.system(size: size, weight: weight, design: .monospaced))
                .foregroundColor(color),
            at: point,
            anchor: anchor
        )
    }

    private func drawSymbol(
        _ name: String,
        in rect: CGRect,
        ctx: inout GraphicsContext,
        color: Color
    ) {
        var image = ctx.resolve(Image(systemName: name))
        image.shading = .color(color)
        ctx.draw(image, in: rect)
    }

    private func symbolRect(center: CGPoint, side: CGFloat) -> CGRect {
        CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    private func drawSurface(in ctx: inout GraphicsContext, rect: CGRect) {
        let path = Path(roundedRect: rect, cornerRadius: 12)
        ctx.fill(path, with: .color(palette.touchWidgetBase))
        ctx.stroke(path, with: .color(palette.touchWidgetBorder), lineWidth: 1)
    }

    // MARK: Timeline strip

    private static let standardBlocks: [(CGFloat, CGFloat)] = [(24, 110), (150, 260), (290, 340)]

    private func drawStrip(
        _ frame: HelpGestureFrame,
        in ctx: inout GraphicsContext,
        zoom: Double,
        boundaryX: Double? = nil,
        historyResult: Double? = nil,
        redo: Bool = false,
        result: HelpGestureButtonResult? = nil,
        bottom: CGFloat = Layout.timelineStripBottom
    ) {
        let strip = CGRect(x: 8, y: 8, width: 344, height: bottom - 10)
        ctx.fill(Path(roundedRect: strip, cornerRadius: 10), with: .color(palette.panelBackground))
        ctx.stroke(
            Path(roundedRect: strip, cornerRadius: 10),
            with: .color(palette.touchWidgetBorder.opacity(0.5)),
            lineWidth: 1
        )
        let playheadX = CGFloat(frame.value(.playheadX, default: 180))
        let scale = CGFloat(zoom)
        func mapX(_ x: CGFloat) -> CGFloat {
            let mapped = playheadX + (x - playheadX) * scale
            return min(max(mapped, strip.minX + 4), strip.maxX - 4)
        }
        // Waveform.
        var wave = Path()
        let waveY = strip.minY + 20
        for index in 0..<84 {
            let base = 14 + CGFloat(index) * 4
            let x = mapX(base)
            let height = 3 + 12 * abs(sin(Double(index) * 0.7) * cos(Double(index) * 0.23))
            wave.move(to: CGPoint(x: x, y: waveY - CGFloat(height) / 2))
            wave.addLine(to: CGPoint(x: x, y: waveY + CGFloat(height) / 2))
        }
        ctx.stroke(wave, with: .color(palette.secondaryText.opacity(0.35)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

        // Subtitle blocks.
        let blockY = strip.maxY - 22
        let blockHeight: CGFloat = 16
        var blocks = Self.standardBlocks
        if let boundaryX {
            blocks = [(24, CGFloat(boundaryX)), (212, 340)]
        }
        for (index, block) in blocks.enumerated() {
            var opacity = 1.0
            if let historyResult, index == 1 {
                opacity = redo ? historyResult : 1 - historyResult
            }
            if result == .erase, index == 1 { opacity = 1 - frame.value(.result) }
            let left = mapX(block.0)
            let right = mapX(block.1)
            guard right - left > 2 else { continue }
            let rect = CGRect(x: left, y: blockY, width: right - left, height: blockHeight)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.accentPrimary.opacity(0.32 * opacity)))
            ctx.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.accentPrimary.opacity(0.9 * opacity)), lineWidth: 1)
        }
        if let boundaryX {
            let x = mapX(CGFloat(boundaryX))
            var marker = Path()
            marker.move(to: CGPoint(x: x, y: blockY - 3))
            marker.addLine(to: CGPoint(x: x, y: blockY + blockHeight + 3))
            ctx.stroke(marker, with: .color(palette.accentWarning), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        if let historyResult {
            let symbol = redo ? "arrow.uturn.forward" : "arrow.uturn.backward"
            let side = 12 + 10 * CGFloat(historyResult)
            drawSymbol(symbol, in: symbolRect(center: CGPoint(x: 322, y: 24), side: side), ctx: &ctx, color: palette.accentPrimary.opacity(0.35 + 0.65 * historyResult))
        }

        // Playhead.
        drawPlayhead(in: &ctx, x: playheadX, top: strip.minY + 2, bottom: strip.maxY - 2, color: palette.accentPrimary)
        // Frame ticks while slow search is active.
        if frame.value(.slowRate) > 0 {
            var ticks = Path()
            for index in -6...6 {
                let x = playheadX + CGFloat(index) * 6
                guard x > strip.minX + 4, x < strip.maxX - 4 else { continue }
                ticks.move(to: CGPoint(x: x, y: strip.maxY - 6))
                ticks.addLine(to: CGPoint(x: x, y: strip.maxY - (index % 3 == 0 ? 13 : 9)))
            }
            ctx.stroke(ticks, with: .color(palette.primaryText.opacity(0.6)), lineWidth: 1)
        }
    }

    private func drawPlayhead(
        in ctx: inout GraphicsContext,
        x: CGFloat,
        top: CGFloat,
        bottom: CGFloat,
        color: Color
    ) {
        var line = Path()
        line.move(to: CGPoint(x: x, y: top))
        line.addLine(to: CGPoint(x: x, y: bottom))
        ctx.stroke(line, with: .color(color), lineWidth: 2)
        ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: top - 3, width: 8, height: 8)), with: .color(color))
    }

    private func drawReadouts(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext) {
        let x = CGFloat(frame.value(.playheadX, default: 180))
        let speed = frame.value(.speed)
        if speed > 0 {
            drawText("x\(HelpGestureNumberFormat.string(speed))", at: CGPoint(x: min(x + 18, 330), y: 18), in: &ctx, size: 12, color: palette.accentWarning)
        }
        let slow = frame.value(.slowRate)
        if slow > 0 {
            drawText("x\(HelpGestureNumberFormat.string(slow))", at: CGPoint(x: min(x + 18, 330), y: 18), in: &ctx, size: 12, color: palette.accentPrimary)
        }
    }

    private func drawKeyboardSketch(in ctx: inout GraphicsContext) {
        let area = CGRect(x: 8, y: 152, width: 344, height: 40)
        ctx.fill(Path(roundedRect: area, cornerRadius: 8), with: .color(palette.toolbarBackground))
        for row in 0..<2 {
            for column in 0..<14 {
                let rect = CGRect(x: 16 + CGFloat(column) * 24, y: 157 + CGFloat(row) * 16, width: 20, height: 12)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(palette.subtleControlFill))
            }
        }
    }

    // MARK: Guides, rings, ripples, fingers

    private func zoneColor(_ role: HelpGestureZoneRole) -> Color {
        switch role {
        case .tolerance: return palette.secondaryText
        case .catchLine: return palette.accentWarning
        case .pushLine: return palette.destructiveAccent
        case .guide: return palette.secondaryText.opacity(0.4)
        }
    }

    private func label(for zone: HelpGestureZone) -> String? {
        guard let value = zone.labelValue, let unit = zone.labelUnit else { return nil }
        return (zone.labelIsRelative ? "+" : "") + HelpGestureNumberFormat.string(value) + units.suffix(for: unit)
    }

    private func drawZones(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext, leadingLabels: Bool = false) {
        for zone in frame.zones {
            let color = zoneColor(zone.role)
            let dash: [CGFloat] = zone.role == .guide ? [] : [4, 3]
            switch zone.shape {
            case .circle(let center, let radius):
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                ctx.stroke(Path(ellipseIn: rect), with: .color(color.opacity(0.85)), style: StrokeStyle(lineWidth: 1.5, dash: dash))
                if let text = label(for: zone) {
                    drawText(text, at: CGPoint(x: center.x, y: center.y - radius - 8), in: &ctx, size: 9, color: color)
                }
            case .horizontalLine(let y):
                var line = Path()
                line.move(to: CGPoint(x: 14, y: y))
                line.addLine(to: CGPoint(x: 346, y: y))
                ctx.stroke(line, with: .color(color.opacity(zone.role == .guide ? 1 : 0.85)), style: StrokeStyle(lineWidth: zone.role == .guide ? 1 : 1.5, dash: dash))
                if let text = label(for: zone) {
                    // Over the real widget the right edge is the special-button
                    // column, so the label moves to the open left side.
                    drawText(
                        text,
                        at: CGPoint(x: leadingLabels ? 16 : 344, y: y - 7),
                        in: &ctx, size: 9, color: color,
                        anchor: leadingLabels ? .leading : .trailing
                    )
                }
            }
        }
    }

    private func drawRings(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext) {
        for ring in frame.rings {
            let radius: CGFloat = 25
            let rect = CGRect(x: ring.center.x - radius, y: ring.center.y - radius, width: radius * 2, height: radius * 2)
            ctx.stroke(Path(ellipseIn: rect), with: .color(palette.secondaryText.opacity(0.3)), lineWidth: 3.5)
            var arc = Path()
            arc.addArc(
                center: ring.center, radius: radius,
                startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * ring.progress),
                clockwise: false
            )
            ctx.stroke(
                arc,
                with: .color(ring.isComplete ? palette.accentWarning : palette.accentPrimary),
                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
            )
            let text = ring.isComplete
                ? HelpGestureNumberFormat.string(ring.total) + units.suffix(for: .seconds)
                : String(format: "%.2f", ring.elapsed) + units.suffix(for: .seconds)
            drawText(
                text,
                at: CGPoint(x: ring.center.x, y: ring.center.y + radius + 11),
                in: &ctx, size: 10,
                color: ring.isComplete ? palette.accentWarning : palette.primaryText
            )
        }
    }

    private func drawRipples(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext) {
        for ripple in frame.ripples {
            let radius = 16 + 26 * CGFloat(ripple.progress)
            let rect = CGRect(x: ripple.center.x - radius, y: ripple.center.y - radius, width: radius * 2, height: radius * 2)
            ctx.stroke(
                Path(ellipseIn: rect),
                with: .color(palette.accentPrimary.opacity(0.75 * (1 - ripple.progress))),
                lineWidth: 2.5
            )
        }
    }

    private func drawFingers(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext) {
        // On the segment rows the finger sits on the handle it drags, so it is
        // see-through there: the handle and edge stay visible under it.
        var seeThrough = false
        if case .segments = spec.scene { seeThrough = true }
        for finger in frame.fingers {
            let radius: CGFloat = 15
            let rect = CGRect(x: finger.point.x - radius, y: finger.point.y - radius, width: radius * 2, height: radius * 2)
            let halo = rect.insetBy(dx: -5, dy: -5)
            ctx.fill(Path(ellipseIn: halo), with: .color(palette.accentPrimary.opacity(seeThrough ? 0.08 : 0.14)))
            ctx.fill(Path(ellipseIn: rect), with: .color(palette.accentTrackpadTouchFill.opacity(seeThrough ? 0.3 : 1)))
            ctx.stroke(Path(ellipseIn: rect), with: .color(palette.accentPrimary), lineWidth: 2.5)
            drawText(String(finger.slot + 1), at: finger.point, in: &ctx, size: 11, weight: .bold, color: palette.primaryText)
        }
    }

    /// Finger-count badge: how many fingers are down right now (dimmed, with the
    /// gesture's own count, while none is).
    private func drawFingerBadge(
        _ frame: HelpGestureFrame,
        in ctx: inout GraphicsContext,
        center: CGPoint? = nil
    ) {
        let touching = frame.fingers.count
        let shown = touching > 0 ? touching : max(1, spec.maximumFingerCount)
        let center = center ?? CGPoint(x: spec.stage.width - 34, y: spec.stage.height - 18)
        let rect = CGRect(x: center.x - 24, y: center.y - 11, width: 48, height: 22)
        let active = touching > 0
        ctx.fill(
            Path(roundedRect: rect, cornerRadius: 11),
            with: .color(active ? palette.accentPrimary : palette.subtleControlFill)
        )
        drawSymbol(
            "hand.point.up.fill",
            in: symbolRect(center: CGPoint(x: rect.minX + 13, y: center.y), side: 12),
            ctx: &ctx,
            color: active ? palette.accentOnPrimary : palette.secondaryText
        )
        drawText(
            String(shown),
            at: CGPoint(x: rect.maxX - 13, y: center.y),
            in: &ctx, size: 12, weight: .bold,
            color: active ? palette.accentOnPrimary : palette.secondaryText
        )
    }

    // MARK: Slice scene

    private func beanColor(_ state: Int) -> Color {
        switch state {
        case 3: return palette.destructiveAccent
        case 2: return palette.accentWarning
        default: return palette.accentPrimary
        }
    }

    private func drawSlice(
        _ frame: HelpGestureFrame,
        in ctx: inout GraphicsContext,
        target: HelpGestureSliceTarget,
        viaHandle: Bool
    ) {
        let clipRow = Layout.clipRow
        let subtitleRow = Layout.subtitleRow
        ctx.fill(Path(roundedRect: clipRow, cornerRadius: 8), with: .color(palette.panelBackground))
        ctx.fill(Path(roundedRect: subtitleRow, cornerRadius: 8), with: .color(palette.panelBackground))
        drawSymbol("film", in: symbolRect(center: CGPoint(x: clipRow.minX + 14, y: clipRow.midY), side: 12), ctx: &ctx, color: palette.secondaryText)
        drawSymbol("captions.bubble", in: symbolRect(center: CGPoint(x: subtitleRow.minX + 14, y: subtitleRow.midY), side: 12), ctx: &ctx, color: palette.secondaryText)

        let centerX = Layout.centerX
        let split = CGFloat(frame.value(.splitResult))
        let removed = CGFloat(frame.value(.deleteResult))
        let blockLeft: CGFloat = 60
        let blockRight: CGFloat = 300
        func drawBlock(row: CGRect, color: Color, isTarget: Bool) {
            let inset: CGFloat = 5
            let top = row.minY + inset
            let height = row.height - inset * 2
            if !isTarget || split <= 0.001 && removed <= 0.001 {
                let rect = CGRect(x: blockLeft, y: top, width: blockRight - blockLeft, height: height)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(color.opacity(0.32)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 6), with: .color(color.opacity(0.9)), lineWidth: 1)
                return
            }
            let isClip = target == .clip
            // Subtitle: delete empties the piece under the playhead. Clip: merge closes the gap.
            let gap = isClip ? 7 * split * (1 - removed) : 7 * split
            let leftRect = CGRect(x: blockLeft, y: top, width: centerX - gap / 2 - blockLeft, height: height)
            let rightRect = CGRect(x: centerX + gap / 2, y: top, width: blockRight - centerX - gap / 2, height: height)
            let rightOpacity = isClip ? 1 : 1 - removed
            ctx.fill(Path(roundedRect: leftRect, cornerRadius: 6), with: .color(color.opacity(isClip ? 0.32 : 0.32 * (1 - removed))))
            ctx.stroke(Path(roundedRect: leftRect, cornerRadius: 6), with: .color(color.opacity(isClip ? 0.9 : 0.9 * (1 - removed))), lineWidth: 1)
            ctx.fill(Path(roundedRect: rightRect, cornerRadius: 6), with: .color(color.opacity(0.32 * rightOpacity)))
            ctx.stroke(Path(roundedRect: rightRect, cornerRadius: 6), with: .color(color.opacity(0.9 * rightOpacity)), lineWidth: 1)
        }
        drawBlock(row: clipRow, color: palette.clipEmphasisAccent, isTarget: target == .clip)
        drawBlock(row: subtitleRow, color: palette.accentPrimary, isTarget: target == .subtitle)

        if !viaHandle {
            drawSurface(in: &ctx, rect: Layout.sliceSurface)
        }
        drawZones(frame, in: &ctx)

        // Playhead line and bean.
        drawPlayhead(in: &ctx, x: centerX, top: 3, bottom: subtitleRow.maxY + 6, color: palette.accentPrimary.opacity(0.7))
        drawBean(frame, target: target, centerX: centerX, mapY: { $0 }, in: &ctx)
    }

    /// The playhead handle that the slice gestures drag. `mapY` moves its
    /// drawn-scene y onto the real rows.
    private func drawBean(
        _ frame: HelpGestureFrame,
        target: HelpGestureSliceTarget,
        centerX: CGFloat,
        mapY: (CGFloat) -> CGFloat,
        in ctx: inout GraphicsContext
    ) {
        let beanY = mapY(CGFloat(frame.value(.beanY, default: Double(Layout.playheadCenterY))))
        let state = Int(frame.value(.beanState).rounded())
        let color = beanColor(state)
        let beanRect = CGRect(x: centerX - 9, y: beanY - 9, width: 18, height: 18)
        ctx.fill(Path(ellipseIn: beanRect.insetBy(dx: -4, dy: -4)), with: .color(color.opacity(0.22)))
        ctx.fill(Path(ellipseIn: beanRect), with: .color(color))
        ctx.stroke(Path(ellipseIn: beanRect), with: .color(palette.accentOnPrimary.opacity(0.9)), lineWidth: 1.5)
        let badge: String?
        switch state {
        case 2: badge = "scissors"
        case 3: badge = target == .subtitle ? "trash" : "arrow.triangle.merge"
        default: badge = nil
        }
        if let badge {
            drawSymbol(badge, in: symbolRect(center: CGPoint(x: centerX + 24, y: beanY), side: 14), ctx: &ctx, color: color)
        }
    }

    // MARK: Buttons scene

    private func drawButtons(
        _ frame: HelpGestureFrame,
        in ctx: inout GraphicsContext,
        items: [HelpGestureRailItem],
        highlighted: Int,
        result: HelpGestureButtonResult
    ) {
        let zoom = result == .zoom ? frame.value(.zoom, default: 1) : 1
        drawStrip(
            frame, in: &ctx, zoom: zoom,
            result: result,
            bottom: Layout.buttonTimelineBottom
        )
        drawButtonResult(frame, in: &ctx, result: result)
        if result == .zoom {
            drawText(
                "\(Int((zoom * 100).rounded()))%",
                at: CGPoint(x: 318, y: 24), in: &ctx, color: palette.accentPrimary
            )
        }

        let pressed = !frame.fingers.isEmpty
        for (index, item) in items.enumerated() {
            let center = Layout.railItemCenter(index: index, count: items.count)
            let rect = symbolRect(center: center, side: Layout.railItemSide)
            let isTarget = index == highlighted
            let fill = isTarget && pressed ? palette.accentPrimary.opacity(0.30) : palette.subtleControlFill
            ctx.fill(Path(roundedRect: rect, cornerRadius: 12), with: .color(fill))
            ctx.stroke(
                Path(roundedRect: rect, cornerRadius: 12),
                with: .color(isTarget ? palette.accentPrimary : palette.touchWidgetBorder.opacity(0.7)),
                lineWidth: isTarget ? 2 : 1
            )
            let ink = isTarget ? palette.primaryText : palette.secondaryText
            switch item {
            case .symbol(let name):
                var symbol = name
                if name == "play.fill", result == .playback, frame.value(.result) > 0.5 { symbol = "pause.fill" }
                drawSymbol(symbol, in: symbolRect(center: center, side: 22), ctx: &ctx, color: ink)
            case .glyph(let glyph):
                drawText(glyph, at: center, in: &ctx, size: 20, weight: .bold, color: ink)
            }
        }
        if result == .frameStep {
            drawText(
                String(Int(frame.value(.frame, default: 24))),
                at: CGPoint(x: 322, y: 24), in: &ctx, size: 13, color: palette.accentPrimary
            )
        }
    }

    private func drawButtonResult(
        _ frame: HelpGestureFrame,
        in ctx: inout GraphicsContext,
        result: HelpGestureButtonResult
    ) {
        let progress = frame.value(.result)
        let playheadX = CGFloat(frame.value(.playheadX, default: 180))
        let blockTop = Layout.buttonTimelineBottom - 10 - 22
        switch result {
        case .loop:
            guard progress > 0.5 else { return }
            let rect = CGRect(x: 150, y: blockTop - 3, width: 110, height: 22)
            ctx.stroke(
                Path(roundedRect: rect.insetBy(dx: -3, dy: -3), cornerRadius: 8),
                with: .color(palette.accentWarning),
                style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
            )
            drawSymbol("repeat", in: symbolRect(center: CGPoint(x: 322, y: 24), side: 16), ctx: &ctx, color: palette.accentWarning)
        case .split:
            let gap = 7 * CGFloat(progress)
            guard progress > 0 else { return }
            var cut = Path()
            cut.addRect(CGRect(x: playheadX - gap / 2, y: blockTop, width: gap, height: 20))
            ctx.fill(cut, with: .color(palette.panelBackground))
            drawSymbol("scissors", in: symbolRect(center: CGPoint(x: playheadX, y: blockTop - 8), side: 12), ctx: &ctx, color: palette.accentWarning.opacity(progress))
        case .erase:
            if progress > 0.4 {
                drawSymbol("trash", in: symbolRect(center: CGPoint(x: 205, y: 24), side: 14), ctx: &ctx, color: palette.destructiveAccent.opacity(progress))
            }
        case .searchMode, .targetToggle:
            let toggled = progress > 0.5
            let capsule = CGRect(x: 262, y: 16, width: 74, height: 26)
            ctx.fill(Path(roundedRect: capsule, cornerRadius: 13), with: .color(palette.subtleControlFill))
            let left = CGRect(x: capsule.minX + 3, y: capsule.minY + 3, width: 34, height: 20)
            let right = CGRect(x: capsule.minX + 37, y: capsule.minY + 3, width: 34, height: 20)
            ctx.fill(Path(roundedRect: toggled ? right : left, cornerRadius: 10), with: .color(palette.accentPrimary))
            let leftSymbol = result == .targetToggle ? "captions.bubble" : "circle.fill"
            let rightSymbol = result == .targetToggle ? "film" : "circle.lefthalf.filled"
            drawSymbol(leftSymbol, in: symbolRect(center: left.center, side: 12), ctx: &ctx, color: toggled ? palette.secondaryText : palette.accentOnPrimary)
            drawSymbol(rightSymbol, in: symbolRect(center: right.center, side: 12), ctx: &ctx, color: toggled ? palette.accentOnPrimary : palette.secondaryText)
        case .selectRange:
            // The sweep selects the blocks it has passed.
            let reach = CGFloat(24 + 312 * progress)
            for block in Self.standardBlocks where block.0 < reach {
                let rect = CGRect(x: block.0, y: blockTop + 3, width: block.1 - block.0, height: 16)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.accentWarning.opacity(0.35)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(palette.accentWarning), lineWidth: 1.5)
            }
            let popup = frame.value(.popup)
            if popup > 0 {
                let symbols = ["arrow.triangle.merge", "arrow.left.arrow.right", "trash"]
                for (index, symbol) in symbols.enumerated() {
                    let center = CGPoint(x: 150 + CGFloat(index) * 32, y: 88)
                    let chip = symbolRect(center: center, side: 26)
                    ctx.fill(Path(roundedRect: chip, cornerRadius: 8), with: .color(palette.subtleControlFill.opacity(popup)))
                    ctx.stroke(Path(roundedRect: chip, cornerRadius: 8), with: .color(palette.accentPrimary.opacity(popup)), lineWidth: 1)
                    drawSymbol(symbol, in: symbolRect(center: center, side: 14), ctx: &ctx, color: (index == 2 ? palette.destructiveAccent : palette.primaryText).opacity(popup))
                }
            }
        case .spelling:
            let squiggle = Path { path in
                path.move(to: CGPoint(x: 170, y: blockTop + 22))
                for step in 0..<10 {
                    path.addLine(to: CGPoint(x: 170 + CGFloat(step + 1) * 7, y: blockTop + 22 + (step % 2 == 0 ? -2.5 : 2.5)))
                }
            }
            ctx.stroke(squiggle, with: .color(palette.destructiveAccent.opacity(1 - progress)), lineWidth: 1.5)
            if progress > 0.5 {
                drawSymbol("checkmark.circle.fill", in: symbolRect(center: CGPoint(x: 322, y: 24), side: 16), ctx: &ctx, color: palette.accentPrimary)
            }
        case .editText:
            if progress > 0.05 {
                var caret = Path()
                caret.move(to: CGPoint(x: 232, y: blockTop + 2))
                caret.addLine(to: CGPoint(x: 232, y: blockTop + 20))
                let blink = Int(frame.time * 2.4) % 2 == 0 ? 1.0 : 0.25
                ctx.stroke(caret, with: .color(palette.primaryText.opacity(blink * progress)), lineWidth: 2)
                drawSymbol("keyboard", in: symbolRect(center: CGPoint(x: 322, y: 24), side: 20), ctx: &ctx, color: palette.accentPrimary.opacity(progress))
            }
        case .playback, .playheadJump, .zoom, .frameStep:
            break
        }
    }

    // MARK: Segment scene

    private func trackColor(_ track: HelpSegmentTrack) -> Color {
        track == .clip ? palette.clipEmphasisAccent : palette.accentPrimary
    }

    private func drawSegments(_ frame: HelpGestureFrame, scene: HelpSegmentScene, in ctx: inout GraphicsContext) {
        typealias Segment = HelpSegmentStageLayout
        let time = frame.time

        // Ruler.
        var ticks = Path()
        for index in 0...28 {
            let x = Segment.contentMinX + CGFloat(index) * 11.5
            guard x < Segment.clipRow.maxX - 4 else { break }
            ticks.move(to: CGPoint(x: x, y: 18))
            ticks.addLine(to: CGPoint(x: x, y: index % 5 == 0 ? 8 : 13))
        }
        ctx.stroke(ticks, with: .color(palette.secondaryText.opacity(0.45)), lineWidth: 1)

        // Rows.
        for track in [HelpSegmentTrack.clip, .subtitle] {
            let row = Segment.row(track)
            ctx.fill(Path(roundedRect: row, cornerRadius: 8), with: .color(palette.panelBackground))
            drawSymbol(
                track == .clip ? "film" : "captions.bubble",
                in: symbolRect(center: CGPoint(x: row.minX + 13, y: row.midY), side: 12),
                ctx: &ctx, color: palette.secondaryText
            )
        }

        // Blocks: resting ones first, lifted ones on top.
        let ordered = scene.blocks.sorted { $0.lift.value(at: time) < $1.lift.value(at: time) }
        for block in ordered {
            drawSegmentBlock(block, at: time, in: &ctx)
        }

        // Markers.
        for marker in scene.markers {
            let visible = marker.visible.value(at: time)
            guard visible > 0.01 else { continue }
            let row = Segment.row(marker.track)
            let x = CGFloat(marker.x.value(at: time))
            var line = Path()
            line.move(to: CGPoint(x: x, y: row.minY + 2))
            line.addLine(to: CGPoint(x: x, y: row.maxY - 2))
            ctx.stroke(line, with: .color(palette.accentWarning.opacity(visible)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            if let symbol = marker.symbol {
                drawSymbol(symbol, in: symbolRect(center: CGPoint(x: x, y: row.minY - 6), side: 12), ctx: &ctx, color: palette.accentWarning.opacity(visible))
            }
        }

        // Handles.
        for handle in scene.handles {
            let visible = handle.visible.value(at: time)
            guard visible > 0.01 else { continue }
            let row = Segment.row(handle.track)
            let x = CGFloat(handle.x.value(at: time))
            let active = handle.active.value(at: time)
            let color = (active > 0.5 ? palette.accentWarning : palette.primaryText).opacity(visible)
            let symbol: String
            let center: CGPoint
            switch handle.kind {
            case .arrowStart:
                symbol = "arrowtriangle.left.fill"
                center = CGPoint(x: x + 7, y: row.midY)
            case .arrowEnd:
                symbol = "arrowtriangle.right.fill"
                center = CGPoint(x: x - 7, y: row.midY)
            case .diamond:
                symbol = "diamond.fill"
                center = CGPoint(x: x, y: row.midY)
            }
            let side: CGFloat = 12 + 4 * CGFloat(active)
            ctx.fill(Path(ellipseIn: symbolRect(center: center, side: side + 8)), with: .color(palette.panelBackgroundAlt.opacity(0.85 * visible)))
            drawSymbol(symbol, in: symbolRect(center: center, side: side), ctx: &ctx, color: color)
        }

        // Playhead, when the scene moves one.
        if frame.series[.playheadX] != nil {
            drawPlayhead(
                in: &ctx, x: CGFloat(frame.value(.playheadX)),
                top: Segment.clipRow.minY - 4, bottom: Segment.subtitleRow.maxY + 2,
                color: palette.accentPrimary.opacity(0.8)
            )
        }

        if scene.showsWidget {
            drawSurface(in: &ctx, rect: Segment.widgetSurface)
        }
        for panel in scene.panels {
            drawSegmentPanel(panel, at: time, in: &ctx)
        }
        drawZones(frame, in: &ctx)
    }

    private func drawSegmentBlock(
        _ block: HelpSegmentBlock,
        at time: TimeInterval,
        row: CGRect? = nil,
        in ctx: inout GraphicsContext
    ) {
        let opacity = block.opacity.value(at: time)
        guard opacity > 0.01 else { return }
        let row = row ?? HelpSegmentStageLayout.row(block.track)
        let left = CGFloat(block.start.value(at: time))
        let right = CGFloat(block.end.value(at: time))
        guard right - left > 1 else { return }
        let lift = CGFloat(block.lift.value(at: time))
        let rect = CGRect(x: left, y: row.minY + 5 - 6 * lift, width: right - left, height: row.height - 10)
        let path = Path(roundedRect: rect, cornerRadius: 6)
        let selected = block.selected.value(at: time)
        let color = trackColor(block.track)
        if lift > 0.01 {
            ctx.fill(
                Path(roundedRect: rect.offsetBy(dx: 0, dy: 5 * lift), cornerRadius: 6),
                with: .color(palette.overlayScrim.opacity(0.7 * Double(lift) * opacity))
            )
        }
        switch block.style {
        case .solid, .transition:
            let dim = block.style == .transition ? 0.55 : 1
            ctx.fill(path, with: .color(color.opacity((0.30 + 0.18 * selected) * opacity * dim)))
            ctx.stroke(
                path,
                with: .color((selected > 0.5 ? palette.primaryText : color).opacity(0.9 * opacity)),
                lineWidth: 1 + 1.5 * CGFloat(selected)
            )
        case .silence, .ghost:
            ctx.stroke(
                path,
                with: .color((block.style == .ghost ? palette.accentWarning : palette.secondaryText).opacity(0.85 * opacity)),
                style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
            )
        }
        switch block.style {
        case .silence:
            drawSymbol("plus.circle.fill", in: symbolRect(center: CGPoint(x: rect.midX, y: rect.midY), side: 14), ctx: &ctx, color: palette.secondaryText.opacity(opacity))
        case .transition:
            var bowtie = Path()
            bowtie.move(to: CGPoint(x: rect.minX + 3, y: rect.minY + 3))
            bowtie.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.maxY - 3))
            bowtie.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 3))
            bowtie.addLine(to: CGPoint(x: rect.minX + 3, y: rect.maxY - 3))
            bowtie.closeSubpath()
            ctx.stroke(bowtie, with: .color(palette.primaryText.opacity(0.8 * opacity)), lineWidth: 1.2)
        case .solid:
            if block.track == .subtitle {
                let width = max(0, (rect.width - 14) * CGFloat(block.text.value(at: time)))
                var line = Path()
                line.move(to: CGPoint(x: rect.minX + 7, y: rect.midY))
                line.addLine(to: CGPoint(x: rect.minX + 7 + width, y: rect.midY))
                ctx.stroke(line, with: .color(palette.primaryText.opacity(0.55 * opacity)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                let caret = block.caret.value(at: time)
                if caret > 0.01 {
                    let blink = Int(time * 2.4) % 2 == 0 ? 1.0 : 0.3
                    var bar = Path()
                    bar.move(to: CGPoint(x: rect.minX + 10 + width, y: rect.minY + 4))
                    bar.addLine(to: CGPoint(x: rect.minX + 10 + width, y: rect.maxY - 4))
                    ctx.stroke(bar, with: .color(palette.accentWarning.opacity(blink * caret * opacity)), lineWidth: 2)
                }
            }
            if let label = block.label {
                drawText(label, at: CGPoint(x: rect.midX, y: rect.midY), in: &ctx, size: 11, weight: .bold, color: palette.primaryText.opacity(opacity))
            }
        case .ghost:
            break
        }
    }

    /// The pieces of a segment scene that the real subtitle and clip rows
    /// cannot show: silent gaps, drag ghosts, transitions, markers, handles
    /// and popups. The solid blocks are the real rows.
    private func drawSegmentOverlay(
        _ frame: HelpGestureFrame,
        scene: HelpSegmentScene,
        geometry: HelpRealStageGeometry,
        in ctx: inout GraphicsContext
    ) {
        let time = frame.time
        for block in scene.blocks where block.style != .solid {
            drawSegmentBlock(block, at: time, row: geometry.rowRect(block.track), in: &ctx)
        }
        for marker in scene.markers {
            let visible = marker.visible.value(at: time)
            guard visible > 0.01 else { continue }
            let row = geometry.rowRect(marker.track)
            let x = CGFloat(marker.x.value(at: time))
            var line = Path()
            line.move(to: CGPoint(x: x, y: row.minY + 2))
            line.addLine(to: CGPoint(x: x, y: row.maxY - 2))
            ctx.stroke(line, with: .color(palette.accentWarning.opacity(visible)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            if let symbol = marker.symbol {
                drawSymbol(symbol, in: symbolRect(center: CGPoint(x: x, y: row.minY - 6), side: 12), ctx: &ctx, color: palette.accentWarning.opacity(visible))
            }
        }
        for handle in scene.handles {
            let visible = handle.visible.value(at: time)
            guard visible > 0.01 else { continue }
            let row = geometry.rowRect(handle.track)
            let x = CGFloat(handle.x.value(at: time))
            let active = handle.active.value(at: time)
            let color = (active > 0.5 ? palette.accentWarning : palette.primaryText).opacity(visible)
            let symbol: String
            let center: CGPoint
            switch handle.kind {
            case .arrowStart:
                symbol = "arrowtriangle.left.fill"
                center = CGPoint(x: x + 7, y: row.midY)
            case .arrowEnd:
                symbol = "arrowtriangle.right.fill"
                center = CGPoint(x: x - 7, y: row.midY)
            case .diamond:
                symbol = "diamond.fill"
                center = CGPoint(x: x, y: row.midY)
            }
            let side: CGFloat = 12 + 4 * CGFloat(active)
            ctx.fill(Path(ellipseIn: symbolRect(center: center, side: side + 8)), with: .color(palette.panelBackgroundAlt.opacity(0.85 * visible)))
            drawSymbol(symbol, in: symbolRect(center: center, side: side), ctx: &ctx, color: color)
        }
        for panel in scene.panels {
            drawSegmentPanel(panel, at: time, in: &ctx)
        }
    }

    private func drawSegmentPanel(_ panel: HelpSegmentPanel, at time: TimeInterval, in ctx: inout GraphicsContext) {
        let visible = panel.visible.value(at: time)
        guard visible > 0.01 else { return }
        if panel.hasChrome {
            let path = Path(roundedRect: panel.frame, cornerRadius: 10)
            ctx.fill(path, with: .color(palette.panelBackgroundAlt.opacity(0.97 * visible)))
            ctx.stroke(path, with: .color(palette.accentPrimary.opacity(0.7 * visible)), lineWidth: 1.2)
        }
        for item in panel.items {
            let x = item.x.map { CGFloat($0.value(at: time)) } ?? item.center.x
            let center = CGPoint(x: x, y: item.center.y)
            let highlighted = item.highlighted.value(at: time)
            let ink = (item.isDestructive ? palette.destructiveAccent : palette.primaryText).opacity(visible)
            switch item.kind {
            case .symbol, .glyph:
                let chip = symbolRect(center: center, side: 28)
                ctx.fill(
                    Path(roundedRect: chip, cornerRadius: 8),
                    with: .color((highlighted > 0.5 ? palette.accentPrimary.opacity(0.35) : palette.subtleControlFill).opacity(visible))
                )
                ctx.stroke(
                    Path(roundedRect: chip, cornerRadius: 8),
                    with: .color((highlighted > 0.5 ? palette.accentPrimary : palette.touchWidgetBorder.opacity(0.7)).opacity(visible)),
                    lineWidth: highlighted > 0.5 ? 2 : 1
                )
                if case .symbol(let name) = item.kind {
                    drawSymbol(name, in: symbolRect(center: center, side: 15), ctx: &ctx, color: ink)
                } else if case .glyph(let glyph) = item.kind {
                    drawText(glyph, at: center, in: &ctx, size: 12, weight: .bold, color: ink)
                }
            case .toggle:
                let on = item.value.value(at: time)
                let track = CGRect(x: center.x - 15, y: center.y - 9, width: 30, height: 18)
                ctx.fill(
                    Path(roundedRect: track, cornerRadius: 9),
                    with: .color((on > 0.5 ? palette.accentPrimary : palette.subtleControlFill).opacity(visible))
                )
                ctx.stroke(
                    Path(roundedRect: track, cornerRadius: 9),
                    with: .color((on > 0.5 ? palette.accentPrimary : palette.secondaryText).opacity(0.8 * visible)),
                    lineWidth: 1.2
                )
                let knobX = track.minX + 9 + 12 * CGFloat(on)
                ctx.fill(Path(ellipseIn: symbolRect(center: CGPoint(x: knobX, y: center.y), side: 14)), with: .color(palette.primaryText.opacity(visible)))
            case .number:
                drawText(
                    String(Int(item.value.value(at: time).rounded())),
                    at: center, in: &ctx, size: 12,
                    color: (highlighted > 0.5 ? palette.accentWarning : palette.primaryText).opacity(visible)
                )
            }
        }
    }

    // MARK: Move-menu scene

    /// Slot lines, their numbers and the highlighted target slot.
    private func drawMoveMenuGuides(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext, leadingLabels: Bool = false) {
        drawZones(frame, in: &ctx, leadingLabels: leadingLabels)
        let ys = Layout.moveMenuSlotYs
        let slot = Int(frame.value(.slot).rounded())
        if slot >= 1, slot <= ys.count {
            var highlight = Path()
            highlight.move(to: CGPoint(x: 14, y: ys[slot - 1]))
            highlight.addLine(to: CGPoint(x: 346, y: ys[slot - 1]))
            ctx.stroke(highlight, with: .color(palette.accentPrimary), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        for (index, y) in ys.enumerated() {
            drawText(String(index + 1), at: CGPoint(x: 24, y: y - 9), in: &ctx, size: 10, color: palette.secondaryText)
        }
    }

    private func drawMoveMenu(_ frame: HelpGestureFrame, in ctx: inout GraphicsContext) {
        drawMoveMenuGuides(frame, in: &ctx)
        let ys = Layout.moveMenuSlotYs
        let railY = CGFloat(frame.value(.railY, default: Double(ys[2])))
        let pressed = !frame.fingers.isEmpty
        let symbols = ["chevron.left.2", "play.fill", "chevron.right.2"]
        for (index, symbol) in symbols.enumerated() {
            let center = Layout.railItemCenter(index: index, count: 3, centerY: railY)
            let rect = symbolRect(center: center, side: Layout.railItemSide)
            let isTarget = index == 0
            ctx.fill(
                Path(roundedRect: rect, cornerRadius: 12),
                with: .color(isTarget && pressed ? palette.accentPrimary.opacity(0.30) : palette.subtleControlFill)
            )
            ctx.stroke(
                Path(roundedRect: rect, cornerRadius: 12),
                with: .color(isTarget ? palette.accentPrimary : palette.touchWidgetBorder.opacity(0.7)),
                lineWidth: isTarget ? 2 : 1
            )
            drawSymbol(symbol, in: symbolRect(center: center, side: 22), ctx: &ctx, color: isTarget ? palette.primaryText : palette.secondaryText)
        }
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}

extension HelpGestureFrame {
    /// The same frame with every finger, ring, ripple and circle zone moved.
    /// Horizontal guide lines keep their stage y through the same mapping.
    func mapped(_ transform: (CGPoint) -> CGPoint) -> HelpGestureFrame {
        HelpGestureFrame(
            time: time,
            phaseIndex: phaseIndex,
            fingers: fingers.map { Finger(slot: $0.slot, point: transform($0.point), age: $0.age) },
            rings: rings.map { Ring(center: transform($0.center), progress: $0.progress, elapsed: $0.elapsed, total: $0.total) },
            ripples: ripples.map { Ripple(center: transform($0.center), progress: $0.progress, fingerCount: $0.fingerCount) },
            zones: zones.map { zone in
                switch zone.shape {
                case .circle(let center, let radius):
                    return HelpGestureZone(
                        .circle(center: transform(center), radius: radius), role: zone.role,
                        from: zone.from, to: zone.to,
                        labelValue: zone.labelValue, labelUnit: zone.labelUnit,
                        labelIsRelative: zone.labelIsRelative
                    )
                case .horizontalLine(let y):
                    return HelpGestureZone(
                        .horizontalLine(y: transform(CGPoint(x: 0, y: y)).y), role: zone.role,
                        from: zone.from, to: zone.to,
                        labelValue: zone.labelValue, labelUnit: zone.labelUnit,
                        labelIsRelative: zone.labelIsRelative
                    )
                }
            },
            series: series
        )
    }
}
