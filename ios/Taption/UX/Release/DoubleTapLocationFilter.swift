import CoreGraphics

struct DoubleTapLocationFilter: Equatable, Sendable {
    static var defaultMaximumInterval: CFTimeInterval { TimelineTrackpadGesturePolicy.doubleTapInterval }
    static var defaultMaximumDistance: CGFloat { TimelineTrackpadGesturePolicy.doubleTapMaximumDistance }

    var lastTapTimestamp: CFTimeInterval = 0
    var lastTapLocation: CGPoint = .zero

    mutating func recordSingleTap(
        at location: CGPoint,
        timestamp: CFTimeInterval
    ) {
        lastTapTimestamp = timestamp
        lastTapLocation = location
    }

    mutating func shouldAcceptDoubleTap(
        at location: CGPoint,
        timestamp: CFTimeInterval,
        maximumInterval: CFTimeInterval = DoubleTapLocationFilter.defaultMaximumInterval,
        maximumDistance: CGFloat = DoubleTapLocationFilter.defaultMaximumDistance
    ) -> Bool {
        let accepted = lastTapTimestamp > 0
            && (timestamp - lastTapTimestamp) <= maximumInterval
            && location.distance(to: lastTapLocation) <= maximumDistance
        if accepted {
            reset()
        }
        return accepted
    }

    mutating func reset() {
        lastTapTimestamp = 0
        lastTapLocation = .zero
    }
}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}
