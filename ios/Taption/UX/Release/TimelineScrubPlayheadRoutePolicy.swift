import Foundation

/// PR20 D3/rev429: decides where an intermediate (non-interpolating) playhead
/// publish moves the timeline playhead — the retained `TimelineRenderSpine`
/// CALayer leaf or the legacy `localPlayheadFrame` SwiftUI `@State` — and whether
/// the legacy interpolating render clock must keep syncing.
///
/// During a global-canvas / scrub-preview drag the model republishes the preview
/// frame through `playTimePublisher` on every input. During playback it publishes
/// live position through the same publisher. The legacy path writes that frame
/// into `TimelineViewportCanvas.localPlayheadFrame` (`@State`) / advances the
/// legacy render clock, which re-evaluates the Canvas `body` — that body
/// invalidation is the ONLY visual playhead motion proven to render on device.
///
/// rev429 root-cause fix: the truth that gates all of this is the ACTUAL player
/// `isPlaying` and the ACTUAL `isScrubbing` (scrub-preview) state — never the
/// `followsPlaybackCentered` centered-follow *mode*. Centered-follow is a viewport
/// behavior, not playback; keying the interpolation on it froze the playhead in
/// non-centered overview / fit-to-view / read-only playback. The route now takes
/// explicit `isActuallyPlaying` + `isScrubbing`.
///
/// rev429 also gates the retained-leaf-only optimization behind
/// `retainedPlayheadPresentationProven`
/// (`TimelineRenderSpinePolicy.retainedPlayheadPresentationProven`, default OFF):
/// the retained CALayer may become the *sole* visible driver only once its
/// presentation position is executable-proofed moving on device. Until then the
/// proven SwiftUI `@State` invalidation and the legacy interpolating clock stay
/// live in every mode — "do not remove the only proven visual invalidation until
/// a retained CALayer is attached and its presentation position is proofed."
enum TimelineScrubPlayheadRoutePolicy {
    enum Route: Equatable {
        /// Move the retained CALayer playhead leaf only. Do NOT mutate
        /// `localPlayheadFrame`; the full Canvas body does not re-evaluate.
        case retainedSpineLeaf
        /// Commit the frame into `localPlayheadFrame` `@State` (the proven
        /// SwiftUI playhead invalidation). Triggers a Canvas body evaluation.
        case localStateCommit
    }

    /// The single playback-clock truth: the ACTUAL player `isPlaying`, gated by
    /// the ACTUAL scrub-preview state. A scrub-preview drag is never interpolating
    /// playback even if the player is technically still playing, because the
    /// finger owns the frame during the drag. Never derive this from
    /// `followsPlaybackCentered` (centered-follow mode is not playback).
    static func isInterpolatingPlayback(
        isActuallyPlaying: Bool,
        isScrubbing: Bool
    ) -> Bool {
        isActuallyPlaying && !isScrubbing
    }

    /// - Parameters:
    ///   - renderSpineEnabled: `TimelineRenderSpinePolicy.isEnabled` (A/B flag).
    ///   - isActuallyPlaying: the real player `isPlaying`.
    ///   - isScrubbing: the real scrub-preview drag state (`isPlayheadScrubbing`).
    ///   - retainedPlayheadPresentationProven:
    ///     `TimelineRenderSpinePolicy.retainedPlayheadPresentationProven`.
    static func route(
        renderSpineEnabled: Bool,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        retainedPlayheadPresentationProven: Bool
    ) -> Route {
        // While interpolating playback the interpolated render clock owns the
        // frame (its @Published interpolatedTime drives renderFrame), so no
        // per-publish @State commit is needed regardless of flag.
        if isInterpolatingPlayback(isActuallyPlaying: isActuallyPlaying, isScrubbing: isScrubbing) {
            return .retainedSpineLeaf
        }
        // Intermediate scrub-preview / paused publish. The retained CALayer leaf
        // may own the playhead — skipping the proven @State body invalidation —
        // ONLY when the spine is live AND its presentation position is
        // executable-proofed on device. Until then commit to @State so the proven
        // SwiftUI playhead keeps moving.
        if renderSpineEnabled && retainedPlayheadPresentationProven {
            return .retainedSpineLeaf
        }
        return .localStateCommit
    }

    /// Whether `TimelineViewportCanvas` should still call
    /// `TimelinePlaybackRenderClock.sync` for this publish.
    ///
    /// The legacy clock is a `@StateObject` whose `sync` mutates the
    /// `@Published interpolatedTime` anchor. That publish re-evaluates the Canvas
    /// body — expensive, but it is the proven visual playhead invalidation and the
    /// clock anchor that playback interpolation resumes from.
    ///
    /// Keep syncing during actual interpolating playback (the interpolating clock
    /// must run to advance the playhead in every mode) and for any
    /// non-interpolating scrub/paused publish UNLESS the retained CALayer is both
    /// live and executable-proofed. Skipping the sync before that proof is exactly
    /// what froze the drag/playhead on rev428.
    static func shouldSyncLegacyPlaybackRenderClock(
        renderSpineEnabled: Bool,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        retainedPlayheadPresentationProven: Bool
    ) -> Bool {
        if isInterpolatingPlayback(isActuallyPlaying: isActuallyPlaying, isScrubbing: isScrubbing) {
            return true
        }
        return !(renderSpineEnabled && retainedPlayheadPresentationProven)
    }
}
