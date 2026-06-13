import Combine
import Foundation
import UIKit

@MainActor
final class EditorTextInputNavigationController: ObservableObject {
    static let keyboardRetentionReleaseDelayNanoseconds: UInt64 = 120_000_000

    private weak var activeTextView: SubtitleMultilineUITextView?
    private weak var keyboardRetentionTextField: KeyboardRetentionUITextField?
    private var pendingKeyboardRetentionReleaseTask: Task<Void, Never>?
    private(set) var activeMode: KeyboardNavigationOverlayMode?
    private(set) var activeSegmentID: UUID?
    private(set) var pendingSubtitleEditorTransferTargetID: UUID?
    private(set) var keyboardNavigationInteractionSourceID: UUID?
    @Published private(set) var isKeyboardRetentionActive = false

    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?

    func register(
        textView: SubtitleMultilineUITextView,
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) {
        activeTextView = textView
        activeMode = mode
        activeSegmentID = segmentID
    }

    func unregister(
        textView: SubtitleMultilineUITextView,
        segmentID: UUID
    ) {
        let isMatchingActiveTextView = activeTextView === textView
        let isLingeringRegistrationForSegment = activeTextView == nil && activeSegmentID == segmentID
        guard isMatchingActiveTextView || isLingeringRegistrationForSegment else {
            return
        }
        if shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segmentID) {
            clearActiveRegistration()
            return
        }
        clear()
    }

    func clear() {
        cancelPendingKeyboardRetentionRelease()
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        keyboardNavigationInteractionSourceID = nil
        deactivateKeyboardRetentionImmediately()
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

    func endKeyboardNavigationInteraction() {
        keyboardNavigationInteractionSourceID = nil
        guard pendingSubtitleEditorTransferTargetID == nil else {
            return
        }
        scheduleKeyboardRetentionReleaseIfNeeded()
    }

    func prepareSubtitleEditorTransfer(to segmentID: UUID) {
        pendingSubtitleEditorTransferTargetID = segmentID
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
        guard pendingSubtitleEditorTransferTargetID == focusedSegmentID else {
            return
        }
        pendingSubtitleEditorTransferTargetID = nil
        endKeyboardNavigationInteraction()
    }

    func cancelPendingSubtitleEditorTransfer() {
        pendingSubtitleEditorTransferTargetID = nil
        endKeyboardNavigationInteraction()
    }

    func shouldPreserveKeyboardDuringSubtitleEditorTransfer(from segmentID: UUID) -> Bool {
        if let pendingSubtitleEditorTransferTargetID {
            return pendingSubtitleEditorTransferTargetID != segmentID
        }
        return keyboardNavigationInteractionSourceID == segmentID
    }

    func keyboardNavigationCurrentSegmentID(fallback: UUID?) -> UUID? {
        pendingSubtitleEditorTransferTargetID
            ?? keyboardNavigationInteractionSourceID
            ?? fallback
            ?? activeSegmentID
    }

    func shouldBlockKeyboardResignDuringNavigation(for segmentID: UUID) -> Bool {
        pendingSubtitleEditorTransferTargetID == nil
            && keyboardNavigationInteractionSourceID == segmentID
    }

    func hasActiveTextInputRegistration(
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) -> Bool {
        activeMode == mode && activeSegmentID == segmentID && activeTextView != nil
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
                  self.pendingSubtitleEditorTransferTargetID == nil else {
                return
            }
            self.deactivateKeyboardRetentionImmediately()
            self.pendingKeyboardRetentionReleaseTask = nil
        }
    }

    private func cancelPendingKeyboardRetentionRelease() {
        pendingKeyboardRetentionReleaseTask?.cancel()
        pendingKeyboardRetentionReleaseTask = nil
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
