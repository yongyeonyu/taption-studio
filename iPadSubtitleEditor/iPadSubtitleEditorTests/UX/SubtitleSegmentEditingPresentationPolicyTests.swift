import Testing
import UIKit

@testable import iPadSubtitleEditor

struct SubtitleSegmentEditingPresentationPolicyTests {
    @Test func editorTextCentersOnlyWhileEditing() {
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(isEditing: true) == .center
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(isEditing: false) == .left
        )
    }

    @Test func boundaryArrowsHideOnlyWhileEditing() {
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: true,
                isEditing: false
            )
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: true,
                isEditing: true
            ) == false
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: false,
                isEditing: false
            ) == false
        )
    }
}
