import CoreGraphics

/// Commercial-NLE-style edge auto-scroll: while a boundary/segment drag's
/// target frame sits near the visible viewport edge, nudge the viewport
/// toward it so the user doesn't have to release and re-grab. Clean-room
/// adaptation of the edge-proximity-to-velocity shape used by other NLE
/// timeline editors (no external code imported).
enum TimelineDragEdgeAutoScrollPolicy {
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
        maximumVelocity: CGFloat = maximumVelocity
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

        if dragScreenX < resolvedThreshold {
            let distanceIntoEdge = resolvedThreshold - max(0, dragScreenX)
            let proximity = min(1, distanceIntoEdge / resolvedThreshold)
            return maximumVelocity * proximity
        }

        let rightEdgeStart = viewportWidth - resolvedThreshold
        if dragScreenX > rightEdgeStart {
            let distanceIntoEdge = min(dragScreenX, viewportWidth) - rightEdgeStart
            let proximity = min(1, distanceIntoEdge / resolvedThreshold)
            return -maximumVelocity * proximity
        }

        return 0
    }
}
