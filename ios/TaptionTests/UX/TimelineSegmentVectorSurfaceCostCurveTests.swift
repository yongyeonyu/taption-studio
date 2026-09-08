import CoreGraphics
import Foundation
import QuartzCore
import Testing
import UIKit

@testable import Taption

/// D-1 vector-spike isolation.
///
/// Build 654 device records showed `subtitle_segment_vector_geometry` cost
/// scaling with the number of on-screen nodes (1-50 nodes p50 `0.122 ms`, one
/// representative-project 490-node sample `4.3345 ms`, 501+ nodes p50
/// `4.987 ms`). Culling already exists (`visibleSegmentIndexRange` binary
/// window plus a bbox `isVisible` test), so the remaining proportional cost is
/// the per-visible-node Core Animation write set inside `SegmentNode.apply`.
///
/// These tests parameterize the visible-node count so the curve is measurable
/// without a device, and lock the correctness invariants that any write
/// reduction must preserve: identical presented geometry, identical visibility
/// and identical chrome for the same projection.
@MainActor
struct TimelineSegmentVectorSurfaceCostCurveTests {
    @Test func budgetWindowReportsTheSlowSampleRatherThanTheLastFrame() throws {
        let role = "budget_test_\(UUID().uuidString)"
        let accumulator = TimelineVectorSurfaceBudgetAccumulator(surfaceRole: role)
        for frame in 0...240 {
            accumulator.record(
                beginUptime: CACurrentMediaTime() - (frame == 42 ? 30 : 0),
                projectFrame: frame,
                visibleNodeCount: frame == 42 ? 17 : 3,
                isPinchActive: frame == 42
            )
        }
        AutomationLogger.shared.flush()
        let records = try String(contentsOf: AutomationLogger.shared.logURL, encoding: .utf8)
            .split(separator: "\n")
            .compactMap { line -> [String: Any]? in
                try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            }
            .filter { $0["surface_role"] as? String == role }
        #expect(records.count == 2)
        let window = try #require(records.last)
        #expect(window["sample_count"] as? Int == 240)
        #expect(window["project_frame"] as? Int == 240)
        #expect(window["max_sample_project_frame"] as? Int == 42)
        #expect(window["max_sample_visible_node_count"] as? Int == 17)
        #expect(window["max_sample_presentation_mode"] as? String == "pinch")
    }

    private static let viewportWidth: CGFloat = 1_000
    private static let segmentFrameSpan = 60
    private static let totalSegmentCount = 2_000

    private var totalFrames: Int {
        Self.totalSegmentCount * Self.segmentFrameSpan
    }

