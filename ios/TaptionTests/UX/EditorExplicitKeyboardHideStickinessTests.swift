import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner build 668 regression suite.
///
/// Two owner reports, one state machine:
///   - "숨김버튼 눌러도 다시 나오는 문제 발생"
///   - "키보드 숨김버튼으로 키보드가 숨겨지지 않음"
///
/// Root cause: every suppression that stopped the app re-summoning the software
/// keyboard was on a CLOCK (2s request, 5s latch), while the editing session it
/// had to outlive has none — the owner contract deliberately keeps the session
/// alive across an explicit hide. Build 668 (`33d1b25ec`) made the mismatch
/// reachable with no user action at all, because layout mode now derives from
/// keyboard height: the hide itself swaps the editor's top-level view branch,
/// SwiftUI rebuilds the focused text view, and a rebuilt view re-acquires first
/// responder. The same re-acquisition is what makes `isUserInitiatedKeyboardHide`
/// false on the *next* press, which is why the hide key then looks dead.
///
/// The fix is a clock-less, session-scoped intent — "this session does not ask
/// for the keyboard" — that gates only UNSOLICITED raises. It is not the B-4
/// clock-less-blocker anti-pattern: every clearer is a user-initiated edit
/// request that the flag does not gate.
struct EditorExplicitKeyboardHideStickinessTests {

