import SwiftUI
import UIKit

enum SubtitleSegmentEditingPresentationPolicy {
    static func editorTextAlignment(isEditing: Bool) -> NSTextAlignment {
        isEditing ? .center : .left
    }

    static func editorFrameAlignment(isEditing: Bool) -> Alignment {
        isEditing ? .center : .leading
    }

    static func supportsDirectBoundaryEditing(isGap: Bool) -> Bool {
        !isGap
    }

    static func showsBoundaryArrows(
        arrowsVisible: Bool,
        isEditing: Bool,
        isGap: Bool
    ) -> Bool {
        supportsDirectBoundaryEditing(isGap: isGap) && arrowsVisible && !isEditing
    }
}
