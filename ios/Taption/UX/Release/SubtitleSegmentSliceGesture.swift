import CoreGraphics
import Foundation

nonisolated enum SubtitleSegmentBodyDragIntent: Equatable, Sendable {
    case none
    case move
}

nonisolated enum SubtitleSegmentSliceGesture {
    static let defaultSegmentHeight: CGFloat = 70

    static func intentForChanged(translation: CGSize) -> SubtitleSegmentBodyDragIntent {
        if isHorizontalMove(translation: translation) {
            return .move
        }
        return .none
    }

    static func isHorizontalMove(translation: CGSize) -> Bool {
        let dx = translation.width
        let dy = translation.height
        return abs(dx) >= 12 && abs(dx) > abs(dy) * 1.2
    }

    static func isCommittedPlayheadSlice(
        translation: CGSize,
        startY: CGFloat,
        currentY: CGFloat,
        segmentTopY: CGFloat
    ) -> Bool {
        let dx = translation.width
        let dy = translation.height
        guard dy >= 34, dy > abs(dx) * 1.2 else {
            return false
        }
        return currentY >= segmentTopY
    }

    static func isCommittedPlayheadDeleteSlice(translation: CGSize) -> Bool {
        let dx = translation.width
        let dy = translation.height
        return dy <= -34 && abs(dy) > abs(dx) * 1.2
    }

    static func playheadSliceOffsetY(translationY: CGFloat, maxOffsetY: CGFloat) -> CGFloat {
        if translationY < 0 {
            return max(-40, translationY)
        } else {
            return min(maxOffsetY, translationY)
        }
    }

    static func playheadSplitFrame(
        currentFrame: Int,
        segmentStartFrame: Int,
        segmentEndFrame: Int,
        minimumSideFrames: Int = 1
    ) -> Int? {
        let minimumFrames = max(1, minimumSideFrames)
        guard segmentEndFrame - segmentStartFrame >= minimumFrames * 2 else {
            return nil
        }
        let lowerBound = segmentStartFrame + minimumFrames
        let upperBound = segmentEndFrame - minimumFrames
        guard currentFrame >= lowerBound, currentFrame <= upperBound else {
            return nil
        }
        return currentFrame
    }

}
