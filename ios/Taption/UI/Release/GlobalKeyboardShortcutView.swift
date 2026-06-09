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
