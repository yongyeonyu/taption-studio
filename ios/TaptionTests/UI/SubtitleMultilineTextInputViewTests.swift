import Testing
import UIKit
import SwiftUI
@testable import Taption

struct SubtitleMultilineTextInputViewTests {
    @Test func hardwareReturnCommitsWithoutEndingEditing() {
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter
            ) == .commitAndPreserveEditing
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter,
                modifierFlags: [.shift]
            ) == .commitAndInsertSoftBreak
        )
    }

    @Test func displayLinesClampToMaxRowsAndMergeOverflowIntoLastRow() {
        let inputLines = (1...21).map { "line\($0)" }
        let text = inputLines.joined(separator: "\n")
        let lines = SubtitleMultilineTextPolicy.displayLines(for: text)

        #expect(lines.count == 20)
        #expect(lines[0] == "line1")
        #expect(lines[18] == "line19")
        #expect(lines[19] == "line20 line21")
    }

    @Test func displayLinesCanResolveThreeRowsForSubtitleEditorDisplay() {
        let lines = SubtitleMultilineTextPolicy.displayLines(
            for: "first\nsecond\nthird\nfourth",
            maxLines: 3
        )

        #expect(lines.count == 3)
        #expect(lines[0] == "first")
        #expect(lines[1] == "second")
        #expect(lines[2] == "third fourth")
    }

    @Test func displayLinesKeepSingleLineUnchanged() {
        let lines = SubtitleMultilineTextPolicy.displayLines(for: "single line")

        #expect(lines == ["single line"])
    }

    @MainActor
    @Test func inlineEditorCentersSingleLineTextWithinEditRow() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        textView.font = .systemFont(ofSize: 16, weight: .regular)
        textView.text = "Centered text"

        textView.layoutIfNeeded()

        #expect(textView.textContainerInset.top > 0)
        #expect(abs(textView.textContainerInset.top - textView.textContainerInset.bottom) <= 1)
    }

    @MainActor
    @Test func editViewDrawsManualLineBreakMarkersWithoutMutatingText() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 100)
        )
        textView.font = .systemFont(ofSize: 16, weight: .regular)
        textView.text = "첫째 줄\n둘째 줄\n셋째 줄"
        textView.layoutIfNeeded()

        textView.suppressesSoftwareKeyboard = false
        let softwareKeyboardMarkerRects = textView.explicitLineBreakMarkerRects()
        textView.suppressesSoftwareKeyboard = true
        let externalKeyboardMarkerRects = textView.explicitLineBreakMarkerRects()

        #expect(softwareKeyboardMarkerRects.count == 2)
        #expect(externalKeyboardMarkerRects == softwareKeyboardMarkerRects)
        #expect(textView.text == "첫째 줄\n둘째 줄\n셋째 줄")
        #expect(
            softwareKeyboardMarkerRects.allSatisfy {
                $0.origin.x.isFinite
                    && $0.origin.y.isFinite
                    && $0.size.width.isFinite
                    && $0.size.height.isFinite
                    && !$0.isEmpty
            }
        )
    }

    @MainActor
    @Test func cursorNavigationMovesAndCollapsesSelection() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        textView.text = "Cursor"
        textView.selectedRange = NSRange(location: 3, length: 2)

        #expect(textView.moveCursorLeft())
        #expect(textView.selectedRange == NSRange(location: 3, length: 0))

        #expect(textView.moveCursorRight())
        #expect(textView.selectedRange == NSRange(location: 4, length: 0))
    }

    @MainActor
    @Test func cursorNavigationAtTextEdgesDoesNotChangeSelection() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        textView.text = "Cursor"

        textView.selectedRange = NSRange(location: 0, length: 0)
        #expect(!textView.moveCursorLeft())
        #expect(textView.selectedRange == NSRange(location: 0, length: 0))

        textView.selectedRange = NSRange(location: 6, length: 0)
        #expect(!textView.moveCursorRight())
        #expect(textView.selectedRange == NSRange(location: 6, length: 0))
    }

    @MainActor
    @Test func documentBoundaryHelpersRemainAvailableForShiftSelectionPolicy() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 80))
        textView.text = "가나다\n라마바"
        textView.selectedRange = NSRange(location: 3, length: 1)

        #expect(textView.moveCursorToDocumentStart())
        #expect(textView.selectedRange == NSRange(location: 0, length: 0))
        #expect(textView.moveCursorToDocumentEnd())
        #expect(textView.selectedRange == NSRange(location: (textView.text as NSString).length, length: 0))
    }

    @Test func shiftArrowSelectionPolicyAcceptsOnlyShiftInsideTextEditing() {
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardLeftArrow,
                modifierFlags: [.shift]
            ) == .characterBackward
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardRightArrow,
                modifierFlags: [.shift]
            ) == .characterForward
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardUpArrow,
                modifierFlags: [.shift]
            ) == .documentStart
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardDownArrow,
                modifierFlags: [.shift]
            ) == .documentEnd
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardLeftArrow,
                modifierFlags: []
            ) == nil
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardLeftArrow,
                modifierFlags: [.shift, .alternate]
            ) == nil
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardLeftArrow,
                modifierFlags: [.shift, .command]
            ) == nil
        )
    }

    @MainActor
    @Test func shiftLeftAndRightExtendShrinkAndCrossTheOriginalCaret() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 80)
        )
        textView.text = "abcdef"
        textView.selectedRange = NSRange(location: 3, length: 0)

        textView.handleShiftLeftSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 2, length: 1))
        textView.handleShiftLeftSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 1, length: 2))
        textView.handleShiftRightSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 2, length: 1))
        textView.handleShiftRightSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 3, length: 0))
        textView.handleShiftRightSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 3, length: 1))
    }

    @MainActor
    @Test func shiftUpAndDownSelectToDocumentBoundaries() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 80)
        )
        textView.text = "가나다\n라마바"
        let textLength = (textView.text as NSString).length

        textView.selectedRange = NSRange(location: 4, length: 0)
        textView.handleShiftUpSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 0, length: 4))

        textView.resetHardwareTextSelectionAnchor()
        textView.selectedRange = NSRange(location: 2, length: 0)
        textView.handleShiftDownSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 2, length: textLength - 2))
    }

    @MainActor
    @Test func shiftArrowKeyCommandsOverrideSystemBehaviorOnlyOnSubtitleTextView() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 80)
        )
        let expectedInputs = [
            UIKeyCommand.inputLeftArrow,
            UIKeyCommand.inputRightArrow,
            UIKeyCommand.inputUpArrow,
            UIKeyCommand.inputDownArrow
        ]
        for input in expectedInputs {
            let command = textView.keyCommands?.first {
                $0.input == input && $0.modifierFlags == [.shift]
            }
            #expect(command != nil)
            #expect(command?.wantsPriorityOverSystemBehavior == true)
        }
    }

    @MainActor
    @Test func modifiedClipCommandsRemainAvailableWhileSubtitleTextOwnsFocus() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 80)
        )
        let expectedCommands: [(String, UIKeyModifierFlags)] = [
            ("b", [.command]),
            ("[", [.alternate]),
            ("]", [.alternate]),
            (UIKeyCommand.inputLeftArrow, [.command, .alternate]),
            (UIKeyCommand.inputRightArrow, [.command, .alternate])
        ]
        for (input, modifiers) in expectedCommands {
            let command = textView.keyCommands?.first {
                $0.input == input && $0.modifierFlags == modifiers
            }
            #expect(command != nil)
            #expect(command?.wantsPriorityOverSystemBehavior == true)
        }

        var requestedCommands: [String] = []
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionNLEClipKeyboardCommandRequested,
            object: nil,
            queue: nil
        ) { notification in
            requestedCommands.append(notification.userInfo?["command"] as? String ?? "")
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        textView.triggerNLEClipKeyboardCommandForTesting(.splitAtPlayhead)
        textView.triggerNLEClipKeyboardCommandForTesting(.trimLeadingToPlayhead)
        textView.triggerNLEClipKeyboardCommandForTesting(.trimTrailingToPlayhead)
        textView.triggerNLEClipKeyboardCommandForTesting(.movePrevious)
        textView.triggerNLEClipKeyboardCommandForTesting(.moveNext)

        #expect(requestedCommands == NLEClipKeyboardCommand.allTestRawValues)
    }

    @Test func shiftEnterInsertsLineBreakWhileEnterCommitsAndPreservesEditing() {
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter,
                modifierFlags: [.shift]
            ) == .commitAndInsertSoftBreak
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter
            ) == .commitAndPreserveEditing
        )
    }

    @Test func hardwareUndoRedoUsesMacStandardAndCommandYAlias() {
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardZ,
                modifierFlags: [.command]
            ) == .undo
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardZ,
                modifierFlags: [.command, .shift]
            ) == .redo
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardY,
                modifierFlags: [.command]
            ) == .redo
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardY,
                modifierFlags: [.command, .shift]
            ) == nil
        )
    }

    @MainActor
    @Test func escapeKeyCommandSignalsCancellationAndHardwareKeyboardActivity() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        var escapeCount = 0
        var returnCount = 0
        var hardwareActivityCount = 0
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionHardwareKeyboardActivity,
            object: nil,
            queue: nil
        ) { _ in
            hardwareActivityCount += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        textView.onEscapePressed = { escapeCount += 1 }
        textView.onReturnWithoutShift = { returnCount += 1 }

        #expect(textView.keyCommands?.contains(where: { $0.input == UIKeyCommand.inputEscape }) == true)

        textView.handleEscapeKeyCommand()

        #expect(escapeCount == 1)
        #expect(returnCount == 0)
        #expect(hardwareActivityCount == 1)
    }

    @MainActor
    @Test func hardwareReturnKeyCommandConfirmsEditingBeforeSystemCompletionUI() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 40)
        )
        var returnCount = 0
        var hardwareActivitySources: [String] = []
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionHardwareKeyboardActivity,
            object: nil,
            queue: nil
        ) { notification in
            if let source = notification.userInfo?["source"] as? String {
                hardwareActivitySources.append(source)
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        textView.onReturnWithoutShift = { returnCount += 1 }

        let returnCommand = textView.keyCommands?.first(where: {
            $0.input == "\r" && $0.modifierFlags.isEmpty
        })
        #expect(returnCommand != nil)
        #expect(returnCommand?.wantsPriorityOverSystemBehavior == true)

        textView.handleReturnKeyCommand()

        #expect(returnCount == 1)
        #expect(hardwareActivitySources == ["subtitle_text_return_key_command"])
    }

    @MainActor
    @Test func hardwareShiftReturnPublishesTheSoftBreakInTheSameCallback() {
        var textValue = "First"
        var focusedValue = true
        var changedText: String?
        let view = SubtitleMultilineTextInputView(
            text: Binding(
                get: { textValue },
                set: { textValue = $0 }
            ),
            isFocused: Binding(
                get: { focusedValue },
                set: { focusedValue = $0 }
            ),
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.shift_return.live_break",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onTextChanged: { changedText = $0 }
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 80)
        )
        textView.delegate = coordinator
        textView.text = textValue
        textView.selectedRange = NSRange(location: 5, length: 0)

        textView.handleShiftReturnKeyCommand()

        #expect(textValue == "First\n")
        #expect(changedText == "First\n")
        #expect(focusedValue)
    }

    @MainActor
    @Test func typingOnNewSubtitlePlaceholderClearsItImmediately() {
        var textValue = AppUIStrings.newSubtitleText
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test",
            keyboardNavigationController: EditorTextInputNavigationController()
        )
        let coordinator = view.makeCoordinator()
        let textView = UITextView()
        textView.text = AppUIStrings.newSubtitleText

        let shouldChange = coordinator.textView(
            textView,
            shouldChangeTextIn: NSRange(location: 12, length: 0),
            replacementText: "A"
        )

        #expect(shouldChange == false)
        #expect(textView.text == "A")
        #expect(textValue == "A")
    }

    @MainActor
    @Test func textViewChangeImmediatelyNotifiesModelCommitScheduler() {
        var textValue = "Before"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        var scheduledText: String?
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.direct_commit_callback",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onTextChanged: { scheduledText = $0 }
        )
        let coordinator = view.makeCoordinator()
        let textView = UITextView()
        textView.text = "Latest typed subtitle"

        coordinator.textViewDidChange(textView)

        #expect(textValue == "Latest typed subtitle")
        #expect(scheduledText == "Latest typed subtitle")
    }

    @MainActor
    @Test func softwareKeyboardReturnKeepsCurrentSubtitleEditingAndInsertsLineBreak() {
        var textValue = "First"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        var returnCommitCount = 0
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.software_return",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onReturnWithoutShift: { returnCommitCount += 1 }
        )
        let coordinator = view.makeCoordinator()
        let textView = UITextView()
        textView.text = "First"

        let shouldChange = coordinator.textView(
            textView,
            shouldChangeTextIn: NSRange(location: 5, length: 0),
            replacementText: "\n"
        )

        #expect(shouldChange)
        #expect(returnCommitCount == 0)
        #expect(focusedValue)
    }

    @MainActor
    @Test func lockedInputBlocksTextMutationWhileKeepingViewFocused() {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test",
            keyboardNavigationController: EditorTextInputNavigationController(),
            isInputLocked: true
        )
        let coordinator = view.makeCoordinator()
        let textView = UITextView()
        textView.text = "hello"

        let shouldChange = coordinator.textView(
            textView,
            shouldChangeTextIn: NSRange(location: 5, length: 0),
            replacementText: "!"
        )

        #expect(shouldChange == false)
        #expect(textView.text == "hello")
        #expect(textValue == "hello")
        #expect(focusedValue)
    }

    @MainActor
    @Test func dismantleClearsKeyboardCallbacksFromTextView() {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test",
            keyboardNavigationController: EditorTextInputNavigationController()
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()
        textView.onReturnWithoutShift = {}
        textView.shouldBlockResignFirstResponder = { true }
        textView.onUserRequestedKeyboardDismiss = { true }
        textView.shouldTreatBlockedResignAsUserKeyboardDismiss = { true }
        textView.onMoveUp = {}
        textView.onMoveDown = {}
        textView.onTabPressed = {}

        SubtitleMultilineTextInputView.dismantleUIView(textView, coordinator: coordinator)

        #expect(coordinator.isDismantled)
        #expect(textView.onReturnWithoutShift == nil)
        #expect(textView.shouldBlockResignFirstResponder == nil)
        #expect(textView.onUserRequestedKeyboardDismiss == nil)
        #expect(textView.shouldTreatBlockedResignAsUserKeyboardDismiss == nil)
        #expect(textView.onMoveUp == nil)
        #expect(textView.onMoveDown == nil)
        #expect(textView.onTabPressed == nil)
    }

    @MainActor
    @Test func blockedSystemResignRoutesUserKeyboardHideRequestImmediately() {
        let textView = SubtitleMultilineUITextView()
        var dismissRequestCount = 0
        textView.shouldBlockResignFirstResponder = { true }
        textView.shouldTreatBlockedResignAsUserKeyboardDismiss = { true }
        textView.onUserRequestedKeyboardDismiss = {
            dismissRequestCount += 1
            return true
        }

        #expect(!textView.resignFirstResponder())
        #expect(dismissRequestCount == 1)
    }

    @MainActor
    @Test func attachedBlockedSystemResignForwardsUIKitHideOnTheSameCall() {
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 240, height: 80)
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var dismissRequestCount = 0
        textView.shouldBlockResignFirstResponder = { true }
        textView.shouldTreatBlockedResignAsUserKeyboardDismiss = { true }
        textView.onUserRequestedKeyboardDismiss = {
            dismissRequestCount += 1
            return true
        }

        #expect(textView.becomeFirstResponder())
        #expect(textView.resignFirstResponder())
        #expect(dismissRequestCount == 1)
        #expect(!textView.isFirstResponder)
    }

    @MainActor
    @Test func programmaticFocusResignPreservesPersistentEditingSession() {
        let textView = SubtitleMultilineUITextView()
        var dismissRequestCount = 0
        textView.shouldBlockResignFirstResponder = { true }
        textView.shouldTreatBlockedResignAsUserKeyboardDismiss = { true }
        textView.onUserRequestedKeyboardDismiss = {
            dismissRequestCount += 1
            return true
        }

        #expect(!textView.resignFirstResponderForFocusStateUpdate())
        #expect(dismissRequestCount == 0)
    }

    @MainActor
    @Test func focusRetryClaimsFirstResponderAfterDelayedWindowAttachment() async {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.focus.retry",
            keyboardNavigationController: EditorTextInputNavigationController()
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))

        coordinator.requestFocus(for: textView)
        try? await Task.sleep(nanoseconds: 180_000_000)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var elapsed: UInt64 = 0
        while !textView.isFirstResponder && elapsed < 2_000_000_000 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            elapsed += 50_000_000
        }

        #expect(textView.isFirstResponder)
    }

    @MainActor
    @Test func focusRetrySuppressesStaleQueuedRefocusAfterExplicitKeyboardHide() async {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = true
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.focus.retry.explicit_hide",
            keyboardNavigationController: controller,
            keyboardNavigationMode: .timeline,
            keyboardNavigationSegmentID: segmentID
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))

        coordinator.requestFocus(for: textView)
        controller.beginExplicitKeyboardHideRequest(for: segmentID)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        try? await Task.sleep(nanoseconds: 450_000_000)

        #expect(!focusedValue)
        #expect(!textView.isFirstResponder)
        #expect(controller.isExplicitKeyboardHideSuppressionActive)
        #expect(!controller.isKeyboardRetentionActive)
    }

    @MainActor
    @Test func dormantTextViewCannotRequestEditorEntryOrKeyboardFocus() {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = false
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        var focusRequestCount = 0
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.focus.dormant",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onFocusRequested: { focusRequestCount += 1 },
            allowsFocusAcquisition: false
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()

        #expect(!coordinator.textViewShouldBeginEditing(textView))
        #expect(focusRequestCount == 0)
        #expect(!focusedValue)
    }

    @MainActor
    @Test func explicitKeyboardHideBlocksTextViewEditorEntryCallback() {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = false
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        var focusRequestCount = 0
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        controller.beginExplicitKeyboardHideRequest(for: segmentID)
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.focus.explicit_hide",
            keyboardNavigationController: controller,
            keyboardNavigationMode: .subtitleEditor,
            keyboardNavigationSegmentID: segmentID,
            onFocusRequested: { focusRequestCount += 1 }
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()

        #expect(!coordinator.textViewShouldBeginEditing(textView))
        #expect(focusRequestCount == 0)
        #expect(!focusedValue)
    }

    @MainActor
    @Test func liveResponderRepairsParentFocusWithoutRequestingEditorEntry() {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = false
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        var focusRequestCount = 0
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.focus.live_responder",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onFocusRequested: { focusRequestCount += 1 }
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 240, height: 80)
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        #expect(textView.becomeFirstResponder())
        textView.delegate = coordinator
        focusedValue = false

        #expect(coordinator.textViewShouldBeginEditing(textView))
        #expect(focusedValue)
        #expect(focusRequestCount == 0)
        #expect(textView.isFirstResponder)
    }

    @MainActor
    @Test func representableUpdateKeepsLiveResponderWhenSwiftUIFocusBrieflyDrops() {
        var textValue = "hello"
        let bindingText = Binding<String>(
            get: { textValue },
            set: { textValue = $0 }
        )
        var focusedValue = false
        let bindingFocused = Binding<Bool>(
            get: { focusedValue },
            set: { focusedValue = $0 }
        )
        let view = SubtitleMultilineTextInputView(
            text: bindingText,
            isFocused: bindingFocused,
            font: .systemFont(ofSize: 16),
            textColor: .white,
            accessibilityIdentifier: "test.focus.representable_update",
            keyboardNavigationController: EditorTextInputNavigationController()
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 240, height: 80)
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let rootViewController = UIViewController()
        window.rootViewController = rootViewController
        rootViewController.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        #expect(textView.becomeFirstResponder())
        focusedValue = false
        let decision = coordinator.focusAdmissionDecision(for: textView)

        #expect(
            coordinator.repairParentFocusFromLiveResponderIfNeeded(
                textView,
                decision: decision,
                requestStage: "representable_update"
            )
        )
        #expect(focusedValue)
        #expect(textView.isFirstResponder)
    }

    @Test func textViewIsSeededBeforeTheFirstRepresentableUpdate() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        let makeStart = try #require(source.range(of: "func makeUIView(context: Context)"))
        let updateStart = try #require(source.range(of: "func updateUIView("))
        let makeBody = source[makeStart.lowerBound..<updateStart.lowerBound]

        #expect(makeBody.contains("textView.font = font"))
        #expect(makeBody.contains("textView.textColor = UIColor(textColor)"))
        #expect(makeBody.contains("textView.text = SubtitleMultilineTextPolicy.clampedToMaxLines(text)"))
        #expect(makeBody.contains("textView.keyboardAppearance = softwareKeyboardAppearance"))
        #expect(source.contains("uiView.keyboardAppearance != softwareKeyboardAppearance"))
        #expect(source.contains("uiView.reloadInputViews()"))

        let iosRoot = sourceURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let retentionSource = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/KeyboardRetentionResponderView.swift"
            ),
            encoding: .utf8
        )
        #expect(retentionSource.contains("textField.keyboardAppearance = softwareKeyboardAppearance"))
        #expect(retentionSource.contains("uiView.keyboardAppearance != softwareKeyboardAppearance"))
    }
}
