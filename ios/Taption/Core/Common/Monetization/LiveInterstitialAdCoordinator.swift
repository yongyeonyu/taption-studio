import Foundation
#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit
import os

private let interstitialCoordinatorLogger = Logger(
    subsystem: "com.taption.app",
    category: "LiveInterstitialAdCoordinator"
)

@MainActor
final class LiveInterstitialAdCoordinator: NSObject {
    static let shared = LiveInterstitialAdCoordinator()

    private var preparedAdsByUnitID: [String: InterstitialAd] = [:]
    private var activeInterstitial: InterstitialAd?
    private var activeRequest: AdMobAdapterRequest?
    private var activeContinuation: CheckedContinuation<AdMobAdapterResult, Never>?
    private var activePresentationToken: UUID?
    private var hasActivePresentationAppeared = false
    private var presentedTimeoutRetryCount = 0
    private var presentationRootRetryLimit = 12
    private var presentationRootRetryDelayNanos: UInt64 = 100_000_000
    private var presentationTimeoutTask: Task<Void, Never>?
    private let presentationTimeoutNanos: UInt64 = 12_000_000_000
    private var presentationRetryCount: Int = 0
    private let presentationMaxRetryCount: Int = 1
    private let presentationRetryDelayNanos: UInt64 = 600_000_000

    func prepare(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        AutomationLogger.shared.log(
            "interstitial_prepare_requested",
            fields: [
                "placement": .string(request.placement.rawValue),
                "format": .string(request.format.rawValue),
                "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                "context": .string(request.context),
                "cached_prepared_count": .int(preparedAdsByUnitID.count)
            ]
        )
        interstitialCoordinatorLogger.debug(
            "interstitial_prepare_requested placement=\(request.placement.rawValue, privacy: .public) unit=\(request.adUnit?.adUnitID ?? "", privacy: .public)"
        )

        guard request.shouldShowAd,
              request.format == .shortInterstitial,
              let adUnit = request.adUnit,
              !adUnit.adUnitID.isEmpty else {
            AutomationLogger.shared.log(
                "interstitial_prepare_skipped",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "should_show_ad": .bool(request.shouldShowAd),
                    "format": .string(request.format.rawValue),
                    "has_ad_unit": .bool(request.adUnit != nil),
                    "ad_unit_id": .string(request.adUnit?.adUnitID ?? "")
                ]
            )
            return PlaceholderAdMobAdapter.immediateShowResult(for: request)
        }

