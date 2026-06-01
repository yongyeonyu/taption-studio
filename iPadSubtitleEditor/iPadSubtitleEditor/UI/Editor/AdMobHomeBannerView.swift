import SwiftUI
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

struct HomeBannerAdSurfaceView: View {
    let presentation: HomeBannerAdPresentation

    var body: some View {
        if presentation.provider == .admob {
            LiveHomeBannerAdView(
                adUnitID: presentation.adUnitID,
                accessibilityValue: presentation.accessibilityValue
            )
        } else {
            HomeBannerAdPlaceholderView(presentation: presentation)
        }
    }
}

#if canImport(GoogleMobileAds)
private struct LiveHomeBannerAdView: View {
    let adUnitID: String
    let accessibilityValue: String

    @ObservedObject private var consentManager = AdMobConsentManager.shared

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 320)

            LiveAdaptiveBannerContainerView(
                adUnitID: adUnitID,
                width: width,
                canRequestAds: consentManager.canRequestAds,
                accessibilityValue: accessibilityValue
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct LiveAdaptiveBannerContainerView: UIViewRepresentable {
    typealias UIViewType = BannerView

    let adUnitID: String
    let width: CGFloat
    let canRequestAds: Bool
    let accessibilityValue: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: largeAnchoredAdaptiveBanner(width: width))
        banner.adUnitID = adUnitID
        banner.accessibilityIdentifier = "panel.ad.banner"
        banner.accessibilityValue = accessibilityValue
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        let adSize = largeAnchoredAdaptiveBanner(width: width)
        banner.adSize = adSize
        banner.adUnitID = adUnitID
        banner.accessibilityValue = accessibilityValue
        banner.rootViewController = banner.nearestViewController ?? UIApplication.adPresentationRootViewController

        guard canRequestAds else { return }
        guard banner.rootViewController != nil else { return }

        let roundedWidth = Int(adSize.size.width.rounded())
        let roundedHeight = Int(adSize.size.height.rounded())
        guard context.coordinator.loadedAdUnitID != adUnitID
            || context.coordinator.loadedWidth != roundedWidth
            || context.coordinator.loadedHeight != roundedHeight else {
            return
        }

        context.coordinator.loadedAdUnitID = adUnitID
        context.coordinator.loadedWidth = roundedWidth
        context.coordinator.loadedHeight = roundedHeight
        banner.load(Request())
    }

    final class Coordinator {
        var loadedAdUnitID = ""
        var loadedWidth = 0
        var loadedHeight = 0
    }
}

private extension UIView {
    var nearestViewController: UIViewController? {
        sequence(first: next, next: { $0?.next }).first { responder in
            responder is UIViewController
        } as? UIViewController
    }
}

private extension UIApplication {
    static var adPresentationRootViewController: UIViewController? {
        let rootController = shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .rootViewController
        return topViewController(from: rootController)
    }

    private static func topViewController(from controller: UIViewController?) -> UIViewController? {
        if let navigationController = controller as? UINavigationController {
            return topViewController(from: navigationController.visibleViewController)
        }
        if let tabController = controller as? UITabBarController {
            return topViewController(from: tabController.selectedViewController)
        }
        if let presentedController = controller?.presentedViewController {
            return topViewController(from: presentedController)
        }
        return controller
    }
}
#endif
