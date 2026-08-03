import Foundation

/// Deterministic work and presentation budgets shared by input, diagnostics
/// and validation callers. Device display reads remain in the app adapter.
public enum InteractionFrameBudgetPolicy {
    public static let targetRefreshHz = 240
    public static let stallRefreshHz = 30
    public static let visiblePresentationRefreshHz = 120

    public static func budgetHz(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> Int {
        let normalizedDisplay = PlaybackRefreshRatePolicy.normalizedDisplayFPS(displayFPS)
        return max(max(1, targetHz), normalizedDisplay)
    }

    public static func budgetMilliseconds(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> Double {
        milliseconds(perSecondRate: budgetHz(displayFPS: displayFPS, targetHz: targetHz))
    }

    public static func displayFrameMilliseconds(
        displayFPS: Int = visiblePresentationRefreshHz
    ) -> Double {
        milliseconds(
            perSecondRate: PlaybackRefreshRatePolicy.normalizedDisplayFPS(displayFPS)
        )
    }

    public static var visiblePresentationMilliseconds: Double {
        milliseconds(perSecondRate: visiblePresentationRefreshHz)
    }

    public static var stallMilliseconds: Double {
        milliseconds(perSecondRate: stallRefreshHz)
    }

    public static func budgetSource(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> String {
        let normalizedDisplay = PlaybackRefreshRatePolicy.normalizedDisplayFPS(displayFPS)
        return max(1, targetHz) >= normalizedDisplay
            ? "interaction_target_hz"
            : "display_refresh_hz"
    }

    private static func milliseconds(perSecondRate rate: Int) -> Double {
        1_000.0 / Double(max(1, rate))
    }
}