    @MainActor
    @Test func hideImmediatelyAfterBoundaryDragRetiresTheSettlePreservation() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segmentID,
            edge: "end",
            behavior: "trim"
        )
        controller.endBoundaryDragKeyboardPreservation(segmentID: segmentID)

        #expect(controller.isBoundaryDragKeyboardPreservationActive)
        #expect(
            controller.classifySoftwareKeyboardDismissFromResponder(
                source: "keyboard_retention_text_field"
            )
        )
        #expect(!controller.isBoundaryDragKeyboardPreservationActive)
    }

    // MARK: - The hide sticks

    @MainActor
    @Test func explicitHideWithholdsTheKeyboardForTheWholeSession() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.prepareFastNavigationFocusAcquisition(to: segmentID)
        #expect(controller.isKeyboardRetentionActive)
        #expect(!controller.withholdsSoftwareKeyboardForEditingSession)

        controller.beginExplicitKeyboardHideRequest(for: segmentID)

        #expect(controller.withholdsSoftwareKeyboardForEditingSession)
        #expect(controller.suppressesUnsolicitedSoftwareKeyboardRaise)
        #expect(!controller.isKeyboardRetentionActive)
    }

    /// The 668 mechanism verbatim: the layout flip tears the editor view branch
    /// down and rebuilds it. That teardown preserves the hide, and the withhold
    /// must survive it — otherwise the rebuilt text view raises the keyboard.
    @MainActor
    @Test func withholdSurvivesTheViewTreeTeardownThatPreservesTheHide() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginExplicitKeyboardHideRequest(for: segmentID)
        controller.clear(
            preservingExplicitKeyboardHide: controller.isExplicitKeyboardHideSuppressionActive
        )

        #expect(controller.withholdsSoftwareKeyboardForEditingSession)
        #expect(controller.suppressesUnsolicitedSoftwareKeyboardRaise)

        // Nothing the rebuild does may put the keyboard back on screen.
        controller.keepKeyboardRetentionActive()
        #expect(!controller.isKeyboardRetentionActive)

        controller.prepareFastNavigationFocusAcquisition(to: segmentID)
        #expect(!controller.isKeyboardRetentionActive)

        controller.prepareSubtitleEditorTransfer(to: segmentID, preserveKeyboard: true)
        #expect(!controller.isKeyboardRetentionActive)

        #expect(!controller.beginEditExitKeyboardRetentionHold())
        #expect(!controller.isEditExitKeyboardRetentionHoldActive)

        controller.beginFastVerticalNavigation(to: UUID(), from: segmentID)
        #expect(controller.keyboardNavigationInteractionSourceID == nil)
    }

    /// A rebuilt text view carries whatever segment SwiftUI hands it — including
    /// a segment the hide never named. The withhold refuses all of them.
    @MainActor
    @Test func withholdSuppressesRefocusForEverySegmentNotJustTheHiddenOne() {
        let controller = EditorTextInputNavigationController()
        let hiddenSegmentID = UUID()
        let foreignSegmentID = UUID()

        controller.beginExplicitKeyboardHideRequest(for: hiddenSegmentID)

        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: hiddenSegmentID))
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: foreignSegmentID))

        // The clocked halves may be consumed by the transition; the withhold is
        // what still answers afterwards.
        controller.consumeExplicitKeyboardHideIfReady(focusedSegmentID: hiddenSegmentID)
        #expect(!controller.hasPendingExplicitKeyboardHide)
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: foreignSegmentID))
    }

    // MARK: - A deliberate entry still works (be6e52909)

    @MainActor
    @Test func userRequestedTextEditingEntryReleasesTheWithhold() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginExplicitKeyboardHideRequest(for: segmentID)
        #expect(controller.withholdsSoftwareKeyboardForEditingSession)

        controller.noteUserRequestedTextEditingEntry(source: "subtitle-editor-edit")

        #expect(!controller.withholdsSoftwareKeyboardForEditingSession)
        // The clocked latch is a separate concern and is untouched by a row tap.
        #expect(controller.isExplicitKeyboardHideLatched)
    }

    @MainActor
    @Test func pencilEntryReleasesTheWithholdEvenAfterTheLatchIsGone() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginExplicitKeyboardHideRequest(for: segmentID)
        controller.resumeTextEditingAfterExplicitKeyboardHide()

        #expect(!controller.withholdsSoftwareKeyboardForEditingSession)
        #expect(!controller.isExplicitKeyboardHideLatched)
        #expect(!controller.suppressesUnsolicitedSoftwareKeyboardRaise)

        // And the keyboard may be summoned again.
        controller.prepareFastNavigationFocusAcquisition(to: segmentID)
        #expect(controller.isKeyboardRetentionActive)
    }

    /// The clearer must be reachable: `resumeTextEditingAfterExplicitKeyboardHide`
    /// used to return early when the latch had already expired, which would have
    /// left a clock-less withhold with no way out.
    @MainActor
    @Test func withholdClearerRunsBeforeTheLatchArmedEarlyReturn() throws {
        let body = try Self.slice(
            of: "Taption/UX/Release/EditorTextInputNavigationController.swift",
            from: "func resumeTextEditingAfterExplicitKeyboardHide() {",
            to: "private func armExplicitKeyboardHideLatch()"
        )
        let clear = try #require(body.range(of: "noteUserRequestedTextEditingEntry("))
        let earlyReturn = try #require(body.range(of: "guard isExplicitKeyboardHideLatchArmed"))
        #expect(clear.lowerBound < earlyReturn.lowerBound)
    }

    /// `be6e52909`: with the keyboard up on a residual hold, tapping a row moves
    /// the caret to that row. That entry is gated on the CLOCKED value, never on
    /// the clock-less withhold — folding the two together would block row taps
    /// forever.
    @Test func rowTapEntryStaysGatedOnTheClockedSuppressionOnly() throws {
        let body = try Self.slice(
            of: "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift",
            from: "func beginSubtitleTextEditingCommon(",
            to: "func moveKeyboardNavigationUp()"
        )
        #expect(body.contains("isExplicitKeyboardHideSuppressionActive"))
        let guardRange = try #require(body.range(of: "isExplicitKeyboardHideSuppressionActive"))
        let clearRange = try #require(body.range(of: "noteUserRequestedTextEditingEntry("))
        // The release is the *consequence* of passing the gate, not a bypass.
        #expect(guardRange.lowerBound < clearRange.lowerBound)
        // And the withhold must not become a second gate on this entry point.
        let guardSlice = String(body[body.startIndex..<clearRange.lowerBound])
        #expect(!guardSlice.contains("suppressesUnsolicitedSoftwareKeyboardRaise"))
        #expect(!guardSlice.contains("withholdsSoftwareKeyboardForEditingSession"))
    }

    // MARK: - Every raise path reads the withhold

    /// Mutation guard: reverting any of these to the clocked predicate restores
    /// the 668 regression, so each one is named here.
    @Test func everyUnsolicitedKeyboardRaisePathReadsTheWithhold() throws {
        let controllerSource = try Self.source(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        for (function, terminator) in [
            ("private func activateKeyboardRetention() {", "let wasActive = isKeyboardRetentionActive"),
            ("func beginEditExitKeyboardRetentionHold() -> Bool {", "cancelPendingKeyboardRetentionRelease()"),
            ("func prepareKeyboardRetentionForViewReplacement() {", "let claimed ="),
            ("func beginFastVerticalNavigation(", "cancelPendingFocusAcquisitionShieldRelease()")
        ] {
            let body = try Self.slice(controllerSource, from: function, to: terminator)
            #expect(
                body.contains("suppressesUnsolicitedSoftwareKeyboardRaise"),
                "\(function) must gate on the session withhold, not only the clock"
            )
        }

        let lockBody = try Self.slice(
            of: "Taption/UI/Release/EditorCanvasView+Keyboard.swift",
            from: "var keepsKeyboardLockedDuringTextEditing: Bool {",
            to: "func recordHardwareKeyboardActivity("
        )
        #expect(lockBody.contains("suppressesUnsolicitedSoftwareKeyboardRaise"))

        let textInputSource = try Self.source(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )
        // Dismantle-time retention (the 668 view-branch swap) and the focus
        // admission fallback both have to see the withhold.
        let dismantle = try Self.slice(
            textInputSource,
            from: "static func dismantleUIView(",
            to: "final class Coordinator:"
        )
        #expect(dismantle.contains("suppressesUnsolicitedSoftwareKeyboardRaise"))
        #expect(!dismantle.contains("controller.isExplicitKeyboardHideSuppressionActive"))
        let admission = try Self.slice(
            textInputSource,
            from: "func focusAdmissionDecision(",
            to: "return KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision("
        )
        #expect(admission.contains("suppressesUnsolicitedSoftwareKeyboardRaise"))

        // A text view whose segment binding is not installed yet must be at
        // least as strict as one that has it.
        let unsegmented = try Self.slice(
            textInputSource,
            from: "private func shouldSuppressFocusForExplicitKeyboardHide(",
            to: "func logTextFocusEvent("
        )
        #expect(unsegmented.contains("suppressesUnsolicitedSoftwareKeyboardRaise"))
        #expect(!unsegmented.contains("return false"))
    }

    /// The withhold check must come first in `shouldSuppressRefocusAfterExplicitHide`,
    /// otherwise the expired clock short-circuits it away.
    @Test func refocusSuppressionConsultsTheWithholdBeforeTheClock() throws {
        let body = try Self.slice(
            of: "Taption/UX/Release/EditorTextInputNavigationController.swift",
            from: "func shouldSuppressRefocusAfterExplicitHide(",
            to: "func consumeExplicitKeyboardHideIfReady("
        )
        let withhold = try #require(body.range(of: "withholdsSoftwareKeyboardForEditingSession"))
        let clocked = try #require(body.range(of: "isExplicitKeyboardHideSuppressionActive"))
        #expect(withhold.lowerBound < clocked.lowerBound)
    }

    // MARK: - 33d1b25ec (668) contract: one source for layout and visibility

    @Test func editingLayoutStillProvesAKeyboardIsOnScreen() {
        // The 667 pair — editing layout with no keyboard — stays unrepresentable.
        for presented in [true, false] {
            #expect(
                EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                    editorUIMode: .landscapeEditing,
                    isSoftwareKeyboardPresented: presented,
                    hasKeyboardNavigationContext: false
                )
            )
        }
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                isEditingOrRetaining: true,
                isSoftwareKeyboardPresented: false
            ) == .landscapeNormal
        )
        #expect(
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                isEditingOrRetaining: true,
                isSoftwareKeyboardPresented: true
            ) == .landscapeEditing
        )
    }

    /// Owner 668 "편집이 안 됨": the layout lags the keyboard by a rise/fall
    /// animation, so a NON-editing layout must not claim there is no keyboard.
    /// `TimelineEditingAvailabilityPolicy` reads this value as
    /// `preservesSoftwareKeyboardEditingSession`; reporting false while a real
    /// keyboard was on screen dismissed the editor out from under it.
    @Test func normalLayoutDoesNotDenyAKeyboardThatIsMeasuredOnScreen() {
        #expect(
            EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: .landscapeNormal,
                isSoftwareKeyboardPresented: true,
                hasKeyboardNavigationContext: true
            )
        )
        #expect(
            !EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: .landscapeNormal,
                isSoftwareKeyboardPresented: false,
                hasKeyboardNavigationContext: true
            )
        )
        #expect(
            !EditorUIMode.isSoftwareKeyboardVisibleDuringEditing(
                editorUIMode: .landscapeNormal,
                isSoftwareKeyboardPresented: true,
                hasKeyboardNavigationContext: false
            )
        )
    }

    // MARK: - Owner: no margin above the keyboard in edit mode

    /// Owner, asked twice: "편집모드에서 키보드 위 마진 없애라고 했는데 이거 언제
    /// 없어지냐". The touch widget is the bottom-most edit-mode frame, so its
    /// bottom edge IS the gap the owner is looking at.
    @Test func editModeTouchWidgetBottomSitsExactlyOnTheKeyboardTop() throws {
        let container = CGSize(width: 1366, height: 1024)
        for keyboardHeight in [CGFloat(320), 380, 420] {
            let layout = try #require(
                EditorFrameLayout.landscapeEditing(
                    containerSize: container,
                    topReservedHeight: 24,
                    keyboardHeight: keyboardHeight
                )
            )
            let keyboardTopY = container.height - keyboardHeight
            #expect(layout.keyboardTopY == keyboardTopY)
            let touchpad = try #require(layout.slot(for: .touchpad)?.frame)
            #expect(touchpad.maxY == keyboardTopY)
        }
        #expect(EditorFrameLayout.landscapeEditingKeyboardSafetyInset == 0)
    }

    /// The rule with the keyboard hidden: there is no edit-mode layout at all,
    /// so there is nothing that could leave a band. The frame builder and
    /// `EditorUIMode.resolve` must agree on that threshold — reading two copies
    /// is what produced the 667 mismatch.
    @Test func editModeFramesAndEditingModeShareOneKeyboardThreshold() {
        let container = CGSize(width: 1366, height: 1024)
        let threshold = EditorKeyboardLayoutPolicy.presentedSoftwareKeyboardMinimumHeight
        func frames(_ keyboardHeight: CGFloat) -> EditorFrameLayout? {
            EditorFrameLayout.landscapeEditing(
                containerSize: container,
                topReservedHeight: 24,
                keyboardHeight: keyboardHeight
            )
        }
        func mode(_ keyboardHeight: CGFloat) -> EditorUIMode? {
            EditorUIMode.resolve(
                baseMode: .padLandscape,
                isEditingOrRetaining: true,
                isSoftwareKeyboardPresented: EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
                    measuredHeight: keyboardHeight,
                    isHardwareKeyboardActive: false
                )
            )
        }
        for keyboardHeight in [CGFloat(0), threshold - 1, threshold] {
            #expect(frames(keyboardHeight) == nil)
            #expect(mode(keyboardHeight) == .landscapeNormal)
        }
        #expect(frames(threshold + 1) != nil)
        #expect(mode(threshold + 1) == .landscapeEditing)
    }

    // MARK: - Helpers

    private static func source(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func slice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private static func slice(
        of relativePath: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        try slice(source(relativePath), from: startToken, to: endToken)
    }
}
