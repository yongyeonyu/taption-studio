import Foundation

/// The single source of truth for timeline-interaction frame budgets.
///
/// Design note (owner 2026-07-25, "240Hz 예산으로 더 타이트하게"):
///
/// Deriving the budget from `PlaybackRefreshClock.supportedDisplayFPS()` alone
/// is the wrong contract for interaction work. `supportedDisplayFPS()` answers
/// "how often can this panel present a new image" — on the shipping iPad that is
/// 120 Hz, so a display-derived budget would relax back to 8.333 ms and the
/// tightening the owner asked for would silently disappear on the only device
/// that matters.
///
/// So the interaction target is an **explicit policy constant** (`targetRefreshHz`),
/// and the display rate may only ever make the budget *tighter*, never looser:
///
///     budgetHz = max(targetRefreshHz, normalizedDisplayFPS)
///
/// Consequences that are deliberate:
/// - iPad (120 Hz display): budget is 4.166 ms — half a display frame. Input is
///   sampled at 240 Hz by the digitizer, so half-frame work leaves room for the
///   coalesced sample that lands between two vsyncs.
/// - A future 240 Hz panel: `max` keeps 4.166 ms (one display frame).
/// - A 60 Hz panel: the budget stays 4.166 ms. A slow display is not a licence
///   for slow interaction code; it only changes what is *visible*, not what is
///   responsive.
///
/// `displayFrameMilliseconds` remains available for gates that genuinely mean
/// "one presented frame" (dropped-frame accounting), and `stallMilliseconds`
/// marks the point where a gap is a user-visible stutter rather than a miss.
nonisolated enum InteractionFrameBudgetPolicy {
    /// Explicit interaction target. Not derived from the panel refresh rate.
    static let targetRefreshHz = 240

    /// A gap at or beyond this is a visible stutter, not a missed frame.
    static let stallRefreshHz = 30

    /// Physical acceptance panel used by the Tier-B device matrix.
    static let visiblePresentationRefreshHz = 120

    /// Budget in Hz for the current display, never looser than the target.
    static func budgetHz(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> Int {
        let normalizedDisplay = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        let normalizedTarget = max(1, targetHz)
        return max(normalizedTarget, normalizedDisplay)
    }

    /// The p95 interaction budget: 4.166 ms at the 240 Hz target.
    static func budgetMilliseconds(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> Double {
        milliseconds(perSecondRate: budgetHz(displayFPS: displayFPS, targetHz: targetHz))
    }

    /// One presented frame on the current panel: 8.333 ms at 120 Hz. Use this
    /// only where the assertion really is "the panel could not show it".
    static func displayFrameMilliseconds(
        displayFPS: Int = visiblePresentationRefreshHz
    ) -> Double {
        milliseconds(perSecondRate: PlaybackRefreshClock.normalizedDisplayFPS(displayFPS))
    }

    /// Canonical Tier-B p95/over-budget boundary: 8.333 ms at 120 Hz.
    static var visiblePresentationMilliseconds: Double {
        milliseconds(perSecondRate: visiblePresentationRefreshHz)
    }

    /// The visible-stutter boundary used as the `max` gate: 33.33 ms.
    static var stallMilliseconds: Double {
        milliseconds(perSecondRate: stallRefreshHz)
    }

    /// Diagnostic provenance so a log row proves how its budget was derived
    /// instead of carrying a bare number.
    static func budgetSource(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> String {
        let normalizedDisplay = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        return max(1, targetHz) >= normalizedDisplay
            ? "interaction_target_hz"
            : "display_refresh_hz"
    }

    private static func milliseconds(perSecondRate rate: Int) -> Double {
        1_000.0 / Double(max(1, rate))
    }
}
