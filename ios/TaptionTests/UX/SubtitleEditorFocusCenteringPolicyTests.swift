import Foundation
import Testing
@testable import Taption

/// Edit-mode row focus preserves the user's current list offset. Selection and
/// playback keep their existing visibility-follow contracts.
struct SubtitleEditorFocusCenteringPolicyTests {
    @Test func editingTargetsPreserveCurrentScrollPosition() {
        #expect(
            SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(
                reason: .editingSubtitleEditor
            )
        )
        #expect(
            SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(reason: .editingTimeline)
        )
    }

    @Test func selectionAndPlaybackKeepTheirFollowBehavior() {
        #expect(
            !SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(reason: .playback)
        )
        #expect(
            !SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(reason: .selected)
        )
    }
}
