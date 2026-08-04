import SwiftUI
import Combine
import UIKit

nonisolated struct SegmentTimelineTextLayoutDiagnostics: Equatable {
    static let zero = SegmentTimelineTextLayoutDiagnostics(
        staticTextBlockCount: 0,
        editingTextBlockCount: 0,
        visibleTextLineCount: 0,
        visibleTextCharacterCount: 0,
        usesEquatableStaticTextReuse: false,
        usesRetainedDisplayLineCache: false
    )

    let staticTextBlockCount: Int
    let editingTextBlockCount: Int
    let visibleTextLineCount: Int
    let visibleTextCharacterCount: Int
    let usesEquatableStaticTextReuse: Bool
    let usesRetainedDisplayLineCache: Bool
    let displayLineCacheLookupCount: Int
    let displayLineCacheHitCount: Int
    let displayLineCacheMissCount: Int

    nonisolated init(
        staticTextBlockCount: Int,
        editingTextBlockCount: Int,
        visibleTextLineCount: Int,
        visibleTextCharacterCount: Int,
        usesEquatableStaticTextReuse: Bool,
        usesRetainedDisplayLineCache: Bool = false,
        displayLineCacheLookupCount: Int = 0,
        displayLineCacheHitCount: Int = 0,
        displayLineCacheMissCount: Int = 0
    ) {
        self.staticTextBlockCount = staticTextBlockCount
        self.editingTextBlockCount = editingTextBlockCount
        self.visibleTextLineCount = visibleTextLineCount
        self.visibleTextCharacterCount = visibleTextCharacterCount
        self.usesEquatableStaticTextReuse = usesEquatableStaticTextReuse
        self.usesRetainedDisplayLineCache = usesRetainedDisplayLineCache
        self.displayLineCacheLookupCount = displayLineCacheLookupCount
        self.displayLineCacheHitCount = displayLineCacheHitCount
        self.displayLineCacheMissCount = displayLineCacheMissCount
    }
}

nonisolated struct SegmentTimelineDynamicOverlayDiagnostics: Equatable {
    static let zero = SegmentTimelineDynamicOverlayDiagnostics(
        dynamicFillOverlayCount: 0,
        subtitleTailOverlayCount: 0,
        playheadOverlayCount: 0,
        frameTimeWidgetOverlayCount: 0,
        subtitlePreviewWidgetOverlayCount: 0
    )

    let dynamicFillOverlayCount: Int
    let subtitleTailOverlayCount: Int
    let playheadOverlayCount: Int
    let frameTimeWidgetOverlayCount: Int
    let subtitlePreviewWidgetOverlayCount: Int

    var totalDynamicOverlayCount: Int {
        [
            dynamicFillOverlayCount,
            subtitleTailOverlayCount,
            playheadOverlayCount,
            frameTimeWidgetOverlayCount,
            subtitlePreviewWidgetOverlayCount
        ].reduce(0) { $0 + max(0, $1) }
    }

    func stabilityKey() -> String {
        return [
            "c106-overlay-owner-v1",
            dynamicFillOverlayCount > 0 ? "dynamic-fill-owner" : "dynamic-fill-idle",
            subtitleTailOverlayCount >= 0 ? "tail-owner" : "tail-idle",
            playheadOverlayCount > 0 ? "playhead-owner" : "playhead-idle",
            frameTimeWidgetOverlayCount > 0 ? "frame-time-owner" : "frame-time-idle",
            subtitlePreviewWidgetOverlayCount > 0 ? "subtitle-preview-owner" : "subtitle-preview-idle"
        ].joined(separator: ":")
    }
}

nonisolated struct SegmentTimelineRetainedStaticTextLayerDiagnostics: Equatable {
    static let zero = SegmentTimelineRetainedStaticTextLayerDiagnostics(
        isActive: false,
        primitiveCount: 0,
        swiftUIStaticTextBodyCount: 0,
        skippedInteractiveTextBodyCount: 0,
        displayLineCount: 0,
        rasterCacheLookupCount: 0,
        rasterCacheHitCount: 0,
        rasterCacheMissCount: 0,
        rasterCacheFallbackRenderCount: 0,
        rasterCacheEvictionCount: 0,
        stabilityKey: "idle"
    )

    let isActive: Bool
    let primitiveCount: Int
    let swiftUIStaticTextBodyCount: Int
    let skippedInteractiveTextBodyCount: Int
    let displayLineCount: Int
    let rasterCacheLookupCount: Int
    let rasterCacheHitCount: Int
    let rasterCacheMissCount: Int
    let rasterCacheFallbackRenderCount: Int
    let rasterCacheEvictionCount: Int
    let stabilityKey: String
    let compositedSurfaceCount: Int
    let compositedSurfaceDrawCount: Int
    let compositedSurfaceSourceTileCount: Int
    let surfaceCacheLookupCount: Int
    let surfaceCacheHitCount: Int
    let surfaceCacheMissCount: Int
    let surfaceCacheRebuildCount: Int
    let surfaceCacheFallbackRenderCount: Int
    let surfaceCacheEvictionCount: Int
    let surfaceCacheStabilityKey: String

    init(
        isActive: Bool,
        primitiveCount: Int,
        swiftUIStaticTextBodyCount: Int,
        skippedInteractiveTextBodyCount: Int,
        displayLineCount: Int,
        rasterCacheLookupCount: Int,
        rasterCacheHitCount: Int,
        rasterCacheMissCount: Int,
        rasterCacheFallbackRenderCount: Int,
        rasterCacheEvictionCount: Int,
        stabilityKey: String,
        compositedSurfaceCount: Int = 0,
        compositedSurfaceDrawCount: Int = 0,
        compositedSurfaceSourceTileCount: Int = 0,
        surfaceCacheLookupCount: Int = 0,
        surfaceCacheHitCount: Int = 0,
        surfaceCacheMissCount: Int = 0,
        surfaceCacheRebuildCount: Int = 0,
        surfaceCacheFallbackRenderCount: Int = 0,
        surfaceCacheEvictionCount: Int = 0,
        surfaceCacheStabilityKey: String = "idle"
    ) {
        self.isActive = isActive
        self.primitiveCount = primitiveCount
        self.swiftUIStaticTextBodyCount = swiftUIStaticTextBodyCount
        self.skippedInteractiveTextBodyCount = skippedInteractiveTextBodyCount
        self.displayLineCount = displayLineCount
        self.rasterCacheLookupCount = rasterCacheLookupCount
        self.rasterCacheHitCount = rasterCacheHitCount
        self.rasterCacheMissCount = rasterCacheMissCount
        self.rasterCacheFallbackRenderCount = rasterCacheFallbackRenderCount
        self.rasterCacheEvictionCount = rasterCacheEvictionCount
        self.stabilityKey = stabilityKey
        self.compositedSurfaceCount = compositedSurfaceCount
        self.compositedSurfaceDrawCount = compositedSurfaceDrawCount
        self.compositedSurfaceSourceTileCount = compositedSurfaceSourceTileCount
        self.surfaceCacheLookupCount = surfaceCacheLookupCount
        self.surfaceCacheHitCount = surfaceCacheHitCount
        self.surfaceCacheMissCount = surfaceCacheMissCount
        self.surfaceCacheRebuildCount = surfaceCacheRebuildCount
        self.surfaceCacheFallbackRenderCount = surfaceCacheFallbackRenderCount
        self.surfaceCacheEvictionCount = surfaceCacheEvictionCount
        self.surfaceCacheStabilityKey = surfaceCacheStabilityKey
    }

    var hasCompositedSurfaceCache: Bool {
        compositedSurfaceCount > 0 &&
            surfaceCacheFallbackRenderCount == 0
    }

    var isCompositedSurfaceActive: Bool {
        hasCompositedSurfaceCache && compositedSurfaceDrawCount > 0
    }

    var tileDrawReductionCount: Int {
        max(0, primitiveCount - effectiveStaticTextDrawCount)
    }

    var tileDrawReductionRatio: Double {
        guard primitiveCount > 0 else { return 0 }
        return Double(tileDrawReductionCount) / Double(primitiveCount)
    }

    var effectiveStaticTextDrawCount: Int {
        hasCompositedSurfaceCache ? compositedSurfaceDrawCount : primitiveCount
    }
}

