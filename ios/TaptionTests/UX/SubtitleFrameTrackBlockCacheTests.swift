import Foundation
import Testing
@testable import Taption

struct SubtitleFrameTrackBlockCacheTests {
    @Test func reusesStablePlaybackRenderKey() {
        let cache = SubtitleFrameTrackBlockCache()
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        var buildCount = 0

        let first = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 30,
            fps: 30,
            frameRanges: nil
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }
        let second = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 30,
            fps: 30,
            frameRanges: nil
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }

        #expect(buildCount == 1)
        #expect(first.blocks.first?.id == second.blocks.first?.id)
    }

    @Test func invalidatesWhenRenderFingerprintChanges() {
        let cache = SubtitleFrameTrackBlockCache()
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        var buildCount = 0

        _ = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 30,
            fps: 30,
            frameRanges: nil
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }
        _ = cache.collection(
            for: [segment],
            renderFingerprint: 11,
            splitPreview: nil,
            totalFrames: 30,
            fps: 30,
            frameRanges: nil
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }

        #expect(buildCount == 2)
    }

    @Test func rebuildsBaseCollectionWhenDragPreviewModeChanges() {
        let cache = SubtitleFrameTrackBlockCache()
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        var buildCount = 0

        let base = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 120,
            fps: 30,
            frameRanges: nil
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }
        let preview = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 120,
            fps: 30,
            frameRanges: [
                segment.id: SubtitleBoundaryFrameRange(startFrame: 10, endFrame: 45)
            ]
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }
        let previewMoved = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 120,
            fps: 30,
            frameRanges: [
                segment.id: SubtitleBoundaryFrameRange(startFrame: 15, endFrame: 50)
            ]
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }
        let clearedPreview = cache.collection(
            for: [segment],
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 120,
            fps: 30,
            frameRanges: nil
        ) {
            buildCount += 1
            return collection(for: segment, startFrame: 0, endFrame: 30)
        }

        #expect(buildCount == 3)
        #expect(base.blocks.first?.startFrame == 0)
        #expect(base.blocks.first?.endFrame == 30)
        #expect(preview.blocks.first?.startFrame == 10)
        #expect(preview.blocks.first?.endFrame == 45)
        #expect(previewMoved.blocks.first?.startFrame == 15)
        #expect(previewMoved.blocks.first?.endFrame == 50)
        #expect(clearedPreview.blocks.first?.startFrame == 0)
        #expect(clearedPreview.blocks.first?.endFrame == 30)
    }

    @MainActor
    @Test func renderFingerprintChangesWhenTextChanges() {
        let id = UUID()
        let first = [
            SubtitleSegment(id: id, index: 1, start: 0, end: 1, text: "One")
        ]
        let second = [
            SubtitleSegment(id: id, index: 1, start: 0, end: 1, text: "Two")
        ]

        #expect(ContentViewModel.subtitleRenderFingerprint(for: first) != ContentViewModel.subtitleRenderFingerprint(for: second))
    }

    @Test func visibleLayoutCacheIgnoresPlayheadOnlyMovement() {
        let cache = SubtitleFrameTrackVisibleLayoutCache()
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        let block = SegmentTimelineBlock(
            id: segment.id,
            segment: segment,
            startFrame: 0,
            endFrame: 30
        )
        var buildCount = 0

        _ = cache.result(
            for: visibleLayoutKey(
                layout: timelineLayout(playheadContentX: 10, playheadScreenX: 10),
                blockCount: 1
            )
        ) {
            buildCount += 1
            return visibleLayoutResult(for: block)
        }
        _ = cache.result(
            for: visibleLayoutKey(
                layout: timelineLayout(playheadContentX: 75, playheadScreenX: 75),
                blockCount: 1
            )
        ) {
            buildCount += 1
            return visibleLayoutResult(for: block)
        }

        #expect(buildCount == 1)
        #expect(cache.cacheHitCount == 1)
        #expect(cache.cacheMissCount == 1)
    }

    @Test func visibleLayoutCacheInvalidatesWhenViewportGeometryChanges() {
        let cache = SubtitleFrameTrackVisibleLayoutCache()
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        let block = SegmentTimelineBlock(
            id: segment.id,
            segment: segment,
            startFrame: 0,
            endFrame: 30
        )
        var buildCount = 0

        _ = cache.result(
            for: visibleLayoutKey(
                layout: timelineLayout(viewportWidth: 300, contentWidth: 600),
                blockCount: 1
            )
        ) {
            buildCount += 1
            return visibleLayoutResult(for: block)
        }
        _ = cache.result(
            for: visibleLayoutKey(
                layout: timelineLayout(viewportWidth: 320, contentWidth: 640),
                blockCount: 1
            )
        ) {
            buildCount += 1
            return visibleLayoutResult(for: block)
        }

        #expect(buildCount == 2)
        #expect(cache.cacheHitCount == 0)
        #expect(cache.cacheMissCount == 2)
    }

    private func collection(
        for segment: SubtitleSegment,
        startFrame: Int,
        endFrame: Int
    ) -> SegmentTimelineBlockCollection {
        let block = SegmentTimelineBlock(
            id: segment.id,
            segment: segment,
            startFrame: startFrame,
            endFrame: endFrame
        )
        return SegmentTimelineBlockCollection(
            blocks: [block],
            blocksByID: [segment.id: block]
        )
    }

    private func visibleLayoutKey(
        layout: TimelineViewportLayout,
        blockCount: Int
    ) -> SubtitleFrameTrackVisibleLayoutCache.Key {
        SubtitleFrameTrackVisibleLayoutCache.Key(
            renderFingerprint: 10,
            splitPreview: nil,
            totalFrames: 300,
            fps: 30,
            blockCount: blockCount,
            layout: layout,
            trackHeight: 72,
            segmentBlockHeight: 36,
            arrowWidth: 24,
            diamondSize: 18,
            frameRanges: nil,
            pinnedIDs: [],
            attachedDiamondHandleKeys: []
        )
    }

    private func timelineLayout(
        viewportWidth: CGFloat = 300,
        contentWidth: CGFloat = 600,
        contentOffsetX: CGFloat = 0,
        playheadContentX: CGFloat = 10,
        playheadScreenX: CGFloat = 10
    ) -> TimelineViewportLayout {
        TimelineViewportLayout(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX,
            playheadScreenX: playheadScreenX,
            isPlayheadVisible: true
        )
    }

    private func visibleLayoutResult(
        for block: SegmentTimelineBlock
    ) -> SubtitleFrameTrackVisibleLayoutCache.Result {
        SubtitleFrameTrackVisibleLayoutCache.Result(
            visibleBlockLayouts: [
                SubtitleFrameTrackView.VisibleBlockLayout(
                    id: block.id,
                    block: block,
                    startX: 0,
                    endX: 30,
                    width: 30,
                    visualX: 0,
                    visualWidth: 30,
                    arrowInset: 0,
                    arrowStackOffset: 0,
                    arrowStackShift: 0,
                    showsStartDiamond: false,
                    showsEndDiamond: false
                )
            ],
            visibleRenderBlocks: [
                SegmentTimelineRenderBlock(
                    id: block.id,
                    segment: block.segment,
                    rect: CGRect(x: 0, y: 18, width: 30, height: 36)
                )
            ]
        )
    }
}
