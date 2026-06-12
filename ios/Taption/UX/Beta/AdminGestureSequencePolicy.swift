import Foundation

public struct AdminGestureSequencePolicy {
    private static let targetSequence = [1, 4, 4, 3, 2, 4, 1, 2, 2]

    public static func nextSequence(
        currentSequence: [Int],
        quadrant: Int
    ) -> (nextSequence: [Int], isTriggered: Bool) {
        let nextIndex = currentSequence.count
        if nextIndex < targetSequence.count && targetSequence[nextIndex] == quadrant {
            var newSequence = currentSequence
            newSequence.append(quadrant)
            if newSequence.count == targetSequence.count {
                return ([], true)
            }
            return (newSequence, false)
        } else {
            if quadrant == targetSequence[0] {
                return ([quadrant], false)
            } else {
                return ([], false)
            }
        }
    }
}
