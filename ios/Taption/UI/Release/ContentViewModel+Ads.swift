import Foundation

// MARK: - Ads Extension
extension ContentViewModel {
    nonisolated static let defaultLaunchInterstitialMaximumBlockingSeconds: TimeInterval = 10.0
    nonisolated static let duplicateFullScreenAdMessage = AdMobAdapterResult.duplicateFullScreenAdMessage

    nonisolated static func launchInterstitialEnvironmentForStart(environment: [String: String]) -> [String: String] {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return environment
        }

        var launchEnvironment = environment
        if launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] != nil {
            return launchEnvironment
        }
        launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "1"
        return launchEnvironment
    }

    nonisolated static func launchInterstitialMaximumBlockingSeconds(
        environment: [String: String]
    ) -> TimeInterval {
        guard let rawValue = environment["AISS_LAUNCH_INTERSTITIAL_MAX_BLOCK_SECONDS"],
              let value = TimeInterval(rawValue) else {
            return defaultLaunchInterstitialMaximumBlockingSeconds
        }
        return min(30.0, max(0.05, value))
    }

    func logAdAdapterResult(_ result: AdMobAdapterResult, request: AdMobAdapterRequest) {
        logAutomation(
            "ad_adapter_result",
            fields: [
                "provider": .string(result.provider.rawValue),
                "placement": .string(result.placement.rawValue),
                "ad_format": .string(result.format.rawValue),
                "ad_unit_id": .string(result.adUnitID),
                "status": .string(result.status.rawValue),
                "required_watch_seconds": .int(result.requiredWatchSeconds ?? 0),
                "purchase_state": .string(request.purchaseState),
                "context": .string(request.context)
            ]
        )
    }

    nonisolated static func isDuplicateFullScreenAdResult(_ result: AdMobAdapterResult) -> Bool {
        result.message == duplicateFullScreenAdMessage
    }

    nonisolated static func isFullScreenAdRequest(_ request: AdMobAdapterRequest) -> Bool {
        switch request.format {
        case .shortInterstitial, .rewardedThirtySeconds:
            return request.shouldShowAd
        case .none, .banner:
            return false
        }
    }

    func showFullScreenAdRequest(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        guard Self.isFullScreenAdRequest(request) else {
            return await adMobAdServing.showAd(request)
        }

        if let activePlacement = activeFullScreenAdPlacement {
            logAutomation(
                "fullscreen_ad_duplicate_suppressed",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "context": .string(request.context),
                    "active_placement": .string(activePlacement.rawValue),
                    "active_context": .string(activeFullScreenAdContext ?? ""),
                    "ad_format": .string(request.format.rawValue),
                    "status": .string("suppressed")
                ]
            )
            return AdMobAdapterResult(
                status: .failed,
                provider: request.adUnit?.provider ?? .placeholder,
                placement: request.placement,
                format: request.format,
                adUnitID: request.adUnit?.adUnitID ?? "",
                requiredWatchSeconds: request.requiredWatchSeconds,
                message: Self.duplicateFullScreenAdMessage
            )
        }

        activeFullScreenAdPlacement = request.placement
        activeFullScreenAdContext = request.context
        logAutomation(
            "fullscreen_ad_presentation_started",
            fields: [
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "ad_format": .string(request.format.rawValue)
            ]
        )

        let result = await adMobAdServing.showAd(request)
        activeFullScreenAdPlacement = nil
        activeFullScreenAdContext = nil
        logAutomation(
            "fullscreen_ad_presentation_finished",
            fields: [
                "placement": .string(request.placement.rawValue),
                "context": .string(request.context),
                "ad_format": .string(request.format.rawValue),
                "status": .string(result.status.rawValue)
            ]
        )
        return result
    }

    func preloadAdIfNeeded(_ request: AdMobAdapterRequest) {
        guard request.shouldShowAd,
              request.adUnit?.provider == .admob,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }

        let adMobAdServing = adMobAdServing
        Task { [weak self] in
            let result = await adMobAdServing.prepareAd(request)
            guard let self else { return }
            self.logAdAdapterResult(result, request: request)
        }
    }

    func refreshLaunchInterstitialBlocking(environment: [String: String]) {
        let shouldPresentLaunchInterstitial = Self.shouldAutomaticallyPresentLaunchInterstitial(
            environment: environment,
            override: launchInterstitialPresentationOverride
        )
        let launchInterstitialMonetizationState = Self.launchInterstitialMonetizationState(
            from: monetizationState,
            appEnvironment: appEnvironment,
            environment: environment
        )
        let hasInflightLaunchInterstitial = didRequestLaunchInterstitial
            || launchInterstitialTask != nil
        let shouldBlock = !previewMode
            && shouldPresentLaunchInterstitial
            && !launchInterstitialMonetizationState.removesAds
            && (!didAttemptLaunchInterstitialThisSession || hasInflightLaunchInterstitial)

        isLaunchInterstitialBlocking = shouldBlock
        if shouldBlock {
            didResolveLaunchInterstitialOrdering = false
        }
    }

    func scheduleLaunchInterstitialIfNeeded(
        environment: [String: String],
        context: String
    ) {
        refreshLaunchInterstitialBlocking(environment: environment)
        let launchInterstitialState = Self.launchInterstitialMonetizationState(
            from: monetizationState,
            appEnvironment: appEnvironment,
            environment: environment
        )
        let isForceReleaseAdMode = Self.shouldForceLaunchInterstitialAdMode(
            environment: environment,
            appEnvironment: appEnvironment
        )
        let shouldAutoPresent = Self.shouldAutomaticallyPresentLaunchInterstitial(
            environment: environment,
            override: launchInterstitialPresentationOverride
        )
        let decision = MonetizationPolicy.decision(
            for: .appLaunchInterstitial,
            state: launchInterstitialState
        )

        logAutomation(
            "launch_interstitial_state_snapshot",
            fields: [
                "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                "context": .string(context),
                "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                "removes_ads": .bool(launchInterstitialState.removesAds),
                "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                "is_launch_interstitial_blocking": .bool(isLaunchInterstitialBlocking),
                "should_auto_present": .bool(shouldAutoPresent),
                "decision_should_show_ad": .bool(decision.shouldShowAd),
                "decision_reason": .string(decision.reason),
                "status": .string("snapshot")
            ]
        )

        if didRequestLaunchInterstitial {
            let isInflightTask = launchInterstitialTask != nil && launchInterstitialTask?.isCancelled == false
            if let task = launchInterstitialTask, task.isCancelled {
                logAutomation(
                    "launch_interstitial_state_recovered",
                    fields: [
                        "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                        "context": .string(context),
                        "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                        "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                        "status": .string("recovered_from_cancelled_task"),
                        "reason": .string("cancelled_task_flag")
                    ]
                )
                didRequestLaunchInterstitial = false
                launchInterstitialTask = nil
            }

            if isInflightTask {
                logAutomation(
                    "launch_interstitial_skipped",
                    fields: [
                        "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                        "context": .string(context),
                        "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                        "reason": .string("already_requested"),
                        "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                        "status": .string("suppressed"),
                        "ad_format": .string(MonetizationPolicy.freePlanFormat(for: .appLaunchInterstitial).rawValue)
                    ]
                )
                return
            }

            logAutomation(
                "launch_interstitial_state_recovered",
                fields: [
                    "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                    "context": .string(context),
                    "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                    "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                    "status": .string("recovered_from_stale_request"),
                    "reason": .string("stale_task_flag_without_task")
                ]
            )
            didRequestLaunchInterstitial = false
            launchInterstitialTask = nil
        }

        if didAttemptLaunchInterstitialThisSession {
            resolveLaunchInterstitialOrdering()
            logAutomation(
                "launch_interstitial_skipped",
                fields: [
                    "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                    "context": .string(context),
                    "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                    "reason": .string("already_attempted_this_session"),
                    "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                    "status": .string("suppressed"),
                    "ad_format": .string(decision.format.rawValue)
                ]
            )
            return
        }

        if !shouldAutoPresent && !isForceReleaseAdMode {
            resolveLaunchInterstitialOrdering()
            logAutomation(
                "launch_interstitial_skipped",
                fields: [
                    "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                    "context": .string(context),
                    "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                    "reason": .string("disabled_by_settings"),
                    "is_launch_interstitial_blocking": .bool(isLaunchInterstitialBlocking),
                    "removes_ads": .bool(launchInterstitialState.removesAds),
                    "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                    "status": .string("disabled")
                ]
            )
            return
        }

        guard decision.shouldShowAd else {
            resolveLaunchInterstitialOrdering()
            logAutomation(
                "launch_interstitial_skipped",
                fields: [
                    "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                    "context": .string(context),
                    "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                    "reason": .string(decision.reason),
                    "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                    "status": .string("suppressed_by_policy"),
                    "ad_format": .string(decision.format.rawValue)
                ]
            )
            return
        }

        didRequestLaunchInterstitial = true
        didAttemptLaunchInterstitialThisSession = true
        logAutomation(
            "launch_interstitial_task_started",
            fields: [
                "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                "context": .string(context),
                "purchase_state": .string(launchInterstitialState.purchaseStateForLogging),
                "removes_ads": .bool(launchInterstitialState.removesAds),
                "is_force_release_ad_mode": .bool(isForceReleaseAdMode),
                "status": .string("started"),
                "ad_format": .string(decision.format.rawValue)
            ]
        )

        let adRequest = AdMobAdUnitCatalog.request(
            for: decision,
            context: context
        )

        let adMobAdServing = adMobAdServing
        startLaunchInterstitialBlockingWatchdog(
            environment: environment,
            context: context,
            adMobAdServing: adMobAdServing
        )
        launchInterstitialTask = Task { [weak self] in
            let isMobileAdsReady = await AdMobConsentManager.shared.waitForMobileAdsStartup()
            self?.logAutomation(
                "launch_interstitial_mobile_ads_startup",
                fields: [
                    "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                    "context": .string(context),
                    "is_mobile_ads_ready": .bool(isMobileAdsReady),
                    "is_internal_build": .bool(self?.appEnvironment.isInternalBuild ?? false),
                    "timeout_seconds": .double(2.5)
                ]
            )

            guard let self else { return }
            var result = await self.showFullScreenAdRequest(adRequest)
            await MainActor.run {
                self.logAdAdapterResult(result, request: adRequest)
            }

            if let fallbackRequest = await MainActor.run(body: {
                self.internalSampleFallbackRequestIfNeeded(
                    after: result,
                    request: adRequest,
                    fallbackEventName: "launch_interstitial_internal_sample_fallback_requested"
                )
            }) {
                result = await self.showFullScreenAdRequest(fallbackRequest)
                await MainActor.run {
                    self.logAdAdapterResult(result, request: fallbackRequest)
                }
            }

            await MainActor.run { [weak self] in
                self?.cancelLaunchInterstitialBlockingWatchdog()
                self?.didRequestLaunchInterstitial = false
                self?.launchInterstitialTask = nil
                self?.resolveLaunchInterstitialOrdering()
                self?.logAutomation(
                    "launch_interstitial_task_finished",
                    fields: [
                        "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                        "context": .string(context),
                        "purchase_state": .string(adRequest.purchaseState),
                        "status": .string(result.status.rawValue),
                        "result_message": .string(result.message),
                        "ad_format": .string(adRequest.format.rawValue),
                        "is_force_release_ad_mode": .bool(isForceReleaseAdMode)
                    ]
                )
                self?.checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()
            }
        }
    }

    func resolveLaunchInterstitialOrdering() {
        cancelLaunchInterstitialBlockingWatchdog()
        isLaunchInterstitialBlocking = false
        didResolveLaunchInterstitialOrdering = true
    }

    func dismissLaunchInterstitialBlockingOverlay() {
        let adMobAdServing = adMobAdServing
        Task { [weak self] in
            await adMobAdServing.cancelActiveAdPresentation(
                placement: .appLaunchInterstitial,
                context: "launch_overlay_close"
            )
            await MainActor.run {
                self?.forceResolveLaunchInterstitialOrdering(
                    reason: "user_dismissed_overlay",
                    context: "launch_overlay_close",
                    timeoutSeconds: 0
                )
            }
        }
    }

    private func startLaunchInterstitialBlockingWatchdog(
        environment: [String: String],
        context: String,
        adMobAdServing: any AdMobAdServing
    ) {
        cancelLaunchInterstitialBlockingWatchdog()
        let timeoutSeconds = Self.launchInterstitialMaximumBlockingSeconds(environment: environment)
        logAutomation(
            "launch_interstitial_watchdog_started",
            fields: [
                "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                "context": .string(context),
                "timeout_seconds": .double(timeoutSeconds)
            ]
        )
        launchInterstitialWatchdogTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
            } catch {
                return
            }
            await MainActor.run {
                self?.logAutomation(
                    "launch_interstitial_watchdog_elapsed",
                    fields: [
                        "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                        "context": .string(context),
                        "timeout_seconds": .double(timeoutSeconds),
                        "reason": .string("blocking_timeout_without_ad_cancel")
                    ]
                )
                self?.forceResolveLaunchInterstitialOrdering(
                    reason: "watchdog_timeout",
                    context: context,
                    timeoutSeconds: timeoutSeconds
                )
            }
        }
    }

    private func cancelLaunchInterstitialBlockingWatchdog() {
        launchInterstitialWatchdogTask?.cancel()
        launchInterstitialWatchdogTask = nil
    }

    private func forceResolveLaunchInterstitialOrdering(
        reason: String,
        context: String,
        timeoutSeconds: TimeInterval
    ) {
        guard isLaunchInterstitialBlocking || didRequestLaunchInterstitial else { return }
        logAutomation(
            "launch_interstitial_forced_resolve",
            fields: [
                "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                "context": .string(context),
                "reason": .string(reason),
                "timeout_seconds": .double(timeoutSeconds),
                "had_launch_task": .bool(launchInterstitialTask != nil),
                "was_blocking": .bool(isLaunchInterstitialBlocking)
            ]
        )
        launchInterstitialTask?.cancel()
        launchInterstitialTask = nil
        didRequestLaunchInterstitial = false
        activeFullScreenAdPlacement = nil
        activeFullScreenAdContext = nil
        resolveLaunchInterstitialOrdering()
        checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()
    }

    func checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady() {
        guard didResolveLaunchInterstitialOrdering,
              !isLaunchInterstitialBlocking else {
            return
        }
        checkSubtitleAutosaveRecoveryIfNeeded()
    }

    nonisolated static func shouldForceLaunchInterstitialAdMode(
        environment: [String: String],
        appEnvironment: AppEnvironment
    ) -> Bool {
        _ = appEnvironment
        if let rawValue = environment["AISS_FORCE_LAUNCH_AD_MODE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
            switch rawValue {
            case "1", "true", "yes", "on":
                return true
            case "0", "false", "no", "off":
                return false
            default:
                break
            }
        }

        guard environment["XCTestConfigurationFilePath"] == nil else {
            return false
        }

        return true
    }

    nonisolated static func launchInterstitialMonetizationState(
        from state: MonetizationState,
        appEnvironment: AppEnvironment,
        environment: [String: String]
    ) -> MonetizationState {
        guard shouldForceLaunchInterstitialAdMode(environment: environment, appEnvironment: appEnvironment) else {
            return state
        }

        return .free
    }

    nonisolated static func shouldAutomaticallyPresentLaunchInterstitial(
        environment: [String: String],
        override: Bool? = nil
    ) -> Bool {
        if let override {
            return override
        }
#if DEBUG
        return environment["XCTestConfigurationFilePath"] == nil
#else
        return true
#endif
    }

    func handleExitRequest() {
        handleExitRequest(appExitRequester: SystemAppExitRequester())
    }

    func handleExitRequest(appExitRequester: AppExitRequesting) {
        if isHomeScreen {
            logAutomation("home_exit_requested", fields: ["status": .string("requested")])
            appExitRequester.requestAppExit()
            return
        }

        let adDecision = MonetizationPolicy.decision(for: .sessionExit, state: monetizationState)
        if adDecision.shouldShowAd {
            let adRequest = AdMobAdUnitCatalog.request(for: adDecision, context: "exit_session")
            if adRequest.adUnit?.provider == .placeholder {
                exitEditorSession()
                return
            }
            statusMessage = AppUIStrings.exitSessionAdPresentationMessage
            Task { @MainActor [weak self] in
                _ = await self?.showFullScreenAdRequest(adRequest)
                self?.exitEditorSession()
            }
        } else {
            exitEditorSession()
        }
    }
}
