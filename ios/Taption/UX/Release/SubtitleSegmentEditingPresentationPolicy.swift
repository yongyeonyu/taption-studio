import SwiftUI
import UIKit

enum SubtitleSegmentEditingPresentationPolicy {
    static func editorTextAlignment(isEditing: Bool) -> NSTextAlignment {
        isEditing ? .center : .left
    }

    static func editorFrameAlignment(isEditing: Bool) -> Alignment {
        isEditing ? .center : .leading
    }

    static func showsBoundaryArrows(
        arrowsVisible: Bool,
        isEditing: Bool
    ) -> Bool {
        arrowsVisible && !isEditing
    }
}
