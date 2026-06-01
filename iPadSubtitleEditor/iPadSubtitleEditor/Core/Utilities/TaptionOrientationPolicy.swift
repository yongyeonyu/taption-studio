import UIKit

enum TaptionOrientationPolicy {
    static let iPhoneMask: UIInterfaceOrientationMask = .portrait
    static let iPadMask: UIInterfaceOrientationMask = [.landscapeLeft, .landscapeRight]

    static func supportedMask(for idiom: UIUserInterfaceIdiom) -> UIInterfaceOrientationMask {
        switch idiom {
        case .pad:
            return iPadMask
        default:
            return iPhoneMask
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
