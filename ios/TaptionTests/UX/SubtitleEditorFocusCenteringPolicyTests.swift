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

    @Test func dragNavigationCentersAndMaterializesEditingTarget() {
        for source in [
            SubtitleEditorScrollFollowSource.globalCanvas,
            .timelineTrackpad
        ] {
            #expect(
                !SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(
                    reason: .editingSubtitleEditor,
                    source: source
                )
            )
            #expect(
                SubtitleEditorFocusCenteringPolicy.requiresTargetMaterialization(
                    reason: .editingSubtitleEditor,
                    source: source,
                    hasActiveRegistration: false
                )
            )
            #expect(
                !SubtitleEditorFocusCenteringPolicy.requiresTargetMaterialization(
                    reason: .editingSubtitleEditor,
                    source: source,
                    hasActiveRegistration: true
                )
            )
        }
        #expect(
            !SubtitleEditorFocusCenteringPolicy.requiresTargetMaterialization(
                reason: .selected,
                source: .globalCanvas,
                hasActiveRegistration: false
            )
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
