import GameController
import UIKit

nonisolated enum TaptionOrientationPolicy {
    static let releaseSoftwareKeyboardMask: UIInterfaceOrientationMask = [.landscapeLeft, .landscapeRight, .portrait]
    static let releaseHardwareKeyboardMask: UIInterfaceOrientationMask = releaseSoftwareKeyboardMask
    static let iPadReleaseMask: UIInterfaceOrientationMask = .all

    static func supportedMask(
        for idiom: UIUserInterfaceIdiom,
        hasHardwareKeyboard: Bool = GCKeyboard.coalesced != nil,
        forcesSoftwareKeyboardOrientation: Bool = forceSoftwareKeyboardOrientationForAutomation
    ) -> UIInterfaceOrientationMask {
        // Hardware keyboards add input/navigation only. Connecting or removing
        // one must not rotate the app or select a different UI layout.
        _ = hasHardwareKeyboard
        _ = forcesSoftwareKeyboardOrientation
        return idiom == .pad ? iPadReleaseMask : releaseSoftwareKeyboardMask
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
