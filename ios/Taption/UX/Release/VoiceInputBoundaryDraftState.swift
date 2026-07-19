import Foundation

struct VoiceInputBoundaryDraftState: Equatable, Sendable {
    let currentFrame: Int
    let totalFrames: Int
    let fps: Double
    let startFrame: Int?

    init(
        currentFrame: Int,
        totalFrames: Int,
        fps: Double,
        startFrame: Int? = nil
    ) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let clampedTotalFrames = max(0, totalFrames)
        self.currentFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: clampedTotalFrames)
        self.totalFrames = clampedTotalFrames
        self.fps = normalizedFPS
        self.startFrame = startFrame.map { FrameClockSync.clampedFrame($0, totalFrames: clampedTotalFrames) }
    }

    var hasMarkedStart: Bool {
        startFrame != nil
    }

    var minimumFrameSpan: Int {
        max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
    }

    var currentPositionText: String {
        Self.positionText(frame: currentFrame, totalFrames: totalFrames, fps: fps)
    }

    var startPositionText: String? {
        guard let startFrame else { return nil }
        return Self.positionText(frame: startFrame, totalFrames: totalFrames, fps: fps)
    }

    var candidateRange: ClosedRange<Int>? {
        guard let startFrame else { return nil }
        let lowerBound = min(startFrame, currentFrame)
        let upperBound = max(startFrame, currentFrame)
        guard upperBound - lowerBound >= minimumFrameSpan else {
            return nil
        }
        return lowerBound...upperBound
    }

    var durationText: String {
        guard let candidateRange else {
            return String(format: "%.2fs | %d frames", 0.0, 0)
        }
        let frameCount = max(0, candidateRange.upperBound - candidateRange.lowerBound)
        let duration = FrameTimeQuantizer.time(for: frameCount, fps: fps)
        return String(format: "%.2fs | %d frames", duration, frameCount)
    }

    func markingStart(at frame: Int) -> VoiceInputBoundaryDraftState {
        VoiceInputBoundaryDraftState(
            currentFrame: currentFrame,
            totalFrames: totalFrames,
            fps: fps,
            startFrame: frame
        )
    }

    func clearingStart() -> VoiceInputBoundaryDraftState {
        VoiceInputBoundaryDraftState(
            currentFrame: currentFrame,
            totalFrames: totalFrames,
            fps: fps,
            startFrame: nil
        )
    }

    static func positionText(frame: Int, totalFrames: Int, fps: Double) -> String {
        let position = TimelinePlayerSync.position(
            currentFrame: frame,
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            totalFrames: totalFrames,
            fps: fps
        )
        return "\(FrameTimeQuantizer.clockText(frame: position.currentFrame, fps: position.fps)) | F \(position.currentFrame)"
    }
}
