import Combine
import CoreGraphics

/// Stable materialization owner for timeline pan/zoom movement.
///
/// The visible viewport is always contained. During movement the window is
/// owned by `SubtitleSegmentPanPrefetchWindowPolicy` (owner 2026-07-26:
/// segments stay continuously visible while dragging): reuse while the
/// visible range stays inside, velocity/direction-biased prefetch plus a
/// continuity union on escape. Settled behavior keeps the existing
/// one-screen warm-margin policy.
final class SubtitleSegmentMaterializationWindowCache: ObservableObject {
    private var lastCenterFrame: Int?
    private var lastDirection = SubtitleSegmentMaterializationDirection.stationary
    private var retainedMovementRange: ClosedRange<Int>?

    func resolve(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        isMovementInFlight: Bool
    ) -> ClosedRange<Int> {
        let trace = TimelineDragPerformanceTrace.begin("materialization_window_resolve")
        let resolvedTotalFrames = max(1, totalFrames)
        let visibleRange = layout.visibleFrameRange(totalFrames: resolvedTotalFrames)
        let centerFrame = (visibleRange.lowerBound + visibleRange.upperBound) / 2
        let centerFrameDelta = lastCenterFrame.map { centerFrame - $0 } ?? 0
        if centerFrameDelta > 0 {
            lastDirection = .towardLaterFrames
        } else if centerFrameDelta < 0 {
            lastDirection = .towardEarlierFrames
        }
        lastCenterFrame = centerFrame

        let resolvedRange: ClosedRange<Int>
        if isMovementInFlight {
            let resolution = SubtitleSegmentPanPrefetchWindowPolicy.movementWindow(
                visibleRange: visibleRange,
                previousWindow: retainedMovementRange,
                direction: lastDirection,
                recentCenterFrameDelta: centerFrameDelta,
                totalFrames: resolvedTotalFrames
            )
            resolvedRange = resolution.range
            retainedMovementRange = resolution.range
        } else {
            retainedMovementRange = nil
            resolvedRange = SubtitleSegmentRenderWindow.materializationFrameRange(
                visibleFrameRange: visibleRange,
                for: layout,
                totalFrames: resolvedTotalFrames,
                isMovementInFlight: false,
                lastMovementDirection: lastDirection
            )
        }

        TimelineDragPerformanceTrace.end(
            trace,
            fields: [
                "visible_lower_frame": .int(visibleRange.lowerBound),
                "visible_upper_frame": .int(visibleRange.upperBound),
                "materialized_lower_frame": .int(resolvedRange.lowerBound),
                "materialized_upper_frame": .int(resolvedRange.upperBound),
                "movement_in_flight": .bool(isMovementInFlight)
            ]
        )
        return resolvedRange
    }
}
