import CoreGraphics
import FinalierDecorKit
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// HWUX1215: behavior tests for the open-source digital ink engine algorithms
/// (One-Euro Filter, perfect-freehand velocity pressure & tapered outline,
/// Catmull-Rom spline, Ramer-Douglas-Peucker simplification, QuickShape
/// snapping, stroke eraser) and nearly full-screen canvas layout.
@MainActor
struct DecorHandwritingInkEngineTests {
    private typealias Engine = DecorHandwritingInkEngine
    private typealias Sample = DecorHandwritingCapture.RawStroke.Sample

    @Test func oneEuroFilterRemovesLowSpeedJitterWithoutLaggingFastMotion() {
        var filter = Engine.OneEuroFilter2D()
        var jitterOutputs: [Double] = []
        for i in 0..<20 {
            let jitter = (i % 2 == 0) ? 3.0 : -3.0
            let out = filter.filter(x: 100 + jitter, y: 50, timestamp: Double(i) * (1.0 / 60.0))
            if i >= 6 { jitterOutputs.append(out.x) }
        }
        let maxJitterDeviation = jitterOutputs.map { abs($0 - 100) }.max() ?? .infinity
        #expect(maxJitterDeviation < 2.2)

        // Fast sweep should track closely without heavy lag.
        var fastFilter = Engine.OneEuroFilter2D()
        var lastX = 0.0
        for i in 0..<15 {
            let target = Double(i) * 40.0
            lastX = fastFilter.filter(x: target, y: 0, timestamp: Double(i) * (1.0 / 60.0)).x
        }
        #expect(abs(lastX - 560.0) < 35.0)
    }

    @Test func velocitySimulatedPressureThinsFasterStrokes() {
        let start = Sample(x: 0, y: 0, time: 0, force: 0.6)
        let slowForce = Engine.simulatedPressure(previous: start, x: 2, y: 0, time: 0.05, baseWidth: 6)
        let fastForce = Engine.simulatedPressure(previous: start, x: 80, y: 0, time: 0.05, baseWidth: 6)
        #expect(slowForce > fastForce)
    }

    @Test func outlinePolygonBuildsClosedTaperedVariableWidthShape() {
        let samples = (0...20).map { i in
            Sample(x: Double(i) * 10, y: 50, time: Double(i) * 0.01, force: 0.85)
        }
        let penOutline = Engine.outlinePolygon(for: samples, baseWidth: 12, tool: .pen)
        #expect(penOutline.count == samples.count * 2)
        // Mid-stroke width should be wider than tapered start/end width.
        let startWidth = abs(penOutline[0].y - penOutline[penOutline.count - 1].y)
        let midIdx = samples.count / 2
        let midWidth = abs(penOutline[midIdx].y - penOutline[penOutline.count - 1 - midIdx].y)
        #expect(midWidth > startWidth * 1.5)

        // Highlighter keeps uniform width (no tapering).
        let hlOutline = Engine.outlinePolygon(for: samples, baseWidth: 12, tool: .highlighter)
        let hlStart = abs(hlOutline[0].y - hlOutline[hlOutline.count - 1].y)
        let hlMid = abs(hlOutline[midIdx].y - hlOutline[hlOutline.count - 1 - midIdx].y)
        #expect(abs(hlStart - hlMid) < 0.01)
    }

    @Test func catmullRomSmootherInterpolatesBetweenSparsePoints() {
        let sparse = [
            Sample(x: 0, y: 0, time: 0, force: 0.5),
            Sample(x: 30, y: 20, time: 0.1, force: 0.7),
            Sample(x: 60, y: 0, time: 0.2, force: 0.5),
        ]
        let smooth = Engine.catmullRomSmooth(sparse, maxSegmentLength: 5)
        #expect(smooth.count > sparse.count * 3)
        // Timestamps remain monotonically non-decreasing.
        for i in 1..<smooth.count {
            #expect(smooth[i].time >= smooth[i - 1].time)
        }
    }

    @Test func rdpSimplifierDropsCollinearPointsAndKeepsCorners() {
        var samples: [Sample] = []
        // Horizontal leg (20 collinear points) + sharp 90° corner + vertical leg (20 collinear points).
        for i in 0...20 {
            samples.append(Sample(x: Double(i) * 5, y: 0, time: Double(i) * 0.01, force: 0.8))
        }
        for i in 1...20 {
            samples.append(Sample(x: 100, y: Double(i) * 5, time: 0.2 + Double(i) * 0.01, force: 0.8))
        }
        let simplified = Engine.simplifyRDP(samples, epsilon: 0.75)
        #expect(simplified.count == 3)
        #expect(simplified[0].x == 0 && simplified[0].y == 0)
        #expect(simplified[1].x == 100 && simplified[1].y == 0)
        #expect(simplified[2].x == 100 && simplified[2].y == 100)
    }

