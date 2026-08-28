import Foundation

/// Central internal-channel gate for Help-screenshot and physical-test
/// force-state seams.
/// (DEX-171 / DEX-173 / DEX-176). Every seam that drives a production view into a
/// mid-gesture or live-result state purely so an automated Help capture can reach
/// it routes its flag read through here, so the gating is single-source and
/// unit-testable.
///
/// App Store inertness is guaranteed by refusing every flag unless the running
/// build is on the internal channel. Individual call sites may remain DEBUG-only
/// or opt into signed-Release physical automation without exposing the seam to a
/// shipping App Store build.
nonisolated enum HelpScreenshotForceState {
    /// Whether Help-screenshot force-state seams may activate at all. Mirrors the
    /// scenario runner's `appEnvironment.channel == .internalBuild` gate.
    static var isChannelEligible: Bool {
        AppEnvironment.current.channel == .internalBuild
    }

    /// A boolean `AISS_FORCE_*` seam flag (`=1`), gated on the internal channel.
    static func isEnabled(
        _ key: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        channelEligible: Bool = HelpScreenshotForceState.isChannelEligible
    ) -> Bool {
        guard channelEligible else { return false }
        return environment[key] == "1"
    }

    /// A string-valued seam flag (e.g. a tab name), gated on the internal channel.
    /// Returns the trimmed value only when eligible and non-empty, else `nil`.
    static func value(
        _ key: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        channelEligible: Bool = HelpScreenshotForceState.isChannelEligible
    ) -> String? {
        guard channelEligible else { return nil }
        guard let raw = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        return raw
    }
}
