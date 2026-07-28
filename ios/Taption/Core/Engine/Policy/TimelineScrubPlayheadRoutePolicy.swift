import Foundation

/// A moving playhead CALayer does not prove that the complete timeline content
/// (ruler, waveform, clips, subtitle blocks and subtitle text) moves with it.
///
/// 01.05.46–01.05.50 device logs proved AVPlayer time and the retained clock's
/// requested/model-layer offset advanced, but the owner-observed subtitle lane
/// stayed frozen. Build 628 reproduced the same functional failure: video
/// preview pixels changed during the drag while the remaining timeline waited
/// for release. Build 633 then proved the corrected retained host with paired
/// physical pixels: frame 50045 and in-progress frame 50778 each aligned the
/// time/frame widget, ruler, waveform, clips, subtitle blocks/text, active
/// editor and selection. All five 240 Hz lanes passed only after that proof.
nonisolated enum TimelineRetainedContentPresentationPolicy {
    /// IMPORTANT!! Never default to the retained-only path from model/layer
    /// telemetry or a timing benchmark. It may become the default only after
    /// current physical pixels prove ruler, waveform, clips, subtitle
    /// blocks/text, selection and preview moving together on every input frame.
    /// Functional full-surface synchronization outranks the 240 Hz budget.
    static let defaultIsProven = true

    static let isProven: Bool = {
        guard let rawValue = getenv("AISS_NLE_RETAINED_CONTENT_PROVEN") else {
            return defaultIsProven
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsProven
        }
    }()
}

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
/// `followsPlaybackCentered` historical follow *mode*. That flag is not a
/// playback clock; keying interpolation on it froze timeline translation in
/// overview / fit-to-view / read-only playback. The route takes explicit
/// `isActuallyPlaying` + `isScrubbing`.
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
    /// Move the retained CALayer playhead/content leaves only. Do NOT mutate
    /// `localPlayheadFrame` on every input; the full Canvas body does not
    /// re-evaluate. Its bounded materialization anchor still refreshes before
    /// the retained window can be outrun.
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
        retainedPlayheadPresentationProven: Bool,
        retainedContentPresentationProven: Bool =
            TimelineRetainedContentPresentationPolicy.isProven
    ) -> Route {
        let canRetainCompleteTimelinePresentation =
            renderSpineEnabled
            && retainedPlayheadPresentationProven
            && retainedContentPresentationProven
        if canRetainCompleteTimelinePresentation {
            return .retainedSpineLeaf
        }
        // Functional default: every direct drag and every playback position
        // publish advances the complete SwiftUI layout truth. The bounded
        // static GPU page is cache-stable across these commits, so restoring
        // presentation does not require re-rasterizing text/fills per frame.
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
        retainedPlayheadPresentationProven: Bool,
        retainedContentPresentationProven: Bool =
            TimelineRetainedContentPresentationPolicy.isProven
    ) -> Bool {
        _ = isActuallyPlaying
        _ = isScrubbing
        return !(
            renderSpineEnabled
                && retainedPlayheadPresentationProven
                && retainedContentPresentationProven
        )
    }

    /// The local-state fallback already invalidates every visible timeline
    /// surface for a paused drag publish. Re-anchoring the legacy observable
    /// clock for that same input emits a second, visually redundant body
    /// evaluation. Keep the clock live for interpolating playback; the settled
    /// release/onChange path re-anchors it once after the drag.
    static func shouldSyncLegacyPlaybackRenderClockForPositionPublish(
        renderSpineEnabled: Bool,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        retainedPlayheadPresentationProven: Bool,
        retainedContentPresentationProven: Bool =
            TimelineRetainedContentPresentationPolicy.isProven
    ) -> Bool {
        isInterpolatingPlayback(
            isActuallyPlaying: isActuallyPlaying,
            isScrubbing: isScrubbing
        ) && shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: renderSpineEnabled,
            isActuallyPlaying: isActuallyPlaying,
            isScrubbing: isScrubbing,
            retainedPlayheadPresentationProven:
                retainedPlayheadPresentationProven,
            retainedContentPresentationProven:
                retainedContentPresentationProven
        )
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
    /// `localMaterializationFrame` deliberately trails the retained transform
    /// while a drag or playback is active. Once movement ends, the committed
    /// model frame is already exact and must win on the first stopped render;
    /// using the trailing local anchor for one body pass makes every retained
    /// lane jump backward and then forward again.
    static func legacyFallbackFrame(
        localMaterializationFrame: Double,
        committedFrame: Int,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        isMovementVisualActive: Bool,
        isInteractionActive: Bool
    ) -> Int {
        if isActuallyPlaying
            || isScrubbing
            || isMovementVisualActive
            || isInteractionActive {
            return Int(localMaterializationFrame.rounded())
        }
        return committedFrame
    }

    static func resolve(
        localMaterializationFrame: Double,
        legacyInterpolatedFrame: Double,
        isActuallyPlaying: Bool,
        isScrubbing: Bool,
        renderSpineEnabled: Bool,
        retainedPlayheadPresentationProven: Bool,
        retainedContentPresentationProven: Bool =
            TimelineRetainedContentPresentationPolicy.isProven
    ) -> Double {
        let usesRetainedPlaybackPresentation =
            TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
                isActuallyPlaying: isActuallyPlaying,
            isScrubbing: isScrubbing
            ) &&
            renderSpineEnabled &&
            retainedPlayheadPresentationProven &&
            retainedContentPresentationProven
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
    /// Playback advances continuously without a touch-owned direction, so a
    /// conservative half-viewport refresh keeps the prepared window ahead.
    static let playbackViewportFraction: Double = 0.5
    /// A direct scrub already owns a retained 4–8 viewport render window at the
    /// zoom levels where paging matters. Rebuilding the SwiftUI materialization
    /// anchor every half viewport made a one-screen drag hitch exactly halfway
    /// through. Keep one complete screen of input inside the resident window;
    /// the extra quarter-screen is the safety margin before the next bounded
    /// refresh.
    static let interactionViewportFraction: Double = 1.25

    /// A committed idle seek/release has already rebuilt the bounded SwiftUI
    /// window at the exact visible frame. Adopt that frame as the next live
    /// movement anchor immediately. Otherwise the first changed input after a
    /// zoom lane compares against the previous lane's anchor and schedules two
    /// cold `TimelineViewportCanvas` body evaluations on that first display
    /// interval.
    static func shouldAdoptCommittedFrameAsAnchor(
        isInteractionActive: Bool
    ) -> Bool {
        !isInteractionActive
    }

    static func frameInterval(
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        isInteractionActive: Bool = false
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
        let viewportFraction = isInteractionActive
            ? interactionViewportFraction
            : playbackViewportFraction
        return max(1, Int(ceil(viewportFrameSpan * viewportFraction)))
    }

    static func shouldRefresh(
        currentFrame: Int,
        anchorFrame: Int?,
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        isInteractionActive: Bool = false
    ) -> Bool {
        guard let anchorFrame else { return true }
        let interval = frameInterval(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isInteractionActive: isInteractionActive
        )
        return abs(currentFrame - anchorFrame) >= interval
    }
}
