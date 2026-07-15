import Foundation
import Testing
@testable import Taption

struct SubtitleFrameTrackBlockCollectionCacheTests {
    @Test func hiddenLowZoomTimelineSkipsBlockBuilderAcrossRepeatedTicks() {
        let segment = subtitle(id: UUID(uuidString: "10101010-1010-1010-1010-101010101010")!)
        let cache = SubtitleFrameTrackBlockCollectionCache()
        var visibleBuilderCalls = 0

        for _ in 0..<10_000 {
            let resolution = cache.resolveForTimelineVisibility(showsBlocks: false) {
                visibleBuilderCalls += 1
                return cache.resolve(
                    generation: generation(),
                    displaySubtitles: [segment],
                    totalFrames: 54_000,
                    fps: 30,
                    displayFrameRanges: nil,
                    splitPreview: nil,
                    forcedSelectionMovePreviewFrameRanges: nil,
                    magnetSnappingStrengthStep: 0
                ) {
                    payload(for: [segment], startFrame: 0, endFrame: 30)
                }
            }

            #expect(resolution.blockCollection.blocks.isEmpty)
        }

        #expect(visibleBuilderCalls == 0)
        #expect(cache.lookupCount == 0)
        #expect(cache.rebuildCount == 0)
    }

    @Test func visibleTimelineStillUsesBlockBuilderAndCache() {
        let segment = subtitle(id: UUID(uuidString: "20202020-2020-2020-2020-202020202020")!)
        let cache = SubtitleFrameTrackBlockCollectionCache()
        var visibleBuilderCalls = 0

        let resolution = cache.resolveForTimelineVisibility(showsBlocks: true) {
            visibleBuilderCalls += 1
            return cache.resolve(
                generation: generation(),
                displaySubtitles: [segment],
                totalFrames: 120,
                fps: 30,
                displayFrameRanges: nil,
                splitPreview: nil,
                forcedSelectionMovePreviewFrameRanges: nil,
                magnetSnappingStrengthStep: 0
            ) {
                payload(for: [segment], startFrame: 0, endFrame: 30)
            }
        }

        #expect(visibleBuilderCalls == 1)
        #expect(resolution.blockCollection.blocks.map(\.id) == [segment.id])
        #expect(cache.lookupCount == 1)
        #expect(cache.rebuildCount == 1)
    }

