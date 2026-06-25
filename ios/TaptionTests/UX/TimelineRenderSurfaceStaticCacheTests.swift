import CoreGraphics
import Foundation
import Testing

@testable import Taption

struct TimelineRenderSurfaceStaticCacheTests {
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

    @Test func geometrySelectionMergeAndPaletteChangesRebuildStaticSubtitleSurface() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let baseBlock = renderBlock(for: segment, x: 20)
        let base = staticSignature(renderBlocks: [baseBlock])

        let geometryChange = staticSignature(
            renderBlocks: [renderBlock(for: segment, x: 21)]
        )
        let selectionChange = staticSignature(
            renderBlocks: [baseBlock],
            selectedSubtitleID: segment.id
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
                current: selectionChange
            ) == .selection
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
        usesWhiteMode: Bool = false
    ) -> SubtitleSegmentTrackCanvasLayer {
        SubtitleSegmentTrackCanvasLayer(
            renderBlocks: renderBlocks,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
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
