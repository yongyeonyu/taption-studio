import Foundation

/// Build provenance surfaced in the diagnostics log header so a captured log can
/// be tied to the exact source it was built from. `commitSHA` is the source pin
/// updated on every substantive push (the branch has no build-phase git script) and
/// is INFORMATIONAL ONLY. `buildTag` is NOT a hand-updated source string: it is
/// composed at read time from the compiled artifact's own version/build number and
/// the artifact-injected commit SHA, so it can never drift out of sync with the
/// build the way a manually bumped label did (rev14 shipped a binary whose literal
/// still read "rev13"). The authoritative exact-SHA identity is `compiledCommitSHA`.
enum BuildInfo {
    /// Short git SHA of the branch tip this source was last synced to. Updated on
    /// each substantive push. INFORMATIONAL ONLY: a source constant can never equal
    /// the commit that changes it (its own hash depends on this file's bytes), so it
    /// is NOT on the exact-SHA acceptance path. The authoritative compiled identity
    /// is `compiledCommitSHA`, injected into the built artifact at build time.
    static let commitSHA = "e0330e347"

    /// Human-readable build generation tag. ARTIFACT-DERIVED and generic so it can
    /// never drift out of sync with the build the way a hand-typed revision string
    /// does: rev14 shipped a binary whose literal still read "rev13". It is composed
    /// from the compiled artifact's own version / build number (read from the bundle
    /// Info.plist) and the short form of the artifact-injected commit SHA — NOT the
    /// `commitSHA` source pin above, and never a manually bumped revision label. It
    /// is therefore identity evidence, not an acceptance signal (the exact-SHA gate
    /// still binds `compiledCommitSHA`).
    static var buildTag: String {
        let shortSHA = compiledCommitSHA.isEmpty
            ? "unstamped"
            : String(compiledCommitSHA.prefix(9))
        return "Taption \(AppVersion.bundleShortVersion) (\(AppVersion.bundleBuildNumber)) \(shortSHA)"
    }

    /// Date this build tag was set (yyyy-MM-dd), for quick staleness checks.
    static let sourceDate = "2026-07-22"

    /// The EXACT full git HEAD injected into the built app artifact's Info.plist at
    /// build time via the `TAPTION_BUILD_COMMIT_SHA` build setting
    /// (`Taption/Info.plist` → `TaptionBuildCommitSHA`). This is read from the
    /// compiled bundle, so it is independent of the `commitSHA` source pin above and
    /// of the runner's `git rev-parse HEAD` manifest expectation. A stale binary
    /// (built from a parent SHA) carries that parent's injected value and fails the
    /// analyzer's exact-SHA gate. Empty when a build did not inject it — which also
    /// fails the gate, so an unstamped binary can never masquerade as current.
    static var compiledCommitSHA: String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "TaptionBuildCommitSHA") as? String else {
            return ""
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
