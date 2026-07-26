import SwiftUI
import Combine
import UIKit

struct SubtitleSegmentTrackStaticTextLayer: View, Equatable {
    let tiles: [SegmentTimelineStaticTextRasterTile]
    let surfaces: [SegmentTimelineStaticTextCompositedSurface]
    let usesWhiteMode: Bool

    static func == (
        lhs: SubtitleSegmentTrackStaticTextLayer,
        rhs: SubtitleSegmentTrackStaticTextLayer
    ) -> Bool {
        lhs.tiles == rhs.tiles &&
            lhs.surfaces == rhs.surfaces &&
            lhs.usesWhiteMode == rhs.usesWhiteMode
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            if surfaces.isEmpty {
                for tile in tiles {
                    draw(tile: tile, in: size, context: &context)
                }
            } else {
                for surface in surfaces {
                    draw(surface: surface, in: size, context: &context)
                }
            }
        }
        .subtitleTrackDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(
        tile: SegmentTimelineStaticTextRasterTile,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = tile.rect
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
        let rect = surface.rect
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
            lhs.overlappingSubtitleIDs == rhs.overlappingSubtitleIDs &&
            lhs.boundaryDragAdjustedSegmentIDs == rhs.boundaryDragAdjustedSegmentIDs &&
            lhs.longPressSelectedSegmentIDs == rhs.longPressSelectedSegmentIDs &&
            lhs.showsBoundaryArrows == rhs.showsBoundaryArrows &&
            lhs.allowsTimelineEditing == rhs.allowsTimelineEditing
    }
}

extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}
