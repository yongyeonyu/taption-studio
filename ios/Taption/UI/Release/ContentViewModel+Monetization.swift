import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        nonisolated static func launchInterstitialEnvironmentForStart(environment: [String: String]) -> [String: String] {
            guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
                return environment
            }

            var launchEnvironment = environment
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
    
        func updateMonetizationState(_ newState: MonetizationState) {
            baseMonetizationState = newState
            let resolvedState = monetizationManager.resolvedState(from: newState)
            refreshFeatureAccessSnapshot()
            guard monetizationState != resolvedState else { return }
            monetizationState = resolvedState
            refreshFeatureAccessSnapshot()
            refreshLaunchInterstitialBlocking(environment: appEnvironment.environment)
            let adDecision = srtExportAdDecision
            logAutomation(
                "purchase_state_changed",
                fields: [
                    "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                    "state": .string(resolvedState.removeAdsStatus.rawValue),
                    "source": .string(resolvedState.source.rawValue),
                    "purchase_state": .string(resolvedState.purchaseStateForLogging),
                    "ads_removed": .bool(resolvedState.removesAds),
                    "srt_export_ad_required": .bool(adDecision.shouldShowAd),
                    "srt_export_ad_format": .string(adDecision.format.rawValue),
                    "status": .string("ok")
                ]
            )
        }
    
        var surfaceMode: ProductSurfaceMode {
            productManager.surfaceMode
        }
    
        func updateInternalProductSurfaceMode(_ mode: ProductSurfaceMode) {
            guard appEnvironment.isInternalBuild else { return }
            productManager.updateSurfaceMode(mode)
            applyInternalBuildConfigurationChange(status: "product_surface_updated")
        }
    
        func updateInternalAccessMode(_ mode: InternalAccessMode) {
            guard appEnvironment.isInternalBuild else { return }
            monetizationManager.updateAccessMode(mode)
            applyInternalBuildConfigurationChange(status: "access_mode_updated")
        }
    
        func resetInternalBuildConfiguration() {
            guard appEnvironment.isInternalBuild else { return }
            productManager.resetToChannelDefaults()
            monetizationManager.resetToChannelDefaults()
            let newSettings = editorInterfaceSettings.updatingVoiceInputLocaleIdentifier("ko-KR")
            applyEditorInterfaceSettings(newSettings)
            applyInternalBuildConfigurationChange(status: "reset")
        }

        func toggleAdminMode() {
            let nextMode = !(AppEnvironment.adminModeOverride ?? false)
            AppEnvironment.adminModeOverride = nextMode
            if nextMode {
                statusMessage = "Admin Mode Enabled"
            } else {
                statusMessage = "Admin Mode Disabled"
            }

            let resolvedState = monetizationManager.resolvedState(from: baseMonetizationState)
            monetizationState = resolvedState
            refreshFeatureAccessSnapshot()

            if !featureAccessSnapshot.voiceTools.isVisible {
                voiceInputSpeechSessionState = nil
                voiceInputLiveVADSessionState = nil
                voiceScriptState = VoiceScriptAuthoringState()
            }
        }
    
        func applyRemoveAdsStoreKitResult(
            _ result: RemoveAdsStoreKitResult,
            context: String = "manual",
            updatesStatusMessage: Bool = true
        ) {
            isPremiumPurchaseInProgress = false
            isPremiumRestoreInProgress = false
            if updatesStatusMessage || shouldShowPassiveRemoveAdsStatus(for: result) {
                statusMessage = removeAdsStatusMessage(for: result)
            }
            if monetizationState != result.monetizationState {
                updateMonetizationState(result.monetizationState)
            }
            if result.monetizationState.removesAds {
                requestedPremiumFeaturePrompt = nil
            }
    
            let adDecision = srtExportAdDecision
            logAutomation(
                "remove_ads_storekit_result",
                fields: [
                    "product_id": .string(result.productID),
                    "status": .string(result.status.rawValue),
                    "context": .string(context),
                    "message": .string(result.message),
                    "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                    "entitlement_state": .string(result.monetizationState.removeAdsStatus.rawValue),
                    "source": .string(result.monetizationState.source.rawValue),
                    "purchase_state": .string(result.monetizationState.purchaseStateForLogging),
                    "ads_removed": .bool(result.monetizationState.removesAds),
                    "srt_export_ad_required": .bool(adDecision.shouldShowAd),
                    "srt_export_ad_format": .string(adDecision.format.rawValue)
                ]
            )
    
            if context == "launch" {
                let launchEnvironment = Self.launchInterstitialEnvironmentForStart(
                    environment: appEnvironment.environment
                )
                scheduleLaunchInterstitialIfNeeded(
                    environment: launchEnvironment,
                    context: context
                )
                checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()
            }
        }
    
        func loadPremiumProductIfNeeded() {
            guard !previewMode, !didLoadPremiumProduct else { return }
            didLoadPremiumProduct = true
            let loadTask = removeAdsProductLoader()
            premiumProductLoadTask = Task { [weak self] in
                let result = await loadTask.value
                await MainActor.run {
                    self?.applyPremiumProductLoadResult(result)
                }
            }
        }
    
        func applyPremiumProductLoadResult(_ result: RemoveAdsStoreKitProductLoadResult) {
            if result.status == .productLoaded || premiumProductPresentation == .unavailable {
                premiumProductPresentation = result.product
            }
    
            logAutomation(
                "remove_ads_product_loaded",
                fields: [
                    "product_id": .string(result.product.productID),
                    "status": .string(result.status.rawValue),
                    "display_name": .string(result.product.displayName),
                    "display_price": .string(result.product.displayPrice),
                    "message": .string(result.message)
                ]
            )
        }
    
        func startRemoveAdsTransactionUpdatesIfNeeded() {
            guard !previewMode, !didStartRemoveAdsTransactionUpdates else { return }
            didStartRemoveAdsTransactionUpdates = true
            logAutomation(
                "remove_ads_transaction_updates_started",
                fields: [
                    "product_id": .string(RemoveAdsStoreKitProduct.productID),
                    "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                    "status": .string("listening")
                ]
            )
    
            let updates = removeAdsTransactionUpdates
            removeAdsTransactionUpdatesTask = Task { [weak self] in
                for await result in updates() {
                    self?.applyRemoveAdsStoreKitResult(
                        result,
                        context: "transaction_update",
                        updatesStatusMessage: false
                    )
                }
            }
        }
    
        func restoreRemoveAdsEntitlementIfNeeded() {
            guard !previewMode, !didRequestRemoveAdsEntitlementRestore else { return }
            didRequestRemoveAdsEntitlementRestore = true
            logAutomation(
                "remove_ads_entitlement_restore_started",
                fields: [
                    "product_id": .string(RemoveAdsStoreKitProduct.productID),
                    "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                    "context": .string("launch"),
                    "status": .string("started")
                ]
            )
    
            let restoreTask = removeAdsEntitlementRestorer()
            removeAdsEntitlementRestoreTask = Task { [weak self] in
                let result = await restoreTask.value
                self?.applyRemoveAdsStoreKitResult(
                    result,
                    context: "launch",
                    updatesStatusMessage: false
                )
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
                    self?.checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()
                }
            }
        }
    
        func resolveLaunchInterstitialOrdering() {
            isLaunchInterstitialBlocking = false
            didResolveLaunchInterstitialOrdering = true
        }
    
        func checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady() {
            guard didResolveLaunchInterstitialOrdering,
                  !isLaunchInterstitialBlocking else {
                return
            }
            checkSubtitleAutosaveRecoveryIfNeeded()
        }
    
    nonisolated static func shouldAutoRestoreRemoveAdsEntitlementOnLaunch(
        environment: [String: String]
    ) -> Bool {
    #if DEBUG
            if let rawValue = environment["AISS_DEBUG_AUTO_RESTORE_PREMIUM_ON_LAUNCH"]?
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
    
            return environment["XCTestConfigurationFilePath"] != nil
    #else
            return true
    #endif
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
    
        func purchaseRemoveAdsEntitlement() {
            guard !isPremiumPurchaseInProgress else { return }
            loadPremiumProductIfNeeded()
            isPremiumPurchaseInProgress = true
            statusMessage = "Starting purchase..."
            Task { [weak self] in
                guard let self else { return }
                let purchaseTask = self.removeAdsEntitlementPurchaser()
                let result = await purchaseTask.value
                await MainActor.run { [weak self] in
                    self?.applyRemoveAdsStoreKitResult(result, context: "manual_purchase")
                }
            }
        }
    
        func restoreRemoveAdsEntitlement() {
            guard !isPremiumRestoreInProgress else { return }
            isPremiumRestoreInProgress = true
            statusMessage = "Restoring purchase..."
            Task { [weak self] in
                guard let self else { return }
                let restoreTask = self.removeAdsPurchaseRestorer()
                let result = await restoreTask.value
                await MainActor.run { [weak self] in
                    self?.applyRemoveAdsStoreKitResult(result, context: "manual_restore")
                }
            }
        }
    
        func dismissRequestedPremiumFeaturePrompt() {
            requestedPremiumFeaturePrompt = nil
        }
    
        func requestPremiumFeaturePrompt(_ feature: PremiumFeature) {
            requestedPremiumFeaturePrompt = feature
            loadPremiumProductIfNeeded()
        }
    
        func shouldShowPassiveRemoveAdsStatus(for result: RemoveAdsStoreKitResult) -> Bool {
            switch result.status {
            case .purchased, .restored, .revoked:
                return true
            case .productLoaded, .productUnavailable, .notPurchased, .pending, .userCancelled, .unverified, .failed:
                return false
            }
        }
    
        func removeAdsStatusMessage(for result: RemoveAdsStoreKitResult) -> String {
            switch result.status {
            case .purchased, .restored:
                return AppUIStrings.removeAdsPurchaseActiveMessage
            case .pending:
                return AppUIStrings.removeAdsPurchasePendingMessage
            case .userCancelled:
                return AppUIStrings.removeAdsPurchaseCancelledMessage
            case .notPurchased:
                return AppUIStrings.removeAdsPurchaseNotFoundMessage
            case .revoked:
                return AppUIStrings.removeAdsPurchaseRevokedMessage
            case .productLoaded:
                return AppUIStrings.purchaseStateRemoveAdsTitle
            case .productUnavailable:
                return AppUIStrings.removeAdsProductUnavailableMessage
            case .unverified, .failed:
                return AppUIStrings.removeAdsPurchaseFailedMessage
            }
        }
    
        func refreshFeatureAccessSnapshot() {
            let resolvedState = monetizationManager.resolvedState(from: baseMonetizationState)
            featureAccessSnapshot = FeatureAccessResolver.snapshot(
                productManager: productManager,
                monetizationState: resolvedState
            )
            internalBuildConfiguration = appEnvironment.isInternalBuild
                ? InternalBuildConfiguration(
                    productSurfaceMode: productManager.surfaceMode,
                    accessMode: monetizationManager.accessMode
                )
                : nil
        }
    
        func applyInternalBuildConfigurationChange(status: String) {
            let resolvedState = monetizationManager.resolvedState(from: baseMonetizationState)
            let effectiveStateChanged = monetizationState != resolvedState
            monetizationState = resolvedState
            refreshFeatureAccessSnapshot()
            if !featureAccessSnapshot.voiceTools.isVisible {
                voiceInputSpeechSessionState = nil
                voiceInputLiveVADSessionState = nil
                voiceScriptState = VoiceScriptAuthoringState()
            }
            statusMessage = AppUIStrings.internalSettingsAppliedMessage
            logAutomation(
                "internal_build_configuration_updated",
                fields: [
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "product_surface": .string(productManager.surfaceMode.rawValue),
                    "access_mode": .string(monetizationManager.accessMode.rawValue),
                    "purchase_state": .string(monetizationState.purchaseStateForLogging),
                    "effective_state_changed": .bool(effectiveStateChanged),
                    "status": .string(status)
                ]
            )
        }
    

}
