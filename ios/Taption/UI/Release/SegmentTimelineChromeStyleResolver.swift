import SwiftUI
import UIKit

struct SegmentTimelineChromeStyle {
    static let boundaryAdjustedDashLength: CGFloat = 4
    static let boundaryAdjustedDashGapLength: CGFloat = 3

    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let usesDashedStroke: Bool

    static var boundaryAdjustedDashPattern: [CGFloat] {
        [boundaryAdjustedDashLength, boundaryAdjustedDashGapLength]
    }
}

enum SegmentTimelineChromeStyleResolver {
    static func resolve(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        restoredLastEditedSubtitleID: UUID? = nil,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> SegmentTimelineChromeStyle {
        let _ = longPressSelectedSegmentIDs
        let segmentID = segment.id
        let isGap = segment.isGap
        let isOverlap = overlappingSubtitleIDs.contains(segmentID)
        let isBoundaryAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
        let isMergePreview = mergePreviewCandidateSegmentIDs.contains(segmentID)
        let isRestoredLastEdited = segmentID == restoredLastEditedSubtitleID
        let active = isActive(
            segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID
        )
        let overlapStrokeOpacity: CGFloat = segmentID == selectedSubtitleID ? 1.0 : 0.5

        let fill: Color = {
            if isGap {
                return active ? palette.selectedGapFill : palette.panelBackgroundAlt.opacity(0.56)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.50)
            }
            return active
                ? palette.selectedSubtitleSegmentFill
                : palette.inactiveSegmentFill
        }()

        let stroke: Color = {
            if isOverlap {
                return Color.red.opacity(overlapStrokeOpacity)
            }
            if isBoundaryAdjusted {
                return (
                    palette.isWhiteModeEnabled
                        ? palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            }
            if isRestoredLastEdited {
                return Color(red: 1.0, green: 0.05, blue: 0.05).opacity(0.98)
            }
            if isGap {
                return active ? palette.selectedGapStroke : palette.gapStroke
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.86)
            }
            return active
                ? palette.accentPrimaryStroke
                : palette.inactiveSegmentStroke
        }()

        let lineWidth: CGFloat = {
            if isOverlap || isBoundaryAdjusted {
                return 2
            }
            if isRestoredLastEdited {
                return 2.6
            }
            if isMergePreview {
                return 2
            }
            return active ? 2 : 1
        }()

        return SegmentTimelineChromeStyle(
            fill: fill,
            stroke: stroke,
            lineWidth: lineWidth,
            usesDashedStroke: isBoundaryAdjusted
        )
    }

    private static func isActive(
        _ segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?
    ) -> Bool {
        segment.id == activeSubtitleID ||
            segment.id == selectedSubtitleID ||
            segment.id == editingSubtitleID
    }
}

