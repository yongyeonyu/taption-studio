import Foundation
import Testing
import UIKit
@testable import Taption

/// B-4 regression suite: "the code that clears a suppression must not sit
/// downstream of the gate that suppression closes, and every suppression must
/// carry a clock."
///
/// The soft-keyboard-never-appears family on build 653/654 all shared one shape.
/// A state that turns off `allowsFocusAcquisition` (directly, or through
/// `shouldSuppressSubtitleEditorRowTextFocus`) was armed, and the only code able
/// to disarm it could only run *after* passing a gate that state was closing.
/// Editing chrome stayed lit, the caret looked right, and `becomeFirstResponder`
/// was never attempted — exactly "edit mode with no software keyboard".
///
/// Two invariants are enforced here:
///   1. ORDER — each clear precedes, in source order, every early return of the
///      entry point it unblocks.
///   2. CLOCK — each suppression either expires on its own or has an
///      unconditional upstream release, so it can never outlive its purpose.
struct EditorKeyboardSuppressionClockTests {

    // MARK: - Invariant 1: clears precede the gates they unblock

    @Test func textEditingEntryClearsSuppressionsBeforeItsEarlyReturns() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func beginSubtitleTextEditingCommon(",
            to: "func moveKeyboardNavigationUp()"
        )

        // Candidate 4: the navigation suppression used to be cleared below both
        // early returns, so a rejected entry preserved the state that helps keep
        // entries rejected.
        try expect(
            "suppressTimelineInlineTextFocusDuringUserNavigation = false",
            before: "handlePlaybackSuspendedSubtitleRowTap(",
            in: body
        )
        try expect(
            "suppressTimelineInlineTextFocusDuringUserNavigation = false",
            before: "isExplicitKeyboardHideSuppressionActive",
            in: body
        )

