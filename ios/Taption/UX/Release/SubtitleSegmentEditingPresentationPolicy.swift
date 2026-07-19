import SwiftUI
import UIKit

enum SubtitleSegmentEditingPresentationPolicy {
    static func editorTextAlignment(isEditing _: Bool) -> NSTextAlignment {
        .left
    }

    static func editorFrameAlignment(isEditing _: Bool) -> Alignment {
        .leading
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
