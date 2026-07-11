import Foundation

/// Build provenance surfaced in the diagnostics log header so a captured log can
/// be tied to the exact source it was built from. `commitSHA` / `buildTag` are
/// updated on every substantive push (the branch has no build-phase git script),
/// so if a log shows an old tag the device is running a stale build.
enum BuildInfo {
    /// Short git SHA of the branch tip this source was last synced to. Updated on
    /// each substantive push.
    static let commitSHA = "c2e75c1"

    /// Human-readable build generation tag (bumped every substantive push). Lets
    /// the owner confirm at a glance whether the installed build is current.
    static let buildTag = "managed cache cleanup and caption progress proof"

    /// Date this build tag was set (yyyy-MM-dd), for quick staleness checks.
    static let sourceDate = "2026-07-12"
}
