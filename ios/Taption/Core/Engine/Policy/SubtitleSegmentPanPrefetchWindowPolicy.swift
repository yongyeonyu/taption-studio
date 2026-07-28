import Foundation

/// Owner directive (2026-07-26): while the timeline is panned, subtitle
/// segments must stay continuously visible — the previous movement window
/// (visible range + 25% of one viewport, recomputed around the new viewport
/// whenever the pan escaped it) let fast drags outrun the materialized
/// region, so the middle of the timeline showed up blank until the window
/// caught up.
///
/// Pure policy for the in-movement materialization window:
/// 1. **Reuse** — a previous window still containing the visible range is
///    returned untouched, so downstream cache generations stay stable on
///    ordinary pan ticks (the 240Hz fast path stays O(1)).
/// 2. **Directional prefetch** — on escape the window extends ahead of the
///    drag by at least `leadingPrefetchViewportFraction` viewports, scaled up
///    by the recent per-tick velocity (`velocityLookaheadTicks`), and keeps
///    `trailingRetainedViewportFraction` behind.
/// 3. **Continuity union** — the new window unions with the previous one, so
///    segments that were just on screen never unmount mid-drag ("middle goes
///    blank" family).
/// 4. **Cap** — the union is trimmed on the side opposite the drag direction
///    once it exceeds `maximumWindowViewportSpans` viewports, bounding the
///    materialized block count; visible containment always wins over the cap.
///
/// The window is measured in frames; the caller supplies the same visible
/// frame range the renderer uses. No main-thread mass rebuild is introduced:
/// escapes were already rebuild points — they just happen far less often and
/// ahead of the viewport instead of behind it.
nonisolated enum SubtitleSegmentPanPrefetchWindowPolicy {
    /// Viewports prefetched ahead of the drag direction on every escape.
    static let leadingPrefetchViewportFraction: Double = 1.5
    /// Viewports retained behind the drag direction.
    static let trailingRetainedViewportFraction: Double = 0.5
    /// Velocity lookahead: prefetch at least this many resolve-ticks of the
    /// most recent per-tick center movement (~100ms of travel at 240Hz).
    static let velocityLookaheadTicks: Double = 24
    /// Soft cap on the retained movement window, in viewport spans.
    static let maximumWindowViewportSpans: Double = 6

    nonisolated struct Resolution: Equatable, Sendable {
        let range: ClosedRange<Int>
        let reusedPreviousWindow: Bool
    }

    static func movementWindow(
        visibleRange: ClosedRange<Int>,
        previousWindow: ClosedRange<Int>?,
        direction: SubtitleSegmentMaterializationDirection,
        recentCenterFrameDelta: Int,
        totalFrames: Int
    ) -> Resolution {
        let total = max(1, totalFrames)
        let visLower = max(0, min(visibleRange.lowerBound, total))
        let visUpper = min(total, max(visibleRange.upperBound, visLower))
        let vis = visLower...visUpper

        if let previousWindow,
           previousWindow.lowerBound <= vis.lowerBound,
           previousWindow.upperBound >= vis.upperBound {
            return Resolution(range: previousWindow, reusedPreviousWindow: true)
        }

        let visibleSpan = max(1, vis.upperBound - vis.lowerBound + 1)
        let maxSpan = max(
            visibleSpan,
            Int((Double(visibleSpan) * maximumWindowViewportSpans).rounded(.up))
        )
        let baseLead = Int((Double(visibleSpan) * leadingPrefetchViewportFraction).rounded(.up))
        let velocityLead = Int(
            (Double(abs(recentCenterFrameDelta)) * velocityLookaheadTicks).rounded(.up)
        )
        // The lead itself never exceeds what the cap can hold.
        let lead = min(max(baseLead, velocityLead), max(1, maxSpan - visibleSpan))
        let trail = Int((Double(visibleSpan) * trailingRetainedViewportFraction).rounded(.up))

        var lower: Int
        var upper: Int
        switch direction {
        case .towardLaterFrames:
            lower = vis.lowerBound - trail
            upper = vis.upperBound + lead
        case .towardEarlierFrames:
            lower = vis.lowerBound - lead
            upper = vis.upperBound + trail
        case .stationary:
            let half = (lead + trail + 1) / 2
            lower = vis.lowerBound - half
            upper = vis.upperBound + half
        }

        // Continuity: never drop content the previous window still holds…
        if let previousWindow {
            lower = min(lower, previousWindow.lowerBound)
            upper = max(upper, previousWindow.upperBound)
        }
        // …until the cap trims the side opposite the drag direction.
        if upper - lower + 1 > maxSpan {
            switch direction {
            case .towardLaterFrames:
                lower = upper - maxSpan + 1
            case .towardEarlierFrames:
                upper = lower + maxSpan - 1
            case .stationary:
                let center = (vis.lowerBound + vis.upperBound) / 2
                lower = center - maxSpan / 2
                upper = lower + maxSpan - 1
            }
        }

        // Visible containment and timeline bounds always win.
        lower = min(lower, vis.lowerBound)
        upper = max(upper, vis.upperBound)
        lower = max(0, lower)
        upper = min(total, max(lower, upper))
        return Resolution(range: lower...upper, reusedPreviousWindow: false)
    }
}