struct SegmentTimelineChromeOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let restoredLastEditedSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )

        Group {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        style.stroke,
                        style: StrokeStyle(
                            lineWidth: style.lineWidth,
                            dash: SegmentTimelineChromeStyle.boundaryAdjustedDashPattern,
                            dashPhase: 0
                        )
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(style.stroke, lineWidth: style.lineWidth)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleSegmentTrackCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let restoredLastEditedSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            for block in orderedBlocks {
                draw(block: block, in: size, context: &context)
            }
        }
        .subtitleTrackDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var orderedBlocks: [SegmentTimelineRenderBlock] {
        guard !mergePreviewCandidateSegmentIDs.isEmpty else { return renderBlocks }
        var regularBlocks: [SegmentTimelineRenderBlock] = []
        var mergePreviewBlocks: [SegmentTimelineRenderBlock] = []
        regularBlocks.reserveCapacity(renderBlocks.count)
        mergePreviewBlocks.reserveCapacity(min(renderBlocks.count, mergePreviewCandidateSegmentIDs.count))

        for renderBlock in renderBlocks {
            if mergePreviewCandidateSegmentIDs.contains(renderBlock.segment.id) {
                mergePreviewBlocks.append(renderBlock)
            } else {
                regularBlocks.append(renderBlock)
            }
        }
        return regularBlocks + mergePreviewBlocks
    }

    private func draw(
        block: SegmentTimelineRenderBlock,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let scale = max(1, displayScale)
        let fillRect = Self.pixelAlignedFillRect(block.rect, scale: scale)
        guard fillRect.minX <= size.width,
              fillRect.maxX >= 0,
              fillRect.width > 0,
              fillRect.height > 0 else {
            return
        }
        let path = Path(fillRect)
        let style = visualStyle(for: block.segment)
        context.fill(path, with: .color(style.fill))
        let strokeInset = style.lineWidth / 2
        let strokeRect = Self.pixelAlignedStrokeRect(
            fillRect.insetBy(dx: strokeInset, dy: strokeInset),
            scale: scale
        )
        guard strokeRect.width > 0, strokeRect.height > 0 else { return }
        let strokeStyle = StrokeStyle(
            lineWidth: style.lineWidth,
            dash: style.usesDashedStroke ? SegmentTimelineChromeStyle.boundaryAdjustedDashPattern : [],
            dashPhase: 0
        )
        context.stroke(Path(strokeRect), with: .color(style.stroke), style: strokeStyle)
    }

    private func visualStyle(for segment: SubtitleSegment) -> BlockVisualStyle {
        let chromeStyle = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )
        return BlockVisualStyle(
            fill: chromeStyle.fill.timelineOpaqueComposited(
                over: editorInterfaceSettings.palette.panelBackground
            ),
            stroke: chromeStyle.stroke,
            lineWidth: chromeStyle.lineWidth,
            usesDashedStroke: chromeStyle.usesDashedStroke
        )
    }

    private static func pixelAlignedFillRect(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let resolvedScale = max(1, scale)
        let pixel = 1 / resolvedScale
        let minX = floor(rect.minX * resolvedScale) / resolvedScale
        let minY = floor(rect.minY * resolvedScale) / resolvedScale
        let maxX = ceil(rect.maxX * resolvedScale) / resolvedScale
        let maxY = ceil(rect.maxY * resolvedScale) / resolvedScale
        return CGRect(
            x: minX,
            y: minY,
            width: max(pixel, maxX - minX),
            height: max(pixel, maxY - minY)
        )
    }

    private static func pixelAlignedStrokeRect(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let resolvedScale = max(1, scale)
        let minX = round(rect.minX * resolvedScale) / resolvedScale
        let minY = round(rect.minY * resolvedScale) / resolvedScale
        let maxX = round(rect.maxX * resolvedScale) / resolvedScale
        let maxY = round(rect.maxY * resolvedScale) / resolvedScale
        return CGRect(
            x: min(minX, maxX),
            y: min(minY, maxY),
            width: abs(maxX - minX),
            height: abs(maxY - minY)
        )
    }

    struct BlockVisualStyle {
        let fill: Color
        let stroke: Color
        let lineWidth: CGFloat
        let usesDashedStroke: Bool
    }
}

private extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}

private extension Color {
    func timelineOpaqueComposited(over background: Color) -> Color {
        guard let foregroundRGBA = UIColor(self).timelineRGBA,
              let backgroundRGBA = UIColor(background).timelineRGBA else {
            return self
        }
        let foregroundAlpha = foregroundRGBA.alpha
        let backgroundAlpha = backgroundRGBA.alpha
        let outputAlpha = foregroundAlpha + backgroundAlpha * (1 - foregroundAlpha)
        guard outputAlpha > 0 else {
            return Color(red: 0, green: 0, blue: 0)
        }
        let red = (
            foregroundRGBA.red * foregroundAlpha
                + backgroundRGBA.red * backgroundAlpha * (1 - foregroundAlpha)
        ) / outputAlpha
        let green = (
            foregroundRGBA.green * foregroundAlpha
                + backgroundRGBA.green * backgroundAlpha * (1 - foregroundAlpha)
        ) / outputAlpha
        let blue = (
            foregroundRGBA.blue * foregroundAlpha
                + backgroundRGBA.blue * backgroundAlpha * (1 - foregroundAlpha)
        ) / outputAlpha
        return Color(red: red, green: green, blue: blue)
    }
}

private extension UIColor {
    var timelineRGBA: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)? {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return nil
        }
        return (red, green, blue, alpha)
    }
}
