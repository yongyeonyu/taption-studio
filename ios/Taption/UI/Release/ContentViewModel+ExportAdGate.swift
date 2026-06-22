import Foundation
import Combine

// MARK: - Export Ad Gate Extension
extension ContentViewModel {
    nonisolated static let exportAdGateDuplicateRetryDelayNanos: UInt64 = 650_000_000

    func continueSRTExportAfterAdGate() {
        continueSRTExport(afterChoosing: .save)
    }

    func continueSRTSaveAsAfterAdGate() {
        continueSRTExport(afterChoosing: .saveAs)
    }

    private func continueSRTExport(afterChoosing action: SRTSaveAction) {
        pendingSRTSaveAction = action
        guard let adRequest = pendingSRTExportAdRequest else {
            routeConfirmedSRTSave(action)
            return
        }
        showSRTExportAdRequest(adRequest)
    }

    func cancelSRTExportAdGate() {
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        pendingSRTExportAdRequest = nil
        srtExportAdGatePresentation = nil
        subtitleSpeakerSavePrompt = nil
        if let previousStatus = srtExportStatusBeforeRequest {
            statusMessage = previousStatus
        } else {
            statusMessage = AppUIStrings.srtExportAdGateCancelledMessage
        }
        srtExportStatusBeforeRequest = nil
        logAutomation(
            "srt_export_ad_gate_cancelled",
            fields: [
                "placement": .string(MonetizationAdPlacement.srtExport.rawValue),
                "status": .string("cancelled")
            ]
        )
    }

    func continueSubtitleVideoExportAfterAdGate() {
        guard let pending = pendingSubtitleVideoExportAdGate else {
            subtitleVideoExportAdGatePresentation = nil
            return
        }

        showSubtitleVideoExportAdRequest(pending.request)
    }

    func cancelSubtitleVideoExportAdGate() {
        pendingSubtitleVideoExportAdGate = nil
        subtitleVideoExportAdGatePresentation = nil
        statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
        logAutomation(
            "subtitle_video_export_ad_gate_cancelled",
            fields: [
                "placement": .string(MonetizationAdPlacement.subtitleVideoExport.rawValue),
                "status": .string("cancelled")
            ]
        )
    }

    func handleSubtitleVideoExportAdGateResult(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) {
        logAdAdapterResult(result, request: request)
        guard let pending = pendingSubtitleVideoExportAdGate else {
            subtitleVideoExportAdGatePresentation = nil
            return
        }
        if let sampleRequest = internalSampleFallbackRequestIfNeeded(after: result, request: request) {
            pendingSubtitleVideoExportAdGate = PendingSubtitleVideoExportAdGate(
                request: sampleRequest,
                styleSettings: pending.styleSettings,
                widthMode: pending.widthMode,
                customWidth: pending.customWidth
            )
            if let presentation = subtitleVideoExportAdGatePresentation {
                subtitleVideoExportAdGatePresentation = ExportAdGatePresentation(
                    placement: presentation.placement,
                    purchaseState: presentation.purchaseState,
                    format: presentation.format,
                    requiredWatchSeconds: presentation.requiredWatchSeconds,
                    adUnitID: sampleRequest.adUnit?.adUnitID ?? "",
                    changedSubtitleCount: presentation.changedSubtitleCount,
                    textChangeCount: presentation.textChangeCount,
                    timingChangeCount: presentation.timingChangeCount,
                    currentFilename: presentation.currentFilename,
                    saveAsFilename: presentation.saveAsFilename
                )
            }
            showSubtitleVideoExportAdRequest(sampleRequest)
            return
        }
        let shouldContinueWithoutAd = shouldContinueExportAfterUnavailableAd(result, request: request)
        guard result.adAllowedToContinue || shouldContinueWithoutAd else {
            statusMessage = AppUIStrings.subtitleVideoExportAdGateUnavailableMessage
            pendingSubtitleVideoExportAdGate = nil
            subtitleVideoExportAdGatePresentation = nil
            refreshPlaybackAfterExternalPresentation(reason: "subtitle_video_export_ad_gate_unavailable")
            return
        }

        pendingSubtitleVideoExportAdGate = nil
        subtitleVideoExportAdGatePresentation = nil
        if result.adAllowedToContinue {
            statusMessage = AppUIStrings.subtitleVideoExportAdGateCompletedMessage
        }
        refreshPlaybackAfterExternalPresentation(reason: "subtitle_video_export_ad_gate_completed")
        requestSubtitleVideoExport(
            styleSettings: pending.styleSettings,
            widthMode: pending.widthMode,
            customWidth: pending.customWidth,
            bypassesAdGate: true
        )
    }

    func handleSRTExportAdGateResult(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) {
        logAdAdapterResult(result, request: request)
        if let sampleRequest = internalSampleFallbackRequestIfNeeded(after: result, request: request) {
            pendingSRTExportAdRequest = sampleRequest
            if let presentation = srtExportAdGatePresentation {
                srtExportAdGatePresentation = ExportAdGatePresentation(
                    placement: presentation.placement,
                    purchaseState: presentation.purchaseState,
                    format: presentation.format,
                    requiredWatchSeconds: presentation.requiredWatchSeconds,
                    adUnitID: sampleRequest.adUnit?.adUnitID ?? "",
                    changedSubtitleCount: presentation.changedSubtitleCount,
                    textChangeCount: presentation.textChangeCount,
                    timingChangeCount: presentation.timingChangeCount,
                    currentFilename: presentation.currentFilename,
                    saveAsFilename: presentation.saveAsFilename
                )
            }
            showSRTExportAdRequest(sampleRequest)
            return
        }
        let shouldContinueWithoutAd = shouldContinueExportAfterUnavailableAd(result, request: request)
        guard result.adAllowedToContinue || shouldContinueWithoutAd else {
            statusMessage = AppUIStrings.srtExportAdGateUnavailableMessage
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            pendingSRTExportAdRequest = nil
            srtExportAdGatePresentation = nil
            srtExportStatusBeforeRequest = nil
            subtitleSpeakerSavePrompt = nil
            refreshPlaybackAfterExternalPresentation(reason: "srt_export_ad_gate_unavailable")
            return
        }

        if result.adAllowedToContinue {
            statusMessage = AppUIStrings.srtExportAdGateCompletedMessage
        }
        setPendingSRTSaveAdRequirement(false)
        pendingSRTExportAdRequest = nil
        srtExportAdGatePresentation = nil
        refreshPlaybackAfterExternalPresentation(reason: "srt_export_ad_gate_completed")
        routeConfirmedSRTSave(pendingSRTSaveAction ?? .save)
    }

