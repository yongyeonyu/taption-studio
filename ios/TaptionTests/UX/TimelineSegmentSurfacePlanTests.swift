import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// #6 slice-2: retained single-surface segment track — pure plan core.
struct TimelineSegmentSurfacePlanTests {
    @Test func surfaceLayerPolicyDefaultsToDisabled() {
        #expect(!TimelineSegmentSurfaceLayerPolicy.defaultIsEnabled)
    }

    @Test func supportsSurfaceOnlyWithinLowZoomRasterWindow() {
        #expect(TimelineSegmentSurfaceRasterPlan.supportsSurface(currentContentWidth: 1_000))
        #expect(
            TimelineSegmentSurfaceRasterPlan.supportsSurface(
                currentContentWidth: TimelineSegmentSurfaceRasterPlan.maxRasterWidth
            )
        )
        #expect(
            !TimelineSegmentSurfaceRasterPlan.supportsSurface(
                currentContentWidth: TimelineSegmentSurfaceRasterPlan.maxRasterWidth + 1
            )
        )
        #expect(!TimelineSegmentSurfaceRasterPlan.supportsSurface(currentContentWidth: 0))
        #expect(!TimelineSegmentSurfaceRasterPlan.supportsSurface(currentContentWidth: .nan))
    }

    @Test func fillRectsMapFrameSpansLinearlyAndClamp() {
        let subtitleID = UUID()
        let gapID = UUID()
        let segments = [
            TimelineSnapshot.Segment(id: subtitleID, startFrame: 0, endFrame: 500, isGap: false),
            TimelineSnapshot.Segment(id: gapID, startFrame: 500, endFrame: 2_000, isGap: true)
        ]
        let rects = TimelineSegmentSurfaceRasterPlan.fillRects(
            segments: segments,
            totalFrames: 1_000,
            contentWidth: 800,
            height: 44
        )
        #expect(rects.count == 2)
        #expect(rects[0].id == subtitleID)
        #expect(!rects[0].isGap)
        #expect(rects[0].rect == CGRect(x: 0, y: 0, width: 400, height: 44))
        // End frame past the timeline clamps to the content edge.
        #expect(rects[1].id == gapID)
        #expect(rects[1].isGap)
        #expect(rects[1].rect == CGRect(x: 400, y: 0, width: 400, height: 44))

        // Degenerate inputs produce nothing to rasterize.
        #expect(
            TimelineSegmentSurfaceRasterPlan.fillRects(
                segments: segments,
                totalFrames: 0,
                contentWidth: 800,
                height: 44
            ).isEmpty
        )
        #expect(
            TimelineSegmentSurfaceRasterPlan.fillRects(
                segments: segments,
                totalFrames: 1_000,
                contentWidth: 0,
                height: 44
            ).isEmpty
        )
    }

    @Test func rasterDecisionReusesWithinCrispBoundAndRerastersOtherwise() {
        // No base yet: re-raster.
        #expect(
            TimelineSegmentSurfaceRasterPlan.rasterDecision(
                baseDocumentVersion: nil,
                currentDocumentVersion: 7,
                baseContentWidth: 0,
                currentContentWidth: 1_000,
                maxScaleDrift: 2
            ) == .reraster
        )
        // Document mutated: re-raster even at identical geometry.
        #expect(
            TimelineSegmentSurfaceRasterPlan.rasterDecision(
                baseDocumentVersion: 6,
                currentDocumentVersion: 7,
                baseContentWidth: 1_000,
                currentContentWidth: 1_000,
                maxScaleDrift: 2
            ) == .reraster
        )
        // Within the crisp bound: reuse with the exact x-scale.
        #expect(
            TimelineSegmentSurfaceRasterPlan.rasterDecision(
                baseDocumentVersion: 7,
                currentDocumentVersion: 7,
                baseContentWidth: 1_000,
                currentContentWidth: 1_500,
                maxScaleDrift: 2
            ) == .reuse(scaleX: 1.5)
        )
        // Downscale reuse is symmetric (drift = max(k, 1/k)).
        #expect(
            TimelineSegmentSurfaceRasterPlan.rasterDecision(
                baseDocumentVersion: 7,
                currentDocumentVersion: 7,
                baseContentWidth: 1_000,
                currentContentWidth: 600,
                maxScaleDrift: 2
            ) == .reuse(scaleX: 0.6)
        )
        // Past the bound: re-raster for crispness.
        #expect(
            TimelineSegmentSurfaceRasterPlan.rasterDecision(
                baseDocumentVersion: 7,
                currentDocumentVersion: 7,
                baseContentWidth: 1_000,
                currentContentWidth: 2_001,
                maxScaleDrift: 2
            ) == .reraster
        )
        // Degenerate widths fail closed to re-raster.
        #expect(
            TimelineSegmentSurfaceRasterPlan.rasterDecision(
                baseDocumentVersion: 7,
                currentDocumentVersion: 7,
                baseContentWidth: 1_000,
                currentContentWidth: .infinity,
                maxScaleDrift: 2
            ) == .reraster
        )
    }
}
