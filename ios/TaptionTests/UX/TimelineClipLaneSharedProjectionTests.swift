import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Contract 1, clip arm: the clip boxes must translate on the SAME published
/// horizontal projection as the ruler, waveform and subtitle lanes.
///
/// Owner report, build 666 (physical iPad): "드래그로 흔들면 룰러랑
/// 자막세그먼트는 싱크가 맞게 움직이는데 클립세그먼트는 혼자 떨어져서 뒤늦게
/// 따라옴."
///
/// Field fact behind these tests, from the owner's own build-666 sessions
/// (`7D430FF6-…`, `A1B66632-…`, `F607DA1B-…`, all `peak_count = 162487`):
/// every `timeline_drag_surface_frame_sync` record lists
/// `lane_roles = subtitle_frame_track[,video_preview],waveform_clip_overlay,
/// waveform_panel` and `mounted_lane_roles` never contains
/// `clip_segment_vector_geometry`. The surface that actually draws the clip
/// boxes was outside the comparison entirely, and it was the only timeline
/// surface deriving its own translation from the nearest-quantized
/// `projectFrame` instead of consuming the tick's published `contentOffsetX`.
@MainActor
struct TimelineClipLaneSharedProjectionTests {
    private let totalFrames = 101_557
    private let viewportWidth: CGFloat = 1_366
    private let contentWidth: CGFloat = 150_866.23

    private func projection(
        projectFrame: Int,
        sharedContentOffsetX: CGFloat?
    ) -> TimelineSegmentVectorSurfacePlan.Projection {
        TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            projectFrame: projectFrame,
            topY: 0,
            height: 44,
            sharedContentOffsetX: sharedContentOffsetX
        )
    }

    /// The published projection is adopted verbatim: no rounding, no clamp of
    /// its own, no re-derivation.
    @Test func sharedProjectionIsAdoptedExactly() {
        let published: CGFloat = -1_763.3541
        let adopted = projection(
            projectFrame: 385,
            sharedContentOffsetX: published
        )
        #expect(adopted.contentOffsetX == published)
    }

    /// Fail-closed: an absent or non-finite shared value keeps the previous
    /// frame-derived translation rather than presenting nothing or zero.
    @Test func missingOrNonFiniteSharedProjectionFallsBackToFrameDerived() {
        let frameDerived = projection(
            projectFrame: 385,
            sharedContentOffsetX: nil
        ).contentOffsetX
        let expected = viewportWidth / 2
            - contentWidth * CGFloat(385) / CGFloat(totalFrames)
        #expect(abs(frameDerived - expected) < 0.000_1)
        #expect(
            projection(
                projectFrame: 385,
                sharedContentOffsetX: .nan
            ).contentOffsetX == frameDerived
        )
        #expect(
            projection(
                projectFrame: 385,
                sharedContentOffsetX: .infinity
            ).contentOffsetX == frameDerived
        )
    }

    /// The two transforms are NOT interchangeable. The render clock samples a
    /// continuous time and every retained page translates by that exact value;
    /// the clip surface re-derived one from `FrameClockSync`'s nearest-frame
    /// quantization of the same instant, so the clip lane sat apart from the
    /// ruler by up to half a frame of width on every single tick — before any
    /// stale-width or late-view-update effect is counted.
    @Test func frameDerivedProjectionDivergesFromTheSampledOne() {
        let fps = 60.0
        let duration = Double(totalFrames) / fps
        let pointsPerSecond = Double(contentWidth) / duration
        // Half a frame past frame 385 — the same instant the tick sampled.
        let sampledTime = 385.5 / fps
        let publishedOffsetX = FixedCenterPlayheadScrollPolicy.contentOffsetX(
            time: sampledTime,
            pointsPerSecond: pointsPerSecond,
            viewportWidth: viewportWidth
        )
        let frameDerived = projection(
            projectFrame: 385,
            sharedContentOffsetX: nil
        ).contentOffsetX
        let pointsPerFrame = contentWidth / CGFloat(totalFrames)
        #expect(abs(publishedOffsetX - frameDerived) > pointsPerFrame / 4)
        #expect(
            projection(
                projectFrame: 385,
                sharedContentOffsetX: publishedOffsetX
            ).contentOffsetX == publishedOffsetX
        )
    }

    /// Clip edges stay frame-exact relative to the shared translation: only the
    /// offset term is shared, never the frame-to-content mapping.
    @Test func clipEdgesRemainFrameExactUnderTheSharedProjection() {
        let published: CGFloat = -1_763.3541
        let adopted = projection(
            projectFrame: 385,
            sharedContentOffsetX: published
        )
        let edges = adopted.edgeX(startFrame: 1_200, endFrame: 4_800)
        let scale = contentWidth / CGFloat(totalFrames)
        #expect(abs(edges.minimumX - (published + scale * 1_200)) < 0.000_1)
        #expect(abs(edges.maximumX - (published + scale * 4_800)) < 0.000_1)
    }

    /// Structural guards. These are the lines that put the clip boxes on the
    /// shared tick and make contract 1 able to SEE that lane; losing any of
    /// them silently restores the reported defect.
    @Test func clipSurfaceConsumesAndReportsTheSharedProjection() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        // Outside pinch the surface consumes the tick's published offset.
        #expect(
            source.contains(
                """
                        let sharedContentOffsetX: CGFloat? = isPinchActive
                            ? nil
                            : frameInput.contentOffsetX
                """
            )
        )
        #expect(source.contains("sharedContentOffsetX: sharedContentOffsetX"))
        // The applied translation is what gets recorded, not the input.
        #expect(
            source.contains("appliedContentOffsetX = projection.contentOffsetX")
        )
        #expect(source.contains("contentOffsetX: appliedContentOffsetX,"))
        // The lane is mounted and unmounted with the surface.
        #expect(
            source.contains(
                """
                        TimelineRetainedLaneFrameSyncLedger.shared.registerMountedLane(
                            role: TimelineClipSurfaceHostUIView.laneRole
                        )
                """
            )
        )
        #expect(
            source.contains(
                """
                            TimelineRetainedLaneFrameSyncLedger.shared.unregisterMountedLane(
                                role: TimelineClipSurfaceHostUIView.laneRole
                            )
                """
            )
        )
        // The SwiftUI pass hands over the materialized width before its frame.
        #expect(
            source.contains(
                """
                        view.configureMaterializedGeometry(
                            contentWidth: initialFrameInput.contentWidth
                        )
                        view.applyFrame(
                """
            )
        )
    }

    /// The clip lane's role string is the one the pinch coordinator already
    /// reports, so a device log can be filtered on one name across drag and
    /// pinch records.
    @Test func clipLaneRoleMatchesThePinchGeometryRole() {
        #expect(
            TimelineClipSurfaceHostUIView.laneRole
                == "clip_segment_vector_geometry"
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
}