    func showSRTExportAdRequest(_ request: AdMobAdapterRequest) {
        if request.adUnit?.provider == .placeholder {
            let result = PlaceholderAdMobAdapter.immediateShowResult(for: request)
            handleSRTExportAdGateResult(result, request: request)
            return
        }

        Task { [weak self] in
            guard let self else { return }
            let result = await self.showExportAdGateFullScreenAdRequest(request)
            self.handleSRTExportAdGateResult(result, request: request)
        }
    }

    func showSubtitleVideoExportAdRequest(_ request: AdMobAdapterRequest) {
        if request.adUnit?.provider == .placeholder {
            let result = PlaceholderAdMobAdapter.immediateShowResult(for: request)
            handleSubtitleVideoExportAdGateResult(result, request: request)
            return
        }

        Task { [weak self] in
            guard let self else { return }
            let result = await self.showExportAdGateFullScreenAdRequest(request)
            self.handleSubtitleVideoExportAdGateResult(result, request: request)
        }
    }

    func showExportAdGateFullScreenAdRequest(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        var result = await showFullScreenAdRequest(request)
        guard Self.isDuplicateFullScreenAdResult(result) else {
            return result
        }

        logAutomation(
            "export_ad_gate_duplicate_retry_requested",
            fields: [
                "placement": .string(request.placement.rawValue),
                "purchase_state": .string(request.purchaseState),
                "ad_format": .string(request.format.rawValue),
                "context": .string(request.context),
                "status": .string(result.status.rawValue)
            ]
        )
        try? await Task.sleep(nanoseconds: Self.exportAdGateDuplicateRetryDelayNanos)
        result = await showFullScreenAdRequest(request)
        return result
    }

    func internalSampleFallbackRequestIfNeeded(
        after result: AdMobAdapterResult,
        request: AdMobAdapterRequest,
        fallbackEventName: String = "export_ad_gate_internal_sample_fallback_requested"
    ) -> AdMobAdapterRequest? {
        guard appEnvironment.supportsInternalBuildControls,
              !Self.isDuplicateFullScreenAdResult(result),
              (result.status == .unavailable || result.status == .failed),
              request.shouldShowAd,
              let adUnit = request.adUnit,
              adUnit.provider == .admob,
              !adUnit.isTestUnit else {
            return nil
        }

        let sampleAdUnitID: String
        switch request.format {
        case .shortInterstitial:
            sampleAdUnitID = AdMobRuntimeConfiguration.sampleInterstitialAdUnitID
        case .rewardedThirtySeconds:
            sampleAdUnitID = AdMobRuntimeConfiguration.sampleRewardedExportAdUnitID
        case .none, .banner:
            return nil
        }

        let sampleUnit = AdMobAdapterAdUnit(
            placement: request.placement,
            format: request.format,
            adUnitID: sampleAdUnitID,
            provider: .admob,
            isTestUnit: true
        )
        let sampleRequest = AdMobAdapterRequest(
            decision: MonetizationAdDecision(
                placement: request.placement,
                purchaseState: request.purchaseState,
                shouldShowAd: request.shouldShowAd,
                format: request.format,
                requiredWatchSeconds: request.requiredWatchSeconds,
                reason: "internal_sample_fallback"
            ),
            adUnit: sampleUnit,
            context: request.context
        )
        logAutomation(
            fallbackEventName,
            fields: [
                "placement": .string(request.placement.rawValue),
                "purchase_state": .string(request.purchaseState),
                "ad_format": .string(request.format.rawValue),
                "live_ad_unit_id": .string(adUnit.adUnitID),
                "sample_ad_unit_id": .string(sampleAdUnitID),
                "status": .string(result.status.rawValue),
                "context": .string(request.context)
            ]
        )
        return sampleRequest
    }

    func shouldContinueExportAfterUnavailableAd(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) -> Bool {
        guard !Self.isDuplicateFullScreenAdResult(result) else {
            logAutomation(
                "export_ad_gate_duplicate_not_bypassed",
                fields: [
                    "placement": .string(request.placement.rawValue),
                    "purchase_state": .string(request.purchaseState),
                    "ad_format": .string(request.format.rawValue),
                    "context": .string(request.context),
                    "status": .string(result.status.rawValue)
                ]
            )
            return false
        }
        guard result.status == .unavailable || result.status == .failed else {
            return false
        }

        logAutomation(
            "export_ad_gate_fallback_used",
            fields: [
                "placement": .string(request.placement.rawValue),
                "purchase_state": .string(request.purchaseState),
                "ad_format": .string(request.format.rawValue),
                "provider": .string(result.provider.rawValue),
                "status": .string(result.status.rawValue),
                "context": .string(request.context)
            ]
        )
        return true
    }
}