    private func config() -> TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 10,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: .systemBlue,
            selectedFillColor: .systemTeal,
            inactiveStrokeColor: .gray,
            selectedStrokeColor: .cyan,
            textColor: .white,
            warningTextColor: .systemYellow,
            recognizedVoiceTextColor: .systemGreen,
            arrowFillColor: UIColor.white.withAlphaComponent(0.56),
            arrowStrokeColor: UIColor.black.withAlphaComponent(0.92),
            fontSize: 15,
            arrowWidth: 36,
            arrowHeight: 24,
            arrowInset: 6,
            displayScale: 2
        )
    }

    /// Deterministic document: `totalSegmentCount` subtitles of equal span, so
    /// the number of visible nodes is a pure function of the content width.
    private func snapshot() -> TimelineSnapshot {
        var segments: [TimelineSnapshot.Segment] = []
        segments.reserveCapacity(Self.totalSegmentCount)
        for index in 0..<Self.totalSegmentCount {
            let start = index * Self.segmentFrameSpan
            segments.append(
                .init(
                    id: UUID(
                        uuidString: String(
                            format: "00000000-0000-4000-8000-%012d",
                            index
                        )
                    ) ?? UUID(),
                    startFrame: start,
                    endFrame: start + Self.segmentFrameSpan,
                    isGap: index.isMultiple(of: 25),
                    text: "Subtitle line \(index) with representative text"
                )
            )
        }
        return TimelineSnapshot(
            documentVersion: 1,
            totalFrames: totalFrames,
            fps: 30,
            segments: segments,
            clips: []
        )
    }

    /// Content width that puts approximately `visibleNodeTarget` segments
    /// inside one viewport.
    private func contentWidth(visibleNodeTarget: Int) -> CGFloat {
        let framesInViewport = CGFloat(
            max(1, visibleNodeTarget) * Self.segmentFrameSpan
        )
        let pointsPerFrame = Self.viewportWidth / framesInViewport
        return pointsPerFrame * CGFloat(totalFrames)
    }

    private func frameInput(
        projectFrame: Int,
        contentWidth: CGFloat
    ) -> TimelineFrameInput {
        // The shipping retained lanes consume the render clock's published
        // continuous translation. Advancing only `playheadFrame` while holding
        // this value at zero leaves every subtitle at the same screen position
        // and turns the motion-cost probe into an identical-frame probe.
        let contentOffsetX = Self.viewportWidth / 2
            - contentWidth * CGFloat(projectFrame) / CGFloat(totalFrames)
        return TimelineFrameInput(
            playheadTime: Double(projectFrame) / 30.0,
            playheadFrame: projectFrame,
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: Self.viewportWidth,
            isPlaying: false
        )
    }

    private struct Distribution {
        let p50: Double
        let p95: Double
        let maximum: Double

        init(_ samples: [Double]) {
            let sorted = samples.sorted()
            guard !sorted.isEmpty else {
                p50 = 0
                p95 = 0
                maximum = 0
                return
            }
            func percentile(_ ratio: Double) -> Double {
                let index = Int(
                    (Double(sorted.count - 1) * ratio).rounded()
                )
                return sorted[min(sorted.count - 1, max(0, index))]
            }
            p50 = percentile(0.5)
            p95 = percentile(0.95)
            maximum = sorted[sorted.count - 1]
        }
    }

    /// Measures the shipping persistent vector base at ordinary drag/playback
    /// cadence. The DEBUG override keeps the harness deterministic if an
    /// external test environment explicitly turns the A/B flag off.
    private func makeHost() -> TimelineSegmentSurfaceHostUIView {
        TimelineSegmentSurfaceHostUIView
            .presentsOutsideOwnershipForTesting = true
        let host = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(
                x: 0,
                y: 0,
                width: Self.viewportWidth,
                height: 80
            )
        )
        host.configure(config())
        return host
    }

    /// One sweep at a fixed on-screen speed. `pointsPerTick` models the real
    /// interaction: a fast drag moves several points per input, playback at a
    /// zoomed-out scale moves a fraction of a point.
    @discardableResult
    private func sweep(
        visibleNodeTarget: Int,
        pointsPerTick: CGFloat,
        tickCount: Int,
        label: String
    ) -> (distribution: Distribution, visibleNodeCount: Int) {
        let host = makeHost()
        let document = snapshot()
        let width = contentWidth(visibleNodeTarget: visibleNodeTarget)
        let pointsPerFrame = width / CGFloat(totalFrames)
        let frameDelta = max(1, Int((pointsPerTick / pointsPerFrame).rounded()))
        var projectFrame = totalFrames / 2
        // Warm the resident node set so allocation is not measured as
        // per-input work.
        host.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: width
            )
        )
        var samples: [Double] = []
        samples.reserveCapacity(tickCount)
        for _ in 0..<tickCount {
            projectFrame += frameDelta
            let input = frameInput(
                projectFrame: projectFrame,
                contentWidth: width
            )
            let began = CACurrentMediaTime()
            host.applyFrame(snapshot: document, frameInput: input)
            samples.append((CACurrentMediaTime() - began) * 1_000)
        }
        let distribution = Distribution(samples)
        print(
            "vector_cost_curve"
                + " label=\(label)"
                + " target_nodes=\(visibleNodeTarget)"
                + " visible_nodes=\(host.visibleNodeCount)"
                + " points_per_tick=\(pointsPerTick)"
                + " frame_delta=\(frameDelta)"
                + " p50_ms=\(String(format: "%.4f", distribution.p50))"
                + " p95_ms=\(String(format: "%.4f", distribution.p95))"
                + " max_ms=\(String(format: "%.4f", distribution.maximum))"
        )
        return (distribution, host.visibleNodeCount)
    }

    /// (a) Profileable repro: the node-count cost curve for the subtitle vector
    /// surface, measured with the pre-D-1 full write set and with the
    /// translation-only write set in the same process, at a drag-speed sweep
    /// and at a playback-speed sweep.
    @Test func vectorSurfaceCostCurveScalesWithVisibleNodeCount() {
        // The presentation override is a harness-only entry point; reset it
        // so the ownership contract stays exact for every other suite.
        defer {
            TimelineSegmentSurfaceHostUIView
                .presentsOutsideOwnershipForTesting = false
        }
        // This curve measures the individual-block presentation only. Above
        // the measured 224-node budget the shipping lane intentionally changes
        // to `densityStrip`, where `visibleNodeCount == 0`; treating that
        // protected resource alternative as a culling failure made this probe
        // stale as soon as the density-strip contract shipped.
        let targets = [10, 50, 100, 200]
        var dragCurve: [(Int, Distribution)] = []
        defer {
            TimelineSegmentSurfaceHostUIView
                .forcesFullVectorWriteSetForTesting = false
        }
        for forcesFullWriteSet in [true, false] {
            TimelineSegmentSurfaceHostUIView
                .forcesFullVectorWriteSetForTesting = forcesFullWriteSet
            let arm = forcesFullWriteSet ? "before_full_write_set" : "after"
            for target in targets {
                let result = sweep(
                    visibleNodeTarget: target,
                    pointsPerTick: 4,
                    tickCount: 120,
                    label: "\(arm)_drag_4pt"
                )
                if !forcesFullWriteSet {
                    dragCurve.append(
                        (result.visibleNodeCount, result.distribution)
                    )
                }
                // Culling contract: only viewport (plus the fixed 64 pt
                // vector overscan on each side) nodes are presented, never the
                // whole 2,000-subtitle document. The overscan admits more
                // nodes as they get narrower, so the bound scales with the
                // node width instead of being a flat constant.
                let overscanNodeAllowance =
                    (128 * target) / Int(Self.viewportWidth) + 4
                #expect(result.visibleNodeCount >= target)
                #expect(
                    result.visibleNodeCount <= target + overscanNodeAllowance
                )
                #expect(result.visibleNodeCount < Self.totalSegmentCount)
            }
            for target in targets {
                _ = sweep(
                    visibleNodeTarget: target,
                    pointsPerTick: 0.25,
                    tickCount: 120,
                    label: "\(arm)_playback_quarter_pt"
                )
            }
        }
        // The curve must stay monotonic in node count; a flat curve would mean
        // the fixture never actually varied the on-screen work.
        let smallestNodeCount = dragCurve.first?.0 ?? 0
        let largestNodeCount = dragCurve.last?.0 ?? 0
        #expect(smallestNodeCount < largestNodeCount)
    }

    /// Correctness invariant for any write-skipping optimization: a host that
    /// has swept through many frames must present exactly the same geometry,
    /// visibility and chrome as a freshly materialized host rendered directly
    /// at the same projection.
    @Test func sweptSurfaceMatchesFreshSurfaceGeometryExactly() {
        // The presentation override is a harness-only entry point; reset it
        // so the ownership contract stays exact for every other suite.
        defer {
            TimelineSegmentSurfaceHostUIView
                .presentsOutsideOwnershipForTesting = false
        }
        let document = snapshot()
        let width = contentWidth(visibleNodeTarget: 200)
        let targetFrame = totalFrames / 2 + 4_321

        let sweptHost = makeHost()
        var projectFrame = totalFrames / 2
        sweptHost.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: width
            )
        )
        while projectFrame < targetFrame {
            projectFrame = min(targetFrame, projectFrame + 37)
            sweptHost.applyFrame(
                snapshot: document,
                frameInput: frameInput(
                    projectFrame: projectFrame,
                    contentWidth: width
                )
            )
        }

        let freshHost = makeHost()
        freshHost.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: targetFrame,
                contentWidth: width
            )
        )

        #expect(sweptHost.visibleNodeCount == freshHost.visibleNodeCount)
        #expect(sweptHost.fixedTextNodeCount == freshHost.fixedTextNodeCount)
        #expect(sweptHost.fixedArrowNodeCount == freshHost.fixedArrowNodeCount)
        #expect(
            sweptHost.visibleNodeGeometryDigestForTesting
                == freshHost.visibleNodeGeometryDigestForTesting
        )
        #expect(sweptHost.visibleChromeUsesIdentityTransformsForTesting)
    }

    /// (b) Bottleneck contract. The measured cost is proportional to the
    /// number of on-screen nodes because every node rewrote its whole Core
    /// Animation property set per input. A timeline translation at a fixed
    /// zoom changes only each node's origin, so one position write per visible
    /// node is the entire required work; bounds, arrow and text geometry are
    /// size-derived and must not be rewritten.
    @Test func translationOnlyInputWritesOnePositionPerVisibleNode() {
        // The presentation override is a harness-only entry point; reset it
        // so the ownership contract stays exact for every other suite.
        defer {
            TimelineSegmentSurfaceHostUIView
                .presentsOutsideOwnershipForTesting = false
        }
        let host = makeHost()
        let document = snapshot()
        let width = contentWidth(visibleNodeTarget: 200)
        let pointsPerFrame = width / CGFloat(totalFrames)
        let frameDelta = max(1, Int((4 / pointsPerFrame).rounded()))
        var projectFrame = totalFrames / 2
        host.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: width
            )
        )
        let visibleNodeCount = host.visibleNodeCount
        #expect(visibleNodeCount > 0)

        host.resetVectorSurfaceWriteCountsForTesting()
        projectFrame += frameDelta
        host.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: width
            )
        )
        let counts = host.vectorSurfaceWriteCountsForTesting
        // Nodes entering the viewport during this step take the full write set;
        // everything already on screen must take the translation-only path.
        #expect(counts.position >= UInt64(visibleNodeCount - 4))
        #expect(counts.resize <= 4)
        #expect(counts.skipped == 0)

        // A repeated identical projection writes nothing at all.
        host.resetVectorSurfaceWriteCountsForTesting()
        host.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: width
            )
        )
        let repeated = host.vectorSurfaceWriteCountsForTesting
        #expect(repeated.position == 0)
        #expect(repeated.resize == 0)
        #expect(repeated.skipped == UInt64(host.visibleNodeCount))
    }

    /// A zoom change (width change) must still repaint every visible node's
    /// bounds; only unchanged geometry may be skipped.
    @Test func widthChangeRepaintsEveryVisibleNode() {
        // The presentation override is a harness-only entry point; reset it
        // so the ownership contract stays exact for every other suite.
        defer {
            TimelineSegmentSurfaceHostUIView
                .presentsOutsideOwnershipForTesting = false
        }
        let document = snapshot()
        let narrowWidth = contentWidth(visibleNodeTarget: 200)
        let wideWidth = contentWidth(visibleNodeTarget: 50)
        let projectFrame = totalFrames / 2

        let host = makeHost()
        host.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: narrowWidth
            )
        )
        let narrowDigest = host.visibleNodeGeometryDigestForTesting
        host.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: wideWidth
            )
        )
        let wideDigest = host.visibleNodeGeometryDigestForTesting
        #expect(narrowDigest != wideDigest)

        let freshHost = makeHost()
        freshHost.applyFrame(
            snapshot: document,
            frameInput: frameInput(
                projectFrame: projectFrame,
                contentWidth: wideWidth
            )
        )
        #expect(wideDigest == freshHost.visibleNodeGeometryDigestForTesting)
    }
}
