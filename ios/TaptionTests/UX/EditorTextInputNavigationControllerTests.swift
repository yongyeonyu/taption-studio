import Foundation
import Testing
import UIKit
@testable import Taption

struct EditorTextInputNavigationControllerTests {
    @MainActor
    @Test func subtitleEditorTransferPreservesKeyboardUntilTargetFocusArrives() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.prepareSubtitleEditorTransfer(to: targetID)

        #expect(controller.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: currentID))
        #expect(!controller.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: targetID))
        #expect(controller.isKeyboardRetentionActive)

        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: targetID)

        #expect(!controller.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: currentID))
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func unregisterPreservesPendingTransferForSourceRow() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(
            textView: textView,
            mode: .subtitleEditor,
            segmentID: currentID
        )
        controller.prepareSubtitleEditorTransfer(to: targetID)

        controller.unregister(
            textView: textView,
            segmentID: currentID
        )

        #expect(controller.activeSegmentID == nil)
        #expect(controller.pendingSubtitleEditorTransferTargetID == targetID)
        #expect(controller.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: currentID))
        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func endingKeyboardNavigationInteractionReleasesRetentionWithoutPendingTransfer() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginKeyboardNavigationInteraction(from: segmentID)

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == segmentID)
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)

        controller.endKeyboardNavigationInteraction()

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == nil)
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func endingKeyboardNavigationInteractionKeepsRetentionWhileTransferIsPending() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.beginKeyboardNavigationInteraction(from: currentID)
        controller.prepareSubtitleEditorTransfer(to: targetID)
        controller.endKeyboardNavigationInteraction()

        #expect(controller.pendingSubtitleEditorTransferTargetID == targetID)
        #expect(controller.isKeyboardRetentionActive)

        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: targetID)

        #expect(!controller.isKeyboardRetentionActive)
    }
}