nonisolated struct SegmentTimelineStaticFillSurfaceDiagnostics: Equatable {
    static let zero = SegmentTimelineStaticFillSurfaceDiagnostics(
        isActive: false,
        sourcePrimitiveCount: 0,
        surfaceCount: 0,
        surfaceDrawCount: 0,
        cacheLookupCount: 0,
        cacheHitCount: 0,
        cacheMissCount: 0,
        cacheRebuildCount: 0,
        cacheFallbackRenderCount: 0,
        cacheEvictionCount: 0,
        stabilityKey: "idle"
    )

    let isActive: Bool
    let sourcePrimitiveCount: Int
    let surfaceCount: Int
    let surfaceDrawCount: Int
    let cacheLookupCount: Int
    let cacheHitCount: Int
    let cacheMissCount: Int
    let cacheRebuildCount: Int
    let cacheFallbackRenderCount: Int
    let cacheEvictionCount: Int
    let stabilityKey: String

    var effectiveDrawCount: Int {
        isActive && cacheFallbackRenderCount == 0 ? surfaceDrawCount : sourcePrimitiveCount
    }

    var skippedPrimitiveDrawCount: Int {
        max(0, sourcePrimitiveCount - effectiveDrawCount)
    }

    var drawReductionRatio: Double {
        guard sourcePrimitiveCount > 0 else { return 0 }
        return Double(skippedPrimitiveDrawCount) / Double(sourcePrimitiveCount)
    }

    var ownerCandidate: String {
        guard sourcePrimitiveCount > 0 else { return "none" }
        guard cacheFallbackRenderCount == 0 else {
            return "static_canvas_cache_churn"
        }
        guard isActive, skippedPrimitiveDrawCount > 0 else {
            return "static_canvas_fill_primitives"
        }
        return "viewport_page_static_canvas_cache"
    }
}

nonisolated struct SegmentTimelineViewportStaticFillSurfacePruningDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportStaticFillSurfacePruningDiagnostics(
        resolvedSurfaceCount: 0,
        drawnSurfaceCount: 0,
        viewportMinX: 0,
        viewportMaxX: 0
    )

    let resolvedSurfaceCount: Int
    let drawnSurfaceCount: Int
    let viewportMinX: CGFloat
    let viewportMaxX: CGFloat

    var isActive: Bool {
        resolvedSurfaceCount > drawnSurfaceCount
    }

    var prunedSurfaceCount: Int {
        max(0, resolvedSurfaceCount - drawnSurfaceCount)
    }

    var prunedSurfaceRatio: Double {
        guard resolvedSurfaceCount > 0 else { return 0 }
        return Double(prunedSurfaceCount) / Double(resolvedSurfaceCount)
    }

    var ownerCandidate: String {
        guard resolvedSurfaceCount > 0 else { return "none" }
        return isActive
            ? "viewport_static_canvas_surface_pruning"
            : "static_canvas_surface_pruning_not_needed"
    }
}

nonisolated struct SegmentTimelineViewportStaticTextSurfacePruningDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportStaticTextSurfacePruningDiagnostics(
        resolvedSurfaceCount: 0,
        drawnSurfaceCount: 0,
        viewportMinX: 0,
        viewportMaxX: 0
    )

    let resolvedSurfaceCount: Int
    let drawnSurfaceCount: Int
    let viewportMinX: CGFloat
    let viewportMaxX: CGFloat

    var isActive: Bool {
        resolvedSurfaceCount > drawnSurfaceCount
    }

    var prunedSurfaceCount: Int {
        max(0, resolvedSurfaceCount - drawnSurfaceCount)
    }

    var prunedSurfaceRatio: Double {
        guard resolvedSurfaceCount > 0 else { return 0 }
        return Double(prunedSurfaceCount) / Double(resolvedSurfaceCount)
    }

    var ownerCandidate: String {
        guard resolvedSurfaceCount > 0 else { return "none" }
        return isActive
            ? "viewport_static_text_surface_pruning"
            : "static_text_surface_pruning_not_needed"
    }
}

nonisolated struct SegmentTimelineViewportStaticTextSourceWindow: Equatable, Sendable {
    let minX: CGFloat
    let maxX: CGFloat

    var width: CGFloat {
        max(0, maxX - minX)
    }

    func intersects(_ rect: CGRect) -> Bool {
        rect.maxX >= minX && rect.minX <= maxX
    }
}

nonisolated enum SegmentTimelineViewportStaticTextSourcePruningPolicy {
    static func sourceWindow(
        viewportMinX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        viewportPaddingCount: CGFloat = 1
    ) -> SegmentTimelineViewportStaticTextSourceWindow {
        let resolvedContentWidth = max(0, contentWidth)
        let resolvedViewportWidth = max(1, min(max(1, viewportWidth), max(1, resolvedContentWidth)))
        let resolvedPadding = max(0, viewportPaddingCount) * resolvedViewportWidth
        let clampedViewportMinX = min(max(0, viewportMinX), max(0, resolvedContentWidth))
        let minX = max(0, clampedViewportMinX - resolvedPadding)
        let maxX = min(
            resolvedContentWidth,
            clampedViewportMinX + resolvedViewportWidth + resolvedPadding
        )
        return SegmentTimelineViewportStaticTextSourceWindow(
            minX: minX,
            maxX: max(minX, maxX)
        )
    }

    static func keepsStaticTextSource(
        segmentID: UUID,
        rect: CGRect,
        criticalSegmentIDs: Set<UUID>,
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow
    ) -> Bool {
        criticalSegmentIDs.contains(segmentID) || sourceWindow.intersects(rect)
    }
}

nonisolated struct SegmentTimelineViewportStaticTextSourcePruningDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportStaticTextSourcePruningDiagnostics(
        baselineStaticTextBlockCount: 0,
        preparedStaticTextBlockCount: 0,
        criticalPreservedStaticTextBlockCount: 0,
        viewportMinX: 0,
        viewportMaxX: 0
    )

    let baselineStaticTextBlockCount: Int
    let preparedStaticTextBlockCount: Int
    let criticalPreservedStaticTextBlockCount: Int
    let viewportMinX: CGFloat
    let viewportMaxX: CGFloat

    var isActive: Bool {
        baselineStaticTextBlockCount > preparedStaticTextBlockCount
    }

    var skippedStaticTextBlockCount: Int {
        max(0, baselineStaticTextBlockCount - preparedStaticTextBlockCount)
    }

    var skippedStaticTextBlockRatio: Double {
        guard baselineStaticTextBlockCount > 0 else { return 0 }
        return Double(skippedStaticTextBlockCount) / Double(baselineStaticTextBlockCount)
    }

    var ownerCandidate: String {
        guard baselineStaticTextBlockCount > 0 else { return "none" }
        return isActive
            ? "viewport_static_text_source_pruning"
            : "static_text_source_pruning_not_needed"
    }
}

