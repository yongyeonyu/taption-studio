import Combine
import Foundation
import Testing
import UIKit
@testable import Taption

@Suite(.serialized)
struct EditorTextInputNavigationControllerTests {
    @MainActor
    @Test func hardwareCaretFallbackKeepsCurrentTargetAndPublishesSelection() throws {
        let controller = EditorTextInputNavigationController()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { controller.clear(); window.isHidden = true }
        let segmentID = UUID()
        textView.text = "가👋나\n끝"
        controller.register(textView: textView, mode: .timeline, segmentID: segmentID)
        try #require(textView.becomeFirstResponder())
        var rowMoves = 0
        controller.onMoveUp = { rowMoves += 1 }
        controller.onMoveDown = { rowMoves += 1 }
        textView.selectedRange = NSRange(location: 1, length: 2)
        #expect(controller.moveHardwareEditingCaretToBoundaryOutcome(towardEnd: false) == .movedWithinCurrentText)
        #expect(controller.synchronizedTextState?.selectedRange == NSRange(location: 0, length: 0))
        #expect(controller.moveHardwareEditingCaretToBoundaryOutcome(towardEnd: false) == .alreadyAtBoundary)
        #expect(controller.moveHardwareEditingCaretToBoundary(towardEnd: true))
        #expect(controller.synchronizedTextState?.selectedRange == NSRange(location: 6, length: 0))
        #expect(controller.moveHardwareEditingCaretToBoundaryOutcome(towardEnd: true) == .alreadyAtBoundary)
        #expect(controller.synchronizedTextState?.segmentID == segmentID)
        #expect(controller.synchronizedTextState?.text == "가👋나\n끝")
        #expect(textView.isFirstResponder && rowMoves == 0)

        controller.syncNavigationTargetForEditingEntry(to: UUID(), isGap: true, mode: .timeline)
        #expect(controller.moveHardwareEditingCaretToBoundaryOutcome(towardEnd: false) == .unavailable)
        #expect(!controller.moveHardwareEditingCaretToBoundary(towardEnd: false))
        #expect(textView.selectedRange == NSRange(location: 6, length: 0))
    }

