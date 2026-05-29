import Foundation
import Testing
import UIKit
@testable import iPadSubtitleEditor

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
}