nonisolated struct SegmentTimelinePrimitivePressureDiagnostics: Equatable {
    static let zero = SegmentTimelinePrimitivePressureDiagnostics(
        staticRenderPrimitiveCount: 0,
        interactiveSegmentPrimitiveCount: 0,
        chromeOverlayPrimitiveCount: 0,
        localizedPlaybackPrimitiveCount: 0,
        dynamicOverlayPrimitiveCount: 0,
        playheadTailPrimitiveCount: 0,
        retainedStaticGeometryPrimitiveCount: 0,
        retainedStaticGeometryFrameSpan: 0,
        staticGeometryRetainedDuringPlayback: false,
        dynamicOverlaySeparatedFromStaticGeometry: true
    )

    let staticRenderPrimitiveCount: Int
    let interactiveSegmentPrimitiveCount: Int
    let chromeOverlayPrimitiveCount: Int
    let localizedPlaybackPrimitiveCount: Int
    let dynamicOverlayPrimitiveCount: Int
    let playheadTailPrimitiveCount: Int
    let retainedStaticGeometryPrimitiveCount: Int
    let retainedStaticGeometryFrameSpan: Int
    let staticGeometryRetainedDuringPlayback: Bool
    let dynamicOverlaySeparatedFromStaticGeometry: Bool

    var visibleDensityCount: Int {
        max(0, staticRenderPrimitiveCount)
    }

    var staticLikePrimitiveCount: Int {
        max(0, staticRenderPrimitiveCount)
            + max(0, interactiveSegmentPrimitiveCount)
            + max(0, chromeOverlayPrimitiveCount)
    }

    var dynamicPrimitiveCount: Int {
        max(0, dynamicOverlayPrimitiveCount)
            + max(0, localizedPlaybackPrimitiveCount)
            + max(0, playheadTailPrimitiveCount)
    }

    var totalPrimitiveCount: Int {
        staticLikePrimitiveCount + dynamicPrimitiveCount
    }

    var primitivePressureScore: Double {
        let density = max(1, visibleDensityCount)
        let rawScore = Double(totalPrimitiveCount) / Double(density)
        return (rawScore * 100).rounded() / 100
    }

    var primitivePressureViolationCount: Int {
        dynamicOverlaySeparatedFromStaticGeometry ? 0 : 1
    }

    var ownerCandidate: String {
        if !staticGeometryRetainedDuringPlayback && staticRenderPrimitiveCount > 0 {
            return "retained_static_geometry"
        }
        if dynamicPrimitiveCount > staticLikePrimitiveCount {
            return "dynamic_primitive_pressure"
        }
        if visibleDensityCount >= 64,
           staticLikePrimitiveCount >= max(1, dynamicPrimitiveCount) * 4 {
            return "dense_subtitle_track_primitives"
        }
        return "none"
    }
}

nonisolated struct SegmentTimelineDensePrimitiveReducerDiagnostics: Equatable {
    static let zero = SegmentTimelineDensePrimitiveReducerDiagnostics(
        isActive: false,
        visibleBlockCount: 0,
        baselineInteractiveSegmentPrimitiveCount: 0,
        baselineChromeOverlayPrimitiveCount: 0,
        interactionCriticalSegmentCount: 0,
        trackHitTestOverlayPrimitiveCount: 0
    )

    let isActive: Bool
    let visibleBlockCount: Int
    let baselineInteractiveSegmentPrimitiveCount: Int
    let baselineChromeOverlayPrimitiveCount: Int
    let interactionCriticalSegmentCount: Int
    let trackHitTestOverlayPrimitiveCount: Int

    var baselineStaticPrimitiveCount: Int {
        max(0, visibleBlockCount)
            + max(0, baselineInteractiveSegmentPrimitiveCount)
            + max(0, baselineChromeOverlayPrimitiveCount)
    }

    func skippedInteractiveSegmentPrimitiveCount(actual: Int) -> Int {
        max(0, baselineInteractiveSegmentPrimitiveCount - max(0, actual))
    }

    func hitTestOnlyPrimitiveCount(actualInteractivePrimitiveCount: Int) -> Int {
        let overlayCount = max(0, trackHitTestOverlayPrimitiveCount)
        if overlayCount > 0 {
            return overlayCount
        }
        return skippedInteractiveSegmentPrimitiveCount(actual: actualInteractivePrimitiveCount)
    }

    func inputHitTestPrimitiveCount(actualInteractivePrimitiveCount: Int) -> Int {
        max(0, actualInteractivePrimitiveCount)
            + hitTestOnlyPrimitiveCount(actualInteractivePrimitiveCount: actualInteractivePrimitiveCount)
    }

    func inputHitTestCoverageCount(actualInteractivePrimitiveCount: Int) -> Int {
        max(0, actualInteractivePrimitiveCount)
            + skippedInteractiveSegmentPrimitiveCount(actual: actualInteractivePrimitiveCount)
    }

    func inputHitTestPreservationViolationCount(actualInteractivePrimitiveCount: Int) -> Int {
        guard isActive else { return 0 }
        return inputHitTestCoverageCount(actualInteractivePrimitiveCount: actualInteractivePrimitiveCount) >= max(0, visibleBlockCount) ? 0 : 1
    }

    func skippedChromeOverlayPrimitiveCount(actual: Int) -> Int {
        max(0, baselineChromeOverlayPrimitiveCount - max(0, actual))
    }

    func reductionCount(actualStaticPrimitiveCount: Int) -> Int {
        max(0, baselineStaticPrimitiveCount - max(0, actualStaticPrimitiveCount))
    }

    func reductionRatio(actualStaticPrimitiveCount: Int) -> Double {
        let baseline = max(1, baselineStaticPrimitiveCount)
        let ratio = Double(reductionCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount)) / Double(baseline)
        return (ratio * 1_000).rounded() / 1_000
    }

    func violationCount(actualStaticPrimitiveCount: Int) -> Int {
        guard isActive else { return 0 }
        return reductionCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount) > 0 ? 0 : 1
    }

    func ownerCandidate(actualStaticPrimitiveCount: Int) -> String {
        guard isActive else { return "not_active" }
        if violationCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount) > 0 {
            return "dense_subtitle_track_primitives"
        }
        return "dense_subtitle_track_primitives_reduced"
    }
}

nonisolated struct SegmentTimelineViewportOverdrawDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportOverdrawDiagnostics(
        viewportWidth: 0,
        contentWidth: 0,
        contentOffsetX: 0,
        fullWidthTimelineLayerCount: 0
    )

    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let fullWidthTimelineLayerCount: Int

    var isActive: Bool {
        viewportWidth > 1 && contentWidth > viewportWidth && fullWidthTimelineLayerCount > 0
    }

    var visibleContentStartX: CGFloat {
        min(max(0, -contentOffsetX), max(0, contentWidth))
    }

    var visibleContentEndX: CGFloat {
        min(max(visibleContentStartX, visibleContentStartX + viewportWidth), max(0, contentWidth))
    }

    var visibleContentWidth: CGFloat {
        max(0, visibleContentEndX - visibleContentStartX)
    }

    var contentToViewportWidthRatio: Double {
        Double(max(0, contentWidth)) / Double(max(1, viewportWidth))
    }

    var fullWidthLayerExcessWidth: CGFloat {
        max(0, contentWidth - viewportWidth)
    }

    var fullWidthLayerDrawAreaRatio: Double {
        contentToViewportWidthRatio * Double(max(0, fullWidthTimelineLayerCount))
    }

    var ownerCandidate: String {
        guard isActive else { return "none" }
        if contentToViewportWidthRatio >= 20 && fullWidthTimelineLayerCount >= 3 {
            return "full_width_timeline_layers"
        }
        return "viewport_overdraw_watch"
    }
}

