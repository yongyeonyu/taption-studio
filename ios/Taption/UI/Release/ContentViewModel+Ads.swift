import Foundation

// MARK: - Ads Extension
extension ContentViewModel {
    nonisolated static func launchInterstitialEnvironmentForStart(environment: [String: String]) -> [String: String] {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return environment
        }

        var launchEnvironment = environment
        if !FirstPublicReleasePolicy.allowsAdSurfaces(environment: environment) {
            launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
            return launchEnvironment
        }
        if Self.isBetaDeviceTestRequested(environment: environment) {
            launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
            return launchEnvironment
        }
        if Self.shouldForceLaunchInterstitialAdMode(
            environment: environment,
            appEnvironment: AppEnvironment(environment: environment)
        ) == false,
           environment["AISS_FORCE_LAUNCH_AD_MODE"] != nil {
            launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
            return launchEnvironment
        }
        launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "1"
        return launchEnvironment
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

    func preloadAdIfNeeded(_ request: AdMobAdapterRequest) {
        guard FirstPublicReleasePolicy.allowsAdSurfaces(environment: appEnvironment.environment),
              request.shouldShowAd,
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
        let shouldBlock = !previewMode
            && shouldPresentLaunchInterstitial
            && !launchInterstitialMonetizationState.removesAds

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

        if isLaunchInterstitialBlocking && !isForceReleaseAdMode {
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

            var result = await adMobAdServing.showAd(adRequest)
            await MainActor.run {
                self?.logAdAdapterResult(result, request: adRequest)
            }

            if let fallbackRequest = await MainActor.run(body: {
                self?.internalSampleFallbackRequestIfNeeded(
                    after: result,
                    request: adRequest,
                    fallbackEventName: "launch_interstitial_internal_sample_fallback_requested"
                )
            }) {
                result = await adMobAdServing.showAd(fallbackRequest)
                await MainActor.run {
                    self?.logAdAdapterResult(result, request: fallbackRequest)
                }
            }

            await MainActor.run { [weak self] in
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
            }
        }
    }

    func resolveLaunchInterstitialOrdering() {
        isLaunchInterstitialBlocking = false
        didResolveLaunchInterstitialOrdering = true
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
        guard FirstPublicReleasePolicy.allowsAdSurfaces(environment: environment) else {
            return state
        }
        guard shouldForceLaunchInterstitialAdMode(environment: environment, appEnvironment: appEnvironment) else {
            return state
        }

        return .free
    }

    nonisolated static func shouldAutomaticallyPresentLaunchInterstitial(
        environment: [String: String],
        override: Bool? = nil
    ) -> Bool {
        guard FirstPublicReleasePolicy.allowsAdSurfaces(environment: environment) else {
            return false
        }
        if isBetaDeviceTestRequested(environment: environment) {
            return false
        }
        if let override {
            return override
        }
#if DEBUG
        return environment["XCTestConfigurationFilePath"] == nil
#else
        return true
#endif
    }

    func handleExitRequest(source: String = "unspecified") {
        handleExitRequest(source: source, appExitRequester: SystemAppExitRequester())
    }

    func handleExitRequest(
        source: String = "unspecified",
        appExitRequester: AppExitRequesting
    ) {
        // Owner log 20260708: an editor session exited ~5s after a trackpad
        // drag with nothing recording WHICH control routed the exit. Stamp the
        // UI source and the time since the last explicit timeline seek so the
        // next occurrence classifies as mis-touch (real exit control fired
        // moments after a drag) vs routing bug (unexpected source).
        pendingExitRequestSource = source
        var routedFields: [String: AutomationLogValue] = [
            "source": .string(source),
            "is_home_screen": .bool(isHomeScreen),
            "is_video_loaded": .bool(isVideoLoaded),
            "status": .string("ok")
        ]
        if let lastExplicitSeekUptime {
            let sinceSeek = ProcessInfo.processInfo.systemUptime - lastExplicitSeekUptime
            routedFields["seconds_since_last_explicit_seek"] = .double((sinceSeek * 100).rounded() / 100)
        }
        logAutomation("exit_request_routed", fields: routedFields)
        if isHomeScreen {
            logAutomation(
                "home_exit_requested",
                fields: [
                    "status": .string("requested"),
                    "source": .string(source)
                ]
            )
            appExitRequester.requestAppExit()
            return
        }

        let adDecision = MonetizationPolicy.decision(for: .sessionExit, state: monetizationState)
        if adDecision.shouldShowAd {
            let adRequest = AdMobAdUnitCatalog.request(for: adDecision, context: "exit_session")
            if adRequest.adUnit?.provider == .placeholder {
                savePendingProjectAndExitEditorSession()
                return
            }
            statusMessage = AppUIStrings.exitSessionAdPresentationMessage
            let adMobAdServing = adMobAdServing
            Task { @MainActor [weak self] in
                _ = await adMobAdServing.showAd(adRequest)
                self?.savePendingProjectAndExitEditorSession()
            }
        } else {
            savePendingProjectAndExitEditorSession()
        }
    }

    /// A normal editor Exit is a durability boundary. Recovery autosave is not
    /// the project of record, so a dirty video project must finish its native
    /// FCPXML save before the editor state is cleared and Home is shown.
    func savePendingProjectAndExitEditorSession() {
        guard isVideoLoaded, hasUnsavedPersistenceMetadataChanges else {
            exitEditorSession()
            return
        }
        guard editorSessionExitSaveTask == nil else {
            logAutomation(
                "editor_session_exit_save_coalesced",
                fields: [
                    "source": .string(pendingExitRequestSource ?? "unspecified"),
                    "status": .string("pending")
                ]
            )
            return
        }

        let source = pendingExitRequestSource ?? "unspecified"
        editorSessionExitSaveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let saved = await self.saveCurrentProjectAsFCPXMLForSaveAction(reason: "exit_session")
            guard !Task.isCancelled else { return }
            self.editorSessionExitSaveTask = nil
            guard saved else {
                self.logAutomation(
                    "editor_session_exit_save_failed",
                    fields: [
                        "source": .string(source),
                        "status": .string("blocked")
                    ]
                )
                self.pendingExitRequestSource = nil
                return
            }
            self.exitEditorSession()
        }
    }
}
