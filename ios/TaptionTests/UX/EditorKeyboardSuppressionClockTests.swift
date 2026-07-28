import Foundation
import Testing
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

    @Test func editModeToggleClearsExplicitHideLatchBeforeTheZoomGate() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "func dismissActiveSubtitleEditor()"
        )

        // Candidate 3: the latch's only production clearer used to run below the
        // zoom gate, so a press taken at a non-editable zoom returned with the
        // latch still armed and every later text-editing entry blocked.
        try expect(
            "resumeTextEditingAfterExplicitKeyboardHide()",
            before: "guard allowsSubtitleTimelineEditingAtCurrentZoom else {",
            in: body
        )
        try expect(
            "reconcileHardwareKeyboardPresumptionIfExpired(",
            before: "guard allowsSubtitleTimelineEditingAtCurrentZoom else {",
            in: body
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
        let source = try sourceFile("Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift")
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
            HardwareKeyboardPresumptionPolicy.presumptionSource(
                coalescedHardwareKeyboardPresent: false
            ) == .notificationActivity
        )
        #expect(
            HardwareKeyboardPresumptionPolicy.presumptionSource(
                coalescedHardwareKeyboardPresent: true
            ) == .hardwareDevicePresent
        )

        // Stale presumption with no device present -> retire.
        #expect(HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .notificationActivity,
            presumptionAge: lifetime + 0.5,
            coalescedHardwareKeyboardPresent: false
        ))

        // Fresh presumption -> keep.
        #expect(!HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .notificationActivity,
            presumptionAge: lifetime - 0.5,
            coalescedHardwareKeyboardPresent: false
        ))

        // A real device is never demoted, however old the stamp is.
        #expect(!HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .hardwareDevicePresent,
            presumptionAge: lifetime * 100,
            coalescedHardwareKeyboardPresent: true
        ))
        #expect(!HardwareKeyboardPresumptionPolicy.shouldRetireHardwareKeyboardPresumption(
            isHardwareKeyboardConnected: true,
            presumptionSource: .notificationActivity,
            presumptionAge: lifetime * 100,
            coalescedHardwareKeyboardPresent: true
        ))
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
    @MainActor
    @Test func staleFocusAcquisitionShieldGetsAClearerSoTheHideButtonSurvives() async {
        let controller = EditorTextInputNavigationController()
        let outgoing = UUID()
        let incoming = UUID()

        // Exact field shape: a late dismantle of the outgoing row re-arms the
        // shield for that outgoing segment, then the editing entry for the
        // incoming row clears the pending transfer but leaves the shield.
        controller.prepareSubtitleEditorTransfer(to: outgoing, preserveKeyboard: false)
        controller.syncNavigationTargetForEditingEntry(to: incoming, isGap: false)
        #expect(controller.focusAcquisitionShieldSegmentID == outgoing)
        #expect(controller.pendingSubtitleEditorTransferTargetID == nil)
        #expect(!controller.hasPendingFocusAcquisitionShieldRelease)

        // The incoming row wins first responder. Before the fix this returned
        // through the match guard and the shield kept blocking forever.
        controller.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: incoming)
        #expect(controller.hasPendingFocusAcquisitionShieldRelease)

        try? await Task.sleep(
            nanoseconds: EditorTextInputNavigationController
                .focusAcquisitionShieldReleaseDelayNanoseconds + 400_000_000
        )

        #expect(controller.focusAcquisitionShieldSegmentID == nil)
        #expect(!controller.isBlockingFocusAcquisitionForKeyboardHide)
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
        #expect(representable.contains(".shouldClassifyBlockedResignAsUserKeyboardDismiss"))

        let controller = try sourceFile("Taption/UX/Release/EditorTextInputNavigationController.swift")
        let classifier = try sourceSlice(
            controller,
            from: "var shouldClassifyBlockedResignAsUserKeyboardDismiss: Bool {",
            to: "func hasActiveTextInputRegistration("
        )
        #expect(classifier.contains("!isBlockingFocusAcquisitionForKeyboardHide"))

        let editor = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let handler = try sourceSlice(
            editor,
            from: "func handleSoftwareKeyboardDismissRequestedFromResponder(",
            to: "func handleKeyboardEscapePressed()"
        )
        #expect(handler.contains("beginExplicitKeyboardHideRequest(for: targetID)"))
        #expect(handler.contains("dismissActiveSubtitleEditor()"))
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
