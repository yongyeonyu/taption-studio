import Foundation
import CoreGraphics
import Testing
@testable import Taption

struct SubtitleEditorScrollFollowPolicyTests {
    @Test func visibleTargetPrefersCurrentEditingModeBeforeSelectionFallback() {
        let timelineID = UUID()
        let editorID = UUID()
        let selectedID = UUID()

        let timelineTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: timelineID,
                editingSubtitleEditorID: editorID,
                selectedSubtitleID: selectedID
            )
        #expect(timelineTarget?.id == timelineID)
        #expect(timelineTarget?.reason == .editingTimeline)

        let editorTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: nil,
            editingSubtitleEditorID: editorID,
            selectedSubtitleID: selectedID
        )
        #expect(editorTarget?.id == editorID)
        #expect(editorTarget?.reason == .editingSubtitleEditor)
    }

    @Test func visibleTargetModeChangeStillProducesNewRequestForSameSubtitleID() {
        let sharedID = UUID()

        let selectionTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: nil,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: sharedID
        )

        let timelineEditingTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: sharedID,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: sharedID
        )

        #expect(selectionTarget?.id == sharedID)
        #expect(selectionTarget?.reason == .selected)
        #expect(timelineEditingTarget?.id == sharedID)
        #expect(timelineEditingTarget?.reason == .editingTimeline)
        #expect(selectionTarget != timelineEditingTarget)
    }

    @Test func visibleTargetFallsBackToSelectionOnlyWhenNotEditing() {
        let selectedID = UUID()

        #expect(
            SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: nil,
                editingSubtitleEditorID: nil,
                selectedSubtitleID: selectedID
            )?.id == selectedID
        )

        #expect(
            SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: nil,
                editingSubtitleEditorID: nil,
                selectedSubtitleID: nil
            ) == nil
        )
    }

    @Test func playbackTimelineEditingVisibleTargetFollowsCurrentSelectionAtBottom() {
        let editingID = UUID()
        let selectedID = UUID()
        let target = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: editingID,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: selectedID,
            prefersPlaybackTimelineSelection: true
        )

        #expect(target?.id == selectedID)
        #expect(target?.reason == .playbackTimelineSelection)
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                target: target,
                source: .editorSelection
            ) == .bottom
        )
    }

    @Test func playbackStartPreservesEditingTargetBeforeClearingTimelineFocus() {
        let timelineID = UUID()
        let editorID = UUID()

        #expect(
            SubtitleEditorScrollFollowPolicy.editingTargetToPreserveDuringPlaybackStart(
                editingTimelineSubtitleID: timelineID,
                editingSubtitleEditorID: editorID
            ) == timelineID
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.editingTargetToPreserveDuringPlaybackStart(
                editingTimelineSubtitleID: nil,
                editingSubtitleEditorID: editorID
            ) == editorID
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.editingTargetToPreserveDuringPlaybackStart(
                editingTimelineSubtitleID: nil,
                editingSubtitleEditorID: nil
            ) == nil
        )
    }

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
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .keyboardNavigation
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .editorSelection
            )
        )
    }

    @Test func playbackSelectionFollowDisablesAnimationWithoutDisablingFollow() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .editorSelection,
                isPlaying: true
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .historyEdit,
                isPlaying: true
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .editorSelection,
                isPlaying: false
            )
        )
    }

    @Test func playheadNavigationSelectionDoesNotSuppressTextTransfer() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .globalCanvas,
                hasNavigationFocusFrame: true,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .timelineTrackpad,
                hasNavigationFocusFrame: true,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
    }

    @Test func activePlayheadDragCanDelayTextTransferUntilGestureEnds() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .globalCanvas,
                hasNavigationFocusFrame: true,
                isInlineFocusSuppressedDuringNavigation: true,
                isWithinNavigationSuppressionWindow: true
            )
        )
    }

    @Test func liveGlobalCanvasNavigationPreservesEditingTargetUntilRelease() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldPreserveEditingTargetDuringLiveTimelineNavigation(
                source: .globalCanvas,
                isInlineFocusSuppressedDuringNavigation: true
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldPreserveEditingTargetDuringLiveTimelineNavigation(
                source: .globalCanvas,
                isInlineFocusSuppressedDuringNavigation: false
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldPreserveEditingTargetDuringLiveTimelineNavigation(
                source: .timelineTrackpad,
                isInlineFocusSuppressedDuringNavigation: true
            )
        )
    }

    @Test func timelineNavigationWithoutPlayheadFrameStillSuppressesTextTransfer() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .globalCanvas,
                hasNavigationFocusFrame: false,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .timelineTrackpad,
                hasNavigationFocusFrame: false,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .keyboardNavigation,
                hasNavigationFocusFrame: false,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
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

    @Test func keyboardNavigationSelectionFollowUsesKeepVisibleViewportRule() {
        guard case let .keepVisible(padding) = SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
            source: .keyboardNavigation
        ) else {
            Issue.record("Keyboard navigation should keep the row visible instead of recentering it.")
            return
        }

        #expect(padding > 0)
    }

    @Test func editingVisibleTargetFollowsBottomOfSubtitleEditorPanel() {
        let editingTarget = SubtitleEditorVisibleTargetRequest(
            id: UUID(),
            reason: .editingTimeline
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                target: editingTarget,
                source: .editorSelection
            ) == .bottom
        )

        let inlineEditorTarget = SubtitleEditorVisibleTargetRequest(
            id: UUID(),
            reason: .editingSubtitleEditor
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                target: inlineEditorTarget,
                source: .keyboardNavigation
            ) == .bottom
        )
    }

    @Test func selectedVisibleTargetKeepsSourceSpecificFollowBehavior() {
        let selectedTarget = SubtitleEditorVisibleTargetRequest(
            id: UUID(),
            reason: .selected
        )

        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                target: selectedTarget,
                source: .editorSelection
            ) == .center
        )

        guard case let .keepVisible(padding) = SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
            target: selectedTarget,
            source: .keyboardNavigation
        ) else {
            Issue.record("Keyboard navigation selection should keep the existing keep-visible behavior.")
            return
        }
        #expect(padding > 0)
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
