import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Owner directive (2026-07-29) item 2: "계산은 전량, 반영은 차분".
///
/// Subtitle geometry moved from an object walk over `[TimelineSnapshot.Segment]`
/// to one flat-array pass over the whole document. The switch is only allowed if
/// the produced x/width values are **bit-identical** to the shipped scalar path,
/// so these tests compare raw `CGFloat` bit patterns — not `==` on rounded
/// values, and not a tolerance.
struct TimelineSegmentFlatGeometryProjectionTests {

    // MARK: - Helpers

    private static func bits(_ value: CGFloat) -> UInt64 {
        Double(value).bitPattern
    }

    private static func digest(
        _ geometry: TimelineSegmentVectorSurfacePlan.Geometry
    ) -> String {
        let rect = geometry.screenRect
        return "\(bits(rect.origin.x)),\(bits(rect.origin.y))"
            + ",\(bits(rect.size.width)),\(bits(rect.size.height))"
            + ",\(geometry.isVisible ? 1 : 0)"
    }

    private static func segment(
        startFrame: Int,
        endFrame: Int,
        isGap: Bool = false
    ) -> TimelineSnapshot.Segment {
        TimelineSnapshot.Segment(
            id: UUID(),
            startFrame: startFrame,
            endFrame: endFrame,
            isGap: isGap,
            text: "cue \(startFrame)"
        )
    }

