import Foundation

struct SubtitleDragFrameSmoother: Equatable, Sendable {
    private(set) var acceptedFrame: Int?
    private var movementDirection = 0
    private var pendingReverseFrame: Int?
    private var pendingReverseCount = 0
    let jitterFrames: Int
    let reverseConfirmations: Int

    init(jitterFrames: Int = 1, reverseConfirmations: Int = 2) {
        self.jitterFrames = max(0, jitterFrames)
        self.reverseConfirmations = max(1, reverseConfirmations)
    }

    static func immediateResponse() -> SubtitleDragFrameSmoother {
        SubtitleDragFrameSmoother(jitterFrames: 0, reverseConfirmations: 1)
    }

    mutating func reset(anchorFrame: Int? = nil) {
        acceptedFrame = anchorFrame
        movementDirection = 0
        pendingReverseFrame = nil
        pendingReverseCount = 0
    }

    mutating func filteredFrame(_ requestedFrame: Int) -> Int {
        guard let currentFrame = acceptedFrame else {
            accept(requestedFrame, direction: 0)
            return requestedFrame
        }

        let delta = requestedFrame - currentFrame
        guard delta != 0 else {
            clearPendingReverse()
            return currentFrame
        }

        let direction = delta > 0 ? 1 : -1
        if movementDirection != 0,
           direction != movementDirection,
           abs(delta) <= jitterFrames,
           !hasEnoughReverseConfirmations(for: requestedFrame) {
            return currentFrame
        }

        accept(requestedFrame, direction: direction)
        return requestedFrame
    }

    private mutating func hasEnoughReverseConfirmations(for frame: Int) -> Bool {
        if pendingReverseFrame == frame {
            pendingReverseCount += 1
        } else {
            pendingReverseFrame = frame
            pendingReverseCount = 1
        }
        return pendingReverseCount >= reverseConfirmations
    }

    private mutating func accept(_ frame: Int, direction: Int) {
        acceptedFrame = frame
        if direction != 0 {
            movementDirection = direction
        }
        clearPendingReverse()
    }

    private mutating func clearPendingReverse() {
        pendingReverseFrame = nil
        pendingReverseCount = 0
    }
}