        if preparedAdsByUnitID[adUnit.adUnitID] != nil {
            AutomationLogger.shared.log(
                "interstitial_prepare_cache_hit",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "ad_unit_id": .string(adUnit.adUnitID),
                    "cached_prepared_count": .int(preparedAdsByUnitID.count)
                ]
            )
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
                        AutomationLogger.shared.log(
                            "interstitial_prepare_failed",
                            fields: [
                                "placement": .string(request.placement.rawValue),
                                "message": .string(error.localizedDescription),
                                "ad_unit_id": .string(adUnit.adUnitID),
                                "context": .string(request.context)
                            ]
                        )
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
                        let message = "Interstitial not returned by GoogleMobileAds."
                        AutomationLogger.shared.log(
                            "interstitial_prepare_failed",
                            fields: [
                                "placement": .string(request.placement.rawValue),
                                "message": .string(message),
                                "ad_unit_id": .string(adUnit.adUnitID),
                                "context": .string(request.context)
                            ]
                        )
                        continuation.resume(
                            returning: Self.result(
                                for: request,
                                status: .unavailable,
                                message: message
                            )
                        )
                        return
                    }

                    self.preparedAdsByUnitID[adUnit.adUnitID] = ad
                    AutomationLogger.shared.log(
                        "interstitial_prepare_completed",
                        fields: [
                            "placement": .string(request.placement.rawValue),
                            "ad_unit_id": .string(adUnit.adUnitID),
                            "context": .string(request.context),
                            "cached_prepared_count": .int(self.preparedAdsByUnitID.count)
                        ]
                    )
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
        interstitialCoordinatorLogger.debug(
            "interstitial_show_requested placement=\(request.placement.rawValue, privacy: .public) context=\(request.context, privacy: .public) unit=\(request.adUnit?.adUnitID ?? "", privacy: .public)"
        )
        AutomationLogger.shared.log(
            "interstitial_show_requested",
            fields: [
                "placement": .string(request.placement.rawValue),
                "format": .string(request.format.rawValue),
                "should_show_ad": .bool(request.shouldShowAd),
                "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                "context": .string(request.context),
                "has_active_request": .bool(activeRequest != nil),
                "has_active_continuation": .bool(activeContinuation != nil),
                "cached_prepared_count": .int(preparedAdsByUnitID.count),
                "has_active_interstitial": .bool(activeInterstitial != nil)
            ]
        )

        if activeContinuation != nil || activeRequest != nil {
            let message = "Interstitial already in presentation flow."
            AutomationLogger.shared.log(
                "interstitial_show_rejected",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "message": .string(message),
                    "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                    "context": .string(request.context)
                ]
            )
            return Self.result(for: request, status: .failed, message: message)
        }

        guard request.shouldShowAd,
              request.format == .shortInterstitial,
              let adUnit = request.adUnit,
              !adUnit.adUnitID.isEmpty else {
            return PlaceholderAdMobAdapter.immediateShowResult(for: request)
        }

        if preparedAdsByUnitID[adUnit.adUnitID] == nil {
            let prepareResult = await prepare(request)
            guard prepareResult.status == .ready else {
                AutomationLogger.shared.log(
                    "interstitial_show_prepare_not_ready",
                    fields: [
                        "placement": .string(request.placement.rawValue),
                        "status": .string(prepareResult.status.rawValue),
                        "message": .string(prepareResult.message),
                        "ad_unit_id": .string(adUnit.adUnitID),
                        "context": .string(request.context),
                        "request_id": .string(activePresentationToken?.uuidString ?? "")
                    ]
                )
                return prepareResult
            }
        }

        guard let ad = preparedAdsByUnitID.removeValue(forKey: adUnit.adUnitID) else {
            let message = "Prepared interstitial missing."
            AutomationLogger.shared.log(
                "interstitial_show_prepared_missing",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "ad_unit_id": .string(adUnit.adUnitID),
                    "context": .string(request.context)
                ]
            )
            return Self.result(
                for: request,
                status: .unavailable,
                message: message
            )
        }

        guard let rootViewController = await waitForRootViewController(for: request) else {
            let message = "No view controller available for interstitial presentation."
            AutomationLogger.shared.log(
                "interstitial_show_missing_root_vc",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "scene_count": .int(Self.connectedWindowSceneCount()),
                    "key_window_count": .int(Self.connectedKeyWindowCount())
                ]
            )
            return Self.result(
                for: request,
                status: .unavailable,
                message: message
            )
        }

        return await withCheckedContinuation { continuation in
            let presentationToken = UUID()
            activeRequest = request
            activeContinuation = continuation
            activePresentationToken = presentationToken
            hasActivePresentationAppeared = false
            presentedTimeoutRetryCount = 0
            presentationRetryCount = 0
            cancelPresentationTimeoutTask()
            activeInterstitial = ad
            ad.fullScreenContentDelegate = self
            ad.present(from: rootViewController)

            let rootClass = String(describing: type(of: rootViewController))
            AutomationLogger.shared.log(
                "interstitial_show_presenting",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "ad_unit_id": .string(adUnit.adUnitID),
                    "root_view_controller": .string(rootClass),
                    "request_id": .string(presentationToken.uuidString),
                    "has_active_request": .bool(activeRequest != nil)
                ]
            )
            interstitialCoordinatorLogger.debug("interstitial_presenting rootVC=\(rootClass, privacy: .public)")

            presentationTimeoutTask = Task { @MainActor [weak self] in
                do {
                    let timeoutNanos = self?.presentationTimeoutNanos ?? 0
                    try await Task.sleep(nanoseconds: timeoutNanos)
                    await self?.handlePresentationTimeout(presentationToken: presentationToken, request: request)
                } catch {
                    // ignore cancellation
                }
            }
        }
    }

    @discardableResult
    func cancelActivePresentation(
        placement: MonetizationAdPlacement,
        context: String
    ) async -> Bool {
        guard let request = activeRequest,
              activeContinuation != nil else {
            AutomationLogger.shared.log(
                "interstitial_cancel_no_active_request",
                fields: [
                    "placement": .string(placement.rawValue),
                    "context": .string(context),
                    "has_active_request": .bool(activeRequest != nil),
                    "has_active_continuation": .bool(activeContinuation != nil)
                ]
            )
            return false
        }
        guard request.placement == placement else {
            AutomationLogger.shared.log(
                "interstitial_cancel_ignored_placement_mismatch",
                fields: [
                    "placement": .string(placement.rawValue),
                    "active_placement": .string(request.placement.rawValue),
                    "context": .string(context),
                    "request_id": .string(activePresentationToken?.uuidString ?? "")
                ]
            )
            return false
        }

        let requestID = activePresentationToken?.uuidString ?? ""
        AutomationLogger.shared.log(
            "interstitial_cancel_requested",
            fields: [
                "placement": .string(request.placement.rawValue),
                "context": .string(context),
                "request_id": .string(requestID),
                "has_active_interstitial": .bool(activeInterstitial != nil),
                "has_presented_callback": .bool(hasActivePresentationAppeared)
            ]
        )
        dismissPresentedControllerIfNeeded(
            reason: context,
            request: request,
            requestID: requestID
        )
        finishCurrentRequest(
            status: .failed,
            message: "Interstitial presentation cancelled by app watchdog."
        )
        return true
    }

    private func cancelPresentationTimeoutTask() {
        presentationTimeoutTask?.cancel()
        presentationTimeoutTask = nil
    }

    private func finishCurrentRequest(status: AdMobAdapterResultStatus, message: String) {
        cancelPresentationTimeoutTask()

        guard let request = activeRequest else {
            activeRequest = nil
            activeContinuation = nil
            activePresentationToken = nil
            hasActivePresentationAppeared = false
            presentedTimeoutRetryCount = 0
            activeInterstitial = nil
            return
        }

        AutomationLogger.shared.log(
            "interstitial_finish_request",
            fields: [
                "placement": .string(request.placement.rawValue),
                "status": .string(status.rawValue),
                "message": .string(message),
                "request_id": .string(activePresentationToken?.uuidString ?? "")
            ]
        )
        interstitialCoordinatorLogger.debug(
            "interstitial_finish_request placement=\(request.placement.rawValue, privacy: .public) status=\(status.rawValue, privacy: .public)"
        )

        guard let continuation = activeContinuation,
              let request = activeRequest else {
            activeContinuation = nil
            activeRequest = nil
            activeInterstitial = nil
            return
        }

        activeContinuation = nil
        activeRequest = nil
        activePresentationToken = nil
        hasActivePresentationAppeared = false
        presentedTimeoutRetryCount = 0
        activeInterstitial = nil
        continuation.resume(
            returning: Self.result(
                for: request,
                status: status,
                message: message
            )
        )
    }

    private func waitForRootViewController(
        for request: AdMobAdapterRequest
    ) async -> UIViewController? {
        for attempt in 0..<presentationRootRetryLimit {
            if let controller = Self.topViewController() {
                return controller
            }

            AutomationLogger.shared.log(
                "interstitial_show_root_vc_retry",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "attempt": .int(attempt + 1),
                    "max_attempts": .int(presentationRootRetryLimit),
                    "has_scene": .bool(!UIApplication.shared.connectedScenes.isEmpty),
                    "key_window_count": .int(Self.connectedKeyWindowCount())
                ]
            )
            if attempt + 1 >= presentationRootRetryLimit {
                break
            }

            do {
                try await Task.sleep(nanoseconds: presentationRootRetryDelayNanos)
            } catch {
                return nil
            }
        }

        return Self.topViewController()
    }

    private func handlePresentationTimeout(presentationToken: UUID, request: AdMobAdapterRequest) async {
        guard activePresentationToken == presentationToken,
              activeRequest != nil,
              activeContinuation != nil else { return }

        if hasActivePresentationAppeared {
            presentedTimeoutRetryCount += 1
            AutomationLogger.shared.log(
                "interstitial_show_timeout_while_presented",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                    "request_id": .string(presentationToken.uuidString),
                    "has_active_request": .bool(activeRequest != nil),
                    "presented_timeout_retry": .int(presentedTimeoutRetryCount),
                    "has_active_continuation": .bool(activeContinuation != nil)
                ]
            )
            interstitialCoordinatorLogger.debug(
                "interstitial_show_timeout_while_presented placement=\(request.placement.rawValue, privacy: .public) context=\(request.context, privacy: .public)"
            )
            if presentedTimeoutRetryCount <= 1 {
                cancelPresentationTimeoutTask()
                presentationTimeoutTask = Task { @MainActor [weak self] in
                    do {
                        let timeoutNanos = self?.presentationTimeoutNanos ?? 0
                        try await Task.sleep(nanoseconds: timeoutNanos)
                        await self?.handlePresentationTimeout(presentationToken: presentationToken, request: request)
                    } catch {
                        // ignore cancellation
                    }
                }
                interstitialCoordinatorLogger.debug(
                    "interstitial_show_timeout_while_presented_retry waiting_for_dismiss placement=\(request.placement.rawValue, privacy: .public)"
                )
                return
            }

            let message = "Interstitial presentation timed out after waiting for dismissal."
            AutomationLogger.shared.log(
                "interstitial_show_timeout_while_presented_finalize",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                    "request_id": .string(presentationToken.uuidString),
                    "presented_timeout_retry": .int(presentedTimeoutRetryCount)
                ]
            )
            dismissPresentedControllerIfNeeded(
                reason: "presented_timeout",
                request: request,
                requestID: presentationToken.uuidString
            )
            finishCurrentRequest(
                status: .failed,
                message: message
            )
            return
        }

        let message = "Interstitial presentation timeout before callback."
        AutomationLogger.shared.log(
            "interstitial_show_timeout",
            fields: [
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                "request_id": .string(presentationToken.uuidString),
                "has_active_request": .bool(activeRequest != nil),
                "has_active_continuation": .bool(activeContinuation != nil)
            ]
        )
        interstitialCoordinatorLogger.debug(
            "interstitial_show_timeout placement=\(request.placement.rawValue, privacy: .public) context=\(request.context, privacy: .public)"
        )

        if activeInterstitial == nil {
            finishCurrentRequest(status: .failed, message: message)
            return
        }

        if presentationRetryCount < presentationMaxRetryCount,
           let ad = activeInterstitial,
           let rootViewController = await waitForRootViewController(for: request) {
            presentationRetryCount += 1
            let retryAttempt = presentationRetryCount
            AutomationLogger.shared.log(
                "interstitial_show_timeout_retry",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                    "request_id": .string(presentationToken.uuidString),
                    "retry_attempt": .int(retryAttempt),
                    "max_retry_count": .int(presentationMaxRetryCount),
                    "root_view_controller": .string(String(describing: type(of: rootViewController)))
                ]
            )
            ad.fullScreenContentDelegate = self
            try? await Task.sleep(nanoseconds: presentationRetryDelayNanos)
            ad.present(from: rootViewController)
            interstitialCoordinatorLogger.debug(
                "interstitial_show_retrying placement=\(request.placement.rawValue, privacy: .public) request_id=\(presentationToken.uuidString, privacy: .public) attempt=\(retryAttempt, privacy: .public)"
            )
            cancelPresentationTimeoutTask()
            presentationTimeoutTask = Task { @MainActor [weak self] in
                do {
                    let timeoutNanos = self?.presentationTimeoutNanos ?? 0
                    try await Task.sleep(nanoseconds: timeoutNanos)
                    await self?.handlePresentationTimeout(presentationToken: presentationToken, request: request)
                } catch {
                    // ignore cancellation
                }
            }
            return
        }

        AutomationLogger.shared.log(
            "interstitial_show_timeout_waiting_for_present_callback",
            fields: [
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "ad_unit_id": .string(request.adUnit?.adUnitID ?? ""),
                "request_id": .string(presentationToken.uuidString),
                "has_active_request": .bool(activeRequest != nil),
                "has_active_continuation": .bool(activeContinuation != nil),
                "has_interstitial": .bool(activeInterstitial != nil)
            ]
        )
        interstitialCoordinatorLogger.warning(
            "interstitial_show_timeout waiting_for_did_present placement=\(request.placement.rawValue, privacy: .public)"
        )

        let staleInterstitialMessage = "Interstitial presentation timed out before did-present callback; forcing request to clear."
        dismissPresentedControllerIfNeeded(
            reason: "present_callback_timeout",
            request: request,
            requestID: presentationToken.uuidString
        )
        finishCurrentRequest(status: .failed, message: staleInterstitialMessage)
        return

    }

    private func dismissPresentedControllerIfNeeded(
        reason: String,
        request: AdMobAdapterRequest,
        requestID: String
    ) {
        guard let controller = Self.topViewController(),
              controller.presentingViewController != nil else {
            AutomationLogger.shared.log(
                "interstitial_presented_controller_dismiss_skipped",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "reason": .string(reason),
                    "request_id": .string(requestID),
                    "has_top_controller": .bool(Self.topViewController() != nil)
                ]
            )
            return
        }

        let controllerName = String(describing: type(of: controller))
        AutomationLogger.shared.log(
            "interstitial_presented_controller_dismiss_requested",
            fields: [
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "reason": .string(reason),
                "request_id": .string(requestID),
                "controller": .string(controllerName)
            ]
        )
        controller.dismiss(animated: true)
    }

    private static func connectedWindowSceneCount() -> Int {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.count
    }

    private static func connectedKeyWindowCount() -> Int {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter(\.isKeyWindow)
            .count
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

    private static func fallbackWindowRootController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let allWindowRoots = scenes
            .flatMap(\.windows)
            .compactMap(\.rootViewController)
        return allWindowRoots.compactMap { topViewController(from: $0) }.first
    }

    private static func topViewController() -> UIViewController? {
        let keyWindowRootController = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .rootViewController

        if let controller = keyWindowRootController,
           let topController = topViewController(from: controller) {
            return topController
        }

        return fallbackWindowRootController()
    }

    @MainActor
    private func isCurrentPresentation(ad: any FullScreenPresentingAd) -> Bool {
        guard let activeInterstitial else { return false }
        return (activeInterstitial as AnyObject) === (ad as AnyObject)
    }

    @MainActor
    private func logIgnoredInterstitialCallback(_ event: String, ad: any FullScreenPresentingAd, requestID: String) {
        AutomationLogger.shared.log(
            event,
            fields: [
                "ad_type": .string(String(describing: ad)),
                "request_id": .string(requestID),
                "has_active_request": .bool(activeRequest != nil),
                "has_active_continuation": .bool(activeContinuation != nil),
                "has_active_interstitial": .bool(activeInterstitial != nil)
            ]
        )
    }
}

