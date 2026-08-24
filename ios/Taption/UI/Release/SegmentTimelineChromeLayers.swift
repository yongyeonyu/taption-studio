import SwiftUI
import Combine
import UIKit

enum SegmentTimelineChromeStyleResolver {
    static func resolve(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette,
        renderWidth: CGFloat = .greatestFiniteMagnitude,
        displayScale: CGFloat = 1,
        segmentHeight: CGFloat = 1
    ) -> SegmentTimelineChromeStyle {
        let _ = longPressSelectedSegmentIDs
        let segmentID = segment.id
        let isGap = segment.isGap
        let isOverlap = overlappingSubtitleIDs.contains(segmentID)
        let isBoundaryAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
        let isMergePreview = mergePreviewCandidateSegmentIDs.contains(segmentID)
        let packagedVisualState = SubtitleSegmentInteractionEngineAdapter.visualState(
            isSilence: isGap,
            isPlayheadContained: segmentID == activeSubtitleID,
            isSelected: segmentID == selectedSubtitleID,
            isEditing: segmentID == editingSubtitleID
        )
        let active = packagedVisualState.isHighlighted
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
                return palette.destructiveAccent.opacity(overlapStrokeOpacity)
            }
            if isBoundaryAdjusted {
                return palette.accentAlert.opacity(0.95)
            }
            if isGap {
                return packagedVisualState.usesRealSubtitleHighlightOutline
                    ? palette.selectedSubtitleSegmentStroke
                    : palette.gapStroke
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.86)
            }
            return active
                ? palette.selectedSubtitleSegmentStroke
                : palette.inactiveSegmentStroke
        }()

        // One shared width per state for every outline owner: the retained
        // vector node, this SwiftUI overlay, the localized playback highlight
        // and the interactive block's canvas chrome.
        let lineWidth: CGFloat = {
            if isOverlap || isBoundaryAdjusted {
                return SubtitleSegmentVisualContract.alertSegmentOutlineWidth
            }
            if isMergePreview {
                return SubtitleSegmentVisualContract
                    .emphasizedSegmentOutlineWidth
            }
            return SubtitleSegmentVisualContract.segmentOutlineWidth(
                isEmphasized: active
            )
        }()

        return SegmentTimelineChromeStyle(
            fill: fill,
            stroke: stroke,
            lineWidth: lineWidth,
            usesDashedStroke: isBoundaryAdjusted,
            visualLOD: SegmentTimelineSubtitleVisualLODPolicy.style(
                renderWidth: renderWidth,
                displayScale: displayScale,
                segmentHeight: segmentHeight
            )
        )
    }

}

