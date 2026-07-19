import Testing
import UIKit
@testable import Taption

/// Host/integration regression coverage for the external-keyboard route
/// restore: the responder's dispatch table is already unit-tested, but the
/// regressed link is *runtime first-responder acquisition* — the responder can
/// be mounted as an invisible overlay yet never actually become first responder,
/// in which case `pressesBegan` never fires and every external-keyboard route
/// silently produces zero logs (empty route matrix on device).
///
/// These tests attach the responder to a real key window and assert the actual
/// UIKit responder-chain transitions (`becomeFirstResponder`/`resignFirstResponder`),
/// not just the pure `focusDecision` state machine, so a regression that leaves
/// the overlay mounted-but-not-focused is caught locally instead of only on
/// device.
@MainActor
struct GlobalKeyboardShortcutResponderFocusAcquisitionTests {

    /// The overlay contract: the responder must be willing to become first
    /// responder, otherwise `becomeFirstResponder()` is a silent no-op and no
    /// external-keyboard route ever fires.
    @Test func responderOptsIntoFirstResponder() {
        let responder = GlobalKeyboardShortcutResponder()
        #expect(responder.canBecomeFirstResponder == true)
    }

    /// Attaching the responder to a key window must actually acquire first
    /// responder when not editing (drives `didMoveToWindow` ->
    /// `attemptBecomeFirstResponder`). This is the exact link whose regression
    /// yields an empty external-keyboard route matrix on device.
    @Test func attachingToKeyWindowAcquiresFirstResponder() {
        let window = makeKeyWindow()
        defer { teardown(window) }
        let responder = GlobalKeyboardShortcutResponder()

        window.addSubview(responder)

        #expect(responder.isFirstResponder == true)
    }

    /// A SwiftUI edit-layout rebuild mounts a fresh shortcut overlay after the
    /// pencil has already selected the subtitle editing scene. That overlay
    /// must not steal first responder before the subtitle UITextView attaches,
    /// otherwise the software keyboard waits for a later trackpad interaction.
    @Test func attachingWhileTextEditingDoesNotAcquireFirstResponder() {
        let window = makeKeyWindow()
        defer { teardown(window) }
        let responder = GlobalKeyboardShortcutResponder()
        responder.isEditingText = true

        window.addSubview(responder)

        #expect(responder.isFirstResponder == false)
    }

    /// Entering text editing must hand first responder away (so the software
    /// text view / retention field owns input), and leaving editing must
    /// re-acquire it. Exercised through the representable focus policy that
    /// `updateUIView` drives on every SwiftUI update.
    @Test func focusPolicyResignsWhileEditingAndReacquiresAfter() {
        let window = makeKeyWindow()
        defer { teardown(window) }
        let responder = GlobalKeyboardShortcutResponder()
        window.addSubview(responder)
        #expect(responder.isFirstResponder == true)

        responder.isEditingText = true
        responder.applyRepresentableFocusPolicy()
        #expect(responder.isFirstResponder == false)

        responder.isEditingText = false
        responder.applyRepresentableFocusPolicy()
        #expect(responder.isFirstResponder == true)
    }

    /// With no window the focus policy must stay a safe no-op (the "no_window"
    /// skip), never becoming first responder off-screen and never crashing.
    @Test func focusPolicyIsNoOpWithoutWindow() {
        let responder = GlobalKeyboardShortcutResponder()

        responder.applyRepresentableFocusPolicy()

        #expect(responder.isFirstResponder == false)
    }

    /// Detaching from the window must drop first responder and stop any active
    /// repeat, so a backgrounded/removed overlay does not keep swallowing keys.
    @Test func detachingFromWindowReleasesFirstResponder() {
        let window = makeKeyWindow()
        defer { teardown(window) }
        let responder = GlobalKeyboardShortcutResponder()
        window.addSubview(responder)
        #expect(responder.isFirstResponder == true)

        responder.removeFromSuperview()

        #expect(responder.isFirstResponder == false)
    }

    // MARK: - Helpers

    private func makeKeyWindow() -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        return window
    }

    private func teardown(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }
}
