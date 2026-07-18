import Testing
@testable import Taption

/// Owner absolute rule: pressing the soft-keyboard hide ALWAYS dismisses. These
/// lock in the predicate that force-dismisses only a genuine user hide and never
/// a transient will-hide emitted during row navigation / boundary drag.
struct KeyboardUserInitiatedHidePolicyTests {
    /// All-clear = a genuine user hide (returns true). Individual tests flip one
    /// flag to prove that navigation signal blocks the force-dismiss.
    private func evaluate(
        hasEditingSession: Bool = true,
        keyboardWasVisibleDuringTextEditingSession: Bool = true,
        activeTextViewIsFirstResponder: Bool = true,
        isHardwareKeyboardActive: Bool = false,
        isFloatingNavigationInteractionActive: Bool = false,
        hasPendingSubtitleEditorTransfer: Bool = false,
        isBlockingFocusAcquisitionForKeyboardHide: Bool = false,
        isBoundaryDragKeyboardPreservationActive: Bool = false,
        hasRecentBoundaryJumpPreservation: Bool = false,
        hasRecentKeyboardPreservingTouch: Bool = false,
        hasPendingKeyboardRetentionInput: Bool = false,
        hasRecentSubtitleListScrollRetention: Bool = false
    ) -> Bool {
        KeyboardNavigationOverlayPolicy.isUserInitiatedKeyboardHide(
            hasEditingSession: hasEditingSession,
            keyboardWasVisibleDuringTextEditingSession: keyboardWasVisibleDuringTextEditingSession,
            activeTextViewIsFirstResponder: activeTextViewIsFirstResponder,
            isHardwareKeyboardActive: isHardwareKeyboardActive,
            isFloatingNavigationInteractionActive: isFloatingNavigationInteractionActive,
            hasPendingSubtitleEditorTransfer: hasPendingSubtitleEditorTransfer,
            isBlockingFocusAcquisitionForKeyboardHide: isBlockingFocusAcquisitionForKeyboardHide,
            isBoundaryDragKeyboardPreservationActive: isBoundaryDragKeyboardPreservationActive,
            hasRecentBoundaryJumpPreservation: hasRecentBoundaryJumpPreservation,
            hasRecentKeyboardPreservingTouch: hasRecentKeyboardPreservingTouch,
            hasPendingKeyboardRetentionInput: hasPendingKeyboardRetentionInput,
            hasRecentSubtitleListScrollRetention: hasRecentSubtitleListScrollRetention
        )
    }

    @Test func GenuineUserHideForcesDismiss() {
        #expect(evaluate())
    }

    @Test func RequiresAnActiveEditingSession() {
        #expect(!evaluate(hasEditingSession: false))
    }

    @Test func RequiresTheKeyboardToHaveBeenVisible() {
        // A never-shown transient hide must not force a dismiss.
        #expect(!evaluate(keyboardWasVisibleDuringTextEditingSession: false))
    }

    @Test func DetachedTextInputHideIsLifecycleChurnNotAUserHide() {
        #expect(!evaluate(activeTextViewIsFirstResponder: false))
    }

    @Test func HardwareKeyboardHideIsNotASoftHide() {
        #expect(!evaluate(isHardwareKeyboardActive: true))
    }

    @Test func EveryNavigationShieldBlocksTheForceDismiss() {
        // Each of these is a "keyboard must survive" navigation signal — with any
        // one set, the hide is a transient nav hide, not a user hide.
        #expect(!evaluate(isFloatingNavigationInteractionActive: true))
        #expect(!evaluate(hasPendingSubtitleEditorTransfer: true))
        #expect(!evaluate(isBlockingFocusAcquisitionForKeyboardHide: true))
        #expect(!evaluate(isBoundaryDragKeyboardPreservationActive: true))
        #expect(!evaluate(hasRecentBoundaryJumpPreservation: true))
        #expect(!evaluate(hasRecentKeyboardPreservingTouch: true))
        #expect(!evaluate(hasPendingKeyboardRetentionInput: true))
        // Owner (07-18, v353 device log): a manual subtitle-list scroll that
        // virtualized the focused row is a transient hide, not a user hide.
        #expect(!evaluate(hasRecentSubtitleListScrollRetention: true))
    }

