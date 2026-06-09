import SwiftUI
import UIKit

struct GlobalKeyboardShortcutView: UIViewRepresentable {
    let isEditing: Bool

    var onPlayPause: () -> Void
    var onDeleteSelected: () -> Void
    var onEditSelected: () -> Void
    var onAdjustStart: (_ push: Bool) -> Void
    var onAdjustEnd: (_ push: Bool) -> Void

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
}

final class GlobalKeyboardShortcutResponder: UIView {
    var onPlayPause: (() -> Void)?
    var onDeleteSelected: (() -> Void)?
    var onEditSelected: (() -> Void)?
    var onAdjustStart: ((_ push: Bool) -> Void)?
    var onAdjustEnd: ((_ push: Bool) -> Void)?

    override var canBecomeFirstResponder: Bool {
        return true
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let press = presses.first,
              let key = press.key else {
            super.pressesBegan(presses, with: event)
            return
        }

        let keyCode = key.keyCode
        let modifiers = key.modifierFlags

        if keyCode == .keyboardSpacebar {
            onPlayPause?()
            return
        }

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

        if keyCode == .keyboardLeftArrow {
            if modifiers.contains(.shift) {
                onAdjustStart?(false) // pull start (left)
                return
            } else if modifiers.contains(.control) {
                onAdjustEnd?(false) // pull end (left)
                return
            }
        }

        if keyCode == .keyboardRightArrow {
            if modifiers.contains(.shift) {
                onAdjustStart?(true) // push start (right)
                return
            } else if modifiers.contains(.control) {
                onAdjustEnd?(true) // push end (right)
                return
            }
        }

        super.pressesBegan(presses, with: event)
    }
}
