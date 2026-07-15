import Foundation
import UIKit

struct SegmentTimelineBlock: Identifiable, Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let startFrame: Int
    let endFrame: Int

    var centerFrame: Int {
        startFrame + max(0, endFrame - startFrame) / 2
    }
}

nonisolated struct SegmentTimelineRenderBlock: Identifiable, Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
}

struct SegmentTimelineStaticTextPrimitive: Identifiable, Equatable {
    let id: UUID
    let rect: CGRect
    let displayLines: [String]
    let hasUnsavedTextChange: Bool
    let hasRecognizedVoiceInputText: Bool
    let edgeInset: CGFloat
}

struct SegmentTimelineStaticTextRasterTile: Identifiable, Equatable {
    let id: UUID
    let rect: CGRect
    let cgImage: CGImage
    let scale: CGFloat
    let cacheKey: String

    static func == (
        lhs: SegmentTimelineStaticTextRasterTile,
        rhs: SegmentTimelineStaticTextRasterTile
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.rect == rhs.rect &&
            lhs.scale == rhs.scale &&
            lhs.cacheKey == rhs.cacheKey
    }
}

struct SegmentTimelineStaticFillPrimitive: Identifiable, Equatable {
    let id: UUID
    let rect: CGRect
    let fillColor: UIColor
    let fillColorSignature: String

    static func == (
        lhs: SegmentTimelineStaticFillPrimitive,
        rhs: SegmentTimelineStaticFillPrimitive
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.rect == rhs.rect &&
            lhs.fillColorSignature == rhs.fillColorSignature
    }
}

struct SegmentTimelineStaticFillSurface: Identifiable, Equatable {
    let id: String
    let rect: CGRect
    let cgImage: CGImage
    let scale: CGFloat
    let cacheKey: String

    static func == (
        lhs: SegmentTimelineStaticFillSurface,
        rhs: SegmentTimelineStaticFillSurface
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.rect == rhs.rect &&
            lhs.scale == rhs.scale &&
            lhs.cacheKey == rhs.cacheKey
    }
}

struct SegmentTimelineBlockCollection {
    let blocks: [SegmentTimelineBlock]
    let blocksByID: [UUID: SegmentTimelineBlock]
    let blockIndexByID: [UUID: Int]
}
