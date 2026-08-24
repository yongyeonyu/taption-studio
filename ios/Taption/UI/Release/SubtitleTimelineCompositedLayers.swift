import SwiftUI
import Combine
import UIKit

struct SubtitleSegmentTrackStaticTextLayer: View, Equatable {
    let tiles: [SegmentTimelineStaticTextRasterTile]
    let surfaces: [SegmentTimelineStaticTextCompositedSurface]
    /// Retained whole-segment replacements own these glyphs while dragging.
    /// Composited pages cannot omit one subtitle, so this lane temporarily
    /// falls back to the already-cached per-segment tiles for the remaining
    /// canonical subtitles.
    var hiddenSegmentIDs: Set<UUID> = []
    let usesWhiteMode: Bool
    /// Device pixel grid this layer draws its glyph bitmaps on. Baked artwork
    /// landing on a fractional grid is resampled, which is what made settled
    /// subtitle text look double-struck next to the crisp pinch-time vector
    /// scene.
    let displayScale: CGFloat

    static func == (
        lhs: SubtitleSegmentTrackStaticTextLayer,
        rhs: SubtitleSegmentTrackStaticTextLayer
    ) -> Bool {
        lhs.tiles == rhs.tiles &&
            lhs.surfaces == rhs.surfaces &&
            lhs.hiddenSegmentIDs == rhs.hiddenSegmentIDs &&
            lhs.usesWhiteMode == rhs.usesWhiteMode &&
            lhs.displayScale == rhs.displayScale
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            if !hiddenSegmentIDs.isEmpty {
                for tile in tiles where !hiddenSegmentIDs.contains(tile.id) {
                    draw(tile: tile, in: size, context: &context)
                }
            } else if surfaces.isEmpty {
                for tile in tiles {
                    draw(tile: tile, in: size, context: &context)
                }
            } else {
                for surface in surfaces {
                    draw(surface: surface, in: size, context: &context)
                }
            }
        }
        .subtitleTrackTextDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(
        tile: SegmentTimelineStaticTextRasterTile,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
            tile.rect,
            displayScale: displayScale
        )
        guard rect.width > 1,
              rect.height > 1,
              rect.minX <= size.width,
              rect.maxX >= 0,
              rect.minY <= size.height,
              rect.maxY >= 0 else {
            return
        }
        let image = Image(decorative: tile.cgImage, scale: tile.scale, orientation: .up)
        context.draw(image, in: rect)
    }

    private func draw(
        surface: SegmentTimelineStaticTextCompositedSurface,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
            surface.rect,
            displayScale: displayScale
        )
        guard rect.width > 1,
              rect.height > 1,
              rect.minX <= size.width,
              rect.maxX >= 0,
              rect.minY <= size.height,
              rect.maxY >= 0 else {
            return
        }
        let image = Image(decorative: surface.cgImage, scale: surface.scale, orientation: .up)
        context.draw(image, in: rect)
    }
}

extension UIColor {
    var rgbaDiagnosticsSignature: String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "\(hash)"
        }
        return [
            red,
            green,
            blue,
            alpha
        ]
        .map { String(Int(($0 * 255).rounded())) }
        .joined(separator: "-")
    }
}

nonisolated enum SegmentTimelineStaticFillRectPolicy {
    static func pixelAlignedRect(
        _ rect: CGRect,
        displayScale: CGFloat
    ) -> CGRect {
        guard rect.minX.isFinite,
              rect.minY.isFinite,
              rect.maxX.isFinite,
              rect.maxY.isFinite else {
            return .zero
        }
        let scale = max(displayScale, 1)
        let minimumPixel = 1 / scale
        let minX = pixelAligned(rect.minX, scale: scale)
        let minY = pixelAligned(rect.minY, scale: scale)
        let maxX = pixelAligned(rect.maxX, scale: scale)
        let maxY = pixelAligned(rect.maxY, scale: scale)
        return CGRect(
            x: minX,
            y: minY,
            width: max(minimumPixel, maxX - minX),
            height: max(minimumPixel, maxY - minY)
        )
    }

    private static func pixelAligned(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }
}

