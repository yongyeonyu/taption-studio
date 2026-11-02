import SwiftUI
import UIKit

protocol HapticFeedbackProviding {
    func triggerLightFeedback()
    func triggerMediumFeedback()
}

enum EditorHaptics {
    /// Shared prepared generators. Exposed so per-frame detent emitters can
    /// reuse the SAME prepared `UIImpactFeedbackGenerator` instances instead of
    /// constructing one per tick (a fresh generator has to warm the Taptic
    /// engine, which is the classic source of first-tick latency).
    static let sharedProvider: HapticFeedbackProviding = DefaultHapticFeedbackProvider()

    static func triggerLightFeedback() {
        sharedProvider.triggerLightFeedback()
    }

    static func triggerMediumFeedback() {
        sharedProvider.triggerMediumFeedback()
    }
}

class DefaultHapticFeedbackProvider: HapticFeedbackProviding {
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)

    // IMPORTANT!! These fire SYNCHRONOUSLY. The former `DispatchQueue.main.async`
    // hop cost a whole run-loop turn per tick, which a per-frame detent feels as
    // lag against the frame it is supposed to mark. It is safe to drop because
    // this target builds with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`: both
    // `HapticFeedbackProviding` and this type are main-actor isolated, so every
    // caller is already on the main actor and the hop could only ever have been
    // a delay, never a thread hand-off. `prepare()` still runs after each impact
    // so the Taptic engine stays warm for the next tick.
    func triggerLightFeedback() {
        lightGenerator.impactOccurred()
        lightGenerator.prepare()
    }

    func triggerMediumFeedback() {
        mediumGenerator.impactOccurred()
        mediumGenerator.prepare()
    }
}

class MockHapticFeedbackProvider: HapticFeedbackProviding {
    var lightFeedbackCount = 0
    var mediumFeedbackCount = 0

    func triggerLightFeedback() {
        lightFeedbackCount += 1
    }

    func triggerMediumFeedback() {
        mediumFeedbackCount += 1
    }
}

struct EditorMultiFingerUndoRedoGestureLayer: UIViewRepresentable {
    let onUndo: () -> Bool
    let onRedo: () -> Bool
    let canUndo: Bool
    let canRedo: Bool
    let isEnabled: Bool
    let hapticProvider: HapticFeedbackProviding
    let triggersActionHaptics: Bool

    init(
        onUndo: @escaping () -> Bool,
        onRedo: @escaping () -> Bool,
        canUndo: Bool,
        canRedo: Bool,
        isEnabled: Bool = true,
        hapticProvider: HapticFeedbackProviding = DefaultHapticFeedbackProvider(),
        triggersActionHaptics: Bool = true
    ) {
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.canUndo = canUndo
        self.canRedo = canRedo
        self.isEnabled = isEnabled
        self.hapticProvider = hapticProvider
        self.triggersActionHaptics = triggersActionHaptics
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onUndo: onUndo,
            onRedo: onRedo,
            canUndo: canUndo,
            canRedo: canRedo,
            isEnabled: isEnabled,
            hapticProvider: hapticProvider,
            triggersActionHaptics: triggersActionHaptics
        )
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        context.coordinator.update(
            onUndo: onUndo,
            onRedo: onRedo,
            canUndo: canUndo,
            canRedo: canRedo,
            isEnabled: isEnabled,
            hapticProvider: hapticProvider,
            triggersActionHaptics: triggersActionHaptics
        )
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
        private var onUndo: () -> Bool
        private var onRedo: () -> Bool
        private var canUndo: Bool
        private var canRedo: Bool
        private var isEnabled: Bool
        private var hapticProvider: HapticFeedbackProviding
        private var triggersActionHaptics: Bool
        private weak var installedWindow: UIWindow?
        private var undoTapRecognizer: UITapGestureRecognizer?
        private var redoTapRecognizer: UITapGestureRecognizer?

