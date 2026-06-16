import Foundation

nonisolated enum VoiceScriptNavigationTarget: Equatable, Sendable {
    case subtitleSegments
    case voiceScriptSegments
}

nonisolated enum ProductSurfaceGatingPolicy {
    nonisolated static func resolvedSurfaceMode(
        appEnvironment: AppEnvironment,
        storedSurfaceMode: ProductSurfaceMode?,
        isRunningTests: Bool
    ) -> ProductSurfaceMode {
        guard appEnvironment.isInternalBuild else {
            return .release
        }
        if let forced = appEnvironment.launchArguments.forcedProductSurfaceMode {
            return forced
        }
        if let storedSurfaceMode {
            return storedSurfaceMode
        }
        return isRunningTests ? .beta : .release
    }

    nonisolated static func exposesBetaTools(_ surfaceMode: ProductSurfaceMode) -> Bool {
        surfaceMode == .beta
    }

    nonisolated static func shouldShowFeature(
        _ feature: ProductFeature,
        surfaceMode: ProductSurfaceMode,
        isInternalBuild: Bool
    ) -> Bool {
        switch feature {
        case .internalSettings:
            return isInternalBuild
        case .voiceTools,
             .finalCutProjectExport,
             .lumaTools,
             .videoWithSubtitlesExport,
             .customFontImport,
             .speakerSettings,
             .speechRecognition,
             .subtitleVideoExport:
            return exposesBetaTools(surfaceMode)
        case .iconAlignment:
            return true
        }
    }

    nonisolated static func voiceScriptNavigationTarget(
        for surfaceMode: ProductSurfaceMode
    ) -> VoiceScriptNavigationTarget {
        exposesBetaTools(surfaceMode) ? .voiceScriptSegments : .subtitleSegments
    }

    nonisolated static func showsUHDControls(
        surfaceMode: ProductSurfaceMode,
        isPremiumActive: Bool
    ) -> Bool {
        exposesBetaTools(surfaceMode) || isPremiumActive
    }
}
