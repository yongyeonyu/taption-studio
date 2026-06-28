import Combine
import Foundation
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif
#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class AdMobConsentManager: ObservableObject {
    static let shared = AdMobConsentManager()

    @Published private(set) var canRequestAds = false
    @Published private(set) var isPrivacyOptionsRequired = false
    @Published private(set) var lastErrorDescription: String?

    private var didRequestConsentInfo = false
    private var didStartMobileAds = false

    private init() {}

    func refreshConsentStatusIfNeeded(
        allowsConsentSurfaces: Bool = FirstPublicReleasePolicy.allowsAdConsentSurfaces()
    ) {
        guard allowsConsentSurfaces else {
            canRequestAds = false
            isPrivacyOptionsRequired = false
            lastErrorDescription = nil
            return
        }
        guard !didRequestConsentInfo else { return }
        didRequestConsentInfo = true
        refreshConsentStatus(allowsConsentSurfaces: allowsConsentSurfaces)
    }

    func refreshConsentStatus(
        allowsConsentSurfaces: Bool = FirstPublicReleasePolicy.allowsAdConsentSurfaces()
    ) {
        guard allowsConsentSurfaces else {
            canRequestAds = false
            isPrivacyOptionsRequired = false
            lastErrorDescription = nil
            return
        }
        #if canImport(UserMessagingPlatform) && canImport(GoogleMobileAds)
        lastErrorDescription = nil

        let parameters = RequestParameters()
        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error {
                    self.lastErrorDescription = error.localizedDescription
                    self.canRequestAds = true
                    self.isPrivacyOptionsRequired = false
                    self.startMobileAdsIfAllowed()
                    return
                }

                self.updatePublishedState()
                self.startMobileAdsIfAllowed()

                do {
                    #if canImport(UIKit)
                    if let rootVC = Self.topViewController() {
                        try await ConsentForm.loadAndPresentIfRequired(from: rootVC)
                    } else {
                        try await ConsentForm.loadAndPresentIfRequired(from: nil)
                    }
                    #else
                    try await ConsentForm.loadAndPresentIfRequired(from: nil)
                    #endif
                } catch {
                    self.lastErrorDescription = error.localizedDescription
                }
                self.updatePublishedState()
                self.startMobileAdsIfAllowed()
            }
        }
        #else
        canRequestAds = true
        isPrivacyOptionsRequired = false
        #endif
    }

    @MainActor
    func waitForMobileAdsStartup(
        timeoutSeconds: TimeInterval = 2.5,
        allowsConsentSurfaces: Bool = FirstPublicReleasePolicy.allowsAdConsentSurfaces()
    ) async -> Bool {
        guard allowsConsentSurfaces else {
            canRequestAds = false
            isPrivacyOptionsRequired = false
            lastErrorDescription = nil
            return false
        }
        #if canImport(GoogleMobileAds)
        refreshConsentStatusIfNeeded(allowsConsentSurfaces: allowsConsentSurfaces)
        let deadline = Date().addingTimeInterval(max(0, timeoutSeconds))
        let pollIntervalNanos: UInt64 = 100_000_000

        while Date() < deadline {
            if didStartMobileAds {
                return true
            }

            if canRequestAds {
                startMobileAdsIfAllowed()
                if didStartMobileAds {
                    return true
                }
            }

            do {
                try await Task.sleep(nanoseconds: pollIntervalNanos)
            } catch {
                break
            }
        }

        startMobileAdsIfAllowed()
        return didStartMobileAds
        #else
        return true
        #endif
    }

    func presentPrivacyOptionsForm(
        allowsConsentSurfaces: Bool = FirstPublicReleasePolicy.allowsAdConsentSurfaces()
    ) {
        guard allowsConsentSurfaces else {
            canRequestAds = false
            isPrivacyOptionsRequired = false
            lastErrorDescription = nil
            return
        }
        #if canImport(UserMessagingPlatform)
        guard isPrivacyOptionsRequired else { return }
        lastErrorDescription = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                #if canImport(UIKit)
                if let rootVC = Self.topViewController() {
                    try await ConsentForm.presentPrivacyOptionsForm(from: rootVC)
                } else {
                    try await ConsentForm.presentPrivacyOptionsForm(from: nil)
                }
                #else
                try await ConsentForm.presentPrivacyOptionsForm(from: nil)
                #endif
            } catch {
                self.lastErrorDescription = error.localizedDescription
            }
            self.updatePublishedState()
            self.startMobileAdsIfAllowed()
        }
        #endif
    }

    #if canImport(UIKit)
    private static func topViewController() -> UIViewController? {
        let rootController = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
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
    #endif

    private func updatePublishedState() {
        #if canImport(UserMessagingPlatform)
        canRequestAds = ConsentInformation.shared.canRequestAds
        isPrivacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        #else
        canRequestAds = true
        isPrivacyOptionsRequired = false
        #endif
    }

    private func startMobileAdsIfAllowed() {
        #if canImport(GoogleMobileAds)
        guard canRequestAds, !didStartMobileAds else { return }
        didStartMobileAds = true
        MobileAds.shared.start()
        #endif
    }
}
