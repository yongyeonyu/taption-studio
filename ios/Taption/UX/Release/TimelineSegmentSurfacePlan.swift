import CoreGraphics
import Foundation

/// Slice-2 spine: retained single-surface segment track (#6 north star —
/// "subtitle track like video: one current-state surface + transform").
///
/// Launch-frozen dark flag, default OFF (`AISS_NLE_SEGMENT_SURFACE_LAYER=1`
/// AND the slice-1 spine flag `AISS_NLE_RENDER_SPINE=1` to enable). The
/// past retained-tile CALayer experiment was falsified on device
/// (CPU p95 93.9→97.8, CJK parity) — this path must never default on
/// without a fresh paired connected-iPad proof.
nonisolated enum TimelineSegmentSurfaceLayerPolicy {
    nonisolated static let defaultIsEnabled = false

    nonisolated static let isSurfaceFlagEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_SEGMENT_SURFACE_LAYER") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()

    /// The segment surface rides the spine render clock, so it requires
    /// the slice-1 spine to be on as well.
    nonisolated static var isEnabled: Bool {
        isSurfaceFlagEnabled && TimelineRenderSpinePolicy.isEnabled
    }
}

/// Pure geometry/decision core for the retained segment surface: which
/// fill rects to rasterize at a base content width, and when the retained
/// raster must be rebuilt versus reused via an x-scale transform.
/// Device-free; the CALayer wiring and raster capture live in the host.
nonisolated enum TimelineSegmentSurfaceRasterPlan {
    nonisolated struct FillRect: Equatable, Sendable {
        let id: UUID
        let rect: CGRect
        let isGap: Bool
    }

    /// Raster width cap in points. The retained single surface is a
    /// LOW-ZOOM lever: past this content width a whole-track raster could
    /// not stay crisp, so the surface deactivates and the legacy per-block
    /// path owns rendering.
    static let maxRasterWidth: CGFloat = 8_192

    /// Whether the retained surface can represent the track at this
    /// content width (low-zoom activation window).
    static func supportsSurface(currentContentWidth: CGFloat) -> Bool {
        currentContentWidth.isFinite &&
            currentContentWidth > 0 &&
            currentContentWidth <= maxRasterWidth
    }

    /// Fill rects for every segment at `contentWidth`, in content
    /// coordinates with the track's vertical extent `[0, height)`.
    static func fillRects(
        segments: [TimelineSnapshot.Segment],
        totalFrames: Int,
        contentWidth: CGFloat,
        height: CGFloat
    ) -> [FillRect] {
        guard totalFrames > 0, contentWidth > 0, height > 0 else { return [] }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        var rects: [FillRect] = []
        rects.reserveCapacity(segments.count)
        for segment in segments {
            let lower = min(max(0, segment.startFrame), totalFrames)
            let upper = min(max(lower, segment.endFrame), totalFrames)
            let minX = transform.contentX(forFrame: lower)
            let maxX = transform.contentX(forFrame: upper)
            rects.append(
                FillRect(
                    id: segment.id,
                    rect: CGRect(x: minX, y: 0, width: max(0, maxX - minX), height: height),
                    isGap: segment.isGap
                )
            )
        }
        return rects
    }

    nonisolated enum RasterDecision: Equatable, Sendable {
        /// Keep the retained raster; reposition with this x-scale.
        case reuse(scaleX: CGFloat)
        /// Capture a fresh raster at the current geometry.
        case reraster
    }

    /// Reuse-vs-reraster for the retained surface. Document mutations
    /// always re-raster; otherwise the crispness-bounded scale reuse of
    /// #6 lever A applies (drift capped at `maxScaleDrift`).
    static func rasterDecision(
        baseDocumentVersion: UInt64?,
        currentDocumentVersion: UInt64,
        baseContentWidth: CGFloat,
        currentContentWidth: CGFloat,
        maxScaleDrift: CGFloat
    ) -> RasterDecision {
        guard let baseDocumentVersion,
              baseDocumentVersion == currentDocumentVersion else {
            return .reraster
        }
        guard baseContentWidth.isFinite, baseContentWidth > 0,
              currentContentWidth.isFinite, currentContentWidth > 0 else {
            return .reraster
        }
        let scaleX = currentContentWidth / baseContentWidth
        let drift = max(scaleX, 1 / scaleX)
        guard drift.isFinite, maxScaleDrift >= 1, drift <= maxScaleDrift else {
            return .reraster
        }
        return .reuse(scaleX: scaleX)
    }
}
