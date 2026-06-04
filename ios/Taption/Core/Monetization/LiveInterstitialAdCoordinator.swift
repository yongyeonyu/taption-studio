import Foundation
#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit

@MainActor
final class LiveInterstitialAdCoordinator: NSObject {
    static let shared = LiveInterstitialAdCoordinator()

    private var preparedAdsByUnitID: [String: InterstitialAd] = [:]
    private var activeRequest: AdMobAdapterRequest?
    private var activeContinuation: CheckedContinuation<AdMobAdapterResult, Never>?

    func prepare(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        guard request.shouldShowAd,
              request.format == .shortInterstitial,
              let adUnit = request.adUnit,
              !adUnit.adUnitID.isEmpty else {
            return PlaceholderAdMobAdapter.immediateShowResult(for: request)
        }

        if preparedAdsByUnitID[adUnit.adUnitID] != nil {
            return Self.result(for: request, status: .ready, message: "Interstitial already prepared.")
        }

        return await withCheckedContinuation { continuation in
            InterstitialAd.load(with: adUnit.adUnitID, request: Request()) { [weak self] ad, error in
                Task { @MainActor [weak self] in
                    guard let self else {
                        continuation.resume(
                            returning: Self.result(
                                for: request,
                                status: .failed,
                                message: "Interstitial coordinator released."
                            )
                        )
                        return
                    }

                    if let error {
                        continuation.resume(
                            returning: Self.result(
                                for: request,
                                status: .unavailable,
                                message: error.localizedDescription
                            )
                        )
                        return
                    }

                    guard let ad else {
                        continuation.resume(
                            returning: Self.result(
                                for: request,
                                status: .unavailable,
                                message: "Interstitial not returned by GoogleMobileAds."
                            )
                        )
                        return
                    }

                    self.preparedAdsByUnitID[adUnit.adUnitID] = ad
                    continuation.resume(
                        returning: Self.result(
                            for: request,
                            status: .ready,
                            message: "Interstitial prepared."
                        )
                    )
                }
            }
        }
    }

    func show(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        guard request.shouldShowAd,
              request.format == .shortInterstitial,
              let adUnit = request.adUnit,
              !adUnit.adUnitID.isEmpty else {
            return PlaceholderAdMobAdapter.immediateShowResult(for: request)
        }

        if preparedAdsByUnitID[adUnit.adUnitID] == nil {
            let prepareResult = await prepare(request)
            guard prepareResult.status == .ready else {
                return prepareResult
            }
        }

        guard let ad = preparedAdsByUnitID.removeValue(forKey: adUnit.adUnitID) else {
            return Self.result(
                for: request,
                status: .unavailable,
                message: "Prepared interstitial missing."
            )
        }

        guard let rootViewController = Self.topViewController() else {
            return Self.result(
                for: request,
                status: .unavailable,
                message: "No view controller available for interstitial presentation."
            )
        }

        return await withCheckedContinuation { continuation in
            activeRequest = request
            activeContinuation = continuation
            ad.fullScreenContentDelegate = self
            ad.present(from: rootViewController)
        }
    }

    private func finishCurrentRequest(status: AdMobAdapterResultStatus, message: String) {
        guard let continuation = activeContinuation,
              let request = activeRequest else {
            activeContinuation = nil
            activeRequest = nil
            return
        }
        activeContinuation = nil
        activeRequest = nil
        continuation.resume(
            returning: Self.result(for: request, status: status, message: message)
        )
    }

    private nonisolated static func result(
        for request: AdMobAdapterRequest,
        status: AdMobAdapterResultStatus,
        message: String
    ) -> AdMobAdapterResult {
        AdMobAdapterResult(
            status: status,
            provider: request.adUnit?.provider ?? .placeholder,
            placement: request.placement,
            format: request.format,
            adUnitID: request.adUnit?.adUnitID ?? "",
            requiredWatchSeconds: request.requiredWatchSeconds,
            message: message
        )
    }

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
}

extension LiveInterstitialAdCoordinator: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) {
        finishCurrentRequest(status: .completed, message: "Interstitial completed.")
    }

    func ad(
        _ ad: any FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: any Error
    ) {
        finishCurrentRequest(status: .failed, message: error.localizedDescription)
    }
}
#endif
