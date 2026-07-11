import GameController
import UIKit

nonisolated enum TaptionOrientationPolicy {
    static let releaseSoftwareKeyboardMask: UIInterfaceOrientationMask = [.landscapeLeft, .landscapeRight, .portrait]
    static let releaseHardwareKeyboardMask: UIInterfaceOrientationMask = [.landscapeLeft, .landscapeRight]

    static func supportedMask(
        for idiom: UIUserInterfaceIdiom,
        hasHardwareKeyboard: Bool = GCKeyboard.coalesced != nil,
        forcesSoftwareKeyboardOrientation: Bool = forceSoftwareKeyboardOrientationForAutomation
    ) -> UIInterfaceOrientationMask {
        if forcesSoftwareKeyboardOrientation {
            return releaseSoftwareKeyboardMask
        }

        switch idiom {
        case .pad:
            return hasHardwareKeyboard ? releaseHardwareKeyboardMask : releaseSoftwareKeyboardMask
        case .phone:
            // Explicit iPhone contract (Debug/internal builds today; the public
            // Release device family stays iPad-only until the owner lifts the
            // iPhone HOLD). Same masks as iPad: portrait + landscape with the
            // software keyboard, landscape-only with a hardware keyboard.
            return hasHardwareKeyboard ? releaseHardwareKeyboardMask : releaseSoftwareKeyboardMask
        default:
            // Any other idiom keeps the same fallback contract:
            // hardware keyboards stay landscape-only.
            return hasHardwareKeyboard ? releaseHardwareKeyboardMask : releaseSoftwareKeyboardMask
        }
    }

    private static var forceSoftwareKeyboardOrientationForAutomation: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["AISS_FORCE_SOFTWARE_KEYBOARD_ORIENTATION"] == "1"
        #else
        false
        #endif
    }
}

final class TaptionAppDelegate: NSObject, UIApplicationDelegate {
    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleHardwareKeyboardConnectionChanged),
            name: NSNotification.Name.GCKeyboardDidConnect,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleHardwareKeyboardConnectionChanged),
            name: NSNotification.Name.GCKeyboardDidDisconnect,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        TaptionOrientationPolicy.supportedMask(for: UIDevice.current.userInterfaceIdiom)
    }

    @objc private func handleHardwareKeyboardConnectionChanged() {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .forEach { window in
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
    }
}
