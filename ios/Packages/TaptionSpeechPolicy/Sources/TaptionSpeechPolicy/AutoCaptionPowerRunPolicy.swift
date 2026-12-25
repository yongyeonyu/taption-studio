/// Stable power-route vocabulary shared by the Auto Caption confirmation UI
/// and the runtime cut-analysis coordinator.
public enum AutoCaptionPowerRoute: String, Equatable, Sendable {
    case externalPower = "external_power"
    case battery
    case unknown
}

public struct AutoCaptionPowerRunAuthorization: Equatable, Sendable {
    public let route: AutoCaptionPowerRoute
    public let requestedCutPrecisionStep: Int
    public let effectiveCutPrecisionStep: Int

    public init(
        route: AutoCaptionPowerRoute,
        requestedCutPrecisionStep: Int,
        effectiveCutPrecisionStep: Int
    ) {
        self.route = route
        self.requestedCutPrecisionStep = requestedCutPrecisionStep
        self.effectiveCutPrecisionStep = effectiveCutPrecisionStep
    }

    public var requiresConfirmation: Bool {
        false
    }

    public var didClampCutPrecision: Bool {
        effectiveCutPrecisionStep != requestedCutPrecisionStep
    }

    public var allowsCutAnalysis: Bool {
        true
    }

    public var warnsBatteryModeForCutAnalysis: Bool {
        route != .externalPower
    }

    public var cutAnalysisBlockReason: String? {
        allowsCutAnalysis ? nil : "external_power_required"
    }
}

public enum AutoCaptionPowerRunPolicy {
    /// Recognition (including STT2) and Cut Analysis both run regardless of
    /// battery state so unreliable charger-state reporting never blocks work.
    /// Callers may show a non-blocking battery notice using
    /// `warnsBatteryModeForCutAnalysis`. The stored precision is never changed.
    public static func authorization(
        route: AutoCaptionPowerRoute,
        requestedCutPrecisionStep: Int
    ) -> AutoCaptionPowerRunAuthorization {
        let requested = min(max(requestedCutPrecisionStep, -10), 10)
        return AutoCaptionPowerRunAuthorization(
            route: route,
            requestedCutPrecisionStep: requested,
            effectiveCutPrecisionStep: requested
        )
    }
}
