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

final class SubtitleFrameTrackVisibleLayoutCache {
    nonisolated struct Key: Equatable {
        nonisolated private struct FrameRangeSignature: Equatable {
            let segmentID: UUID
            let startFrame: Int
            let endFrame: Int
        }

        nonisolated private struct SplitPreviewSignature: Equatable {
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

        nonisolated private struct BoundaryHandleSignature: Equatable {
            let segmentID: UUID
            let edge: String
        }

        private let renderFingerprint: Int
        private let splitPreview: SplitPreviewSignature?
        private let totalFrames: Int
        private let fpsMilliframe: Int
        private let blockCount: Int
        private let viewportWidthUnit: Int
        private let contentWidthUnit: Int
        private let contentOffsetXUnit: Int
        private let trackHeightUnit: Int
        private let segmentBlockHeightUnit: Int
        private let arrowWidthUnit: Int
        private let diamondSizeUnit: Int
        private let frameRanges: [FrameRangeSignature]
        private let pinnedIDs: [UUID]
        private let attachedDiamondHandles: [BoundaryHandleSignature]

        nonisolated init(
            renderFingerprint: Int,
            splitPreview: SubtitleSegmentSplitPreview?,
            totalFrames: Int,
            fps: Double,
            blockCount: Int,
            layout: TimelineViewportLayout,
            trackHeight: CGFloat,
            segmentBlockHeight: CGFloat,
            arrowWidth: CGFloat,
            diamondSize: CGFloat,
            frameRanges: [UUID: SubtitleBoundaryFrameRange]?,
            pinnedIDs: Set<UUID>,
            attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>
        ) {
            self.renderFingerprint = renderFingerprint
            self.splitPreview = splitPreview.map(SplitPreviewSignature.init)
            self.totalFrames = totalFrames
            self.fpsMilliframe = Self.quantized(FrameClockSync.normalizeFPS(fps) * 1_000)
            self.blockCount = blockCount
            self.viewportWidthUnit = Self.quantized(layout.viewportWidth)
            self.contentWidthUnit = Self.quantized(layout.contentWidth)
            self.contentOffsetXUnit = Self.quantized(layout.contentOffsetX)
            self.trackHeightUnit = Self.quantized(trackHeight)
            self.segmentBlockHeightUnit = Self.quantized(segmentBlockHeight)
            self.arrowWidthUnit = Self.quantized(arrowWidth)
            self.diamondSizeUnit = Self.quantized(diamondSize)
            self.frameRanges = Self.frameRangeSignatures(frameRanges)
            self.pinnedIDs = pinnedIDs.sorted { $0.uuidString < $1.uuidString }
            self.attachedDiamondHandles = attachedDiamondHandleKeys
                .map { BoundaryHandleSignature(segmentID: $0.segmentID, edge: $0.edge.rawValue) }
                .sorted {
                    if $0.segmentID == $1.segmentID {
                        return $0.edge < $1.edge
                    }
                    return $0.segmentID.uuidString < $1.segmentID.uuidString
                }
        }

        nonisolated private static func frameRangeSignatures(
            _ frameRanges: [UUID: SubtitleBoundaryFrameRange]?
        ) -> [FrameRangeSignature] {
            guard let frameRanges, !frameRanges.isEmpty else { return [] }
            return frameRanges
                .map {
                    FrameRangeSignature(
                        segmentID: $0.key,
                        startFrame: $0.value.startFrame,
                        endFrame: $0.value.endFrame
                    )
                }
                .sorted { $0.segmentID.uuidString < $1.segmentID.uuidString }
        }

        nonisolated private static func quantized(_ value: CGFloat) -> Int {
            guard value.isFinite else { return 0 }
            return Int(value.rounded(.toNearestOrAwayFromZero))
        }

        nonisolated private static func quantized(_ value: Double) -> Int {
            guard value.isFinite else { return 0 }
            return Int(value.rounded(.toNearestOrAwayFromZero))
        }
    }

    struct Result {
        let visibleBlockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout]
        let visibleRenderBlocks: [SegmentTimelineRenderBlock]
    }

    private var cachedKey: Key?
    private var cachedResult: Result?
    private(set) var cacheHitCount = 0
    private(set) var cacheMissCount = 0

    func result(
        for key: Key,
        build: () -> Result
    ) -> Result {
        if let cachedKey, cachedKey == key, let cachedResult {
            cacheHitCount += 1
            return cachedResult
        }

        let result = build()
        cachedKey = key
        cachedResult = result
        cacheMissCount += 1
        return result
    }
}
