import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import Taption

struct TimelineRenderSurfaceStaticCacheTests {
    @Test func subtitleGPUResidentPageKeepsFourViewportsReadyAroundVisibleContent() {
        let diagnostics = SegmentTimelineViewportLayerClipDiagnostics(
            viewportWidth: 1_366,
            contentWidth: 94_639,
            contentOffsetX: -47_000,
            sourceFullWidthTimelineLayerCount: 4,
            clippedTimelineLayerCount: 4,
            hitTestOverlayPreserved: true,
            viewportPaddingCount: SegmentTimelineGPUResidentPagePolicy.paddingViewportCount
        )

        #expect(SegmentTimelineGPUResidentPagePolicy.residentViewportCount == 4)
        #expect(diagnostics.layerWidth == 5_464)
        #expect(diagnostics.layerOriginX == 44_951)
        #expect(diagnostics.layerOriginX <= 47_000 - (1.5 * 1_366))
        #expect(diagnostics.layerOriginX + diagnostics.layerWidth >= 47_000 + (2.5 * 1_366))
    }

    @Test func subtitleGPUResidentPageClampsWithoutLosingEdgeCoverage() {
        let nearStart = SegmentTimelineViewportLayerClipDiagnostics(
            viewportWidth: 1_366,
            contentWidth: 94_639,
            contentOffsetX: -200,
            sourceFullWidthTimelineLayerCount: 4,
            clippedTimelineLayerCount: 4,
            hitTestOverlayPreserved: true,
            viewportPaddingCount: SegmentTimelineGPUResidentPagePolicy.paddingViewportCount
        )
        let nearEnd = SegmentTimelineViewportLayerClipDiagnostics(
            viewportWidth: 1_366,
            contentWidth: 94_639,
            contentOffsetX: -(94_639 - 1_366),
            sourceFullWidthTimelineLayerCount: 4,
            clippedTimelineLayerCount: 4,
            hitTestOverlayPreserved: true,
            viewportPaddingCount: SegmentTimelineGPUResidentPagePolicy.paddingViewportCount
        )

        #expect(nearStart.layerOriginX == 0)
        #expect(nearEnd.layerOriginX == CGFloat(94_639 - 5_464))
    }