struct SegmentTimelineChromeOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    var drawsStartEdge = true
    var drawsEndEdge = true
    /// When the retained vector node owns the base artwork it strokes the plain
    /// body outline itself and removes it inside the whole-move input callback.
    /// This page must not duplicate that outline, or the duplicate survives the
    /// move at the source frame range.
    var vectorSceneOwnsBaseArtwork = false
    /// Set only on the chrome pass that is mounted ABOVE the interactive block
    /// tiles. The editing-session target's tile covers the retained node with an
    /// opaque fill, so that node's body outline is off screen and this pass is
    /// the only surface left that can show the edit-mode selection border.
    /// Overlay passes that sit BELOW the tiles leave this false: their stroke
    /// would land under the same cover.
    var drawsEditingSessionCoveredOutline = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    private var drawsSegmentOutline: Bool {
        SubtitleLaneBasePresentationOwnerPolicy.swiftUIPageDrawsSegmentOutline(
            vectorSceneEnabled: vectorSceneOwnsBaseArtwork,
            isGap: segment.isGap,
            isOverlappingSegment: overlappingSubtitleIDs.contains(segment.id),
            isBoundaryDragAdjustedSegment:
                boundaryDragAdjustedSegmentIDs.contains(segment.id),
            isMergePreviewSegment:
                mergePreviewCandidateSegmentIDs.contains(segment.id),
            isEditingSessionCoveredSegment:
                drawsEditingSessionCoveredOutline
                && editingSubtitleID == segment.id
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let style = SegmentTimelineChromeStyleResolver.resolve(
                segment: segment,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                editingSubtitleID: editingSubtitleID,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
                longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
                palette: editorInterfaceSettings.palette,
                renderWidth: proxy.size.width,
                displayScale: displayScale,
                segmentHeight: proxy.size.height
            )
            let inset = SubtitleSegmentVisualContract.outlineStrokeInset(
                lineWidth: style.lineWidth
            )
            let minX = inset
            let maxX = max(inset, proxy.size.width - inset)
            let minY = inset
            let maxY = max(inset, proxy.size.height - inset)
            Group {
                if !drawsSegmentOutline {
                    EmptyView()
                } else {
                switch style.visualLOD.mode {
                case .box:
                    Path { path in
                        path.move(to: CGPoint(x: minX, y: minY))
                        path.addLine(to: CGPoint(x: maxX, y: minY))
                        if drawsEndEdge {
                            path.addLine(to: CGPoint(x: maxX, y: maxY))
                        } else {
                            path.move(to: CGPoint(x: maxX, y: maxY))
                        }
                        path.addLine(to: CGPoint(x: minX, y: maxY))
                        if drawsStartEdge {
                            path.addLine(to: CGPoint(x: minX, y: minY))
                        }
                    }
                    .stroke(
                        style.stroke,
                        style: StrokeStyle(
                            lineWidth: style.lineWidth,
                            dash: style.usesDashedStroke
                                ? SubtitleSegmentVisualContract.boundaryDashPattern
                                : [],
                            dashPhase: 0
                        )
                    )
                case .line:
                    Rectangle()
                        .fill(style.stroke)
                        .frame(height: style.visualLOD.lineThickness)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                case .filledArea:
                    Rectangle()
                        .stroke(
                            style.stroke,
                            lineWidth: max(1 / max(1, displayScale), style.lineWidth)
                        )
                }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleSegmentTrackViewportStaticCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let surfaces: [SegmentTimelineStaticFillSurface]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    var hiddenSegmentIDs: Set<UUID> = []
    let usesWhiteMode: Bool
    let showsBoundaryArrows: Bool
    let allowsTimelineEditing: Bool
    var zoomPercent: Int = 100
    let layerWidth: CGFloat
    let layerHeight: CGFloat
    let layerOriginX: CGFloat

    var body: some View {
        SubtitleSegmentTrackCanvasLayer(
            renderBlocks: renderBlocks,
            surfaces: surfaces,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            hiddenSegmentIDs: hiddenSegmentIDs,
            usesWhiteMode: usesWhiteMode,
            showsBoundaryArrows: showsBoundaryArrows,
            allowsTimelineEditing: allowsTimelineEditing,
            zoomPercent: zoomPercent
        )
        .equatable()
        .frame(width: layerWidth, height: layerHeight)
        .clipped()
        .offset(x: layerOriginX)
    }
}

struct SubtitleSegmentTrackCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let surfaces: [SegmentTimelineStaticFillSurface]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    var hiddenSegmentIDs: Set<UUID> = []
    let usesWhiteMode: Bool
    let showsBoundaryArrows: Bool
    let allowsTimelineEditing: Bool
    var zoomPercent: Int = 100
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var staticRenderSignature: SegmentTimelineStaticRenderSignature {
        SegmentTimelineStaticRenderSignature.make(
            renderBlocks: renderBlocks,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            if !hiddenSegmentIDs.isEmpty {
                for block in orderedBlocks
                where !hiddenSegmentIDs.contains(block.segment.id) {
                    draw(block: block, in: size, context: &context)
                }
            } else if surfaces.isEmpty {
                for block in orderedBlocks {
                    draw(block: block, in: size, context: &context)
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
        let fillRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            block.rect,
            displayScale: displayScale
        )
        guard fillRect.minX <= size.width, fillRect.maxX >= 0 else { return }
        let style = visualStyle(
            for: block.segment,
            renderWidth: fillRect.width,
            segmentHeight: fillRect.height
        )
        let drawRect: CGRect = style.visualLOD.mode == .line
            ? CGRect(
                x: fillRect.minX,
                y: fillRect.midY - style.visualLOD.lineThickness / 2,
                width: fillRect.width,
                height: style.visualLOD.lineThickness
            )
            : fillRect
        let path = Path(drawRect)
        let fill: Color
        if style.visualLOD.mode == .line, !block.segment.isGap {
            fill = editorInterfaceSettings.palette.inactiveSegmentStroke
        } else if SegmentTimelineLowZoomVisibilityPolicy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: showsBoundaryArrows,
            allowsTimelineEditing: allowsTimelineEditing,
            isGap: block.segment.isGap,
            isMergePreview: mergePreviewCandidateSegmentIDs.contains(block.segment.id)
        ) {
            fill = editorInterfaceSettings.palette.lowZoomAggregatedSubtitleFill
        } else {
            fill = SegmentTimelineLowZoomSubtitleShadingPolicy.color(
                fill: style.fill,
                stroke: editorInterfaceSettings.palette.inactiveSegmentStroke,
                zoomPercent: zoomPercent
            )
        }
        context.fill(path, with: .color(fill))
        if (!allowsTimelineEditing || style.visualLOD.mode == .line), !block.segment.isGap {
            let boundaryWidth = 1 / max(1, displayScale)
            let boundaryRect = drawRect.insetBy(
                dx: boundaryWidth / 2,
                dy: boundaryWidth / 2
            )
            if boundaryRect.width > 0, boundaryRect.height > 0 {
                context.stroke(
                    Path(boundaryRect),
                    with: .color(editorInterfaceSettings.palette.inactiveSegmentStroke),
                    lineWidth: boundaryWidth
                )
            }
        }
        // ui11 parity (review A7): the rasterized path bakes grouped-run
        // separators; the per-block fallback must draw them too or grouped
        // bands flash separator-less until the surface lands.
        if !block.internalSeparatorXs.isEmpty {
            let separatorWidth = 1 / max(1, displayScale)
            let separatorColor = editorInterfaceSettings.palette.appBackground.opacity(0.92)
            for separatorX in block.internalSeparatorXs where separatorX.isFinite {
                let separatorRect = CGRect(
                    x: separatorX - separatorWidth / 2,
                    y: fillRect.minY,
                    width: separatorWidth,
                    height: fillRect.height
                )
                context.fill(Path(separatorRect), with: .color(separatorColor))
            }
        }
    }

    private func draw(
        surface: SegmentTimelineStaticFillSurface,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            surface.rect,
            displayScale: displayScale
        )
        guard rect.minX <= size.width, rect.maxX >= 0 else { return }
        let image = Image(decorative: surface.cgImage, scale: surface.scale, orientation: .up)
        context.draw(image, in: rect)
    }

    private func visualStyle(
        for segment: SubtitleSegment,
        renderWidth: CGFloat,
        segmentHeight: CGFloat
    ) -> BlockVisualStyle {
        let chromeStyle = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette,
            renderWidth: renderWidth,
            displayScale: displayScale,
            segmentHeight: segmentHeight
        )
        return BlockVisualStyle(fill: chromeStyle.fill, visualLOD: chromeStyle.visualLOD)
    }

    struct BlockVisualStyle {
        let fill: Color
        let visualLOD: SegmentTimelineSubtitleVisualLODStyle
    }
}
