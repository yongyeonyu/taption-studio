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
        isEditing _: Bool = false,
        allowsEditingBoundaryControls _: Bool = false
    ) -> Bool {
        // Silence rows are frame-native ordered items and use the same direct
        // boundary controls as real subtitles. Text focus only affects keyboard
        // lifetime; it never removes either row type's controls.
        true
    }

    static func showsBoundaryArrows(
        arrowsVisible: Bool,
        isEditing _: Bool,
        isGap: Bool,
        allowsEditingBoundaryControls _: Bool = false
    ) -> Bool {
        arrowsVisible
    }
}
