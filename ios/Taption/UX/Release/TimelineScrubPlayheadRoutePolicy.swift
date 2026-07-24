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
/// invalidation was the original fallback. The current default route feeds the
/// retained overlay host; UI automation/pixel proof remains a separate gate
/// from the model-route geometry benchmark.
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
/// (`TimelineRenderSpinePolicy.retainedPlayheadPresentationProven`, default ON):
/// the retained CALayer may become the *sole* visible driver only once its
/// presentation position is executable-proofed moving on device. Until then the
/// SwiftUI `@State` invalidation and the legacy interpolating clock stay live in
/// the explicit regression fallback mode.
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
        // A direct scrub owns the visible frame while the finger is down. The
        // retained spine's content translation is playback-driven, so routing a
        // paused/project-open scrub to that leaf records the input without
        // invalidating the SwiftUI timeline layout. Keep scrub presentation on
        // the local state path; release still commits through the model once.
        if isScrubbing {
            return .localStateCommit
        }
        // While interpolating playback the retained render clock owns the
        // per-vsync presentation. The SwiftUI content tree receives only its
        // bounded materialization anchor, so no per-publish @State commit is
        // needed here regardless of flag.
        if isInterpolatingPlayback(isActuallyPlaying: isActuallyPlaying, isScrubbing: isScrubbing) {
            return .retainedSpineLeaf
        }
        // A non-scrub paused publish may use the retained leaf once its
        // presentation path is executable-proofed.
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
    /// Once the retained CALayer is live and executable-proofed it owns both
    /// scrub and interpolating playback. Its display-link clock advances the
    /// playhead without publishing `interpolatedTime` through SwiftUI.
    static func shouldSyncLegacyPlaybackRenderClock(
        renderSpineEnabled: Bool,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        retainedPlayheadPresentationProven: Bool
    ) -> Bool {
        _ = isActuallyPlaying
        _ = isScrubbing
        return !(renderSpineEnabled && retainedPlayheadPresentationProven)
    }
}

/// Selects the frame used to build SwiftUI-owned clip/subtitle/text windows.
///
/// The retained spine owns the 120 Hz presentation transform. Its legacy
/// interpolating clock is intentionally stopped, so using that clock's last
/// value here freezes the materialization window and lets the live transform
/// move every prepared segment offscreen. The bounded `localPlayheadFrame`
/// anchor is the only valid layout-frame input on the retained playback path.
enum TimelinePlaybackContentLayoutFramePolicy {
    static func resolve(
        localMaterializationFrame: Double,
        legacyInterpolatedFrame: Double,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        renderSpineEnabled: Bool,
        retainedPlayheadPresentationProven: Bool
    ) -> Double {
        let usesRetainedPlaybackPresentation =
            TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
                isActuallyPlaying: isActuallyPlaying,
                isScrubbing: isScrubbing
            ) &&
            renderSpineEnabled &&
            retainedPlayheadPresentationProven
        return usesRetainedPlaybackPresentation
            ? localMaterializationFrame
            : legacyInterpolatedFrame
    }
}

/// Bounded SwiftUI refresh cadence for fixed-center timeline content.
///
/// The retained render clock moves the visible content transform every display
/// tick, but subtitle/clip materialization windows are SwiftUI-owned. Refresh
/// those windows every half viewport so playback can never outrun the prepared
/// segment boxes or text surfaces, while still avoiding a full tree rebuild on
/// every 120 Hz tick.
enum TimelinePlaybackContentWindowRefreshPolicy {
    static let viewportFraction: Double = 0.5

    static func frameInterval(
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> Int {
        let resolvedTotalFrames = max(1, totalFrames)
        guard contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return 1
        }
        let viewportFrameSpan = Double(resolvedTotalFrames) *
            Double(viewportWidth / contentWidth)
        guard viewportFrameSpan.isFinite, viewportFrameSpan > 0 else {
            return 1
        }
        return max(1, Int(ceil(viewportFrameSpan * viewportFraction)))
    }

    static func shouldRefresh(
        currentFrame: Int,
        anchorFrame: Int?,
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        usesFixedCenterPlayhead: Bool
    ) -> Bool {
        guard usesFixedCenterPlayhead else { return false }
        guard let anchorFrame else { return true }
        let interval = frameInterval(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
        return abs(currentFrame - anchorFrame) >= interval
    }
}
