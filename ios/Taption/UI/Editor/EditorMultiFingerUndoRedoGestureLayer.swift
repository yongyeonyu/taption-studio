import SwiftUI
import UIKit

struct EditorMultiFingerUndoRedoGestureLayer: UIViewRepresentable {
    let onUndo: () -> Void
    let onRedo: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onUndo: onUndo, onRedo: onRedo)
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        context.coordinator.update(onUndo: onUndo, onRedo: onRedo)
        uiView.coordinator = context.coordinator
        context.coordinator.install(on: uiView.window)
    }

    static func dismantleUIView(_ uiView: HostView, coordinator: Coordinator) {
        coordinator.uninstall()
        uiView.coordinator = nil
    }

    final class HostView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.install(on: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var onUndo: () -> Void
        private var onRedo: () -> Void
        private weak var installedWindow: UIWindow?
        private var undoTapRecognizer: UITapGestureRecognizer?
        private var redoTapRecognizer: UITapGestureRecognizer?

        init(onUndo: @escaping () -> Void, onRedo: @escaping () -> Void) {
            self.onUndo = onUndo
            self.onRedo = onRedo
        }

        deinit {
            uninstall()
        }

        func update(onUndo: @escaping () -> Void, onRedo: @escaping () -> Void) {
            self.onUndo = onUndo
            self.onRedo = onRedo
        }

        func install(on window: UIWindow?) {
            guard installedWindow !== window else { return }
            uninstall()
            guard let window else { return }

            let redoRecognizer = makeTapRecognizer(
                touchCount: 3,
                action: #selector(handleRedoTap(_:))
            )
            let undoRecognizer = makeTapRecognizer(
                touchCount: 2,
                action: #selector(handleUndoTap(_:))
            )
            undoRecognizer.require(toFail: redoRecognizer)

            window.addGestureRecognizer(undoRecognizer)
            window.addGestureRecognizer(redoRecognizer)
            installedWindow = window
            undoTapRecognizer = undoRecognizer
            redoTapRecognizer = redoRecognizer
        }

        func uninstall() {
            if let undoTapRecognizer {
                installedWindow?.removeGestureRecognizer(undoTapRecognizer)
            }
            if let redoTapRecognizer {
                installedWindow?.removeGestureRecognizer(redoTapRecognizer)
            }
            undoTapRecognizer = nil
            redoTapRecognizer = nil
            installedWindow = nil
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let tapRecognizer = gestureRecognizer as? UITapGestureRecognizer else {
                return true
            }
            return EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                forTapTouchCount: tapRecognizer.numberOfTouchesRequired
            )
        }

        private func makeTapRecognizer(touchCount: Int, action: Selector) -> UITapGestureRecognizer {
            let recognizer = UITapGestureRecognizer(target: self, action: action)
            recognizer.numberOfTapsRequired = 1
            recognizer.numberOfTouchesRequired = touchCount
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            return recognizer
        }

        @objc private func handleUndoTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ),
                  EditorMultiFingerUndoRedoGesturePolicy.action(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ) == .undo else { return }
            onUndo()
        }

        @objc private func handleRedoTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ),
                  EditorMultiFingerUndoRedoGesturePolicy.action(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ) == .redo else { return }
            onRedo()
        }
    }
}