/// Device pixel grid for retained subtitle **text** artwork.
///
/// ## The 668 "double-struck text" defect this closes
///
/// The block-fill path has always aligned every rect and every page bound to
/// the device pixel grid (`SegmentTimelineStaticFillRectPolicy`, used by the
/// fill primitive pager, its union bounds and its per-primitive draw). The
/// text path never did, so at a non-integer zoom (owner packet: 63%) a glyph
/// bitmap was resampled **twice** before reaching the screen:
///
/// 1. `SubtitleTimelineStaticTextSurfaceCache.renderSurface` blits each tile
///    into the composited page at `tile.rect - bounds.minX`, a fractional
///    offset, and
/// 2. `SubtitleSegmentTrackStaticTextLayer` then draws that page at the
///    equally fractional `surface.rect`.
///
/// Measured on synthetic 63%-zoom geometry with 0.5 pt stems (the regime of
/// 15 pt Hangul stems at `displayScale` 2): stage 1 disturbed 4.8% of glyph
/// pixels with a worst channel delta of 63/255, stage 2 disturbed 6.4% with a
/// worst delta of 255/255 — a full stem duplicated into the neighbouring
/// pixel column, which is exactly "글자가 겹친 듯". With both rects snapped the
/// same measurement reports 0 disturbed pixels.
///
/// Text deliberately shares the fill's grid: a block's glyphs and that same
/// block's baked fill/stroke must round identically, otherwise snapping text
/// alone would introduce a new sub-pixel seam against its own box.
nonisolated enum SegmentTimelineStaticTextRectPolicy {
    static func pixelAlignedRect(
        _ rect: CGRect,
        displayScale: CGFloat
    ) -> CGRect {
        SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            rect,
            displayScale: displayScale
        )
    }

    /// Snaps a scalar (a layer origin, not a rect) to the same grid, so a
    /// clipping window's `.offset(x:)` cannot reintroduce the fractional
    /// phase that the rects just removed. The absolute position of the
    /// artwork is unchanged by construction: the layer subtracts this exact
    /// value from every rect it draws and adds it back as its own offset.
    static func pixelAlignedOriginX(
        _ value: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        guard value.isFinite else { return 0 }
        let scale = max(displayScale, 1)
        return (value * scale).rounded() / scale
    }
}

/// Turns a point size into the one `UIGraphicsImageRenderer` size whose backing
/// bitmap is exactly `round(points * displayScale)` pixels.
///
/// The renderer sizes its bitmap by `ceil(points * scale)`. At `displayScale` 2
/// that is exact for anything on the half-point grid, but `1/3` is not
/// representable in binary, so a 3x tile whose rect is on the third-point grid
/// came out **one pixel wider** than the rect it is drawn into (measured: 845 px
/// for a 844 px rect). A one-pixel size mismatch means the screen draw rescales
/// the glyphs by ~0.1%, which is a resample the pixel-grid work exists to
/// remove. Biasing the requested size a hair below the target pixel count makes
/// `ceil` land on that count at every scale.
nonisolated enum SegmentTimelineStaticRasterBakeSize {
    /// Sub-thousandth of a point: far below anything CoreText can place, and
    /// enough to keep `ceil` from stepping to the next pixel.
    static let ceilingBias: CGFloat = 0.001

    static func pixelCount(
        forPoints points: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        let scale = max(1, displayScale)
        guard points.isFinite else { return 1 }
        return max(1, (points * scale).rounded())
    }

    static func exactPixelSize(
        for size: CGSize,
        displayScale: CGFloat
    ) -> CGSize {
        let scale = max(1, displayScale)
        func dimension(_ points: CGFloat) -> CGFloat {
            let pixels = pixelCount(forPoints: points, displayScale: scale)
            return max(1 / scale, (pixels - ceilingBias) / scale)
        }
        return CGSize(
            width: dimension(size.width),
            height: dimension(size.height)
        )
    }
}

