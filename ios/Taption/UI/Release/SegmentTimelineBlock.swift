import Foundation

struct SegmentTimelineBlock: Identifiable {
    let id: UUID
    let segment: SubtitleSegment
    let startFrame: Int
    let endFrame: Int

    var centerFrame: Int {
        startFrame + max(0, endFrame - startFrame) / 2
    }
}

struct SegmentTimelineRenderBlock: Identifiable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
}

struct SegmentTimelineBlockCollection {
    let blocks: [SegmentTimelineBlock]
    let blocksByID: [UUID: SegmentTimelineBlock]
}

final class SubtitleFrameTrackBlockCache {
    private struct SplitPreviewSignature: Equatable {
        let segmentID: UUID
        let previewRightSegmentID: UUID
        let splitFrame: Int
        let leftText: String
        let rightText: String

        nonisolated init(_ preview: SubtitleSegmentSplitPreview) {
            segmentID = preview.segmentID
            previewRightSegmentID = preview.previewRightSegmentID
            splitFrame = preview.splitFrame
            leftText = preview.leftText
            rightText = preview.rightText
        }
    }

    private struct Key: Equatable {
        let renderFingerprint: Int
        let splitPreview: SplitPreviewSignature?
        let subtitleCount: Int
        let totalFrames: Int
        let fpsMilliframe: Int
        let usesFrameRangePreview: Bool
    }

    private var cachedKey: Key?
    private var cachedBaseCollection: SegmentTimelineBlockCollection?

    func collection(
        for subtitles: [SubtitleSegment],
        renderFingerprint: Int,
        splitPreview: SubtitleSegmentSplitPreview?,
        totalFrames: Int,
        fps: Double,
        frameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        build: () -> SegmentTimelineBlockCollection
    ) -> SegmentTimelineBlockCollection {
        let key = Key(
            renderFingerprint: renderFingerprint,
            splitPreview: splitPreview.map(SplitPreviewSignature.init),
            subtitleCount: subtitles.count,
            totalFrames: totalFrames,
            fpsMilliframe: Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded()),
            usesFrameRangePreview: frameRanges?.isEmpty == false
        )
        if let cachedKey, cachedKey == key, let cachedBaseCollection {
            return Self.collection(
                cachedBaseCollection,
                applying: frameRanges,
                totalFrames: totalFrames
            )
        }

        let baseCollection = build()
        cachedKey = key
        cachedBaseCollection = baseCollection
        return Self.collection(
            baseCollection,
            applying: frameRanges,
            totalFrames: totalFrames
        )
    }

    private static func collection(
        _ baseCollection: SegmentTimelineBlockCollection,
        applying frameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        totalFrames: Int
    ) -> SegmentTimelineBlockCollection {
        guard let frameRanges, !frameRanges.isEmpty else {
            return baseCollection
        }
        var blocks: [SegmentTimelineBlock] = []
        var blocksByID: [UUID: SegmentTimelineBlock] = [:]
        blocks.reserveCapacity(baseCollection.blocks.count)
        blocksByID.reserveCapacity(baseCollection.blocksByID.count)
        for block in baseCollection.blocks {
            let adjustedBlock: SegmentTimelineBlock
            if let range = frameRanges[block.id] {
                let startFrame = FrameClockSync.clampedFrame(range.startFrame, totalFrames: totalFrames)
                let endFrame = FrameClockSync.clampedFrame(range.endFrame, totalFrames: totalFrames)
                adjustedBlock = SegmentTimelineBlock(
                    id: block.id,
                    segment: block.segment,
                    startFrame: startFrame,
                    endFrame: max(startFrame + 1, endFrame)
                )
            } else {
                adjustedBlock = block
            }
            blocks.append(adjustedBlock)
            blocksByID[adjustedBlock.id] = adjustedBlock
        }
        return SegmentTimelineBlockCollection(
            blocks: blocks,
            blocksByID: blocksByID
        )
    }
}