    private static func projection(
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        projectFrame: Int
    ) -> TimelineSegmentVectorSurfacePlan.Projection {
        TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            projectFrame: projectFrame,
            topY: 12,
            height: 44
        )
    }

    // MARK: - 1. Bit-identity property

    /// Randomized documents × randomized zoom/pan/playhead. Every segment's
    /// projected geometry from the flat buffer must have the identical bit
    /// pattern to `Projection.geometry(startFrame:endFrame:)`.
    ///
    /// The generator deliberately includes inverted pairs (`end < start`),
    /// negative frames and frames past `totalFrames`, because those are exactly
    /// the cases where a re-implementation would clamp in a different order and
    /// produce a value that merely *looks* equal.
    @Test func flatProjectionIsBitIdenticalToTheScalarPath() {
        var generator = SystemRandomNumberGenerator()
        var comparedGeometries = 0

        for iteration in 0..<64 {
            let totalFrames = Int.random(in: 1...216_000, using: &generator)
            let segmentCount = Int.random(in: 1...400, using: &generator)
            var segments: [TimelineSnapshot.Segment] = []
            segments.reserveCapacity(segmentCount)
            for _ in 0..<segmentCount {
                switch Int.random(in: 0...9, using: &generator) {
                case 0:
                    // Inverted pair.
                    let start = Int.random(in: 0...totalFrames, using: &generator)
                    segments.append(
                        Self.segment(startFrame: start, endFrame: start - Int.random(in: 1...500, using: &generator))
                    )
                case 1:
                    // Negative start.
                    segments.append(
                        Self.segment(
                            startFrame: -Int.random(in: 1...5_000, using: &generator),
                            endFrame: Int.random(in: 0...totalFrames, using: &generator)
                        )
                    )
                case 2:
                    // Past the end.
                    segments.append(
                        Self.segment(
                            startFrame: totalFrames - Int.random(in: 0...10, using: &generator),
                            endFrame: totalFrames + Int.random(in: 1...9_000, using: &generator)
                        )
                    )
                case 3:
                    // Zero-length.
                    let frame = Int.random(in: 0...totalFrames, using: &generator)
                    segments.append(Self.segment(startFrame: frame, endFrame: frame, isGap: true))
                default:
                    let start = Int.random(in: 0...totalFrames, using: &generator)
                    let end = min(totalFrames, start + Int.random(in: 1...2_000, using: &generator))
                    segments.append(Self.segment(startFrame: start, endFrame: end))
                }
            }

            let ordered = TimelineSegmentVectorSurfacePlan.orderedForVisibility(segments)
            var buffer = TimelineSegmentFlatGeometryBuffer()
            buffer.rebuild(segments: ordered, documentVersion: UInt64(iteration))

            let viewportWidth = CGFloat(Int.random(in: 320...2_048, using: &generator))
            let contentWidth = viewportWidth
                * CGFloat.random(in: 1...240, using: &generator)
            let projectFrame = Int.random(in: -50...(totalFrames + 50), using: &generator)
            let projection = Self.projection(
                totalFrames: totalFrames,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                projectFrame: projectFrame
            )
            buffer.project(using: projection)

            for index in ordered.indices {
                let expected = projection.geometry(
                    startFrame: ordered[index].startFrame,
                    endFrame: ordered[index].endFrame
                )
                let actual = buffer.geometry(at: index, projection: projection)
                #expect(
                    Self.digest(actual) == Self.digest(expected),
                    """
                    flat geometry diverged at iteration \(iteration) index \(index): \
                    frames \(ordered[index].startFrame)...\(ordered[index].endFrame), \
                    totalFrames \(totalFrames), contentWidth \(contentWidth)
                    """
                )
                comparedGeometries += 1
            }
        }

        #expect(comparedGeometries > 5_000)
    }

    /// The edge columns themselves — not just the assembled rect — must match
    /// the shared scalar routine.
    @Test func projectedEdgeColumnsMatchTheSharedScalarRoutine() {
        let totalFrames = 54_000
        let segments = (0..<500).map { index in
            Self.segment(startFrame: index * 100, endFrame: index * 100 + 61)
        }
        let ordered = TimelineSegmentVectorSurfacePlan.orderedForVisibility(segments)
        var buffer = TimelineSegmentFlatGeometryBuffer()
        buffer.rebuild(segments: ordered, documentVersion: 7)

        for contentWidth in [1_366, 4_000, 40_000, 320_000] as [CGFloat] {
            let projection = Self.projection(
                totalFrames: totalFrames,
                contentWidth: contentWidth,
                viewportWidth: 1_366,
                projectFrame: 21_500
            )
            buffer.project(using: projection)
            for index in ordered.indices {
                let edges = projection.edgeX(
                    startFrame: ordered[index].startFrame,
                    endFrame: ordered[index].endFrame
                )
                #expect(Self.bits(buffer.minX[index]) == Self.bits(edges.minimumX))
                #expect(Self.bits(buffer.maxX[index]) == Self.bits(edges.maximumX))
            }
        }
    }

    // MARK: - 2. Whole-document computation, no window

    /// Every segment is projected, including the ones far outside the viewport.
    /// A window-limited producer would leave off-screen entries at their
    /// initial value, so an off-screen segment whose projected edge differs from
    /// the scalar path proves the window came back.
    @Test func everySegmentIsProjectedIncludingOffScreenOnes() {
        let totalFrames = 200_000
        let segments = (0..<1_000).map { index in
            Self.segment(startFrame: index * 180, endFrame: index * 180 + 90)
        }
        let ordered = TimelineSegmentVectorSurfacePlan.orderedForVisibility(segments)
        var buffer = TimelineSegmentFlatGeometryBuffer()
        buffer.rebuild(segments: ordered, documentVersion: 1)
        let projection = Self.projection(
            totalFrames: totalFrames,
            contentWidth: 600_000,
            viewportWidth: 1_366,
            projectFrame: 100_000
        )
        buffer.project(using: projection)

        let visibleRange = TimelineSegmentVectorSurfacePlan.visibleSegmentIndexRange(
            segments: ordered,
            frameRange: projection.visibleFrameRange
        )
        #expect(visibleRange != nil)
        // The presentation window is genuinely much smaller than the document —
        // otherwise this test would prove nothing.
        #expect((visibleRange?.count ?? 0) < ordered.count / 4)

        var offScreenChecked = 0
        for index in ordered.indices where !(visibleRange?.contains(index) ?? false) {
            let edges = projection.edgeX(
                startFrame: ordered[index].startFrame,
                endFrame: ordered[index].endFrame
            )
            #expect(Self.bits(buffer.minX[index]) == Self.bits(edges.minimumX))
            #expect(Self.bits(buffer.maxX[index]) == Self.bits(edges.maximumX))
            #expect(!buffer.geometry(at: index, projection: projection).isVisible)
            offScreenChecked += 1
        }
        #expect(offScreenChecked > 500)
    }

    // MARK: - 3. Fail-closed alignment

    @Test func staleColumnsAreRejectedRatherThanConsumed() {
        let segments = (0..<10).map { Self.segment(startFrame: $0 * 10, endFrame: $0 * 10 + 5) }
        var buffer = TimelineSegmentFlatGeometryBuffer()
        buffer.rebuild(segments: segments, documentVersion: 3)

        #expect(buffer.describes(segmentCount: 10, documentVersion: 3))
        // Same count, different document: rejected.
        #expect(!buffer.describes(segmentCount: 10, documentVersion: 4))
        // Same document, different count: rejected.
        #expect(!buffer.describes(segmentCount: 9, documentVersion: 3))

        buffer.rebuild(segments: Array(segments.prefix(4)), documentVersion: 4)
        #expect(buffer.count == 4)
        #expect(buffer.describes(segmentCount: 4, documentVersion: 4))
    }

    @Test func gapAndFrameColumnsMirrorTheOrderedSnapshot() {
        let segments = [
            Self.segment(startFrame: 0, endFrame: 30),
            Self.segment(startFrame: 30, endFrame: 45, isGap: true),
            Self.segment(startFrame: 45, endFrame: 90)
        ]
        let ordered = TimelineSegmentVectorSurfacePlan.orderedForVisibility(segments)
        var buffer = TimelineSegmentFlatGeometryBuffer()
        buffer.rebuild(segments: ordered, documentVersion: 11)

        for index in ordered.indices {
            #expect(buffer.startFrame(at: index) == ordered[index].startFrame)
            #expect(buffer.endFrame(at: index) == ordered[index].endFrame)
            #expect(buffer.isGap(at: index) == ordered[index].isGap)
        }
        // Out-of-range reads are inert, never a crash.
        #expect(buffer.startFrame(at: -1) == 0)
        #expect(buffer.endFrame(at: 99) == 0)
        #expect(!buffer.isGap(at: 99))
    }

    // MARK: - 4. Cost of the whole-document pass

    /// The owner accepted whole-document recomputation on the explicit condition
    /// that it costs microseconds at 1,000 subtitles.
    ///
    /// Measured 2026-07-29, unoptimized test build on the iPad Pro 13 M5
    /// simulator: **99.98 µs per 1,000-segment pass** (500 passes after a
    /// 50-pass warm-up), i.e. 2.4% of the 4.166 ms 240 Hz interaction budget,
    /// with no optimizer applied. The gate below is 5× that value so it fails on
    /// an algorithmic regression rather than on machine noise, and it is a
    /// ceiling only — the shipped Release build is faster and is not measured
    /// here.
    @Test func thousandSegmentWholeDocumentPassCostsMicroseconds() {
        let totalFrames = 216_000
        let segments = (0..<1_000).map { index in
            Self.segment(startFrame: index * 200, endFrame: index * 200 + 120)
        }
        let ordered = TimelineSegmentVectorSurfacePlan.orderedForVisibility(segments)
        var buffer = TimelineSegmentFlatGeometryBuffer()
        buffer.rebuild(segments: ordered, documentVersion: 1)
        let projection = Self.projection(
            totalFrames: totalFrames,
            contentWidth: 96_000,
            viewportWidth: 1_366,
            projectFrame: 108_000
        )
        // Warm up so the measurement excludes first-touch page faults.
        for _ in 0..<50 { buffer.project(using: projection) }

        let passes = 500
        let began = Date()
        for _ in 0..<passes { buffer.project(using: projection) }
        let millisecondsPerPass = Date().timeIntervalSince(began) * 1_000 / Double(passes)

        #expect(
            millisecondsPerPass < 0.5,
            "1,000-segment whole-document projection took \(millisecondsPerPass) ms per pass"
        )
        // Sanity: the loop really ran over every segment.
        #expect(buffer.count == 1_000)
    }

    // MARK: - 5. Render-path wiring pins

    /// The host must consume the flat columns, must rebuild them when they no
    /// longer describe the ordering, and must not reintroduce a per-candidate
    /// `Segment` load in the scan.
    @Test func renderPathConsumesTheFlatColumns() throws {
        let host = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")

        #expect(host.contains("flatGeometry.project(using: projection)"))
        #expect(host.contains("if !flatGeometry.describes("))
        #expect(host.contains("flatGeometry.startFrame(at: index)"))
        #expect(host.contains("flatGeometry.endFrame(at: index)"))
        #expect(host.contains("flatGeometry.isGap(at: index)"))
        #expect(host.contains("let geometry = flatGeometry.geometry("))
        // The whole-document pass must precede the presentation loop.
        #expect(
            sourceOrder(
                in: host,
                first: "flatGeometry.project(using: projection)",
                second: "if let candidateRange {"
            )
        )
        // The `Segment` load happens after the visibility guard, not before it.
        #expect(
            sourceOrder(
                in: host,
                first: "guard geometry.isVisible else { continue }",
                second: "let segment = visibilityOrderedSegments[index]"
            )
        )
        // The retained-node diff write and the ownership gate stay untouched.
        // The gate now reads its predicate from the shared lane-owner policy
        // (665 blank-lane fix) instead of restating it, so the window itself is
        // pinned in `SubtitleLaneBasePresentationOwnerPolicyTests`.
        #expect(host.contains("if let previousRect, previousRect == rect {"))
        #expect(host.contains("guard ownsPresentation else {"))
        #expect(
            host.contains(
                "return SubtitleLaneBasePresentationOwnerPolicy.vectorScenePresents("
            )
        )
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy.vectorScenePresents(
                isPinchActive: false,
                isCommitMaterializationPending: false
            ) == false
        )
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceOrder(in source: String, first: String, second: String) -> Bool {
        guard let firstRange = source.range(of: first),
              let secondRange = source.range(
                of: second,
                range: firstRange.upperBound..<source.endIndex
              ) else {
            return false
        }
        return firstRange.lowerBound < secondRange.lowerBound
    }
}