    @Test func cacheReusesPayloadForIdenticalSignature() {
        let segment = subtitle(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
        let cache = SubtitleFrameTrackBlockCollectionCache()
        var rebuilds = 0

        let first = cache.resolve(
            generation: generation(),
            displaySubtitles: [segment],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            rebuilds += 1
            return payload(for: [segment], startFrame: 0, endFrame: 30)
        }
        let second = cache.resolve(
            generation: generation(),
            displaySubtitles: [segment],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            rebuilds += 1
            return payload(for: [segment], startFrame: 60, endFrame: 90)
        }

        #expect(!first.cacheHit)
        #expect(second.cacheHit)
        #expect(rebuilds == 1)
        #expect(cache.lookupCount == 2)
        #expect(cache.hitCount == 1)
        #expect(cache.rebuildCount == 1)
        #expect(second.blockCollection.blocks.first?.startFrame == 0)
        #expect(second.blockCollection.blocks.first?.endFrame == 30)
    }

    @Test func frameRangeSignatureIsStableAcrossDictionaryOrder() {
        let firstID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let secondID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let subtitles = [
            subtitle(id: firstID, index: 1),
            subtitle(id: secondID, index: 2, start: 1, end: 2)
        ]
        let firstRanges: [UUID: SubtitleBoundaryFrameRange] = [
            firstID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30),
            secondID: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
        ]
        let reorderedRanges: [UUID: SubtitleBoundaryFrameRange] = [
            secondID: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60),
            firstID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30)
        ]
        let cache = SubtitleFrameTrackBlockCollectionCache()

        _ = cache.resolve(
            generation: generation(displayFrameRanges: firstRanges),
            displaySubtitles: subtitles,
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: firstRanges,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            payload(for: subtitles, startFrame: 0, endFrame: 30)
        }
        let second = cache.resolve(
            generation: generation(displayFrameRanges: reorderedRanges),
            displaySubtitles: subtitles,
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: reorderedRanges,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            payload(for: subtitles, startFrame: 30, endFrame: 60)
        }

        #expect(second.cacheHit)
        #expect(cache.rebuildCount == 1)
        #expect(cache.hitCount == 1)
    }

    @Test func cacheRebuildsWhenPreviewOrMagnetInputChanges() {
        let segmentID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        let rightID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
        let segment = subtitle(id: segmentID)
        let firstPreview = SubtitleSegmentSplitPreview(
            segmentID: segmentID,
            previewRightSegmentID: rightID,
            splitFrame: 15,
            leftText: "Left",
            rightText: "Right"
        )
        let secondPreview = SubtitleSegmentSplitPreview(
            segmentID: segmentID,
            previewRightSegmentID: rightID,
            splitFrame: 16,
            leftText: "Left",
            rightText: "Right"
        )
        let cache = SubtitleFrameTrackBlockCollectionCache()

        _ = cache.resolve(
            generation: generation(splitPreview: firstPreview),
            displaySubtitles: [segment],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: firstPreview,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            payload(for: [segment], startFrame: 0, endFrame: 30)
        }
        let previewChanged = cache.resolve(
            generation: generation(splitPreview: secondPreview),
            displaySubtitles: [segment],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: secondPreview,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            payload(for: [segment], startFrame: 1, endFrame: 31)
        }
        let magnetChanged = cache.resolve(
            generation: generation(splitPreview: secondPreview, magnetSnappingStrengthStep: 1),
            displaySubtitles: [segment],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: secondPreview,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 1
        ) {
            payload(for: [segment], startFrame: 2, endFrame: 32)
        }

        #expect(!previewChanged.cacheHit)
        #expect(!magnetChanged.cacheHit)
        #expect(cache.rebuildCount == 3)
        #expect(cache.hitCount == 0)
    }

    @Test func generationTokenChangesForEachBlockCollectionSignatureInput() {
        let segmentID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let rightID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let ranges: [UUID: SubtitleBoundaryFrameRange] = [
            segmentID: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30)
        ]
        let preview = SubtitleSegmentSplitPreview(
            segmentID: segmentID,
            previewRightSegmentID: rightID,
            splitFrame: 15,
            leftText: "Left",
            rightText: "Right"
        )
        let base = generation()

        #expect(generation(subtitlesRevision: 2) != base)
        #expect(generation(totalFrames: 121) != base)
        #expect(generation(fps: 24) != base)
        #expect(generation(displayFrameRanges: ranges) != base)
        #expect(generation(splitPreview: preview) != base)
        #expect(generation(forcedSelectionMovePreviewFrameRanges: ranges) != base)
        #expect(generation(magnetSnappingStrengthStep: 1) != base)
    }

    @Test func unchangedGenerationSkipsDisplaySubtitleSignatureBuild() {
        let firstID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
        let secondID = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
        let cache = SubtitleFrameTrackBlockCollectionCache()
        let token = generation()
        var rebuilds = 0

        _ = cache.resolve(
            generation: token,
            displaySubtitles: [subtitle(id: firstID, text: "First")],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            rebuilds += 1
            return payload(for: [subtitle(id: firstID, text: "First")], startFrame: 0, endFrame: 30)
        }
        let skipped = cache.resolve(
            generation: token,
            displaySubtitles: [subtitle(id: secondID, text: "Changed")],
            totalFrames: 120,
            fps: 30,
            displayFrameRanges: nil,
            splitPreview: nil,
            forcedSelectionMovePreviewFrameRanges: nil,
            magnetSnappingStrengthStep: 0
        ) {
            rebuilds += 1
            return payload(for: [subtitle(id: secondID, text: "Changed")], startFrame: 60, endFrame: 90)
        }

        #expect(skipped.cacheHit)
        #expect(rebuilds == 1)
        #expect(skipped.blockCollection.blocks.first?.id == firstID)
    }

    private func subtitle(
        id: UUID,
        index: Int = 1,
        start: TimeInterval = 0,
        end: TimeInterval = 1,
        text: String = "Subtitle"
    ) -> SubtitleSegment {
        SubtitleSegment(id: id, index: index, start: start, end: end, text: text)
    }

    private func payload(
        for subtitles: [SubtitleSegment],
        startFrame: Int,
        endFrame: Int
    ) -> SubtitleFrameTrackBlockCollectionCachePayload {
        var blocks: [SegmentTimelineBlock] = []
        var blocksByID: [UUID: SegmentTimelineBlock] = [:]
        var blockIndexByID: [UUID: Int] = [:]
        for (offset, subtitle) in subtitles.enumerated() {
            let block = SegmentTimelineBlock(
                id: subtitle.id,
                segment: subtitle,
                startFrame: startFrame + offset * 30,
                endFrame: endFrame + offset * 30
            )
            blocks.append(block)
            blocksByID[subtitle.id] = block
            blockIndexByID[subtitle.id] = offset
        }
        return SubtitleFrameTrackBlockCollectionCachePayload(
            blockCollection: SegmentTimelineBlockCollection(
                blocks: blocks,
                blocksByID: blocksByID,
                blockIndexByID: blockIndexByID
            ),
            attachedDiamondHandleKeys: []
        )
    }

    private func generation(
        subtitlesRevision: Int = 1,
        totalFrames: Int = 120,
        fps: Double = 30,
        displayFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil,
        splitPreview: SubtitleSegmentSplitPreview? = nil,
        forcedSelectionMovePreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil,
        magnetSnappingStrengthStep: Int = 0
    ) -> SubtitleFrameTrackCacheGeneration.BlockCollection {
        SubtitleFrameTrackCacheGeneration.blockCollection(
            subtitlesRevision: subtitlesRevision,
            totalFrames: totalFrames,
            fps: fps,
            displayFrameRanges: displayFrameRanges,
            splitPreview: splitPreview,
            forcedSelectionMovePreviewFrameRanges: forcedSelectionMovePreviewFrameRanges,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }
}
