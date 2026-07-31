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
        // Owner contract (2026-08-01): subtitle edit mode reuses the normal
        // timeline's boundary controls. Text focus may preserve the keyboard,
        // but it must never change which real segments can be trimmed.
        !isGap
    }

    static func showsBoundaryArrows(
        arrowsVisible: Bool,
        isEditing _: Bool,
        isGap: Bool,
        allowsEditingBoundaryControls _: Bool = false
    ) -> Bool {
        !isGap && arrowsVisible
    }
}
