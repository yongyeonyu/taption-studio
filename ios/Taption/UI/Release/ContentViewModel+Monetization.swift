import Foundation

// MARK: - Entitlement / internal-build configuration
//
// The paid-upfront app has no ads and no in-app purchases, so there is no
// purchase, restore, or upsell flow. Entitlement always resolves to fully
// entitled; the internal-build surface/access controls are retained as
// diagnostics only.
extension ContentViewModel {
        func updateMonetizationState(_ newState: MonetizationState) {
            baseMonetizationState = newState
            let resolvedState = monetizationManager.resolvedState(from: newState)
            refreshFeatureAccessSnapshot()
            guard monetizationState != resolvedState else { return }
            monetizationState = resolvedState
            refreshFeatureAccessSnapshot()
            logAutomation(
                "entitlement_state_changed",
                fields: [
                    "is_entitled": .bool(resolvedState.isEntitled),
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
                    "is_entitled": .bool(monetizationState.isEntitled),
                    "effective_state_changed": .bool(effectiveStateChanged),
                    "status": .string(status)
                ]
            )
        }
}