    @Test func straightInkKeepsTimingAndPressureChanges() {
        let samples = [
            Sample(x: 0, y: 0, time: 0, force: 0.3),
            Sample(x: 10, y: 0, time: 0.1, force: 0.3),
            Sample(x: 10, y: 0, time: 0.5, force: 0.3),
            Sample(x: 20, y: 0, time: 0.6, force: 0.95),
            Sample(x: 30, y: 0, time: 0.7, force: 0.3)
        ]
        #expect(Engine.simplifyRDP(samples) == samples)
    }

    @Test func quickShapeSnapperRecognizesLineCircleAndRectangleAndRejectsScribble() throws {
        // 1. Straight line with slight hand wobble.
        let lineSamples = (0...16).map { i in
            Sample(
                x: Double(i) * 12,
                y: 50 + (i % 2 == 0 ? 1.5 : -1.5),
                time: Double(i) * 0.02,
                force: 0.7
            )
        }
        let lineSnap = try #require(Engine.snapQuickShape(lineSamples))
        #expect(lineSnap.shape == .line)
        #expect(lineSnap.samples.first?.x == lineSamples.first?.x)
        #expect(lineSnap.samples.last?.x == lineSamples.last?.x)

        // 2. Circle.
        let circleSamples = (0...36).map { i -> Sample in
            let angle = (Double(i) / 36.0) * 2.0 * .pi
            return Sample(
                x: 200 + cos(angle) * 60,
                y: 200 + sin(angle) * 60,
                time: Double(i) * 0.01,
                force: 0.75
            )
        }
        let circleSnap = try #require(Engine.snapQuickShape(circleSamples))
        #expect(circleSnap.shape == .ellipse)

        // 3. Rectangle.
        var rectSamples: [Sample] = []
        let corners: [(Double, Double)] = [(50, 50), (210, 50), (210, 170), (50, 170), (50, 50)]
        for side in 0..<4 {
            for step in 0..<8 {
                let t = Double(step) / 8.0
                let a = corners[side], b = corners[side + 1]
                rectSamples.append(Sample(
                    x: a.0 + (b.0 - a.0) * t,
                    y: a.1 + (b.1 - a.1) * t,
                    time: Double(side * 8 + step) * 0.01,
                    force: 0.7
                ))
            }
        }
        rectSamples.append(Sample(x: 50, y: 50, time: 0.35, force: 0.7))
        let rectSnap = try #require(Engine.snapQuickShape(rectSamples))
        #expect(rectSnap.shape == .rectangle)

        // 4. Open zigzag scribble should NOT snap.
        let scribble = (0...15).map { i in
            Sample(x: Double(i) * 15, y: (i % 2 == 0) ? 40 : 120, time: Double(i) * 0.02, force: 0.7)
        }
        #expect(Engine.snapQuickShape(scribble) == nil)
    }

    @Test func strokeEraserFindsTopmostHitStrokeAndIgnoresMisses() {
        let bottom = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FFFFFF", width: 6,
            samples: [Sample(x: 0, y: 50, time: 0, force: 1), Sample(x: 100, y: 50, time: 0.1, force: 1)]
        )
        let top = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FF0000", width: 6,
            samples: [Sample(x: 50, y: 0, time: 0.2, force: 1), Sample(x: 50, y: 100, time: 0.3, force: 1)]
        )
        #expect(Engine.hitStrokeIndex(at: CGPoint(x: 50, y: 50), in: [bottom, top]) == 1)
        #expect(Engine.hitStrokeIndex(at: CGPoint(x: 10, y: 50), in: [bottom, top]) == 0)
        #expect(Engine.hitStrokeIndex(at: CGPoint(x: 300, y: 300), in: [bottom, top]) == nil)
    }

    @Test func handwritingCanvasFillsNearlyTheEntireSheet() async throws {
        let size = CGSize(width: 1_180, height: 820)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previousKey = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: DecorHandwritingSheet(onDone: { _ in }, onCancel: {}))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previousKey?.makeKey() }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))

        func findCanvas(in view: UIView) -> DecorHandwritingCanvasUIView? {
            if let canvas = view as? DecorHandwritingCanvasUIView { return canvas }
            for sub in view.subviews {
                if let found = findCanvas(in: sub) { return found }
            }
            return nil
        }

        let canvas = try #require(findCanvas(in: host.view))
        let safeHeight = size.height - host.view.safeAreaInsets.top - host.view.safeAreaInsets.bottom
        #expect(canvas.bounds.width >= size.width * 0.95)
        #expect(canvas.bounds.height >= safeHeight * 0.95)
    }
}
