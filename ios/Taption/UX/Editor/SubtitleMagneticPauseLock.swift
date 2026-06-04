import Foundation

struct SubtitleMagneticPauseLock: Equatable, Sendable {
    var signature: String?
    var pausedFrame: Int?
    var pauseUntil: Date?

    mutating func reset() {
        signature = nil
        pausedFrame = nil
        pauseUntil = nil
    }

    mutating func resolvedFrame(
        requestedFrame: Int,
        pauseSignature: String?,
        snappedFrame: Int?,
        now: Date = Date(),
        pauseDuration: TimeInterval,
        snapDistance: Int
    ) -> Int {
        guard let pauseSignature, let snappedFrame else {
            reset()
            return requestedFrame
        }

        guard let storedPausedFrame = pausedFrame,
              let storedPauseUntil = pauseUntil else {
            signature = pauseSignature
            pausedFrame = snappedFrame
            pauseUntil = now.addingTimeInterval(pauseDuration)
            return snappedFrame
        }

        if signature == pauseSignature {
            let isStillHuggingSnap = abs(requestedFrame - storedPausedFrame) <= snapDistance
            if now < storedPauseUntil {
                pauseUntil = now.addingTimeInterval(pauseDuration)
                return storedPausedFrame
            }

            if isStillHuggingSnap {
                pauseUntil = now.addingTimeInterval(pauseDuration)
                return storedPausedFrame
            }
        }

        signature = pauseSignature
        pausedFrame = snappedFrame
        pauseUntil = now.addingTimeInterval(pauseDuration)
        return snappedFrame
    }
}
