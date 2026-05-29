import Foundation

struct TimelinePlayerPosition: Equatable, Sendable {
    let currentFrame: Int
    let totalFrames: Int
    let currentTime: TimeInterval
    let duration: TimeInterval
    let fps: Double

    var timeText: String {
        "\(FrameClockSync.clockText(frame: currentFrame, fps: fps)) / \(FrameClockSync.clockText(frame: totalFrames, fps: fps))"
    }

    var frameText: String {
        "F \(currentFrame) / \(totalFrames)"
    }
}

enum TimelinePlayerSync {
    static func position(
        currentTime: TimeInterval,
        duration: TimeInterval,
        totalFrames: Int,
        fps: Double
    ) -> TimelinePlayerPosition {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = resolvedTotalFrames(duration: duration, totalFrames: totalFrames, fps: normalizedFPS)
        let currentFrame = FrameClockSync.clampedFrame(
            FrameClockSync.frame(for: currentTime, fps: normalizedFPS),
            totalFrames: resolvedTotalFrames
        )
        return position(
            currentFrame: currentFrame,
            duration: duration,
            totalFrames: resolvedTotalFrames,
            fps: normalizedFPS
        )
    }

    static func position(
        currentFrame: Int,
        duration: TimeInterval,
        totalFrames: Int,
        fps: Double
    ) -> TimelinePlayerPosition {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = resolvedTotalFrames(duration: duration, totalFrames: totalFrames, fps: normalizedFPS)
        let clampedFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: resolvedTotalFrames)
        let frameTime = FrameClockSync.time(for: clampedFrame, fps: normalizedFPS)
        return TimelinePlayerPosition(
            currentFrame: clampedFrame,
            totalFrames: resolvedTotalFrames,
            currentTime: frameTime,
            duration: FrameClockSync.time(for: resolvedTotalFrames, fps: normalizedFPS),
            fps: normalizedFPS
        )
    }

    static func synchronizedState(
        from state: VideoPresentationState,
        currentTime: TimeInterval
    ) -> VideoPresentationState {
        let position = position(
            currentTime: currentTime,
            duration: state.duration,
            totalFrames: state.totalFrames,
            fps: state.fps
        )
        var nextState = state
        nextState.currentTime = position.currentTime
        nextState.currentFrame = position.currentFrame
        nextState.totalFrames = position.totalFrames
        nextState.fps = position.fps
        return nextState
    }

    static func synchronizedState(
        from state: VideoPresentationState,
        targetFrame: Int
    ) -> VideoPresentationState {
        let position = position(
            currentFrame: targetFrame,
            duration: state.duration,
            totalFrames: state.totalFrames,
            fps: state.fps
        )
        var nextState = state
        nextState.currentTime = position.currentTime
        nextState.currentFrame = position.currentFrame
        nextState.totalFrames = position.totalFrames
        nextState.fps = position.fps
        return nextState
    }

    static func accessibilityValue(for state: VideoPresentationState) -> String {
        let position = position(
            currentFrame: state.currentFrame,
            duration: state.duration,
            totalFrames: state.totalFrames,
            fps: state.fps
        )
        return "\(position.timeText) | \(position.frameText)"
    }

    private static func resolvedTotalFrames(duration: TimeInterval, totalFrames: Int, fps: Double) -> Int {
        if totalFrames > 0 {
            return totalFrames
        }
        return FrameClockSync.frameCount(duration: duration, fps: fps)
    }
}