    @Test @MainActor func subtitleListScrollShieldIsShortAndArmsOnScrollActivity() {
        // The scroll-virtualization shield is a transient-hide absorber like its
        // twins, so it must be short enough that a settled user hide still
        // dismisses.
        #expect(EditorTextInputNavigationController.subtitleListScrollRetentionMaximumAge <= 0.5)

        let controller = EditorTextInputNavigationController()
        #expect(!controller.hasRecentSubtitleListScroll())
        controller.noteSubtitleListScrollActivity()
        #expect(controller.hasRecentSubtitleListScroll())
        // Long-expired: a scroll from the distant past no longer shields a hide.
        #expect(!controller.hasRecentSubtitleListScroll(maximumAge: -1))
    }

    @Test func SettledEditInsideRetentionWindowStillDismisses() {
        // Key design point: retention being active alone (no nav shield, no
        // pending transfer/input) must NOT block the user hide — otherwise the
        // iPad hide key wouldn't dismiss a settled edit. `isKeyboardRetentionActive`
        // is deliberately absent from the predicate, so this returns true.
        #expect(evaluate())
    }

    @Test func DetachedTextInputRebuildIsPreservedOnlyWithoutAnExplicitHide() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveDetachedTextInputKeyboardHide(
                hasEditingSession: true,
                keyboardWasVisibleDuringTextEditingSession: true,
                activeTextViewIsFirstResponder: false,
                keyboardRetentionTextFieldIsFirstResponder: false,
                hasAnyActiveTextInputRegistration: false,
                hasPendingExplicitKeyboardHide: false,
                isHardwareKeyboardActive: false
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveDetachedTextInputKeyboardHide(
                hasEditingSession: true,
                keyboardWasVisibleDuringTextEditingSession: true,
                activeTextViewIsFirstResponder: false,
                keyboardRetentionTextFieldIsFirstResponder: false,
                hasAnyActiveTextInputRegistration: false,
                hasPendingExplicitKeyboardHide: true,
                isHardwareKeyboardActive: false
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveDetachedTextInputKeyboardHide(
                hasEditingSession: true,
                keyboardWasVisibleDuringTextEditingSession: true,
                activeTextViewIsFirstResponder: true,
                keyboardRetentionTextFieldIsFirstResponder: false,
                hasAnyActiveTextInputRegistration: true,
                hasPendingExplicitKeyboardHide: false,
                isHardwareKeyboardActive: false
            )
        )
    }
    @Test @MainActor func boundaryJumpShieldIsShortAndClearsOnExplicitHide() {
        // Owner bug (2026-07-17): a 1.5s window swallowed the hide button for
        // a second and a half after every <</>> jump. The shield only needs to
        // absorb the OS's trailing transient will-hide around the jump's
        // 150ms settle.
        #expect(EditorTextInputNavigationController.boundaryJumpUserHideShieldMaximumAge <= 0.5)

        let controller = EditorTextInputNavigationController()
        controller.noteBoundaryJumpKeyboardPreservation()
        #expect(controller.hasRecentBoundaryJumpKeyboardPreservation(
            maximumAge: EditorTextInputNavigationController.boundaryJumpUserHideShieldMaximumAge
        ))
        controller.clearBoundaryJumpKeyboardPreservation()
        #expect(!controller.hasRecentBoundaryJumpKeyboardPreservation(maximumAge: 10))
    }

    @Test @MainActor func preservingTouchShieldIsShortLikeItsBoundaryJumpTwin() {
        // The jump shield's sibling: three bare 0.8 literals at the user-hide
        // call sites swallowed the press for most of a second after ANY
        // keyboard-preserving touch. Same job as the jump shield (absorb the
        // OS's trailing transient will-hide), so the same size.
        #expect(EditorTextInputNavigationController.preservingTouchUserHideShieldMaximumAge <= 0.5)
    }

    @Test @MainActor func strandedNavigationInteractionLatchCannotOutliveAHandoff() {
        // The latch has no paired release on a throttled jump or an aborted
        // deferred focus, so it must age out on its own. It has to outlast a
        // real focus acquisition (focusAcquisitionShieldReleaseDelay = 1.15s)
        // and still be long gone before the user's next deliberate hide press.
        #expect(EditorTextInputNavigationController.keyboardNavigationInteractionLatchMaximumAge > 1.15)
        #expect(EditorTextInputNavigationController.keyboardNavigationInteractionLatchMaximumAge <= 1.5)
    }

}
