//
//  LiveRewardedAdCoordinator.swift
//

import Foundation
#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit
#endif

#if canImport(GoogleMobileAds)
@MainActor
final class LiveRewardedAdCoordinator: NSObject {
    static let shared = LiveRewardedAdCoordinator()

    private var preparedAdsByUnitID: [String: RewardedAd] = [:]
    private var activeRewardedAd: RewardedAd?
    private var activeRequest: AdMobAdapterRequest?
    private var activeContinuation: CheckedContinuation<AdMobAdapterResult, Never>?
    private var didEarnReward = false
    private var presentationTimeoutTask: Task<Void, Never>?
    private let presentationTimeoutNanos: UInt64 = 12_000_000_000

    func prepare(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        guard request.shouldShowAd,
              request.format == .rewardedThirtySeconds,
              let adUnit = request.adUnit,
              !adUnit.adUnitID.isEmpty else {
            return PlaceholderAdMobAdapter.immediateShowResult(for: request)
        }

        if preparedAdsByUnitID[adUnit.adUnitID] != nil {
            return Self.result(for: request, status: .ready, message: "Rewarded ad already prepared.")
        }

        return await withCheckedContinuation { continuation in
            RewardedAd.load(with: adUnit.adUnitID, request: Request()) { [weak self] ad, error in
                Task { @MainActor [weak self] in
                    guard let self else {
                        continuation.resume(
                            returning: Self.result(
                                for: request,
                                status: .failed,
                                message: "Rewarded coordinator released."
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
                                message: "Rewarded ad not returned by GoogleMobileAds."
                            )
                        )
                        return
                    }

                    self.preparedAdsByUnitID[adUnit.adUnitID] = ad
                    continuation.resume(
                        returning: Self.result(
                            for: request,
                            status: .ready,
                            message: "Rewarded ad prepared."
                        )
                    )
                }
            }
        }
    }

    func show(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        guard request.shouldShowAd,
              request.format == .rewardedThirtySeconds,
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
                message: "Prepared rewarded ad missing."
            )
        }

        guard let rootViewController = Self.topViewController() else {
            return Self.result(
                for: request,
                status: .unavailable,
                message: "No view controller available for rewarded presentation."
            )
        }

        return await withCheckedContinuation { continuation in
            didEarnReward = false
            activeRequest = request
            activeContinuation = continuation
            activeRewardedAd = ad
            ad.fullScreenContentDelegate = self
            schedulePresentationTimeout(for: request)
            ad.present(from: rootViewController) { [weak self] in
                Task { @MainActor [weak self] in
                    self?.didEarnReward = true
                }
            }
        }
    }

    private func finishCurrentRequest(status: AdMobAdapterResultStatus, message: String) {
        cancelPresentationTimeoutTask()
        guard let continuation = activeContinuation,
              let request = activeRequest else {
            activeContinuation = nil
            activeRequest = nil
            didEarnReward = false
            activeRewardedAd = nil
            return
        }

        activeContinuation = nil
        activeRequest = nil
        activeRewardedAd = nil
        continuation.resume(
            returning: Self.result(for: request, status: status, message: message)
        )
        didEarnReward = false
    }

    private func schedulePresentationTimeout(for request: AdMobAdapterRequest) {
        cancelPresentationTimeoutTask()
        let placement = request.placement
        let context = request.context
        let timeoutNanos = presentationTimeoutNanos
        presentationTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: timeoutNanos)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self,
                      let activeRequest,
                      activeRequest.placement == placement,
                      activeRequest.context == context,
                      activeContinuation != nil else { return }
                if let presentedController = Self.topViewController(),
                   presentedController.presentingViewController != nil {
                    presentedController.dismiss(animated: true)
                }
                finishCurrentRequest(
                    status: .failed,
                    message: "Rewarded ad presentation timed out."
                )
            }
        }
    }

    private func cancelPresentationTimeoutTask() {
        presentationTimeoutTask?.cancel()
        presentationTimeoutTask = nil
    }

    @MainActor
    private func isCurrentPresentation(ad: any FullScreenPresentingAd) -> Bool {
        guard let activeRewardedAd else { return false }
        return (activeRewardedAd as AnyObject) === (ad as AnyObject)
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

extension LiveRewardedAdCoordinator: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) {
        guard isCurrentPresentation(ad: ad) else { return }
        if didEarnReward {
            finishCurrentRequest(
                status: .completed,
                message: "Rewarded ad completed and reward was earned."
            )
        } else {
            finishCurrentRequest(
                status: .unavailable,
                message: "Rewarded ad dismissed before reward was earned."
            )
        }
    }

    func ad(
        _ ad: any FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: any Error
    ) {
        guard isCurrentPresentation(ad: ad) else { return }
        finishCurrentRequest(status: .failed, message: error.localizedDescription)
    }
}
#endif
