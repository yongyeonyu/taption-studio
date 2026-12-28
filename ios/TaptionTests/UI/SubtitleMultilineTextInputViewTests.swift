import Testing
import UIKit
import SwiftUI
@testable import Taption

struct SubtitleMultilineTextInputViewTests {
    @MainActor
    @Test func remappedTextResponderCommandPublishesTheSameActionID() throws {
        let textView = SubtitleMultilineUITextView()
        textView.keyboardShortcutOverrides = [
            .init(
                actionID: "trim_clip_leading",
                chord: SpecialButtonKeyChord(keyInput: "u", modifiers: [.control])
            )
        ]
        var routedActionID: String?
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionRemappableKeyboardShortcutRequested,
            object: nil,
            queue: nil
        ) { notification in
            routedActionID = notification.userInfo?["actionID"] as? String
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        let command = try #require(textView.keyCommands?.first {
            $0.input == "u" && $0.modifierFlags == [.control]
        })
        _ = textView.perform(command.action, with: command)
        #expect(routedActionID == "trim_clip_leading")
    }

    @MainActor
    @Test func remappedVerticalNavigationMovesTheCaretWithoutTimelineDispatch() throws {
        let textView = SubtitleMultilineUITextView()
        textView.text = "테스트 자막"
        textView.keyboardShortcutOverrides = [
            .init(actionID: "move_subtitle_start", chord: .init(keyInput: "u", modifiers: [.control])),
            .init(actionID: "move_subtitle_end", chord: .init(keyInput: "d", modifiers: [.control]))
        ]
        textView.selectedRange = NSRange(location: 3, length: 0)
        var dispatched = false
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionRemappableKeyboardShortcutRequested,
            object: nil,
            queue: nil
        ) { _ in dispatched = true }
        defer { NotificationCenter.default.removeObserver(observer) }

        let start = try #require(textView.keyCommands?.first {
            $0.input == "u" && $0.modifierFlags == [.control]
        })
        _ = textView.perform(start.action, with: start)
        #expect(textView.selectedRange.location == 0)
        let end = try #require(textView.keyCommands?.first {
            $0.input == "d" && $0.modifierFlags == [.control]
        })
        _ = textView.perform(end.action, with: end)
        #expect(textView.selectedRange.location == (textView.text as NSString).length)
        #expect(!dispatched)
    }

    @MainActor
    @Test func editingDiagnosticsRecordControlKeysWithoutPrintableKeyValues() {
        let textView = SubtitleMultilineUITextView()
        textView.text = "개인 자막"
        var records: [(String, [String: AutomationLogValue])] = []
        textView.onEditingDiagnostic = { records.append(($0, $1)) }
        let arrow = VerticalPress(code: .keyboardDownArrow)
        textView.pressesBegan([arrow], with: nil)
        textView.pressesEnded([arrow], with: nil)
        #expect(records.contains { $0.0 == "hardware_began" && $0.1["key_code"] == .int(81) })
        #expect(records.contains { $0.0 == "hardware_ended" && $0.1["key_code"] == .int(81) })
        records.removeAll()
        let printable = VerticalPress(code: .keyboardA)
        textView.pressesBegan([printable], with: nil)
        textView.pressesEnded([printable], with: nil)
        #expect(records.allSatisfy { $0.1["key_code"] == nil })
        #expect(records.allSatisfy { $0.1["text"] == nil && $0.1["characters"] == nil })
        textView.clearKeyboardCallbacks()
        #expect(textView.onEditingDiagnostic == nil)
    }

    @MainActor
    @Test func editingDiagnosticsPublishCaretCompositionAndSoftBreakOutcomeWithoutBody() throws {
        let logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LOG011R400-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: logURL) }
        let logger = InteractionDiagnosticsLogger(outputURL: logURL)
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        var draft = "비밀😀자막"
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { draft }, set: { draft = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.editing_diagnostics",
            keyboardNavigationController: controller,
            keyboardNavigationMode: .timeline,
            keyboardNavigationSegmentID: segmentID
        )
        let coordinator = view.makeCoordinator()
        coordinator.diagnosticsLogger = logger
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { controller.clear(); window.isHidden = true }
        textView.text = draft
        try #require(textView.becomeFirstResponder())
        textView.selectedRange = NSRange(location: 2, length: 2)
        textView.delegate = coordinator
        coordinator.installDiagnostics(on: textView)
        textView.handleShiftReturnKeyCommand()
        #expect(draft == "비밀\n자막")
        #expect(controller.synchronizedTextState?.selectedRange == NSRange(location: 3, length: 0))
        // A marked Hangul composition uses UTF-16 offsets independently of
        // character count. Log the state, never the marked or committed body.
        textView.setMarkedText("한", selectedRange: NSRange(location: 1, length: 0))
        coordinator.logTextFocusEvent(phase: "composition_probe", textView: textView)
        logger.flush()
        let content = try String(contentsOf: logURL, encoding: .utf8)
        let rows = try content.split(separator: "\n").map {
            try #require(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
        let applied = try #require(rows.first { $0["phase"] as? String == "soft_break_result" })
        #expect(applied["outcome"] as? String == "applied")
        #expect(applied["segment_id"] as? String == segmentID.uuidString)
        #expect(applied["selection_location"] as? Int == 3)
        #expect(applied["selection_length"] as? Int == 0)
        #expect(applied["synchronized_matches_live"] as? Bool == true)
        #expect(applied["utf16_length"] as? Int == 5)
        let composition = try #require(rows.first { $0["phase"] as? String == "composition_probe" })
        #expect(composition["is_composing"] as? Bool == true)
        #expect(composition["marked_length"] as? Int == 1)
        #expect(!content.contains("비밀") && !content.contains("자막") && !content.contains("😀"))
    }

    @MainActor
    @Test func mergePopupFocusTransferClearsShiftBeforeReturningToEditor() throws {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        let popupInput = UITextField(frame: CGRect(x: 0, y: 110, width: 200, height: 40))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(textView)
        window.rootViewController?.view.addSubview(popupInput)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        textView.text = "원문"
        try #require(textView.becomeFirstResponder())
        textView.selectedRange = NSRange(location: 1, length: 0)
        var exits = 0
        textView.onReturnWithoutShift = { exits += 1 }
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionSubtitleMergeShortcutRequested, object: textView, queue: nil
        ) { _ in MainActor.assumeIsolated { _ = popupInput.becomeFirstResponder() } }
        defer { NotificationCenter.default.removeObserver(observer) }
        textView.isShiftOnlyPressActive = true
        textView.requestNeighborMergeFromHardwareKeyboard(targetPrevious: false)
        try #require(popupInput.isFirstResponder)
        // The release went to the popup, so the text view receives no pressesEnded.
        #expect(!textView.isShiftOnlyPressActive)
        try #require(textView.becomeFirstResponder())
        textView.handleReturnKeyCommand()
        #expect(exits == 1 && textView.text == "원문")

        // A genuinely held Shift still has the opposite effect.
        textView.isShiftOnlyPressActive = true
        textView.handleReturnKeyCommand()
        #expect(exits == 1 && textView.text == "원\n문")
    }

    @MainActor
    @Test func shiftHorizontalMergeCommandsPreserveTextAndDoNotSliceOnShiftRelease() throws {
        var text = "앞 뒤\n끝"
        let controller = EditorTextInputNavigationController()
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.shift_merge",
            keyboardNavigationController: controller
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { controller.clear(); window.isHidden = true }
        textView.text = text
        try #require(textView.becomeFirstResponder())
        textView.delegate = coordinator
        controller.register(textView: textView, mode: .timeline, segmentID: UUID())
        #expect(controller.ownsFocusedTextInput(textView))
        #expect(!controller.ownsFocusedTextInput(SubtitleMultilineUITextView()))
        var targets: [Bool] = []
        var textsAtRequest: [String] = []
        var slices = 0
        let mergeObserver = NotificationCenter.default.addObserver(
            forName: .taptionSubtitleMergeShortcutRequested, object: textView, queue: nil
        ) { note in
            targets.append(note.userInfo?["targetPrevious"] as? Bool ?? false)
            textsAtRequest.append(text)
        }
        let sliceObserver = NotificationCenter.default.addObserver(
            forName: .taptionSubtitleSliceShortcutRequested, object: nil, queue: nil
        ) { _ in slices += 1 }
        defer {
            NotificationCenter.default.removeObserver(mergeObserver)
            NotificationCenter.default.removeObserver(sliceObserver)
        }
        textView.selectedRange = NSRange(location: 1, length: 0)
        textView.setMarkedText("한글", selectedRange: NSRange(location: 2, length: 0))
        textView.isShiftOnlyPressActive = true
        textView.pressesBegan([VerticalPress(code: .keyboardLeftArrow, modifiers: [.shift])], with: nil)
        textView.pressesEnded([ShiftPress()], with: nil)
        #expect(targets == [true] && textsAtRequest == ["앞한글 뒤\n끝"])
        #expect(textView.markedTextRange == nil && slices == 0)

        for (input, previous) in [(UIKeyCommand.inputLeftArrow, true), (UIKeyCommand.inputRightArrow, false)] {
            let commands = (textView.keyCommands ?? []).filter {
                $0.input == input && $0.modifierFlags == [.shift]
            }
            #expect(commands.count == 1)
            let command = try #require(commands.first)
            #expect(command.wantsPriorityOverSystemBehavior)
            textView.selectedRange = NSRange(location: 1, length: 2)
            textView.isShiftOnlyPressActive = true
            _ = textView.perform(command.action, with: command)
            textView.pressesEnded([ShiftPress()], with: nil)
            #expect(targets.last == previous)
            #expect(textView.selectedRange == NSRange(location: 1, length: 2))
            #expect(text == "앞한글 뒤\n끝" && slices == 0 && textView.isFirstResponder)
        }
        #expect(targets == [true, true, false])
        textView.isEditable = false
        textView.handleMergeNextSubtitleKeyCommand()
        textView.isEditable = true
        textView.resignFirstResponder()
        #expect(!controller.ownsFocusedTextInput(textView))
        textView.handleMergePreviousSubtitleKeyCommand()
        #expect(targets == [true, true, false])
    }

    @MainActor
    @Test func shiftMergePolicyDoesNotClaimVerticalSelectionOrOtherModifiers() {
        #expect(SubtitleHardwareMergeShortcutPolicy.targetPrevious(keyCode: .keyboardLeftArrow, modifierFlags: [.shift]) == true)
        #expect(SubtitleHardwareMergeShortcutPolicy.targetPrevious(keyCode: .keyboardRightArrow, modifierFlags: [.shift, .numericPad]) == false)
        for key in [UIKeyboardHIDUsage.keyboardUpArrow, .keyboardDownArrow, .keyboardReturnOrEnter] {
            #expect(SubtitleHardwareMergeShortcutPolicy.targetPrevious(keyCode: key, modifierFlags: [.shift]) == nil)
        }
        for flags in [UIKeyModifierFlags(), [.shift, .control], [.shift, .command], [.shift, .alternate]] {
            #expect(SubtitleHardwareMergeShortcutPolicy.targetPrevious(keyCode: .keyboardLeftArrow, modifierFlags: flags) == nil)
        }
        let textView = SubtitleMultilineUITextView()
        textView.text = "abcdef"
        #expect(!textView.runBetaDeviceTestShiftArrowSelectionSequence().passed)
    }

    @Test func keyboardNeighborProposalRejectsEdgesAndSilenceWithoutCreatingRows() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "앞")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let last = SubtitleSegment(index: 3, start: 2, end: 3, text: "뒤")
        let rows = [first, gap, last]
        func proposal(_ segment: SubtitleSegment, _ target: SubtitleSegmentMergeProposal.Target) -> SubtitleSegmentMergeProposal? {
            SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
                from: rows, segmentID: segment.id, target: target, fps: 30, totalFrames: 90
            )
        }
        #expect(proposal(first, .previous) == nil)
        #expect(proposal(last, .next) == nil)
        #expect(proposal(gap, .previous) == nil && proposal(gap, .next) == nil)
        let next = proposal(first, .next)
        #expect(next?.coveredSegmentIDs == [last.id])
        #expect(next?.proposedStartFrame == 0 && next?.proposedEndFrame == 90)
        #expect(rows.map(\.text) == ["앞", "", "뒤"])
    }

    @MainActor
    @Test func shiftVerticalSelectionCommandsDoNotRequestMergingOrSlice() throws {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        textView.text = "앞뒤\n끝"
        try #require(textView.becomeFirstResponder())
        var mergeRequests = 0
        var slices = 0
        let mergeObserver = NotificationCenter.default.addObserver(
            forName: .taptionSubtitleMergeShortcutRequested, object: textView, queue: nil
        ) { _ in mergeRequests += 1 }
        let sliceObserver = NotificationCenter.default.addObserver(
            forName: .taptionSubtitleSliceShortcutRequested, object: nil, queue: nil
        ) { _ in slices += 1 }
        defer {
            NotificationCenter.default.removeObserver(mergeObserver)
            NotificationCenter.default.removeObserver(sliceObserver)
        }
        textView.selectedRange = NSRange(location: 3, length: 0)
        textView.isShiftOnlyPressActive = true
        textView.pressesBegan([VerticalPress(code: .keyboardUpArrow, modifiers: [.shift])], with: nil)
        textView.pressesEnded([ShiftPress()], with: nil)
        #expect(textView.selectedRange == NSRange(location: 0, length: 3))
        textView.selectedRange = NSRange(location: 2, length: 0)
        textView.resetHardwareTextSelectionAnchor()
        let command = try #require(textView.keyCommands?.first {
            $0.input == UIKeyCommand.inputDownArrow && $0.modifierFlags == [.shift]
        })
        textView.isShiftOnlyPressActive = true
        _ = textView.perform(command.action, with: command)
        textView.pressesEnded([ShiftPress()], with: nil)
        #expect(textView.selectedRange == NSRange(location: 2, length: 2))
        #expect(textView.text == "앞뒤\n끝" && textView.isFirstResponder)
        #expect(mergeRequests == 0 && slices == 0)
    }

    @MainActor
    @Test func plainVerticalPressesMoveToBoundaryThenTriggerAdjacentRowNavigation() {
        let textView = SubtitleMultilineUITextView()
        textView.text = "가👋나\n둘째 줄\n끝"
        var upMoves = 0
        var downMoves = 0
        var exits = 0
        textView.onMoveUp = { upMoves += 1 }
        textView.onMoveDown = { downMoves += 1 }
        textView.onReturnWithoutShift = { exits += 1 }

        // First Up moves from mid-text to start without navigating rows; second Up navigates.
        textView.selectedRange = NSRange(location: 6, length: 2)
        textView.pressesBegan([VerticalPress(code: .keyboardUpArrow)], with: nil)
        #expect(textView.selectedRange == NSRange(location: 0, length: 0))
        #expect(upMoves == 0 && downMoves == 0)
        textView.pressesBegan([VerticalPress(code: .keyboardUpArrow)], with: nil)
        #expect(upMoves == 1 && downMoves == 0)

        // First Down moves from start to end without navigating rows; second Down navigates.
        textView.pressesBegan([VerticalPress(code: .keyboardDownArrow)], with: nil)
        #expect(textView.selectedRange == NSRange(location: 11, length: 0))
        #expect(upMoves == 1 && downMoves == 0)
        textView.pressesBegan([VerticalPress(code: .keyboardDownArrow)], with: nil)
        #expect(upMoves == 1 && downMoves == 1)

        // Composition at start/end commits first instead of jumping away.
        textView.setMarkedText("ㅎ", selectedRange: NSRange(location: 1, length: 0))
        textView.pressesBegan([VerticalPress(code: .keyboardDownArrow)], with: nil)
        #expect(textView.markedTextRange == nil)
        #expect(downMoves == 1)
        textView.pressesBegan([VerticalPress(code: .keyboardDownArrow)], with: nil)
        #expect(downMoves == 2)

        #expect(exits == 0)
    }

    @MainActor
    @Test func plainVerticalKeyCommandsOverrideSystemLineMovementAndResetSelectionAnchor() throws {
        let textView = SubtitleMultilineUITextView()
        textView.text = "가👋나\n둘째 줄\n끝"
        for (input, target) in [(UIKeyCommand.inputUpArrow, 0), (UIKeyCommand.inputDownArrow, 11)] {
            let commands = (textView.keyCommands ?? []).filter {
                $0.input == input && $0.modifierFlags.isEmpty
            }
            #expect(commands.count == 1)
            let command = try #require(commands.first)
            #expect(command.wantsPriorityOverSystemBehavior)
            textView.selectedRange = NSRange(location: 6, length: 1)
            _ = textView.perform(command.action, with: command)
            #expect(textView.selectedRange == NSRange(location: target, length: 0))
        }
        for modifier in [UIKeyModifierFlags.shift, .command, .control, .alternate] {
            textView.selectedRange = NSRange(location: 6, length: 0)
            #expect(!textView.handleHardwareVerticalArrow(keyCode: .keyboardUpArrow, modifierFlags: modifier))
            #expect(textView.selectedRange == NSRange(location: 6, length: 0))
        }
        textView.handleShiftUpSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 0, length: 6))
        textView.handleDocumentEndKeyCommand()
        #expect(textView.hardwareTextSelectionAnchorPosition == nil)
        textView.handleShiftUpSelectionKeyCommand()
        #expect(textView.selectedRange == NSRange(location: 0, length: 11))
    }

    @MainActor
    @Test func verticalCaretCommitsCompositionAndSynchronizesBothTextSurfacesImmediately() throws {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        var text = "앞 뒤\n끝"
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.vertical.composition",
            keyboardNavigationController: controller, keyboardNavigationSegmentID: segmentID
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(textView)
        window.makeKeyAndVisible()
        defer { controller.clear(); window.isHidden = true }
        textView.text = text
        try #require(textView.becomeFirstResponder())
        textView.delegate = coordinator
        controller.register(textView: textView, mode: .timeline, segmentID: segmentID)
        textView.selectedRange = NSRange(location: 1, length: 0)
        textView.setMarkedText("한글", selectedRange: NSRange(location: 2, length: 0))
        textView.handleDocumentStartKeyCommand()
        #expect(text == "앞한글 뒤\n끝")
        #expect(textView.markedTextRange == nil)
        #expect(controller.synchronizedTextState?.text == text)
        #expect(controller.synchronizedTextState?.selectedRange == NSRange(location: 0, length: 0))
        textView.handleDocumentEndKeyCommand()
        #expect(controller.synchronizedTextState?.selectedRange == NSRange(location: 7, length: 0))
        #expect(controller.synchronizedTextState?.segmentID == segmentID)
        #expect(textView.isFirstResponder)
    }

    @MainActor
    @Test func verticalCaretConsumesEmptyAndLockedSubtitleWithoutGeneratingText() {
        let textView = SubtitleMultilineUITextView()
        textView.text = ""
        #expect(textView.handleHardwareVerticalArrow(keyCode: .keyboardDownArrow))
        #expect(textView.selectedRange == NSRange(location: 0, length: 0))
        var lockedMoves = 0
        textView.onMoveUp = { lockedMoves += 1 }
        textView.onMoveDown = { lockedMoves += 1 }
        textView.text = "잠금"
        textView.selectedRange = NSRange(location: 1, length: 0)
        textView.isEditable = false
        #expect(textView.handleHardwareVerticalArrow(keyCode: .keyboardUpArrow))
        #expect(textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(textView.text == "잠금")
        #expect(lockedMoves == 0)
    }

    @MainActor
    private final class VerticalKey: UIKey {
        var code: UIKeyboardHIDUsage = .keyboardUpArrow
        var modifiers: UIKeyModifierFlags = []
        override var keyCode: UIKeyboardHIDUsage { code }
        override var modifierFlags: UIKeyModifierFlags { modifiers }
    }

    @MainActor
    private final class VerticalPress: UIPress {
        let code: UIKeyboardHIDUsage
        let modifiers: UIKeyModifierFlags
        init(code: UIKeyboardHIDUsage, modifiers: UIKeyModifierFlags = []) {
            self.code = code
            self.modifiers = modifiers
            super.init()
        }
        override var key: UIKey? {
            let value = VerticalKey()
            value.code = code
            value.modifiers = modifiers
            return value
        }
    }

    @MainActor
    @Test func textSystemShiftReturnInMiddleDoesNotSplitSubtitle() {
        var text = "안녕하세요 대표님"
        var splitCount = 0
        var exitCount = 0
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.shift_return.text_system",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onReturnWithoutShift: { exitCount += 1 },
            onReturnAtSelection: { _ in splitCount += 1; return true }
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()
        textView.delegate = coordinator
        textView.text = text
        textView.selectedRange = NSRange(location: 5, length: 0)
        textView.isShiftOnlyPressActive = true

        // UIKit/IME can deliver Return through UIKeyInput instead of a key command.
        textView.insertText("\n")

        #expect(text == "안녕하세요\n 대표님")
        #expect(textView.selectedRange == NSRange(location: 6, length: 0))
        #expect(textView.shiftOnlyPressWasChorded)
        #expect(splitCount == 0)
        #expect(exitCount == 0)
    }

    @MainActor
    @Test func delegateShiftReturnReplacesSelectionWithoutSoftwareSplit() {
        var text = "A😀BC"
        var splitCount = 0
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.shift_return.delegate",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onReturnAtSelection: { _ in splitCount += 1; return true }
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()
        textView.delegate = coordinator
        textView.text = text
        textView.selectedRange = NSRange(location: 1, length: 2)
        textView.isShiftOnlyPressActive = true

        #expect(!coordinator.textView(textView, shouldChangeTextIn: textView.selectedRange, replacementText: "\n"))
        #expect(text == "A\nBC")
        #expect(textView.selectedRange == NSRange(location: 2, length: 0))
        #expect(textView.shiftOnlyPressWasChorded)
        #expect(splitCount == 0)
    }

    @MainActor
    @Test func returnCommandWhileShiftIsHeldInsertsBreakInsteadOfExiting() {
        let textView = SubtitleMultilineUITextView()
        textView.text = "First second"
        textView.selectedRange = NSRange(location: 5, length: 0)
        textView.isShiftOnlyPressActive = true
        var exitCount = 0
        textView.onReturnWithoutShift = { exitCount += 1 }

        textView.handleReturnKeyCommand()

        #expect(textView.text == "First\n second")
        #expect(textView.selectedRange == NSRange(location: 6, length: 0))
        #expect(textView.shiftOnlyPressWasChorded)
        #expect(exitCount == 0)
    }

    @MainActor
    @Test func shiftReleaseAfterTextSystemReturnDoesNotOpenSlicePopup() {
        let textView = SubtitleMultilineUITextView()
        textView.text = "앞뒤"
        textView.selectedRange = NSRange(location: 1, length: 0)
        let shift = ShiftPress()
        var sliceCount = 0
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionSubtitleSliceShortcutRequested, object: nil, queue: nil
        ) { _ in sliceCount += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }

        textView.pressesBegan([shift], with: nil)
        textView.insertText("\n")
        textView.pressesEnded([shift], with: nil)
        #expect(textView.text == "앞\n뒤")
        #expect(sliceCount == 0)
        #expect(!textView.isShiftOnlyPressActive)

        // Negative control: an actual Shift-only tap still requests slicing.
        textView.pressesBegan([shift], with: nil)
        textView.pressesEnded([shift], with: nil)
        #expect(sliceCount == 1)
    }

    @MainActor
    @Test func textSystemShiftReturnPreservesBoundaryCaretsAndUTF16() {
        for (offset, expected) in [(0, "\nA😀B"), (3, "A😀\nB"), (4, "A😀B\n")] {
            let textView = SubtitleMultilineUITextView()
            textView.text = "A😀B"
            textView.selectedRange = NSRange(location: offset, length: 0)
            textView.isShiftOnlyPressActive = true
            textView.insertText("\r")
            #expect(textView.text == expected)
            #expect(textView.selectedRange == NSRange(location: offset + 1, length: 0))
        }
    }

    @MainActor
    @Test func textSystemShiftReturnCommitsKoreanCompositionAndSynchronizesCaret() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        var text = "앞 뒤"
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.shift_return.composition",
            keyboardNavigationController: controller, keyboardNavigationSegmentID: segmentID
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()
        textView.delegate = coordinator
        textView.text = text
        textView.selectedRange = NSRange(location: 1, length: 0)
        textView.setMarkedText("한글", selectedRange: NSRange(location: 2, length: 0))
        textView.isShiftOnlyPressActive = true

        textView.insertText("\n")

        #expect(text == "앞한글\n 뒤")
        #expect(textView.markedTextRange == nil)
        #expect(textView.selectedRange == NSRange(location: 4, length: 0))
        #expect(controller.synchronizedTextState?.text == text)
        #expect(controller.synchronizedTextState?.selectedRange == textView.selectedRange)
    }

    @MainActor
    @Test func rejectedShiftReturnCannotFallThroughToSplitOrExit() {
        let textView = SubtitleMultilineUITextView()
        let original = Array(repeating: "line", count: 20).joined(separator: "\n")
        textView.text = original
        textView.selectedRange = NSRange(location: 2, length: 0)
        textView.isShiftOnlyPressActive = true
        textView.insertText("\n")
        #expect(textView.text == original)
        #expect(textView.selectedRange == NSRange(location: 2, length: 0))
        #expect(textView.shiftOnlyPressWasChorded)

        textView.text = "Locked"
        textView.isEditable = false
        textView.insertText("\n")
        #expect(textView.text == "Locked")
    }

    @MainActor
    @Test func desktopSoftBreakReplacementDoesNotUseSoftwareReturnSplit() {
        var splitCount = 0
        let view = SubtitleMultilineTextInputView(
            text: .constant("앞뒤"), isFocused: .constant(true),
            font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.soft_break.separator",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onReturnAtSelection: { _ in splitCount += 1; return true }
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()
        textView.text = "앞뒤"
        let range = NSRange(location: 1, length: 0)
        #expect(coordinator.textView(textView, shouldChangeTextIn: range, replacementText: "\u{2028}"))
        #expect(splitCount == 0)
        #expect(!coordinator.textView(textView, shouldChangeTextIn: range, replacementText: "\n"))
        #expect(splitCount == 1)
    }

    @MainActor
    private final class ShiftKey: UIKey {
        override var keyCode: UIKeyboardHIDUsage { .keyboardLeftShift }
        override var modifierFlags: UIKeyModifierFlags { .shift }
    }

    @MainActor
    private final class ShiftPress: UIPress {
        override var key: UIKey? { ShiftKey() }
    }

    @Test func keypadReturnUsesTheSameExitAndSoftBreakPolicy() {
        #expect(SubtitleHardwareTextCommandPolicy.command(keyCode: .keypadEnter) == .commitAndExitEditing)
        #expect(SubtitleHardwareTextCommandPolicy.command(keyCode: .keypadEnter, modifierFlags: [.shift, .numericPad]) == .commitAndInsertSoftBreak)
        #expect(SubtitleHardwareTextCommandPolicy.command(keyCode: .keyboardReturnOrEnter, modifierFlags: [.command]) == nil)
    }

    @MainActor
    @Test func mountedHardwareReturnBypassesSoftwareSplitOnMakeAndUpdate() throws {
        var exits: [String] = []
        var splitCount = 0
        var view = SubtitleMultilineTextInputView(
            text: .constant("First second"), isFocused: .constant(false),
            font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.return.wiring",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onReturnWithoutShift: { exits.append("make") },
            onReturnAtSelection: { _ in splitCount += 1; return true }
        )
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let textView = try #require(findSubtitleInput(in: host.view))
        textView.selectedRange = NSRange(location: 5, length: 0)
        textView.handleReturnKeyCommand()
        #expect(exits == ["make"])
        #expect(splitCount == 0)
        #expect(textView.text == "First second")

        view.onReturnWithoutShift = { exits.append("update") }
        host.rootView = view
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        textView.handleReturnKeyCommand()
        #expect(exits == ["make", "update"])
        #expect(splitCount == 0)

        // Negative control: the software Return hook still consumes a split.
        let coordinator = view.makeCoordinator()
        #expect(!coordinator.textView(textView, shouldChangeTextIn: textView.selectedRange, replacementText: "\n"))
        #expect(splitCount == 1)
    }

    @MainActor
    @Test func mountedInputLockBlocksDirectShiftReturnAndTracksParentUpdates() throws {
        var text = "앞뒤"
        var view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(false), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.input_lock",
            keyboardNavigationController: EditorTextInputNavigationController(),
            isInputLocked: true
        )
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let textView = try #require(findSubtitleInput(in: host.view))
        textView.selectedRange = NSRange(location: 1, length: 0)
        var outcomes: [AutomationLogValue] = []
        textView.onEditingDiagnostic = { phase, fields in
            if phase == "soft_break_result", let outcome = fields["outcome"] { outcomes.append(outcome) }
        }
        #expect(textView.isEditable && textView.isInputLocked)
        textView.handleShiftReturnKeyCommand()
        #expect(text == "앞뒤" && textView.text == text)
        #expect(textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(outcomes == [.string("input_locked")])

        view.isInputLocked = false
        host.rootView = view
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        #expect(!textView.isInputLocked)
        textView.handleShiftReturnKeyCommand()
        #expect(text == "앞\n뒤")
        #expect(textView.selectedRange == NSRange(location: 2, length: 0))

        view.isInputLocked = true
        host.rootView = view
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        #expect(textView.isInputLocked)
        textView.selectedRange = NSRange(location: 1, length: 1)
        #expect(!textView.insertSoftBreakAtSelection())
        #expect(text == "앞\n뒤" && textView.text == text)
    }

    @MainActor
    @Test func mountedShiftReturnReplacesSelectionWithoutSplitOrExit() throws {
        var text = "ABCD"
        var exitCount = 0
        var splitCount = 0
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(false), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.shift_return.wiring",
            keyboardNavigationController: EditorTextInputNavigationController(),
            onReturnWithoutShift: { exitCount += 1 },
            onReturnAtSelection: { _ in splitCount += 1; return true }
        )
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let textView = try #require(findSubtitleInput(in: host.view))
        textView.selectedRange = NSRange(location: 1, length: 2)
        let commands = (textView.keyCommands ?? []).filter {
            $0.input == "\r" && $0.modifierFlags == [.shift]
        }
        #expect(commands.count == 1)
        let command = try #require(commands.first)
        #expect(command.wantsPriorityOverSystemBehavior)
        _ = textView.perform(command.action, with: command)
        #expect(text == "A\nD")
        #expect(textView.selectedRange == NSRange(location: 2, length: 0))
        #expect(splitCount == 0)
        #expect(exitCount == 0)
    }

    @MainActor
    @Test func hardwareReturnPublishesComposedTextBeforeExit() {
        var text = ""
        var textAtExit: String?
        let view = SubtitleMultilineTextInputView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: .constant(true), font: .systemFont(ofSize: 16), textColor: .white,
            accessibilityIdentifier: "test.return.ime",
            keyboardNavigationController: EditorTextInputNavigationController()
        )
        let coordinator = view.makeCoordinator()
        let textView = SubtitleMultilineUITextView()
        textView.delegate = coordinator
        textView.onReturnWithoutShift = { textAtExit = text }
        textView.setMarkedText("한글", selectedRange: NSRange(location: 2, length: 0))
        textView.handleReturnKeyCommand()
        #expect(textAtExit == "한글")
        #expect(textView.markedTextRange == nil)
    }

    @MainActor
    @Test func overlayHardwareReturnFlushesDraftBeforeExitWithoutSplitting() throws {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Original")
        var edits: [String] = []
        var textAtExit: String?
        var splitCount = 0
        let view = EditModeSubtitleOverlayView(
            subtitles: [segment], subtitlesRevision: 1, sourceName: "Keyboard test",
            isPlaying: false, editingSubtitleID: segment.id, selectedSubtitleID: segment.id,
            activeSubtitleID: segment.id, focusedEditingSubtitleID: segment.id, fps: 30,
            keyboardNavigationController: EditorTextInputNavigationController(),
            keyboardNavigationMode: .timeline, suppressesTextFocusAcquisition: true,
            onEditText: { _, text in edits.append(text) },
            onSplitAtCursor: { _, _, _ in splitCount += 1; return true },
            onKeyboardReturnCommit: { textAtExit = edits.last }
        )
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 700, height: 500))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let textView = try #require(findSubtitleInput(in: host.view))
        textView.text = "Edited just before Enter"
        textView.delegate?.textViewDidChange?(textView)
        textView.selectedRange = NSRange(location: 6, length: 0)
        textView.handleReturnKeyCommand()
        #expect(textAtExit == "Edited just before Enter")
        #expect(edits == ["Edited just before Enter"])
        #expect(splitCount == 0)
        #expect(segment.start == 1 && segment.end == 3)
    }

    @MainActor
    private func findSubtitleInput(in root: UIView) -> SubtitleMultilineUITextView? {
        if let textView = root as? SubtitleMultilineUITextView { return textView }
        for subview in root.subviews {
            if let textView = findSubtitleInput(in: subview) { return textView }
        }
        return nil
    }

    @Test func hardwareReturnCommitsAndEndsEditing() {
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter
            ) == .commitAndExitEditing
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
            ) == nil
        )
        #expect(
            SubtitleHardwareTextSelectionPolicy.direction(
                keyCode: .keyboardRightArrow,
                modifierFlags: [.shift]
            ) == nil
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
    @Test func documentBoundarySelectionPrimitivesRemainAvailable() {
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
    @Test func subtitleShiftArrowCommandsHaveSystemPriority() {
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

    @Test func shiftEnterInsertsLineBreakWhileEnterCommitsAndExitsEditing() {
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter,
                modifierFlags: [.shift]
            ) == .commitAndInsertSoftBreak
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter
            ) == .commitAndExitEditing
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
    @Test func literalNewSubtitleTextIsNeverTreatedAsAPlaceholder() {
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

        #expect(shouldChange)
        #expect(textView.text == AppUIStrings.newSubtitleText)
        #expect(textValue == AppUIStrings.newSubtitleText)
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
    @Test(.tags(.timingSensitive)) func focusRetryClaimsFirstResponderAfterDelayedWindowAttachment() async {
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
    @Test(.tags(.timingSensitive)) func focusRetrySuppressesStaleQueuedRefocusAfterExplicitKeyboardHide() async {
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
