import SwiftUI
import UIKit

/// Cancels non-Pencil touches inside an editing surface while the Pencil is
/// live, so a resting palm cannot drive an edit.
///
/// This exists because **SwiftUI gestures cannot filter by touch type**. The
/// editor has ~40 `DragGesture` sites (timeline clip move/trim, segment
/// boundaries, diamond handles, ruler cut boundaries), 13 of them
/// `minimumDistance: 0` — they fire on contact with no movement threshold, so a
/// palm landing *is* an edit. There is no SwiftUI-native fix and no per-site
/// modifier that helps. Cancelling the touch out from under them in UIKit is
/// the one lever that reaches all of them at once, so this is the cheap fix
/// rather than migrating 40 call sites to `UIViewRepresentable`.
///
/// Deliberately scoped to the view it is installed under, not the window: chrome
/// must keep taking finger taps (see `PencilInputPolicy`).
final class PalmRejectionSwallowGestureRecognizer: UIGestureRecognizer {
    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        // Recognizing is the whole point: it makes UIKit deliver touchesCancelled
        // to the SwiftUI gestures underneath, which is what stops the edit.
        cancelsTouchesInView = true
        // Never hold a touch back waiting on us — the Pencil path must not pay
        // latency for the palm path's benefit.
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        PencilInputPolicy.noteTouches(touches)

        // Untrack the Pencil before we can possibly recognize, or
        // cancelsTouchesInView would cancel the very touch we exist to protect.
        for touch in touches where touch.type == .pencil {
            ignore(touch, for: event)
        }

        guard PencilInputPolicy.isActive else {
            state = .failed
            return
        }
        guard touches.contains(where: { $0.type != .pencil }) else {
            state = .failed
            return
        }
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .began || state == .changed else { return }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .began || state == .changed else { return }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .cancelled
    }

    override func reset() {
        super.reset()
        state = .possible
    }
}

/// Arms `PencilInputPolicy` from Pencil hover, before the tip lands.
///
/// Without this the feature is a stroke late. The palm touches down *before* the
/// Pencil tip on every natural writing posture, so arming on the first Pencil
/// touch means the opening palm contact has already been handled as an edit.
/// Hover (M2 iPad Pro and later) arms us while the Pencil is still in the air.
/// `allowedTouchTypes` keeps trackpad-pointer hover from arming it.
final class PencilProximityArmingGestureRecognizer: UIHoverGestureRecognizer {
    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
    }
}

/// Installs both layers on the nearest enclosing UIView, so placement in the
/// SwiftUI tree decides the scope. Put it in an editing surface's `.background`;
/// never at the app root, or finger taps on chrome die with the palm.
struct PalmRejectionSurface: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = InstallerView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var host: UIView?
        private var swallow: PalmRejectionSwallowGestureRecognizer?
        private var proximity: PencilProximityArmingGestureRecognizer?

        func install(on host: UIView?) {
            guard let host, self.host !== host else { return }
            uninstall()

            let swallow = PalmRejectionSwallowGestureRecognizer(target: self, action: #selector(handleSwallow))
            swallow.delegate = self
            host.addGestureRecognizer(swallow)

            let proximity = PencilProximityArmingGestureRecognizer(target: self, action: #selector(handleProximity))
            proximity.delegate = self
            host.addGestureRecognizer(proximity)

            self.host = host
            self.swallow = swallow
            self.proximity = proximity
        }

        func uninstall() {
            if let swallow { swallow.view?.removeGestureRecognizer(swallow) }
            if let proximity { proximity.view?.removeGestureRecognizer(proximity) }
            swallow = nil
            proximity = nil
            host = nil
        }

        @objc private func handleSwallow(_ recognizer: UIGestureRecognizer) {}

        @objc private func handleProximity(_ recognizer: UIHoverGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed:
                PencilInputPolicy.notePencilProximity()
            default:
                break
            }
        }

        // Recognize alongside the SwiftUI gestures rather than arbitrating with
        // them: we are not competing for the gesture, we are cancelling it.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    private final class InstallerView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else {
                coordinator?.uninstall()
                return
            }
            coordinator?.install(on: superview ?? self)
        }
    }
}

extension View {
    /// Marks an editing surface as palm-rejecting while the Pencil is live.
    /// Chrome must not use this.
    func palmRejectingEditorSurface() -> some View {
        background(PalmRejectionSurface().allowsHitTesting(false))
    }
}
