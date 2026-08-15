import CoreGraphics
import Foundation

enum SubtitleSegmentLongPressMergeGesturePolicy {
    static let isEnabled =
        SubtitleSegmentInteractionEngineAdapter.isLongPressEnabled
    static let activationDuration =
        SubtitleSegmentInteractionEngineAdapter.longPressActivationDuration
    static let maximumTouchTravel =
        SubtitleSegmentInteractionEngineAdapter.maximumLongPressTouchTravel
    static let minimumHorizontalTranslation =
        SubtitleSegmentInteractionEngineAdapter.minimumHorizontalMoveTranslation

    static func direction(for translationX: CGFloat) -> SubtitleSegmentSelectionActionState.Direction? {
        switch SubtitleSegmentInteractionEngineAdapter.moveDirection(
            for: translationX
        ) {
        case .previous:
            return .previous
        case .next:
            return .next
        case nil:
            return nil
        }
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
