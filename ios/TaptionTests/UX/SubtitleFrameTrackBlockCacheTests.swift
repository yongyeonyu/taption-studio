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
}
