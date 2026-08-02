import Foundation

/// How the editor came to believe a hardware keyboard is attached.
///
/// B-4 (clock-less blocker): `isHardwareKeyboardConnected` used to latch on a
/// bare `.taptionHardwareKeyboardActivity` notification — Return, Escape, undo
/// and redo all publish one, including when they originate from the SOFTWARE
/// keyboard's own key commands. The only clearer was `GCKeyboardDidDisconnect`,
/// which never fires when no hardware keyboard was ever connected. A latched
/// flag makes the editor install the hardware-keyboard input view, so focus and
/// the caret look correct while the software keyboard never appears.
///
/// The fix keeps the flag but distinguishes evidence:
/// * `.notificationActivity` — a presumption only. It expires on a clock.
///
/// `GCKeyboard.coalesced` is intentionally not evidence in this policy. The
/// GameController registry can include a pointer-only accessory, so treating
/// it as an external typing keyboard suppresses the iPad software keyboard.
enum HardwareKeyboardPresumptionSource: String {
    case none
    case notificationActivity = "notification_activity"
}

enum HardwareKeyboardPresumptionPolicy {
    /// Upper bound on a notification-only presumption. Every hardware key press
    /// republishes activity and refreshes the stamp, so a real hardware session
    /// never expires mid-use; a stray software-keyboard Return cannot outlive
    /// this window.
    static let notificationPresumptionLifetime: TimeInterval = 3.0

    /// A keyboard action can originate from an external key command or from a
    /// software-keyboard bridge, so it remains a clocked presumption. A
    /// connection candidate never reaches this function.
    static func presumptionSource() -> HardwareKeyboardPresumptionSource {
        .notificationActivity
    }

    /// Whether a latched hardware-keyboard belief must be retired.
    ///
    /// Every routing presumption expires. A real external keyboard refreshes
    /// this stamp with every keyboard command; a mouse-only GameController
    /// registration cannot keep the software keyboard suppressed.
    static func shouldRetireHardwareKeyboardPresumption(
        isHardwareKeyboardConnected: Bool,
        presumptionSource: HardwareKeyboardPresumptionSource,
        presumptionAge: TimeInterval,
        lifetime: TimeInterval = notificationPresumptionLifetime
    ) -> Bool {
        guard isHardwareKeyboardConnected,
              presumptionSource == .notificationActivity else {
            return false
        }
        return presumptionAge > lifetime
    }

    /// A GameController connection is not typing evidence.  In particular,
    /// pointer-only accessories can arrive after an earlier notification-only
    /// keyboard presumption and leave the old responder configured with an
    /// empty `inputView`.  Retire that presumption immediately so the next
    /// editing entry asks UIKit for its normal software keyboard again.
    ///
    /// There is intentionally no "confirmed" source today: all production
    /// keyboard activity is clocked notification evidence, so none of it may
    /// survive a non-typing input-device connection indefinitely.
    static func shouldRetireHardwareKeyboardPresumptionForInputDeviceConnection(
        isHardwareKeyboardConnected: Bool,
        presumptionSource: HardwareKeyboardPresumptionSource
    ) -> Bool {
        isHardwareKeyboardConnected
            && presumptionSource == .notificationActivity
    }
}
