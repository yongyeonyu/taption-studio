import Foundation
import Testing
@testable import Taption

/// Proof for double-tap-edit-centers-selected-subtitle-before-focus:
/// only a subtitle-editor edit entry is centered instantly (before the deferred
/// focus); every other visible-target reason keeps its existing follow behaviour.
/// Also cross-checks that the instant-center path resolves to `.center`.
struct SubtitleEditorFocusCenteringPolicyTests {
    @Test func editingSubtitleEditorCentersInstantlyBeforeFocus() {
        #expect(
            SubtitleEditorFocusCenteringPolicy.centersImmediatelyBeforeFocus(
                reason: .editingSubtitleEditor
            ) == true
        )
    }

    @Test func otherReasonsDoNotForceInstantCentering() {
        #expect(
            SubtitleEditorFocusCenteringPolicy.centersImmediatelyBeforeFocus(reason: .editingTimeline) == false
        )
        #expect(
            SubtitleEditorFocusCenteringPolicy.centersImmediatelyBeforeFocus(reason: .playback) == false
        )
        #expect(
            SubtitleEditorFocusCenteringPolicy.centersImmediatelyBeforeFocus(reason: .selected) == false
        )
    }

    @Test func instantCenterPathResolvesToCenterBehavior() {
        // The panel drives the pre-focus centering through the .editorSelection
        // source, which must map to .center for the row to land centered.
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(source: .editorSelection) == .center
        )
    }
}
