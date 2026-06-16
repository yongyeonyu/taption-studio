import Combine
import Foundation
import UIKit

@MainActor
final class EditorTextInputNavigationController: ObservableObject {
    static let keyboardRetentionReleaseDelayNanoseconds: UInt64 = 600_000_000
    static let focusAcquisitionShieldReleaseDelayNanoseconds: UInt64 = 520_000_000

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
    @Published private(set) var isKeyboardRetentionActive = false

    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onKeyboardRetentionTextInput: ((UUID, String) -> Void)?
    var onCommitQueuedVerticalNavigation: ((UUID) -> Void)?

    func register(
        textView: SubtitleMultilineUITextView,
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) {
        activeTextView = textView
        activeMode = mode
        activeSegmentID = segmentID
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
        if shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segmentID)
            || shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID) {
            clearActiveRegistration()
            return true
        }
        clear()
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
        return true
    }

    func clear() {
        cancelPendingKeyboardRetentionRelease()
        cancelPendingFocusAcquisitionShieldRelease()
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardNavigationInteractionSourceID = nil
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        focusAcquisitionShieldSegmentID = nil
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

    func beginKeyboardNavigationInteraction(from segmentID: UUID?) {
        keyboardNavigationInteractionSourceID = segmentID ?? activeSegmentID
        guard keyboardNavigationInteractionSourceID != nil else {
            return
        }
        activateKeyboardRetention()
    }

    func endKeyboardNavigationInteraction(preserveRetention: Bool = false) {
        keyboardNavigationInteractionSourceID = nil
        guard pendingSubtitleEditorTransferTargetID == nil else {
            return
        }
        if preserveRetention {
            keyboardNavigationResignShieldSegmentID = nil
            activateKeyboardRetention()
            return
        }
        scheduleKeyboardRetentionReleaseIfNeeded()
    }

    func prepareSubtitleEditorTransfer(to segmentID: UUID, preserveKeyboard: Bool = true) {
        cancelPendingFocusAcquisitionShieldRelease()
        keyboardRetentionInputSegmentID = nil
        pendingSubtitleEditorTransferTargetID = segmentID
        focusAcquisitionShieldSegmentID = segmentID
        if preserveKeyboard {
            activateKeyboardRetention()
        }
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
    }

    func prepareFastNavigationFocusAcquisition(to segmentID: UUID) {
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardRetentionInputSegmentID = nil
        focusAcquisitionShieldSegmentID = segmentID
        activateKeyboardRetention()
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
        guard let queuedTargetID,
              queuedTargetID != focusedSegmentID else {
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.onCommitQueuedVerticalNavigation?(queuedTargetID)
        }
    }

    func cancelPendingSubtitleEditorTransfer() {
        pendingSubtitleEditorTransferTargetID = nil
        queuedVerticalNavigationTargetID = nil
        keyboardRetentionInputSegmentID = nil
        keyboardNavigationResignShieldSegmentID = nil
        cancelPendingFocusAcquisitionShieldRelease()
        focusAcquisitionShieldSegmentID = nil
        endKeyboardNavigationInteraction()
    }

    func armKeyboardRetentionInput(for segmentID: UUID) {
        keyboardRetentionInputSegmentID = segmentID
        activateKeyboardRetention()
    }

    func keepKeyboardRetentionActive() {
        activateKeyboardRetention()
    }

    func handleKeyboardRetentionTextInput(_ text: String) {
        guard let segmentID = keyboardRetentionInputSegmentID,
              !text.isEmpty else {
            return
        }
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
            || keyboardRetentionInputSegmentID != nil
            || focusAcquisitionShieldSegmentID != nil
            || isKeyboardRetentionActive
            || hasAnyActiveTextInputRegistration
    }

    var hasPendingSubtitleEditorFocusAcquisition: Bool {
        focusAcquisitionShieldSegmentID != nil || queuedVerticalNavigationTargetID != nil
    }

    var isKeyboardNavigationInteractionActive: Bool {
        keyboardNavigationInteractionSourceID != nil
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

    private func activateKeyboardRetention() {
        cancelPendingKeyboardRetentionRelease()
        isKeyboardRetentionActive = true
        guard !hasFocusedTextInputRegistration else {
            return
        }
        guard let keyboardRetentionTextField,
              keyboardRetentionTextField.window != nil,
              !keyboardRetentionTextField.isFirstResponder else {
            return
        }
        keyboardRetentionTextField.becomeFirstResponder()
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
        isKeyboardRetentionActive = false
        guard let keyboardRetentionTextField,
              keyboardRetentionTextField.isFirstResponder else {
            return
        }
        _ = keyboardRetentionTextField.resignFirstResponder()
    }
}
