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
