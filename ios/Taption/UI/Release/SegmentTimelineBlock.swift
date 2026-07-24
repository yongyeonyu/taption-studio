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
    /// Presentation-only boundaries retained when dense, read-only subtitle
    /// blocks share one static fill. Editing still uses the original blocks.
    let internalSeparatorXs: [CGFloat]

    init(
        id: UUID,
        segment: SubtitleSegment,
        rect: CGRect,
        internalSeparatorXs: [CGFloat] = []
    ) {
        self.id = id
        self.segment = segment
        self.rect = rect
        self.internalSeparatorXs = internalSeparatorXs
    }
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
    let strokeColor: UIColor?
    let strokeColorSignature: String?
    let strokeWidth: CGFloat
    let strokeRect: CGRect?

    init(
        id: UUID,
        rect: CGRect,
        fillColor: UIColor,
        fillColorSignature: String,
        strokeColor: UIColor? = nil,
        strokeColorSignature: String? = nil,
        strokeWidth: CGFloat = 0,
        strokeRect: CGRect? = nil
    ) {
        self.id = id
        self.rect = rect
        self.fillColor = fillColor
        self.fillColorSignature = fillColorSignature
        self.strokeColor = strokeColor
        self.strokeColorSignature = strokeColorSignature
        self.strokeWidth = strokeWidth
        self.strokeRect = strokeRect
    }

    static func == (
        lhs: SegmentTimelineStaticFillPrimitive,
        rhs: SegmentTimelineStaticFillPrimitive
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.rect == rhs.rect &&
            lhs.fillColorSignature == rhs.fillColorSignature &&
            lhs.strokeColorSignature == rhs.strokeColorSignature &&
            lhs.strokeWidth == rhs.strokeWidth &&
            lhs.strokeRect == rhs.strokeRect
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
