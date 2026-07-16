import Foundation

/// Release-train gating for features that ship code-complete but stay hidden
/// until their scheduled public release.
///
/// This registry is deliberately separate from the two gates that already
/// exist in the app:
///   • `ProductSurfaceMode` (`.release` / `.beta`) — a build-wide beta-tools
///     switch resolved by `ProductSurfaceGatingPolicy`. It flips *all* beta
///     tooling together.
///   • `FeatureAccessResolver` / `MonetizationState` — paywall access
///     (hidden / disabled / upsell / enabled).
///
/// `FeatureAvailability` is finer-grained than the beta switch: it lets
/// individual large features open **sequentially** across releases. The first
/// public release exposes only the current stable feature set plus bug fixes;
/// newer large features (Subtitle Learning, Batch Studio, text-to-speech, …)
/// land compiled-but-hidden and are opened one release at a time by editing
/// this single file.
///
/// Contract: gate a feature's **UI entry point only** — keep the
/// implementation compiled and reachable so that opening a feature is a
/// one-line flag flip, never a code change.
nonisolated enum FeatureAvailability {

    /// A capability whose UI entry point is gated by the release train.
    ///
    /// Add a case here (and to the per-channel table in `enabledFeatures(on:)`)
    /// when a phase lands a large feature that should ship hidden. Raw values
    /// are stable identifiers suitable for telemetry / persistence keys, so do
    /// not rename them once shipped.
    enum Feature: String, CaseIterable, Sendable {
        /// Per-language caption policy training, correction-rule editing, and
        /// bilingual export prep. Currently exposed in the release Settings UI.
        case subtitleLearning

        /// Folder batch transcription queue (Phase 10). Pre-declared so the
        /// registry encodes the sequential-open plan; wired when the feature
        /// lands.
        case batchStudio

        /// Text-to-speech synthesis. Pre-declared; wired when the feature lands.
        case textToSpeech
    }

    /// The release train a build targets.
    enum ReleaseChannel: String, CaseIterable, Sendable {
        /// First public release: current stable features only.
        case publicRelease

        /// Internal builds: every gated feature is visible so QA / on-device
        /// verification can exercise hidden work before it opens publicly.
        case internalPreview
    }

    /// Channel resolved once per process. Internal builds preview every gated
    /// feature; release builds get the shipping set. Computed once via
    /// `static let` so the environment/bundle probe never runs on a view body.
    static let activeChannel: ReleaseChannel =
        resolvedChannel(isInternalBuild: AppEnvironment.current.supportsInternalBuildControls)

    /// Pure channel resolver — exposed for callers that already hold the
    /// environment and for tests, so the mapping can be verified without
    /// touching process state.
    nonisolated static func resolvedChannel(isInternalBuild: Bool) -> ReleaseChannel {
        isInternalBuild ? .internalPreview : .publicRelease
    }

    /// Whether `feature`'s UI entry point should be exposed on `channel`
    /// (defaults to the resolved `activeChannel`). UI entry points call this;
    /// a `false` result hides the entry point while the code stays compiled.
    nonisolated static func isEnabled(
        _ feature: Feature,
        on channel: ReleaseChannel = activeChannel
    ) -> Bool {
        enabledFeatures(on: channel).contains(feature)
    }

    /// The flag table. Features present in the returned set are exposed on
    /// `channel`; absent features are hidden (implementation retained).
    ///
    /// To open a feature for the next release, add its case to
    /// `.publicRelease`. To gate one that currently ships, remove it.
    nonisolated static func enabledFeatures(on channel: ReleaseChannel) -> Set<Feature> {
        switch channel {
        case .publicRelease:
            // First public release = current stable features + bug fixes only.
            // Owner confirmed the D2 proposal (2026-07-16): Subtitle Learning is
            // gated OFF for the first release — UI entry point hidden only, its
            // implementation and background policy / post-recognition auto-
            // correction stay compiled and active. It remains visible on
            // `.internalPreview` for QA, and opens publicly by adding
            // `.subtitleLearning` back here. New large features stay OFF until
            // sequentially opened in later releases.
            return []
        case .internalPreview:
            return Set(Feature.allCases)
        }
    }
}
