import SwiftUI
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

nonisolated enum HomeBannerAdStandardSize: Equatable, Sendable {
    case leaderboard
    case fullBanner
    case banner

    var cgSize: CGSize {
        switch self {
        case .leaderboard:
            return CGSize(width: 728, height: 90)
        case .fullBanner:
            return CGSize(width: 468, height: 60)
        case .banner:
            return CGSize(width: 320, height: 50)
        }
    }
}

nonisolated enum HomeBannerAdSizing {
    static func standardSize(for availableSize: CGSize) -> HomeBannerAdStandardSize {
        let availableWidth = availableSize.width.rounded(.down)
        let availableHeight = availableSize.height.rounded(.down)
        if availableWidth >= 1456, availableHeight >= 180 {
            return .leaderboard
        }
        if availableWidth >= 468, availableHeight >= 60 {
            return .fullBanner
        }
        return .banner
    }
}

struct HomeBannerAdSurfaceView: View {
    let presentation: HomeBannerAdPresentation
    @ObservedObject private var consentManager = AdMobConsentManager.shared
    @State private var usesInternalSampleFallback = false

    private var effectiveAdUnitID: String {
        usesInternalSampleFallback
            ? AdMobRuntimeConfiguration.sampleAdaptiveBannerAdUnitID
            : presentation.adUnitID
    }

    var body: some View {
        ZStack {
            HomeBannerAdPlaceholderView(presentation: presentation)
                .accessibilityHidden(true)

            #if canImport(GoogleMobileAds)
            if presentation.provider == .admob && consentManager.canRequestAds {
                LiveHomeBannerAdView(
                    adUnitID: effectiveAdUnitID,
                    accessibilityValue: presentation.accessibilityValue,
                    allowsInternalSampleFallback: AppEnvironment.current.supportsInternalBuildControls && !usesInternalSampleFallback,
                    onInternalSampleFallbackRequested: {
                        guard !usesInternalSampleFallback else { return }
                        usesInternalSampleFallback = true
                        AutomationLogger.shared.log(
                            "admob_home_banner_internal_sample_fallback_requested",
                            fields: [
                                "placement": .string(MonetizationAdPlacement.homeBanner.rawValue),
                                "provider": .string(AdMobAdapterProvider.admob.rawValue),
                                "live_ad_unit_id": .string(presentation.adUnitID),
                                "sample_ad_unit_id": .string(AdMobRuntimeConfiguration.sampleAdaptiveBannerAdUnitID),
                                "status": .string("fallback_requested")
                            ]
                        )
                    }
                )
            }
            #endif
        }
        .onChange(of: presentation.adUnitID) { _, _ in
            usesInternalSampleFallback = false
        }
    }
}

enum HomeBannerAdFallbackPolicy {
    nonisolated static func shouldUseInternalSampleAd(
        for error: NSError,
        allowsInternalSampleFallback: Bool,
        isUsingSampleAdUnit: Bool
    ) -> Bool {
        guard allowsInternalSampleFallback, !isUsingSampleAdUnit else {
            return false
        }

        return error.domain == "com.google.admob" && error.code == 1
    }
}

#if canImport(GoogleMobileAds)
private struct LiveHomeBannerAdView: View {
    let adUnitID: String
    let accessibilityValue: String
    let allowsInternalSampleFallback: Bool
    let onInternalSampleFallbackRequested: () -> Void

    @ObservedObject private var consentManager = AdMobConsentManager.shared