        // Candidate 2: a notification-only hardware-keyboard presumption must be
        // reconciled ahead of every gate this entry point can hit.
        try expect(
            "reconcileHardwareKeyboardPresumptionIfExpired(",
            before: "handlePlaybackSuspendedSubtitleRowTap(",
            in: body
        )
        try expect(
            "reconcileHardwareKeyboardPresumptionIfExpired(",
            before: "isExplicitKeyboardHideSuppressionActive",
            in: body
        )
    }

    @Test func editModeToggleClearsExplicitHideLatchAfterPreflightBeforeEntry() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "private func transitionSubtitleEditingToNormal("
        )

        // The package resolves the complete target before the app adapter can
        // release a terminal user-hide latch. No-op plans return first.
        try expect(
            "SubtitleEditModeDecisionEngineAdapter.resolve(",
            before: "switch plan.action",
            in: body
        )
        try expect(
            "case .noOp(reason: .noEditableTarget):",
            before: "case let .exitTerminally(targetSegmentID):",
            in: body
        )
        let entry = try sourceSlice(
            source,
            from: "private func performPackagedSubtitleEditEntry(",
            to: "private func performPackagedSubtitleEditCreation("
        )
        try expect(
            "resumeTextEditingAfterExplicitKeyboardHide()",
            before: "if plan.shouldPausePlayback, isPlaying {",
            in: entry
        )
    }

    @Test func playbackSuspensionGapBranchClearsBeforeItReturns() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let body = try sourceSlice(
            source,
            from: "    func resumePlaybackSuspendedCaretIfPossible(",
            to: "let restoredSurface ="
        )
        let gapBranch = try sourceSlice(
            body,
            from: "guard let targetID else {",
            to: "flush: true"
        )

        // Candidate 1: the gap branch used to `return` with the suspension still
        // armed. A live `playbackEditingSuspensionID` feeds
        // `shouldSuppressSubtitleEditorRowTextFocus`, which turns off
        // `allowsFocusAcquisition` for every editor row.
        #expect(gapBranch.contains("playbackEditingSuspensionID = nil"))
        #expect(gapBranch.contains("playbackSuspendedEditingSurface = nil"))
        #expect(gapBranch.contains("playbackCaretRestoreOverrideID = nil"))
        #expect(gapBranch.contains("playbackCaretRestoreSurfaceOverride = nil"))
        #expect(
            gapBranch.contains("suppressTimelineInlineTextFocusDuringUserNavigation = false")
        )

        // Owner contract: a gap stop places NO caret and the keyboard is
        // retained — only the row-focus suppression is released here, the
        // editing session itself is not torn down.
        #expect(!gapBranch.contains("editorMode = .normal"))
        #expect(!gapBranch.contains("dismissActiveSubtitleEditor()"))
    }

    @Test func rowTextFocusSuppressionStillGatesOnPlaybackSuspension() throws {
        // Guards the causal link the three tests above depend on: if this
        // disjunct is ever removed the ordering tests would silently stop
        // protecting anything.
        let source = try sourceFile("Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift")
        let body = try sourceSlice(
            source,
            from: "static func shouldSuppressSubtitleEditorRowTextFocus(",
            to: "static func shouldPreserveTimelineBlurForSameSegmentRefocus("
        )
        #expect(body.contains("|| hasPlaybackEditingSuspension"))

        let rowSource = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        #expect(
            rowSource.contains("allowsFocusAcquisition: isEditingText && !shouldSuppressTextFocus")
        )
    }

    // MARK: - Invariant 2: every suppression carries a clock

    @MainActor
    @Test func explicitKeyboardHideLatchCarriesAClock() {
        let controller = EditorTextInputNavigationController()
        #expect(!controller.isExplicitKeyboardHideLatched)
        #expect(controller.explicitKeyboardHideLatchAge == 0)

        controller.beginExplicitKeyboardHideRequest(for: UUID())
        #expect(controller.isExplicitKeyboardHideLatched)
        #expect(controller.explicitKeyboardHideLatchUptime > 0)

        // The latch exists to reject stale refocus callbacks. Its lifetime must
        // therefore outlast every shield in the controller, and still be finite
        // so it cannot block a deliberate edit request forever.
        let latchLifetime = EditorTextInputNavigationController
            .explicitKeyboardHideLatchLifetime
        #expect(latchLifetime.isFinite)
        #expect(latchLifetime > EditorTextInputNavigationController
            .explicitKeyboardHideIntentLifetime)
        let longestShieldSeconds = TimeInterval(
            EditorTextInputNavigationController.keyboardRetentionReleaseDelayNanoseconds
        ) / 1_000_000_000
        #expect(latchLifetime > longestShieldSeconds)

        controller.resumeTextEditingAfterExplicitKeyboardHide()
        #expect(!controller.isExplicitKeyboardHideLatched)
        #expect(controller.explicitKeyboardHideLatchAge == 0)
    }

    @Test func explicitKeyboardHideLatchGetterComparesAgeAgainstItsLifetime() throws {
        // The clock has to live in the *getter*, otherwise a caller that reads
        // the stored flag directly would still see an immortal latch.
        let source = try sourceFile("Taption/UX/Release/EditorTextInputNavigationController.swift")
        let body = try sourceSlice(
            source,
            from: "var isExplicitKeyboardHideLatched: Bool {",
            to: "var explicitKeyboardHideLatchAge: TimeInterval {"
        )
        #expect(body.contains("explicitKeyboardHideLatchAge <= Self.explicitKeyboardHideLatchLifetime"))
    }

    @Test func notificationOnlyHardwareKeyboardPresumptionExpires() {
        let lifetime = HardwareKeyboardPresumptionPolicy.notificationPresumptionLifetime
        #expect(lifetime.isFinite)

        // A bare activity notification (software-keyboard Return/Escape/undo all
        // publish one) is a presumption, not a fact.
        #expect(
            HardwareKeyboardPresumptionPolicy.presumptionSource()
                == .notificationActivity
        )

        // Stale presumption with no device present -> retire.
        #expect(HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .notificationActivity,
            presumptionAge: lifetime + 0.5
        ))

        // Fresh presumption -> keep.
        #expect(!HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .notificationActivity,
            presumptionAge: lifetime - 0.5
        ))

        // A GameController registry entry can be a mouse, so it cannot keep a
        // keyboard-routing presumption alive.
        #expect(HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .notificationActivity,
            presumptionAge: lifetime * 100
        ))

        // A pointer-only GameController connection is a stronger reason to
        // clear the same *presumption* immediately.  This prevents a stale
        // keyboard activity notification from leaving the active UITextView
        // configured with its empty hardware-keyboard input view.
        #expect(
            HardwareKeyboardPresumptionPolicy
                .shouldRetireHardwareKeyboardPresumptionForInputDeviceConnection(
                    isHardwareKeyboardConnected: true,
                    presumptionSource: .notificationActivity
                )
        )
        #expect(
            !HardwareKeyboardPresumptionPolicy
                .shouldRetireHardwareKeyboardPresumptionForInputDeviceConnection(
                    isHardwareKeyboardConnected: false,
                    presumptionSource: .notificationActivity
                )
        )
        #expect(
            !HardwareKeyboardPresumptionPolicy
                .shouldRetireHardwareKeyboardPresumptionForInputDeviceConnection(
                    isHardwareKeyboardConnected: true,
                    presumptionSource: .none
                )
        )
    }

    @Test func connectionCandidateRepairsFocusedResponderBeforeTheNextSwiftUIPass() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let body = try sourceSlice(
            source,
            from: "func recordHardwareKeyboardConnectionCandidate()",
            to: "func reconcileHardwareKeyboardPresumptionIfExpired("
        )
        try expect(
            "shouldRetireHardwareKeyboardPresumptionForInputDeviceConnection(",
            before: "restoreSystemSoftwareKeyboardInputViewsAfterNonTypingDeviceConnection()",
            in: body
        )
        #expect(body.contains("hardwareKeyboardPresumptionSource = .none"))
        #expect(body.contains("notification_presumption_retired"))

        let controller = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let restoreBody = try sourceSlice(
            controller,
            from: "func restoreSystemSoftwareKeyboardInputViewsAfterNonTypingDeviceConnection()",
            to: "func activeTextDraft("
        )
        #expect(restoreBody.contains("!suppressesUnsolicitedSoftwareKeyboardRaise"))
        #expect(restoreBody.contains("activeTextView?.restoreSystemSoftwareKeyboardInputView()"))
        #expect(restoreBody.contains("keyboardRetentionTextField?.restoreSystemSoftwareKeyboardInputView()"))
        #expect(restoreBody.contains("system_software_keyboard_input_views_restored_non_typing_device"))

        let subtitleTextView = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineUITextView.swift"
        )
        #expect(subtitleTextView.contains("func restoreSystemSoftwareKeyboardInputView()"))
        #expect(subtitleTextView.contains("super.inputView = nil"))
        #expect(subtitleTextView.contains("super.inputAccessoryView = nil"))

        let retentionTextField = try sourceFile(
            "Taption/UI/Release/KeyboardRetentionResponderView.swift"
        )
        #expect(retentionTextField.contains("func restoreSystemSoftwareKeyboardInputView()"))
        #expect(retentionTextField.contains("super.inputView = nil"))
        #expect(retentionTextField.contains("super.inputAccessoryView = nil"))
    }

    @Test func suppressionStatesAreObservableInDeviceLogs() throws {
        // A blocker that cannot be seen in a device log cannot be confirmed or
        // ruled out from one. Each suppression in this family emits its state.
        let editorDiagnostics = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift"
        )
        #expect(editorDiagnostics.contains(#""playback_editing_suspension_id""#))
        #expect(editorDiagnostics.contains(#""suppress_timeline_inline_text_focus""#))
        #expect(editorDiagnostics.contains(#""keyboard_explicit_hide_latched""#))
        #expect(editorDiagnostics.contains(#""keyboard_explicit_hide_latch_age_ms""#))
        #expect(editorDiagnostics.contains(#""hardware_keyboard_presumption_source""#))
        #expect(editorDiagnostics.contains(#""hardware_keyboard_presumption_age_ms""#))

        let controller = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        #expect(controller.contains(#""explicit_keyboard_hide_latched""#))
        #expect(controller.contains(#""explicit_keyboard_hide_latch_age_ms""#))
    }

    // MARK: - B-5: the explicit hide BUTTON must keep working

    /// Build 656 field regression (log 20260729-001210, session BAB05BBD,
    /// 01.06.24): four hide-key presses in a row produced only
    /// `resign_first_responder_blocked` and zero
    /// `resign_first_responder_user_keyboard_hide_requested`. The controller
    /// state at that moment had `focus_acquisition_shield_id` pointing at a
    /// segment that was NOT `active_segment_id`, with
    /// `blocking_focus_acquisition_for_keyboard_hide = true`.
    ///
    /// That is the fifth member of the B-4 family: a suppression whose only
    /// release sits behind a guard the suppression itself makes unreachable.
    /// `completeSubtitleEditorTransferIfNeeded` only schedules the shield
    /// release when the shield names the segment that just acquired focus, so a
    /// shield left on the OUTGOING row is never released — and
    /// `shouldClassifyBlockedResignAsUserKeyboardDismiss` stays false forever,
    /// silently swallowing the hide button.
    ///
    /// B-6 tightens the fix: the stale shield is now retired the instant a
    /// different row is proven to be editing, at BOTH gates. The B-5 version
    /// only scheduled a 1.15s release from the focus-arrival gate, which the
    /// field sequence never reaches — the incoming row had already begun
    /// editing before the late dismantle re-armed the shield.
    @MainActor
    @Test func staleFocusAcquisitionShieldIsRetiredImmediatelyAtTheEditingEntryGate() {
        let controller = EditorTextInputNavigationController()
        let outgoing = UUID()
        let incoming = UUID()

        // Exact field shape: a late dismantle of the outgoing row re-arms the
        // shield for that outgoing segment, then the editing entry for the
        // incoming row clears the pending transfer.
        controller.prepareSubtitleEditorTransfer(to: outgoing, preserveKeyboard: false)
        #expect(controller.focusAcquisitionShieldSegmentID == outgoing)

        controller.syncNavigationTargetForEditingEntry(to: incoming, isGap: false)

        // No clock, no scheduled release: the shield is gone on the spot.
        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(!controller.hasPendingFocusAcquisitionShieldRelease)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
        #expect(!controller.isBlockingFocusAcquisitionForUserKeyboardHideClassification)
        #expect(controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)
    }

    /// The focus-arrival gate retires the same way — immediately, not on the
    /// 1.15s flicker clock. That clock protects the segment that JUST acquired
    /// focus; a shield naming a different segment has nothing to protect.
    @MainActor
    @Test func staleFocusAcquisitionShieldIsRetiredImmediatelyAtTheFocusArrivalGate() {
        let controller = EditorTextInputNavigationController()
        let outgoing = UUID()
        let incoming = UUID()

        controller.prepareSubtitleEditorTransfer(to: outgoing, preserveKeyboard: false)
        // Reach the focus-arrival gate with the transfer already cleared but
        // the shield still armed — the same-segment editing entry clears the
        // transfer without retiring the shield it still belongs to.
        controller.syncNavigationTargetForEditingEntry(to: outgoing, isGap: false)
        #expect(controller.focusAcquisitionShieldSegmentID == outgoing)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)

        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: incoming)

        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(!controller.hasPendingFocusAcquisitionShieldRelease)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
    }

    /// The retire must not fire on a LIVE acquisition. A shield whose driver
    /// still points at it survives both gates.
    @MainActor
    @Test func liveFocusAcquisitionShieldSurvivesTheStaleRetire() {
        let controller = EditorTextInputNavigationController()
        let target = UUID()
        let other = UUID()

        // Driver 1: a pending transfer naming the shielded row.
        controller.prepareSubtitleEditorTransfer(to: target)
        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: other)
        #expect(controller.focusAcquisitionShieldSegmentID == target)
        #expect(controller.pendingSubtitleEditorTransferTargetID == target)

        // Driver 2: a live keyboard-navigation interaction naming it.
        let navigationController = EditorTextInputNavigationController()
        navigationController.beginFastVerticalNavigation(to: target)
        #expect(navigationController.focusAcquisitionShieldSegmentID == target)
        navigationController.syncNavigationTargetForEditingEntry(to: other, isGap: false)
        #expect(navigationController.focusAcquisitionShieldSegmentID == target)
    }

    @MainActor
    @Test func focusAcquisitionShieldCarriesAClock() {
        let controller = EditorTextInputNavigationController()
        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(controller.focusAcquisitionShieldAge == 0)
        #expect(!controller.isFocusAcquisitionShieldExpired)

        let segmentID = UUID()
        controller.prepareFastNavigationFocusAcquisition(to: segmentID)
        #expect(controller.focusAcquisitionShieldSegmentID == segmentID)
        #expect(controller.focusAcquisitionShieldArmedUptime > 0)
        #expect(!controller.isFocusAcquisitionShieldExpired)
        #expect(controller.effectiveFocusAcquisitionShieldSegmentID == segmentID)

        // The clock must outlast a legitimate acquisition (the shield's own
        // scheduled release) and still be finite.
        let maximumAge = EditorTextInputNavigationController.focusAcquisitionShieldMaximumAge
        let scheduledRelease = TimeInterval(
            EditorTextInputNavigationController.focusAcquisitionShieldReleaseDelayNanoseconds
        ) / 1_000_000_000
        #expect(maximumAge.isFinite)
        #expect(maximumAge > scheduledRelease)
    }

    @Test func keyboardHideClassifierReadsTheExpiryAwareShield() throws {
        // If either predicate goes back to the raw stored shield, an immortal
        // shield disables the hide button again with no test failing.
        let source = try sourceFile("Taption/UX/Release/EditorTextInputNavigationController.swift")

        let settled = try sourceSlice(
            source,
            from: "var isSettledFocusedSegmentForKeyboardHide: Bool {",
            to: "var isBlockingFocusAcquisitionForKeyboardHide: Bool {"
        )
        #expect(settled.contains("effectiveFocusAcquisitionShieldSegmentID"))

        let blocking = try sourceSlice(
            source,
            from: "var isBlockingFocusAcquisitionForKeyboardHide: Bool {",
            to: "private var isLoneFocusAcquisitionShieldSettledOnRetentionResponderForKeyboardHide"
        )
        #expect(blocking.contains("guard effectiveFocusAcquisitionShieldSegmentID != nil else {"))

        let effective = try sourceSlice(
            source,
            from: "var effectiveFocusAcquisitionShieldSegmentID: UUID? {",
            to: "var hasPendingFocusAcquisitionShieldRelease: Bool {"
        )
        #expect(effective.contains("isFocusAcquisitionShieldExpired"))

        // ORDER: the stale-shield release must precede the match guard it is
        // there to survive.
        let completion = try sourceSlice(
            source,
            from: "func completeSubtitleEditorTransferIfNeeded(",
            to: "func cancelPendingSubtitleEditorTransfer("
        )
        try expect(
            "retireStaleFocusAcquisitionShieldIfNeeded(",
            before: "guard pendingSubtitleEditorTransferTargetID == focusedSegmentID",
            in: completion
        )
    }

    /// The hide button has exactly one wire. Every link is pinned here, because
    /// breaking any of them fails silently — the key still animates, the
    /// keyboard just never leaves.
    @Test func explicitHideButtonPathStaysWired() throws {
        let textView = try sourceFile("Taption/UI/Release/SubtitleMultilineUITextView.swift")
        let resign = try sourceSlice(
            textView,
            from: "override func resignFirstResponder() -> Bool {",
            to: "func resignFirstResponderForFocusStateUpdate()"
        )
        #expect(resign.contains("shouldTreatBlockedResignAsUserKeyboardDismiss?() == true"))
        #expect(resign.contains("onUserRequestedKeyboardDismiss()"))

        let representable = try sourceFile("Taption/UI/Release/SubtitleMultilineTextInputView.swift")
        #expect(representable.contains(".requestSoftwareKeyboardDismissFromResponder("))
        #expect(representable.contains(".classifySoftwareKeyboardDismissFromResponder("))

        let controller = try sourceFile("Taption/UX/Release/EditorTextInputNavigationController.swift")
        let classifier = try sourceSlice(
            controller,
            from: "var shouldClassifyBlockedResignAsUserKeyboardDismiss: Bool {",
            to: "func hasActiveTextInputRegistration("
        )
        // B-6: the classifier reads the SHORT-clock shield. Reverting it to the
        // long-clock `isBlockingFocusAcquisitionForKeyboardHide` reintroduces
        // the up-to-2-second swallowed hide press with no other test failing.
        #expect(
            classifier.contains("!isBlockingFocusAcquisitionForUserKeyboardHideClassification")
        )

        let editor = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let handler = try sourceSlice(
            editor,
            from: "func handleSoftwareKeyboardDismissRequestedFromResponder(",
            to: "func handleKeyboardEscapePressed()"
        )
        #expect(handler.contains("token: SoftwareKeyboardHideIntentToken"))
        #expect(!handler.contains("shouldClassifyBlockedResignAsUserKeyboardDismiss"))
        #expect(handler.contains("commitAndExitSubtitleEditing("))
        #expect(handler.contains("trigger: .softwareKeyboardHide"))
    }

    @Test func textViewRemountClaimsFocusThroughTheScopedInternalHandoff() throws {
        let representable = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )
        let focusRetry = try sourceSlice(
            representable,
            from: "let wasWindowAttached = textView.window != nil",
            to: "phase: \"become_first_responder_attempt_completed\""
        )
        #expect(focusRetry.contains("performTextViewFocusHandoff(to: segmentID)"))
        #expect(focusRetry.contains("textView.becomeFirstResponder()"))

        let controller = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let resignGate = try sourceSlice(
            controller,
            from: "func shouldBlockKeyboardResignDuringNavigation(",
            to: "var shouldClassifyBlockedResignAsUserKeyboardDismiss: Bool {"
        )
        #expect(resignGate.contains("textViewFocusHandoffTargetID == nil"))
        let classifier = try sourceSlice(
            controller,
            from: "var shouldClassifyBlockedResignAsUserKeyboardDismiss: Bool {",
            to: "func hasActiveTextInputRegistration("
        )
        #expect(classifier.contains("textViewFocusHandoffTargetID == nil"))
    }

    /// Owner contract: the hide button is terminal. Nothing the hide itself
    /// arms may leave a route that puts the keyboard back up, and the latch
    /// clock may only relax *entry blocking* — never re-raise the keyboard.
    @MainActor
    @Test func explicitKeyboardHideLeavesNoRouteBackToTheKeyboard() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let otherID = UUID()

        controller.prepareSubtitleEditorTransfer(to: segmentID)
        #expect(controller.isKeyboardRetentionActive)

        controller.beginExplicitKeyboardHideRequest(for: segmentID)

        #expect(controller.isExplicitKeyboardHideSuppressionActive)
        #expect(!controller.isKeyboardRetentionActive)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(controller.keyboardNavigationResignShieldSegmentID == nil)
        #expect(controller.keyboardRetentionInputSegmentID == nil)
        // The next hide press must still be classifiable as a user hide.
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
        #expect(controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)

        // Every re-entry route is refused while the hide holds, for the hidden
        // segment and for any other one.
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: segmentID))
        #expect(controller.shouldSuppressRefocusAfterExplicitHide(for: otherID))
        controller.prepareFastNavigationFocusAcquisition(to: otherID)
        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        controller.beginFastVerticalNavigation(to: otherID)
        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(!controller.beginEditExitKeyboardRetentionHold())
        #expect(!controller.isKeyboardRetentionActive)
    }

    // MARK: - B-6: the hide press may not wait for a clock

    /// Owner: "누르면 바로 숨어야 한다." The B-5 fix made the hide button work
    /// again but left the wait: a stale shield still swallowed presses until
    /// its 2-second expiry. The classifier now reads the shield through a
    /// short user-hide clock, so a settled row's hide press is recognised at
    /// once while every keyboard-PRESERVATION consumer keeps the long clock.
    @MainActor
    @Test func settledShieldStopsBlockingTheHidePressWithoutWaitingForTheLongClock() {
        let controller = EditorTextInputNavigationController()
        let shielded = UUID()

        controller.prepareFastNavigationFocusAcquisition(to: shielded)
        #expect(controller.focusAcquisitionShieldSegmentID == shielded)
        // Fresh: a real acquisition could still be in flight, so the shield
        // holds for the classifier exactly as it does for everyone else.
        #expect(controller.userKeyboardHideClassificationShieldSegmentID == shielded)
        #expect(controller.effectiveFocusAcquisitionShieldSegmentID == shielded)

        // The user-hide clock must be far shorter than the general one, and
        // must match the two existing shields that answer the same question.
        let userHideAge = EditorTextInputNavigationController
            .focusAcquisitionShieldUserHideShieldMaximumAge
        #expect(userHideAge < EditorTextInputNavigationController.focusAcquisitionShieldMaximumAge)
        #expect(
            userHideAge == EditorTextInputNavigationController.boundaryJumpUserHideShieldMaximumAge
        )
        #expect(
            userHideAge
                == EditorTextInputNavigationController.preservingTouchUserHideShieldMaximumAge
        )
        // ...and still longer than the deferred focus hop a real acquisition
        // spends before the target row begins editing.
        let deferredFocusDelay = TimeInterval(
            SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds
        ) / 1_000_000_000
        #expect(userHideAge > deferredFocusDelay)
    }

    /// The short clock may only relax the CLASSIFIER. A shield that a driver
    /// still points at survives past the short clock, and the long-clock
    /// preservation predicates are untouched either way.
    @MainActor
    @Test func userHideShieldKeepsALiveDriverAndLeavesPreservationAlone() {
        let controller = EditorTextInputNavigationController()
        let target = UUID()

        controller.prepareSubtitleEditorTransfer(to: target)
        #expect(controller.userKeyboardHideClassificationShieldSegmentID == target)
        #expect(controller.effectiveFocusAcquisitionShieldSegmentID == target)
        // The pending transfer blocks the classifier on its own term too, so a
        // live acquisition can never be read as a user hide.
        #expect(!controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)
        #expect(controller.isBlockingFocusAcquisitionForKeyboardHide)
        #expect(controller.isBlockingFocusAcquisitionForUserKeyboardHideClassification)
    }

    /// A boundary drag still shields the hide press: a drag is a live gesture,
    /// not a settled row, and its resigns are the app's, not the user's.
    @MainActor
    @Test func boundaryDragStillShieldsTheHidePress() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segmentID,
            edge: "start",
            behavior: "singleEdge"
        )

        #expect(controller.isBlockingFocusAcquisitionForUserKeyboardHideClassification)
        #expect(!controller.shouldClassifyBlockedResignAsUserKeyboardDismiss)
    }

    /// The measurement the owner's next device log needs: press → resign, in
    /// milliseconds, on the same record as the resign result.
    @MainActor
    @Test func explicitHideRequestToResignLatencyIsMeasuredFromThePress() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()

        // No press attributed yet.
        #expect(controller.explicitKeyboardHideRequestAgeMilliseconds == -1)

        controller.markExplicitKeyboardHideRequestOrigin(source: "subtitle_text_view")
        #expect(controller.explicitKeyboardHideRequestOriginSource == "subtitle_text_view")
        #expect(controller.explicitKeyboardHideRequestAgeMilliseconds >= 0)

        // A second mark inside the same hide keeps the ORIGINAL press time, so
        // the field measures the press and not the last hop before the resign.
        controller.markExplicitKeyboardHideRequestOrigin(source: "later_hop")
        #expect(controller.explicitKeyboardHideRequestOriginSource == "subtitle_text_view")

        // The hide consumes the stamp, so an unrelated later hide reports -1
        // instead of inheriting this press.
        controller.beginExplicitKeyboardHideRequest(for: segmentID)
        #expect(controller.explicitKeyboardHideRequestAgeMilliseconds == -1)
        #expect(controller.explicitKeyboardHideRequestOriginSource == nil)
    }

    /// The measurement is worthless if the field or the stamp falls out of the
    /// wire, and both fail silently.
    @Test func explicitHideLatencyMeasurementStaysWired() throws {
        let controller = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let responderClassification = try sourceSlice(
            controller,
            from: "func classifySoftwareKeyboardDismissFromResponder(",
            to: "func requestSoftwareKeyboardDismissFromResponder("
        )
        #expect(
            responderClassification.contains(
                "markExplicitKeyboardHideRequestOrigin(source: source)"
            )
        )

        let hide = try sourceSlice(
            controller,
            from: "func beginExplicitKeyboardHideRequest(",
            to: "func shouldSuppressRefocusAfterExplicitHide("
        )
        #expect(hide.contains(#""explicit_hide_request_to_resign_ms""#))
        // The stamp must be READ before the resign it measures.
        try expect(
            "explicitKeyboardHideRequestAgeMilliseconds",
            before: "activeTextViewBeforeHide?.resignFirstResponder()",
            in: hide
        )

        let editor = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let escape = try sourceSlice(
            editor,
            from: "func handleKeyboardEscapePressed()",
            to: "func preserveKeyboardForLockedEditingIfNeeded("
        )
        // Escape is explicitly non-terminal. It must not manufacture a Hide
        // origin that a later responder callback could consume.
        #expect(!escape.contains("markExplicitKeyboardHideRequestOrigin("))
    }

    /// Owner report: the special widget's `←` / `→` caret buttons do nothing.
    /// The controller half of that wire must move the caret AND publish the new
    /// selection — an unpublished move is reverted by the next representable
    /// update, which looks exactly like "the button does nothing".
    @MainActor
    @Test func specialCursorMoveButtonsMoveAndPublishTheCaret() {
        let controller = EditorTextInputNavigationController()
        let segmentID = UUID()
        let textView = SubtitleMultilineUITextView()

        // No registration: the move is a no-op, and that is now a logged fact
        // rather than a silent false.
        #expect(!controller.moveCursorLeft())
        #expect(!controller.moveCursorRight())

        controller.register(textView: textView, mode: .subtitleEditor, segmentID: segmentID)
        textView.text = "abc"
        textView.selectedRange = NSRange(location: 3, length: 0)

        #expect(controller.moveCursorLeft())
        #expect(textView.selectedRange.location == 2)
        #expect(controller.synchronizedTextState?.segmentID == segmentID)
        #expect(controller.synchronizedTextState?.selectedRange.location == 2)

        #expect(controller.moveCursorRight())
        #expect(textView.selectedRange.location == 3)
        #expect(controller.synchronizedTextState?.selectedRange.location == 3)

        // At the document edges the move reports false without publishing a
        // bogus selection.
        #expect(!controller.moveCursorRight())
        #expect(controller.synchronizedTextState?.selectedRange.location == 3)
    }

    /// The caret buttons must share the touch-DOWN lifecycle of the `<<` / `>>`
    /// buttons that work. Reverting them to the deferred `DragGesture.onEnded`
    /// path is the failure the owner reported, and it is silent — the button
    /// still highlights.
    @Test func specialCaretButtonsFireOnTouchDownLikeTheWorkingArrows() throws {
        let source = try sourceFile("Taption/UI/Release/TrackpadSpecialTouchAreaView.swift")
        let firesOnTouchDown = try sourceSlice(
            source,
            from: "let firesActionOnTouchDown: Bool = {",
            to: "return SpecialTouchAreaKeyboardPreservingButton("
        )
        #expect(
            firesOnTouchDown.contains(
                "case .previous, .next, .cursorLeft, .cursorRight:"
            )
        )
        #expect(firesOnTouchDown.contains("return true"))
        #expect(source.contains("firesActionOnTouchDown: firesActionOnTouchDown,"))

        // The touch-down branch must run the action, not just the press start.
        let immediate = try sourceSlice(
            source,
            from: "private func fireTouchDownActionIfNeeded() {",
            to: "private func beginKeyboardPreservingPressIfNeeded()"
        )
        #expect(immediate.contains("action()"))
    }

    // MARK: - Helpers

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: sourceURL, encoding: .utf8)
    }

    private func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private func expect(_ earlier: String, before later: String, in source: String) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }
}
