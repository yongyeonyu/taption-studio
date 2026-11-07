import UIKit

nonisolated enum SubtitleHardwareMergeShortcutPolicy {
    static func targetPrevious(
        keyCode: UIKeyboardHIDUsage,
        modifierFlags: UIKeyModifierFlags
    ) -> Bool? {
        guard modifierFlags.contains(.shift),
              modifierFlags.intersection([.control, .alternate, .command]).isEmpty else { return nil }
        switch keyCode {
        case .keyboardLeftArrow: return true
        case .keyboardRightArrow: return false
        default: return nil
        }
    }
}

enum SubtitleHardwareTextSelectionDirection: Equatable, Sendable {
    case characterBackward
    case characterForward
    case documentStart
    case documentEnd
}

nonisolated enum SubtitleHardwareTextSelectionPolicy {
    static func direction(
        keyCode: UIKeyboardHIDUsage,
        modifierFlags: UIKeyModifierFlags
    ) -> SubtitleHardwareTextSelectionDirection? {
        guard modifierFlags.contains(.shift),
              modifierFlags.intersection([.control, .alternate, .command]).isEmpty else {
            return nil
        }
        switch keyCode {
        case .keyboardUpArrow:
            return .documentStart
        case .keyboardDownArrow:
            return .documentEnd
        default:
            return nil
        }
    }
}

struct BetaDeviceTestShiftArrowSelectionEvidence: Sendable {
    static let unavailable = BetaDeviceTestShiftArrowSelectionEvidence(
        passed: false,
        backwardRange: "",
        forwardRange: "",
        documentStartRange: "",
        documentEndRange: ""
    )

    let passed: Bool
    let backwardRange: String
    let forwardRange: String
    let documentStartRange: String
    let documentEndRange: String
}

extension SubtitleMultilineUITextView {
    @objc func handleMergePreviousSubtitleKeyCommand() {
        requestNeighborMergeFromHardwareKeyboard(targetPrevious: true)
    }

    @objc func handleMergeNextSubtitleKeyCommand() {
        requestNeighborMergeFromHardwareKeyboard(targetPrevious: false)
    }

    func requestNeighborMergeFromHardwareKeyboard(targetPrevious: Bool) {
        shiftOnlyPressWasChorded = true
        guard isFirstResponder, isEditable else { return }
        if markedTextRange != nil {
            unmarkText()
            delegate?.textViewDidChange?(self)
        }
        publishHardwareKeyboardActivity(source: "subtitle_text_merge_shift_arrow")
        NotificationCenter.default.post(
            name: .taptionSubtitleMergeShortcutRequested,
            object: self,
            userInfo: ["targetPrevious": targetPrevious]
        )
    }

    @discardableResult
    func extendHardwareTextSelection(
        _ direction: SubtitleHardwareTextSelectionDirection
    ) -> Bool {
        if markedTextRange != nil {
            unmarkText()
        }
        guard isEditable,
              isSelectable,
              let currentRange = selectedTextRange else {
            return false
        }

        let resolvedSelection = resolvedHardwareTextSelectionAnchorAndExtent(
            currentRange: currentRange,
            direction: direction
        )
        let targetPosition: UITextPosition
        switch direction {
        case .characterBackward:
            targetPosition = position(
                from: resolvedSelection.extent,
                offset: -1
            ) ?? beginningOfDocument
        case .characterForward:
            targetPosition = position(
                from: resolvedSelection.extent,
                offset: 1
            ) ?? endOfDocument
        case .documentStart:
            targetPosition = beginningOfDocument
        case .documentEnd:
            targetPosition = endOfDocument
        }

        hardwareTextSelectionAnchorPosition = resolvedSelection.anchor
        let ordering = compare(resolvedSelection.anchor, to: targetPosition)
        let start = ordering == .orderedDescending
            ? targetPosition
            : resolvedSelection.anchor
        let end = ordering == .orderedDescending
            ? resolvedSelection.anchor
            : targetPosition
        guard let updatedRange = textRange(from: start, to: end),
              compare(currentRange.start, to: updatedRange.start) != .orderedSame
                || compare(currentRange.end, to: updatedRange.end) != .orderedSame else {
            return false
        }

        selectedTextRange = updatedRange
        delegate?.textViewDidChangeSelection?(self)
        scrollRangeToVisible(selectedRange)
        return true
    }

