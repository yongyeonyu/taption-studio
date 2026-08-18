import CoreGraphics

enum TimelineDragEdgeAutoScrollSpeedMode: Equatable, Sendable {
    case edgeProximity
    case constantMaximum
}

nonisolated enum SubtitleSegmentMoveEdgeAutoScrollPolicy {
    static let viewportEdgeFraction: CGFloat = 0.20
    static let minimumHorizontalMovement: CGFloat = 1
    /// Whole-subtitle movement intentionally runs at half the shared edge
    /// scroll ceiling so the held segment remains easy to place precisely.
    static let maximumVelocity: CGFloat =
        TimelineDragEdgeAutoScrollPolicy.maximumVelocity * 0.5

    static func edgeThreshold(viewportWidth: CGFloat) -> CGFloat {
        guard viewportWidth.isFinite, viewportWidth > 0 else { return 0 }
        return viewportWidth * viewportEdgeFraction
    }

    /// A held body move remains active from the finger coordinate even when
    /// the insertion cursor temporarily has no slot at the far-left edge.
    static func isInteractionActive(
        dragScreenX: CGFloat?,
        targetFrame: Int?,
        hasPhysicalHorizontalMovement: Bool
    ) -> Bool {
        _ = targetFrame
        return hasPhysicalHorizontalMovement
            && dragScreenX?.isFinite == true
    }
}

/// Owns the direction history for one held-subtitle edge-scroll session.
/// Edge entry starts scrolling, but the original touch remains the neutral
/// pivot: returning toward it slows continuously, and only crossing it changes
/// direction.
nonisolated final class SubtitleSegmentMoveEdgeAutoScrollProgress {
    private var hasEnteredEdge = false
    private var peakDistanceFromPivot: CGFloat = 0

    func reset() {
        hasEnteredEdge = false
        peakDistanceFromPivot = 0
    }

    func contentOffsetVelocity(
        dragScreenX: CGFloat,
        originalTouchX: CGFloat,
        viewportWidth: CGFloat,
        edgeThreshold: CGFloat,
        maximumVelocity: CGFloat
    ) -> CGFloat {
        guard dragScreenX.isFinite,
              originalTouchX.isFinite,
              viewportWidth.isFinite,
              viewportWidth > 0,
              maximumVelocity.isFinite,
              maximumVelocity > 0 else {
            return 0
        }
        let threshold = max(0, min(edgeThreshold, viewportWidth / 2))
        guard threshold > 0 else { return 0 }
        if !hasEnteredEdge {
            guard dragScreenX <= threshold
                    || dragScreenX >= viewportWidth - threshold else {
                return 0
            }
            hasEnteredEdge = true
        }

        let displacement = dragScreenX - originalTouchX
        let distance = abs(displacement)
        peakDistanceFromPivot = max(peakDistanceFromPivot, distance)
        guard distance > 0, peakDistanceFromPivot > 0 else { return 0 }
        let progress = min(1, distance / peakDistanceFromPivot)
        // Content offset has the opposite sign to the finger's timeline
        // direction: dragging right reveals later content and vice versa.
        return displacement > 0
            ? -maximumVelocity * progress
            : maximumVelocity * progress
    }
}

/// Commercial-NLE-style edge auto-scroll: while a boundary/segment drag's
/// target frame sits near the visible viewport edge, nudge the viewport
/// toward it so the user doesn't have to release and re-grab. Clean-room
/// adaptation of the edge-proximity-to-velocity shape used by other NLE
/// timeline editors (no external code imported).
enum TimelineDragEdgeAutoScrollPolicy {
    struct FixedCenterNudge: Equatable {
        let targetFrame: Int
        let consumedContentOffsetDelta: CGFloat
    }
    static let edgeThreshold: CGFloat = 64
    static let maximumVelocity: CGFloat = 720

