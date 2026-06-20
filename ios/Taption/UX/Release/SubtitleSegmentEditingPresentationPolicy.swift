import SwiftUI
import UIKit

enum SubtitleSegmentEditingPresentationPolicy {
    static func editorTextAlignment(isEditing: Bool) -> NSTextAlignment {
        isEditing ? .center : .left
    }

    static func editorFrameAlignment(isEditing: Bool) -> Alignment {
        isEditing ? .center : .leading
    }

    static func supportsDirectBoundaryEditing(
        isGap: Bool,
        isEditing _: Bool = false,
        allowsEditingBoundaryControls _: Bool = false
    ) -> Bool {
        !isGap
    }

    static func showsBoundaryArrows(
        arrowsVisible: Bool,
        isEditing: Bool,
        isGap: Bool,
        allowsEditingBoundaryControls: Bool = false
    ) -> Bool {
        supportsDirectBoundaryEditing(
            isGap: isGap,
            isEditing: isEditing,
            allowsEditingBoundaryControls: allowsEditingBoundaryControls
        ) && arrowsVisible
    }
}
