import Combine
import CoreGraphics

/// Stable materialization owner for timeline pan/zoom movement.
///
/// The visible viewport is always contained. During movement, a small
/// direction-biased offscreen margin is retained until the visible range exits
/// it, preventing downstream row slices and SwiftUI identities from changing on
/// every sub-viewport pan tick. Settled behavior keeps the existing one-screen
/// warm-margin policy.
final class SubtitleSegmentMaterializationWindowCache: ObservableObject {
    private static let movementPaddingViewportFraction = 0.25
    private static let directionalLeadingShare = 0.70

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
        if let lastCenterFrame {
            if centerFrame > lastCenterFrame {
                lastDirection = .towardLaterFrames
            } else if centerFrame < lastCenterFrame {
                lastDirection = .towardEarlierFrames
            }
        }
        lastCenterFrame = centerFrame

        let resolvedRange: ClosedRange<Int>
        if isMovementInFlight {
            if let retainedMovementRange,
               retainedMovementRange.lowerBound <= visibleRange.lowerBound,
               retainedMovementRange.upperBound >= visibleRange.upperBound {
                resolvedRange = retainedMovementRange
            } else {
                let visibleSpan = max(
                    1,
                    visibleRange.upperBound - visibleRange.lowerBound + 1
                )
                let totalPadding = max(
                    2,
                    Int((Double(visibleSpan) * Self.movementPaddingViewportFraction).rounded(.up))
                )
                let leadingPadding: Int
                let trailingPadding: Int
                switch lastDirection {
                case .towardLaterFrames:
                    leadingPadding = Int(
                        (Double(totalPadding) * Self.directionalLeadingShare).rounded(.up)
                    )
                    trailingPadding = totalPadding - leadingPadding
                case .towardEarlierFrames:
                    trailingPadding = Int(
                        (Double(totalPadding) * Self.directionalLeadingShare).rounded(.up)
                    )
                    leadingPadding = totalPadding - trailingPadding
                case .stationary:
                    leadingPadding = totalPadding / 2
                    trailingPadding = totalPadding - leadingPadding
                }
                let lower = max(0, visibleRange.lowerBound - trailingPadding)
                let upper = min(
                    resolvedTotalFrames,
                    visibleRange.upperBound + leadingPadding
                )
                resolvedRange = lower...max(lower, upper)
                retainedMovementRange = resolvedRange
            }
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
