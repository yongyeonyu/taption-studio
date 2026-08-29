import CoreGraphics
import Foundation

/// Single source of truth for the red dashed **destination guide** shared by
/// every timeline move/trim preview: subtitle boundary arrows, subtitle
/// diamond handles and clip leading/trailing trim.
///
/// Owner directive 2026-07-28: the guide is one screen-space point wide, it
/// keeps that width at every zoom level (fixed-size chrome — only the
/// time-domain X moves), and it is published on every drag input frame while
/// the document still commits exactly once on release.
///
/// Before this type each call site carried its own literals, which is how the
/// subtitle side silently drifted to a different accent family while the clip
/// side stayed red. Both sides now read the same constants, so a future style
/// change cannot desync one surface from the other except for the explicit
/// clip-only one-physical-pixel width increment.
nonisolated enum TimelineDestinationGuideVisual {
    /// Screen-space stroke width. Never multiplied by the timeline zoom scale.
    static let lineWidth: CGFloat = 1

    /// Clip trimming is one physical pixel heavier than the subtitle guide.
    static func clipTrimLineWidth(displayScale: CGFloat) -> CGFloat {
        let scale = (displayScale.isFinite && displayScale > 0) ? displayScale : 1
        return lineWidth + 1 / scale
    }

    /// Dash pattern shared by the subtitle and clip guides.
    static let dash: [CGFloat] = [5, 4]

    /// Opacity applied to `palette.destructiveAccent`.
    static let strokeOpacity: Double = 0.98

    /// Owner decision 2026-07-29 (multiple choice, confirmed): keep the 1pt
    /// core line AND restore a subtle glow around it.
    ///
    /// The glow is a `.shadow` in the same accent, so it only adds light
    /// *around* the stroke — the pixel-aligned 1pt core keeps its full opacity
    /// and stays crisp. Both guides read these glow constants; clip trim derives
    /// its separately approved extra physical pixel from `lineWidth`.
    static let glowRadius: CGFloat = 1.5

    /// Glow opacity applied to the same `palette.destructiveAccent`.
    static let glowOpacity: Double = 0.55

    /// Snaps the guide's center X so the stroke edges land on physical pixels.
    ///
    /// A stroke of pixel width `p` centered on `c` covers `[c - p/2, c + p/2]`.
    /// Odd `p` therefore needs a half-pixel center and even `p` needs an
    /// integral one for both edges to land on pixel boundaries.
    static func pixelAlignedX(_ x: CGFloat, displayScale: CGFloat) -> CGFloat {
        pixelAlignedX(x, displayScale: displayScale, lineWidth: lineWidth)
    }

    static func pixelAlignedX(
        _ x: CGFloat,
        displayScale: CGFloat,
        lineWidth requestedLineWidth: CGFloat
    ) -> CGFloat {
        guard x.isFinite else { return x }
        let scale = (displayScale.isFinite && displayScale > 0) ? displayScale : 1
        let resolvedLineWidth = requestedLineWidth.isFinite && requestedLineWidth > 0
            ? requestedLineWidth
            : lineWidth
        let pixelWidth = (resolvedLineWidth * scale).rounded()
        let centerPixel: CGFloat = pixelWidth.truncatingRemainder(dividingBy: 2) == 0
            ? (x * scale).rounded()
            : (x * scale - 0.5).rounded() + 0.5
        return centerPixel / scale
    }
}
