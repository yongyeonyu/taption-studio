import SwiftUI
import UIKit

struct GlobalKeyboardShortcutView: UIViewRepresentable {
    let isEditing: Bool

    var onPlayPause: () -> Void
    var onDeleteSelected: () -> Void
    var onEditSelected: () -> Void
    var onAdjustStart: (_ push: Bool) -> Void
    var onAdjustEnd: (_ push: Bool) -> Void
    var onStepFrame: (_ steps: Int) -> Void
    var onMoveUp: () -> Void
    var onMoveDown: () -> Void
    var onTabPressed: () -> Void

    func makeUIView(context: Context) -> GlobalKeyboardShortcutResponder {
        let view = GlobalKeyboardShortcutResponder()
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: GlobalKeyboardShortcutResponder, context: Context) {
        uiView.onPlayPause = onPlayPause
        uiView.onDeleteSelected = onDeleteSelected
        uiView.onEditSelected = onEditSelected
        uiView.onAdjustStart = onAdjustStart
        uiView.onAdjustEnd = onAdjustEnd
        uiView.onStepFrame = onStepFrame
        uiView.onMoveUp = onMoveUp
        uiView.onMoveDown = onMoveDown
        uiView.onTabPressed = onTabPressed

        if !isEditing {
            DispatchQueue.main.async {
                if !uiView.isFirstResponder && uiView.window != nil {
                    uiView.becomeFirstResponder()
                }
            }
        } else {
            DispatchQueue.main.async {
                if uiView.isFirstResponder {
                    _ = uiView.resignFirstResponder()
                }
            }
        }
    }

    static func dismantleUIView(_ uiView: GlobalKeyboardShortcutResponder, coordinator: ()) {
        uiView.tearDownForDismantle()
    }
}

final class GlobalKeyboardShortcutResponder: UIView {
    var onPlayPause: (() -> Void)?
    var onDeleteSelected: (() -> Void)?
    var onEditSelected: (() -> Void)?
    var onAdjustStart: ((_ push: Bool) -> Void)?
    var onAdjustEnd: ((_ push: Bool) -> Void)?
    var onStepFrame: ((_ steps: Int) -> Void)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onTabPressed: (() -> Void)?

    private var activeArrowKey: UIKeyboardHIDUsage?
    private var repeatTimer: Timer?

    override var canBecomeFirstResponder: Bool {
        return true
    }

    override var keyCommands: [UIKeyCommand]? {
        return [
            UIKeyCommand(input: " ", modifierFlags: [], action: #selector(spacebarPressed))
        ]
    }

    @objc private func spacebarPressed() {
        onPlayPause?()
    }

    deinit {
        tearDownForDismantle()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            becomeFirstResponder()
        } else {
            stopRepeat()
        }
    }

    override func resignFirstResponder() -> Bool {
        stopRepeat()
        return super.resignFirstResponder()
    }

    private func stopRepeat() {
        activeArrowKey = nil
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    func tearDownForDismantle() {
        stopRepeat()
        clearCallbacks()
    }

    private func clearCallbacks() {
        onPlayPause = nil
        onDeleteSelected = nil
        onEditSelected = nil
        onAdjustStart = nil
        onAdjustEnd = nil
        onStepFrame = nil
        onMoveUp = nil
        onMoveDown = nil
        onTabPressed = nil
    }

    private func startRepeatTimer(for keyCode: UIKeyboardHIDUsage, action: @escaping () -> Void) {
        repeatTimer?.invalidate()
        // Delay before repeating: 0.3 seconds.
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
            guard let self = self, self.activeArrowKey == keyCode else { return }
            // Once the delay finishes, start a repeating timer at a fast rate.
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
                guard let self = self, self.activeArrowKey == keyCode else { return }
                action()
            }
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let press = presses.first,
              let key = press.key else {
            super.pressesBegan(presses, with: event)
            return
        }

        let keyCode = key.keyCode
        let modifiers = key.modifierFlags

        // Spacebar is handled via keyCommands to avoid getting swallowed by system views.

        if keyCode == .keyboardDeleteOrBackspace || keyCode == .keyboardDeleteForward {
            if modifiers.contains(.control) {
                onDeleteSelected?()
                return
            }
        }

        if keyCode == .keyboardF2 {
            onEditSelected?()
            return
        }

        if keyCode == .keyboardTab {
            onTabPressed?()
            return
        }

        let hasNoRelevantModifiers = modifiers.intersection([.shift, .control, .alternate, .command]).isEmpty

        if keyCode == .keyboardLeftArrow {
            if modifiers.contains(.control) || modifiers.contains(.command) {
                stopRepeat()
                onAdjustStart?(false) // pull start (left)
                return
            } else if modifiers.contains(.alternate) {
                stopRepeat()
                onAdjustEnd?(false) // pull end (left)
                return
            } else if modifiers.contains(.shift) {
                stopRepeat()
                onAdjustStart?(false)
                return
            } else if hasNoRelevantModifiers {
                if activeArrowKey != .keyboardLeftArrow {
                    activeArrowKey = .keyboardLeftArrow
                    onStepFrame?(-1)
                    startRepeatTimer(for: .keyboardLeftArrow) { [weak self] in
                        self?.onStepFrame?(-1)
                    }
                }
                return
            }
        }

        if keyCode == .keyboardRightArrow {
            if modifiers.contains(.control) || modifiers.contains(.command) {
                stopRepeat()
                onAdjustStart?(true) // push start (right)
                return
            } else if modifiers.contains(.alternate) {
                stopRepeat()
                onAdjustEnd?(true) // push end (right)
                return
            } else if modifiers.contains(.shift) {
                stopRepeat()
                onAdjustStart?(true)
                return
            } else if hasNoRelevantModifiers {
                if activeArrowKey != .keyboardRightArrow {
                    activeArrowKey = .keyboardRightArrow
                    onStepFrame?(1)
                    startRepeatTimer(for: .keyboardRightArrow) { [weak self] in
                        self?.onStepFrame?(1)
                    }
                }
                return
            }
        }

        if keyCode == .keyboardUpArrow {
            if hasNoRelevantModifiers {
                if activeArrowKey != .keyboardUpArrow {
                    activeArrowKey = .keyboardUpArrow
                    onMoveUp?()
                    startRepeatTimer(for: .keyboardUpArrow) { [weak self] in
                        self?.onMoveUp?()
                    }
                }
                return
            }
        }

        if keyCode == .keyboardDownArrow {
            if hasNoRelevantModifiers {
                if activeArrowKey != .keyboardDownArrow {
                    activeArrowKey = .keyboardDownArrow
                    onMoveDown?()
                    startRepeatTimer(for: .keyboardDownArrow) { [weak self] in
                        self?.onMoveDown?()
                    }
                }
                return
            }
        }

        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if let key = press.key {
                let keyCode = key.keyCode
                if keyCode == activeArrowKey {
                    stopRepeat()
                }
            }
        }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if let key = press.key {
                let keyCode = key.keyCode
                if keyCode == activeArrowKey {
                    stopRepeat()
                }
            }
        }
        super.pressesCancelled(presses, with: event)
    }
}
