import SwiftUI
import Testing
import UIKit
@testable import Taption

@MainActor
struct SubtitleEditorSynchronizedTextViewTests {
    private func display(
        id: UUID, text: String, store: EditorTextSynchronizationStore,
        width: CGFloat = 320
    ) -> SubtitleEditorSynchronizedTextDisplay {
        let view = SubtitleEditorSynchronizedTextDisplay()
        view.frame = CGRect(x: 0, y: 0, width: width, height: 200)
        view.configure(
            segmentID: id, text: text, store: store,
            font: .systemFont(ofSize: 18, weight: .semibold), textColor: .white,
            lineHeight: 24, lineSpacing: 4
        )
        view.layoutIfNeeded()
        return view
    }

    @Test func timelineCaretAndDraftReachTheMountedEditorBeforeCallbackReturns() throws {
        let controller = EditorTextInputNavigationController()
        let id = UUID()
        let view = display(id: id, text: "기존 자막", store: controller.textSynchronizationStore)
        controller.synchronizeTextState(
            segmentID: id, text: "한글 👋 새 자막", selectedRange: NSRange(location: 6, length: 0)
        )
        // No run-loop pump or representable update is allowed between input
        // and these assertions: a static SwiftUI row cannot pass this gate.
        #expect(view.text == "한글 👋 새 자막")
        #expect(view.mirroredSelection == NSRange(location: 6, length: 0))
        let first = try #require(view.mirroredCaretRect)
        controller.synchronizeTextState(
            segmentID: id, text: "한글 👋 새 자막", selectedRange: NSRange(location: 0, length: 0)
        )
        let second = try #require(view.mirroredCaretRect)
        #expect(second.minX < first.minX)
        #expect(controller.synchronizedTextState?.selectedRange.location == 0)
        #expect(!view.canBecomeFirstResponder)
        #expect(!view.becomeFirstResponder())
        #expect(!view.isEditable && !view.isSelectable && !view.isUserInteractionEnabled)
    }

    @Test func emojiAndExplicitNewlineUseTheResponderUTF16Offsets() throws {
        let store = EditorTextSynchronizationStore()
        let id = UUID()
        let text = "가족 👨‍👩‍👧‍👦\n둘째 줄"
        let view = display(id: id, text: text, store: store)
        let secondLine = ("가족 👨‍👩‍👧‍👦\n" as NSString).length
        store.synchronize(.init(segmentID: id, text: text, selectedRange: NSRange(location: 0, length: 0)))
        let firstRect = try #require(view.mirroredCaretRect)
        store.synchronize(.init(segmentID: id, text: text, selectedRange: NSRange(location: secondLine, length: 0)))
        let nextRect = try #require(view.mirroredCaretRect)
        #expect(view.mirroredSelection?.location == secondLine)
        // An emoji caret can extend beyond its line's advance. The next
        // paragraph must move down, but its caret need not clear that extent.
        #expect(nextRect.minY > firstRect.minY)
        #expect(abs(nextRect.minX - firstRect.minX) < 1)
        #expect(view.text == text)
    }

    @Test func wrappedTextMovesTheMirrorCaretToTheVisibleLine() throws {
        let store = EditorTextSynchronizationStore()
        let id = UUID()
        let text = "첫 문장의 위치와 마지막 문장의 위치를 같은 자막 안에서 확인합니다"
        let view = display(id: id, text: text, store: store, width: 120)
        store.synchronize(.init(segmentID: id, text: text, selectedRange: NSRange(location: 0, length: 0)))
        let firstRect = try #require(view.mirroredCaretRect)
        store.synchronize(.init(segmentID: id, text: text, selectedRange: NSRange(location: text.utf16.count, length: 0)))
        #expect(try #require(view.mirroredCaretRect).minY > firstRect.maxY)
        #expect(view.fittingHeight(for: 120) > 24)
    }

    @Test func selectionAndClearingFollowTheSameSegmentOnly() {
        let store = EditorTextSynchronizationStore()
        let id = UUID()
        let view = display(id: id, text: "저장된 자막", store: store)
        store.synchronize(.init(segmentID: id, text: "임시 자막", selectedRange: NSRange(location: 0, length: 2)))
        #expect(view.mirroredSelection == NSRange(location: 0, length: 2))
        #expect(view.mirroredCaretRect == nil)
        #expect(!view.mirroredHighlightRects.isEmpty)
        store.synchronize(.init(segmentID: UUID(), text: "다른 자막", selectedRange: NSRange(location: 2, length: 0)))
        #expect(view.text == "저장된 자막")
        #expect(view.mirroredSelection == nil && view.mirroredHighlightRects.isEmpty)
        store.synchronize(.init(segmentID: id, text: "임시 자막", selectedRange: NSRange(location: 2, length: 0)))
        store.clear()
        #expect(view.text == "저장된 자막")
        #expect(view.mirroredCaretRect == nil)
    }

    @Test func recycledRowAndDisconnectedDisplayCannotShowThePreviousCaret() {
        let store = EditorTextSynchronizationStore()
        let oldID = UUID(), newID = UUID()
        let view = display(id: oldID, text: "이전", store: store)
        store.synchronize(.init(segmentID: oldID, text: "이전 입력", selectedRange: NSRange(location: 2, length: 0)))
        view.configure(segmentID: newID, text: "새 행", store: store,
                       font: .systemFont(ofSize: 18), textColor: .white, lineHeight: 24, lineSpacing: 4)
        #expect(view.text == "새 행" && view.mirroredSelection == nil)
        view.disconnect()
        store.synchronize(.init(segmentID: newID, text: "수신하면 안 됨", selectedRange: NSRange(location: 1, length: 0)))
        #expect(view.text == "새 행" && view.mirroredSelection == nil)
    }

    @Test func invalidSelectionDoesNotDrawOutsideTheText() {
        let store = EditorTextSynchronizationStore()
        let id = UUID()
        let view = display(id: id, text: "자막", store: store)
        for range in [NSRange(location: NSNotFound, length: 0), NSRange(location: 3, length: 0), NSRange(location: 1, length: Int.max)] {
            store.synchronize(.init(segmentID: id, text: "자막", selectedRange: range))
            #expect(view.mirroredSelection == nil && view.mirroredCaretRect == nil)
        }
    }

    @Test func passiveInputSelectionCannotOverwriteTheRealResponderState() {
        let controller = EditorTextInputNavigationController()
        let id = UUID()
        let input = SubtitleMultilineTextInputView(
            text: .constant("원래"), isFocused: .constant(false), font: .systemFont(ofSize: 18),
            textColor: .white, accessibilityIdentifier: "test.passive.mirror",
            keyboardNavigationController: controller, keyboardNavigationSegmentID: id
        )
        let coordinator = input.makeCoordinator()
        let view = SubtitleMultilineUITextView()
        view.text = "원래"
        view.delegate = coordinator
        coordinator.bindSynchronizedText(to: view)
        controller.synchronizeTextState(segmentID: id, text: "실제 입력", selectedRange: NSRange(location: 3, length: 0))
        #expect(view.text == "실제 입력")
        #expect(view.mirroredCaretRange == NSRange(location: 3, length: 0))
        view.selectedRange = NSRange(location: 0, length: 0)
        coordinator.textViewDidChangeSelection(view)
        #expect(controller.synchronizedTextState?.selectedRange == NSRange(location: 3, length: 0))
        coordinator.disconnectSynchronizedText()
    }
}