        init(
            onUndo: @escaping () -> Bool,
            onRedo: @escaping () -> Bool,
            canUndo: Bool,
            canRedo: Bool,
            isEnabled: Bool,
            hapticProvider: HapticFeedbackProviding,
            triggersActionHaptics: Bool
        ) {
            self.onUndo = onUndo
            self.onRedo = onRedo
            self.canUndo = canUndo
            self.canRedo = canRedo
            self.isEnabled = isEnabled
            self.hapticProvider = hapticProvider
            self.triggersActionHaptics = triggersActionHaptics
        }

        deinit {
            uninstall()
        }

        func update(
            onUndo: @escaping () -> Bool,
            onRedo: @escaping () -> Bool,
            canUndo: Bool,
            canRedo: Bool,
            isEnabled: Bool,
            hapticProvider: HapticFeedbackProviding,
            triggersActionHaptics: Bool
        ) {
            self.onUndo = onUndo
            self.onRedo = onRedo
            self.canUndo = canUndo
            self.canRedo = canRedo
            self.isEnabled = isEnabled
            self.hapticProvider = hapticProvider
            self.triggersActionHaptics = triggersActionHaptics
            undoTapRecognizer?.isEnabled = isEnabled
            redoTapRecognizer?.isEnabled = isEnabled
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
            undoRecognizer.isEnabled = isEnabled
            redoRecognizer.isEnabled = isEnabled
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

        /// These recognizers live on the `UIWindow`, so their reach is the whole
        /// display, and a multi-finger tap is precisely the shape of a resting palm:
        /// several simultaneous contacts that iOS reports as `.direct`, identical to
        /// deliberate fingers (there is no palm touch type to test for). Filtering
        /// per touch — rather than disabling the recognizers — is what lets the gate
        /// take effect the instant the policy arms mid-session, with nothing to
        /// invalidate. `shouldIgnore` is false while the policy is dormant, so every
        /// touch is admitted exactly as before.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            {
                guard isEnabled else { return false }
                // Review B5: these recognizers span the WINDOW — including the
                // still-gated editing canvases — and undo/redo mutate the
                // document. While the pencil is live a planted palm IS a
                // multi-finger tap, so fingers wait out the 2s arming window
                // here (unlike true navigation surfaces).
                PencilInputPolicy.noteTouches([touch])
                return !PencilInputPolicy.shouldIgnore(touch)
            }()
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard isEnabled else { return false }
            if let installedWindow,
               VideoSurfaceControlExclusionRegistry.contains(
                gestureRecognizer.location(in: installedWindow),
                in: installedWindow
               ) {
                return false
            }
            guard let tapRecognizer = gestureRecognizer as? UITapGestureRecognizer else {
                return true
            }
            let touchCount = tapRecognizer.numberOfTouchesRequired
            // Pinch suppression check must occur before triggering haptics or recognizing
            guard TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                forTapTouchCount: touchCount
            ) else {
                return false
            }
            // Early reject if stack is empty (vibration prevention)
            if touchCount == 2 {
                return canUndo
            } else if touchCount == 3 {
                return canRedo
            }
            return false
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
            guard isEnabled,
                  recognizer.state == .ended,
                  TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ),
                  TimelineTrackpadGesturePolicy.historyAction(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ) == .undo,
                  canUndo else { return }
            guard onUndo() else { return }
            guard triggersActionHaptics else { return }
            hapticProvider.triggerMediumFeedback()
        }

        @objc private func handleRedoTap(_ recognizer: UITapGestureRecognizer) {
            guard isEnabled,
                  recognizer.state == .ended,
                  TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ),
                  TimelineTrackpadGesturePolicy.historyAction(
                    forTapTouchCount: recognizer.numberOfTouchesRequired
                  ) == .redo,
                  canRedo else { return }
            guard onRedo() else { return }
            guard triggersActionHaptics else { return }
            hapticProvider.triggerMediumFeedback()
        }
    }
}
