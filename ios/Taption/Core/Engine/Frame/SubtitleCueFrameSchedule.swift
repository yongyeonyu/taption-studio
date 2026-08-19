import Foundation
import TaptionCoreEngine

/// App-owned value boundary for the package schedule. Keeping the package
/// result behind this adapter prevents release and UI files from importing the
/// engine module directly.
struct SubtitleCueFrameInterval: Equatable, Sendable {
    nonisolated let startFrame: Int
    nonisolated let endFrameExclusive: Int

    nonisolated var frameCount: Int {
        endFrameExclusive - startFrame
    }

    nonisolated func contains(_ frame: Int) -> Bool {
        startFrame <= frame && frame < endFrameExclusive
    }
}

enum SubtitleCueFrameSchedule {
    nonisolated static func interval(
        startSeconds: TimeInterval,
        endSeconds: TimeInterval,
        fps: Double
    ) -> SubtitleCueFrameInterval? {
        guard let interval = TaptionCoreEngine.SubtitleCueFrameSchedule.interval(
            startSeconds: startSeconds,
            endSeconds: endSeconds,
            fps: fps
        ) else {
            return nil
        }
        return SubtitleCueFrameInterval(
            startFrame: interval.startFrame,
            endFrameExclusive: interval.endFrameExclusive
        )
    }
}
