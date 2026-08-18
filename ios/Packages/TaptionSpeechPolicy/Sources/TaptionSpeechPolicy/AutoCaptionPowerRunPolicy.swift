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
        route != .externalPower
    }

    public var didClampCutPrecision: Bool {
        effectiveCutPrecisionStep != requestedCutPrecisionStep
    }
}

public enum AutoCaptionPowerRunPolicy {
    /// Battery and unknown routes may run recognition, but positive Cut Analysis
    /// precision is a powered-only mode. This is a one-run override: the stored
    /// preference remains untouched for the next externally powered run.
    public static func authorization(
        route: AutoCaptionPowerRoute,
        requestedCutPrecisionStep: Int
    ) -> AutoCaptionPowerRunAuthorization {
        let requested = min(max(requestedCutPrecisionStep, -10), 10)
        let effective = route == .externalPower
            ? requested
            : min(requested, 0)
        return AutoCaptionPowerRunAuthorization(
            route: route,
            requestedCutPrecisionStep: requested,
            effectiveCutPrecisionStep: effective
        )
    }
}
