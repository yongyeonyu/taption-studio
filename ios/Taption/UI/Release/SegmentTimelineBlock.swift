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

struct SegmentTimelineRenderBlock: Identifiable, Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
}

struct SegmentTimelineBlockCollection {
    let blocks: [SegmentTimelineBlock]
    let blocksByID: [UUID: SegmentTimelineBlock]
}
