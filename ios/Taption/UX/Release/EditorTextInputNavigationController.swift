import Combine
import Foundation
import UIKit

@MainActor
final class EditorTextInputNavigationController: ObservableObject {
    static let keyboardRetentionReleaseDelayNanoseconds: UInt64 = 1_350_000_000
    static let focusAcquisitionShieldReleaseDelayNanoseconds: UInt64 = 1_150_000_000
    static let explicitKeyboardHideIntentLifetime: TimeInterval = 2.0

    private weak var activeTextView: SubtitleMultilineUITextView?
    private weak var keyboardRetentionTextField: KeyboardRetentionUITextField?
    private var pendingKeyboardRetentionReleaseTask: Task<Void, Never>?
    private var pendingFocusAcquisitionShieldReleaseTask: Task<Void, Never>?
    private(set) var activeMode: KeyboardNavigationOverlayMode?
    private(set) var activeSegmentID: UUID?
    private(set) var pendingSubtitleEditorTransferTargetID: UUID?
    private(set) var queuedVerticalNavigationTargetID: UUID?
    private(set) var keyboardNavigationInteractionSourceID: UUID?
    private(set) var keyboardNavigationResignShieldSegmentID: UUID?
    private(set) var keyboardRetentionInputSegmentID: UUID?
    private(set) var focusAcquisitionShieldSegmentID: UUID?
    private(set) var lastKeyboardPreservingTouchSegmentID: UUID?
    private(set) var lastKeyboardPreservingTouchUptime: TimeInterval = 0
    private(set) var pendingExplicitKeyboardHideSegmentID: UUID?
    private(set) var pendingExplicitKeyboardHideUptime: TimeInterval = 0
    private(set) var explicitKeyboardHideDismissedEditingBeforeDidHide = false
    private(set) var shouldClaimKeyboardRetentionFirstResponder = true
    @Published private(set) var isKeyboardRetentionActive = false

    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onKeyboardRetentionTextInput: ((UUID, String) -> Void)?
    var onCommitQueuedVerticalNavigation: ((UUID) -> Void)?

    var focusedTextInputTransitionTargetID: UUID? {
        pendingSubtitleEditorTransferTargetID
            ?? focusAcquisitionShieldSegmentID
            ?? queuedVerticalNavigationTargetID
    }

    func shouldAcceptFocusedTextInput(segmentID: UUID) -> Bool {
        guard let focusedTextInputTransitionTargetID else {
            return true
        }
        return focusedTextInputTransitionTargetID == segmentID
    }

    func register(
        textView: SubtitleMultilineUITextView,
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) {
        guard shouldAcceptFocusedTextInput(segmentID: segmentID) else {
            if activeSegmentID == segmentID {
                clearActiveRegistration()
            }
            logLifecycle(
                phase: "text_view_registered_stale_ignored",
                fields: [
                    "mode": .string("\(mode)"),
                    "segment_id": .string(segmentID.uuidString),
                    "expected_focused_segment_id": .string(
                        focusedTextInputTransitionTargetID?.uuidString ?? ""
                    ),
                    "is_first_responder": .bool(textView.isFirstResponder)
                ],
                flush: true
            )
            return
        }
        activeTextView = textView
        activeMode = mode
        activeSegmentID = segmentID
        logLifecycle(
            phase: "text_view_registered",
            fields: [
                "mode": .string("\(mode)"),
                "segment_id": .string(segmentID.uuidString),
                "is_first_responder": .bool(textView.isFirstResponder)
            ]
        )
    }

