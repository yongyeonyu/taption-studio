import CoreGraphics
import Foundation

enum TimelineTrackpadCompletionPolicy {
    static let focusSettleStepCount = 8
    static let focusSettleDuration: TimeInterval = 0.24

    static func finalFocusFrame(
        lastNotifiedFocusFrame: Int?,
        viewportState: TimelineViewportState,
        panTranslationX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        if let lastNotifiedFocusFrame {
            return FrameClockSync.clampedFrame(
                lastNotifiedFocusFrame,
                totalFrames: resolvedTotalFrames
            )
        }

        return viewportState.trackpadFocusFrame(
            panTranslationX: panTranslationX,
            viewportWidth: max(1, viewportWidth),
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
        )
    }

    static func focusSettleFrames(
        from currentFrame: Int,
        to targetFrame: Int,
        totalFrames: Int,
        stepCount: Int = Self.focusSettleStepCount
    ) -> [Int] {
        let resolvedTotalFrames = max(1, totalFrames)
        let start = FrameClockSync.clampedFrame(currentFrame, totalFrames: resolvedTotalFrames)
        let target = FrameClockSync.clampedFrame(targetFrame, totalFrames: resolvedTotalFrames)
        let resolvedStepCount = max(1, stepCount)
        guard start != target else { return [target] }

        var frames: [Int] = []
        frames.reserveCapacity(resolvedStepCount)
        for step in 1...resolvedStepCount {
            let progress = CGFloat(step) / CGFloat(resolvedStepCount)
            let easedProgress = 1 - pow(1 - progress, 2)
            let frame = start + Int((CGFloat(target - start) * easedProgress).rounded())
            let clampedFrame = FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
            if frames.last != clampedFrame {
                frames.append(clampedFrame)
            }
        }

        if frames.last != target {
            frames.append(target)
        }
        return frames
    }
}
