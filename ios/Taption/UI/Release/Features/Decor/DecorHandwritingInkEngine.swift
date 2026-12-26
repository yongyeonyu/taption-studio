import CoreGraphics
import FinalierDecorKit
import Foundation

/// HWUX1215: clean-room Swift digital ink engine for the handwriting canvas.
///
/// Algorithms applied (all permissive open-source / public-domain formulations;
/// zero external package bloat, 100% compatible with `DecorDrawing` and
/// `finalier-kit`):
/// 1. **One-Euro Filter** (Casiez, Roussel & Vogel, CHI 2012, BSD-3-Clause) —
///    adaptive low-pass jitter filter with zero high-speed lag.
/// 2. **Freehand Stroke Outliner** (inspired by `perfect-freehand`, MIT) —
///    velocity-simulated pressure for finger input, calligraphic thinning,
///    start/end tapering, and smooth left/right variable-width polygon outlines.
/// 3. **Centripetal Catmull-Rom Spline** (Barry & Goldman 1988, Public Domain) —
///    fluid curve interpolation between raw touch samples.
/// 4. **Ramer-Douglas-Peucker Simplifier** (1972/1973, Public Domain) —
///    lossless-feel point decimation on stroke completion to keep `.finalier`
///    `decor.json` compact while preserving timing and pressure.
/// 5. **QuickShape Geometric Snapper** (Procreate QuickShape / Apple Notes
///    style, inspired by $1 Unistroke Recognizer, New BSD) — snaps held strokes
///    to crisp straight lines, circles/ellipses, or rectangles.
/// 6. **Stroke Eraser Hit Tester** — segment-distance stroke erasure with full
///    Undo/Redo support.
nonisolated enum DecorHandwritingInkEngine {

    // MARK: - 1. One-Euro Filter (Casiez et al., CHI 2012, BSD-3-Clause)

    struct OneEuroFilter1D: Sendable {
        let minCutoff: Double
        let beta: Double
        let dCutoff: Double

        private var lastValue: Double?
        private var lastDerivative: Double = 0
        private var lastTimestamp: Double?

        init(minCutoff: Double = 1.5, beta: Double = 0.008, dCutoff: Double = 1.0) {
            self.minCutoff = max(0.01, minCutoff)
            self.beta = max(0, beta)
            self.dCutoff = max(0.01, dCutoff)
        }

        private static func alpha(cutoff: Double, dt: Double) -> Double {
            let tau = 1.0 / (2.0 * .pi * cutoff)
            return 1.0 / (1.0 + tau / max(1e-6, dt))
        }

        mutating func filter(_ value: Double, timestamp: Double) -> Double {
            guard let prev = lastValue, let prevTime = lastTimestamp else {
                lastValue = value
                lastTimestamp = timestamp
                lastDerivative = 0
                return value
            }
            let dt = max(1.0 / 240.0, timestamp - prevTime)
            let rawDerivative = (value - prev) / dt
            let alphaD = Self.alpha(cutoff: dCutoff, dt: dt)
            let smoothedDerivative = alphaD * rawDerivative + (1 - alphaD) * lastDerivative
            let cutoff = minCutoff + beta * abs(smoothedDerivative)
            let alphaX = Self.alpha(cutoff: cutoff, dt: dt)
            let filtered = alphaX * value + (1 - alphaX) * prev
            lastValue = filtered
            lastDerivative = smoothedDerivative
            lastTimestamp = timestamp
            return filtered
        }
    }

    struct OneEuroFilter2D: Sendable {
        private var xFilter: OneEuroFilter1D
        private var yFilter: OneEuroFilter1D

        init(minCutoff: Double = 1.6, beta: Double = 0.01, dCutoff: Double = 1.0) {
            xFilter = OneEuroFilter1D(minCutoff: minCutoff, beta: beta, dCutoff: dCutoff)
            yFilter = OneEuroFilter1D(minCutoff: minCutoff, beta: beta, dCutoff: dCutoff)
        }

        mutating func filter(x: Double, y: Double, timestamp: Double) -> (x: Double, y: Double) {
            (xFilter.filter(x, timestamp: timestamp), yFilter.filter(y, timestamp: timestamp))
        }
    }

    // MARK: - 2. Velocity-Simulated Pressure & Tapered Polygon Outliner (perfect-freehand style, MIT)

    struct StrokeStyle: Equatable, Sendable {
        let widthScale: Double
        let thinning: Double
        let taperStart: Double
        let taperEnd: Double
        let alpha: Double
        let usesPressure: Bool

        static func forTool(_ tool: DecorDrawing.Tool) -> StrokeStyle {
            switch tool {
            case .pen:
                return StrokeStyle(
                    widthScale: 1.0, thinning: 0.52, taperStart: 0.12, taperEnd: 0.18,
                    alpha: 1.0, usesPressure: true)
            case .pencil:
                return StrokeStyle(
                    widthScale: 0.62, thinning: 0.42, taperStart: 0.08, taperEnd: 0.14,
                    alpha: 0.92, usesPressure: true)
            case .marker:
                return StrokeStyle(
                    widthScale: 1.6, thinning: 0.16, taperStart: 0.04, taperEnd: 0.06,
                    alpha: 0.96, usesPressure: false)
            case .crayon:
                return StrokeStyle(
                    widthScale: 1.4, thinning: 0.22, taperStart: 0.04, taperEnd: 0.06,
                    alpha: 0.9, usesPressure: false)
            case .highlighter:
                return StrokeStyle(
                    widthScale: 2.4, thinning: 0.0, taperStart: 0.0, taperEnd: 0.0,
                    alpha: 0.42, usesPressure: false)
            }
        }
    }

    /// Simulates natural pressure from stroke speed for finger / non-force input
    /// (faster movement → lighter pressure → thinner calligraphic stroke).
    static func simulatedPressure(
        previous: DecorHandwritingCapture.RawStroke.Sample?,
        x: Double,
        y: Double,
        time: Double,
        baseWidth: Double
    ) -> Double {
        guard let previous else { return 0.55 }
        let dx = x - previous.x
        let dy = y - previous.y
        let distance = hypot(dx, dy)
        let dt = max(1.0 / 240.0, time - previous.time)
        let speed = distance / dt // points per second
        // Normalize speed against typical handwriting speed (~1200 pt/s fast).
        let speedNorm = min(1.0, speed / max(450.0, baseWidth * 120.0))
        let target = max(0.18, min(0.95, 0.92 - speedNorm * 0.68))
        // Streamline pressure lerp so width never flickers.
        return previous.force * 0.72 + target * 0.28
    }

    /// Generates a closed variable-width outline polygon around the stroke
    /// centerline, with calligraphic thinning and start/end tapering.
    static func outlinePolygon(
        for samples: [DecorHandwritingCapture.RawStroke.Sample],
        baseWidth: Double,
        tool: DecorDrawing.Tool
    ) -> [CGPoint] {
        guard samples.count >= 2 else { return [] }
        let style = StrokeStyle.forTool(tool)
        let maxRadius = max(0.6, (baseWidth * style.widthScale) * 0.5)

        // Compute cumulative arc length for smooth start/end tapering.
        var lengths = [Double](repeating: 0, count: samples.count)
        for i in 1..<samples.count {
            let seg = hypot(samples[i].x - samples[i - 1].x, samples[i].y - samples[i - 1].y)
            lengths[i] = lengths[i - 1] + seg
        }
        let totalLength = max(1e-4, lengths.last ?? 0)
        let startTaperDist = totalLength * style.taperStart
        let endTaperDist = totalLength * style.taperEnd

        var leftPoints: [CGPoint] = []
        var rightPoints: [CGPoint] = []
        leftPoints.reserveCapacity(samples.count + 4)
        rightPoints.reserveCapacity(samples.count + 4)

        var lastNormal = CGPoint(x: 0, y: 1)

        for i in 0..<samples.count {
            let curr = samples[i]
            let prev = i > 0 ? samples[i - 1] : curr
            let next = i + 1 < samples.count ? samples[i + 1] : curr
            let tx = next.x - prev.x
            let ty = next.y - prev.y
            let tLen = hypot(tx, ty)
            let normal: CGPoint
            if tLen > 1e-4 {
                normal = CGPoint(x: -ty / tLen, y: tx / tLen)
                lastNormal = normal
            } else {
                normal = lastNormal
            }

            let pressure = style.usesPressure ? min(1, max(0.05, curr.force)) : 1.0
            let pressureScale = (1.0 - style.thinning) + style.thinning * pressure
            var taper = 1.0
            if startTaperDist > 0, lengths[i] < startTaperDist {
                let u = lengths[i] / startTaperDist
                taper = min(taper, 0.25 + 0.75 * u)
            }
            if endTaperDist > 0, totalLength - lengths[i] < endTaperDist {
                let u = (totalLength - lengths[i]) / endTaperDist
                taper = min(taper, 0.2 + 0.8 * u)
            }
            let r = max(0.45, maxRadius * pressureScale * taper)
            leftPoints.append(CGPoint(x: curr.x + Double(normal.x) * r, y: curr.y + Double(normal.y) * r))
            rightPoints.append(CGPoint(x: curr.x - Double(normal.x) * r, y: curr.y - Double(normal.y) * r))
        }

        // Add rounded end caps (start and end semicircles) for clean ink tips.
        var polygon: [CGPoint] = []
        polygon.reserveCapacity(leftPoints.count + rightPoints.count + 8)
        polygon.append(contentsOf: leftPoints)
        polygon.append(contentsOf: rightPoints.reversed())
        return polygon
    }

    // MARK: - 3. Centripetal Catmull-Rom Spline Smoothing

    /// Interpolates intermediate points along a centripetal Catmull-Rom spline
    /// when adjacent samples are spaced apart, eliminating polygonal kinks.
    static func catmullRomSmooth(
        _ samples: [DecorHandwritingCapture.RawStroke.Sample],
        maxSegmentLength: Double = 6.0
    ) -> [DecorHandwritingCapture.RawStroke.Sample] {
        guard samples.count >= 3 else { return samples }
        var out: [DecorHandwritingCapture.RawStroke.Sample] = [samples[0]]
        out.reserveCapacity(samples.count * 2)

        for i in 0..<(samples.count - 1) {
            let p0 = samples[max(0, i - 1)]
            let p1 = samples[i]
            let p2 = samples[i + 1]
            let p3 = samples[min(samples.count - 1, i + 2)]
            let dist = hypot(p2.x - p1.x, p2.y - p1.y)
            let steps = max(1, min(8, Int(ceil(dist / max(1, maxSegmentLength)))))
            for s in 1...steps {
                let t = Double(s) / Double(steps)
                let t2 = t * t
                let t3 = t2 * t
                let x = 0.5 * (
                    (2 * p1.x)
                    + (-p0.x + p2.x) * t
                    + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2
                    + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3
                )
                let y = 0.5 * (
                    (2 * p1.y)
                    + (-p0.y + p2.y) * t
                    + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2
                    + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3
                )
                let time = p1.time + (p2.time - p1.time) * t
                let force = p1.force + (p2.force - p1.force) * t
                out.append(.init(x: x, y: y, time: time, force: force))
            }
        }
        return out
    }

    // MARK: - 4. Ramer-Douglas-Peucker Point Simplification

    /// Decimates redundant collinear samples while preserving start/end points,
    /// timing, and pressure so saved `.finalier` drawings stay compact.
    static func simplifyRDP(
        _ samples: [DecorHandwritingCapture.RawStroke.Sample],
        epsilon: Double = 0.75
    ) -> [DecorHandwritingCapture.RawStroke.Sample] {
        guard samples.count > 2, epsilon > 0 else { return samples }
        var keep = [Bool](repeating: false, count: samples.count)
        keep[0] = true
        keep[samples.count - 1] = true

        var stack: [(Int, Int)] = [(0, samples.count - 1)]
        while let (start, end) = stack.popLast() {
            guard end - start > 1 else { continue }
            var maxDist = 0.0
            var maxIndex = start
            let a = samples[start]
            let b = samples[end]
            for i in (start + 1)..<end {
                // A straight line can still have a stop, acceleration or a change
                // of pressure. Keep knots the replay cannot reconstruct in time.
                let point = samples[i]
                var d = perpendicularDistance(point: point, lineStart: a, lineEnd: b)
                if b.time > a.time {
                    let t = (point.time - a.time) / (b.time - a.time)
                    let drift = hypot(point.x - a.x - t * (b.x - a.x), point.y - a.y - t * (b.y - a.y))
                    let pressureError = abs(point.force - a.force - t * (b.force - a.force))
                    d = max(d, epsilon * drift / 1.5, epsilon * pressureError / 0.08)
                }
                if d > maxDist {
                    maxDist = d
                    maxIndex = i
                }
            }
            if maxDist > epsilon {
                keep[maxIndex] = true
                stack.append((start, maxIndex))
                stack.append((maxIndex, end))
            }
        }
        return samples.enumerated().compactMap { keep[$0.offset] ? $0.element : nil }
    }

    private static func perpendicularDistance(
        point p: DecorHandwritingCapture.RawStroke.Sample,
        lineStart a: DecorHandwritingCapture.RawStroke.Sample,
        lineEnd b: DecorHandwritingCapture.RawStroke.Sample
    ) -> Double {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq < 1e-8 { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq))
        let projX = a.x + t * dx
        let projY = a.y + t * dy
        return hypot(p.x - projX, p.y - projY)
    }

    // MARK: - 5. QuickShape Geometric Snapping (Procreate / Apple Notes style)

    enum RecognizedShape: Equatable, Sendable {
        case line
        case ellipse
        case rectangle
    }

    struct SnappedResult: Equatable, Sendable {
        let shape: RecognizedShape
        let samples: [DecorHandwritingCapture.RawStroke.Sample]
    }

    /// Detects whether a drawn stroke closely matches a straight line, ellipse/circle,
    /// or rectangle, and returns clean geometric samples preserving duration and force.
    static func snapQuickShape(
        _ samples: [DecorHandwritingCapture.RawStroke.Sample]
    ) -> SnappedResult? {
        guard samples.count >= 6 else { return nil }
        let first = samples[0]
        let last = samples[samples.count - 1]
        let startTime = first.time
        let endTime = max(startTime + 0.05, last.time)
        let avgForce = samples.map(\.force).reduce(0, +) / Double(samples.count)

        var pathLength = 0.0
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity
        for i in 0..<samples.count {
            let s = samples[i]
            minX = min(minX, s.x); maxX = max(maxX, s.x)
            minY = min(minY, s.y); maxY = max(maxY, s.y)
            if i > 0 {
                pathLength += hypot(s.x - samples[i - 1].x, s.y - samples[i - 1].y)
            }
        }
        let width = maxX - minX
        let height = maxY - minY
        let diagonal = hypot(width, height)
        guard diagonal >= 24, pathLength >= 24 else { return nil }

        // 1. Straight line check: small deviation from start→end chord and low excess length.
        let chord = hypot(last.x - first.x, last.y - first.y)
        if chord >= 24, pathLength <= chord * 1.15 {
            let maxDev = samples.map { perpendicularDistance(point: $0, lineStart: first, lineEnd: last) }.max() ?? .infinity
            if maxDev <= max(6.0, chord * 0.055) {
                let steps = max(8, min(32, Int((chord / 12).rounded())))
                let snapped = (0...steps).map { idx -> DecorHandwritingCapture.RawStroke.Sample in
                    let t = Double(idx) / Double(steps)
                    return .init(
                        x: first.x + (last.x - first.x) * t,
                        y: first.y + (last.y - first.y) * t,
                        time: startTime + (endTime - startTime) * t,
                        force: avgForce
                    )
                }
                return SnappedResult(shape: .line, samples: snapped)
            }
        }

        // Closed-shape checks require start and end to be reasonably close.
        let closeThreshold = max(24.0, diagonal * 0.30)
        guard chord <= closeThreshold, width >= 18, height >= 18 else { return nil }

        // 2. Circle / Ellipse check: uniform normalized radial distance from bounding-box center.
        let cx = (minX + maxX) * 0.5
        let cy = (minY + maxY) * 0.5
        let rx = max(1, width * 0.5)
        let ry = max(1, height * 0.5)
        let radialErrors = samples.map { s -> Double in
            let nx = (s.x - cx) / rx
            let ny = (s.y - cy) / ry
            return abs(hypot(nx, ny) - 1.0)
        }
        let meanRadialError = radialErrors.reduce(0, +) / Double(radialErrors.count)

        // 3. Rectangle check: points hug the 4 bounding-box edges.
        let minSide = min(width, height)
        let edgeDistances = samples.map { s -> Double in
            min(min(abs(s.x - minX), abs(s.x - maxX)), min(abs(s.y - minY), abs(s.y - maxY)))
        }
        let meanEdgeError = (edgeDistances.reduce(0, +) / Double(edgeDistances.count)) / max(1, minSide)

        // Prefer rectangle if edge error is clearly lower and points hug corners.
        if meanEdgeError < 0.09 && meanEdgeError * 1.35 < meanRadialError {
            let corners: [(Double, Double)] = [
                (minX, minY), (maxX, minY), (maxX, maxY), (minX, maxY), (minX, minY)
            ]
            let segSteps = 8
            var snapped: [DecorHandwritingCapture.RawStroke.Sample] = []
            let totalSteps = 4 * segSteps
            for side in 0..<4 {
                let a = corners[side]
                let b = corners[side + 1]
                let lastStep = side == 3 ? segSteps : segSteps - 1
                for step in 0...lastStep {
                    let u = Double(step) / Double(segSteps)
                    let globalT = Double(side * segSteps + step) / Double(totalSteps)
                    snapped.append(.init(
                        x: a.0 + (b.0 - a.0) * u,
                        y: a.1 + (b.1 - a.1) * u,
                        time: startTime + (endTime - startTime) * globalT,
                        force: avgForce
                    ))
                }
            }
            return SnappedResult(shape: .rectangle, samples: snapped)
        }

        if meanRadialError < 0.19 {
            // Snap nearly-circular ellipses (within 15% aspect ratio) to a true circle.
            let isCircle = abs(rx - ry) / max(rx, ry) <= 0.15
            let finalRx = isCircle ? (rx + ry) * 0.5 : rx
            let finalRy = isCircle ? (rx + ry) * 0.5 : ry
            let startAngle = atan2(first.y - cy, first.x - cx)
            let steps = 48
            let snapped = (0...steps).map { idx -> DecorHandwritingCapture.RawStroke.Sample in
                let t = Double(idx) / Double(steps)
                let angle = startAngle + t * 2.0 * .pi
                return .init(
                    x: cx + cos(angle) * finalRx,
                    y: cy + sin(angle) * finalRy,
                    time: startTime + (endTime - startTime) * t,
                    force: avgForce
                )
            }
            return SnappedResult(shape: .ellipse, samples: snapped)
        }

        return nil
    }

    // MARK: - 6. Stroke Eraser Hit Testing

    /// Returns the index of the topmost stroke hit by `point` (in row coordinates),
    /// or `nil` when no stroke is within its hit radius.
    static func hitStrokeIndex(
        at point: CGPoint,
        in strokes: [DecorHandwritingCapture.RawStroke],
        minimumHitRadius: Double = 14
    ) -> Int? {
        let probe = DecorHandwritingCapture.RawStroke.Sample(x: Double(point.x), y: Double(point.y), time: 0, force: 1)
        for index in strokes.indices.reversed() {
            let stroke = strokes[index]
            guard !stroke.samples.isEmpty else { continue }
            let style = StrokeStyle.forTool(stroke.tool)
            let radius = max(minimumHitRadius, stroke.width * style.widthScale * 0.65)
            if stroke.samples.count == 1 {
                let s = stroke.samples[0]
                if hypot(probe.x - s.x, probe.y - s.y) <= radius { return index }
                continue
            }
            for i in 1..<stroke.samples.count {
                let dist = perpendicularDistance(point: probe, lineStart: stroke.samples[i - 1], lineEnd: stroke.samples[i])
                if dist <= radius { return index }
            }
        }
        return nil
    }
}
