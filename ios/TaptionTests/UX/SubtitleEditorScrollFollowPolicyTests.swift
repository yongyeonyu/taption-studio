import Foundation
import CoreGraphics
import Testing
@testable import Taption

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
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .timelineTrackpad
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .editorSelection
            )
        )
    }

    @Test func trackpadSelectionFollowUsesKeepVisibleViewportRule() {
        guard case let .keepVisible(padding) = SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
            source: .timelineTrackpad
        ) else {
            Issue.record("Trackpad selection follow should keep the row visible instead of recentering it.")
            return
        }

        #expect(padding > 0)
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .editorSelection
            ) == .center
        )
    }

    @Test func keepVisibleOffsetOnlyMovesWhenRowLeavesViewportPadding() {
        let padding: CGFloat = 18

        #expect(
            SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
                rowMinY: 120,
                rowMaxY: 160,
                currentOffsetY: 100,
                viewportHeight: 200,
                padding: padding
            ) == nil
        )

        let topEscapeOffset = SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
            rowMinY: 90,
            rowMaxY: 120,
            currentOffsetY: 100,
            viewportHeight: 200,
            padding: padding
        )
        #expect(abs((topEscapeOffset ?? .zero) - 72) < 0.001)

        let bottomEscapeOffset = SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
            rowMinY: 260,
            rowMaxY: 300,
            currentOffsetY: 100,
            viewportHeight: 200,
            padding: padding
        )
        #expect(abs((bottomEscapeOffset ?? .zero) - 118) < 0.001)
    }
}
