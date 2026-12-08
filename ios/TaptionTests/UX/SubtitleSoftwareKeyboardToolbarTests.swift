import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
@Suite(.serialized)
struct SubtitleSoftwareKeyboardToolbarTests {
    @Test func controlsHaveRequestedOrderLocalizedNamesAndAvailableIcons() {
        #expect(SubtitleSoftwareKeyboardAction.allCases == [
            .backspace, .cursorLeft, .lineBreak, .cursorRight, .space
        ])
        let english = AppUILocalization.english
        let korean = AppUILocalization(language: .korean)
        #expect(SubtitleSoftwareKeyboardAction.allCases.map {
            english.text(key: $0.localizationKey, source: "")
        } == ["Backspace", "Move cursor left", "Insert line break", "Move cursor right", "Space"])
        #expect(SubtitleSoftwareKeyboardAction.allCases.map {
            korean.text(key: $0.localizationKey, source: "")
        } == ["백스페이스", "커서 왼쪽 이동", "줄바꿈", "커서 오른쪽 이동", "스페이스"])
        for action in SubtitleSoftwareKeyboardAction.allCases {
            #expect(UIImage(systemName: action.systemImage) != nil)
        }
    }

    @Test func visibilityRequiresSoftwareKeyboardEditingAndUnlockedDocument() {
        for editing in [false, true] {
            for hardware in [false, true] {
                for blocked in [false, true] {
                    for height: CGFloat in [0, 80, 81, 498] {
                        #expect(SubtitleSoftwareKeyboardToolbarLayout.isVisible(
                            isEditing: editing, keyboardHeight: height,
                            hardwareKeyboardActive: hardware, isBlocked: blocked
                        ) == (editing && !hardware && !blocked && height > 80))
                    }
                }
            }
        }
    }

    @Test func tabletAndPhoneFramesStayAboveTransportWithFullTouchTargets() throws {
        #expect(SubtitleSoftwareKeyboardToolbarLayout.buttonSize >= 44)
        for container in [CGRect(x: 0, y: 24, width: 1376, height: 1008),
                          CGRect(x: 0, y: 59, width: 393, height: 759),
                          CGRect(x: 18, y: 40, width: 320, height: 550)] {
            for centerX in [container.minX + 60, container.midX, container.maxX - 60] {
                let transport = CGRect(x: centerX - 60, y: container.minY + 350,
                                       width: 120, height: 44)
                let frame = try #require(SubtitleSoftwareKeyboardToolbarLayout.frame(
                    transport: transport, container: container
                ))
                #expect(frame.minX >= 0)
                #expect(frame.maxX <= container.width)
                #expect(frame.maxY < transport.minY - container.minY)
                // Five editing actions plus the kaomoji picker button.
                #expect(frame.width == 306 && frame.height == 56)
            }
        }
        #expect(SubtitleSoftwareKeyboardToolbarLayout.frame(
            transport: .zero, container: CGRect(x: 0, y: 0, width: 393, height: 759)
        ) == nil)
    }

    @Test func softBreakAtStartMiddleAndEndKeepsFocusWithoutReturnOrHardwareEvents() throws {
        let fixture = Fixture(text: "가👋나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        var returnCount = 0
        var hardwareEvents = 0
        fixture.textView.onReturnWithoutShift = { returnCount += 1 }
        let observer = NotificationCenter.default.addObserver(
            forName: .taptionHardwareKeyboardActivity, object: nil, queue: nil
        ) { _ in hardwareEvents += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        for (offset, expected) in [(0, "\n가👋나"), (1, "가\n👋나"), (4, "가👋나\n")] {
            fixture.textView.text = "가👋나"
            fixture.textView.selectedRange = NSRange(location: offset, length: 0)
            #expect(fixture.apply(.lineBreak))
            #expect(fixture.textView.text == expected)
            #expect(fixture.textView.selectedRange == NSRange(location: offset + 1, length: 0))
            #expect(fixture.controller.synchronizedTextState?.text == expected)
            #expect(fixture.textView.isFirstResponder)
        }
        #expect(fixture.delegate.changes == 3)
        #expect(fixture.delegate.returnRequests == 0)
        #expect(returnCount == 0)
        #expect(hardwareEvents == 0)
    }

    @Test func compactPhonePlacementLeavesTextAndPreviewControlsUncovered() throws {
        let container = CGRect(x: 0, y: 0, width: 390, height: 844)
        let preview = CGRect(x: 0, y: 47, width: 390, height: 205)
        let transport = CGRect(x: 18, y: 326, width: 420, height: 61)
        let editor = CGRect(x: 0, y: 252, width: 390, height: 96)
        let frame = try #require(SubtitleSoftwareKeyboardToolbarLayout.frame(
            transport: transport, container: container, compactPreview: preview
        ))
        #expect(frame.midX == 195)
        #expect(frame.minY >= preview.minY + 50)
        #expect(frame.maxY <= preview.maxY - 50)
        #expect(!frame.intersects(editor))
        #expect(!frame.intersects(transport))
        #expect(SubtitleSoftwareKeyboardToolbarLayout.frame(
            transport: transport, container: container,
            compactPreview: CGRect(x: 0, y: 47, width: 390, height: 90)
        ) == nil)
    }

    @Test func videoTouchExclusionTracksOnlyVisibleAttachedControlBounds() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        let container = UIView(frame: CGRect(x: 40, y: 80, width: 300, height: 150))
        root.view.addSubview(container)
        let control = UIView(frame: CGRect(x: 20, y: 30, width: 256, height: 56))
        container.addSubview(control)
        VideoSurfaceControlExclusionRegistry.register(control)
        defer {
            VideoSurfaceControlExclusionRegistry.unregister(control)
            window.isHidden = true
        }
        let point = CGPoint(x: 100, y: 125)
        #expect(VideoSurfaceControlExclusionRegistry.contains(point, in: window))
        #expect(!VideoSurfaceControlExclusionRegistry.contains(CGPoint(x: 100, y: 180), in: window))
        #expect(!VideoSurfaceControlExclusionRegistry.contains(point, in: UIWindow()))
        container.isHidden = true
        #expect(!VideoSurfaceControlExclusionRegistry.contains(point, in: window))
        container.isHidden = false
        control.frame.origin.y += 100
        #expect(!VideoSurfaceControlExclusionRegistry.contains(point, in: window))
        control.frame.origin.y -= 100
        control.removeFromSuperview()
        #expect(!VideoSurfaceControlExclusionRegistry.contains(point, in: window))
        container.addSubview(control)
        VideoSurfaceControlExclusionRegistry.unregister(control)
        #expect(!VideoSurfaceControlExclusionRegistry.contains(point, in: window))
    }

    @Test func softBreakReplacesSelectionAndCommitsKoreanComposition() throws {
        let fixture = Fixture(text: "A👨‍👩‍👧‍👦B")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: ("👨‍👩‍👧‍👦" as NSString).length)
        #expect(fixture.apply(.lineBreak))
        #expect(fixture.textView.text == "A\nB")
        fixture.textView.text = "AB"
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        fixture.textView.setMarkedText("한글", selectedRange: NSRange(location: 2, length: 0))
        #expect(fixture.apply(.lineBreak))
        #expect(fixture.textView.text == "A한글\nB")
        #expect(fixture.textView.markedTextRange == nil)
        #expect(fixture.controller.synchronizedTextState?.selectedRange == NSRange(location: 4, length: 0))
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func lineLimitRejectsBreakWithoutChangingTextOrSelection() throws {
        let original = Array(repeating: "한 줄", count: 20).joined(separator: "\n")
        let fixture = Fixture(text: original)
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        #expect(!fixture.apply(.lineBreak))
        #expect(fixture.textView.text == original)
        #expect(fixture.textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(fixture.delegate.changes == 0)
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func cursorMovesOneComposedCharacterAndSynchronizesPassiveCaret() throws {
        let characters = ["가", "👨‍👩‍👧‍👦", "e\u{301}", "🇰🇷", "나"]
        let fixture = Fixture(text: characters.joined())
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 0, length: 0)
        var offset = 0
        #expect(!fixture.apply(.cursorLeft))
        for character in characters {
            #expect(fixture.apply(.cursorRight))
            offset += (character as NSString).length
            #expect(fixture.textView.selectedRange == NSRange(location: offset, length: 0))
            #expect(fixture.controller.synchronizedTextState?.selectedRange == fixture.textView.selectedRange)
        }
        #expect(!fixture.apply(.cursorRight))
        for character in characters.reversed() {
            #expect(fixture.apply(.cursorLeft))
            offset -= (character as NSString).length
            #expect(fixture.textView.selectedRange == NSRange(location: offset, length: 0))
        }
        #expect(fixture.textView.text == characters.joined())
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func cursorCollapsesSelectionInRequestedDirection() throws {
        let fixture = Fixture(text: "가👋나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 2)
        #expect(fixture.apply(.cursorLeft))
        #expect(fixture.textView.selectedRange == NSRange(location: 1, length: 0))
        fixture.textView.selectedRange = NSRange(location: 1, length: 2)
        #expect(fixture.apply(.cursorRight))
        #expect(fixture.textView.selectedRange == NSRange(location: 3, length: 0))
    }

    @Test func backspaceAndSpaceUseNativeSelectionAndKeepFocus() throws {
        let fixture = Fixture(text: "가👋나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 3, length: 0)
        #expect(fixture.apply(.backspace))
        #expect(fixture.textView.text == "가나")
        #expect(fixture.textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(fixture.apply(.space))
        #expect(fixture.textView.text == "가 나")
        fixture.textView.selectedRange = NSRange(location: 0, length: 2)
        #expect(fixture.apply(.space))
        #expect(fixture.textView.text == " 나")
        #expect(fixture.controller.synchronizedTextState?.text == " 나")
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func actionsRejectStaleTargetLockedTextAndUnfocusedInput() throws {
        let fixture = Fixture(text: "AB")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        for action in SubtitleSoftwareKeyboardAction.allCases {
            #expect(!fixture.controller.performSoftwareKeyboardAction(action, for: UUID()))
        }
        fixture.textView.isEditable = false
        for action in SubtitleSoftwareKeyboardAction.allCases { #expect(!fixture.apply(action)) }
        fixture.textView.isEditable = true
        fixture.textView.resignFirstResponder()
        try #require(!fixture.textView.isFirstResponder)
        for action in SubtitleSoftwareKeyboardAction.allCases { #expect(!fixture.apply(action)) }
        #expect(fixture.textView.text == "AB")
        fixture.controller.clear()
        #expect(!fixture.apply(.space))
    }

    /// `KAO1125A01`: a picked kaomoji goes in at the caret (or over the
    /// selection) of the edited subtitle, publishes the text, and the text view
    /// keeps first responder so typing continues.
    @Test func kaomojiSnippetInsertsAtCaretReplacesSelectionAndKeepsFocus() throws {
        let fixture = Fixture(text: "가👋나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        #expect(fixture.controller.insertSoftwareKeyboardSnippet("(´・ω・｀)", for: fixture.id))
        #expect(fixture.textView.text == "가(´・ω・｀)👋나")
        let caret = ("가(´・ω・｀)" as NSString).length
        #expect(fixture.textView.selectedRange == NSRange(location: caret, length: 0))
        #expect(fixture.controller.synchronizedTextState?.text == "가(´・ω・｀)👋나")
        #expect(fixture.controller.synchronizedTextState?.selectedRange == fixture.textView.selectedRange)
        #expect(fixture.textView.isFirstResponder)

        fixture.textView.selectedRange = NSRange(location: 0, length: caret)
        #expect(fixture.controller.insertSoftwareKeyboardSnippet("ヽ(°〇°)ﾉ", for: fixture.id))
        #expect(fixture.textView.text == "ヽ(°〇°)ﾉ👋나")
        #expect(fixture.delegate.changes >= 2)
    }

    /// `KAOSRC1208`: the search word typed after the picker opened is replaced
    /// by the pick, so the kaomoji lands at the caret the picker opened on and
    /// the subtitle stays in editing.
    @Test func pickAfterTypedSearchLandsAtTheOriginalCaretAndKeepsEditing() throws {
        let fixture = Fixture(text: "가👋나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        let opened = try #require(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id))
        #expect(opened.text == "가👋나")
        #expect(opened.selection == NSRange(location: 1, length: 0))
        let anchor = KaomojiPickerSearchAnchor(text: opened.text, selection: opened.selection)

        // The keyboard types the search word into the subtitle itself.
        fixture.textView.insertText("고양이")
        #expect(fixture.textView.isFirstResponder)
        let now = try #require(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id))
        let typed = try #require(
            KaomojiPickerSearchPolicy.typed(since: anchor, text: now.text, selection: now.selection)
        )
        #expect(typed.query == "고양이")
        #expect(typed.range == NSRange(location: 1, length: 3))

        let changes = fixture.delegate.changes
        #expect(fixture.controller.insertSoftwareKeyboardSnippet("(=^・ω・^=)", for: fixture.id, replacing: typed.range))
        // The search word is gone; the kaomoji sits where the caret was.
        #expect(fixture.textView.text == "가(=^・ω・^=)👋나")
        let caret = ("가(=^・ω・^=)" as NSString).length
        #expect(fixture.textView.selectedRange == NSRange(location: caret, length: 0))
        #expect(fixture.controller.synchronizedTextState?.text == "가(=^・ω・^=)👋나")
        #expect(fixture.controller.synchronizedTextState?.selectedRange == fixture.textView.selectedRange)
        #expect(fixture.delegate.changes > changes)
        #expect(fixture.textView.isFirstResponder)
        #expect(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id)?.text == "가(=^・ω・^=)👋나")
    }

    /// `KAOCLR1208`: closing the picker without a pick takes the typed search
    /// word out again; the text and the caret are as they were before it.
    @Test func closingWithoutAPickRemovesTheTypedWordAndRestoresTheCaret() throws {
        let fixture = Fixture(text: "가👋나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        let opened = try #require(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id))
        let anchor = KaomojiPickerSearchAnchor(text: opened.text, selection: opened.selection)

        fixture.textView.insertText("고양이 ")
        let now = try #require(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id))
        let range = try #require(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: anchor, text: now.text, selection: now.selection
        ))
        #expect(range == NSRange(location: 1, length: 4))

        let changes = fixture.delegate.changes
        #expect(fixture.controller.removeSoftwareKeyboardTypedSearch(range, for: fixture.id))
        #expect(fixture.textView.text == "가👋나")
        #expect(fixture.textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(fixture.controller.synchronizedTextState?.text == "가👋나")
        #expect(fixture.controller.synchronizedTextState?.selectedRange == NSRange(location: 1, length: 0))
        #expect(fixture.delegate.changes > changes)
        #expect(fixture.textView.isFirstResponder)
        // Nothing is left to remove a second time.
        let after = try #require(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id))
        #expect(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: anchor, text: after.text, selection: after.selection
        ) == nil)
    }

    @Test func closingWithoutAPickRemovesAHangulSyllableStillBeingComposed() throws {
        let fixture = Fixture(text: "가나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        let anchor = KaomojiPickerSearchAnchor(text: "가나", selection: NSRange(location: 1, length: 0))
        fixture.textView.insertText("고")
        fixture.textView.setMarkedText("얌", selectedRange: NSRange(location: 1, length: 0))
        try #require(fixture.textView.text == "가고얌나")
        let now = try #require(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id))
        let range = try #require(KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
            since: anchor, text: now.text, selection: now.selection
        ))
        #expect(range == NSRange(location: 1, length: 2))
        #expect(fixture.controller.removeSoftwareKeyboardTypedSearch(range, for: fixture.id))
        #expect(fixture.textView.text == "가나")
        #expect(fixture.textView.markedTextRange == nil)
        #expect(fixture.textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(fixture.controller.synchronizedTextState?.text == "가나")
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func typedSearchRemovalRejectsStaleTargetsAndBadRanges() throws {
        let fixture = Fixture(text: "가고양이나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        let word = NSRange(location: 1, length: 3)
        #expect(!fixture.controller.removeSoftwareKeyboardTypedSearch(word, for: UUID()))
        #expect(!fixture.controller.removeSoftwareKeyboardTypedSearch(NSRange(location: 1, length: 0), for: fixture.id))
        #expect(!fixture.controller.removeSoftwareKeyboardTypedSearch(NSRange(location: 3, length: 9), for: fixture.id))
        fixture.textView.isEditable = false
        #expect(!fixture.controller.removeSoftwareKeyboardTypedSearch(word, for: fixture.id))
        fixture.textView.isEditable = true
        fixture.textView.resignFirstResponder()
        #expect(!fixture.controller.removeSoftwareKeyboardTypedSearch(word, for: fixture.id))
        #expect(fixture.textView.text == "가고양이나")
    }

    @Test func pickAfterTypedSearchReplacesAHangulSyllableStillBeingComposed() throws {
        let fixture = Fixture(text: "가나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        // What a Korean keyboard leaves while "토끼" is one vowel short.
        fixture.textView.setMarkedText("톢", selectedRange: NSRange(location: 1, length: 0))
        try #require(fixture.textView.text == "가톢나")
        #expect(fixture.controller.insertSoftwareKeyboardSnippet(
            "(・x・)", for: fixture.id, replacing: NSRange(location: 1, length: 1)
        ))
        #expect(fixture.textView.text == "가(・x・)나")
        #expect(fixture.textView.markedTextRange == nil)
        #expect(fixture.controller.synchronizedTextState?.text == "가(・x・)나")
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func artPickAfterTypedSearchReplacesTheWordAndKeepsItsOwnLines() throws {
        let fixture = Fixture(text: "가나")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        fixture.textView.insertText("토끼")
        let lines = ["{\\___/}", "( • ㅁ•)", "/ >🐰"]
        #expect(fixture.controller.insertSoftwareKeyboardArt(
            lines, for: fixture.id, replacing: NSRange(location: 1, length: 2)
        ))
        let text = try #require(fixture.textView.text)
        #expect(!text.contains("토끼"))
        #expect(text.hasPrefix("가"))
        #expect(text.hasSuffix("나"))
        #expect(text.contains(lines.joined(separator: "\n")))
        // The same result as picking at that caret with nothing typed.
        let plain = Fixture(text: "가나")
        defer { plain.close() }
        try #require(plain.textView.isFirstResponder)
        plain.textView.selectedRange = NSRange(location: 1, length: 0)
        #expect(plain.controller.insertSoftwareKeyboardArt(lines, for: plain.id))
        #expect(plain.textView.text == text)
        #expect(fixture.controller.synchronizedTextState?.text == text)
        #expect(fixture.textView.isFirstResponder)
    }

    @Test func pickWithARangeOutsideTheTextIsRejectedAndChangesNothing() throws {
        let fixture = Fixture(text: "AB")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        fixture.textView.selectedRange = NSRange(location: 1, length: 0)
        for range in [NSRange(location: 3, length: 0), NSRange(location: 1, length: 2), NSRange(location: -1, length: 1)] {
            #expect(!fixture.controller.insertSoftwareKeyboardSnippet("(^o^)", for: fixture.id, replacing: range))
            #expect(!fixture.controller.insertSoftwareKeyboardArt(["a", "b"], for: fixture.id, replacing: range))
        }
        #expect(fixture.textView.text == "AB")
        #expect(fixture.textView.selectedRange == NSRange(location: 1, length: 0))
        #expect(fixture.controller.softwareKeyboardSnippetContext(for: UUID()) == nil)
        fixture.textView.resignFirstResponder()
        #expect(fixture.controller.softwareKeyboardSnippetContext(for: fixture.id) == nil)
    }

    @Test func kaomojiSnippetRejectsStaleTargetLockedTextUnfocusedInputAndEmptyText() throws {
        let fixture = Fixture(text: "AB")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        #expect(!fixture.controller.insertSoftwareKeyboardSnippet("(^o^)", for: UUID()))
        #expect(!fixture.controller.insertSoftwareKeyboardSnippet("", for: fixture.id))
        fixture.textView.isEditable = false
        #expect(!fixture.controller.insertSoftwareKeyboardSnippet("(^o^)", for: fixture.id))
        fixture.textView.isEditable = true
        fixture.textView.resignFirstResponder()
        try #require(!fixture.textView.isFirstResponder)
        #expect(!fixture.controller.insertSoftwareKeyboardSnippet("(^o^)", for: fixture.id))
        #expect(fixture.textView.text == "AB")
    }

    @Test func kaomojiButtonHasAnIconAndLocalizedLabelAndHint() {
        #expect(UIImage(systemName: SubtitleSoftwareKeyboardToolbarLayout.kaomojiSystemImage) != nil)
        let english = AppUILocalization.english
        let korean = AppUILocalization(language: .korean)
        #expect(english.text(key: "editor.keyboard.kaomoji", source: "") == "Kaomoji")
        #expect(korean.text(key: "editor.keyboard.kaomoji", source: "") == "카오모지")
        #expect(!english.text(key: "editor.keyboard.kaomoji.hint", source: "").isEmpty)
        #expect(korean.text(key: "editor.keyboard.kaomoji.hint", source: "").contains("커서"))
    }

    @Test func backspaceMergeDoesNotOverwriteNewTargetSynchronization() throws {
        let fixture = Fixture(text: "original")
        defer { fixture.close() }
        try #require(fixture.textView.isFirstResponder)
        let incoming = SubtitleMultilineUITextView()
        incoming.text = "merged"
        let incomingID = UUID()
        fixture.textView.selectedRange = NSRange(location: 0, length: 0)
        fixture.textView.onDeleteBackwardAtDocumentStart = {
            fixture.controller.register(textView: incoming, mode: .timeline, segmentID: incomingID)
            return true
        }
        #expect(fixture.apply(.backspace))
        #expect(fixture.controller.synchronizedTextState?.segmentID == incomingID)
        #expect(fixture.controller.synchronizedTextState?.text == "merged")
        #expect(!fixture.apply(.lineBreak))
    }

    @MainActor
    private final class Delegate: NSObject, UITextViewDelegate {
        var changes = 0
        var returnRequests = 0
        func textViewDidChange(_ textView: UITextView) { changes += 1 }
        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange,
                      replacementText text: String) -> Bool {
            if text == "\n" { returnRequests += 1 }
            return true
        }
    }

    @MainActor
    private final class Fixture {
        let controller = EditorTextInputNavigationController()
        let id = UUID()
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 120))
        let delegate = Delegate()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 759))

        init(text: String) {
            let root = UIViewController()
            window.rootViewController = root
            root.view.addSubview(textView)
            textView.text = text
            textView.delegate = delegate
            window.makeKeyAndVisible()
            controller.register(textView: textView, mode: .timeline, segmentID: id)
            textView.becomeFirstResponder()
        }

        func apply(_ action: SubtitleSoftwareKeyboardAction) -> Bool {
            controller.performSoftwareKeyboardAction(action, for: id)
        }

        func close() {
            textView.onDeleteBackwardAtDocumentStart = nil
            controller.clear()
            window.isHidden = true
        }
    }
}
