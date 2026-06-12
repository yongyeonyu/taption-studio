import CoreGraphics
import Foundation

enum SubtitleSegmentLongPressMergeGesturePolicy {
    static let isEnabled = false
    static let activationDuration: TimeInterval = 0.4
    static let maximumTouchTravel: CGFloat = 18
    static let minimumHorizontalTranslation: CGFloat = 24

    static func direction(for translationX: CGFloat) -> SubtitleSegmentSelectionActionState.Direction? {
        if translationX <= -minimumHorizontalTranslation {
            return .previous
        }
        if translationX >= minimumHorizontalTranslation {
            return .next
        }
        return nil
    }

    static func target(for translationX: CGFloat) -> SubtitleSegmentMergeProposal.Target? {
        switch direction(for: translationX) {
        case .previous:
            return .previous
        case .next:
            return .next
        case nil:
            return nil
        }
    }
}
