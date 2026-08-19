import Foundation

/// A half-open subtitle interval: `startFrame <= frame < endFrameExclusive`.
public struct SubtitleCueFrameInterval: Equatable, Sendable {
    public let startFrame: Int
    public let endFrameExclusive: Int

    public var frameCount: Int {
        endFrameExclusive - startFrame
    }

    public init(startFrame: Int, endFrameExclusive: Int) {
        self.startFrame = startFrame
        self.endFrameExclusive = endFrameExclusive
    }

    public func contains(_ frame: Int) -> Bool {
        startFrame <= frame && frame < endFrameExclusive
    }
}

/// Converts subtitle time to deterministic frame ownership.
///
/// Start boundaries round down, end boundaries round up, and every non-empty
/// subtitle owns at least one frame. Adjacent frame-aligned subtitles therefore
/// change on exactly one frame without a gap, fade or dropped one-frame cue.
public enum SubtitleCueFrameSchedule {
    public static func interval(
        startSeconds: TimeInterval,
        endSeconds: TimeInterval,
        fps: Double
    ) -> SubtitleCueFrameInterval? {
        let normalizedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        guard endSeconds.isFinite, endSeconds > 0 else {
            return nil
        }
        let safeStart = startSeconds.isFinite ? max(0, startSeconds) : 0
        let safeEnd = max(safeStart, endSeconds)
        let startFrame = max(
            0,
            FrameTimeQuantizer.frame(
                for: safeStart,
                fps: normalizedFPS,
                mode: .floor
            )
        )
        let endFrameExclusive = max(
            startFrame + 1,
            FrameTimeQuantizer.frame(
                for: safeEnd,
                fps: normalizedFPS,
                mode: .ceil
            )
        )
        return SubtitleCueFrameInterval(
            startFrame: startFrame,
            endFrameExclusive: endFrameExclusive
        )
    }
}
