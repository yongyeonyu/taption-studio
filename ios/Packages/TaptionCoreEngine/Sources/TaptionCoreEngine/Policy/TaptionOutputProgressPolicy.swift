import Foundation

public nonisolated enum TaptionOutputProgressPolicy {
    public static func active(candidate: Double, previous: Double) -> Double {
        let previous = previous.isFinite ? min(0.99, max(0, previous)) : 0
        guard candidate.isFinite else { return previous }
        return max(previous, min(0.99, max(0, candidate)))
    }

    public static func terminal(previous: Double, succeeded: Bool) -> Double {
        succeeded ? 1 : active(candidate: previous, previous: previous)
    }
}
