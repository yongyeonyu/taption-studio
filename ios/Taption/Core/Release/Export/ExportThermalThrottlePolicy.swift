import Foundation

/// Mid-export thermal throttle decision (P1). Today `thermalState` is consulted
/// only at export START (to pick a preset in `BurnedSubtitleVideoEncodingPolicy`);
/// the per-frame encode loops (`SubtitleVideoExportRenderer`,
/// `BurnedSubtitleVideoExportRenderer`) never re-check it, so a hot device keeps
/// hammering the hardware encoder — against the ★always-120Hz / thermal-first
/// invariant. This pure policy is consulted inside the frame loop to pace or
/// pause encoding as heat rises; the actual sleep/observe wiring is the app
/// integration (Dex).
public nonisolated enum ExportThermalThrottleDecision: Equatable, Sendable {
    /// Encode at full speed.
    case proceed
    /// Pace the loop by sleeping this long between frames to shed heat.
    case slow(interFrameDelaySec: Double)
    /// Hard-pause encoding until the device cools below the pause threshold.
    case pause
}

public nonisolated enum ExportThermalThrottlePolicy {
    public nonisolated struct Tuning: Sendable {
        /// Inter-frame delay at `.serious` (or low-power) — modest pacing.
        public var seriousDelaySec: Double = 0.05
        /// Inter-frame delay when only low-power mode is active (not hot).
        public var lowPowerDelaySec: Double = 0.02
        public init() {}
    }

    /// The throttle decision for the current device state. `.critical` pauses,
    /// `.serious` paces, low-power mode paces mildly, otherwise proceed.
    public static func decision(
        thermalState: ProcessInfo.ThermalState,
        lowPowerModeEnabled: Bool,
        tuning: Tuning = Tuning()
    ) -> ExportThermalThrottleDecision {
        switch thermalState {
        case .critical:
            return .pause
        case .serious:
            return .slow(
                interFrameDelaySec: sanitizedDelay(
                    tuning.seriousDelaySec,
                    fallback: Tuning().seriousDelaySec
                )
            )
        case .fair, .nominal:
            return lowPowerModeEnabled
                ? .slow(
                    interFrameDelaySec: sanitizedDelay(
                        tuning.lowPowerDelaySec,
                        fallback: Tuning().lowPowerDelaySec
                    )
                )
                : .proceed
        @unknown default:
            // Unknown future states: pace conservatively rather than assume cool.
            return .slow(
                interFrameDelaySec: sanitizedDelay(
                    tuning.seriousDelaySec,
                    fallback: Tuning().seriousDelaySec
                )
            )
        }
    }

    /// After a `.pause`, resume only once the device is no longer `.critical`
    /// (it then resumes into `.slow` at `.serious`, or `.proceed` when cool).
    public static func canResumeFromPause(thermalState: ProcessInfo.ThermalState) -> Bool {
        thermalState != .critical
    }

    /// Whether the render loop should apply the decision on this frame. Checking
    /// every frame is cheap, but callers may sample every N frames to bound
    /// overhead; a decision that isn't `.proceed` is always honored.
    public static func shouldEvaluate(frameIndex: Int, sampleEvery: Int) -> Bool {
        guard sampleEvery > 1 else { return true }
        return frameIndex % sampleEvery == 0
    }

    private static func sanitizedDelay(_ delay: Double, fallback: Double) -> Double {
        guard delay.isFinite, delay > 0 else { return fallback }
        return delay
    }
}