    @MainActor
    @Test func retentionFieldForwardsPlainVerticalArrowsOnlyWhenActive() throws {
        let controller = EditorTextInputNavigationController()
        let field = KeyboardRetentionUITextField()
        var upCount = 0
        var downCount = 0
        controller.onMoveUp = { upCount += 1 }
        controller.onMoveDown = { downCount += 1 }
        field.onVerticalArrow = { towardEnd in
            controller.handleKeyboardRetentionVerticalArrow(towardEnd: towardEnd)
        }
        defer { controller.clear() }

        let upCommand = try #require(field.keyCommands?.first {
            $0.input == UIKeyCommand.inputUpArrow && $0.modifierFlags.isEmpty
        })
        let downCommand = try #require(field.keyCommands?.first {
            $0.input == UIKeyCommand.inputDownArrow && $0.modifierFlags.isEmpty
        })
        #expect(upCommand.wantsPriorityOverSystemBehavior)
        #expect(downCommand.wantsPriorityOverSystemBehavior)

        // Inactive retention ignores vertical arrows.
        _ = field.perform(upCommand.action, with: upCommand)
        #expect(upCount == 0 && downCount == 0)

        controller.armKeyboardRetentionInput(for: UUID())
        _ = field.perform(upCommand.action, with: upCommand)
        _ = field.perform(downCommand.action, with: downCommand)
        #expect(upCount == 1 && downCount == 1)

        // Modified vertical arrows are not forwarded.
        field.pressesBegan([TestArrowPress(code: .keyboardUpArrow, modifiers: [.shift])], with: nil)
        #expect(upCount == 1 && downCount == 1)
    }

    @MainActor
    private final class TestArrowKey: UIKey {
        let code: UIKeyboardHIDUsage
        let modifiers: UIKeyModifierFlags
        init(code: UIKeyboardHIDUsage, modifiers: UIKeyModifierFlags = []) {
            self.code = code
            self.modifiers = modifiers
            super.init()
        }
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }
        override var keyCode: UIKeyboardHIDUsage { code }
        override var modifierFlags: UIKeyModifierFlags { modifiers }
    }

    @MainActor
    private final class TestArrowPress: UIPress {
        let arrowKey: TestArrowKey
        init(code: UIKeyboardHIDUsage, modifiers: UIKeyModifierFlags = []) {
            self.arrowKey = TestArrowKey(code: code, modifiers: modifiers)
            super.init()
        }
        override var key: UIKey? { arrowKey }
    }

    @MainActor
    @Test func hardwareCaretFallbackRejectsUnfocusedAndLockedRegistration() {
        let controller = EditorTextInputNavigationController()
        let textView = SubtitleMultilineUITextView()
        textView.text = "원문"
        textView.selectedRange = NSRange(location: 1, length: 0)
        controller.register(textView: textView, mode: .timeline, segmentID: UUID())
        defer { controller.clear() }
        #expect(!controller.moveHardwareEditingCaretToBoundary(towardEnd: true))
        textView.isEditable = false
        #expect(!controller.moveHardwareEditingCaretToBoundary(towardEnd: false))
        #expect(textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(textView.text == "원문")
    }

    @MainActor
    @Test func retentionReturnExitsWithoutCreatingTextInAGap() throws {
        let controller = EditorTextInputNavigationController()
        let field = KeyboardRetentionUITextField()
        var exits = 0
        var inserted: [String] = []
        controller.onHardwareReturnRequested = { exits += 1 }
        controller.onKeyboardRetentionTextInput = { _, text in inserted.append(text) }
        controller.armKeyboardRetentionInput(for: UUID())
        field.onInsertedText = { controller.handleKeyboardRetentionTextInput($0) }
        field.onHardwareTextCommand = { controller.handleKeyboardRetentionHardwareCommand($0) }

        let shiftReturn = try #require(field.keyCommands?.first {
            $0.input == "\r" && $0.modifierFlags == [.shift]
        })
        _ = field.perform(shiftReturn.action, with: shiftReturn)
        #expect(exits == 0)
        #expect(inserted.isEmpty)
        #expect(controller.isKeyboardRetentionActive)

        let enter = try #require(field.keyCommands?.first {
            $0.input == "\r" && $0.modifierFlags.isEmpty
        })
        #expect(enter.wantsPriorityOverSystemBehavior)
        _ = field.perform(enter.action, with: enter)
        #expect(exits == 1)
        #expect(inserted.isEmpty)
        field.insertText("실제 입력")
        #expect(inserted == ["실제 입력"])
        controller.clearLifecycleCallbacks()
        field.handleReturnKeyCommand()
        #expect(exits == 1)
    }

    @MainActor
    @Test func retentionSoftBreakOnlyEditsTheCurrentRegisteredTarget() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let textView = SubtitleMultilineUITextView()
        textView.text = "AB"
        textView.selectedRange = NSRange(location: 1, length: 0)
        controller.register(textView: textView, mode: .timeline, segmentID: currentID)
        controller.syncNavigationTargetForEditingEntry(to: currentID, isGap: false, mode: .timeline)
        controller.keepKeyboardRetentionActive()
        controller.handleKeyboardRetentionHardwareCommand(.commitAndInsertSoftBreak)
        #expect(textView.text == "A\nB")

        controller.syncNavigationTargetForEditingEntry(to: UUID(), isGap: true, mode: .timeline)
        controller.handleKeyboardRetentionHardwareCommand(.commitAndInsertSoftBreak)
        #expect(textView.text == "A\nB")
        controller.clear()
    }

    private static let retentionReleaseWaitNanoseconds: UInt64 = 1_700_000_000
    private static let boundaryDragReleaseWaitNanoseconds: UInt64 = 800_000_000
    private static let focusAcquisitionReleaseWaitNanoseconds: UInt64 = 1_600_000_000

    @MainActor
    private static func waitForKeyboardRetentionRelease(
        _ controller: EditorTextInputNavigationController
    ) async {
        var elapsed: UInt64 = 0
        while controller.isKeyboardRetentionActive && elapsed < 3_000_000_000 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            elapsed += 50_000_000
        }
    }

    @MainActor
    @Test func synchronizedCaretPublishesOnlyToLeafStore() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        var controllerPublishCount = 0
        var leafPublishCount = 0
        let controllerToken = controller.objectWillChange.sink { _ in
            controllerPublishCount += 1
        }
        let leafToken = controller.textSynchronizationStore.objectWillChange.sink { _ in
            leafPublishCount += 1
        }

        controller.synchronizeTextState(
            segmentID: segmentID,
            text: "입력",
            selectedRange: NSRange(location: 2, length: 0)
        )

        #expect(controller.synchronizedTextState?.segmentID == segmentID)
        #expect(controllerPublishCount == 0)
        #expect(leafPublishCount == 1)
        withExtendedLifetime((controllerToken, leafToken)) {}
    }

    @MainActor
    @Test func subtitleEditorTransferPreservesKeyboardUntilTargetFocusArrives() async {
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
        #expect(controller.isKeyboardRetentionActive)

        await Self.waitForKeyboardRetentionRelease(controller)

        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func initialSubtitleEditorEntryArmsFocusAcquisitionLock() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()

        #expect(
            controller.shouldPrepareSubtitleEditorFocusAcquisition(
                currentEditingSegmentID: nil,
                targetSegmentID: targetID,
                hasActiveTargetRegistration: false
            )
        )

        controller.prepareSubtitleEditorTransfer(to: targetID, preserveKeyboard: false)

        #expect(
            !controller.shouldPrepareSubtitleEditorFocusAcquisition(
                currentEditingSegmentID: nil,
                targetSegmentID: targetID,
                hasActiveTargetRegistration: false
            )
        )
        #expect(controller.pendingSubtitleEditorTransferTargetID == targetID)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: targetID))
        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func keyboardLockCanKeepRetentionActiveWithoutTransferState() {
        let controller = EditorTextInputNavigationController()

        controller.keepKeyboardRetentionActive()

        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldRouteSpecialNavigationToTextEditing)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.keyboardRetentionInputSegmentID == nil)
    }

    @MainActor
    @Test func repeatedKeyboardRetentionKeepDoesNotRepublishUnchangedState() {
        let controller = EditorTextInputNavigationController()
        var publishCount = 0
        let token = controller.objectWillChange.sink { _ in
            publishCount += 1
        }

        controller.keepKeyboardRetentionActive()
        controller.keepKeyboardRetentionActive()
        controller.keepKeyboardRetentionActive()

        #expect(controller.isKeyboardRetentionActive)
        #expect(publishCount == 1)
        withExtendedLifetime(token) {}
    }

    @MainActor
    @Test func boundaryJumpViewReplacementCannotMasqueradeAsUserKeyboardDismiss() {
        let controller = EditorTextInputNavigationController()
        let sourceID = UUID()
        let targetID = UUID()

        #expect(controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)

        controller.beginKeyboardNavigationInteraction(from: sourceID)
        #expect(!controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)

        controller.endKeyboardNavigationInteraction()
        #expect(controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)

        controller.prepareSubtitleEditorTransfer(to: targetID, preserveKeyboard: false)
        #expect(!controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)
    }

    /// Real-device log 20260801-235556: the landscape overlay remounted the
    /// same subtitle UITextView after the pencil entry. UIKit asked the old
    /// responder to resign inside the new view's focus claim, and the old
    /// classifier mistook that internal handoff for the keyboard hide key.
    @MainActor
    @Test func sameSegmentTextViewReplacementCannotMasqueradeAsUserKeyboardDismiss() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        #expect(
            controller.shouldBlockKeyboardResignDuringNavigation(
                for: segmentID,
                keepsPersistentSoftwareKeyboardSession: true
            )
        )
        #expect(controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)

        let claimed = controller.performTextViewFocusHandoff(to: segmentID) {
            #expect(controller.textViewFocusHandoffTargetID == segmentID)
            #expect(
                !controller.shouldBlockKeyboardResignDuringNavigation(
                    for: segmentID,
                    keepsPersistentSoftwareKeyboardSession: true
                )
            )
            #expect(!controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)
            #expect(
                controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(
                    for: segmentID
                )
            )
            return true
        }

        #expect(claimed)
        #expect(controller.textViewFocusHandoffTargetID == nil)
        #expect(
            controller.shouldBlockKeyboardResignDuringNavigation(
                for: segmentID,
                keepsPersistentSoftwareKeyboardSession: true
            )
        )
        #expect(controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)
    }

    /// Build 24 device trace 20260804-012914: a retained overlay text view
    /// acquired focus, then UIKit delivered a second resign 1.29 seconds after
    /// the transfer completed. That app-owned remount must not become the
    /// terminal software-keyboard Hide action. The guard is one-shot so the
    /// user's next real Hide request remains immediate.
    @MainActor
    @Test func delayedSameSegmentReplacementResignIsRejectedExactlyOnce() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let outgoingOwnerID = UUID()
        let incomingOwnerID = UUID()
        let outgoingTextView = SubtitleMultilineUITextView()
        let incomingTextView = SubtitleMultilineUITextView()

        controller.syncNavigationTargetForEditingEntry(
            to: segmentID,
            isGap: false,
            mode: .timeline
        )
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: outgoingOwnerID,
                textView: outgoingTextView,
                surface: .editModeOverlay,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        controller.register(
            textView: outgoingTextView,
            mode: .timeline,
            segmentID: segmentID
        )
        controller.prepareSubtitleEditorTransfer(to: segmentID)
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: incomingOwnerID,
                textView: incomingTextView,
                surface: .editModeOverlay,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        controller.register(
            textView: incomingTextView,
            mode: .timeline,
            segmentID: segmentID
        )
        controller.completeSubtitleEditorTransferIfNeeded(
            focusedSegmentID: segmentID
        )

        try? await Task.sleep(nanoseconds: 500_000_000)

        #expect(
            !controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view",
                focusOwnerID: outgoingOwnerID
            )
        )
        #expect(controller.responderReplacementHideShieldSegmentID == nil)
        #expect(
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view",
                focusOwnerID: incomingOwnerID
            )
        )
    }

    @MainActor
    @Test func incomingOwnerHideIsImmediateBeforeOutgoingDelayedResign() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let outgoingOwnerID = UUID()
        let incomingOwnerID = UUID()
        let outgoingTextView = SubtitleMultilineUITextView()
        let incomingTextView = SubtitleMultilineUITextView()

        controller.syncNavigationTargetForEditingEntry(
            to: segmentID,
            isGap: false,
            mode: .timeline
        )
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: outgoingOwnerID,
                textView: outgoingTextView,
                surface: .editModeOverlay,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        controller.register(
            textView: outgoingTextView,
            mode: .timeline,
            segmentID: segmentID
        )
        controller.prepareSubtitleEditorTransfer(to: segmentID)
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: incomingOwnerID,
                textView: incomingTextView,
                surface: .editModeOverlay,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        controller.register(
            textView: incomingTextView,
            mode: .timeline,
            segmentID: segmentID
        )
        controller.completeSubtitleEditorTransferIfNeeded(
            focusedSegmentID: segmentID
        )

        #expect(
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view",
                focusOwnerID: incomingOwnerID
            )
        )
        #expect(
            controller.responderReplacementHideShieldOutgoingOwnerID
                == outgoingOwnerID
        )
    }

    @MainActor
    @Test func retentionResponderResignDuringTransferCannotExitEditing() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.keepKeyboardRetentionActive()
        controller.prepareSubtitleEditorTransfer(to: segmentID)

        #expect(
            !controller.classifySoftwareKeyboardDismissFromResponder(
                source: "keyboard_retention_text_field"
            )
        )
        #expect(!controller.hasClassifiedResponderKeyboardHideIntent)
    }

    @MainActor
    @Test func cancelledShieldReleaseCannotClearARearmedSameSegmentTransfer() async throws {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.keepKeyboardRetentionActive()
        controller.prepareSubtitleEditorTransfer(to: segmentID)
        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)
        controller.prepareSubtitleEditorTransfer(to: segmentID)

        try await Task.sleep(nanoseconds: 10_000_000)

        #expect(controller.focusAcquisitionShieldSegmentID == segmentID)
        #expect(controller.pendingSubtitleEditorTransferTargetID == segmentID)
        #expect(
            !controller.classifySoftwareKeyboardDismissFromResponder(
                source: "keyboard_retention_text_field"
            )
        )
    }

    @MainActor
    @Test func specialNavigationRouteSurvivesTransientMissingEditingIDDuringRetention() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        #expect(!controller.shouldRouteSpecialNavigationToTextEditing)

        controller.beginKeyboardNavigationInteraction(from: segmentID)
        controller.endKeyboardNavigationInteraction()

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == nil)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldRouteSpecialNavigationToTextEditing)

        await Self.waitForKeyboardRetentionRelease(controller)

        #expect(!controller.isKeyboardRetentionActive)
        #expect(!controller.shouldRouteSpecialNavigationToTextEditing)
    }

    @MainActor
    @Test func focusAcquisitionSkipsOnlyRegisteredEditingTargetSegment() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()

        #expect(
            !controller.shouldPrepareSubtitleEditorFocusAcquisition(
                currentEditingSegmentID: currentID,
                targetSegmentID: currentID,
                hasActiveTargetRegistration: true
            )
        )
        #expect(
            controller.shouldPrepareSubtitleEditorFocusAcquisition(
                currentEditingSegmentID: currentID,
                targetSegmentID: currentID,
                hasActiveTargetRegistration: false
            )
        )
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
    @Test func unregisterPreservesStaleSourceWhileFocusAcquisitionTargetsDifferentSegment() {
        let controller = EditorTextInputNavigationController()
        let sourceID = UUID()
        let targetID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(
            textView: textView,
            mode: .timeline,
            segmentID: sourceID
        )
        controller.prepareFastNavigationFocusAcquisition(to: targetID)

        let didRemoveRegistration = controller.unregister(
            textView: textView,
            segmentID: sourceID
        )

        #expect(didRemoveRegistration)
        #expect(controller.activeSegmentID == nil)
        #expect(controller.focusAcquisitionShieldSegmentID == targetID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: targetID))
    }

    @MainActor
    @Test func unregisterPreservesSameSegmentAfterRearmedFastFocusAcquisition() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(
            textView: textView,
            mode: .timeline,
            segmentID: segmentID
        )
        controller.prepareFastNavigationFocusAcquisition(to: segmentID)

        let didRemoveRegistration = controller.unregister(
            textView: textView,
            segmentID: segmentID
        )

        #expect(didRemoveRegistration)
        #expect(controller.activeSegmentID == nil)
        #expect(controller.focusAcquisitionShieldSegmentID == segmentID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
    }

    @MainActor
    @Test func unregisterIgnoresStaleTextViewWhenNewTextViewForSameSegmentIsActive() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let oldTextView = SubtitleMultilineUITextView()
        let newTextView = SubtitleMultilineUITextView()

        controller.register(
            textView: oldTextView,
            mode: .subtitleEditor,
            segmentID: segmentID
        )
        controller.register(
            textView: newTextView,
            mode: .subtitleEditor,
            segmentID: segmentID
        )

        let didEndActiveRegistration = controller.unregister(
            textView: oldTextView,
            segmentID: segmentID
        )

        #expect(!didEndActiveRegistration)
        #expect(controller.activeSegmentID == segmentID)
        #expect(controller.activeMode == .subtitleEditor)
        #expect(controller.hasActiveTextInputRegistration(mode: .subtitleEditor, segmentID: segmentID))
    }

    @MainActor
    @Test func dismantledTextViewClearsOnlyRegistrationWithoutEndingFocusAcquisition() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.prepareSubtitleEditorTransfer(to: segmentID)
        controller.register(
            textView: textView,
            mode: .timeline,
            segmentID: segmentID
        )

        let didRemoveRegistration = controller.unregisterDismantledTextView(
            textView,
            segmentID: segmentID
        )

        #expect(didRemoveRegistration)
        #expect(controller.activeSegmentID == nil)
        #expect(controller.pendingSubtitleEditorTransferTargetID == segmentID)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func dismantledTextViewPreservesStaleSourceWhileFocusAcquisitionTargetsDifferentSegment() {
        let controller = EditorTextInputNavigationController()
        let sourceID = UUID()
        let targetID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(
            textView: textView,
            mode: .timeline,
            segmentID: sourceID
        )
        controller.prepareFastNavigationFocusAcquisition(to: targetID)

        let didRemoveRegistration = controller.unregisterDismantledTextView(
            textView,
            segmentID: sourceID
        )

        #expect(didRemoveRegistration)
        #expect(controller.activeSegmentID == nil)
        #expect(controller.focusAcquisitionShieldSegmentID == targetID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: targetID))
    }

    @MainActor
    @Test func dismantledSourceTextViewHandsFirstResponderToRetentionFieldDuringNavigation() async {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        let retentionField = KeyboardRetentionUITextField(frame: CGRect(x: 0, y: 100, width: 20, height: 20))

        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        rootViewController.view.addSubview(retentionField)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.registerKeyboardRetentionTextField(retentionField)
        controller.register(textView: textView, mode: .timeline, segmentID: currentID)
        textView.becomeFirstResponder()
        controller.beginFastVerticalNavigation(to: targetID, from: currentID)

        let didRemoveRegistration = controller.unregisterDismantledTextView(
            textView,
            segmentID: currentID
        )
        await Task.yield()

        #expect(didRemoveRegistration)
        #expect(controller.isKeyboardRetentionActive)
        #expect(retentionField.isFirstResponder)
    }

    /// KBD928R252 (09-28 device log): an editor remount makes the incoming
    /// retention field register first; the outgoing field's last update then
    /// re-registered itself and was deallocated. A single weak slot went nil,
    /// every claim during the next scrub returned false and the keyboard
    /// dropped until a text view refocused.
    /// EDX929B255 ②: after a Backspace merge the caret lands at the join, not
    /// the document end; a plain request still goes to the end.
    @MainActor
    @Test func pendingFocusCaretHonorsExplicitJoinOffset() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()
        textView.text = "앞 자막 뒤 자막"

        controller.requestDocumentEndCaretOnNextFocus(for: segmentID, utf16Offset: 4)
        #expect(controller.applyPendingDocumentEndCaretIfNeeded(to: textView, segmentID: segmentID))
        #expect(textView.selectedRange == NSRange(location: 4, length: 0))

        controller.requestDocumentEndCaretOnNextFocus(for: segmentID)
        #expect(controller.applyPendingDocumentEndCaretIfNeeded(to: textView, segmentID: segmentID))
        #expect(textView.selectedRange.location == ("앞 자막 뒤 자막" as NSString).length)
    }

    @MainActor
    @Test func outgoingRetentionFieldUpdateAfterRemountDoesNotStrandRegistration() {
        let controller = EditorTextInputNavigationController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        let incomingField = KeyboardRetentionUITextField(
            frame: CGRect(x: 0, y: 100, width: 20, height: 20)
        )
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(incomingField)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.registerKeyboardRetentionTextField(incomingField)
        do {
            // The outgoing field (never in this window) updates last and is
            // then released by SwiftUI's dismantle.
            let outgoingField = KeyboardRetentionUITextField(frame: .zero)
            controller.registerKeyboardRetentionTextField(outgoingField)
        }

        #expect(controller.keyboardRetentionTextFieldIsWindowAttachedForDiagnostics)
        #expect(controller.prewarmSoftwareKeyboardForEditingEntry(to: UUID()))
        #expect(incomingField.isFirstResponder)
    }

    @MainActor
    @Test func pencilEntryPrewarmsKeyboardOnStableRetentionResponder() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        let retentionField = KeyboardRetentionUITextField(
            frame: CGRect(x: 0, y: 100, width: 20, height: 20)
        )
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(retentionField)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.registerKeyboardRetentionTextField(retentionField)

        #expect(controller.prewarmSoftwareKeyboardForEditingEntry(to: targetID))
        #expect(controller.subtitleTextInputFocusTargetID == targetID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(retentionField.isFirstResponder)
    }

    /// An arm whose release never arrives (a throttled boundary jump, an aborted
    /// deferred focus) must stop holding the keyboard on its own. `maximumAge: 0`
    /// proves expiry deterministically instead of sleeping, the way
    /// `boundaryJumpShieldIsShortAndClearsOnExplicitHide` pins its twin.
    @MainActor
    @Test func strandedKeyboardNavigationInteractionLatchExpiresOnItsOwn() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginKeyboardNavigationInteraction(from: segmentID)

        #expect(controller.activeKeyboardNavigationInteractionSourceID() == segmentID)
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))

        // Aged out: the raw field survives for diagnostics, the keyboard hold does not.
        #expect(controller.keyboardNavigationInteractionSourceID == segmentID)
        #expect(controller.activeKeyboardNavigationInteractionSourceID(maximumAge: 0) == nil)
    }

    /// The blocker the shared setter exists for: `beginFastVerticalNavigation`
    /// used to assign the latch directly with no stamp, which under a max-age
    /// gated on `beginKeyboardNavigationInteraction`'s clock would make its latch
    /// born-expired and silently drop the <</>> timeline shield.
    @MainActor
    @Test func fastVerticalNavigationLatchIsStampedAndNotBornExpired() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.beginFastVerticalNavigation(to: targetID, from: currentID)

        #expect(controller.keyboardNavigationInteractionArmedUptime > 0)
        #expect(controller.activeKeyboardNavigationInteractionSourceID() == targetID)
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: targetID))
        // The source row's hold is the resign shield, which the max-age never touches.
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: currentID))
    }

    @MainActor
    @Test func endingKeyboardNavigationInteractionReleasesRetentionWithoutPendingTransfer() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginKeyboardNavigationInteraction(from: segmentID)

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == segmentID)
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)

        controller.endKeyboardNavigationInteraction()

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == nil)
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)

        await Self.waitForKeyboardRetentionRelease(controller)

        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func cancelledRetentionReleaseCannotFireAfterRetentionIsRearmed() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginKeyboardNavigationInteraction(from: segmentID)
        controller.endKeyboardNavigationInteraction()
        controller.keepKeyboardRetentionActive()

        try? await Task.sleep(nanoseconds: Self.retentionReleaseWaitNanoseconds)

        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func endingKeyboardNavigationInteractionCanPreserveRetentionForKeyboardLock() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginKeyboardNavigationInteraction(from: segmentID)
        controller.endKeyboardNavigationInteraction(preserveRetention: true)

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == nil)
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)

        try? await Task.sleep(nanoseconds: Self.retentionReleaseWaitNanoseconds)

        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func preservingKeyboardLockKeepsSourceResignShieldDuringFastFocusAcquisition() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.register(textView: SubtitleMultilineUITextView(), mode: .timeline, segmentID: currentID)
        controller.beginFastVerticalNavigation(to: targetID, from: currentID)
        controller.endKeyboardNavigationInteraction(preserveRetention: true)

        #expect(controller.shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: currentID))
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: currentID))
        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func keyboardRetentionDoesNotStealFirstResponderFromFocusedTextInput() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        let retentionField = KeyboardRetentionUITextField(frame: CGRect(x: 0, y: 100, width: 20, height: 20))

        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        rootViewController.view.addSubview(retentionField)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.registerKeyboardRetentionTextField(retentionField)
        controller.register(textView: textView, mode: .timeline, segmentID: segmentID)
        textView.becomeFirstResponder()

        #expect(textView.isFirstResponder)

        controller.beginKeyboardNavigationInteraction(from: segmentID)
        await Task.yield()

        #expect(controller.isKeyboardRetentionActive)
        #expect(textView.isFirstResponder)
        #expect(!retentionField.isFirstResponder)
    }

    @MainActor
    @Test func endingKeyboardNavigationInteractionKeepsRetentionWhileTransferIsPending() async {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.beginKeyboardNavigationInteraction(from: currentID)
        controller.prepareSubtitleEditorTransfer(to: targetID)
        controller.endKeyboardNavigationInteraction()

        #expect(controller.pendingSubtitleEditorTransferTargetID == targetID)
        #expect(controller.isKeyboardRetentionActive)

        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: targetID)

        #expect(controller.isKeyboardRetentionActive)

        await Self.waitForKeyboardRetentionRelease(controller)

        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func focusAcquisitionShieldSurvivesImmediateBlurAfterTransferCompletion() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.prepareSubtitleEditorTransfer(to: segmentID)
        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)

        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))

        try? await Task.sleep(
            nanoseconds: EditorTextInputNavigationController.focusAcquisitionShieldReleaseDelayNanoseconds / 2
        )

        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))

        try? await Task.sleep(nanoseconds: Self.focusAcquisitionReleaseWaitNanoseconds)

        #expect(!controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
    }

    @MainActor
    @Test func focusAcquisitionTransitionStatePreventsPrematureControllerClear() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.prepareSubtitleEditorTransfer(to: segmentID, preserveKeyboard: false)
        #expect(controller.shouldPreserveFocusTransitionState)

        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)
        #expect(controller.shouldPreserveFocusTransitionState)

        try? await Task.sleep(nanoseconds: Self.focusAcquisitionReleaseWaitNanoseconds)

        #expect(!controller.shouldPreserveFocusTransitionState)
    }

    @MainActor
    @Test func unregisterDuringFocusAcquisitionGraceKeepsShieldAlive() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(
            textView: textView,
            mode: .subtitleEditor,
            segmentID: segmentID
        )
        controller.prepareSubtitleEditorTransfer(to: segmentID)
        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)

        controller.unregister(
            textView: textView,
            segmentID: segmentID
        )

        #expect(controller.activeSegmentID == nil)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func cursorEdgeAttemptKeepsNavigationResignShieldUntilTouchEnds() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()
        textView.text = "Edge"
        textView.selectedRange = NSRange(location: 0, length: 0)

        controller.register(
            textView: textView,
            mode: .subtitleEditor,
            segmentID: segmentID
        )
        controller.beginKeyboardNavigationInteraction(from: segmentID)

        #expect(!controller.moveCursorLeft())
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)

        controller.endKeyboardNavigationInteraction()

        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func pendingTransferTargetBecomesImmediateKeyboardNavigationCurrentSegment() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.beginKeyboardNavigationInteraction(from: currentID)
        controller.prepareSubtitleEditorTransfer(to: targetID)

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: currentID) == targetID)
    }

    @MainActor
    @Test func fastVerticalNavigationUsesTargetWithoutPendingTransfer() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()

        controller.beginFastVerticalNavigation(to: targetID)

        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == targetID)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: targetID))
        #expect(controller.isFastNavigationFocusTarget(targetID))
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldRouteSpecialNavigationToTextEditing)
    }

    @MainActor
    @Test func fastNavigationFocusAcquisitionReplacesPendingTransfer() {
        let controller = EditorTextInputNavigationController()
        let firstTargetID = UUID()
        let finalTargetID = UUID()

        controller.prepareSubtitleEditorTransfer(to: firstTargetID)
        controller.prepareFastNavigationFocusAcquisition(to: finalTargetID)

        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: finalTargetID))
        #expect(controller.isFastNavigationFocusTarget(finalTargetID))
    }

    @MainActor
    @Test func preservingTransferMarksTargetAsRecentKeyboardTouch() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()

        controller.prepareSubtitleEditorTransfer(to: targetID, preserveKeyboard: true)

        #expect(controller.hadRecentKeyboardPreservingTouch(for: targetID))
    }

    @MainActor
    @Test func fastNavigationFocusAcquisitionMarksTargetAsRecentKeyboardTouch() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()

        controller.prepareFastNavigationFocusAcquisition(to: targetID)

        #expect(controller.hadRecentKeyboardPreservingTouch(for: targetID))
    }

    @MainActor
    @Test func boundaryDragSuppressesFastFocusRearmWhileKeepingKeyboardRetention() {
        let controller = EditorTextInputNavigationController()
        let dragSegmentID = UUID()
        let rearmTargetID = UUID()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: dragSegmentID,
            edge: "start",
            behavior: "singleEdge"
        )

        controller.prepareFastNavigationFocusAcquisition(to: rearmTargetID)

        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(controller.boundaryDragKeyboardPreservationSegmentID == dragSegmentID)
        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(!controller.hasPendingSubtitleEditorFocusAcquisition)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.hadRecentKeyboardPreservingTouch(for: rearmTargetID))
    }

    @MainActor
    @Test func boundaryDragActiveSkipsNormalTimelineNavigationRelease() {
        let controller = EditorTextInputNavigationController()
        let dragSegmentID = UUID()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: dragSegmentID,
            edge: "end",
            behavior: "singleEdge"
        )

        let didRelease = controller.releaseTransientStateForNormalTimelineNavigation(
            reason: "timeline_user_navigation_started"
        )

        #expect(!didRelease)
        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(controller.boundaryDragKeyboardPreservationSegmentID == dragSegmentID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)
    }

    @MainActor
    @Test func boundaryDragKeyboardPreservationBlocksHideFinalizationUntilRelease() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segmentID,
            edge: "start",
            behavior: "singleEdge"
        )

        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(controller.boundaryDragKeyboardPreservationSegmentID == segmentID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)
        #expect(controller.shouldRouteSpecialNavigationToTextEditing)
        #expect(controller.hadRecentKeyboardPreservingTouch(for: segmentID))

        controller.endBoundaryDragKeyboardPreservation(segmentID: segmentID)

        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)

        var elapsed1: UInt64 = 0
        while controller.isBoundaryDragKeyboardPreservationActive && elapsed1 < 2_000_000_000 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            elapsed1 += 50_000_000
        }

        #expect(!controller.isBoundaryDragKeyboardPreservationActive)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
    }

    @MainActor
    @Test func staleBoundaryDragReleaseDoesNotClearNewSameSegmentDrag() async {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segmentID,
            edge: "start",
            behavior: "singleEdge"
        )
        controller.endBoundaryDragKeyboardPreservation(segmentID: segmentID)

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segmentID,
            edge: "end",
            behavior: "singleEdge"
        )

        try? await Task.sleep(nanoseconds: Self.boundaryDragReleaseWaitNanoseconds)

        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(controller.boundaryDragKeyboardPreservationSegmentID == segmentID)
        #expect(controller.boundaryDragKeyboardPreservationEdge == "end")
        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)

        controller.endBoundaryDragKeyboardPreservation(segmentID: segmentID)
        var elapsed2: UInt64 = 0
        while controller.isBoundaryDragKeyboardPreservationActive && elapsed2 < 2_000_000_000 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            elapsed2 += 50_000_000
        }

        #expect(!controller.isBoundaryDragKeyboardPreservationActive)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
    }

    @MainActor
    @Test func explicitKeyboardHideClearsBoundaryDragPreservation() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segmentID,
            edge: "end",
            behavior: "pairedBoundary"
        )

        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)

        controller.beginExplicitKeyboardHideRequest(for: segmentID)

        #expect(controller.hasPendingExplicitKeyboardHide)
        #expect(!controller.isBoundaryDragKeyboardPreservationActive)
        #expect(!controller.isKeyboardRetentionActive)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
    }

    @MainActor
    @Test func pendingTransferCancelsDeferredRetentionRelease() async {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.beginKeyboardNavigationInteraction(from: currentID)
        controller.endKeyboardNavigationInteraction()
        controller.prepareSubtitleEditorTransfer(to: targetID)

        try? await Task.sleep(nanoseconds: Self.retentionReleaseWaitNanoseconds)

        #expect(controller.pendingSubtitleEditorTransferTargetID == targetID)
        #expect(controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func clearResetsPendingTransferAndKeyboardNavigationInteraction() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()

        controller.beginKeyboardNavigationInteraction(from: currentID)
        controller.prepareSubtitleEditorTransfer(to: targetID)

        controller.clear()

        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == nil)
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: currentID))
        #expect(!controller.isKeyboardRetentionActive)
        #expect(!controller.shouldRouteSpecialNavigationToTextEditing)
    }

    @MainActor
    @Test func normalTimelineNavigationReleaseClearsTransientEditingStateImmediately() {
        let controller = EditorTextInputNavigationController()
        let currentID = UUID()
        let targetID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(textView: textView, mode: .timeline, segmentID: currentID)
        controller.beginKeyboardNavigationInteraction(from: currentID)
        controller.prepareSubtitleEditorTransfer(to: targetID)

        #expect(controller.hasAnyActiveTextInputRegistration)
        #expect(controller.pendingSubtitleEditorTransferTargetID == targetID)
        #expect(controller.hasPendingSubtitleEditorFocusAcquisition)
        #expect(controller.isKeyboardRetentionActive)
        #expect(controller.shouldRouteSpecialNavigationToTextEditing)

        #expect(
            controller.releaseTransientStateForNormalTimelineNavigation(
                reason: "test_normal_timeline_navigation"
            )
        )

        #expect(!controller.hasAnyActiveTextInputRegistration)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.keyboardRetentionInputSegmentID == nil)
        #expect(!controller.hasPendingSubtitleEditorFocusAcquisition)
        #expect(!controller.isKeyboardRetentionActive)
        #expect(!controller.shouldRouteSpecialNavigationToTextEditing)
        #expect(
            !controller.releaseTransientStateForNormalTimelineNavigation(
                reason: "test_normal_timeline_navigation_noop"
            )
        )
    }

    @MainActor
    @Test func gapKeyboardRetentionInputKeepsKeyboardAliveUntilRealTextFocusStarts() async {
        let controller = EditorTextInputNavigationController()
        let gapID = UUID()

        controller.armKeyboardRetentionInput(for: gapID)
        controller.endKeyboardNavigationInteraction()

        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: nil) == gapID)
        #expect(controller.isKeyboardRetentionActive)

        try? await Task.sleep(nanoseconds: Self.retentionReleaseWaitNanoseconds)

        #expect(controller.isKeyboardRetentionActive)

        controller.prepareSubtitleEditorTransfer(to: gapID)
        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: gapID)

        await Self.waitForKeyboardRetentionRelease(controller)

        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func keyboardRetentionInputRoutesTypedTextToArmedGapSegment() {
        let controller = EditorTextInputNavigationController()
        let gapID = UUID()
        var capturedSegmentID: UUID?
        var capturedText = ""

        controller.onKeyboardRetentionTextInput = { segmentID, text in
            capturedSegmentID = segmentID
            capturedText = text
        }

        controller.armKeyboardRetentionInput(for: gapID)
        controller.handleKeyboardRetentionTextInput("가")

        #expect(capturedSegmentID == gapID)
        #expect(capturedText == "가")

        controller.prepareSubtitleEditorTransfer(to: gapID)

        #expect(controller.keyboardRetentionInputSegmentID == nil)
        #expect(controller.pendingSubtitleEditorTransferTargetID == gapID)
    }

    @MainActor
    @Test func explicitKeyboardHideIntentSuppressesFastRefocusUntilConsumed() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.prepareFastNavigationFocusAcquisition(to: segmentID)

        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
        #expect(controller.isKeyboardRetentionActive)

        controller.beginExplicitKeyboardHideRequest(for: segmentID)

        #expect(controller.hasPendingExplicitKeyboardHide)
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: segmentID))
        #expect(!controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
        #expect(!controller.isKeyboardRetentionActive)

        controller.prepareFastNavigationFocusAcquisition(to: segmentID)

        #expect(!controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
        #expect(!controller.isKeyboardRetentionActive)
        #expect(controller.consumeExplicitKeyboardHideIfReady(focusedSegmentID: segmentID))
        #expect(!controller.hasPendingExplicitKeyboardHide)
        #expect(controller.isExplicitKeyboardHideLatched)
        #expect(!controller.shouldRouteSpecialNavigationToTextEditing)

        controller.beginKeyboardNavigationInteraction(from: segmentID)
        #expect(controller.keyboardNavigationInteractionSourceID == nil)

        controller.prepareFastNavigationFocusAcquisition(to: segmentID)
        #expect(!controller.hasPendingSubtitleEditorFocusAcquisition)
        #expect(!controller.isKeyboardRetentionActive)

        controller.beginFastVerticalNavigation(to: UUID(), from: segmentID)
        #expect(controller.keyboardNavigationInteractionSourceID == nil)

        controller.clear(
            preservingExplicitKeyboardHide: controller.isExplicitKeyboardHideSuppressionActive
        )
        #expect(controller.isExplicitKeyboardHideLatched)

        controller.resumeTextEditingAfterExplicitKeyboardHide()
        #expect(!controller.isExplicitKeyboardHideLatched)
    }

    @MainActor
    @Test func explicitKeyboardHideIntentCancelsPendingTransferAndSuppressesRefocus() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()

        controller.prepareSubtitleEditorTransfer(to: targetID)

        controller.beginExplicitKeyboardHideRequest(for: targetID)

        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.keyboardRetentionInputSegmentID == nil)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: targetID))
    }

    @MainActor
    @Test func explicitKeyboardHideClearsNavigationInteractionAndRecentPreservingTouch() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()

        controller.beginFastVerticalNavigation(to: targetID)
        controller.prepareFastNavigationFocusAcquisition(to: targetID)

        #expect(controller.keyboardNavigationInteractionSourceID == targetID)
        #expect(controller.shouldBlockKeyboardResignDuringNavigation(for: targetID))
        #expect(controller.hadRecentKeyboardPreservingTouch(for: targetID))

        controller.beginExplicitKeyboardHideRequest(for: targetID)

        #expect(controller.keyboardNavigationInteractionSourceID == nil)
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: targetID))
        #expect(!controller.hadRecentKeyboardPreservingTouch(for: targetID))
        #expect(!controller.isKeyboardRetentionActive)
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: targetID))
    }

    @MainActor
    @Test func lifecycleCallbackCleanupStopsStaleRetentionInputInvocations() {
        let controller = EditorTextInputNavigationController()
        let gapID = UUID()
        var retainedInputs: [(UUID, String)] = []

        controller.onKeyboardRetentionTextInput = { segmentID, text in
            retainedInputs.append((segmentID, text))
        }

        controller.armKeyboardRetentionInput(for: gapID)
        controller.clearLifecycleCallbacks()

        controller.handleKeyboardRetentionTextInput("가")

        #expect(retainedInputs.isEmpty)
    }

    @MainActor
    @Test func softwareKeyboardDismissResponderCallbackRoutesAndClears() {
        let controller = EditorTextInputNavigationController()
        var receivedSources: [String] = []
        controller.onSoftwareKeyboardDismissRequested = { token in
            receivedSources.append(token.source)
        }

        #expect(
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "test"
            )
        )
        controller.requestSoftwareKeyboardDismissFromResponder(source: "test")
        #expect(receivedSources == ["test"])
        #expect(!controller.hasClassifiedResponderKeyboardHideIntent)

        controller.clearLifecycleCallbacks()
        controller.requestSoftwareKeyboardDismissFromResponder(source: "stale")
        #expect(receivedSources == ["test"])
    }

    @MainActor
    @Test func classifiedResponderHideSurvivesRemountBeforeQueuedCallback() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let outgoing = SubtitleMultilineUITextView()
        let incoming = SubtitleMultilineUITextView()
        var receivedSources: [String] = []
        controller.onSoftwareKeyboardDismissRequested = { token in
            receivedSources.append(token.source)
        }
        controller.register(
            textView: outgoing,
            mode: .timeline,
            segmentID: segmentID
        )

        // This is the synchronous responder boundary. Once admitted, the Hide
        // intent belongs to the user even if SwiftUI replaces the registered
        // text view before the queued callback gets its main-actor turn.
        #expect(
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view"
            )
        )
        #expect(controller.hasClassifiedResponderKeyboardHideIntent)

        controller.prepareSubtitleEditorTransfer(to: segmentID)
        controller.register(
            textView: incoming,
            mode: .timeline,
            segmentID: segmentID
        )
        #expect(!controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)

        controller.requestSoftwareKeyboardDismissFromResponder(
            source: "subtitle_text_view"
        )

        #expect(receivedSources == ["subtitle_text_view"])
        #expect(!controller.hasClassifiedResponderKeyboardHideIntent)
    }

    @MainActor
    @Test func internalTextViewHandoffIsRejectedBeforeCallbackCanQueue() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        var receivedSources: [String] = []
        controller.onSoftwareKeyboardDismissRequested = { token in
            receivedSources.append(token.source)
        }

        let classified = controller.performTextViewFocusHandoff(to: segmentID) {
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view"
            )
        }

        #expect(!classified)
        #expect(!controller.hasClassifiedResponderKeyboardHideIntent)
        // The view queues this callback only when classification returns true.
        // A defensive unclassified delivery is still a no-op.
        controller.requestSoftwareKeyboardDismissFromResponder(
            source: "subtitle_text_view"
        )
        #expect(receivedSources.isEmpty)
    }

    /// Device log 2026-08-02 14:13 showed the inline timeline field reacquiring
    /// first responder after the landscape overlay field had already focused.
    /// Its later blocked resign was then misclassified as the keyboard Hide key
    /// and terminated edit mode. The overlay must permanently outrank the stale
    /// inline candidate for that edit target, including Hide classification.
    @MainActor
    @Test func landscapeOverlayOwnsFocusAndRejectsStaleTimelineHide() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let timelineOwnerID = UUID()
        let overlayOwnerID = UUID()
        let timelineView = SubtitleMultilineUITextView()
        let overlayView = SubtitleMultilineUITextView()

        controller.syncNavigationTargetForEditingEntry(
            to: segmentID,
            isGap: false,
            mode: .timeline
        )
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: timelineOwnerID,
                textView: timelineView,
                surface: .timelineBlock,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: overlayOwnerID,
                textView: overlayView,
                surface: .editModeOverlay,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        #expect(
            !controller.claimSubtitleTextInputFocusOwner(
                id: timelineOwnerID,
                textView: timelineView,
                surface: .timelineBlock,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        #expect(
            !controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view",
                focusOwnerID: timelineOwnerID
            )
        )
        #expect(!controller.hasClassifiedResponderKeyboardHideIntent)
        #expect(
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "subtitle_text_view",
                focusOwnerID: overlayOwnerID
            )
        )
        #expect(controller.hasClassifiedResponderKeyboardHideIntent)
    }

    @MainActor
    @Test func staleSubtitleRowCannotCompeteWithCurrentEditTarget() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()
        let staleID = UUID()

        controller.syncNavigationTargetForEditingEntry(
            to: targetID,
            isGap: false
        )

        #expect(
            !controller.claimSubtitleTextInputFocusOwner(
                id: UUID(),
                textView: SubtitleMultilineUITextView(),
                surface: .subtitleEditor,
                mode: .subtitleEditor,
                segmentID: staleID
            )
        )
        #expect(controller.authoritativeTextInputFocusOwnerID == nil)
    }

    /// A pencil entry into the timeline publishes the requested responder
    /// surface before UIKit mounts the replacement views.  A subtitle-editor
    /// row for the same segment may still be present during that transaction,
    /// but it must not steal the cursor or make the user drag once to enter.
    @MainActor
    @Test func timelineEntryRejectsSameSegmentSubtitleEditorFocusOwner() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let staleSubtitleEditorOwnerID = UUID()
        let timelineOwnerID = UUID()

        // Simulate the layout branch that was mounted before the pencil entry.
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: staleSubtitleEditorOwnerID,
                textView: SubtitleMultilineUITextView(),
                surface: .subtitleEditor,
                mode: .subtitleEditor,
                segmentID: segmentID
            )
        )

        controller.syncNavigationTargetForEditingEntry(
            to: segmentID,
            isGap: false,
            mode: .timeline
        )

        #expect(controller.authoritativeTextInputFocusOwnerID == nil)
        #expect(
            !controller.claimSubtitleTextInputFocusOwner(
                id: staleSubtitleEditorOwnerID,
                textView: SubtitleMultilineUITextView(),
                surface: .subtitleEditor,
                mode: .subtitleEditor,
                segmentID: segmentID
            )
        )
        #expect(
            controller.claimSubtitleTextInputFocusOwner(
                id: timelineOwnerID,
                textView: SubtitleMultilineUITextView(),
                surface: .timelineBlock,
                mode: .timeline,
                segmentID: segmentID
            )
        )
        #expect(controller.authoritativeTextInputFocusOwnerID == timelineOwnerID)
    }

    /// Sync's contract after the swallowed-hide-press fix: it clears stale
    /// transfer state and resolves the entry through the CALLER'S FALLBACK —
    /// every production caller passes one rooted in selectedSubtitleID /
    /// editingTimelineSubtitleID / editingSubtitleEditorID, and
    /// `beginSubtitleTextEditingCommon` sets that selection in the same call.
    /// It must NOT arm an interaction latch: sync is not a touch and has no
    /// paired release, so the latch it used to arm could only be cleared by an
    /// unrelated second touch.
    @MainActor
    @Test func editingEntrySyncClearsStaleTransferStateWithoutArmingInteractionLatch() {
        let controller = EditorTextInputNavigationController()
        let staleTransferID = UUID()
        let selectedEntryID = UUID()

        controller.prepareSubtitleEditorTransfer(to: staleTransferID)

        controller.syncNavigationTargetForEditingEntry(to: selectedEntryID, isGap: false)

        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.keyboardRetentionInputSegmentID == nil)
        #expect(controller.keyboardNavigationCurrentSegmentID(fallback: selectedEntryID) == selectedEntryID)

        #expect(controller.keyboardNavigationInteractionSourceID == nil)
        #expect(!controller.isKeyboardNavigationInteractionActive)
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: selectedEntryID))
    }

    /// The half of the old sync arm that WAS legitimate: a same-segment editing
    /// re-entry must keep the keyboard alive when SwiftUI replaces the row's
    /// UITextView. That is now carried by the recent-preserving-touch stamp,
    /// which feeds the unregister preservation ladder but not the resign block.
    @MainActor
    @Test func editingEntrySyncPreservesKeyboardAcrossSameSegmentTextViewReplacement() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()

        controller.register(textView: textView, mode: .subtitleEditor, segmentID: segmentID)
        controller.syncNavigationTargetForEditingEntry(to: segmentID, isGap: false)

        #expect(controller.hadRecentKeyboardPreservingTouch(for: segmentID))

        // SwiftUI replaces the row's text view mid-edit: the recent-preserving-touch
        // rung of the unregister ladder must catch it and keep the keyboard.
        #expect(controller.unregister(textView: textView, segmentID: segmentID))

        #expect(controller.isKeyboardRetentionActive)
        // ...without ever re-arming the resign block that swallowed the hide press.
        #expect(!controller.shouldBlockKeyboardResignDuringNavigation(for: segmentID))
    }

    @MainActor
    @Test func playbackRetentionHoldHandsResponderBackToEditingTextView() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 240, height: 80)
        )
        let retentionField = KeyboardRetentionUITextField(
            frame: CGRect(x: 0, y: 100, width: 20, height: 20)
        )

        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        rootViewController.view.addSubview(retentionField)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.registerKeyboardRetentionTextField(retentionField)
        controller.register(textView: textView, mode: .subtitleEditor, segmentID: segmentID)
        #expect(textView.becomeFirstResponder())

        #expect(controller.beginEditExitKeyboardRetentionHold())
        #expect(controller.isEditExitKeyboardRetentionHoldActive)
        #expect(retentionField.isFirstResponder)
        #expect(!textView.isFirstResponder)

        controller.prepareFastNavigationFocusAcquisition(to: segmentID)

        #expect(!controller.isEditExitKeyboardRetentionHoldActive)
        #expect(controller.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID))
        #expect(textView.becomeFirstResponder())
        #expect(textView.isFirstResponder)
        #expect(!retentionField.isFirstResponder)
    }

    @MainActor
    @Test func requestedDocumentEndCaretAppliesOnceWhenTargetFocuses() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()
        let otherID = UUID()
        let textView = SubtitleMultilineUITextView()
        textView.text = "감사합니다"
        textView.selectedRange = NSRange(location: 0, length: 0)

        controller.requestDocumentEndCaretOnNextFocus(for: targetID)

        #expect(
            !controller.applyPendingDocumentEndCaretIfNeeded(
                to: textView,
                segmentID: otherID
            )
        )
        #expect(controller.pendingDocumentEndFocusSegmentID == targetID)
        #expect(textView.selectedRange.location == 0)

        #expect(
            controller.applyPendingDocumentEndCaretIfNeeded(
                to: textView,
                segmentID: targetID
            )
        )
        #expect(controller.pendingDocumentEndFocusSegmentID == nil)
        #expect(textView.selectedRange == NSRange(location: textView.text.utf16.count, length: 0))

        #expect(
            !controller.applyPendingDocumentEndCaretIfNeeded(
                to: textView,
                segmentID: targetID
            )
        )
    }

    @MainActor
    @Test func emptyTextDefersRequestedDocumentEndCaretUntilTextLoads() {
        let controller = EditorTextInputNavigationController()
        let targetID = UUID()
        let textView = SubtitleMultilineUITextView()
        textView.text = ""
        textView.selectedRange = NSRange(location: 0, length: 0)

        controller.requestDocumentEndCaretOnNextFocus(for: targetID)

        #expect(
            !controller.applyPendingDocumentEndCaretIfNeeded(
                to: textView,
                segmentID: targetID
            )
        )
        #expect(controller.pendingDocumentEndFocusSegmentID == targetID)

        textView.text = "재생 후 커서는 문서 끝"

        #expect(
            controller.applyPendingDocumentEndCaretIfNeeded(
                to: textView,
                segmentID: targetID
            )
        )
        #expect(controller.pendingDocumentEndFocusSegmentID == nil)
        #expect(textView.selectedRange == NSRange(location: textView.text.utf16.count, length: 0))
    }

    @MainActor
    @Test func loneFocusShieldOnRetentionResponderDoesNotBlockExplicitKeyboardHide() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        let retentionField = KeyboardRetentionUITextField(
            frame: CGRect(x: 0, y: 100, width: 20, height: 20)
        )

        window.rootViewController = rootViewController
        rootViewController.view.addSubview(retentionField)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.registerKeyboardRetentionTextField(retentionField)
        controller.prepareFastNavigationFocusAcquisition(to: segmentID)

        #expect(retentionField.isFirstResponder)
        #expect(controller.focusAcquisitionShieldSegmentID == segmentID)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)

        controller.prepareSubtitleEditorTransfer(to: UUID())

        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)
    }
}
