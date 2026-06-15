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
        isEditing: Bool = false,
        allowsEditingBoundaryControls: Bool = false
    ) -> Bool {
        !isGap && (!isEditing || allowsEditingBoundaryControls)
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
