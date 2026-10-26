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
    /// The user deleted this clip and the project keeps it (FEAT-027).
    ///
    /// What this means: a tombstone, not footage. A deleted clip stays in the
    /// value so the delete is reversible, and its `timelineStartFrame` /
    /// `timelineEndFrame` describe the hole it occupies rather than a compacted
    /// position — that is the whole point of keeping it.
    ///
    /// What is NOT true yet: nothing in this engine produces or consumes this
    /// flag. `NLESingleVideoTrackEngine.delete` still removes the clip and closes
    /// the gap, so no value reaching the engine can carry `true`, and no reader
    /// here skips a tombstone. It exists so the app adapter can map the persisted
    /// `is_deleted` key onto an engine value without inventing a parallel type,
    /// and so the delete rewrite has a field to set when it lands. Until then a
    /// clip with this set would behave exactly like footage, which is why the
    /// app does not produce one.
    public let isDeleted: Bool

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
        isVideo: Bool,
        // Defaulted last so every existing caller — including the frozen
        // XCFramework consumer fixture, which is typechecked against an older
        // slice — keeps compiling and means "not deleted".
        isDeleted: Bool = false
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
        self.isDeleted = isDeleted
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
            isVideo: isVideo,
            // Carried, not reset. `remapped` is what gap-closing calls, so
            // dropping this here would turn every tombstone back into footage
            // the moment the timeline was compacted — silently, since nothing
            // reads the flag yet.
            isDeleted: isDeleted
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
