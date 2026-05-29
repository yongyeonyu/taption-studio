import CoreGraphics
import Foundation

enum SilencePlayheadAddDirection: Sendable {
    case previous
    case next
}

struct SilencePlayheadAddDraftState: Identifiable, Equatable, Sendable {
    let id: UUID
    let silenceSegment: SubtitleSegment
    let playheadFrame: Int
    let fps: Double

    init(
        silenceSegment: SubtitleSegment,
        playheadFrame: Int,
        fps: Double,
        id: UUID = UUID()
    ) {
        self.id = id
        self.silenceSegment = silenceSegment
        self.playheadFrame = playheadFrame
        self.fps = FrameClockSync.normalizeFPS(fps)
    }

    func subtitleSegment(direction: SilencePlayheadAddDirection) -> SubtitleSegment? {
        let startFrame = FrameClockSync.frame(for: silenceSegment.start, fps: fps, mode: .floor)
        let endFrame = FrameClockSync.frame(for: silenceSegment.end, fps: fps, mode: .ceil)
        let clampedPlayheadFrame = max(startFrame, min(endFrame, playheadFrame))
        let range: (start: Int, end: Int)

        switch direction {
        case .previous:
            range = (startFrame, clampedPlayheadFrame)
        case .next:
            range = (clampedPlayheadFrame, endFrame)
        }

        guard range.end > range.start else { return nil }
        return SubtitleTimelineRows.silenceSegment(
            startFrame: range.start,
            endFrame: range.end,
            fps: fps,
            index: silenceSegment.index
        )
    }
}

enum SilencePlayheadInlineArrowPresentation {
    static let arrowBaseSize: CGFloat = 24
    static let arrowWidth: CGFloat = arrowBaseSize
    static let arrowHeight: CGFloat = arrowBaseSize * 1.2
    static let touchTargetSize: CGFloat = 58
    static let horizontalOffset: CGFloat = 42
    static let fluorescentPinkHex = "#FF0AA8"

    static func centerX(
        playheadX: CGFloat,
        direction: SilencePlayheadAddDirection,
        contentWidth: CGFloat
    ) -> CGFloat {
        let offset = direction == .previous ? -horizontalOffset : horizontalOffset
        let proposed = playheadX + offset
        let halfTarget = touchTargetSize / 2
        let safeWidth = max(contentWidth, touchTargetSize)
        return min(max(proposed, halfTarget), safeWidth - halfTarget)
    }
}
