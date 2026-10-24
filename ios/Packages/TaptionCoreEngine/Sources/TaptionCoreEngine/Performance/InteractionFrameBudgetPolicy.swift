import Foundation

/// Deterministic work and presentation budgets shared by input, diagnostics
/// and validation callers. Device display reads remain in the app adapter.
///
/// ## Contract (decision 2026-10-24, Q3 = A)
///
/// The budget is a **time contract in milliseconds**, not an observed refresh
/// rate. `targetRefreshHz` is a design target, not a claim about the hardware.
///
/// - `budgetMilliseconds()` = 1000 / 240 ≈ **4.167 ms** — the synchronous work
///   budget for one interaction frame. This stays 4.167 ms even on a 120 Hz
///   display, because it bounds how long the app may hold the main actor before
///   yielding; it is not a promise that the panel presents at 240 Hz.
/// - `visiblePresentationMilliseconds` = 1000 / 120 ≈ **8.333 ms** — the
///   presentation budget that a user can actually perceive on current hardware.
///
/// Measured evidence: iPad Pro 12.9" (6th gen) reports
/// `UIScreen.main.maximumFramesPerSecond = 120`, and the harness gate accepts
/// `>= 120`. Therefore "reached 240 Hz" must never be reported from a device
/// run; only the ms figures above are verifiable. See
/// `ios/Reports/DECISIONS/OPEN_QUESTIONS_2026-10-24.md` Q3.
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
