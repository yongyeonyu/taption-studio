import UIKit

enum TaptionOrientationPolicy {
    static let releaseMask: UIInterfaceOrientationMask = [.landscapeLeft, .landscapeRight]

    static func supportedMask(for idiom: UIUserInterfaceIdiom) -> UIInterfaceOrientationMask {
        switch idiom {
        case .pad:
            return releaseMask
        default:
            // Keep every fallback aligned with the current public-release contract:
            // this app is iPad-only and landscape-only for now.
            return releaseMask
        }
    }
}

final class TaptionAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        TaptionOrientationPolicy.supportedMask(for: UIDevice.current.userInterfaceIdiom)
    }
}
