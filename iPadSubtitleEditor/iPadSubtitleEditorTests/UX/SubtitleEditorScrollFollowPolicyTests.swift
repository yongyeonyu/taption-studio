import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SubtitleEditorScrollFollowPolicyTests {
    @Test func globalCanvasNavigationOverridesManualScrollGuard() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: UUID(),
                activeSubtitleID: nil,
                isManualScrollActive: true,
                source: .globalCanvas
            )
        )
    }

    @Test func nonGlobalNavigationStillRespectsManualScrollGuard() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: UUID(),
                activeSubtitleID: nil,
                isManualScrollActive: true,
                source: .timelineTrackpad
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: UUID(),
                activeSubtitleID: nil,
                isManualScrollActive: false,
                source: .historyEdit
            )
        )
    }

    @Test func navigationFollowRequiresSelectionOrActiveSubtitle() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: nil,
                activeSubtitleID: nil,
                isManualScrollActive: false,
                source: .globalCanvas
            )
        )
    }

    @Test func globalCanvasSelectionFollowDisablesAnimation() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .globalCanvas
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .editorSelection
            )
        )
    }
}
