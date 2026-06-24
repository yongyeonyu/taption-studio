import SwiftUI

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
                return 2.3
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

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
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
        guard block.rect.minX <= size.width, block.rect.maxX >= 0 else { return }
        let path = Path(block.rect)
        let style = visualStyle(for: block.segment)
        context.fill(path, with: .color(style.fill))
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
        return BlockVisualStyle(fill: chromeStyle.fill)
    }

    struct BlockVisualStyle {
        let fill: Color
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
