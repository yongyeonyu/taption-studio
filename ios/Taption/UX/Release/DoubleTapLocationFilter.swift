import CoreGraphics

struct DoubleTapLocationFilter: Equatable, Sendable {
    static let defaultMaximumInterval: CFTimeInterval = 0.35
    static let defaultMaximumDistance: CGFloat = 18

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
