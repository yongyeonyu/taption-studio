import Foundation

/// PR20 D3: decides where an intermediate (non-interpolating) playhead publish
/// moves the timeline playhead — the retained `TimelineRenderSpine` CALayer leaf
/// or the legacy `localPlayheadFrame` SwiftUI `@State`.
///
/// During a global-canvas / scrub-preview drag the model republishes the preview
/// frame through `playTimePublisher` on every input. The legacy path wrote that
/// frame into `TimelineViewportCanvas.localPlayheadFrame` (`@State`), which
/// re-evaluated the whole `TimelineViewportCanvas.body` per tick. When the
/// retained render spine is active the playhead already moves via a direct
/// CALayer transform from the single `TimelineRenderClock`, so the `@State`
/// write is redundant work: skip it so no full Canvas body evaluation runs per
/// input. The committed frame still lands in `localPlayheadFrame` on release
/// through `onChange(of: videoState.currentFrame)` (the single root publish),
/// which is exactly the one final release commit.
///
/// With the spine flag off (`AISS_NLE_RENDER_SPINE=0`, the A/B lane) the legacy
/// `@State` path stays the only playhead driver and must keep updating.
enum TimelineScrubPlayheadRoutePolicy {
    enum Route: Equatable {
        /// Move the retained CALayer playhead leaf only. Do NOT mutate
        /// `localPlayheadFrame`; the full Canvas body does not re-evaluate.
        case retainedSpineLeaf
        /// Commit the frame into `localPlayheadFrame` `@State` (legacy SwiftUI
        /// playhead line). NOTE: the only visible SwiftUI playhead leaf is the
        /// 1pt line drawn when `showsLine` is true; `TimelineViewportPlayheadView`
        /// declares `showsMarker` but never renders a separate marker circle, so
        /// there is no stale SwiftUI marker in either lane. Triggers a Canvas
        /// body evaluation.
        case localStateCommit
    }

    /// - Parameters:
    ///   - renderSpineEnabled: `TimelineRenderSpinePolicy.isEnabled` (A/B flag).
    ///   - isInterpolatingPlayback: `followsPlaybackCentered && !isPlayheadScrubbing`
    ///     — true while the interpolating playback clock owns the frame. The
    ///     caller already skips the `@State` write in that case; this policy
    ///     decides the non-interpolating (paused / scrub-preview) publish.
    static func route(
        renderSpineEnabled: Bool,
        isInterpolatingPlayback: Bool
    ) -> Route {
        // While interpolating playback the interpolated render clock owns the
        // frame, so no per-publish @State commit is needed regardless of flag.
        guard !isInterpolatingPlayback else { return .retainedSpineLeaf }
        // Intermediate scrub-preview publish: the retained leaf shows the
        // playhead when the spine is live; otherwise fall back to @State.
        return renderSpineEnabled ? .retainedSpineLeaf : .localStateCommit
    }

    /// PR20 D3 rev428: whether `TimelineViewportCanvas` should still call
    /// `TimelinePlaybackRenderClock.sync` for a non-interpolating scrub-preview
    /// leaf tick.
    ///
    /// The legacy clock is a `@StateObject` whose `sync` mutates the
    /// `@Published interpolatedTime` anchor on every changed input. That publish
    /// re-evaluates the *entire* `TimelineViewportCanvas.body` per scrub tick —
    /// the D3 fan-out leak — even though, with the retained render spine active,
    /// the CALayer playhead leaf already moves from the single `TimelineRenderClock`.
    ///
    /// Skip the legacy sync only for a spine-enabled, non-interpolating paused
    /// scrub publish. Keep syncing during actual/centered interpolating playback
    /// (the interpolating clock must run) and whenever the spine is off (the
    /// legacy `@State` fallback lane is the only playhead driver and must stay
    /// anchored).
    static func shouldSyncLegacyPlaybackRenderClock(
        renderSpineEnabled: Bool,
        isInterpolatingPlayback: Bool
    ) -> Bool {
        if isInterpolatingPlayback { return true }
        return !renderSpineEnabled
    }
}