    /// Returns the content-offset velocity (points/sec) to apply while a
    /// drag target sits at `dragScreenX` within a viewport of
    /// `viewportWidth`. Positive reveals earlier content (drag near the
    /// left edge); negative reveals later content (drag near the right
    /// edge). Zero outside the edge bands.
    static func contentOffsetVelocity(
        dragScreenX: CGFloat,
        viewportWidth: CGFloat,
        edgeThreshold: CGFloat = edgeThreshold,
        maximumVelocity: CGFloat = maximumVelocity,
        speedMode: TimelineDragEdgeAutoScrollSpeedMode = .edgeProximity
    ) -> CGFloat {
        guard dragScreenX.isFinite,
              viewportWidth.isFinite,
              viewportWidth > 0,
              maximumVelocity.isFinite,
              maximumVelocity > 0 else {
            return 0
        }
        let resolvedThreshold = max(0, min(edgeThreshold, viewportWidth / 2))
        guard resolvedThreshold > 0 else { return 0 }

        if dragScreenX <= resolvedThreshold {
            if speedMode == .constantMaximum {
                return maximumVelocity
            }
            let distanceIntoEdge = resolvedThreshold - max(0, dragScreenX)
            let proximity = min(1, distanceIntoEdge / resolvedThreshold)
            return maximumVelocity * proximity
        }

        let rightEdgeStart = viewportWidth - resolvedThreshold
        if dragScreenX >= rightEdgeStart {
            if speedMode == .constantMaximum {
                return -maximumVelocity
            }
            let distanceIntoEdge = min(dragScreenX, viewportWidth) - rightEdgeStart
            let proximity = min(1, distanceIntoEdge / resolvedThreshold)
            return -maximumVelocity * proximity
        }

        return 0
    }

    static func effectiveDragTranslation(
        rawTranslationX: CGFloat,
        consumedContentOffsetDelta: CGFloat
    ) -> CGFloat {
        guard rawTranslationX.isFinite, consumedContentOffsetDelta.isFinite else { return 0 }
        return rawTranslationX - consumedContentOffsetDelta
    }

    /// Converts the viewport distance actually consumed by edge scrolling
    /// into the frame delta a held whole-object drag must add. Right-edge
    /// scrolling consumes a negative content offset and therefore advances
    /// the dragged object to later frames; left-edge scrolling is symmetric.
    static func frameDeltaForConsumedContentOffset(
        _ consumedContentOffsetDelta: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        guard consumedContentOffsetDelta.isFinite,
              consumedContentOffsetDelta != 0,
              contentWidth.isFinite,
              contentWidth > 0,
              totalFrames > 0 else {
            return 0
        }
        let rawFrameDelta = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).frameDelta(forContentDelta: -consumedContentOffsetDelta)
        let roundedFrameDelta = rawFrameDelta.rounded()
        guard roundedFrameDelta.isFinite else { return 0 }
        // CGFloat can represent finite values outside Int's range. Convert
        // only after saturating so malformed geometry cannot trap the input
        // callback while it is trying to keep the playhead centered.
        if roundedFrameDelta >= CGFloat(Int.max) { return Int.max }
        if roundedFrameDelta <= CGFloat(Int.min) { return Int.min }
        let frameDelta = Int(roundedFrameDelta)
        return frameDelta >= 0
            ? max(1, frameDelta)
            : min(-1, frameDelta)
    }

    static func fixedCenterNudge(
        requestedContentOffsetDelta: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        currentFrame: Int
    ) -> FixedCenterNudge? {
        guard requestedContentOffsetDelta.isFinite,
              requestedContentOffsetDelta != 0,
              contentWidth.isFinite,
              contentWidth > 0,
              totalFrames > 0 else {
            return nil
        }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let clampedCurrentFrame = FrameClockSync.clampedFrame(
            currentFrame,
            totalFrames: totalFrames
        )
        let signedFrameDelta = frameDeltaForConsumedContentOffset(
            requestedContentOffsetDelta,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let (requestedFrame, overflow) = clampedCurrentFrame.addingReportingOverflow(
            signedFrameDelta
        )
        let saturatedFrame: Int
        if overflow {
            saturatedFrame = signedFrameDelta >= 0 ? Int.max : Int.min
        } else {
            saturatedFrame = requestedFrame
        }
        let targetFrame = FrameClockSync.clampedFrame(
            saturatedFrame,
            totalFrames: totalFrames
        )
        let consumedFrames = targetFrame - clampedCurrentFrame
        guard consumedFrames != 0 else { return nil }
        return FixedCenterNudge(
            targetFrame: targetFrame,
            consumedContentOffsetDelta: -transform.contentDelta(
                forFrameDelta: consumedFrames
            )
        )
    }
}