    @Test func subtitleGPUResidentPageReusesTextureUntilSafetyStripIsReached() {
        let viewportWidth: CGFloat = 1_366
        let pageOriginX: CGFloat = 44_951
        let pageWidth: CGFloat = 5_464

        #expect(SegmentTimelineGPUResidentPagePolicy.canReuse(
            layerOriginX: pageOriginX,
            layerWidth: pageWidth,
            viewportWidth: viewportWidth,
            contentWidth: 94_639,
            contentOffsetX: -(47_000 + (viewportWidth * 1.20))
        ))
        #expect(!SegmentTimelineGPUResidentPagePolicy.canReuse(
            layerOriginX: pageOriginX,
            layerWidth: pageWidth,
            viewportWidth: viewportWidth,
            contentWidth: 94_639,
            contentOffsetX: -(47_000 + (viewportWidth * 1.26))
        ))
    }

    @Test func c125StaticTextSourceWindowAddsOneViewportPaddingAndClampsToContent() {
        let window = SegmentTimelineViewportStaticTextSourcePruningPolicy.sourceWindow(
            viewportMinX: 1_000,
            viewportWidth: 200,
            contentWidth: 1_400
        )

        #expect(window.minX == 800)
        #expect(window.maxX == 1_400)
        #expect(window.width == 600)
    }

    @Test func c125StaticTextSourcePolicyPreservesCriticalSegmentsOutsideWindow() {
        let criticalID = UUID()
        let nonCriticalID = UUID()
        let window = SegmentTimelineViewportStaticTextSourceWindow(minX: 100, maxX: 200)
        let outsideRect = CGRect(x: 300, y: 0, width: 40, height: 1)
        let insideRect = CGRect(x: 150, y: 0, width: 40, height: 1)

        #expect(
            SegmentTimelineViewportStaticTextSourcePruningPolicy.keepsStaticTextSource(
                segmentID: criticalID,
                rect: outsideRect,
                criticalSegmentIDs: [criticalID],
                sourceWindow: window
            )
        )
        #expect(
            SegmentTimelineViewportStaticTextSourcePruningPolicy.keepsStaticTextSource(
                segmentID: nonCriticalID,
                rect: insideRect,
                criticalSegmentIDs: [criticalID],
                sourceWindow: window
            )
        )
        #expect(
            !SegmentTimelineViewportStaticTextSourcePruningPolicy.keepsStaticTextSource(
                segmentID: nonCriticalID,
                rect: outsideRect,
                criticalSegmentIDs: [criticalID],
                sourceWindow: window
            )
        )
    }

    @Test func playbackTickKeepsStaticSubtitleSurfaceSignatureStable() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let baseBlock = renderBlock(for: segment, x: 20)

        let base = staticSignature(renderBlocks: [baseBlock])
        let playbackTick = staticSignature(renderBlocks: [baseBlock])

        #expect(base == playbackTick)
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: playbackTick
            ) == nil
        )
    }

    @Test func strokeOnlyPreviewStateDoesNotRebuildStaticSubtitleSurface() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let baseBlock = renderBlock(for: segment, x: 20)

        let base = canvasLayer(renderBlocks: [baseBlock]).staticRenderSignature
        let strokeOnlyPreview = canvasLayer(
            renderBlocks: [baseBlock],
            overlappingSubtitleIDs: [segment.id],
            boundaryDragAdjustedSegmentIDs: [segment.id],
            longPressSelectedSegmentIDs: [segment.id]
        ).staticRenderSignature

        #expect(base == strokeOnlyPreview)
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: strokeOnlyPreview
            ) == nil
        )
    }

    @Test func playbackVisualSelectionDoesNotRebuildStaticSubtitleSurface() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let baseBlock = renderBlock(for: segment, x: 20)
        let base = staticSignature(renderBlocks: [baseBlock])

        let activeChange = staticSignature(
            renderBlocks: [baseBlock],
            activeSubtitleID: segment.id
        )
        let selectedChange = staticSignature(
            renderBlocks: [baseBlock],
            selectedSubtitleID: segment.id
        )
        let editingChange = staticSignature(
            renderBlocks: [baseBlock],
            editingSubtitleID: segment.id
        )

        #expect(base == activeChange)
        #expect(base == selectedChange)
        #expect(base == editingChange)
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: activeChange
            ) == nil
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: selectedChange
            ) == nil
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: editingChange
            ) == nil
        )
    }

    @Test func geometryMergeAndPaletteChangesRebuildStaticSubtitleSurface() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let baseBlock = renderBlock(for: segment, x: 20)
        let base = staticSignature(renderBlocks: [baseBlock])

        let geometryChange = staticSignature(
            renderBlocks: [renderBlock(for: segment, x: 21)]
        )
        let mergePreviewChange = staticSignature(
            renderBlocks: [baseBlock],
            mergePreviewCandidateSegmentIDs: [segment.id]
        )
        let paletteChange = staticSignature(
            renderBlocks: [baseBlock],
            usesWhiteMode: true
        )

        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: geometryChange
            ) == .geometry
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: mergePreviewChange
            ) == .mergePreview
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: base,
                current: paletteChange
            ) == .palette
        )
    }

    @Test func firstStaticSubtitleSurfaceRenderRecordsFirstRenderReason() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let signature = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])

        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(
                previous: nil,
                current: signature
            ) == .firstRender
        )
    }

    @Test func placeholderStaticSubtitleSurfaceDoesNotEnterRebuildBudget() {
        let placeholder = staticSignature(renderBlocks: [])
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let ready = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])

        #expect(!SegmentTimelineStaticRenderCachePolicy.shouldRecordRebuild(
            signature: placeholder,
            contentWidth: 1
        ))
        #expect(!SegmentTimelineStaticRenderCachePolicy.shouldRecordRebuild(
            signature: placeholder,
            contentWidth: 1_200
        ))
        #expect(SegmentTimelineStaticRenderCachePolicy.shouldRecordRebuild(
            signature: ready,
            contentWidth: 1_200
        ))
    }

    @Test @MainActor func staticFillSurfaceCacheReusesSameInputResolutionFastPath() {
        let segmentID = UUID()
        let cache = SubtitleTimelineStaticFillSurfaceCache()
        let primitive = SegmentTimelineStaticFillPrimitive(
            id: segmentID,
            rect: CGRect(x: 20, y: 10, width: 140, height: 44),
            fillColor: .systemBlue,
            fillColorSignature: "blue"
        )

        let first = cache.resolveSurfaces(primitives: [primitive], displayScale: 2)
        let second = cache.resolveSurfaces(primitives: [primitive], displayScale: 2)
        let moved = SegmentTimelineStaticFillPrimitive(
            id: segmentID,
            rect: CGRect(x: 21, y: 10, width: 140, height: 44),
            fillColor: .systemBlue,
            fillColorSignature: "blue"
        )
        let third = cache.resolveSurfaces(primitives: [moved], displayScale: 2)

        #expect(first.rebuildCount == 1)
        #expect(first.missCount == 1)
        #expect(second.surfaces == first.surfaces)
        #expect(second.lookupCount == first.surfaces.count)
        #expect(second.hitCount == first.surfaces.count)
        #expect(second.missCount == 0)
        #expect(second.rebuildCount == 0)
        #expect(third.stabilityKey != second.stabilityKey)
        #expect(third.rebuildCount == 1)
    }

    @Test @MainActor func staticFillSurfaceCacheReusesTransformedBaseDuringZoomMovement() {
        // IMPORTANT!! Retained-surface transform reuse is the production
        // default. Every zoom input frame repositions the base raster by an
        // exact x-scale instead of rebuilding it.
        #expect(SegmentTimelineStaticSurfaceTransformWiring.defaultIsEnabled)

        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let segmentID = segment.id
        let cache = SubtitleTimelineStaticFillSurfaceCache()
        func primitive(x: CGFloat, width: CGFloat) -> SegmentTimelineStaticFillPrimitive {
            SegmentTimelineStaticFillPrimitive(
                id: segmentID,
                rect: CGRect(x: x, y: 10, width: width, height: 44),
                fillColor: .systemBlue,
                fillColorSignature: "blue"
            )
        }
        func block(x: CGFloat, width: CGFloat) -> SegmentTimelineRenderBlock {
            SegmentTimelineRenderBlock(
                id: segmentID,
                segment: segment,
                rect: CGRect(x: x, y: 10, width: width, height: 44)
            )
        }
        func signature(x: CGFloat, width: CGFloat) -> SegmentTimelineStaticRenderSignature {
            SegmentTimelineStaticRenderSignature.make(
                renderBlocks: [block(x: x, width: width)],
                activeSubtitleID: nil,
                selectedSubtitleID: nil,
                editingSubtitleID: nil,
                mergePreviewCandidateSegmentIDs: [],
                usesWhiteMode: false
            )
        }

        // Settled pass at content width 1000 captures the base raster.
        let base = cache.resolveSurfaces(
            primitives: [primitive(x: 100, width: 200)],
            displayScale: 2,
            movementRetention: .init(
                signature: signature(x: 100, width: 200),
                contentWidth: 1_000,
                isMovementInFlight: false
            )
        )
        #expect(base.rebuildCount == 1)
        #expect(!base.surfaces.isEmpty)

        // In-flight pinch to 1.5x: same block identity, scaled rects —
        // the base surface comes back x-scaled with zero re-raster.
        let inFlight = cache.resolveSurfaces(
            primitives: [primitive(x: 150, width: 300)],
            displayScale: 2,
            movementRetention: .init(
                signature: signature(x: 150, width: 300),
                contentWidth: 1_500,
                isMovementInFlight: true
            )
        )
        #expect(inFlight.rebuildCount == 0)
        #expect(inFlight.missCount == 0)
        #expect(inFlight.stabilityKey == base.stabilityKey + ":transform")
        #expect(inFlight.surfaces.count == base.surfaces.count)
        if let baseSurface = base.surfaces.first, let movedSurface = inFlight.surfaces.first {
            #expect(abs(movedSurface.rect.minX - baseSurface.rect.minX * 1.5) < 0.001)
            #expect(abs(movedSurface.rect.width - baseSurface.rect.width * 1.5) < 0.001)
            #expect(movedSurface.rect.minY == baseSurface.rect.minY)
            #expect(movedSurface.cgImage === baseSurface.cgImage)
        }
        #expect(cache.movementTransformReuseCount == 1)

        // IMPORTANT!! Even a >2x gesture step keeps the base GPU surface.
        // Crisp re-rasterization is release-only; a mid-gesture rebuild is a
        // functional 240 Hz regression.
        let pastBound = cache.resolveSurfaces(
            primitives: [primitive(x: 300, width: 600)],
            displayScale: 2,
            movementRetention: .init(
                signature: signature(x: 300, width: 600),
                contentWidth: 3_000,
                isMovementInFlight: true
            )
        )
        #expect(pastBound.rebuildCount == 0)
        #expect(pastBound.missCount == 0)
        #expect(pastBound.stabilityKey == base.stabilityKey + ":transform")
        #expect(cache.movementTransformReuseCount == 2)

        // Structural change (new block identity) mid-gesture re-rasters.
        let structuralID = UUID()
        let structuralSegment = SubtitleSegment(index: 2, start: 3, end: 5, text: "World")
        let structural = cache.resolveSurfaces(
            primitives: [
                primitive(x: 300, width: 600),
                SegmentTimelineStaticFillPrimitive(
                    id: structuralID,
                    rect: CGRect(x: 950, y: 10, width: 40, height: 44),
                    fillColor: .systemBlue,
                    fillColorSignature: "blue"
                )
            ],
            displayScale: 2,
            movementRetention: .init(
                signature: SegmentTimelineStaticRenderSignature.make(
                    renderBlocks: [
                        block(x: 300, width: 600),
                        SegmentTimelineRenderBlock(
                            id: structuralID,
                            segment: structuralSegment,
                            rect: CGRect(x: 950, y: 10, width: 40, height: 44)
                        )
                    ],
                    activeSubtitleID: nil,
                    selectedSubtitleID: nil,
                    editingSubtitleID: nil,
                    mergePreviewCandidateSegmentIDs: [],
                    usesWhiteMode: false
                ),
                contentWidth: 3_000,
                isMovementInFlight: true
            )
        )
        #expect(structural.rebuildCount >= 1)
    }

    @Test @MainActor func staticFillSurfaceCacheRefusesTransformReuseWhenFillColorsChange() {
        // Color inputs (selection fills, merge preview, white mode /
        // palette) are invisible to geometryChangeClass, but the base
        // raster baked them in: a changed fillColorSignature mid-gesture
        // must re-raster, never transform-reuse the stale colors.
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let segmentID = segment.id
        let cache = SubtitleTimelineStaticFillSurfaceCache()
        func primitive(colorSignature: String) -> SegmentTimelineStaticFillPrimitive {
            SegmentTimelineStaticFillPrimitive(
                id: segmentID,
                rect: CGRect(x: 100, y: 10, width: 200, height: 44),
                fillColor: .systemBlue,
                fillColorSignature: colorSignature
            )
        }
        let signature = SegmentTimelineStaticRenderSignature.make(
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segmentID,
                    segment: segment,
                    rect: CGRect(x: 100, y: 10, width: 200, height: 44)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false
        )

        // Settled pass captures the base raster with "blue" fills.
        let base = cache.resolveSurfaces(
            primitives: [primitive(colorSignature: "blue")],
            displayScale: 2,
            movementRetention: .init(
                signature: signature,
                contentWidth: 1_000,
                isMovementInFlight: false
            )
        )
        #expect(base.rebuildCount == 1)
        #expect(!base.surfaces.isEmpty)

        // Same blocks/geometry, changed fill color signature, mid-gesture:
        // transform reuse must be refused and the surface re-rastered.
        let colorChanged = cache.resolveSurfaces(
            primitives: [primitive(colorSignature: "white")],
            displayScale: 2,
            movementRetention: .init(
                signature: signature,
                contentWidth: 1_000,
                isMovementInFlight: true
            )
        )
        #expect(cache.movementTransformReuseCount == 0)
        #expect(!colorChanged.stabilityKey.hasSuffix(":transform"))
        #expect(colorChanged.rebuildCount == 1)

        // Unchanged colors mid-gesture keep the transform fast path.
        let sameColors = cache.resolveSurfaces(
            primitives: [
                SegmentTimelineStaticFillPrimitive(
                    id: segmentID,
                    rect: CGRect(x: 150, y: 10, width: 300, height: 44),
                    fillColor: .systemBlue,
                    fillColorSignature: "white"
                )
            ],
            displayScale: 2,
            movementRetention: .init(
                signature: SegmentTimelineStaticRenderSignature.make(
                    renderBlocks: [
                        SegmentTimelineRenderBlock(
                            id: segmentID,
                            segment: segment,
                            rect: CGRect(x: 150, y: 10, width: 300, height: 44)
                        )
                    ],
                    activeSubtitleID: nil,
                    selectedSubtitleID: nil,
                    editingSubtitleID: nil,
                    mergePreviewCandidateSegmentIDs: [],
                    usesWhiteMode: false
                ),
                contentWidth: 1_500,
                isMovementInFlight: true
            )
        )
        #expect(cache.movementTransformReuseCount == 1)
        #expect(sameColors.stabilityKey.hasSuffix(":transform"))
        #expect(sameColors.rebuildCount == 0)
    }

    @Test @MainActor func canvasLayerEquatableCoversSurfacesStrokeStateAndBoundaryArrows() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let block = renderBlock(for: segment, x: 20)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
        let cgImage = renderer.image { _ in }.cgImage!
        func surface(id: String, cacheKey: String) -> SegmentTimelineStaticFillSurface {
            SegmentTimelineStaticFillSurface(
                id: id,
                rect: CGRect(x: 0, y: 0, width: 10, height: 44),
                cgImage: cgImage,
                scale: 2,
                cacheKey: cacheKey
            )
        }
        func layer(
            surfaces: [SegmentTimelineStaticFillSurface],
            overlappingSubtitleIDs: Set<UUID> = [],
            boundaryDragAdjustedSegmentIDs: Set<UUID> = [],
            longPressSelectedSegmentIDs: Set<UUID> = [],
            showsBoundaryArrows: Bool = true,
            allowsTimelineEditing: Bool = true,
            zoomPercent: Int = 100
        ) -> SubtitleSegmentTrackCanvasLayer {
            SubtitleSegmentTrackCanvasLayer(
                renderBlocks: [block],
                surfaces: surfaces,
                activeSubtitleID: nil,
                selectedSubtitleID: nil,
                editingSubtitleID: nil,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
                longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
                mergePreviewCandidateSegmentIDs: [],
                usesWhiteMode: false,
                showsBoundaryArrows: showsBoundaryArrows,
                allowsTimelineEditing: allowsTimelineEditing,
                zoomPercent: zoomPercent
            )
        }
        let baseSurfaces = [surface(id: "0:a", cacheKey: "a")]
        let base = layer(surfaces: baseSurfaces)

        // Identical draw inputs compare equal (reuse preserved).
        #expect(base == layer(surfaces: baseSurfaces))
        // Equal static render signature but different surfaces must differ.
        #expect(base.staticRenderSignature == layer(surfaces: [surface(id: "0:b", cacheKey: "b")]).staticRenderSignature)
        #expect(base != layer(surfaces: [surface(id: "0:b", cacheKey: "b")]))
        // Stroke-state ID sets and both aggregated-fill gates are draw inputs too.
        #expect(base != layer(surfaces: baseSurfaces, overlappingSubtitleIDs: [segment.id]))
        #expect(base != layer(surfaces: baseSurfaces, boundaryDragAdjustedSegmentIDs: [segment.id]))
        #expect(base != layer(surfaces: baseSurfaces, zoomPercent: 25))
        #expect(base != layer(surfaces: baseSurfaces, longPressSelectedSegmentIDs: [segment.id]))
        #expect(base != layer(surfaces: baseSurfaces, showsBoundaryArrows: false))
        #expect(base != layer(surfaces: baseSurfaces, allowsTimelineEditing: false))
    }

    @Test func staticSubtitleSurfaceDiagnosticsExposeStableLogFields() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let signature = staticSignature(
            renderBlocks: [renderBlock(for: segment, x: 20)],
            activeSubtitleID: segment.id,
            mergePreviewCandidateSegmentIDs: [segment.id],
            usesWhiteMode: true
        )

        let fields = SegmentTimelineStaticRenderDiagnostics.fields(
            reason: .mergePreview,
            rebuildCount: 3,
            signature: signature,
            contentWidth: 123.456,
            isPlaying: true,
            retainedPlaybackWindow: true
        )

        #expect(fields["reason"] == .string("merge_preview"))
        #expect(fields["surface_role"] == .string("subtitle_frame_track"))
        #expect(fields["static_rebuild_count"] == .int(3))
        #expect(fields["visible_block_count"] == .int(1))
        #expect(fields["content_width"] == .double(123.46))
        #expect(fields["is_playing"] == .bool(true))
        #expect(fields["retained_playback_window"] == .bool(true))
        #expect(fields["active_subtitle_id_present"] == .bool(true))
        #expect(fields["selected_subtitle_id_present"] == .bool(false))
        #expect(fields["editing_subtitle_id_present"] == .bool(false))
        #expect(fields["dynamic_selection_excluded_from_static_signature"] == .bool(true))
        #expect(fields["merge_preview_count"] == .int(1))
        #expect(fields["uses_white_mode"] == .bool(true))
        #expect(fields["status"] == .string("ok"))
    }

    @Test func c104StableDiagnosticsIDExcludesDynamicSelectionState() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]
        let base = staticSignature(renderBlocks: renderBlocks)
        let active = staticSignature(
            renderBlocks: renderBlocks,
            activeSubtitleID: segment.id,
            selectedSubtitleID: segment.id,
            editingSubtitleID: segment.id
        )
        let moved = staticSignature(renderBlocks: [renderBlock(for: segment, x: 40)])

        #expect(base.c104StableDiagnosticsID == active.c104StableDiagnosticsID)
        #expect(base.c104StableDiagnosticsID != moved.c104StableDiagnosticsID)
    }

    @Test func renderPacketDiagnosticsExposeAnalyzerFields() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]
        let signatureID = staticSignature(renderBlocks: renderBlocks).c104StableDiagnosticsID

        let fields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 2,
            renderBlocks: renderBlocks,
            contentWidth: 456.789,
            currentFrame: 42,
            totalFrames: 900,
            sourceFPS: 29.97,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: true,
            isC103VisibleRangeFilteringActive: true,
            visibleSubtitleRenderNodeCount: 1,
            subtitleRenderNodeSkippedCount: 9,
            frameTimeWidgetSyncSampleCount: 2,
            renderFrameRange: 100...220,
            retainedRenderWindowState: "hit",
            retainedRenderWindowCacheHit: true,
            staticRenderSignatureID: signatureID,
            textLayoutDiagnostics: SegmentTimelineTextLayoutDiagnostics(
                staticTextBlockCount: 1,
                editingTextBlockCount: 0,
                visibleTextLineCount: 2,
                visibleTextCharacterCount: 11,
                usesEquatableStaticTextReuse: true,
                usesRetainedDisplayLineCache: true,
                displayLineCacheLookupCount: 3,
                displayLineCacheHitCount: 2,
                displayLineCacheMissCount: 1
            ),
            dynamicOverlayDiagnostics: SegmentTimelineDynamicOverlayDiagnostics(
                dynamicFillOverlayCount: 1,
                subtitleTailOverlayCount: 2,
                playheadOverlayCount: 1,
                frameTimeWidgetOverlayCount: 1,
                subtitlePreviewWidgetOverlayCount: 1
            ),
            retainedStaticTextLayerDiagnostics: SegmentTimelineRetainedStaticTextLayerDiagnostics(
                isActive: true,
                primitiveCount: 48,
                swiftUIStaticTextBodyCount: 0,
                skippedInteractiveTextBodyCount: 0,
                displayLineCount: 96,
                rasterCacheLookupCount: 48,
                rasterCacheHitCount: 48,
                rasterCacheMissCount: 0,
                rasterCacheFallbackRenderCount: 0,
                rasterCacheEvictionCount: 0,
                stabilityKey: "48:a:z",
                compositedSurfaceCount: 3,
                compositedSurfaceDrawCount: 2,
                compositedSurfaceSourceTileCount: 48,
                surfaceCacheLookupCount: 3,
                surfaceCacheHitCount: 3,
                surfaceCacheMissCount: 0,
                surfaceCacheRebuildCount: 0,
                surfaceCacheFallbackRenderCount: 0,
                surfaceCacheEvictionCount: 0,
                surfaceCacheStabilityKey: "3:a:z"
            ),
            primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics(
                staticRenderPrimitiveCount: 96,
                interactiveSegmentPrimitiveCount: 96,
                chromeOverlayPrimitiveCount: 96,
                localizedPlaybackPrimitiveCount: 1,
                dynamicOverlayPrimitiveCount: 6,
                playheadTailPrimitiveCount: 1,
                retainedStaticGeometryPrimitiveCount: 96,
                retainedStaticGeometryFrameSpan: 120,
                staticGeometryRetainedDuringPlayback: true,
                dynamicOverlaySeparatedFromStaticGeometry: true
            ),
            viewportStaticTextSourcePruningDiagnostics: SegmentTimelineViewportStaticTextSourcePruningDiagnostics(
                baselineStaticTextBlockCount: 48,
                preparedStaticTextBlockCount: 8,
                criticalPreservedStaticTextBlockCount: 1,
                viewportMinX: 62_634,
                viewportMaxX: 66_732
            ),
            viewportStaticTextSurfacePruningDiagnostics: SegmentTimelineViewportStaticTextSurfacePruningDiagnostics(
                resolvedSurfaceCount: 3,
                drawnSurfaceCount: 2,
                viewportMinX: 64_000,
                viewportMaxX: 65_366
            ),
            viewportOverdrawDiagnostics: SegmentTimelineViewportOverdrawDiagnostics(
                viewportWidth: 1_366,
                contentWidth: 136_600,
                contentOffsetX: -64_000,
                fullWidthTimelineLayerCount: 4
            ),
            viewportLayerClipDiagnostics: SegmentTimelineViewportLayerClipDiagnostics(
                viewportWidth: 1_366,
                contentWidth: 136_600,
                contentOffsetX: -64_000,
                sourceFullWidthTimelineLayerCount: 4,
                clippedTimelineLayerCount: 4,
                hitTestOverlayPreserved: true
            ),
            staticFillSurfaceDiagnostics: SegmentTimelineStaticFillSurfaceDiagnostics(
                isActive: true,
                sourcePrimitiveCount: 96,
                surfaceCount: 3,
                surfaceDrawCount: 1,
                cacheLookupCount: 3,
                cacheHitCount: 3,
                cacheMissCount: 0,
                cacheRebuildCount: 0,
                cacheFallbackRenderCount: 0,
                cacheEvictionCount: 0,
                stabilityKey: "3:a:z"
            ),
            viewportStaticFillSurfacePruningDiagnostics: SegmentTimelineViewportStaticFillSurfacePruningDiagnostics(
                resolvedSurfaceCount: 3,
                drawnSurfaceCount: 1,
                viewportMinX: 64_000,
                viewportMaxX: 65_366
            ),
            visibleLayoutPrecomputeDiagnostics: SegmentTimelineVisibleLayoutPrecomputeDiagnostics(
                isActive: true,
                lookupCount: 7,
                hitCount: 5,
                missCount: 2,
                cacheHit: true,
                blockCount: 96,
                retainedFrameSpan: 120
            )
        )

        #expect(fields["reason"] == .string("playback_tick"))
        #expect(fields["surface_role"] == .string("subtitle_frame_track"))
        #expect(fields["render_packet_sample_index"] == .int(2))
        #expect(fields["timeline_render_backend"] == .string("swiftui"))
        #expect(fields["render_backend"] == .string("swiftui"))
        #expect(fields["visible_segment_count"] == .int(1))
        #expect(fields["content_width"] == .double(456.79))
        #expect(fields["current_frame"] == .int(42))
        #expect(fields["total_frames"] == .int(900))
        #expect(fields["source_fps"] == .double(29.97))
        #expect(fields["observer_fps"] == .int(30))
        #expect(fields["display_hz"] == .int(120))
        #expect(fields["display_fps"] == .int(120))
        #expect(fields["is_playing"] == .bool(true))
        #expect(fields["retained_playback_window"] == .bool(true))
        #expect(fields["is_c103_visible_range_filtering_active"] == .bool(true))
        #expect(fields["visible_subtitle_render_node_count"] == .int(1))
        #expect(fields["subtitle_render_node_skipped_count"] == .int(9))
        #expect(fields["frame_time_widget_sync_sample_count"] == .int(2))
        #expect(fields["c104_render_window_lower_frame"] == .int(100))
        #expect(fields["c104_render_window_upper_frame"] == .int(220))
        #expect(fields["c104_render_window_frame_span"] == .int(120))
        #expect(fields["c104_retained_render_window_state"] == .string("hit"))
        #expect(fields["c104_retained_render_window_cache_hit"] == .bool(true))
        #expect(fields["c104_static_render_signature_id"] == .string(signatureID))
        #expect(fields["c104_render_packet_stability_key"] == .string("100:220:1:457:\(signatureID)"))
        #expect(fields["is_c132_retained_visible_window_layout_cache_active"] == .bool(true))
        #expect(fields["c132_retained_visible_window_layout_cache_lookup_count"] == .int(7))
        #expect(fields["c132_retained_visible_window_layout_cache_hit_count"] == .int(5))
        #expect(fields["c132_retained_visible_window_layout_cache_miss_count"] == .int(2))
        #expect(fields["c132_retained_visible_window_layout_cache_hit"] == .bool(true))
        #expect(fields["c132_retained_visible_window_layout_cache_block_count"] == .int(96))
        #expect(fields["c132_retained_visible_window_layout_cache_frame_span"] == .int(120))
        #expect(fields["c105_text_measurement_static_block_count"] == .int(1))
        #expect(fields["c105_text_measurement_editing_block_count"] == .int(0))
        #expect(fields["c105_text_measurement_line_count"] == .int(2))
        #expect(fields["c105_text_measurement_character_count"] == .int(11))
        #expect(fields["c105_static_text_equatable_reuse_active"] == .bool(true))
        #expect(fields["c105_measurement_separated_from_packet_reuse"] == .bool(true))
        #expect(fields["is_c115_text_measurement_cache_active"] == .bool(true))
        #expect(fields["c115_text_measurement_cache_hit_count"] == .int(2))
        #expect(fields["c115_text_measurement_cache_miss_count"] == .int(1))
        #expect(fields["is_c115_visible_text_layout_cache_active"] == .bool(true))
        #expect(fields["c115_visible_text_layout_cache_lookup_count"] == .int(3))
        #expect(fields["c115_visible_text_layout_cache_hit_count"] == .int(2))
        #expect(fields["c115_visible_text_layout_cache_miss_count"] == .int(1))
        #expect(fields["c115_visible_text_layout_cache_hit_ratio"] == .double(0.67))
        #expect(fields["is_c116_retained_static_text_layer_active"] == .bool(true))
        #expect(fields["c116_retained_static_text_layer_primitive_count"] == .int(48))
        #expect(fields["c116_static_text_layer_display_line_count"] == .int(96))
        #expect(fields["c116_swiftui_static_text_body_count"] == .int(0))
        #expect(fields["c116_static_text_layer_skipped_interactive_count"] == .int(0))
        #expect(fields["c116_static_text_layer_reduced_swiftui_text_body_count"] == .int(1))
        #expect(fields["c116_static_text_raster_layer_cache_lookup_count"] == .int(48))
        #expect(fields["c116_static_text_raster_layer_cache_hit_count"] == .int(48))
        #expect(fields["c116_static_text_raster_layer_cache_miss_count"] == .int(0))
        #expect(fields["c116_static_text_raster_layer_rebuild_count"] == .int(0))
        #expect(fields["c116_static_text_raster_layer_fallback_render_count"] == .int(0))
        #expect(fields["c116_static_text_raster_layer_eviction_count"] == .int(0))
        #expect(fields["c116_static_text_raster_layer_stability_key"] == .string("48:a:z"))
        #expect(fields["is_c119_static_text_surface_cache_active"] == .bool(true))
        #expect(fields["c119_static_text_source_tile_count"] == .int(48))
        #expect(fields["c119_static_text_composited_surface_count"] == .int(3))
        #expect(fields["c119_static_text_composited_draw_count"] == .int(2))
        #expect(fields["c119_static_text_tile_draw_reduction_count"] == .int(46))
        #expect(fields["c119_static_text_tile_draw_reduction_ratio"] == .double(0.96))
        #expect(fields["c119_static_text_surface_cache_lookup_count"] == .int(3))
        #expect(fields["c119_static_text_surface_cache_hit_count"] == .int(3))
        #expect(fields["c119_static_text_surface_cache_miss_count"] == .int(0))
        #expect(fields["c119_static_text_surface_cache_rebuild_count"] == .int(0))
        #expect(fields["c119_static_text_surface_cache_fallback_render_count"] == .int(0))
        #expect(fields["c119_static_text_surface_cache_eviction_count"] == .int(0))
        #expect(fields["c119_static_text_surface_cache_stability_key"] == .string("3:a:z"))
        #expect(fields["is_c125_viewport_static_text_source_pruning_active"] == .bool(true))
        #expect(fields["c125_static_text_baseline_source_block_count"] == .int(48))
        #expect(fields["c125_static_text_prepared_source_block_count"] == .int(8))
        #expect(fields["c125_static_text_source_block_skipped_count"] == .int(40))
        #expect(fields["c125_static_text_source_block_skipped_ratio"] == .double(0.83))
        #expect(fields["c125_static_text_critical_preserved_source_block_count"] == .int(1))
        #expect(fields["c125_static_text_source_window_min_x"] == .double(62634))
        #expect(fields["c125_static_text_source_window_max_x"] == .double(66732))
        #expect(
            fields["c125_viewport_static_text_source_pruning_owner_candidate"] ==
                .string("viewport_static_text_source_pruning")
        )
        #expect(fields["is_c124_viewport_static_text_surface_pruning_active"] == .bool(true))
        #expect(fields["c124_static_text_resolved_surface_count"] == .int(3))
        #expect(fields["c124_static_text_drawn_surface_count"] == .int(2))
        #expect(fields["c124_static_text_pruned_surface_count"] == .int(1))
        #expect(fields["c124_static_text_surface_pruned_ratio"] == .double(0.33))
        #expect(fields["c124_static_text_viewport_min_x"] == .double(64000))
        #expect(fields["c124_static_text_viewport_max_x"] == .double(65366))
        #expect(
            fields["c124_viewport_static_text_surface_pruning_owner_candidate"] ==
                .string("viewport_static_text_surface_pruning")
        )
        #expect(fields["is_c120_viewport_overdraw_attribution_active"] == .bool(true))
        #expect(fields["c120_viewport_width"] == .double(1366))
        #expect(fields["c120_content_width"] == .double(136600))
        #expect(fields["c120_visible_content_start_x"] == .double(64000))
        #expect(fields["c120_visible_content_end_x"] == .double(65366))
        #expect(fields["c120_visible_content_width"] == .double(1366))
        #expect(fields["c120_content_to_viewport_width_ratio"] == .double(100))
        #expect(fields["c120_full_width_timeline_layer_count"] == .int(4))
        #expect(fields["c120_full_width_layer_excess_width"] == .double(135234))
        #expect(fields["c120_full_width_layer_draw_area_ratio"] == .double(400))
        #expect(fields["c120_viewport_overdraw_owner_candidate"] == .string("full_width_timeline_layers"))
        #expect(fields["is_c121_viewport_layer_clipping_active"] == .bool(true))
        #expect(fields["c121_viewport_layer_origin_x"] == .double(64000))
        #expect(fields["c121_viewport_layer_width"] == .double(1366))
        #expect(fields["c121_clipped_timeline_layer_count"] == .int(4))
        #expect(fields["c121_full_width_timeline_layer_count_before"] == .int(4))
        #expect(fields["c121_full_width_timeline_layer_count_after"] == .int(0))
        #expect(fields["c121_layer_width_reduction_ratio"] == .double(0.99))
        #expect(fields["c121_viewport_layer_draw_area_ratio"] == .double(4))
        #expect(fields["c121_full_width_draw_area_reduction_ratio"] == .double(0.99))
        #expect(fields["c121_visible_content_coverage_ratio"] == .double(1))
        #expect(fields["c121_hit_test_overlay_preserved"] == .bool(true))
        #expect(fields["c121_viewport_layer_clipping_owner_candidate"] == .string("viewport_layer_clipping_applied"))
        #expect(fields["is_c122_static_canvas_paint_cache_attribution_active"] == .bool(true))
        #expect(fields["c122_static_canvas_source_fill_primitive_count"] == .int(96))
        #expect(fields["c122_static_canvas_surface_count"] == .int(3))
        #expect(fields["c122_static_canvas_painted_fill_primitive_count"] == .int(1))
        #expect(fields["c122_static_canvas_visible_fill_primitive_count"] == .int(96))
        #expect(fields["c122_static_canvas_fill_paint_reduction_count"] == .int(95))
        #expect(fields["c122_static_canvas_fill_paint_reduction_ratio"] == .double(0.99))
        #expect(fields["c122_static_canvas_cache_lookup_count"] == .int(3))
        #expect(fields["c122_static_canvas_cache_hit_count"] == .int(3))
        #expect(fields["c122_static_canvas_cache_miss_count"] == .int(0))
        #expect(fields["c122_static_canvas_cache_rebuild_count"] == .int(0))
        #expect(fields["c122_static_canvas_cache_fallback_render_count"] == .int(0))
        #expect(fields["c122_static_canvas_cache_eviction_count"] == .int(0))
        #expect(fields["c122_static_canvas_cache_stability_key"] == .string("3:a:z"))
        #expect(fields["c122_static_canvas_paint_cache_owner_candidate"] == .string("viewport_page_static_canvas_cache"))
        #expect(fields["is_c123_viewport_static_canvas_surface_pruning_active"] == .bool(true))
        #expect(fields["c123_static_canvas_resolved_surface_count"] == .int(3))
        #expect(fields["c123_static_canvas_drawn_surface_count"] == .int(1))
        #expect(fields["c123_static_canvas_pruned_surface_count"] == .int(2))
        #expect(fields["c123_static_canvas_surface_pruned_ratio"] == .double(0.67))
        #expect(fields["c123_static_canvas_viewport_min_x"] == .double(64000))
        #expect(fields["c123_static_canvas_viewport_max_x"] == .double(65366))
        #expect(
            fields["c123_viewport_static_canvas_surface_pruning_owner_candidate"] ==
                .string("viewport_static_canvas_surface_pruning")
        )
        #expect(fields["c117_static_canvas_draw_count"] == .int(1))
        #expect(fields["c117_static_text_tile_draw_count"] == .int(2))
        #expect(fields["c106_dynamic_overlay_layer_owner"] == .string("subtitle_frame_track_dynamic_overlay"))
        #expect(fields["c106_dynamic_overlay_count"] == .int(6))
        #expect(fields["c106_dynamic_fill_overlay_count"] == .int(1))
        #expect(fields["c106_subtitle_tail_overlay_count"] == .int(2))
        #expect(fields["c106_playhead_overlay_count"] == .int(1))
        #expect(fields["c106_frame_time_widget_overlay_count"] == .int(1))
        #expect(fields["c106_subtitle_preview_widget_overlay_count"] == .int(1))
        #expect(fields["c106_dynamic_overlay_separated_from_static_signature"] == .bool(true))
        #expect(fields["c106_static_packet_ignores_dynamic_overlay_position"] == .bool(true))
        #expect(
            fields["c106_overlay_packet_stability_key"] ==
                .string("c106-overlay-owner-v1:dynamic-fill-owner:tail-owner:playhead-owner:frame-time-owner:subtitle-preview-owner")
        )
        #expect(fields["is_c113_visible_density_primitive_pressure_evidence_active"] == .bool(true))
        #expect(fields["c113_visible_density_count"] == .int(96))
        #expect(fields["c113_static_primitive_count"] == .int(288))
        #expect(fields["c113_static_render_primitive_count"] == .int(96))
        #expect(fields["c113_interactive_segment_primitive_count"] == .int(96))
        #expect(fields["c113_chrome_overlay_primitive_count"] == .int(96))
        #expect(fields["c113_localized_playback_primitive_count"] == .int(1))
        #expect(fields["c113_dynamic_overlay_primitive_count"] == .int(6))
        #expect(fields["c113_playhead_tail_primitive_count"] == .int(1))
        #expect(fields["c113_retained_static_geometry_primitive_count"] == .int(96))
        #expect(fields["c113_retained_static_geometry_frame_span"] == .int(120))
        #expect(fields["c113_visible_primitive_density_count"] == .int(296))
        #expect(fields["c113_total_timeline_primitive_count"] == .int(296))
        #expect(fields["c113_static_like_primitive_count"] == .int(288))
        #expect(fields["c113_dynamic_primitive_count"] == .int(8))
        #expect(fields["c113_primitive_pressure_score"] == .double(3.08))
        #expect(fields["c113_primitive_pressure_violation_count"] == .int(0))
        #expect(fields["is_c113_primitive_pressure_violation_detected"] == .bool(false))
        #expect(fields["c113_static_geometry_retained_during_playback"] == .bool(true))
        #expect(fields["c113_dynamic_overlay_separated_from_static_geometry"] == .bool(true))
        #expect(fields["c113_visible_density_primitive_pressure_owner_candidate"] == .string("dense_subtitle_track_primitives"))
        #expect(fields["c113_primitive_pressure_owner_candidate"] == .string("dense_subtitle_track_primitives"))
        #expect(fields["status"] == .string("ok"))
    }

    @Test func c124ViewportPruningDoesNotReportTileFallbackWhenSurfaceCacheDrawsZero() {
        let diagnostics = SegmentTimelineRetainedStaticTextLayerDiagnostics(
            isActive: true,
            primitiveCount: 48,
            swiftUIStaticTextBodyCount: 0,
            skippedInteractiveTextBodyCount: 0,
            displayLineCount: 96,
            rasterCacheLookupCount: 48,
            rasterCacheHitCount: 48,
            rasterCacheMissCount: 0,
            rasterCacheFallbackRenderCount: 0,
            rasterCacheEvictionCount: 0,
            stabilityKey: "48:a:z",
            compositedSurfaceCount: 3,
            compositedSurfaceDrawCount: 0,
            compositedSurfaceSourceTileCount: 48,
            surfaceCacheLookupCount: 3,
            surfaceCacheHitCount: 3,
            surfaceCacheMissCount: 0,
            surfaceCacheRebuildCount: 0,
            surfaceCacheFallbackRenderCount: 0,
            surfaceCacheEvictionCount: 0,
            surfaceCacheStabilityKey: "3:a:z"
        )

        #expect(!diagnostics.isCompositedSurfaceActive)
        #expect(diagnostics.effectiveStaticTextDrawCount == 0)
        #expect(diagnostics.tileDrawReductionCount == 48)
        #expect(diagnostics.tileDrawReductionRatio == 1.0)
    }

    @Test func c114DensePrimitiveReducerKeepsOnlyInteractionCriticalPlaybackBlocks() {
        let activeID = UUID()
        let mergeID = UUID()
        let normalID = UUID()
        let criticalIDs: Set<UUID> = [activeID, mergeID]

        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.isActive(
                isPlaying: true,
                usesLocalizedPlaybackVisualTransaction: true,
                visibleBlockCount: 32,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0
            )
        )
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.keepsPerBlockPrimitive(
                isReducerActive: true,
                segmentID: activeID,
                criticalSegmentIDs: criticalIDs
            )
        )
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.keepsPerBlockPrimitive(
                isReducerActive: true,
                segmentID: mergeID,
                criticalSegmentIDs: criticalIDs
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.keepsPerBlockPrimitive(
                isReducerActive: true,
                segmentID: normalID,
                criticalSegmentIDs: criticalIDs
            )
        )
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.needsHitTestOnlyPrimitive(
                isReducerActive: true,
                segmentID: normalID,
                criticalSegmentIDs: criticalIDs
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.needsHitTestOnlyPrimitive(
                isReducerActive: true,
                segmentID: activeID,
                criticalSegmentIDs: criticalIDs
            )
        )
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.keepsPerBlockPrimitive(
                isReducerActive: false,
                segmentID: normalID,
                criticalSegmentIDs: criticalIDs
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.needsHitTestOnlyPrimitive(
                isReducerActive: false,
                segmentID: normalID,
                criticalSegmentIDs: criticalIDs
            )
        )
    }

    @Test func lowZoomStableRenderWindowDefaultsToBoundedPagedMaterialization() {
        #expect(!SegmentTimelineLowZoomStableRenderWindowPolicy.defaultIsEnabled)
    }

    @Test func lowZoomStableRenderWindowUsesPressureAdjustedBoundedReadOnlyGeometry() {
        // The explicit A/B override can still compare full-range materialization
        // against the production paged-window path.
        #expect(
            SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: 85_000,
                cacheSheddingLevel: .none
            )
        )
        // Warning pressure halves the experimental resident-width budget.
        #expect(
            SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: 94_640,
                cacheSheddingLevel: .trimHalf
            )
        )
        // Editing zoom keeps the viewport-tracking window (edit bodies must
        // not pre-materialize off-screen).
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: true,
                isPinchInteractionActive: false,
                contentWidth: 85_000,
                cacheSheddingLevel: .none
            )
        )
        // A pinch changes geometry every tick anyway; the visible-only
        // window stays cheaper mid-gesture.
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: true,
                contentWidth: 85_000,
                cacheSheddingLevel: .none
            )
        )
        // Hidden blocks (escape-hatch suppression) have no window to widen.
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: false,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: 85_000,
                cacheSheddingLevel: .none
            )
        )
        // Force-off escape hatch wins over every activation condition.
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: false,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: 85_000,
                cacheSheddingLevel: .none
            )
        )
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: SegmentTimelineLowZoomStableRenderWindowPolicy
                    .maximumResidentContentWidth + 1,
                cacheSheddingLevel: .none
            )
        )
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: SegmentTimelineLowZoomStableRenderWindowPolicy
                    .warningMaximumResidentContentWidth + 1,
                cacheSheddingLevel: .trimHalf
            )
        )
        #expect(
            !SegmentTimelineLowZoomStableRenderWindowPolicy.usesFullRangeRenderWindow(
                isEnabled: true,
                showsBlocks: true,
                allowsTimelineEditing: false,
                isPinchInteractionActive: false,
                contentWidth: 85_000,
                cacheSheddingLevel: .purgeAll
            )
        )
    }

    @Test func lowZoomLODWiringDefaultsToEnabledAfterOwnerApproval() {
        // Owner approved default-ON (2026-07-10) after DEX-099/100 device proof;
        // AISS_NLE_LOW_ZOOM_LOD=0 remains the force-off escape hatch.
        #expect(SegmentTimelineLowZoomLODWiring.defaultIsEnabled)
    }

    @Test func lowZoomLODWiringQuantizesAndCoalescesSubPixelRuns() {
        let segment = SubtitleSegment(index: 0, start: 0, end: 1, text: "Hello")
        let gapSegment = SubtitleSegment(index: 1, start: 1, end: 2, text: "", isGap: true)
        func renderBlock(_ segment: SubtitleSegment, x: CGFloat, width: CGFloat) -> SegmentTimelineRenderBlock {
            SegmentTimelineRenderBlock(
                id: UUID(),
                segment: segment,
                rect: CGRect(x: x, y: 10, width: width, height: 44)
            )
        }
        // Three adjacent sub-pixel subtitle blocks, one gap, one wide block.
        let a = renderBlock(segment, x: 0, width: 0.2)
        let b = renderBlock(segment, x: 0.2, width: 0.2)
        let c = renderBlock(segment, x: 0.4, width: 0.2)
        let gap = renderBlock(gapSegment, x: 0.6, width: 0.2)
        let wide = renderBlock(segment, x: 0.8, width: 200)

        let transformed = SegmentTimelineLowZoomLODWiring.staticRenderBlocks(
            renderBlocks: [a, b, c, gap, wide],
            displayScale: 2,
            disablesCoalescing: false
        )
        // The three same-kind sub-pixel blocks merge into one aggregate
        // keeping the first source identity; the gap boundary splits the
        // run; the wide block passes through.
        #expect(transformed.count == 3)
        #expect(transformed[0].id == a.id)
        #expect(!transformed[0].segment.isGap)
        #expect(transformed[0].internalSeparatorXs.count == 2)
        #expect(transformed[0].internalSeparatorXs[0] < transformed[0].internalSeparatorXs[1])
        #expect(transformed[1].id == gap.id)
        #expect(transformed[1].segment.isGap)
        #expect(transformed[2].id == wide.id)
        // Aggregate spans the merged run.
        #expect(transformed[0].rect.minX == 0)
        #expect(abs(transformed[0].rect.maxX - 0.5) <= 0.25 + 0.0001)

        // disablesCoalescing keeps per-block identity (merge preview safety),
        // quantization still applies.
        let unmerged = SegmentTimelineLowZoomLODWiring.staticRenderBlocks(
            renderBlocks: [a, b, c, gap, wide],
            displayScale: 2,
            disablesCoalescing: true
        )
        #expect(unmerged.count == 5)
        #expect(unmerged.map(\.id) == [a.id, b.id, c.id, gap.id, wide.id])
        #expect(unmerged.allSatisfy { $0.internalSeparatorXs.isEmpty })
    }

    @Test func lowZoomGroupedFillKeepsPresentationOnlyBoundarySeparators() {
        let segment = SubtitleSegment(index: 0, start: 0, end: 1, text: "Hello")
        let blocks = (0..<3).map { index in
            SegmentTimelineRenderBlock(
                id: UUID(),
                segment: segment,
                rect: CGRect(x: CGFloat(index) * 0.4, y: 10, width: 0.4, height: 44)
            )
        }

        let grouped = SegmentTimelineLowZoomLODWiring.staticRenderBlocks(
            renderBlocks: blocks,
            displayScale: 2,
            disablesCoalescing: false,
            visualGroupingMaxGap: SegmentTimelineReadOnlyVisualGroupingPolicy.maximumPointGap(
                displayScale: 2
            )
        )
        #expect(grouped.count == 1)
        #expect(grouped[0].internalSeparatorXs.count == 2)

        let primitives = SubtitleSegmentTrackStaticFillPrimitiveFactory.primitives(
            renderBlocks: grouped,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false,
            showsBoundaryArrows: false,
            allowsTimelineEditing: false,
            palette: EditorChromePalette(isWhiteModeEnabled: false, accentTheme: .blue),
            displayScale: 2
        )
        #expect(primitives.count == 3)
        #expect(primitives.dropFirst().allSatisfy { $0.rect.width == 0.5 })
    }

    @Test func lowZoomLODWiringQuantizationCollapsesSubBucketMovement() {
        let segment = SubtitleSegment(index: 0, start: 0, end: 1, text: "Hello")
        let id = UUID()
        func blocks(atX x: CGFloat) -> [SegmentTimelineRenderBlock] {
            [SegmentTimelineRenderBlock(
                id: id,
                segment: segment,
                rect: CGRect(x: x, y: 10, width: 300, height: 44)
            )]
        }
        let before = SegmentTimelineLowZoomLODWiring.staticRenderBlocks(
            renderBlocks: blocks(atX: 100),
            displayScale: 2,
            disablesCoalescing: false
        )
        // Sub-bucket (< quarter-pixel) movement compares equal after
        // quantization, so the static signature stops churning.
        let after = SegmentTimelineLowZoomLODWiring.staticRenderBlocks(
            renderBlocks: blocks(atX: 100.05),
            displayScale: 2,
            disablesCoalescing: false
        )
        #expect(before == after)
    }

    @Test func c114IdleDenseReducerActivatesOnlyForDenseNonInteractiveFitZoom() {
        // Dense idle fit-zoom: 500 blocks over a 1000pt viewport (2pt/block).
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Exactly at the average-width threshold stays active.
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 100,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 100 * SegmentTimelineDensePrimitiveReducerPolicy.idleDenseMaxAveragePointsPerBlock
            )
        )
        // Wide blocks keep the full per-view interaction path.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 40,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Playback is owned by the localized-playback reducer path.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: true,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Subtitle edit mode now keeps the dense reducer active (owner
        // directive 20260708: fit-zoom edit-mode entry lag / late keyboard).
        // Critical segments (selected/editing/handles) keep full views and
        // the C137 overlay routes edit-mode taps to editing-focus transfer.
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: true,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Edit mode with the keyboard up (editing text block on the critical
        // editing segment) stays active — that block keeps its text field.
        #expect(
            SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: true,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 1,
                viewportWidth: 1000
            )
        )
        // Visible boundary arrows still force full per-block views in edit
        // mode too (zoomed-in editing keeps arrow handle affordances).
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: true,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: true,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Live track gestures must not lose their gesture-owning views.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: true,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Visible boundary arrows imply per-block handle affordances.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: true,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        // Any live SwiftUI text body (static or editing) opts out.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 1,
                editingTextBlockCount: 0,
                viewportWidth: 1000
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 1,
                viewportWidth: 1000
            )
        )
        // Below the dense-count threshold stays per-view.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 31,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 100
            )
        )
        // Invalid viewport width fails closed to current behavior.
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: false,
                isSubtitleEditModeActive: false,
                hasActiveTrackGesture: false,
                showsBoundaryArrowHandles: false,
                visibleBlockCount: 500,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0,
                viewportWidth: 0
            )
        )
    }

    @Test func c137DenseHitTestOverlayMapsContentLocationToTargetAndTapFrame() {
        #expect(
            SegmentTimelineDenseHitTestOverlayPolicy.isActive(
                isReducerActive: true,
                hitTestOnlyTargetCount: 2
            )
        )
        #expect(
            !SegmentTimelineDenseHitTestOverlayPolicy.isActive(
                isReducerActive: false,
                hitTestOnlyTargetCount: 2
            )
        )

        let gapIndex = SegmentTimelineDenseHitTestOverlayPolicy.targetIndex(
            atContentX: 42,
            targetCount: 2,
            isGapAt: { $0 == 0 },
            startXAt: { $0 == 0 ? 20 : 120 },
            widthAt: { $0 == 0 ? 40 : 80 },
            visualXAt: { $0 == 0 ? 20 : 128 },
            visualWidthAt: { $0 == 0 ? 40 : 64 }
        )
        let subtitleIndex = SegmentTimelineDenseHitTestOverlayPolicy.targetIndex(
            atContentX: 130,
            targetCount: 2,
            isGapAt: { $0 == 0 },
            startXAt: { $0 == 0 ? 20 : 120 },
            widthAt: { $0 == 0 ? 40 : 80 },
            visualXAt: { $0 == 0 ? 20 : 128 },
            visualWidthAt: { $0 == 0 ? 40 : 64 }
        )
        let localX = SegmentTimelineDenseHitTestOverlayPolicy.localX(
            forContentX: 130,
            isGap: false,
            startX: 120,
            width: 80,
            visualX: 128,
            visualWidth: 64
        )
        let tapFrame = SegmentTimelineDenseHitTestOverlayPolicy.tapFrame(
            localX: localX,
            width: 64,
            startFrame: 300,
            endFrame: 420
        )

        #expect(gapIndex == 0)
        #expect(subtitleIndex == 1)
        #expect(localX == 2)
        #expect(tapFrame == 304)
    }

    @Test func denseHitTestUsesTheThirtyPointFootprintAndLargestOverlap() {
        let index = SegmentTimelineDenseHitTestOverlayPolicy.targetIndex(
            atContentX: 48,
            targetCount: 2,
            stableIDAt: { $0 == 0 ? "left" : "right" },
            isGapAt: { _ in false },
            startXAt: { $0 == 0 ? 0 : 50 },
            widthAt: { _ in 50 },
            visualXAt: { $0 == 0 ? 0 : 50 },
            visualWidthAt: { _ in 50 }
        )

        #expect(index == 0)
    }

    @Test func denseHitTestDoesNotDiscardALargerLateTargetAfterResolverDefaultCap() {
        let index = SegmentTimelineDenseHitTestOverlayPolicy.targetIndex(
            atContentX: 0,
            targetCount: 301,
            stableIDAt: { "target-\($0)" },
            isGapAt: { _ in false },
            startXAt: { index in index == 300 ? -15 : -4 },
            widthAt: { index in index == 300 ? 30 : 8 },
            visualXAt: { index in index == 300 ? -15 : -4 },
            visualWidthAt: { index in index == 300 ? 30 : 8 }
        )

        #expect(index == 300)
    }

    @Test func denseHitTestExcludesTargetsOwnedByAnotherOverlay() {
        let index = SegmentTimelineDenseHitTestOverlayPolicy.targetIndex(
            atContentX: 49,
            targetCount: 2,
            isEligibleAt: { $0 == 1 },
            stableIDAt: { $0 == 0 ? "owned" : "eligible" },
            isGapAt: { _ in false },
            startXAt: { $0 == 0 ? 0 : 50 },
            widthAt: { _ in 50 },
            visualXAt: { $0 == 0 ? 0 : 50 },
            visualWidthAt: { _ in 50 }
        )

        #expect(index == 1)
    }

    @Test func c114DensePrimitiveReducerStaysOffWhenVisibleTextOrEditingNeedsBodies() {
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActive(
                isPlaying: true,
                usesLocalizedPlaybackVisualTransaction: true,
                visibleBlockCount: 96,
                staticTextBlockCount: 1,
                editingTextBlockCount: 0
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActive(
                isPlaying: true,
                usesLocalizedPlaybackVisualTransaction: true,
                visibleBlockCount: 96,
                staticTextBlockCount: 0,
                editingTextBlockCount: 1
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActive(
                isPlaying: true,
                usesLocalizedPlaybackVisualTransaction: false,
                visibleBlockCount: 96,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0
            )
        )
        #expect(
            !SegmentTimelineDensePrimitiveReducerPolicy.isActive(
                isPlaying: true,
                usesLocalizedPlaybackVisualTransaction: true,
                visibleBlockCount: 31,
                staticTextBlockCount: 0,
                editingTextBlockCount: 0
            )
        )
    }

    @Test func c114RenderPacketDiagnosticsExposeReducedPrimitiveCounts() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]

        let fields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 1,
            renderBlocks: renderBlocks,
            contentWidth: 240,
            currentFrame: 42,
            totalFrames: 900,
            sourceFPS: 30,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: true,
            primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics(
                staticRenderPrimitiveCount: 96,
                interactiveSegmentPrimitiveCount: 1,
                chromeOverlayPrimitiveCount: 1,
                localizedPlaybackPrimitiveCount: 1,
                dynamicOverlayPrimitiveCount: 3,
                playheadTailPrimitiveCount: 1,
                retainedStaticGeometryPrimitiveCount: 96,
                retainedStaticGeometryFrameSpan: 120,
                staticGeometryRetainedDuringPlayback: true,
                dynamicOverlaySeparatedFromStaticGeometry: true
            ),
            densePrimitiveReducerDiagnostics: SegmentTimelineDensePrimitiveReducerDiagnostics(
                isActive: true,
                visibleBlockCount: 96,
                baselineInteractiveSegmentPrimitiveCount: 96,
                baselineChromeOverlayPrimitiveCount: 96,
                interactionCriticalSegmentCount: 1,
                trackHitTestOverlayPrimitiveCount: 1
            )
        )

        #expect(fields["is_c114_dense_track_primitive_reducer_active"] == .bool(true))
        #expect(fields["is_c114_dense_subtitle_track_primitive_reducer_active"] == .bool(true))
        #expect(fields["c114_visible_block_count"] == .int(96))
        #expect(fields["c114_baseline_static_primitive_count"] == .int(288))
        #expect(fields["c114_static_primitive_count"] == .int(98))
        #expect(fields["c114_reduced_static_primitive_count"] == .int(98))
        #expect(fields["c114_interactive_segment_primitive_count"] == .int(1))
        #expect(fields["c114_chrome_overlay_primitive_count"] == .int(1))
        #expect(fields["c114_interactive_primitive_reduction_count"] == .int(95))
        #expect(fields["c114_interactive_segment_primitive_skipped_count"] == .int(95))
        #expect(fields["c114_chrome_primitive_reduction_count"] == .int(95))
        #expect(fields["c114_chrome_overlay_primitive_skipped_count"] == .int(95))
        #expect(fields["c114_static_primitive_pressure_reduction_count"] == .int(190))
        #expect(fields["c114_static_primitive_reduction_count"] == .int(190))
        #expect(fields["c114_static_primitive_reduction_ratio"] == .double(0.66))
        #expect(fields["c114_reduced_static_primitive_pressure_score"] == .double(1.02))
        #expect(fields["c114_hit_test_only_primitive_count"] == .int(1))
        #expect(fields["c114_input_hit_test_primitive_count"] == .int(2))
        #expect(fields["c114_input_hit_test_coverage_count"] == .int(96))
        #expect(fields["c114_input_hit_test_preservation_violation_count"] == .int(0))
        #expect(fields["c114_interaction_critical_segment_count"] == .int(1))
        #expect(fields["is_c137_track_hit_test_overlay_active"] == .bool(true))
        #expect(fields["c137_track_hit_test_overlay_primitive_count"] == .int(1))
        #expect(fields["c137_track_hit_test_overlay_target_count"] == .int(95))
        #expect(fields["c137_input_hit_test_primitive_reduction_count"] == .int(94))
        #expect(fields["c137_track_hit_test_overlay_owner_candidate"] == .string("track_level_hit_test_overlay"))
        #expect(fields["c114_dense_subtitle_track_primitive_reducer_violation_count"] == .int(0))
        #expect(fields["c114_dense_track_primitive_reducer_violation_count"] == .int(0))
        #expect(fields["c114_dense_subtitle_track_primitive_reducer_owner_candidate"] == .string("dense_subtitle_track_primitives_reduced"))
        #expect(fields["c114_dense_track_primitive_reducer_owner_candidate"] == .string("dense_subtitle_track_primitives_reduced"))
    }

    @Test func c113PrimitivePressureDiagnosticsCanSelectDynamicOverlayOwner() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]

        let fields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 1,
            renderBlocks: renderBlocks,
            contentWidth: 240,
            currentFrame: 42,
            totalFrames: 900,
            sourceFPS: 30,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: false,
            primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics(
                staticRenderPrimitiveCount: 2,
                interactiveSegmentPrimitiveCount: 0,
                chromeOverlayPrimitiveCount: 0,
                localizedPlaybackPrimitiveCount: 0,
                dynamicOverlayPrimitiveCount: 5,
                playheadTailPrimitiveCount: 0,
                retainedStaticGeometryPrimitiveCount: 2,
                retainedStaticGeometryFrameSpan: 0,
                staticGeometryRetainedDuringPlayback: true,
                dynamicOverlaySeparatedFromStaticGeometry: true
            )
        )

        #expect(fields["c113_visible_density_count"] == .int(2))
        #expect(fields["c113_static_primitive_count"] == .int(2))
        #expect(fields["c113_visible_primitive_density_count"] == .int(7))
        #expect(fields["c113_dynamic_primitive_count"] == .int(5))
        #expect(fields["c113_primitive_pressure_score"] == .double(3.5))
        #expect(fields["c113_dynamic_overlay_separated_from_static_geometry"] == .bool(true))
        #expect(fields["c113_visible_density_primitive_pressure_owner_candidate"] == .string("dynamic_primitive_pressure"))
        #expect(fields["c113_primitive_pressure_owner_candidate"] == .string("dynamic_primitive_pressure"))
    }

    @Test func c113PrimitivePressureDiagnosticsPrioritizesMissingRetainedGeometry() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]

        let fields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 1,
            renderBlocks: renderBlocks,
            contentWidth: 240,
            currentFrame: 42,
            totalFrames: 900,
            sourceFPS: 30,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: false,
            primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics(
                staticRenderPrimitiveCount: 96,
                interactiveSegmentPrimitiveCount: 96,
                chromeOverlayPrimitiveCount: 96,
                localizedPlaybackPrimitiveCount: 0,
                dynamicOverlayPrimitiveCount: 1,
                playheadTailPrimitiveCount: 0,
                retainedStaticGeometryPrimitiveCount: 0,
                retainedStaticGeometryFrameSpan: 0,
                staticGeometryRetainedDuringPlayback: false,
                dynamicOverlaySeparatedFromStaticGeometry: true
            )
        )

        #expect(fields["c113_visible_density_primitive_pressure_owner_candidate"] == .string("retained_static_geometry"))
        #expect(fields["c113_primitive_pressure_owner_candidate"] == .string("retained_static_geometry"))
    }

    @Test func c106OverlayPacketStabilityKeyIgnoresPlaybackFramePosition() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]
        let signatureID = staticSignature(renderBlocks: renderBlocks).c104StableDiagnosticsID
        let dynamicOverlayDiagnostics = SegmentTimelineDynamicOverlayDiagnostics(
            dynamicFillOverlayCount: 1,
            subtitleTailOverlayCount: 1,
            playheadOverlayCount: 1,
            frameTimeWidgetOverlayCount: 1,
            subtitlePreviewWidgetOverlayCount: 0
        )

        let frame42Fields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 1,
            renderBlocks: renderBlocks,
            contentWidth: 456.789,
            currentFrame: 42,
            totalFrames: 900,
            sourceFPS: 29.97,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: true,
            renderFrameRange: 100...220,
            staticRenderSignatureID: signatureID,
            dynamicOverlayDiagnostics: dynamicOverlayDiagnostics
        )
        let frame43Fields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 2,
            renderBlocks: renderBlocks,
            contentWidth: 456.789,
            currentFrame: 43,
            totalFrames: 900,
            sourceFPS: 29.97,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: true,
            renderFrameRange: 100...220,
            staticRenderSignatureID: signatureID,
            dynamicOverlayDiagnostics: dynamicOverlayDiagnostics
        )

        #expect(frame42Fields["c104_render_packet_stability_key"] == frame43Fields["c104_render_packet_stability_key"])
        #expect(frame42Fields["c106_overlay_packet_stability_key"] == frame43Fields["c106_overlay_packet_stability_key"])
        #expect(frame42Fields["current_frame"] != frame43Fields["current_frame"])
    }

    @Test func c106OverlayPacketStabilityKeyTracksLayerOwnershipNotPrimitiveCount() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let renderBlocks = [renderBlock(for: segment, x: 20)]
        let signatureID = staticSignature(renderBlocks: renderBlocks).c104StableDiagnosticsID
        let singleTailOverlay = SegmentTimelineDynamicOverlayDiagnostics(
            dynamicFillOverlayCount: 1,
            subtitleTailOverlayCount: 1,
            playheadOverlayCount: 1,
            frameTimeWidgetOverlayCount: 1,
            subtitlePreviewWidgetOverlayCount: 1
        )
        let doubleTailOverlay = SegmentTimelineDynamicOverlayDiagnostics(
            dynamicFillOverlayCount: 1,
            subtitleTailOverlayCount: 2,
            playheadOverlayCount: 1,
            frameTimeWidgetOverlayCount: 1,
            subtitlePreviewWidgetOverlayCount: 1
        )

        let singleTailFields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 1,
            renderBlocks: renderBlocks,
            contentWidth: 456.789,
            currentFrame: 126,
            totalFrames: 900,
            sourceFPS: 29.97,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: true,
            renderFrameRange: 100...220,
            staticRenderSignatureID: signatureID,
            dynamicOverlayDiagnostics: singleTailOverlay
        )
        let doubleTailFields = SegmentTimelineRenderPacketDiagnostics.fields(
            reason: "playback_tick",
            sampleIndex: 2,
            renderBlocks: renderBlocks,
            contentWidth: 456.789,
            currentFrame: 342,
            totalFrames: 900,
            sourceFPS: 29.97,
            observerFPS: 30,
            displayFPS: 120,
            isPlaying: true,
            retainedPlaybackWindow: true,
            renderFrameRange: 100...220,
            staticRenderSignatureID: signatureID,
            dynamicOverlayDiagnostics: doubleTailOverlay
        )

        #expect(singleTailFields["c106_dynamic_overlay_count"] == .int(5))
        #expect(doubleTailFields["c106_dynamic_overlay_count"] == .int(6))
        #expect(
            singleTailFields["c106_overlay_packet_stability_key"] ==
                doubleTailFields["c106_overlay_packet_stability_key"]
        )
    }

    @Test func coalescingClassifiesPureViewportShiftAsTransformOnly() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let base = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])
        let shifted = staticSignature(renderBlocks: [renderBlock(for: segment, x: 260)])
        let identical = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])

        // A pan/zoom/scroll keeps the same block identity/order/gap flag and
        // only shifts rects — and it is the exact case `rebuildReason` flags as
        // `.geometry`, which is what makes coalescing safe there.
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildReason(previous: base, current: shifted) == .geometry
        )
        #expect(
            SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: base,
                current: shifted
            ) == .transformOnly
        )
        #expect(
            SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: base,
                current: identical
            ) == .none
        )
    }

    @Test func coalescingClassifiesBlockSetGapFlipOrFirstRenderAsStructural() {
        let a = SubtitleSegment(index: 1, start: 1, end: 3, text: "A")
        let b = SubtitleSegment(index: 2, start: 4, end: 6, text: "B")
        let base = staticSignature(renderBlocks: [renderBlock(for: a, x: 20)])

        let blockAdded = staticSignature(
            renderBlocks: [renderBlock(for: a, x: 20), renderBlock(for: b, x: 200)]
        )
        let identityChanged = staticSignature(renderBlocks: [renderBlock(for: b, x: 20)])
        let gap = SubtitleSegment(id: a.id, index: 1, start: 1, end: 3, text: "", isGap: true)
        let gapFlip = staticSignature(renderBlocks: [renderBlock(for: gap, x: 20)])

        #expect(
            SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: base,
                current: blockAdded
            ) == .structural
        )
        #expect(
            SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: base,
                current: identityChanged
            ) == .structural
        )
        #expect(
            SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: base,
                current: gapFlip
            ) == .structural
        )
        #expect(
            SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: nil,
                current: base
            ) == .structural
        )
    }

    @Test func coalescingRetainsPureTransformOnlyWhileMovementInFlight() {
        typealias Coalescing = SegmentTimelineStaticRenderCoalescingPolicy

        // Pure viewport transform mid-movement retains and defers the rebuild.
        #expect(
            Coalescing.decision(
                reason: .geometry,
                geometryChangeClass: .transformOnly,
                isViewportMovementInFlight: true
            ) == .retain
        )
        // The same transform, once movement settles, rebuilds a crisp surface.
        #expect(
            Coalescing.decision(
                reason: .geometry,
                geometryChangeClass: .transformOnly,
                isViewportMovementInFlight: false
            ) == .rebuild
        )
        // Structural geometry always rebuilds, even mid-movement.
        #expect(
            Coalescing.decision(
                reason: .geometry,
                geometryChangeClass: .structural,
                isViewportMovementInFlight: true
            ) == .rebuild
        )
        // Non-geometry rebuild reasons are never coalesced.
        for reason in [SegmentTimelineStaticRenderCacheRebuildReason.firstRender, .mergePreview, .palette] {
            #expect(
                Coalescing.decision(
                    reason: reason,
                    geometryChangeClass: .transformOnly,
                    isViewportMovementInFlight: true
                ) == .rebuild
            )
        }
        // No rebuild reason: nothing to rebuild, keep the surface.
        #expect(
            Coalescing.decision(
                reason: nil,
                geometryChangeClass: .none,
                isViewportMovementInFlight: false
            ) == .retain
        )
    }

    @Test func staticSurfaceTransformScalesLinearlyAboutContentOrigin() {
        typealias TransformPolicy = SegmentTimelineStaticSurfaceTransformPolicy

        #expect(
            TransformPolicy.viewportTransform(baseContentWidth: 1_000, currentContentWidth: 2_000)
                == TransformPolicy.ViewportTransform(scaleX: 2, translateX: 0)
        )
        #expect(
            TransformPolicy.viewportTransform(baseContentWidth: 4_000, currentContentWidth: 1_000)
                == TransformPolicy.ViewportTransform(scaleX: 0.25, translateX: 0)
        )
        // Equal widths and degenerate inputs fall back to identity.
        #expect(
            TransformPolicy.viewportTransform(baseContentWidth: 1_500, currentContentWidth: 1_500)
                == .identity
        )
        #expect(
            TransformPolicy.viewportTransform(baseContentWidth: 0, currentContentWidth: 1_000)
                == .identity
        )
    }

    @Test func staticSurfaceTransformFallbackShipsEnabledForPinch() {
        #expect(SegmentTimelineStaticSurfaceTransformWiring.defaultIsEnabled)
        #expect(
            SegmentTimelineStaticSurfaceTransformWiring
                .maxScaleDriftForCrispReuse == 4_800
        )
    }

    @Test func staticSurfaceProjectionReusesTransformOnlyWithinCrispBound() {
        typealias TransformPolicy = SegmentTimelineStaticSurfaceTransformPolicy

        // Pure transform within the scale-drift bound reuses the base surface.
        #expect(
            TransformPolicy.projection(
                geometryChangeClass: .transformOnly,
                baseContentWidth: 1_000,
                currentContentWidth: 1_500,
                maxScaleDriftForCrispReuse: 2
            ) == .reuse(TransformPolicy.ViewportTransform(scaleX: 1.5, translateX: 0))
        )
        // No geometry change reuses with the identity transform.
        #expect(
            TransformPolicy.projection(
                geometryChangeClass: .none,
                baseContentWidth: 1_000,
                currentContentWidth: 1_000,
                maxScaleDriftForCrispReuse: 2
            ) == .reuse(.identity)
        )
    }

    @Test func staticSurfaceProjectionRerastersOnStructuralChangeOrScaleDrift() {
        typealias TransformPolicy = SegmentTimelineStaticSurfaceTransformPolicy

        // Structural change invalidates the base surface entirely.
        #expect(
            TransformPolicy.projection(
                geometryChangeClass: .structural,
                baseContentWidth: 1_000,
                currentContentWidth: 1_100,
                maxScaleDriftForCrispReuse: 2
            ) == .reraster
        )
        // Zoom-in past the crispness bound re-rasters at the new scale.
        #expect(
            TransformPolicy.projection(
                geometryChangeClass: .transformOnly,
                baseContentWidth: 1_000,
                currentContentWidth: 3_000,
                maxScaleDriftForCrispReuse: 2
            ) == .reraster
        )
        // Zoom-out past the bound (drift measured as 1/scale) also re-rasters.
        #expect(
            TransformPolicy.projection(
                geometryChangeClass: .transformOnly,
                baseContentWidth: 3_000,
                currentContentWidth: 1_000,
                maxScaleDriftForCrispReuse: 2
            ) == .reraster
        )
        // Degenerate content width re-rasters rather than reusing a bad base.
        #expect(
            TransformPolicy.projection(
                geometryChangeClass: .transformOnly,
                baseContentWidth: 0,
                currentContentWidth: 1_000,
                maxScaleDriftForCrispReuse: 2
            ) == .reraster
        )
    }

    @Test func zoomAwareQuantizationCollapsesSubBucketRectShifts() {
        typealias Quant = SegmentTimelineStaticRenderQuantizationPolicy

        #expect(Quant.quantize(103, bucket: 10) == 100)
        #expect(Quant.quantize(104, bucket: 10) == 100)
        #expect(Quant.quantize(107, bucket: 10) == 110)
        // Invalid bucket leaves the value untouched.
        #expect(Quant.quantize(103, bucket: 0) == 103)

        let base = Quant.quantizedRect(CGRect(x: 103, y: 5, width: 20, height: 44), bucket: 10)
        let subBucketShift = Quant.quantizedRect(CGRect(x: 104, y: 5, width: 20, height: 44), bucket: 10)
        let supraBucketShift = Quant.quantizedRect(CGRect(x: 107, y: 5, width: 20, height: 44), bucket: 10)

        #expect(base == CGRect(x: 100, y: 5, width: 20, height: 44))
        #expect(base == subBucketShift)
        #expect(base != supraBucketShift)
    }

    @Test func zoomAwareQuantizationBucketScalesWithContentPixelDensityAndFloors() {
        typealias Quant = SegmentTimelineStaticRenderQuantizationPolicy

        #expect(Quant.quantizationBucket(contentPointsPerScreenPixel: 10, minimumBucket: 1) == 5)
        // Below the floor at high zoom the minimum bucket wins.
        #expect(Quant.quantizationBucket(contentPointsPerScreenPixel: 0.5, minimumBucket: 1) == 1)
        // Degenerate density falls back to the floor.
        #expect(Quant.quantizationBucket(contentPointsPerScreenPixel: -1, minimumBucket: 2) == 2)
    }

    @Test func lowZoomCoalescingMergesAdjacentSubPixelSameKindBlocks() {
        typealias Coalescing = SegmentTimelineLowZoomBlockCoalescingPolicy

        let b1 = signatureBlock(x: 0, width: 2, isGap: false)
        let b2 = signatureBlock(x: 2, width: 2, isGap: false)
        let b3 = signatureBlock(x: 4, width: 2, isGap: false)
        let wide = signatureBlock(x: 6, width: 20, isGap: false)
        let smallGap = signatureBlock(x: 26, width: 2, isGap: true)
        let smallSubtitle = signatureBlock(x: 28, width: 2, isGap: false)

        let result = Coalescing.coalesce(
            blocks: [b1, b2, b3, wide, smallGap, smallSubtitle],
            minRenderWidth: 5
        )

        #expect(result.count == 4)
        // Adjacent sub-pixel same-kind run merges into one aggregate spanning it.
        #expect(result[0].ids == [b1.id, b2.id, b3.id])
        #expect(result[0].rect == CGRect(x: 0, y: 12, width: 6, height: 44))
        #expect(result[0].isGap == false)
        // The wide block passes through untouched.
        #expect(result[1].ids == [wide.id])
        // A gap↔subtitle kind boundary splits the run.
        #expect(result[2].ids == [smallGap.id])
        #expect(result[2].isGap == true)
        #expect(result[3].ids == [smallSubtitle.id])
        #expect(result[3].isGap == false)
    }

    @Test func lowZoomCoalescingUsesFullUnionRectForDifferentVerticalExtents() {
        typealias Coalescing = SegmentTimelineLowZoomBlockCoalescingPolicy

        let upper = signatureBlock(x: 0, width: 2, y: 10, height: 12, isGap: false)
        let lower = signatureBlock(x: 2, width: 2, y: 30, height: 20, isGap: false)

        let result = Coalescing.coalesce(blocks: [upper, lower], minRenderWidth: 5)

        #expect(result.count == 1)
        #expect(result[0].rect == CGRect(x: 0, y: 10, width: 4, height: 40))
    }

    @Test func lowZoomCoalescingDoesNotMergeSeparatedSameKindBlocks() {
        typealias Coalescing = SegmentTimelineLowZoomBlockCoalescingPolicy

        let left = signatureBlock(x: 0, width: 2, isGap: false)
        let separated = signatureBlock(x: 12, width: 2, isGap: false)

        let result = Coalescing.coalesce(blocks: [left, separated], minRenderWidth: 5)

        #expect(result.map(\.ids) == [[left.id], [separated.id]])
        #expect(result.map(\.rect) == [left.rect, separated.rect])
    }

    @Test func readOnlyVisualGroupingMatchesDesktopUltraDenseThresholds() {
        typealias Policy = SegmentTimelineReadOnlyVisualGroupingPolicy

        #expect(Policy.isEnabled(allowsTimelineEditing: false, visibleBlockCount: 180, pixelsPerSecond: 100))
        #expect(Policy.isEnabled(allowsTimelineEditing: false, visibleBlockCount: 72, pixelsPerSecond: 23.9))
        #expect(Policy.isEnabled(allowsTimelineEditing: false, visibleBlockCount: 32, pixelsPerSecond: 9.9))
        #expect(!Policy.isEnabled(allowsTimelineEditing: true, visibleBlockCount: 500, pixelsPerSecond: 1))
        #expect(!Policy.isEnabled(allowsTimelineEditing: false, visibleBlockCount: 71, pixelsPerSecond: 24))
        #expect(Policy.maximumPointGap(displayScale: 2) == 2)
    }

    @Test func lowZoomOverviewShowsBlocksAtEveryZoomByDefault() {
        typealias Policy = SegmentTimelineLowZoomBlockVisibilityPolicy

        // Owner: AISS behavior — real segment blocks render at every zoom.
        // The suppression stays available only via AISS_NLE_HIDE_LOW_ZOOM_BLOCKS=1.
        #expect(!Policy.defaultIsEnabled)
        #expect(Policy.showsBlocks(zoomPercent: 0))
        #expect(Policy.showsBlocks(zoomPercent: 49))
        #expect(Policy.showsBlocks(zoomPercent: 50))
        #expect(Policy.showsBlocks(zoomPercent: 51))
        #expect(Policy.showsBlocks(zoomPercent: 100))
    }

    @Test func readOnlyVisualGroupingCoalescesSmallGapsButPreservesInteractiveBlock() {
        typealias Coalescing = SegmentTimelineLowZoomBlockCoalescingPolicy

        let left = signatureBlock(x: 0, width: 2, isGap: false)
        let selected = signatureBlock(x: 4, width: 2, isGap: false)
        let right = signatureBlock(x: 8, width: 2, isGap: false)
        let far = signatureBlock(x: 16, width: 2, isGap: false)

        let result = Coalescing.coalesce(
            blocks: [left, selected, right, far],
            minRenderWidth: 2,
            maxVisualGap: 2,
            preservedIDs: [selected.id]
        )

        #expect(result.map(\.ids) == [[left.id], [selected.id], [right.id], [far.id]])

        let unselected = Coalescing.coalesce(
            blocks: [left, selected, right, far],
            minRenderWidth: 2,
            maxVisualGap: 2
        )
        #expect(unselected.map(\.ids) == [[left.id, selected.id, right.id], [far.id]])
        // The aggregation result contains only visual representatives; all
        // source ids remain recoverable and the source blocks are untouched.
        #expect(unselected.flatMap(\.ids) == [left.id, selected.id, right.id, far.id])
    }

    @Test func lowZoomCoalescingPassesThroughWhenThresholdDisabledOrEmpty() {
        typealias Coalescing = SegmentTimelineLowZoomBlockCoalescingPolicy

        let a = signatureBlock(x: 0, width: 2, isGap: false)
        let b = signatureBlock(x: 2, width: 2, isGap: false)

        // Non-positive threshold disables coalescing: every block passes through.
        let passthrough = Coalescing.coalesce(blocks: [a, b], minRenderWidth: 0)
        #expect(passthrough.map(\.ids) == [[a.id], [b.id]])

        #expect(Coalescing.coalesce(blocks: [], minRenderWidth: 5).isEmpty)
    }

    // MARK: - Static rebuild emission: content change vs viewport-window scroll

    @Test func staticRebuildEmissionCoalescesViewportScrollOverUnchangedContent() {
        // A scrub scrolls the render window so a different SUBSET of blocks is
        // visible, but the block collection revision and zoom width are
        // unchanged: the drawn content is identical, so the redundant per-tick
        // diagnostic is coalesced rather than emitted.
        let segmentA = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let segmentB = SubtitleSegment(index: 2, start: 3, end: 5, text: "World")
        let previous = staticSignature(renderBlocks: [renderBlock(for: segmentA, x: 20)])
        let current = staticSignature(renderBlocks: [renderBlock(for: segmentB, x: 40)])

        #expect(previous.blocks != current.blocks)
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: previous,
                current: current,
                previousContentRevision: 7,
                currentContentRevision: 7,
                previousContentWidthMillis: 1_000_000,
                currentContentWidthMillis: 1_000_000
            ) == SegmentTimelineStaticRenderRebuildEmission.coalesceViewportGeometry
        )
    }

    @Test func staticRebuildEmissionEmitsWhenBlockCollectionRevisionChanges() {
        // Same zoom width, but the block collection revision advanced (a text /
        // timing / boundary-drag edit): a genuine content change, always emitted
        // — never coalesced away as a scroll.
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let previous = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])
        let current = staticSignature(renderBlocks: [renderBlock(for: segment, x: 40)])

        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: previous,
                current: current,
                previousContentRevision: 7,
                currentContentRevision: 8,
                previousContentWidthMillis: 1_000_000,
                currentContentWidthMillis: 1_000_000
            ) == SegmentTimelineStaticRenderRebuildEmission.emit(.geometry)
        )
    }

    @Test func staticRebuildEmissionEmitsOnZoomWidthChange() {
        // Same block collection revision, but the zoom (content width) changed:
        // every block's rect rescaled, so it is emitted (not coalesced).
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let previous = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])
        let current = staticSignature(renderBlocks: [renderBlock(for: segment, x: 40)])

        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: previous,
                current: current,
                previousContentRevision: 7,
                currentContentRevision: 7,
                previousContentWidthMillis: 1_000_000,
                currentContentWidthMillis: 1_500_000
            ) == SegmentTimelineStaticRenderRebuildEmission.emit(.geometry)
        )
    }

    @Test func staticRebuildEmissionAlwaysEmitsFirstRenderMergeAndPalette() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let base = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])

        // First render (no previous) emits even with a stable revision/width.
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: nil,
                current: base,
                previousContentRevision: nil,
                currentContentRevision: 1,
                previousContentWidthMillis: nil,
                currentContentWidthMillis: 1_000_000
            ) == SegmentTimelineStaticRenderRebuildEmission.emit(.firstRender)
        )

        // Merge-preview and palette recolor the retained surface, so they emit
        // even when the revision AND width are unchanged.
        let mergeChange = staticSignature(
            renderBlocks: [renderBlock(for: segment, x: 20)],
            mergePreviewCandidateSegmentIDs: [segment.id]
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: base,
                current: mergeChange,
                previousContentRevision: 5,
                currentContentRevision: 5,
                previousContentWidthMillis: 1_000_000,
                currentContentWidthMillis: 1_000_000
            ) == SegmentTimelineStaticRenderRebuildEmission.emit(.mergePreview)
        )

        let paletteChange = staticSignature(
            renderBlocks: [renderBlock(for: segment, x: 20)],
            usesWhiteMode: true
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: base,
                current: paletteChange,
                previousContentRevision: 5,
                currentContentRevision: 5,
                previousContentWidthMillis: 1_000_000,
                currentContentWidthMillis: 1_000_000
            ) == SegmentTimelineStaticRenderRebuildEmission.emit(.palette)
        )
    }

    @Test func staticRebuildEmissionExcludesSelectionAndEqualSignatures() {
        // Active / selected / editing state stays excluded from the signature,
        // so a scrub that only moves the playhead-under selection yields equal
        // signatures and neither emits nor coalesces.
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let base = staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)])
        let selectionChange = staticSignature(
            renderBlocks: [renderBlock(for: segment, x: 20)],
            activeSubtitleID: segment.id,
            selectedSubtitleID: segment.id,
            editingSubtitleID: segment.id
        )

        #expect(base == selectionChange)
        #expect(
            SegmentTimelineStaticRenderCachePolicy.rebuildEmission(
                previous: base,
                current: selectionChange,
                previousContentRevision: 5,
                currentContentRevision: 5,
                previousContentWidthMillis: 1_000_000,
                currentContentWidthMillis: 1_000_000
            ) == SegmentTimelineStaticRenderRebuildEmission.none
        )
    }

    @Test func staticContentWidthMillisCollapsesSubMilliPointZoomJitter() {
        // Sub-milli-point width jitter maps to the same content-x for every
        // frame, so it compares equal (coalesceable); a >= 0.001pt change does
        // not.
        #expect(
            SegmentTimelineStaticRenderCachePolicy.contentWidthMillis(1_000.0001)
                == SegmentTimelineStaticRenderCachePolicy.contentWidthMillis(1_000.0003)
        )
        #expect(
            SegmentTimelineStaticRenderCachePolicy.contentWidthMillis(1_000.0)
                != SegmentTimelineStaticRenderCachePolicy.contentWidthMillis(1_000.001)
        )
    }

    @Test func staticRebuildDiagnosticsCarryCoalescedViewportGeometryCount() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let coalescedFlush = SegmentTimelineStaticRenderDiagnostics.fields(
            reason: .viewportGeometryCoalesced,
            rebuildCount: 4,
            signature: staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)]),
            contentWidth: 800,
            isPlaying: false,
            retainedPlaybackWindow: false,
            coalescedViewportGeometryCount: 120
        )
        #expect(coalescedFlush["reason"] == .string("viewport_geometry_coalesced"))
        #expect(coalescedFlush["coalesced_viewport_geometry_count"] == .int(120))

        // A genuine rebuild record defaults the coalesced count to zero.
        let genuine = SegmentTimelineStaticRenderDiagnostics.fields(
            reason: .geometry,
            rebuildCount: 5,
            signature: staticSignature(renderBlocks: [renderBlock(for: segment, x: 20)]),
            contentWidth: 800
        )
        #expect(genuine["coalesced_viewport_geometry_count"] == .int(0))
    }

    private func signatureBlock(
        x: CGFloat,
        width: CGFloat,
        y: CGFloat = 12,
        height: CGFloat = 44,
        isGap: Bool
    ) -> SegmentTimelineStaticRenderSignature.Block {
        SegmentTimelineStaticRenderSignature.Block(
            id: UUID(),
            rect: CGRect(x: x, y: y, width: width, height: height),
            isGap: isGap
        )
    }

    private func staticSignature(
        renderBlocks: [SegmentTimelineRenderBlock],
        activeSubtitleID: UUID? = nil,
        selectedSubtitleID: UUID? = nil,
        editingSubtitleID: UUID? = nil,
        mergePreviewCandidateSegmentIDs: Set<UUID> = [],
        usesWhiteMode: Bool = false
    ) -> SegmentTimelineStaticRenderSignature {
        SegmentTimelineStaticRenderSignature.make(
            renderBlocks: renderBlocks,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    private func canvasLayer(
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

    private func renderBlock(
        for segment: SubtitleSegment,
        x: CGFloat
    ) -> SegmentTimelineRenderBlock {
        SegmentTimelineRenderBlock(
            id: segment.id,
            segment: segment,
            rect: CGRect(x: x, y: 12, width: 140, height: 44)
        )
    }
}