    @discardableResult
    func unregister(
        textView: SubtitleMultilineUITextView,
        segmentID: UUID
    ) -> Bool {
        let isMatchingActiveTextView = activeTextView === textView
        let isLingeringRegistrationForSegment = activeTextView == nil && activeSegmentID == segmentID
        guard isMatchingActiveTextView || isLingeringRegistrationForSegment else {
            return false
        }
        if hasPendingExplicitKeyboardHide {
            clearActiveRegistration()
            logLifecycle(
                phase: "text_view_unregistered_for_explicit_hide",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        if shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segmentID)
            || shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID) {
            clearActiveRegistration()
            activateKeyboardRetention(
                claimingFirstResponder: shouldClaimKeyboardRetentionFirstResponderOnPreservedUnregister(
                    sourceSegmentID: segmentID
                )
            )
            logLifecycle(
                phase: "text_view_unregistered_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        if shouldPreserveStateForStaleUnregister(segmentID: segmentID) {
            clearActiveRegistration()
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_unregistered_stale_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        if hasRecentKeyboardPreservingTouch() {
            clearActiveRegistration()
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_unregistered_recent_touch_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        clear()
        logLifecycle(
            phase: "text_view_unregistered_cleared",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "is_dismantled": .bool(false)
            ],
            flush: true
        )
        return true
    }

    @discardableResult
    func unregisterDismantledTextView(
        _ textView: SubtitleMultilineUITextView,
        segmentID: UUID
    ) -> Bool {
        let isMatchingActiveTextView = activeTextView === textView
        let isLingeringRegistrationForSegment = activeTextView == nil && activeSegmentID == segmentID
        guard isMatchingActiveTextView || isLingeringRegistrationForSegment else {
            return false
        }
        clearActiveRegistration()
        if hasPendingExplicitKeyboardHide {
            logLifecycle(
                phase: "text_view_dismantled_for_explicit_hide",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segmentID)
            || shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID) {
            // Lesson: real cross-segment transfers still need the hidden
            // retention field to hold first responder long enough to avoid a
            // visible keyboard drop. Same-segment acquisition shields do not;
            // re-claiming first responder there makes the keyboard hide key
            // feel unreliable on iPad because the hidden field steals focus
            // during the refocus churn.
            activateKeyboardRetention(
                claimingFirstResponder: shouldClaimKeyboardRetentionFirstResponderOnPreservedUnregister(
                    sourceSegmentID: segmentID
                )
            )
            logLifecycle(
                phase: "text_view_dismantled_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if shouldPreserveStateForStaleUnregister(segmentID: segmentID) {
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_dismantled_stale_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if hasRecentKeyboardPreservingTouch() {
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_dismantled_recent_touch_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else {
            logLifecycle(
                phase: "text_view_dismantled_unregistered",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        }
        return true
    }

    func clear(preservingExplicitKeyboardHide: Bool = false) {
        cancelPendingKeyboardRetentionRelease()
        cancelPendingFocusAcquisitionShieldRelease()
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardNavigationInteractionSourceID = nil
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        focusAcquisitionShieldSegmentID = nil
        if !preservingExplicitKeyboardHide {
            clearExplicitKeyboardHideRequest()
            clearExplicitKeyboardHideDismissedEditingBeforeDidHide()
        }
        deactivateKeyboardRetentionImmediately()
    }

    func clearLifecycleCallbacks() {
        onMoveUp = nil
        onMoveDown = nil
        onKeyboardRetentionTextInput = nil
        onCommitQueuedVerticalNavigation = nil
    }

    private func clearActiveRegistration() {
        activeTextView = nil
        activeMode = nil
        activeSegmentID = nil
    }

    private func shouldPreserveStateForStaleUnregister(segmentID: UUID) -> Bool {
        let transitionIDs = [
            pendingSubtitleEditorTransferTargetID,
            queuedVerticalNavigationTargetID,
            keyboardNavigationInteractionSourceID,
            keyboardNavigationResignShieldSegmentID,
            keyboardRetentionInputSegmentID,
            focusAcquisitionShieldSegmentID
        ].compactMap { $0 }
        guard !transitionIDs.isEmpty else {
            return false
        }
        return !transitionIDs.contains(segmentID)
    }

    func beginKeyboardNavigationInteraction(from segmentID: UUID?) {
        keyboardNavigationInteractionSourceID = segmentID ?? activeSegmentID
        guard keyboardNavigationInteractionSourceID != nil else {
            logLifecycle(phase: "keyboard_navigation_interaction_ignored_no_source", flush: true)
            return
        }
        lastKeyboardPreservingTouchSegmentID = keyboardNavigationInteractionSourceID
        lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
        activateKeyboardRetention()
        logLifecycle(
            phase: "keyboard_navigation_interaction_began",
            fields: [
                "source_segment_id": .string(keyboardNavigationInteractionSourceID?.uuidString ?? "")
            ]
        )
    }

    func endKeyboardNavigationInteraction(preserveRetention: Bool = false) {
        if let sourceID = keyboardNavigationInteractionSourceID {
            lastKeyboardPreservingTouchSegmentID = sourceID
            lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
        }
        keyboardNavigationInteractionSourceID = nil
        guard pendingSubtitleEditorTransferTargetID == nil else {
            return
        }
        if preserveRetention {
            if focusAcquisitionShieldSegmentID == nil && queuedVerticalNavigationTargetID == nil {
                keyboardNavigationResignShieldSegmentID = nil
            }
            activateKeyboardRetention()
            logLifecycle(
                phase: "keyboard_navigation_interaction_ended_preserved",
                fields: ["preserve_retention": .bool(true)],
                flush: true
            )
            return
        }
        scheduleKeyboardRetentionReleaseIfNeeded()
        logLifecycle(
            phase: "keyboard_navigation_interaction_ended",
            fields: ["preserve_retention": .bool(false)]
        )
    }

    func prepareSubtitleEditorTransfer(to segmentID: UUID, preserveKeyboard: Bool = true) {
        cancelPendingFocusAcquisitionShieldRelease()
        keyboardRetentionInputSegmentID = nil
        pendingSubtitleEditorTransferTargetID = segmentID
        if preserveKeyboard {
            markRecentKeyboardPreservingTarget(segmentID)
        }
        focusAcquisitionShieldSegmentID = segmentID
        if preserveKeyboard {
            activateKeyboardRetention()
        }
        logLifecycle(
            phase: "focus_transfer_prepared",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "preserve_keyboard": .bool(preserveKeyboard)
            ],
            flush: true
        )
    }

    func beginFastVerticalNavigation(to segmentID: UUID, from sourceSegmentID: UUID? = nil) {
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardRetentionInputSegmentID = nil
        keyboardNavigationResignShieldSegmentID = sourceSegmentID ?? activeSegmentID
        keyboardNavigationInteractionSourceID = segmentID
        focusAcquisitionShieldSegmentID = segmentID
        activateKeyboardRetention()
        logLifecycle(
            phase: "fast_vertical_navigation_began",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "source_segment_id": .string((sourceSegmentID ?? activeSegmentID)?.uuidString ?? "")
            ],
            flush: true
        )
    }

    func prepareFastNavigationFocusAcquisition(to segmentID: UUID) {
        guard !shouldSuppressRefocusAfterExplicitHide(for: segmentID) else {
            logLifecycle(
                phase: "suppressed_focus_acquisition_for_explicit_hide",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardRetentionInputSegmentID = nil
        markRecentKeyboardPreservingTarget(segmentID)
        focusAcquisitionShieldSegmentID = segmentID
        activateKeyboardRetention()
        logLifecycle(
            phase: "fast_focus_acquisition_prepared",
            fields: ["target_segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    func prepareSyntheticLateSameSegmentBlurState(for segmentID: UUID) {
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardNavigationInteractionSourceID = nil
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        focusAcquisitionShieldSegmentID = nil
        deactivateKeyboardRetentionImmediately()
        markRecentKeyboardPreservingTarget(segmentID)
        logLifecycle(
            phase: "synthetic_same_segment_blur_state_prepared",
            fields: ["segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    func shouldPrepareSubtitleEditorFocusAcquisition(
        currentEditingSegmentID: UUID?,
        targetSegmentID: UUID
    ) -> Bool {
        if let currentEditingSegmentID {
            return currentEditingSegmentID != targetSegmentID
        }
        return pendingSubtitleEditorTransferTargetID != targetSegmentID
    }

    func completeSubtitleEditorTransferIfNeeded(focusedSegmentID: UUID) {
        guard pendingSubtitleEditorTransferTargetID == focusedSegmentID
            || focusAcquisitionShieldSegmentID == focusedSegmentID else {
            return
        }
        pendingSubtitleEditorTransferTargetID = nil
        keyboardNavigationResignShieldSegmentID = nil
        if keyboardRetentionInputSegmentID == focusedSegmentID {
            keyboardRetentionInputSegmentID = nil
        }
        let queuedTargetID = queuedVerticalNavigationTargetID
        queuedVerticalNavigationTargetID = nil
        scheduleFocusAcquisitionShieldReleaseIfNeeded(for: focusedSegmentID)
        endKeyboardNavigationInteraction()
        logLifecycle(
            phase: "focus_transfer_completed",
            fields: [
                "focused_segment_id": .string(focusedSegmentID.uuidString),
                "queued_target_id": .string(queuedTargetID?.uuidString ?? "")
            ],
            flush: true
        )
        guard let queuedTargetID,
              queuedTargetID != focusedSegmentID else {
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.onCommitQueuedVerticalNavigation?(queuedTargetID)
        }
    }

    func cancelPendingSubtitleEditorTransfer(preservingKeyboardFor segmentID: UUID? = nil) {
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardRetentionInputSegmentID = nil
        cancelPendingFocusAcquisitionShieldRelease()
        if let segmentID {
            guard !hasPendingExplicitKeyboardHide else {
                keyboardNavigationResignShieldSegmentID = nil
                focusAcquisitionShieldSegmentID = nil
                endKeyboardNavigationInteraction()
                logLifecycle(
                    phase: "focus_transfer_cancelled_preserve_skipped_explicit_hide",
                    fields: [
                        "preserved_segment_id": .string(segmentID.uuidString)
                    ],
                    flush: true
                )
                return
            }
            keyboardNavigationInteractionSourceID = nil
            keyboardNavigationResignShieldSegmentID = segmentID
            focusAcquisitionShieldSegmentID = segmentID
            activateKeyboardRetention()
            logLifecycle(
                phase: "focus_transfer_cancelled_preserved",
                fields: [
                    "preserved_segment_id": .string(segmentID.uuidString)
                ],
                flush: true
            )
            return
        }
        keyboardNavigationResignShieldSegmentID = nil
        focusAcquisitionShieldSegmentID = nil
        endKeyboardNavigationInteraction()
        logLifecycle(phase: "focus_transfer_cancelled", flush: true)
    }

    func armKeyboardRetentionInput(for segmentID: UUID) {
        guard !hasPendingExplicitKeyboardHide else {
            keyboardRetentionInputSegmentID = nil
            logLifecycle(
                phase: "keyboard_retention_input_arm_skipped_explicit_hide",
                fields: ["segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        keyboardRetentionInputSegmentID = segmentID
        activateKeyboardRetention()
        logLifecycle(
            phase: "keyboard_retention_input_armed",
            fields: ["segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    func keepKeyboardRetentionActive() {
        guard !hasPendingExplicitKeyboardHide else {
            logLifecycle(
                phase: "keyboard_retention_keep_skipped_explicit_hide",
                flush: true
            )
            return
        }
        activateKeyboardRetention()
        logLifecycle(phase: "keyboard_retention_kept_active")
    }

    func handleKeyboardRetentionTextInput(_ text: String) {
        guard let segmentID = keyboardRetentionInputSegmentID,
              !text.isEmpty else {
            return
        }
        logLifecycle(
            phase: "keyboard_retention_text_input",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "text_length": .int(text.count)
            ],
            flush: true
        )
        onKeyboardRetentionTextInput?(segmentID, text)
    }

    @discardableResult
    func requestCoalescedVerticalNavigation(to segmentID: UUID) -> Bool {
        activateKeyboardRetention()
        if pendingSubtitleEditorTransferTargetID != nil {
            queuedVerticalNavigationTargetID = segmentID
            return false
        }
        queuedVerticalNavigationTargetID = nil
        return true
    }

    func shouldPreserveKeyboardDuringSubtitleEditorTransfer(from segmentID: UUID) -> Bool {
        if let pendingSubtitleEditorTransferTargetID {
            return pendingSubtitleEditorTransferTargetID != segmentID
        }
        return keyboardNavigationInteractionSourceID == segmentID
            || keyboardNavigationResignShieldSegmentID == segmentID
    }

    func keyboardNavigationCurrentSegmentID(fallback: UUID?) -> UUID? {
        queuedVerticalNavigationTargetID
            ?? pendingSubtitleEditorTransferTargetID
            ?? keyboardNavigationInteractionSourceID
            ?? keyboardRetentionInputSegmentID
            ?? fallback
            ?? activeSegmentID
    }

    func shouldBlockKeyboardResignDuringNavigation(for segmentID: UUID) -> Bool {
        pendingSubtitleEditorTransferTargetID == nil
            && (
                keyboardNavigationInteractionSourceID == segmentID
                || keyboardNavigationResignShieldSegmentID == segmentID
            )
    }

    func hasActiveTextInputRegistration(
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) -> Bool {
        activeMode == mode && activeSegmentID == segmentID && activeTextView != nil
    }

    var hasAnyActiveTextInputRegistration: Bool {
        activeMode != nil && activeSegmentID != nil && activeTextView != nil
    }

    var hasFocusedTextInputRegistration: Bool {
        activeTextView?.isFirstResponder == true
    }

    var shouldPreserveFocusTransitionState: Bool {
        pendingSubtitleEditorTransferTargetID != nil
            || queuedVerticalNavigationTargetID != nil
            || keyboardNavigationInteractionSourceID != nil
            || keyboardNavigationResignShieldSegmentID != nil
            || keyboardRetentionInputSegmentID != nil
            || focusAcquisitionShieldSegmentID != nil
            || isKeyboardRetentionActive
            || hasAnyActiveTextInputRegistration
    }

    var shouldRouteSpecialNavigationToTextEditing: Bool {
        pendingSubtitleEditorTransferTargetID != nil
            || queuedVerticalNavigationTargetID != nil
            || keyboardNavigationInteractionSourceID != nil
            || keyboardNavigationResignShieldSegmentID != nil
            || keyboardRetentionInputSegmentID != nil
            || focusAcquisitionShieldSegmentID != nil
            || isKeyboardRetentionActive
            || hasAnyActiveTextInputRegistration
    }

    var hasPendingSubtitleEditorFocusAcquisition: Bool {
        focusAcquisitionShieldSegmentID != nil || queuedVerticalNavigationTargetID != nil
    }

    var hasPendingExplicitKeyboardHide: Bool {
        guard pendingExplicitKeyboardHideSegmentID != nil else {
            return false
        }
        return (ProcessInfo.processInfo.systemUptime - pendingExplicitKeyboardHideUptime)
            <= Self.explicitKeyboardHideIntentLifetime
    }

    var isSettledFocusedSegmentForKeyboardHide: Bool {
        guard hasFocusedTextInputRegistration,
              let activeSegmentID else {
            return false
        }
        if let focusAcquisitionShieldSegmentID {
            return focusAcquisitionShieldSegmentID == activeSegmentID
        }
        return true
    }

    var isBlockingFocusAcquisitionForKeyboardHide: Bool {
        guard !isSettledFocusedSegmentForKeyboardHide else {
            return false
        }
        return pendingSubtitleEditorTransferTargetID != nil
            || queuedVerticalNavigationTargetID != nil
            || focusAcquisitionShieldSegmentID != nil
    }

    var isKeyboardNavigationInteractionActive: Bool {
        keyboardNavigationInteractionSourceID != nil
    }

    func beginExplicitKeyboardHideRequest(for segmentID: UUID?) {
        pendingExplicitKeyboardHideSegmentID = segmentID ?? activeSegmentID
        pendingExplicitKeyboardHideUptime = ProcessInfo.processInfo.systemUptime
        let wasBlockingFocusAcquisition = isBlockingFocusAcquisitionForKeyboardHide
        let wasSettledFocusedSegment = isSettledFocusedSegmentForKeyboardHide
        clearTransientStateForExplicitKeyboardHide()
        logLifecycle(
            phase: "explicit_keyboard_hide_queued",
            fields: [
                "segment_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? ""),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(wasBlockingFocusAcquisition),
                "settled_focus_segment_for_keyboard_hide": .bool(wasSettledFocusedSegment)
            ],
            flush: true
        )
    }

    func markExplicitKeyboardHideDismissedEditingBeforeDidHide() {
        explicitKeyboardHideDismissedEditingBeforeDidHide = true
        logLifecycle(
            phase: "explicit_keyboard_hide_dismissed_editing_before_did_hide",
            fields: [
                "segment_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? "")
            ],
            flush: true
        )
    }

    func clearExplicitKeyboardHideDismissedEditingBeforeDidHide() {
        explicitKeyboardHideDismissedEditingBeforeDidHide = false
    }

    func clearExplicitKeyboardHideForUserInitiatedEditing() {
        guard hasPendingExplicitKeyboardHide || explicitKeyboardHideDismissedEditingBeforeDidHide else {
            return
        }
        clearExplicitKeyboardHideRequest()
        clearExplicitKeyboardHideDismissedEditingBeforeDidHide()
        logLifecycle(
            phase: "explicit_keyboard_hide_cleared_for_user_initiated_editing",
            flush: true
        )
    }

    private func clearTransientStateForExplicitKeyboardHide() {
        cancelPendingKeyboardRetentionRelease()
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardNavigationInteractionSourceID = nil
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        focusAcquisitionShieldSegmentID = nil
        lastKeyboardPreservingTouchSegmentID = nil
        lastKeyboardPreservingTouchUptime = 0
        deactivateKeyboardRetentionImmediately()
    }

    func shouldSuppressRefocusAfterExplicitHide(for segmentID: UUID) -> Bool {
        guard hasPendingExplicitKeyboardHide else {
            return false
        }
        guard let pendingExplicitKeyboardHideSegmentID else {
            return true
        }
        return pendingExplicitKeyboardHideSegmentID == segmentID
            || activeSegmentID == segmentID
    }

    @discardableResult
    func consumeExplicitKeyboardHideIfReady(focusedSegmentID: UUID? = nil) -> Bool {
        guard hasPendingExplicitKeyboardHide else {
            clearExplicitKeyboardHideRequest()
            return false
        }
        if let focusedSegmentID,
           let pendingExplicitKeyboardHideSegmentID,
           focusedSegmentID != pendingExplicitKeyboardHideSegmentID {
            return false
        }
        logLifecycle(
            phase: "explicit_keyboard_hide_consumed_after_transition",
            fields: [
                "focused_segment_id": .string(focusedSegmentID?.uuidString ?? ""),
                "segment_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? "")
            ],
            flush: true
        )
        clearExplicitKeyboardHideRequest()
        return true
    }

    func clearExplicitKeyboardHideRequest() {
        pendingExplicitKeyboardHideSegmentID = nil
        pendingExplicitKeyboardHideUptime = 0
    }

    func hadRecentKeyboardPreservingTouch(
        for segmentID: UUID,
        maximumAge: TimeInterval = 0.35
    ) -> Bool {
        guard !hasPendingExplicitKeyboardHide else {
            return false
        }
        if keyboardNavigationInteractionSourceID == segmentID {
            return true
        }
        guard lastKeyboardPreservingTouchSegmentID == segmentID else {
            return false
        }
        return (ProcessInfo.processInfo.systemUptime - lastKeyboardPreservingTouchUptime) <= maximumAge
    }

    func hasRecentKeyboardPreservingTouch(
        maximumAge: TimeInterval = 0.35
    ) -> Bool {
        guard !hasPendingExplicitKeyboardHide else {
            return false
        }
        if keyboardNavigationInteractionSourceID != nil {
            return true
        }
        return lastKeyboardPreservingTouchSegmentID != nil
            && (ProcessInfo.processInfo.systemUptime - lastKeyboardPreservingTouchUptime) <= maximumAge
    }

    private func markRecentKeyboardPreservingTarget(_ segmentID: UUID) {
        lastKeyboardPreservingTouchSegmentID = segmentID
        lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
    }

    func shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for segmentID: UUID) -> Bool {
        focusAcquisitionShieldSegmentID == segmentID
    }

    func isFastNavigationFocusTarget(_ segmentID: UUID) -> Bool {
        pendingSubtitleEditorTransferTargetID == nil
            && queuedVerticalNavigationTargetID == nil
            && focusAcquisitionShieldSegmentID == segmentID
            && isKeyboardRetentionActive
    }

    @discardableResult
    func moveCursorLeft() -> Bool {
        activeTextView?.moveCursorLeft() ?? false
    }

    @discardableResult
    func moveCursorRight() -> Bool {
        activeTextView?.moveCursorRight() ?? false
    }

    func registerKeyboardRetentionTextField(_ textField: KeyboardRetentionUITextField) {
        keyboardRetentionTextField = textField
    }

    func unregisterKeyboardRetentionTextField(_ textField: KeyboardRetentionUITextField) {
        guard keyboardRetentionTextField === textField else {
            return
        }
        keyboardRetentionTextField = nil
    }

    private func activateKeyboardRetention(claimingFirstResponder: Bool = true) {
        guard !hasPendingExplicitKeyboardHide else {
            cancelPendingKeyboardRetentionRelease()
            isKeyboardRetentionActive = false
            shouldClaimKeyboardRetentionFirstResponder = false
            logLifecycle(
                phase: "keyboard_retention_activation_skipped_explicit_hide",
                flush: true
            )
            return
        }
        let wasActive = isKeyboardRetentionActive
        cancelPendingKeyboardRetentionRelease()
        isKeyboardRetentionActive = true
        shouldClaimKeyboardRetentionFirstResponder = claimingFirstResponder
        if !wasActive {
            logLifecycle(phase: "keyboard_retention_activated", flush: true)
        }
        guard claimingFirstResponder else {
            logLifecycle(
                phase: "keyboard_retention_activation_skipped_first_responder_claim",
                flush: true
            )
            return
        }
        guard !hasFocusedTextInputRegistration else {
            return
        }
        guard let keyboardRetentionTextField,
              keyboardRetentionTextField.window != nil,
              !keyboardRetentionTextField.isFirstResponder else {
            logLifecycle(
                phase: "keyboard_retention_first_responder_skipped",
                fields: [
                    "has_text_field": .bool(keyboardRetentionTextField != nil),
                    "is_window_nil": .bool(keyboardRetentionTextField?.window == nil),
                    "is_already_first_responder": .bool(keyboardRetentionTextField?.isFirstResponder == true)
                ]
            )
            return
        }
        keyboardRetentionTextField.becomeFirstResponder()
        logLifecycle(phase: "keyboard_retention_first_responder_claimed", flush: true)
    }

    private func scheduleKeyboardRetentionReleaseIfNeeded() {
        guard isKeyboardRetentionActive else { return }
        cancelPendingKeyboardRetentionRelease()
        pendingKeyboardRetentionReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.keyboardRetentionReleaseDelayNanoseconds)
            guard let self,
                  self.keyboardNavigationInteractionSourceID == nil,
                  self.pendingSubtitleEditorTransferTargetID == nil,
                  self.keyboardRetentionInputSegmentID == nil else {
                return
            }
            self.deactivateKeyboardRetentionImmediately()
            self.keyboardNavigationResignShieldSegmentID = nil
            self.pendingKeyboardRetentionReleaseTask = nil
            self.logLifecycle(phase: "keyboard_retention_release_completed", flush: true)
        }
    }

    private func cancelPendingKeyboardRetentionRelease() {
        pendingKeyboardRetentionReleaseTask?.cancel()
        pendingKeyboardRetentionReleaseTask = nil
    }

    private func scheduleFocusAcquisitionShieldReleaseIfNeeded(for segmentID: UUID) {
        guard focusAcquisitionShieldSegmentID == segmentID else {
            return
        }
        cancelPendingFocusAcquisitionShieldRelease()
        pendingFocusAcquisitionShieldReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.focusAcquisitionShieldReleaseDelayNanoseconds)
            guard let self,
                  self.focusAcquisitionShieldSegmentID == segmentID else {
                return
            }
            self.focusAcquisitionShieldSegmentID = nil
            self.pendingFocusAcquisitionShieldReleaseTask = nil
        }
    }

    private func cancelPendingFocusAcquisitionShieldRelease() {
        pendingFocusAcquisitionShieldReleaseTask?.cancel()
        pendingFocusAcquisitionShieldReleaseTask = nil
    }

    private func deactivateKeyboardRetentionImmediately() {
        cancelPendingKeyboardRetentionRelease()
        let wasActive = isKeyboardRetentionActive
        isKeyboardRetentionActive = false
        shouldClaimKeyboardRetentionFirstResponder = true
        guard let keyboardRetentionTextField,
              keyboardRetentionTextField.isFirstResponder else {
            if wasActive {
                logLifecycle(phase: "keyboard_retention_deactivated_no_text_field_resign", flush: true)
            }
            return
        }
        _ = keyboardRetentionTextField.resignFirstResponder()
        logLifecycle(phase: "keyboard_retention_deactivated", flush: true)
    }

    private func logLifecycle(
        phase: String,
        fields additionalFields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "input_kind": .string("text_input_navigation_lifecycle"),
            "screen": .string("editor"),
            "phase": .string(phase),
            "active_mode": .string(activeMode.map { "\($0)" } ?? ""),
            "active_segment_id": .string(activeSegmentID?.uuidString ?? ""),
            "pending_transfer_id": .string(pendingSubtitleEditorTransferTargetID?.uuidString ?? ""),
            "queued_vertical_target_id": .string(queuedVerticalNavigationTargetID?.uuidString ?? ""),
            "keyboard_navigation_interaction_source_id": .string(keyboardNavigationInteractionSourceID?.uuidString ?? ""),
            "keyboard_resign_shield_id": .string(keyboardNavigationResignShieldSegmentID?.uuidString ?? ""),
            "keyboard_retention_input_id": .string(keyboardRetentionInputSegmentID?.uuidString ?? ""),
            "focus_acquisition_shield_id": .string(focusAcquisitionShieldSegmentID?.uuidString ?? ""),
            "pending_explicit_keyboard_hide_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? ""),
            "has_pending_explicit_keyboard_hide": .bool(hasPendingExplicitKeyboardHide),
            "explicit_keyboard_hide_dismissed_editing_before_did_hide": .bool(
                explicitKeyboardHideDismissedEditingBeforeDidHide
            ),
            "blocking_focus_acquisition_for_keyboard_hide": .bool(isBlockingFocusAcquisitionForKeyboardHide),
            "settled_focus_segment_for_keyboard_hide": .bool(isSettledFocusedSegmentForKeyboardHide),
            "is_keyboard_retention_active": .bool(isKeyboardRetentionActive),
            "has_active_text_input_registration": .bool(hasAnyActiveTextInputRegistration),
            "has_focused_text_input_registration": .bool(hasFocusedTextInputRegistration)
        ]
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        InteractionDiagnosticsLogger.shared.log(
            "input_text_navigation_lifecycle",
            fields: fields,
            flush: flush
        )
    }

    private func shouldClaimKeyboardRetentionFirstResponderOnPreservedUnregister(
        sourceSegmentID: UUID
    ) -> Bool {
        guard focusAcquisitionShieldSegmentID == sourceSegmentID else {
            return true
        }
        return pendingSubtitleEditorTransferTargetID != nil
            || queuedVerticalNavigationTargetID != nil
            || keyboardNavigationInteractionSourceID != nil
            || keyboardNavigationResignShieldSegmentID != nil
            || keyboardRetentionInputSegmentID != nil
    }
}
