import SwiftUI
import Testing
import UIKit

@testable import Taption

struct SegmentTimelineChromeStyleResolverTests {
    @Test func lowZoomSubtitleShadingProgressesFromFillToStroke() {
        let palette = EditorInterfaceSettings().palette

        #expect(SegmentTimelineLowZoomSubtitleShadingPolicy.fraction(zoomPercent: 100) == 0)
        #expect(SegmentTimelineLowZoomSubtitleShadingPolicy.fraction(zoomPercent: 50) == 0)
        #expect(SegmentTimelineLowZoomSubtitleShadingPolicy.fraction(zoomPercent: 25) == 0.5)
        #expect(SegmentTimelineLowZoomSubtitleShadingPolicy.fraction(zoomPercent: 0) == 1)
        #expect(
            rgba(SegmentTimelineLowZoomSubtitleShadingPolicy.color(
                fill: palette.inactiveSegmentFill,
                stroke: palette.inactiveSegmentStroke,
                zoomPercent: 50
            )) == rgba(palette.inactiveSegmentFill)
        )
        #expect(
            rgba(SegmentTimelineLowZoomSubtitleShadingPolicy.color(
                fill: palette.inactiveSegmentFill,
                stroke: palette.inactiveSegmentStroke,
                zoomPercent: 0
            )) == rgba(palette.inactiveSegmentStroke)
        )
    }

    @Test func selectedSegmentUsesHighContrastSelectedFill() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(rgba(style.fill) == rgba(palette.selectedSubtitleSegmentFill))
        #expect(rgba(style.fill) != rgba(palette.accentPrimarySoftFill))
    }

    @Test func longPressSelectionNoLongerChangesSegmentChrome() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [segment.id],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(style.lineWidth == 1)
        #expect(style.usesDashedStroke == false)
        #expect(rgba(style.fill) == rgba(palette.inactiveSegmentFill))
        #expect(rgba(style.stroke) == rgba(palette.inactiveSegmentStroke))
    }

    @Test func highlightedGapKeepsGapFillAndUsesSubtitleHighlightStroke() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "", isGap: true)
        let palette = EditorInterfaceSettings().palette
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: palette
        )

        #expect(rgba(style.fill) == rgba(palette.selectedGapFill))
        #expect(
            rgba(style.stroke)
                == rgba(palette.selectedSubtitleSegmentStroke)
        )
        #expect(style.lineWidth == 2)
    }

    @Test func staticCanvasSignatureIgnoresStrokeOnlyState() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let renderBlock = SegmentTimelineRenderBlock(
            id: segment.id,
            segment: segment,
            rect: CGRect(x: 10, y: 20, width: 120, height: 42)
        )

        let baseline = makeCanvasLayer(renderBlocks: [renderBlock]).staticRenderSignature
        let strokeOnlyChange = makeCanvasLayer(
            renderBlocks: [renderBlock],
            boundaryDragAdjustedSegmentIDs: [segment.id],
            longPressSelectedSegmentIDs: [segment.id]
        ).staticRenderSignature

        #expect(baseline == strokeOnlyChange)
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: baseline,
                current: strokeOnlyChange
            ) == nil
        )
    }

    @Test func staticCanvasSignatureIgnoresDynamicFillInputs() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let renderBlock = SegmentTimelineRenderBlock(
            id: segment.id,
            segment: segment,
            rect: CGRect(x: 10, y: 20, width: 120, height: 42)
        )

        let baseline = makeCanvasLayer(renderBlocks: [renderBlock]).staticRenderSignature
        let activeChange = makeCanvasLayer(
            renderBlocks: [renderBlock],
            activeSubtitleID: segment.id
        ).staticRenderSignature
        let selectedChange = makeCanvasLayer(
            renderBlocks: [renderBlock],
            selectedSubtitleID: segment.id
        ).staticRenderSignature
        let editingChange = makeCanvasLayer(
            renderBlocks: [renderBlock],
            editingSubtitleID: segment.id
        ).staticRenderSignature
        let geometryChange = makeCanvasLayer(
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 11, y: 20, width: 120, height: 42)
                )
            ]
        ).staticRenderSignature
        let whiteModeChange = makeCanvasLayer(
            renderBlocks: [renderBlock],
            usesWhiteMode: true
        ).staticRenderSignature
        let mergePreviewChange = makeCanvasLayer(
            renderBlocks: [renderBlock],
            mergePreviewCandidateSegmentIDs: [segment.id]
        ).staticRenderSignature

        #expect(baseline == activeChange)
        #expect(baseline == selectedChange)
        #expect(baseline == editingChange)
        #expect(baseline != geometryChange)
        #expect(baseline != whiteModeChange)
        #expect(baseline != mergePreviewChange)
    }

    @Test func dynamicFillOverlayPolicyOwnsSelectionFillOutsideStaticCanvas() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)

        #expect(SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: segment.id,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: []
        ))
        #expect(SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
            segment: gap,
            activeSubtitleID: gap.id,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: [gap.id]
        ))
        #expect(!SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
            segment: segment,
            activeSubtitleID: segment.id,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: [segment.id]
        ))
    }

    @Test func staticFillPrimitiveFactoryMatchesStaticResolverFillContract() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let mergePreview = SubtitleSegment(index: 2, start: 1, end: 2, text: "Merge")
        let gap = SubtitleSegment(index: 3, start: 2, end: 3, text: "", isGap: true)
        let palette = EditorInterfaceSettings().palette
        let renderBlocks = [
            SegmentTimelineRenderBlock(
                id: subtitle.id,
                segment: subtitle,
                rect: CGRect(x: 0, y: 0, width: 40, height: 20)
            ),
            SegmentTimelineRenderBlock(
                id: mergePreview.id,
                segment: mergePreview,
                rect: CGRect(x: 40, y: 0, width: 40, height: 20)
            ),
            SegmentTimelineRenderBlock(
                id: gap.id,
                segment: gap,
                rect: CGRect(x: 80, y: 0, width: 40, height: 20)
            )
        ]

        let primitives = SubtitleSegmentTrackStaticFillPrimitiveFactory.primitives(
            renderBlocks: renderBlocks,
            overlappingSubtitleIDs: [subtitle.id],
            boundaryDragAdjustedSegmentIDs: [subtitle.id],
            longPressSelectedSegmentIDs: [subtitle.id],
            mergePreviewCandidateSegmentIDs: [mergePreview.id],
            usesWhiteMode: false,
            showsBoundaryArrows: true,
            allowsTimelineEditing: true,
            palette: palette
        )
        let primitiveByID = Dictionary(uniqueKeysWithValues: primitives.map { ($0.id, $0) })

        #expect(primitiveByID[subtitle.id]?.fillColorSignature == staticFillSignature(
            for: subtitle,
            mergePreviewCandidateSegmentIDs: [mergePreview.id],
            palette: palette
        ))
        #expect(primitiveByID[mergePreview.id]?.fillColorSignature == staticFillSignature(
            for: mergePreview,
            mergePreviewCandidateSegmentIDs: [mergePreview.id],
            palette: palette
        ))
        #expect(primitiveByID[gap.id]?.fillColorSignature == staticFillSignature(
            for: gap,
            mergePreviewCandidateSegmentIDs: [mergePreview.id],
            palette: palette
        ))
        // The neutral border is part of the resident static GPU page in edit
        // mode. Active/overlap/trim colors remain dynamic overlays above it.
        #expect(primitiveByID[subtitle.id]?.strokeColorSignature != nil)
        #expect(primitiveByID[subtitle.id]?.strokeWidth == 1)
        #expect(primitiveByID[gap.id]?.strokeColorSignature != nil)
        #expect(primitiveByID[gap.id]?.strokeWidth == 1)
    }

    @Test func staticFillKeepsPlainInactiveFillBelowTheArrowGate() {
        // Owner directive 2026-07-26: the low-zoom aggregated background is
        // removed. Below the arrow/editing gate the subtitle block keeps the
        // same plain inactive fill as normal zoom; only the boundary stroke
        // distinguishes the low-zoom regime.
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let palette = EditorInterfaceSettings().palette
        let renderBlocks = [
            SegmentTimelineRenderBlock(
                id: subtitle.id,
                segment: subtitle,
                rect: CGRect(x: 0, y: 0, width: 40, height: 20)
            ),
            SegmentTimelineRenderBlock(
                id: gap.id,
                segment: gap,
                rect: CGRect(x: 40, y: 0, width: 40, height: 20)
            )
        ]

        let lowZoom = SubtitleSegmentTrackStaticFillPrimitiveFactory.primitives(
            renderBlocks: renderBlocks,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false,
            showsBoundaryArrows: false,
            allowsTimelineEditing: false,
            palette: palette
        )
        let normalZoom = SubtitleSegmentTrackStaticFillPrimitiveFactory.primitives(
            renderBlocks: renderBlocks,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false,
            showsBoundaryArrows: true,
            allowsTimelineEditing: true,
            palette: palette
        )
        let lowZoomByID = Dictionary(uniqueKeysWithValues: lowZoom.map { ($0.id, $0) })
        let normalByID = Dictionary(uniqueKeysWithValues: normalZoom.map { ($0.id, $0) })

        // The subtitle block keeps the plain inactive fill in both regimes
        // (no aggregated background); gap blocks keep their fill too.
        #expect(
            lowZoomByID[subtitle.id]?.fillColorSignature
                == normalByID[subtitle.id]?.fillColorSignature
        )
        #expect(
            lowZoomByID[gap.id]?.fillColorSignature
                == normalByID[gap.id]?.fillColorSignature
        )
        #expect(lowZoomByID[subtitle.id]?.strokeColorSignature != nil)
        #expect(lowZoomByID[subtitle.id]?.strokeWidth == 1)
        #expect(normalByID[subtitle.id]?.strokeColorSignature != nil)
        #expect(normalByID[subtitle.id]?.strokeWidth == 1)
    }

    @Test func staticFillRectPolicyPixelAlignsFractionalEdges() {
        let sourceRect = CGRect(x: 10.21, y: 20.37, width: 120.19, height: 42.23)

        let scale3Rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            sourceRect,
            displayScale: 3
        )
        let scale22Rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            sourceRect,
            displayScale: 2.2
        )

        #expect(isPixelAligned(scale3Rect.minX, scale: 3))
        #expect(isPixelAligned(scale3Rect.minY, scale: 3))
        #expect(isPixelAligned(scale3Rect.maxX, scale: 3))
        #expect(isPixelAligned(scale3Rect.maxY, scale: 3))
        #expect(isPixelAligned(scale22Rect.minX, scale: 2.2))
        #expect(isPixelAligned(scale22Rect.minY, scale: 2.2))
        #expect(isPixelAligned(scale22Rect.maxX, scale: 2.2))
        #expect(isPixelAligned(scale22Rect.maxY, scale: 2.2))
        #expect(scale3Rect.width > 0)
        #expect(scale22Rect.height > 0)
    }

    @Test func dynamicFillOverlayRectPixelAlignsFractionalEdges() {
        let rect = SegmentTimelineDynamicFillOverlayPolicy.pixelAlignedOverlayRect(
            x: 10.21,
            centerY: 41.485,
            width: 120.19,
            height: 42.23,
            displayScale: 3
        )

        #expect(isPixelAligned(rect.minX, scale: 3))
        #expect(isPixelAligned(rect.minY, scale: 3))
        #expect(isPixelAligned(rect.maxX, scale: 3))
        #expect(isPixelAligned(rect.maxY, scale: 3))
        #expect(rect.width > 0)
        #expect(rect.height > 0)
    }

    @Test func subtitleVisualLODTransitionsBoxToContinuousLineToFilledArea() {
        let box = SegmentTimelineSubtitleVisualLODPolicy.style(
            renderWidth: 6,
            displayScale: 2,
            segmentHeight: 20
        )
        let wideLine = SegmentTimelineSubtitleVisualLODPolicy.style(
            renderWidth: 5,
            displayScale: 2,
            segmentHeight: 20
        )
        let denseLine = SegmentTimelineSubtitleVisualLODPolicy.style(
            renderWidth: 2,
            displayScale: 2,
            segmentHeight: 20
        )
        let filled = SegmentTimelineSubtitleVisualLODPolicy.style(
            renderWidth: 0.7,
            displayScale: 2,
            segmentHeight: 20
        )

        #expect(box.mode == .box)
        #expect(wideLine.mode == .line)
        #expect(denseLine.mode == .line)
        #expect(filled.mode == .filledArea)
        #expect(denseLine.lineThickness > wideLine.lineThickness)
        #expect(wideLine.lineThickness >= 0.5)
        #expect(denseLine.lineThickness <= 2)
    }

    private func rgba(_ color: Color) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }

    private func isPixelAligned(_ value: CGFloat, scale: CGFloat) -> Bool {
        abs(value * scale - (value * scale).rounded()) < 0.000_001
    }

    private func staticFillSignature(
        for segment: SubtitleSegment,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> String {
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: palette
        )
        let color = UIColor(style.fill).resolvedColor(with: UITraitCollection.current)
        return rgbaSignature(color) + ":normal"
    }

    private func rgbaSignature(_ color: UIColor) -> String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "\(color.hash)"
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

    private func makeCanvasLayer(
        renderBlocks: [SegmentTimelineRenderBlock],
        activeSubtitleID: UUID? = nil,
        selectedSubtitleID: UUID? = nil,
        editingSubtitleID: UUID? = nil,
        overlappingSubtitleIDs: Set<UUID> = [],
        boundaryDragAdjustedSegmentIDs: Set<UUID> = [],
        longPressSelectedSegmentIDs: Set<UUID> = [],
        mergePreviewCandidateSegmentIDs: Set<UUID> = [],
        usesWhiteMode: Bool = false,
        showsBoundaryArrows: Bool = true,
        allowsTimelineEditing: Bool = true
    ) -> SubtitleSegmentTrackCanvasLayer {
        SubtitleSegmentTrackCanvasLayer(
            renderBlocks: renderBlocks,
            surfaces: [],
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode,
            showsBoundaryArrows: showsBoundaryArrows,
            allowsTimelineEditing: allowsTimelineEditing
        )
    }
}