nonisolated enum SegmentTimelineDynamicFillOverlayPolicy {
    static func pixelAlignedOverlayRect(
        x: CGFloat,
        centerY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        displayScale: CGFloat
    ) -> CGRect {
        SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            CGRect(
                x: x,
                y: centerY - height / 2,
                width: width,
                height: height
            ),
            displayScale: displayScale
        )
    }

    static func shouldDrawDynamicFill(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        mergePreviewCandidateSegmentIDs: Set<UUID>
    ) -> Bool {
        let segmentID = segment.id
        let isActive = segmentID == activeSubtitleID ||
            segmentID == selectedSubtitleID ||
            segmentID == editingSubtitleID
        guard isActive else { return false }
        guard !segment.isGap else { return true }
        return !mergePreviewCandidateSegmentIDs.contains(segmentID)
    }
}

struct SegmentTimelineDynamicFillOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Group {
            if SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
                segment: segment,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                editingSubtitleID: editingSubtitleID,
                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs
            ) {
                Rectangle().fill(dynamicFill)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var dynamicFill: Color {
        SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        ).fill
    }
}

extension SubtitleSegmentTrackCanvasLayer: Equatable {
    static func == (
        lhs: SubtitleSegmentTrackCanvasLayer,
        rhs: SubtitleSegmentTrackCanvasLayer
    ) -> Bool {
        // The body draws `surfaces` and colors fills from the stroke-state
        // ID sets and the two aggregated-fill gates, so equality must cover
        // every draw input — not just the static render signature (mirrors
        // `SubtitleSegmentTrackStaticTextLayer`).
        lhs.staticRenderSignature == rhs.staticRenderSignature &&
            lhs.surfaces == rhs.surfaces &&
            lhs.hiddenSegmentIDs == rhs.hiddenSegmentIDs &&
            lhs.overlappingSubtitleIDs == rhs.overlappingSubtitleIDs &&
            lhs.boundaryDragAdjustedSegmentIDs == rhs.boundaryDragAdjustedSegmentIDs &&
            lhs.longPressSelectedSegmentIDs == rhs.longPressSelectedSegmentIDs &&
            lhs.showsBoundaryArrows == rhs.showsBoundaryArrows &&
            lhs.allowsTimelineEditing == rhs.allowsTimelineEditing &&
            lhs.zoomPercent == rhs.zoomPercent
    }
}

extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(
                opaque: false,
                colorMode: SubtitleSegmentStaticTextColorRenderingPolicy.fillColorMode
            )
        } else {
            self
        }
    }

    /// Same Metal-backed offscreen as `subtitleTrackDrawingGroupIfNeeded`,
    /// but composited in the display's own color space.
    ///
    /// IMPORTANT!! Glyph artwork must not composite in linear light. Every
    /// antialiased edge pixel is partial coverage, and blending that coverage
    /// linearly instead of in sRGB lifts light-on-dark timeline text by up to
    /// +50/255 at 30% coverage (computed for `#F2F2F7` on `#1C1C1E`). The
    /// result is a bright one-pixel halo on both sides of every stem, which
    /// reads as a second offset copy of the text. The retained vector scene
    /// draws its text with `CATextLayer` and therefore always composited in
    /// sRGB — this is the other half of why the pinch-time surface looked
    /// clean and the settled surface did not. Block fills keep the linear
    /// group: their appearance is owner-approved and unrelated to coverage.
    @ViewBuilder
    func subtitleTrackTextDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(
                opaque: false,
                colorMode: SubtitleSegmentStaticTextColorRenderingPolicy.colorMode
            )
        } else {
            self
        }
    }
}

/// Color space the settled subtitle text surface composites in.
///
/// Named so the contract is provable: the retained vector scene draws its
/// glyphs with `CATextLayer`, which composites in the display's own color
/// space, and the settled raster surface must match it. Antialiased glyph
/// coverage blended in linear light is not a neutral difference — it is a
/// bright halo around every stem.
nonisolated enum SubtitleSegmentStaticTextColorRenderingPolicy {
    static let colorMode: ColorRenderingMode = .nonLinear

    /// The fill surface keeps the linear group; only text changed.
    static let fillColorMode: ColorRenderingMode = .linear
}