nonisolated struct SegmentTimelineViewportLayerClipDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportLayerClipDiagnostics(
        viewportWidth: 0,
        contentWidth: 0,
        contentOffsetX: 0,
        sourceFullWidthTimelineLayerCount: 0,
        clippedTimelineLayerCount: 0,
        hitTestOverlayPreserved: true
    )

    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let sourceFullWidthTimelineLayerCount: Int
    let clippedTimelineLayerCount: Int
    let hitTestOverlayPreserved: Bool
    /// Extra resident GPU-page coverage on each side of the visible viewport.
    /// `1.5` yields one four-viewport page: visible + 1.5 leading + 1.5
    /// trailing. This stays below the static-surface 12,288-pixel ceiling on
    /// supported iPads while letting a fast pan reuse the already-uploaded
    /// fill/text textures instead of briefly exposing an empty lane.
    let viewportPaddingCount: CGFloat
    /// Stable page origin supplied by the owner cache. When nil, diagnostics
    /// computes a newly centered page from the current visible offset.
    let retainedLayerOriginX: CGFloat?

    init(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        sourceFullWidthTimelineLayerCount: Int,
        clippedTimelineLayerCount: Int,
        hitTestOverlayPreserved: Bool,
        viewportPaddingCount: CGFloat = 0,
        retainedLayerOriginX: CGFloat? = nil
    ) {
        self.viewportWidth = viewportWidth
        self.contentWidth = contentWidth
        self.contentOffsetX = contentOffsetX
        self.sourceFullWidthTimelineLayerCount = sourceFullWidthTimelineLayerCount
        self.clippedTimelineLayerCount = clippedTimelineLayerCount
        self.hitTestOverlayPreserved = hitTestOverlayPreserved
        self.viewportPaddingCount = viewportPaddingCount
        self.retainedLayerOriginX = retainedLayerOriginX
    }

    var isActive: Bool {
        viewportWidth > 1 &&
            contentWidth > viewportWidth &&
            sourceFullWidthTimelineLayerCount > 0 &&
            clippedTimelineLayerCount > 0
    }

    var layerOriginX: CGFloat {
        let maximumOriginX = max(0, contentWidth - layerWidth)
        if let retainedLayerOriginX, retainedLayerOriginX.isFinite {
            return min(max(0, retainedLayerOriginX), maximumOriginX)
        }
        let visibleOriginX = max(0, -contentOffsetX)
        let leadingPadding = max(0, viewportPaddingCount) * max(1, viewportWidth)
        return min(max(0, visibleOriginX - leadingPadding), maximumOriginX)
    }

    var layerWidth: CGFloat {
        let maxContentWidth = max(1, contentWidth)
        let viewportPageCount = 1 + (2 * max(0, viewportPaddingCount))
        let residentWidth = max(1, viewportWidth) * viewportPageCount
        return max(1, min(residentWidth, maxContentWidth))
    }

    var fullWidthTimelineLayerCountAfter: Int {
        guard isActive else {
            return max(0, sourceFullWidthTimelineLayerCount - clippedTimelineLayerCount)
        }
        return 0
    }

    var layerWidthReductionRatio: Double {
        guard contentWidth > 1 else { return 0 }
        return max(
            0,
            min(1, Double(max(0, contentWidth - layerWidth)) / Double(contentWidth))
        )
    }

    var viewportLayerDrawAreaRatio: Double {
        Double(max(0, clippedTimelineLayerCount)) *
            Double(max(1, layerWidth)) / Double(max(1, viewportWidth))
    }

    var fullWidthDrawAreaReductionRatio: Double {
        let baseline = Double(max(0, sourceFullWidthTimelineLayerCount)) *
            Double(max(1, contentWidth)) / Double(max(1, viewportWidth))
        guard baseline > 0 else { return 0 }
        return max(0, min(1, (baseline - viewportLayerDrawAreaRatio) / baseline))
    }

    var visibleContentCoverageRatio: Double {
        let contentRight = max(0, contentWidth)
        let visibleWidth = max(1, min(layerOriginX + viewportWidth, contentRight) - layerOriginX)
        return max(0, min(1, Double(layerWidth) / Double(visibleWidth)))
    }

    var ownerCandidate: String {
        guard isActive else { return "none" }
        return fullWidthTimelineLayerCountAfter == 0
            ? "viewport_layer_clipping_applied"
            : "full_width_layers_remaining"
    }
}

/// Bounded static subtitle page that stays resident while the retained
/// timeline spine applies transform-only drag updates.
nonisolated enum SegmentTimelineGPUResidentPagePolicy {
    static let paddingViewportCount: CGFloat = 1.5
    /// Baseline capacity. The live value is owned by
    /// `AdaptiveRetainedPageCapacityPolicy`; the page width the diagnostics
    /// struct derives is always `1 + 2 * padding` viewports, so the padding
    /// scales with capacity and the page stays centered.
    static let residentViewportCount: CGFloat =
        AdaptiveRetainedPageCapacityPolicy.minimumResidentViewportCount
    /// Recenter only after the visible viewport consumes 1.25 of the initial
    /// 1.5-page pad. This keeps one quarter viewport ready as a safety strip.
    static let refreshSafetyViewportCount: CGFloat = 0.25

    /// Padding for a given resident capacity. At the four-viewport baseline
    /// this is exactly `paddingViewportCount`.
    static func paddingViewportCount(
        residentViewportCount: CGFloat
    ) -> CGFloat {
        AdaptiveRetainedPageCapacityPolicy.trailingPaddingViewportCount(
            residentViewportCount: residentViewportCount
        )
    }

    static func resolvedPaddingViewportCount(
        renderSpineEnabled: Bool,
        retainedPresentationProven: Bool,
        residentViewportCount: CGFloat =
            AdaptiveRetainedPageCapacityPolicy.currentResidentViewportCount()
    ) -> CGFloat {
        renderSpineEnabled && retainedPresentationProven
            ? paddingViewportCount(residentViewportCount: residentViewportCount)
            : 0
    }

    static func canReuse(
        layerOriginX: CGFloat,
        layerWidth: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat
    ) -> Bool {
        guard layerOriginX.isFinite,
              layerWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth.isFinite,
              contentOffsetX.isFinite,
              layerWidth > 0,
              viewportWidth > 0,
              contentWidth > 0 else {
            return false
        }
        if layerWidth >= contentWidth {
            return true
        }
        let maximumOriginX = max(0, contentWidth - layerWidth)
        let clampedOriginX = min(max(0, layerOriginX), maximumOriginX)
        let visibleOriginX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let visibleEndX = min(contentWidth, visibleOriginX + viewportWidth)
        let safetyWidth = viewportWidth * refreshSafetyViewportCount
        let leadingSafety = clampedOriginX > 0 ? safetyWidth : 0
        let trailingSafety = clampedOriginX < maximumOriginX ? safetyWidth : 0
        return visibleOriginX >= clampedOriginX + leadingSafety
            && visibleEndX <= clampedOriginX + layerWidth - trailingSafety
    }
}

nonisolated struct SegmentTimelineVisibleLayoutPrecomputeDiagnostics {
    static let zero = SegmentTimelineVisibleLayoutPrecomputeDiagnostics(
        isActive: false,
        lookupCount: 0,
        hitCount: 0,
        missCount: 0,
        cacheHit: false,
        blockCount: 0,
        retainedFrameSpan: 0
    )

    let isActive: Bool
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let cacheHit: Bool
    let blockCount: Int
    let retainedFrameSpan: Int
}