extension LiveInterstitialAdCoordinator: FullScreenContentDelegate {
    func adWillPresentFullScreenContent(_ ad: any FullScreenPresentingAd) {
        guard let request = activeRequest else {
            logIgnoredInterstitialCallback(
                "interstitial_will_present_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        guard isCurrentPresentation(ad: ad) else {
            logIgnoredInterstitialCallback(
                "interstitial_will_present_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        hasActivePresentationAppeared = true
        AutomationLogger.shared.log(
            "interstitial_will_present",
            fields: [
                "ad_type": .string(String(describing: ad)),
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "request_id": .string(activePresentationToken?.uuidString ?? "")
            ]
        )
        interstitialCoordinatorLogger.debug("interstitial_will_present ad=\(String(describing: ad), privacy: .public)")
    }

    func adDidRecordImpression(_ ad: any FullScreenPresentingAd) {
        guard let request = activeRequest else {
            logIgnoredInterstitialCallback(
                "interstitial_did_record_impression_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        guard isCurrentPresentation(ad: ad) else {
            logIgnoredInterstitialCallback(
                "interstitial_did_record_impression_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        AutomationLogger.shared.log(
            "interstitial_did_present",
            fields: [
                "ad_type": .string(String(describing: ad)),
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "request_id": .string(activePresentationToken?.uuidString ?? "")
            ]
        )
        interstitialCoordinatorLogger.debug("interstitial_did_present ad=\(String(describing: ad), privacy: .public)")
    }

    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) {
        guard let request = activeRequest else {
            logIgnoredInterstitialCallback(
                "interstitial_did_dismiss_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        guard isCurrentPresentation(ad: ad) else {
            logIgnoredInterstitialCallback(
                "interstitial_did_dismiss_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        AutomationLogger.shared.log(
            "interstitial_did_dismiss",
            fields: [
                "ad_type": .string(String(describing: ad)),
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "request_id": .string(activePresentationToken?.uuidString ?? "")
            ]
        )
        interstitialCoordinatorLogger.debug("interstitial_did_dismiss")
        finishCurrentRequest(status: .completed, message: "Interstitial completed.")
    }

    func ad(
        _ ad: any FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: any Error
    ) {
        guard let request = activeRequest else {
            logIgnoredInterstitialCallback(
                "interstitial_fail_to_present_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        guard isCurrentPresentation(ad: ad) else {
            logIgnoredInterstitialCallback(
                "interstitial_fail_to_present_stale",
                ad: ad,
                requestID: activePresentationToken?.uuidString ?? ""
            )
            return
        }
        AutomationLogger.shared.log(
            "interstitial_fail_to_present",
            fields: [
                "ad_type": .string(String(describing: ad)),
                "error": .string(error.localizedDescription),
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "request_id": .string(activePresentationToken?.uuidString ?? "")
            ]
        )
        interstitialCoordinatorLogger.debug(
            "interstitial_fail_to_present error=\(error.localizedDescription, privacy: .public)"
        )
        finishCurrentRequest(status: .failed, message: error.localizedDescription)
    }
}
#endif
