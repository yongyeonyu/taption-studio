import Foundation

// MARK: - Extension
extension ContentViewModel {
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
            guard appEnvironment.supportsInternalBuildControls else { return }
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
            guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: appEnvironment.environment) else {
                premiumProductPresentation = .unavailable
                return
            }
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
            guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: appEnvironment.environment) else {
                return
            }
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
            guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: appEnvironment.environment) else {
                return
            }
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

    nonisolated static func shouldAutoRestoreRemoveAdsEntitlementOnLaunch(
        environment: [String: String]
    ) -> Bool {
        guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: environment) else {
            return false
        }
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

        func purchaseRemoveAdsEntitlement() {
            guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: appEnvironment.environment) else {
                statusMessage = AppUIStrings.purchaseStateRemoveAdsTitle
                return
            }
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
            guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: appEnvironment.environment) else {
                statusMessage = AppUIStrings.purchaseStateRemoveAdsTitle
                return
            }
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
            guard FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: appEnvironment.environment) else {
                requestedPremiumFeaturePrompt = nil
                return
            }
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
