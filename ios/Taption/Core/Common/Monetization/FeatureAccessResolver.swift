import Foundation

enum FeatureAccessState: String, Equatable, Sendable {
    case hidden
    case disabled
    case upsell
    case enabled

    var isVisible: Bool {
        self != .hidden
    }
}

struct FeatureAccess: Equatable, Sendable {
    let state: FeatureAccessState

    static let hidden = FeatureAccess(state: .hidden)
    static let disabled = FeatureAccess(state: .disabled)
    static let upsell = FeatureAccess(state: .upsell)
    static let enabled = FeatureAccess(state: .enabled)

    var isVisible: Bool { state.isVisible }
    var isEnabled: Bool { state == .enabled || state == .upsell }
    var isUnlocked: Bool { state == .enabled }
}

struct FeatureAccessSnapshot: Equatable, Sendable {
    let internalSettings: FeatureAccess
    let voiceTools: FeatureAccess
    let finalCutProjectExport: FeatureAccess
    let lumaTools: FeatureAccess
    let videoWithSubtitlesExport: FeatureAccess
    let customFontImport: FeatureAccess
    let speakerSettings: FeatureAccess
    let iconAlignment: FeatureAccess
}

enum FeatureAccessResolver {
    @MainActor
    static func resolve(
        _ feature: ProductFeature,
        productManager: ProductManager,
        monetizationState: MonetizationState
    ) -> FeatureAccess {
        guard productManager.isFeatureVisible(feature) else {
            return .hidden
        }

        switch feature {
        case .internalSettings:
            return .enabled
        case .voiceTools,
             .finalCutProjectExport,
             .lumaTools,
             .videoWithSubtitlesExport,
             .customFontImport,
             .speechRecognition,
             .subtitleVideoExport:
            return monetizationState.isEntitled ? .enabled : .upsell
        case .speakerSettings:
            return ProductSurfaceGatingPolicy.exposesBetaTools(productManager.surfaceMode)
                ? .enabled
                : (monetizationState.isEntitled ? .enabled : .upsell)
        case .iconAlignment:
            return .enabled
        }
    }

    @MainActor
    static func snapshot(
        productManager: ProductManager,
        monetizationState: MonetizationState
    ) -> FeatureAccessSnapshot {
        FeatureAccessSnapshot(
            internalSettings: resolve(.internalSettings, productManager: productManager, monetizationState: monetizationState),
            voiceTools: resolve(.voiceTools, productManager: productManager, monetizationState: monetizationState),
            finalCutProjectExport: resolve(.finalCutProjectExport, productManager: productManager, monetizationState: monetizationState),
            lumaTools: resolve(.lumaTools, productManager: productManager, monetizationState: monetizationState),
            videoWithSubtitlesExport: resolve(.videoWithSubtitlesExport, productManager: productManager, monetizationState: monetizationState),
            customFontImport: resolve(.customFontImport, productManager: productManager, monetizationState: monetizationState),
            speakerSettings: resolve(.speakerSettings, productManager: productManager, monetizationState: monetizationState),
            iconAlignment: resolve(.iconAlignment, productManager: productManager, monetizationState: monetizationState)
        )
    }
}
