import Foundation

/// UI- and media-framework-free clip value used by the packaged NLE engine.
///
/// Frames are the only timing authority. Source URLs, AV assets, display names,
/// canvas size, persistence and runtime media handles stay in the app adapter.
@frozen
public struct NLETimelineClip: Equatable, Hashable, Sendable {
    public let id: String
    public let trackID: String
    public let trackType: String
    public let trackOrder: Int
    public let order: Int
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int
    public let sourceStartFrame: Int
    public let sourceEndFrame: Int
    public let sourceMediaFrameCount: Int
    public let sourceFPS: Double
    public let sourceInstanceID: String
    public let isVideo: Bool

    public init(
        id: String,
        trackID: String,
        trackType: String,
        trackOrder: Int,
        order: Int,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        sourceMediaFrameCount: Int,
        sourceFPS: Double,
        sourceInstanceID: String,
        isVideo: Bool
    ) {
        self.id = id
        self.trackID = trackID
        self.trackType = trackType
        self.trackOrder = trackOrder
        self.order = order
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = timelineEndFrame
        self.sourceStartFrame = sourceStartFrame
        self.sourceEndFrame = sourceEndFrame
        self.sourceMediaFrameCount = sourceMediaFrameCount
        self.sourceFPS = sourceFPS
        self.sourceInstanceID = sourceInstanceID
        self.isVideo = isVideo
    }

    public var timelineFrameCount: Int {
        guard timelineEndFrame > timelineStartFrame else { return 0 }
        let (count, overflow) = timelineEndFrame
            .subtractingReportingOverflow(timelineStartFrame)
        return overflow ? 0 : count
    }

    public var sourceFrameCount: Int {
        guard sourceEndFrame > sourceStartFrame else { return 0 }
        let (count, overflow) = sourceEndFrame
            .subtractingReportingOverflow(sourceStartFrame)
        return overflow ? 0 : count
    }

    @inline(__always)
    public func containsTimelineFrame(_ frame: Int) -> Bool {
        frame >= timelineStartFrame && frame < timelineEndFrame
    }

    public func remapped(
        id: String? = nil,
        order: Int? = nil,
        timelineStartFrame: Int? = nil,
        timelineEndFrame: Int? = nil,
        sourceStartFrame: Int? = nil,
        sourceEndFrame: Int? = nil
    ) -> Self {
        Self(
            id: id ?? self.id,
            trackID: trackID,
            trackType: trackType,
            trackOrder: trackOrder,
            order: order ?? self.order,
            timelineStartFrame: timelineStartFrame ?? self.timelineStartFrame,
            timelineEndFrame: timelineEndFrame ?? self.timelineEndFrame,
            sourceStartFrame: sourceStartFrame ?? self.sourceStartFrame,
            sourceEndFrame: sourceEndFrame ?? self.sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount,
            sourceFPS: sourceFPS,
            sourceInstanceID: sourceInstanceID,
            isVideo: isVideo
        )
    }
}

public struct NLETrackIdentity: Equatable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let order: Int

    public init(id: String, type: String, order: Int) {
        self.id = id
        self.type = type
        self.order = order
    }
}

extension NLETimelineClip {
    public var trackIdentity: NLETrackIdentity {
        NLETrackIdentity(id: trackID, type: trackType, order: trackOrder)
    }
}
