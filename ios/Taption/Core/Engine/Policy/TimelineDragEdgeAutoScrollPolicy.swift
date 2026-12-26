import CoreGraphics

enum TimelineDragEdgeAutoScrollSpeedMode: Equatable, Sendable {
    case edgeProximity
    case constantMaximum
}

nonisolated enum SubtitleSegmentMoveEdgeAutoScrollPolicy {
    static let minimumHorizontalMovement: CGFloat = 1
    /// Whole-subtitle movement intentionally runs at half the shared edge
    /// scroll ceiling so the held segment remains easy to place precisely.
    static let maximumVelocity: CGFloat =
        TimelineDragEdgeAutoScrollPolicy.maximumVelocity * 0.5

    struct SlotBands: Equatable, Sendable {
        let leadingRects: [CGRect]
        let trailingRects: [CGRect]
        let viewportMidX: CGFloat
    }

    static func slotBands(
        visibleSlotRects: [CGRect],
        viewportWidth: CGFloat
    ) -> SlotBands? {
        guard viewportWidth.isFinite, viewportWidth > 0 else { return nil }
        var leadingRects: [CGRect] = []
        var trailingRects: [CGRect] = []
        for rect in visibleSlotRects {
            guard rect.minX.isFinite,
                  rect.maxX.isFinite,
                  rect.minY.isFinite,
                  rect.maxY.isFinite,
                  rect.width > 0,
                  rect.height > 0 else {
                continue
            }
            let clippedMinX = max(0, rect.minX)
            let clippedMaxX = min(viewportWidth, rect.maxX)
            guard clippedMaxX > clippedMinX else { continue }
            let clipped = CGRect(
                x: clippedMinX,
                y: rect.minY,
                width: clippedMaxX - clippedMinX,
                height: rect.height
            )
            leadingRects.append(clipped)
            leadingRects.sort { lhs, rhs in
                if lhs.minX != rhs.minX { return lhs.minX < rhs.minX }
                return lhs.maxX < rhs.maxX
            }
            if leadingRects.count > 2 { leadingRects.removeLast() }

            trailingRects.append(clipped)
            trailingRects.sort { lhs, rhs in
                if lhs.minX != rhs.minX { return lhs.minX < rhs.minX }
                return lhs.maxX < rhs.maxX
            }
            if trailingRects.count > 2 { trailingRects.removeFirst() }
        }
        guard !leadingRects.isEmpty else { return nil }
        return SlotBands(
            leadingRects: leadingRects,
            trailingRects: trailingRects,
            viewportMidX: viewportWidth / 2
        )
    }

    static func contentOffsetVelocity(
        dragScreenX: CGFloat,
        slotBands: SlotBands?,
        maximumVelocity: CGFloat = maximumVelocity
    ) -> CGFloat {
        guard dragScreenX.isFinite,
              maximumVelocity.isFinite,
              maximumVelocity > 0,
              let slotBands else {
            return 0
        }
        let leadingMaxX = slotBands.leadingRects.map(\.maxX).max() ?? 0
        let trailingMinX = slotBands.trailingRects.map(\.minX).min()
            ?? .greatestFiniteMagnitude
        let hitsLeading = dragScreenX >= 0 && dragScreenX <= leadingMaxX
        let hitsTrailing = dragScreenX >= trailingMinX
            && dragScreenX <= slotBands.viewportMidX * 2
        if hitsLeading && hitsTrailing {
            if dragScreenX < slotBands.viewportMidX { return maximumVelocity }
            if dragScreenX > slotBands.viewportMidX { return -maximumVelocity }
            return 0
        }
        if hitsLeading { return maximumVelocity }
        if hitsTrailing { return -maximumVelocity }
        return 0
    }

    /// The display clock runs only while a moving finger overlaps one of the
    /// current viewport's outer subtitle slots.
    static func isInteractionActive(
        dragScreenX: CGFloat?,
        targetFrame: Int?,
        hasPhysicalHorizontalMovement: Bool,
        slotBands: SlotBands?
    ) -> Bool {
        _ = targetFrame
        guard hasPhysicalHorizontalMovement,
              let dragScreenX,
              dragScreenX.isFinite else {
            return false
        }
        return contentOffsetVelocity(
            dragScreenX: dragScreenX,
            slotBands: slotBands
        ) != 0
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

    /// When a clip-trim drag pushes into the left edge at frame 0 (leading
    /// ripple-lengthen) or the right edge at `totalFrames` (trailing
    /// ripple-lengthen), the viewport cannot scroll any further, yet the clip
    /// may still have unrevealed source room. Returns the virtual consumed
    /// content-offset delta (clamped to the remaining source room) so holding
    /// at the screen edge keeps extending the ghost smoothly.
    static func boundaryLengthenOverflowContentOffsetDelta(
        requestedContentOffsetDelta: CGFloat,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        currentGhostFrame: Int,
        edgeFrame: Int,
        lengthenRoomFrames: Int,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> CGFloat {
        guard requestedContentOffsetDelta.isFinite,
              requestedContentOffsetDelta != 0,
              lengthenRoomFrames > 0,
              contentWidth.isFinite,
              contentWidth > 0,
              totalFrames > 0 else {
            return 0
        }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        switch edge {
        case .leading:
            guard requestedContentOffsetDelta > 0 else { return 0 }
            let lowerBound = edgeFrame - lengthenRoomFrames
            guard currentGhostFrame > lowerBound else { return 0 }
            let remainingFrames = currentGhostFrame - lowerBound
            let maxDelta = max(0, transform.contentDelta(forFrameDelta: remainingFrames))
            return min(requestedContentOffsetDelta, maxDelta)
        case .trailing:
            guard requestedContentOffsetDelta < 0 else { return 0 }
            let upperBound = edgeFrame + lengthenRoomFrames
            guard currentGhostFrame < upperBound else { return 0 }
            let remainingFrames = upperBound - currentGhostFrame
            let maxDelta = max(0, transform.contentDelta(forFrameDelta: remainingFrames))
            return -min(abs(requestedContentOffsetDelta), maxDelta)
        }
    }
}