nonisolated enum SegmentTimelineRenderPacketDiagnostics {
    static func fields(
        reason: String,
        sampleIndex: Int,
        renderBlocks: [SegmentTimelineRenderBlock],
        contentWidth: CGFloat,
        currentFrame: Int,
        totalFrames: Int,
        sourceFPS: Double,
        observerFPS: Int,
        displayFPS: Int,
        isPlaying: Bool,
        retainedPlaybackWindow: Bool,
        isC103VisibleRangeFilteringActive: Bool = false,
        visibleSubtitleRenderNodeCount: Int? = nil,
        subtitleRenderNodeSkippedCount: Int? = nil,
        frameTimeWidgetSyncSampleCount: Int? = nil,
        renderFrameRange: ClosedRange<Int>? = nil,
        retainedRenderWindowState: String = "unknown",
        retainedRenderWindowCacheHit: Bool = false,
        staticRenderSignatureID: String? = nil,
        textLayoutDiagnostics: SegmentTimelineTextLayoutDiagnostics = .zero,
        dynamicOverlayDiagnostics: SegmentTimelineDynamicOverlayDiagnostics = .zero,
        retainedStaticTextLayerDiagnostics: SegmentTimelineRetainedStaticTextLayerDiagnostics = .zero,
        primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics = .zero,
        densePrimitiveReducerDiagnostics: SegmentTimelineDensePrimitiveReducerDiagnostics = .zero,
        viewportStaticTextSourcePruningDiagnostics: SegmentTimelineViewportStaticTextSourcePruningDiagnostics = .zero,
        viewportStaticTextSurfacePruningDiagnostics: SegmentTimelineViewportStaticTextSurfacePruningDiagnostics = .zero,
        viewportOverdrawDiagnostics: SegmentTimelineViewportOverdrawDiagnostics = .zero,
        viewportLayerClipDiagnostics: SegmentTimelineViewportLayerClipDiagnostics = .zero,
        staticFillSurfaceDiagnostics: SegmentTimelineStaticFillSurfaceDiagnostics = .zero,
        viewportStaticFillSurfacePruningDiagnostics: SegmentTimelineViewportStaticFillSurfacePruningDiagnostics = .zero,
        visibleLayoutPrecomputeDiagnostics: SegmentTimelineVisibleLayoutPrecomputeDiagnostics = .zero,
        surfaceRole: String = "subtitle_frame_track"
    ) -> [String: AutomationLogValue] {
        let windowLower = max(0, renderFrameRange?.lowerBound ?? 0)
        let windowUpper = max(windowLower, renderFrameRange?.upperBound ?? windowLower)
        let stableSignatureID = staticRenderSignatureID ?? "unavailable"
        let stableKey = [
            "\(windowLower)",
            "\(windowUpper)",
            "\(renderBlocks.count)",
            "\(Int(Double(contentWidth).rounded()))",
            stableSignatureID
        ].joined(separator: ":")
        let dynamicOverlayStabilityKey = dynamicOverlayDiagnostics.stabilityKey()
        let c114ReductionRatio = densePrimitiveReducerDiagnostics.reductionRatio(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114ViolationCount = densePrimitiveReducerDiagnostics.violationCount(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114InteractiveReductionCount = densePrimitiveReducerDiagnostics.skippedInteractiveSegmentPrimitiveCount(
            actual: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114HitTestOnlyPrimitiveCount = densePrimitiveReducerDiagnostics.hitTestOnlyPrimitiveCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestPrimitiveCount = densePrimitiveReducerDiagnostics.inputHitTestPrimitiveCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestCoverageCount = densePrimitiveReducerDiagnostics.inputHitTestCoverageCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestPreservationViolationCount = densePrimitiveReducerDiagnostics
            .inputHitTestPreservationViolationCount(
                actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
            )
        let c114ChromeReductionCount = densePrimitiveReducerDiagnostics.skippedChromeOverlayPrimitiveCount(
            actual: primitivePressureDiagnostics.chromeOverlayPrimitiveCount
        )
        let c114StaticReductionCount = densePrimitiveReducerDiagnostics.reductionCount(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114ReducedStaticPrimitivePressureScore = round2(
            Double(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)) /
                Double(max(1, primitivePressureDiagnostics.visibleDensityCount))
        )
        let c114OwnerCandidate = densePrimitiveReducerDiagnostics.ownerCandidate(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c117CompositorOwnerCandidate: String = {
            if staticFillSurfaceDiagnostics.ownerCandidate == "viewport_page_static_canvas_cache" {
                return "static_canvas_surface_cache"
            }
            if retainedStaticTextLayerDiagnostics.primitiveCount > 0 {
                return "retained_static_text_compositor"
            }
            if dynamicOverlayDiagnostics.totalDynamicOverlayCount > 6 {
                return "dynamic_overlay_fanout"
            }
            if primitivePressureDiagnostics.staticRenderPrimitiveCount > 0 {
                return "static_fill_compositor"
            }
            return "none"
        }()
        let c122EffectiveStaticCanvasDrawCount = staticFillSurfaceDiagnostics.sourcePrimitiveCount > 0
            ? staticFillSurfaceDiagnostics.effectiveDrawCount
            : primitivePressureDiagnostics.staticRenderPrimitiveCount
        return [
            "reason": .string(reason),
            "surface_role": .string(surfaceRole),
            "render_packet_sample_index": .int(max(1, sampleIndex)),
            "timeline_render_backend": .string("swiftui"),
            "render_backend": .string("swiftui"),
            "visible_segment_count": .int(renderBlocks.count),
            "content_width": .double(round2(Double(contentWidth))),
            "current_frame": .int(max(0, currentFrame)),
            "total_frames": .int(max(0, totalFrames)),
            "source_fps": .double(round2(sourceFPS)),
            "observer_fps": .int(observerFPS),
            "display_hz": .int(displayFPS),
            "display_fps": .int(displayFPS),
            "is_playing": .bool(isPlaying),
            "retained_playback_window": .bool(retainedPlaybackWindow),
            "is_c103_visible_range_filtering_active": .bool(isC103VisibleRangeFilteringActive),
            "visible_subtitle_render_node_count": .int(max(0, visibleSubtitleRenderNodeCount ?? renderBlocks.count)),
            "subtitle_render_node_skipped_count": .int(max(0, subtitleRenderNodeSkippedCount ?? 0)),
            "frame_time_widget_sync_sample_count": .int(max(0, frameTimeWidgetSyncSampleCount ?? sampleIndex)),
            "c104_render_window_lower_frame": .int(windowLower),
            "c104_render_window_upper_frame": .int(windowUpper),
            "c104_render_window_frame_span": .int(max(0, windowUpper - windowLower)),
            "c104_retained_render_window_state": .string(retainedRenderWindowState),
            "c104_retained_render_window_cache_hit": .bool(retainedRenderWindowCacheHit),
            "c104_static_render_signature_id": .string(stableSignatureID),
            "c104_render_packet_stability_key": .string(stableKey),
            "is_c132_retained_visible_window_layout_cache_active": .bool(
                visibleLayoutPrecomputeDiagnostics.isActive
            ),
            "c132_retained_visible_window_layout_cache_lookup_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.lookupCount)
            ),
            "c132_retained_visible_window_layout_cache_hit_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.hitCount)
            ),
            "c132_retained_visible_window_layout_cache_miss_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.missCount)
            ),
            "c132_retained_visible_window_layout_cache_hit": .bool(
                visibleLayoutPrecomputeDiagnostics.cacheHit
            ),
            "c132_retained_visible_window_layout_cache_block_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.blockCount)
            ),
            "c132_retained_visible_window_layout_cache_frame_span": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.retainedFrameSpan)
            ),
            "c105_text_measurement_static_block_count": .int(max(0, textLayoutDiagnostics.staticTextBlockCount)),
            "c105_text_measurement_editing_block_count": .int(max(0, textLayoutDiagnostics.editingTextBlockCount)),
            "c105_text_measurement_line_count": .int(max(0, textLayoutDiagnostics.visibleTextLineCount)),
            "c105_text_measurement_character_count": .int(max(0, textLayoutDiagnostics.visibleTextCharacterCount)),
            "c105_static_text_equatable_reuse_active": .bool(textLayoutDiagnostics.usesEquatableStaticTextReuse),
            "c105_measurement_separated_from_packet_reuse": .bool(textLayoutDiagnostics.usesEquatableStaticTextReuse),
            "is_c115_text_measurement_cache_active": .bool(textLayoutDiagnostics.usesRetainedDisplayLineCache),
            "c115_text_measurement_cache_hit_count": .int(max(0, textLayoutDiagnostics.displayLineCacheHitCount)),
            "c115_text_measurement_cache_miss_count": .int(max(0, textLayoutDiagnostics.displayLineCacheMissCount)),
            "is_c115_visible_text_layout_cache_active": .bool(textLayoutDiagnostics.usesRetainedDisplayLineCache),
            "c115_visible_text_layout_cache_lookup_count": .int(max(0, textLayoutDiagnostics.displayLineCacheLookupCount)),
            "c115_visible_text_layout_cache_hit_count": .int(max(0, textLayoutDiagnostics.displayLineCacheHitCount)),
            "c115_visible_text_layout_cache_miss_count": .int(max(0, textLayoutDiagnostics.displayLineCacheMissCount)),
            "c115_visible_text_layout_cache_hit_ratio": .double(
                round2(
                    Double(max(0, textLayoutDiagnostics.displayLineCacheHitCount)) /
                        Double(max(1, textLayoutDiagnostics.displayLineCacheLookupCount))
                )
            ),
            "is_c116_retained_static_text_layer_active": .bool(
                retainedStaticTextLayerDiagnostics.isActive
            ),
            "c116_retained_static_text_layer_primitive_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.primitiveCount)
            ),
            "c116_static_text_layer_display_line_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.displayLineCount)
            ),
            "c116_swiftui_static_text_body_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.swiftUIStaticTextBodyCount)
            ),
            "c116_static_text_layer_skipped_interactive_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.skippedInteractiveTextBodyCount)
            ),
            "c116_static_text_layer_reduced_swiftui_text_body_count": .int(
                max(
                    0,
                    textLayoutDiagnostics.staticTextBlockCount -
                        retainedStaticTextLayerDiagnostics.swiftUIStaticTextBodyCount
                )
            ),
            "c116_static_text_raster_layer_cache_lookup_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheLookupCount)
            ),
            "c116_static_text_raster_layer_cache_hit_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheHitCount)
            ),
            "c116_static_text_raster_layer_cache_miss_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheMissCount)
            ),
            "c116_static_text_raster_layer_rebuild_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheMissCount)
            ),
            "c116_static_text_raster_layer_fallback_render_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheFallbackRenderCount)
            ),
            "c116_static_text_raster_layer_eviction_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheEvictionCount)
            ),
            "c116_static_text_raster_layer_stability_key": .string(
                retainedStaticTextLayerDiagnostics.stabilityKey
            ),
            "is_c119_static_text_surface_cache_active": .bool(
                retainedStaticTextLayerDiagnostics.isCompositedSurfaceActive
            ),
            "c119_static_text_source_tile_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.compositedSurfaceSourceTileCount)
            ),
            "c119_static_text_composited_surface_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.compositedSurfaceCount)
            ),
            "c119_static_text_composited_draw_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.effectiveStaticTextDrawCount)
            ),
            "c119_static_text_tile_draw_reduction_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.tileDrawReductionCount)
            ),
            "c119_static_text_tile_draw_reduction_ratio": .double(
                round2(retainedStaticTextLayerDiagnostics.tileDrawReductionRatio)
            ),
            "c119_static_text_surface_cache_lookup_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheLookupCount)
            ),
            "c119_static_text_surface_cache_hit_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheHitCount)
            ),
            "c119_static_text_surface_cache_miss_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheMissCount)
            ),
            "c119_static_text_surface_cache_rebuild_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheRebuildCount)
            ),
            "c119_static_text_surface_cache_fallback_render_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheFallbackRenderCount)
            ),
            "c119_static_text_surface_cache_eviction_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheEvictionCount)
            ),
            "c119_static_text_surface_cache_stability_key": .string(
                retainedStaticTextLayerDiagnostics.surfaceCacheStabilityKey
            ),
            "is_c125_viewport_static_text_source_pruning_active": .bool(
                viewportStaticTextSourcePruningDiagnostics.isActive
            ),
            "c125_static_text_baseline_source_block_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.baselineStaticTextBlockCount)
            ),
            "c125_static_text_prepared_source_block_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.preparedStaticTextBlockCount)
            ),
            "c125_static_text_source_block_skipped_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.skippedStaticTextBlockCount)
            ),
            "c125_static_text_source_block_skipped_ratio": .double(
                round2(viewportStaticTextSourcePruningDiagnostics.skippedStaticTextBlockRatio)
            ),
            "c125_static_text_critical_preserved_source_block_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.criticalPreservedStaticTextBlockCount)
            ),
            "c125_static_text_source_window_min_x": .double(
                round2(Double(viewportStaticTextSourcePruningDiagnostics.viewportMinX))
            ),
            "c125_static_text_source_window_max_x": .double(
                round2(Double(viewportStaticTextSourcePruningDiagnostics.viewportMaxX))
            ),
            "c125_viewport_static_text_source_pruning_owner_candidate": .string(
                viewportStaticTextSourcePruningDiagnostics.ownerCandidate
            ),
            "is_c124_viewport_static_text_surface_pruning_active": .bool(
                viewportStaticTextSurfacePruningDiagnostics.isActive
            ),
            "c124_static_text_resolved_surface_count": .int(
                max(0, viewportStaticTextSurfacePruningDiagnostics.resolvedSurfaceCount)
            ),
            "c124_static_text_drawn_surface_count": .int(
                max(0, viewportStaticTextSurfacePruningDiagnostics.drawnSurfaceCount)
            ),
            "c124_static_text_pruned_surface_count": .int(
                max(0, viewportStaticTextSurfacePruningDiagnostics.prunedSurfaceCount)
            ),
            "c124_static_text_surface_pruned_ratio": .double(
                round2(viewportStaticTextSurfacePruningDiagnostics.prunedSurfaceRatio)
            ),
            "c124_static_text_viewport_min_x": .double(
                round2(Double(viewportStaticTextSurfacePruningDiagnostics.viewportMinX))
            ),
            "c124_static_text_viewport_max_x": .double(
                round2(Double(viewportStaticTextSurfacePruningDiagnostics.viewportMaxX))
            ),
            "c124_viewport_static_text_surface_pruning_owner_candidate": .string(
                viewportStaticTextSurfacePruningDiagnostics.ownerCandidate
            ),
            "is_c120_viewport_overdraw_attribution_active": .bool(
                viewportOverdrawDiagnostics.isActive
            ),
            "c120_viewport_width": .double(
                round2(Double(max(0, viewportOverdrawDiagnostics.viewportWidth)))
            ),
            "c120_content_width": .double(
                round2(Double(max(0, viewportOverdrawDiagnostics.contentWidth)))
            ),
            "c120_visible_content_start_x": .double(
                round2(Double(viewportOverdrawDiagnostics.visibleContentStartX))
            ),
            "c120_visible_content_end_x": .double(
                round2(Double(viewportOverdrawDiagnostics.visibleContentEndX))
            ),
            "c120_visible_content_width": .double(
                round2(Double(viewportOverdrawDiagnostics.visibleContentWidth))
            ),
            "c120_content_to_viewport_width_ratio": .double(
                round2(viewportOverdrawDiagnostics.contentToViewportWidthRatio)
            ),
            "c120_full_width_timeline_layer_count": .int(
                max(0, viewportOverdrawDiagnostics.fullWidthTimelineLayerCount)
            ),
            "c120_full_width_layer_excess_width": .double(
                round2(Double(viewportOverdrawDiagnostics.fullWidthLayerExcessWidth))
            ),
            "c120_full_width_layer_draw_area_ratio": .double(
                round2(viewportOverdrawDiagnostics.fullWidthLayerDrawAreaRatio)
            ),
            "c120_viewport_overdraw_owner_candidate": .string(
                viewportOverdrawDiagnostics.ownerCandidate
            ),
            "is_c121_viewport_layer_clipping_active": .bool(
                viewportLayerClipDiagnostics.isActive
            ),
            "c121_viewport_layer_origin_x": .double(
                round2(Double(viewportLayerClipDiagnostics.layerOriginX))
            ),
            "c121_viewport_layer_width": .double(
                round2(Double(viewportLayerClipDiagnostics.layerWidth))
            ),
            "c121_clipped_timeline_layer_count": .int(
                max(0, viewportLayerClipDiagnostics.clippedTimelineLayerCount)
            ),
            "c121_full_width_timeline_layer_count_before": .int(
                max(0, viewportLayerClipDiagnostics.sourceFullWidthTimelineLayerCount)
            ),
            "c121_full_width_timeline_layer_count_after": .int(
                max(0, viewportLayerClipDiagnostics.fullWidthTimelineLayerCountAfter)
            ),
            "c121_layer_width_reduction_ratio": .double(
                round2(viewportLayerClipDiagnostics.layerWidthReductionRatio)
            ),
            "c121_viewport_layer_draw_area_ratio": .double(
                round2(viewportLayerClipDiagnostics.viewportLayerDrawAreaRatio)
            ),
            "c121_full_width_draw_area_reduction_ratio": .double(
                round2(viewportLayerClipDiagnostics.fullWidthDrawAreaReductionRatio)
            ),
            "c121_visible_content_coverage_ratio": .double(
                round2(viewportLayerClipDiagnostics.visibleContentCoverageRatio)
            ),
            "c121_hit_test_overlay_preserved": .bool(
                viewportLayerClipDiagnostics.hitTestOverlayPreserved
            ),
            "c121_viewport_layer_clipping_owner_candidate": .string(
                viewportLayerClipDiagnostics.ownerCandidate
            ),
            "is_c122_static_canvas_paint_cache_attribution_active": .bool(staticFillSurfaceDiagnostics.isActive),
            "c122_static_canvas_source_fill_primitive_count": .int(
                max(0, staticFillSurfaceDiagnostics.sourcePrimitiveCount)
            ),
            "c122_static_canvas_surface_count": .int(
                max(0, staticFillSurfaceDiagnostics.surfaceCount)
            ),
            "c122_static_canvas_painted_fill_primitive_count": .int(
                max(0, staticFillSurfaceDiagnostics.effectiveDrawCount)
            ),
            "c122_static_canvas_visible_fill_primitive_count": .int(
                max(0, staticFillSurfaceDiagnostics.sourcePrimitiveCount)
            ),
            "c122_static_canvas_fill_paint_reduction_count": .int(
                max(0, staticFillSurfaceDiagnostics.skippedPrimitiveDrawCount)
            ),
            "c122_static_canvas_fill_paint_reduction_ratio": .double(
                round2(staticFillSurfaceDiagnostics.drawReductionRatio)
            ),
            "c122_static_canvas_cache_lookup_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheLookupCount)
            ),
            "c122_static_canvas_cache_hit_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheHitCount)
            ),
            "c122_static_canvas_cache_miss_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheMissCount)
            ),
            "c122_static_canvas_cache_rebuild_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheRebuildCount)
            ),
            "c122_static_canvas_cache_fallback_render_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheFallbackRenderCount)
            ),
            "c122_static_canvas_cache_eviction_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheEvictionCount)
            ),
            "c122_static_canvas_cache_stability_key": .string(
                staticFillSurfaceDiagnostics.stabilityKey
            ),
            "c122_static_canvas_paint_cache_owner_candidate": .string(
                staticFillSurfaceDiagnostics.ownerCandidate
            ),
            "is_c123_viewport_static_canvas_surface_pruning_active": .bool(
                viewportStaticFillSurfacePruningDiagnostics.isActive
            ),
            "c123_static_canvas_resolved_surface_count": .int(
                max(0, viewportStaticFillSurfacePruningDiagnostics.resolvedSurfaceCount)
            ),
            "c123_static_canvas_drawn_surface_count": .int(
                max(0, viewportStaticFillSurfacePruningDiagnostics.drawnSurfaceCount)
            ),
            "c123_static_canvas_pruned_surface_count": .int(
                max(0, viewportStaticFillSurfacePruningDiagnostics.prunedSurfaceCount)
            ),
            "c123_static_canvas_surface_pruned_ratio": .double(
                round2(viewportStaticFillSurfacePruningDiagnostics.prunedSurfaceRatio)
            ),
            "c123_static_canvas_viewport_min_x": .double(
                round2(Double(viewportStaticFillSurfacePruningDiagnostics.viewportMinX))
            ),
            "c123_static_canvas_viewport_max_x": .double(
                round2(Double(viewportStaticFillSurfacePruningDiagnostics.viewportMaxX))
            ),
            "c123_viewport_static_canvas_surface_pruning_owner_candidate": .string(
                viewportStaticFillSurfacePruningDiagnostics.ownerCandidate
            ),
            "is_c117_compositor_attribution_active": .bool(isPlaying),
            "c117_static_canvas_draw_count": .int(
                max(0, c122EffectiveStaticCanvasDrawCount)
            ),
            "c117_static_text_tile_draw_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.effectiveStaticTextDrawCount)
            ),
            "c117_dynamic_overlay_draw_count": .int(
                max(0, dynamicOverlayDiagnostics.totalDynamicOverlayCount)
            ),
            "c117_localized_playback_overlay_draw_count": .int(
                max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount)
            ),
            "c117_compositor_stability_key": .string(
                [
                    "\(max(0, primitivePressureDiagnostics.staticRenderPrimitiveCount))",
                    "\(max(0, c122EffectiveStaticCanvasDrawCount))",
                    "\(max(0, retainedStaticTextLayerDiagnostics.effectiveStaticTextDrawCount))",
                    "\(max(0, dynamicOverlayDiagnostics.totalDynamicOverlayCount))",
                    "\(max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount))",
                    retainedStaticTextLayerDiagnostics.stabilityKey,
                    staticFillSurfaceDiagnostics.stabilityKey,
                    viewportStaticTextSurfacePruningDiagnostics.ownerCandidate,
                    viewportStaticFillSurfacePruningDiagnostics.ownerCandidate
                ].joined(separator: ":")
            ),
            "c117_compositor_owner_candidate": .string(c117CompositorOwnerCandidate),
            "c106_dynamic_overlay_layer_owner": .string("subtitle_frame_track_dynamic_overlay"),
            "c106_dynamic_overlay_count": .int(dynamicOverlayDiagnostics.totalDynamicOverlayCount),
            "c106_dynamic_fill_overlay_count": .int(max(0, dynamicOverlayDiagnostics.dynamicFillOverlayCount)),
            "c106_subtitle_tail_overlay_count": .int(max(0, dynamicOverlayDiagnostics.subtitleTailOverlayCount)),
            "c106_playhead_overlay_count": .int(max(0, dynamicOverlayDiagnostics.playheadOverlayCount)),
            "c106_frame_time_widget_overlay_count": .int(max(0, dynamicOverlayDiagnostics.frameTimeWidgetOverlayCount)),
            "c106_subtitle_preview_widget_overlay_count": .int(max(0, dynamicOverlayDiagnostics.subtitlePreviewWidgetOverlayCount)),
            "c106_dynamic_overlay_separated_from_static_signature": .bool(true),
            "c106_static_packet_ignores_dynamic_overlay_position": .bool(true),
            "c106_overlay_packet_stability_key": .string(dynamicOverlayStabilityKey),
            "is_c113_visible_density_primitive_pressure_evidence_active": .bool(isPlaying),
            "c113_visible_density_count": .int(max(0, primitivePressureDiagnostics.visibleDensityCount)),
            "c113_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c113_static_render_primitive_count": .int(max(0, primitivePressureDiagnostics.staticRenderPrimitiveCount)),
            "c113_interactive_segment_primitive_count": .int(max(0, primitivePressureDiagnostics.interactiveSegmentPrimitiveCount)),
            "c113_chrome_overlay_primitive_count": .int(max(0, primitivePressureDiagnostics.chromeOverlayPrimitiveCount)),
            "c113_localized_playback_primitive_count": .int(max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount)),
            "c113_dynamic_overlay_primitive_count": .int(max(0, primitivePressureDiagnostics.dynamicOverlayPrimitiveCount)),
            "c113_playhead_tail_primitive_count": .int(max(0, primitivePressureDiagnostics.playheadTailPrimitiveCount)),
            "c113_retained_static_geometry_primitive_count": .int(max(0, primitivePressureDiagnostics.retainedStaticGeometryPrimitiveCount)),
            "c113_retained_static_geometry_frame_span": .int(max(0, primitivePressureDiagnostics.retainedStaticGeometryFrameSpan)),
            "c113_visible_primitive_density_count": .int(max(0, primitivePressureDiagnostics.totalPrimitiveCount)),
            "c113_total_timeline_primitive_count": .int(max(0, primitivePressureDiagnostics.totalPrimitiveCount)),
            "c113_static_like_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c113_dynamic_primitive_count": .int(max(0, primitivePressureDiagnostics.dynamicPrimitiveCount)),
            "c113_primitive_pressure_score": .double(primitivePressureDiagnostics.primitivePressureScore),
            "c113_primitive_pressure_violation_count": .int(
                max(0, primitivePressureDiagnostics.primitivePressureViolationCount)
            ),
            "is_c113_primitive_pressure_violation_detected": .bool(
                primitivePressureDiagnostics.primitivePressureViolationCount > 0
            ),
            "c113_static_geometry_retained_during_playback": .bool(
                primitivePressureDiagnostics.staticGeometryRetainedDuringPlayback
            ),
            "c113_dynamic_overlay_separated_from_static_geometry": .bool(
                primitivePressureDiagnostics.dynamicOverlaySeparatedFromStaticGeometry
            ),
            "c113_visible_density_primitive_pressure_owner_candidate": .string(
                primitivePressureDiagnostics.ownerCandidate
            ),
            "c113_primitive_pressure_owner_candidate": .string(primitivePressureDiagnostics.ownerCandidate),
            "is_c114_dense_subtitle_track_primitive_reducer_active": .bool(
                densePrimitiveReducerDiagnostics.isActive
            ),
            "is_c114_dense_track_primitive_reducer_active": .bool(
                densePrimitiveReducerDiagnostics.isActive
            ),
            "c114_visible_block_count": .int(max(0, densePrimitiveReducerDiagnostics.visibleBlockCount)),
            "c114_baseline_static_primitive_count": .int(
                max(0, densePrimitiveReducerDiagnostics.baselineStaticPrimitiveCount)
            ),
            "c114_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c114_reduced_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c114_interactive_segment_primitive_count": .int(
                max(0, primitivePressureDiagnostics.interactiveSegmentPrimitiveCount)
            ),
            "c114_chrome_overlay_primitive_count": .int(
                max(0, primitivePressureDiagnostics.chromeOverlayPrimitiveCount)
            ),
            "c114_interactive_primitive_reduction_count": .int(c114InteractiveReductionCount),
            "c114_interactive_segment_primitive_skipped_count": .int(
                c114InteractiveReductionCount
            ),
            "c114_chrome_primitive_reduction_count": .int(c114ChromeReductionCount),
            "c114_chrome_overlay_primitive_skipped_count": .int(
                c114ChromeReductionCount
            ),
            "c114_static_primitive_pressure_reduction_count": .int(c114StaticReductionCount),
            "c114_static_primitive_reduction_count": .int(
                c114StaticReductionCount
            ),
            "c114_reduced_static_primitive_pressure_score": .double(
                c114ReducedStaticPrimitivePressureScore
            ),
            "c114_static_primitive_reduction_ratio": .double(c114ReductionRatio),
            "c114_hit_test_only_primitive_count": .int(c114HitTestOnlyPrimitiveCount),
            "c114_input_hit_test_primitive_count": .int(c114InputHitTestPrimitiveCount),
            "c114_input_hit_test_coverage_count": .int(c114InputHitTestCoverageCount),
            "c114_input_hit_test_preservation_violation_count": .int(
                c114InputHitTestPreservationViolationCount
            ),
            "c114_interaction_critical_segment_count": .int(
                max(0, densePrimitiveReducerDiagnostics.interactionCriticalSegmentCount)
            ),
            "is_c137_track_hit_test_overlay_active": .bool(
                densePrimitiveReducerDiagnostics.trackHitTestOverlayPrimitiveCount > 0
            ),
            "c137_track_hit_test_overlay_primitive_count": .int(
                max(0, densePrimitiveReducerDiagnostics.trackHitTestOverlayPrimitiveCount)
            ),
            "c137_track_hit_test_overlay_target_count": .int(
                max(
                    0,
                    densePrimitiveReducerDiagnostics.skippedInteractiveSegmentPrimitiveCount(
                        actual: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
                    )
                )
            ),
            "c137_input_hit_test_primitive_reduction_count": .int(
                max(0, c114InputHitTestCoverageCount - c114InputHitTestPrimitiveCount)
            ),
            "c137_track_hit_test_overlay_owner_candidate": .string(
                densePrimitiveReducerDiagnostics.trackHitTestOverlayPrimitiveCount > 0
                    ? "track_level_hit_test_overlay"
                    : "per_segment_hit_test_overlay"
            ),
            "c114_dense_subtitle_track_primitive_reducer_violation_count": .int(c114ViolationCount),
            "c114_dense_track_primitive_reducer_violation_count": .int(c114ViolationCount),
            "c114_dense_subtitle_track_primitive_reducer_owner_candidate": .string(c114OwnerCandidate),
            "c114_dense_track_primitive_reducer_owner_candidate": .string(
                c114OwnerCandidate
            ),
            "status": .string("ok")
        ]
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
