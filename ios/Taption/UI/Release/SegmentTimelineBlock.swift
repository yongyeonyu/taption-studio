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

    private struct FrameRangeSignature: Equatable {
        let id: UUID
        let startFrame: Int
        let endFrame: Int
    }

    private struct Key: Equatable {
        let renderFingerprint: Int
        let splitPreview: SplitPreviewSignature?
        let subtitleCount: Int
        let totalFrames: Int
        let fpsMilliframe: Int
        let frameRanges: [FrameRangeSignature]
    }

    private var cachedKey: Key?
    private var cachedCollection: SegmentTimelineBlockCollection?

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
            frameRanges: Self.frameRangeSignature(frameRanges)
        )
        if let cachedKey, cachedKey == key, let cachedCollection {
            return cachedCollection
        }

        let collection = build()
        cachedKey = key
        cachedCollection = collection
        return collection
    }

    private static func frameRangeSignature(
        _ frameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> [FrameRangeSignature] {
        guard let frameRanges, !frameRanges.isEmpty else { return [] }
        return frameRanges
            .map {
                FrameRangeSignature(
                    id: $0.key,
                    startFrame: $0.value.startFrame,
                    endFrame: $0.value.endFrame
                )
            }
            .sorted { lhs, rhs in
                lhs.id.uuidString < rhs.id.uuidString
            }
    }
}
