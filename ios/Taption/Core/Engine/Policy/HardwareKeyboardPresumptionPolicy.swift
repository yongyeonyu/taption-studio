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
/// * `.hardwareDevicePresent` — corroborated by `GCKeyboard.coalesced`. Never
///   expires; a real keyboard stays a real keyboard between key presses.
/// * `.notificationActivity` — a presumption only. It expires on a clock, and
///   expiry is only honoured while no hardware device is actually present.
enum HardwareKeyboardPresumptionSource: String {
    case none
    case hardwareDevicePresent = "gc_hardware_device"
    case notificationActivity = "notification_activity"
}

enum HardwareKeyboardPresumptionPolicy {
    /// Upper bound on a notification-only presumption. Every hardware key press
    /// republishes activity and refreshes the stamp, so a real hardware session
    /// never expires mid-use; a stray software-keyboard Return cannot outlive
    /// this window.
    static let notificationPresumptionLifetime: TimeInterval = 3.0

    /// Evidence class for one activity notification.
    static func presumptionSource(
        coalescedHardwareKeyboardPresent: Bool
    ) -> HardwareKeyboardPresumptionSource {
        coalescedHardwareKeyboardPresent ? .hardwareDevicePresent : .notificationActivity
    }

    /// Whether a latched hardware-keyboard belief must be retired.
    ///
    /// Only a notification-only presumption can expire, and only while no
    /// hardware device is present — so a connected keyboard is never demoted.
    static func shouldRetireHardwareKeyboardPresumption(
        isHardwareKeyboardConnected: Bool,
        presumptionSource: HardwareKeyboardPresumptionSource,
        presumptionAge: TimeInterval,
        coalescedHardwareKeyboardPresent: Bool,
        lifetime: TimeInterval = notificationPresumptionLifetime
    ) -> Bool {
        guard isHardwareKeyboardConnected,
              presumptionSource == .notificationActivity,
              !coalescedHardwareKeyboardPresent else {
            return false
        }
        return presumptionAge > lifetime
    }
}
