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
    /// Produced by `NLESingleVideoTrackCommand.markDeleted` and cleared by
    /// `restore`; neither moves anything, so the hole is exactly the clip's own
    /// span. `NLETimelineIndex` reads it and answers "no footage here" inside the
    /// hole while still keeping the hole in the timeline's length.
    ///
    /// What is NOT true yet: the app does not issue `markDeleted`, and no
    /// renderer consults the flag, so a hidden clip still occupies display
    /// width. The old `delete` (removal) is unchanged and still closes the gap.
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
        sourceEndFrame: Int? = nil,
        // Also the way a clip is hidden or restored. It is not a placement, but
        // every other field has to be carried verbatim, and rebuilding the value
        // at each call site is how a field gets dropped.
        isDeleted: Bool? = nil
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
            // the moment the timeline was compacted — silently, because the flag
            // only shows up in a query the caller did not make.
            isDeleted: isDeleted ?? self.isDeleted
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