    var body: some View {
        GeometryReader { proxy in
            let standardSize = HomeBannerAdSizing.standardSize(for: proxy.size)
            let cgSize = standardSize.cgSize

            LiveAdaptiveBannerContainerView(
                adUnitID: adUnitID,
                standardSize: standardSize,
                canRequestAds: consentManager.canRequestAds,
                accessibilityValue: accessibilityValue,
                allowsInternalSampleFallback: allowsInternalSampleFallback,
                onInternalSampleFallbackRequested: onInternalSampleFallbackRequested
            )
            .frame(width: cgSize.width, height: cgSize.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

private struct LiveAdaptiveBannerContainerView: UIViewRepresentable {
    typealias UIViewType = RetryableBannerView

    let adUnitID: String
    let standardSize: HomeBannerAdStandardSize
    let canRequestAds: Bool
    let accessibilityValue: String
    let allowsInternalSampleFallback: Bool
    let onInternalSampleFallbackRequested: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onInternalSampleFallbackRequested: onInternalSampleFallbackRequested)
    }

    func makeUIView(context: Context) -> RetryableBannerView {
        let banner = RetryableBannerView(adSize: adSize)
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator
        banner.accessibilityIdentifier = "panel.ad.banner"
        banner.accessibilityValue = accessibilityValue
        banner.onWindowAttachment = { [weak coordinator = context.coordinator] attachedBanner in
            coordinator?.retryLoadIfPossible(for: attachedBanner)
        }
        return banner
    }

    func updateUIView(_ banner: RetryableBannerView, context: Context) {
        let requestedAdSize = adSize
        let roundedWidth = Int(requestedAdSize.size.width.rounded())
        let roundedHeight = Int(requestedAdSize.size.height.rounded())
        context.coordinator.updateContext(
            adUnitID: adUnitID,
            requestedAdSize: requestedAdSize,
            canRequestAds: canRequestAds,
            accessibilityValue: accessibilityValue,
            width: roundedWidth,
            height: roundedHeight,
            slotWidth: Int(standardSize.cgSize.width.rounded()),
            slotHeight: Int(standardSize.cgSize.height.rounded()),
            allowsInternalSampleFallback: allowsInternalSampleFallback,
            isUsingSampleAdUnit: adUnitID == AdMobRuntimeConfiguration.sampleAdaptiveBannerAdUnitID
        )
        context.coordinator.loadIfPossible(banner)
    }

    private var adSize: AdSize {
        switch standardSize {
        case .leaderboard:
            return AdSizeLeaderboard
        case .fullBanner:
            return AdSizeFullBanner
        case .banner:
            return AdSizeBanner
        }
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        var loadedAdUnitID = ""
        var loadedWidth = 0
        var loadedHeight = 0

        private var currentAdUnitID = ""
        private var currentRequestedAdSize = AdSizeBanner
        private var currentCanRequestAds = false
        private var currentAccessibilityValue = ""
        private var currentWidth = 0
        private var currentHeight = 0
        private var currentSlotWidth = 0
        private var currentSlotHeight = 0
        private var lastBlockedSignature = ""
        private var allowsInternalSampleFallback = false
        private var isUsingSampleAdUnit = false
        private var rootViewControllerRetryWorkItem: DispatchWorkItem?
        private var rootViewControllerRetryAttempt = 0
        private let onInternalSampleFallbackRequested: () -> Void

        init(onInternalSampleFallbackRequested: @escaping () -> Void) {
            self.onInternalSampleFallbackRequested = onInternalSampleFallbackRequested
        }

        deinit {
            cancelRootViewControllerRetry()
        }

        func updateContext(
            adUnitID: String,
            requestedAdSize: AdSize,
            canRequestAds: Bool,
            accessibilityValue: String,
            width: Int,
            height: Int,
            slotWidth: Int,
            slotHeight: Int,
            allowsInternalSampleFallback: Bool,
            isUsingSampleAdUnit: Bool
        ) {
            if currentAdUnitID != adUnitID || currentWidth != width || currentHeight != height {
                cancelRootViewControllerRetry()
                rootViewControllerRetryAttempt = 0
            }
            currentAdUnitID = adUnitID
            currentRequestedAdSize = requestedAdSize
            currentCanRequestAds = canRequestAds
            currentAccessibilityValue = accessibilityValue
            currentWidth = width
            currentHeight = height
            currentSlotWidth = slotWidth
            currentSlotHeight = slotHeight
            self.allowsInternalSampleFallback = allowsInternalSampleFallback
            self.isUsingSampleAdUnit = isUsingSampleAdUnit
        }

        func loadIfPossible(_ banner: BannerView) {
            banner.adSize = currentRequestedAdSize
            banner.adUnitID = currentAdUnitID
            banner.delegate = self
            banner.accessibilityValue = currentAccessibilityValue
            banner.rootViewController = banner.nearestViewController ?? UIApplication.adPresentationRootViewController

            guard currentCanRequestAds else {
                cancelRootViewControllerRetry()
                logBlocked(reason: "consent_not_ready")
                return
            }
            guard banner.rootViewController != nil else {
                logBlocked(reason: "root_view_controller_missing")
                scheduleRootViewControllerRetryIfNeeded(for: banner)
                return
            }

            cancelRootViewControllerRetry()
            rootViewControllerRetryAttempt = 0

            guard loadedAdUnitID != currentAdUnitID
                || loadedWidth != currentWidth
                || loadedHeight != currentHeight else {
                return
            }

            loadedAdUnitID = currentAdUnitID
            loadedWidth = currentWidth
            loadedHeight = currentHeight
            logRequest()
            banner.load(Request())
        }

        func retryLoadIfPossible(for banner: BannerView) {
            DispatchQueue.main.async { [weak self, weak banner] in
                guard let self, let banner else { return }
                self.loadIfPossible(banner)
            }
        }

        func logBlocked(reason: String) {
            let signature = "\(reason)|\(currentAdUnitID)|\(currentWidth)x\(currentHeight)"
            guard signature != lastBlockedSignature else { return }
            lastBlockedSignature = signature
            AutomationLogger.shared.log(
                "admob_home_banner_blocked",
                fields: baseFields(status: "blocked").merging(
                    ["reason": .string(reason)],
                    uniquingKeysWith: { _, new in new }
                )
            )
        }

        func logRequest() {
            lastBlockedSignature = ""
            AutomationLogger.shared.log(
                "admob_home_banner_request",
                fields: baseFields(status: "requested")
            )
        }

        private func scheduleRootViewControllerRetryIfNeeded(for banner: BannerView) {
            guard rootViewControllerRetryWorkItem == nil, rootViewControllerRetryAttempt < 4 else { return }

            rootViewControllerRetryAttempt += 1
            let delay = 0.05 * Double(rootViewControllerRetryAttempt)
            let workItem = DispatchWorkItem { [weak self, weak banner] in
                guard let self, let banner else { return }
                self.rootViewControllerRetryWorkItem = nil
                self.loadIfPossible(banner)
            }
            rootViewControllerRetryWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }

        private func cancelRootViewControllerRetry() {
            rootViewControllerRetryWorkItem?.cancel()
            rootViewControllerRetryWorkItem = nil
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            updateContextFromBannerIfNeeded(bannerView)
            AutomationLogger.shared.log(
                "admob_home_banner_loaded",
                fields: baseFields(status: "loaded")
            )
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            updateContextFromBannerIfNeeded(bannerView)
            let nsError = error as NSError
            AutomationLogger.shared.log(
                "admob_home_banner_failed",
                fields: baseFields(status: "failed").merging(
                    [
                        "error_domain": .string(nsError.domain),
                        "error_code": .int(nsError.code),
                        "message": .string(nsError.localizedDescription)
                    ],
                    uniquingKeysWith: { _, new in new }
                )
            )
            if HomeBannerAdFallbackPolicy.shouldUseInternalSampleAd(
                for: nsError,
                allowsInternalSampleFallback: allowsInternalSampleFallback,
                isUsingSampleAdUnit: isUsingSampleAdUnit
            ) {
                DispatchQueue.main.async { [self] in
                    self.onInternalSampleFallbackRequested()
                }
            }
        }

        func bannerViewDidRecordImpression(_ bannerView: BannerView) {
            updateContextFromBannerIfNeeded(bannerView)
            AutomationLogger.shared.log(
                "admob_home_banner_impression",
                fields: baseFields(status: "impression")
            )
        }

        private func updateContextFromBannerIfNeeded(_ bannerView: BannerView) {
            currentAdUnitID = bannerView.adUnitID ?? currentAdUnitID
            let size = bannerView.adSize.size
            currentWidth = Int(size.width.rounded())
            currentHeight = Int(size.height.rounded())
        }

        private func baseFields(status: String) -> [String: AutomationLogValue] {
            [
                "placement": .string(MonetizationAdPlacement.homeBanner.rawValue),
                "provider": .string(AdMobAdapterProvider.admob.rawValue),
                "format": .string(MonetizationAdFormat.banner.rawValue),
                "status": .string(status),
                "ad_unit_id": .string(currentAdUnitID),
                "ad_width": .int(currentWidth),
                "ad_height": .int(currentHeight),
                "ad_slot_width": .int(currentSlotWidth),
                "ad_slot_height": .int(currentSlotHeight)
            ]
        }
    }
}

private final class RetryableBannerView: BannerView {
    var onWindowAttachment: ((RetryableBannerView) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        onWindowAttachment?(self)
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