    func resetHardwareTextSelectionAnchor() {
        hardwareTextSelectionAnchorPosition = nil
    }

    @objc func handleShiftLeftSelectionKeyCommand() {
        handleHardwareTextSelection(
            .characterBackward,
            source: "subtitle_text_shift_left_selection"
        )
    }

    @objc func handleShiftRightSelectionKeyCommand() {
        handleHardwareTextSelection(
            .characterForward,
            source: "subtitle_text_shift_right_selection"
        )
    }

    @objc func handleShiftUpSelectionKeyCommand() {
        handleHardwareTextSelection(
            .documentStart,
            source: "subtitle_text_shift_up_select_start"
        )
    }

    @objc func handleShiftDownSelectionKeyCommand() {
        handleHardwareTextSelection(
            .documentEnd,
            source: "subtitle_text_shift_down_select_end"
        )
    }

    func handleHardwareTextSelection(
        _ direction: SubtitleHardwareTextSelectionDirection,
        source: String
    ) {
        shiftOnlyPressWasChorded = true
        if direction == .documentStart || direction == .documentEnd {
            HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.selectTextActionID)
        }
        publishHardwareKeyboardActivity(source: source)
        _ = extendHardwareTextSelection(direction)
    }

    #if DEBUG
    func runBetaDeviceTestShiftArrowSelectionSequence()
        -> BetaDeviceTestShiftArrowSelectionEvidence {
        // This legacy probe assumes all four Shift arrows select text. Do not
        // report that obsolete shortcut contract as PASS after horizontal arrows
        // have become merge commands. Current routing needs its own UI proof.
        guard Self.selector(forBindingID: "text.shift_left") != nil,
              Self.selector(forBindingID: "text.shift_right") != nil,
              Self.selector(forBindingID: "text.shift_up") != nil,
              Self.selector(forBindingID: "text.shift_down") != nil else { return .unavailable }
        let textLength = ((text ?? "") as NSString).length
        guard textLength >= 4 else { return .unavailable }
        let midpoint = textLength / 2

        selectedRange = NSRange(location: midpoint, length: 0)
        resetHardwareTextSelectionAnchor()
        handleShiftLeftSelectionKeyCommand()
        handleShiftLeftSelectionKeyCommand()
        let backwardRange = selectedRange

        resetHardwareTextSelectionAnchor()
        selectedRange = NSRange(location: midpoint, length: 0)
        handleShiftRightSelectionKeyCommand()
        handleShiftRightSelectionKeyCommand()
        let forwardRange = selectedRange

        resetHardwareTextSelectionAnchor()
        selectedRange = NSRange(location: midpoint, length: 0)
        handleShiftUpSelectionKeyCommand()
        let documentStartRange = selectedRange

        resetHardwareTextSelectionAnchor()
        selectedRange = NSRange(location: midpoint, length: 0)
        handleShiftDownSelectionKeyCommand()
        let documentEndRange = selectedRange

        let passed =
            backwardRange == NSRange(location: midpoint - 2, length: 2)
            && forwardRange == NSRange(location: midpoint, length: 2)
            && documentStartRange == NSRange(location: 0, length: midpoint)
            && documentEndRange == NSRange(
                location: midpoint,
                length: textLength - midpoint
            )
        return BetaDeviceTestShiftArrowSelectionEvidence(
            passed: passed,
            backwardRange: NSStringFromRange(backwardRange),
            forwardRange: NSStringFromRange(forwardRange),
            documentStartRange: NSStringFromRange(documentStartRange),
            documentEndRange: NSStringFromRange(documentEndRange)
        )
    }
    #endif

    private func resolvedHardwareTextSelectionAnchorAndExtent(
        currentRange: UITextRange,
        direction: SubtitleHardwareTextSelectionDirection
    ) -> (anchor: UITextPosition, extent: UITextPosition) {
        if let anchor = hardwareTextSelectionAnchorPosition {
            if compare(currentRange.start, to: anchor) == .orderedSame {
                return (anchor, currentRange.end)
            }
            if compare(currentRange.end, to: anchor) == .orderedSame {
                return (anchor, currentRange.start)
            }
        }

        switch direction {
        case .characterBackward, .documentStart:
            return (currentRange.end, currentRange.start)
        case .characterForward, .documentEnd:
            return (currentRange.start, currentRange.end)
        }
    }
}
