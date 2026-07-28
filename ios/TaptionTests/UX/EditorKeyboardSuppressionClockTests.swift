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
