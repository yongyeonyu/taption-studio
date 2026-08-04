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
/// 2. **Directional prefetch** — on escape the window assigns the adaptive
///    5–10 page budget to a leading runway after keeping
///    `trailingRetainedViewportFraction` behind. Recent per-tick velocity
///    (`velocityLookaheadTicks`) may consume more of that bounded runway.
/// 3. **Continuity union** — the new window unions with the previous one, so
///    segments that were just on screen never unmount mid-drag ("middle goes
///    blank" family).
/// 4. **Cap** — the union is trimmed on the side opposite the drag direction
///    once it exceeds `maximumWindowViewportSpans` viewports, bounding the
///    materialized block count; visible containment always wins over the cap.
/// 5. **One-page refill** — once the visible viewport consumes the directional
///    safety page, exactly one trailing viewport is evicted and one new leading
///    viewport is admitted. A fast drag therefore advances through an already
///    resident 5–10 page runway instead of rebuilding one screen at a time.
///
/// The window is measured in frames; the caller supplies the same visible
/// frame range the renderer uses. No main-thread mass rebuild is introduced:
/// escapes were already rebuild points — they just happen far less often and
/// ahead of the viewport instead of behind it.
nonisolated enum SubtitleSegmentPanPrefetchWindowPolicy {
    /// Viewports retained behind the drag direction. The remainder of the
    /// adaptive resident-page budget is assigned to the leading runway.
    static let trailingRetainedViewportFraction: Double = 1.5
    /// Velocity lookahead: prefetch at least this many resolve-ticks of the
    /// most recent per-tick center movement (~100ms of travel at 240Hz).
    static let velocityLookaheadTicks: Double = 24
    /// Normal-memory iPad runway ceiling. Ten logical pages stay well below the
    /// live byte budget from the device log while avoiding an unsafe ten-page
    /// GPU texture; the physical raster surface remains independently tiled and
    /// byte-capped. The value actually granted is resolved by
    /// `AdaptiveRetainedPageCapacityPolicy` from the live tier and byte budget.
    static let maximumWindowViewportSpans: Double = 10
    static let warningWindowViewportSpans: Double = 5
    static let criticalWindowViewportSpans: Double = 2
    /// Refill before the final leading page becomes visible.
    static let directionalRefillSafetyViewportSpans: Double = 1

    nonisolated struct Resolution: Equatable, Sendable {
        let range: ClosedRange<Int>
        let reusedPreviousWindow: Bool
        let evictedRange: ClosedRange<Int>?
        let refilledRange: ClosedRange<Int>?

        var didRefillDirectionalPage: Bool {
            evictedRange != nil && refilledRange != nil
        }
    }

    static func maximumWindowViewportSpans(
        cacheSheddingLevel: AdaptiveCacheSheddingLevel
    ) -> Double {
        switch cacheSheddingLevel {
        case .none:
            maximumWindowViewportSpans
        case .trimHalf:
            warningWindowViewportSpans
        case .purgeAll:
            criticalWindowViewportSpans
        }
    }

    /// Tier/byte-budget-aware runway. Shedding still wins outright, so pressure
    /// contracts the window in the same call. Without shedding the runway is
    /// the shared retained-page capacity, floored at
    /// `warningWindowViewportSpans` so a healthy device can never end up with a
    /// shorter runway than one that is already trimming.
    static func maximumWindowViewportSpans(
        tier: DevicePerformanceTier,
        cacheBudgetBytes: Int,
        cacheSheddingLevel: AdaptiveCacheSheddingLevel
    ) -> Double {
        guard cacheSheddingLevel == .none else {
            return maximumWindowViewportSpans(
                cacheSheddingLevel: cacheSheddingLevel
            )
        }
        let capacity = Double(
            AdaptiveRetainedPageCapacityPolicy.residentViewportCount(
                tier: tier,
                cacheBudgetBytes: cacheBudgetBytes,
                sheddingLevel: cacheSheddingLevel
            )
        )
        return min(
            maximumWindowViewportSpans,
            max(warningWindowViewportSpans, capacity)
        )
    }

    /// Live current value, mirroring
    /// `AdaptiveRetainedPageCapacityPolicy.currentResidentViewportCount()`.
    static func currentMaximumWindowViewportSpans(
        cacheSheddingLevel: AdaptiveCacheSheddingLevel
    ) -> Double {
        let budget = AdaptiveResourceGovernor.shared.currentBudget
        return maximumWindowViewportSpans(
            tier: budget.editorPresentationQuality.effectiveTier,
            cacheBudgetBytes: budget.cacheBudgetBytes,
            cacheSheddingLevel: cacheSheddingLevel
        )
    }

    static func movementWindow(
        visibleRange: ClosedRange<Int>,
        previousWindow: ClosedRange<Int>?,
        direction: SubtitleSegmentMaterializationDirection,
        recentCenterFrameDelta: Int,
        totalFrames: Int,
        maximumWindowViewportSpans resolvedMaximumWindowViewportSpans:
            Double = maximumWindowViewportSpans
    ) -> Resolution {
        let total = max(1, totalFrames)
        let visLower = max(0, min(visibleRange.lowerBound, total))
        let visUpper = min(total, max(visibleRange.upperBound, visLower))
        let vis = visLower...visUpper

        let visibleSpan = max(1, vis.upperBound - vis.lowerBound + 1)
        let maxSpan = max(
            visibleSpan,
            Int(
                (
                    Double(visibleSpan)
                        * max(1, resolvedMaximumWindowViewportSpans)
                ).rounded(.up)
            )
        )
        let boundedPreviousWindow = previousWindow.map { previous in
            let lower = max(0, min(previous.lowerBound, total))
            let upper = min(total, max(previous.upperBound, lower))
            return lower...upper
        }
        if let previousWindow = boundedPreviousWindow,
           previousWindow.count <= maxSpan,
           previousWindow.lowerBound <= vis.lowerBound,
           previousWindow.upperBound >= vis.upperBound {
            // A recovered budget is filled while idle. During movement the
            // smaller valid window is retained until the gesture settles so a
            // resource-tier recovery never creates work inside the callback.
            let needsIdleExpansion = direction == .stationary
                && previousWindow.count < maxSpan
            if !needsIdleExpansion {
                let safetySpan = max(
                    1,
                    Int(
                        (
                            Double(visibleSpan)
                                * directionalRefillSafetyViewportSpans
                        ).rounded(.up)
                    )
                )
                let needsDirectionalRefill: Bool
                switch direction {
                case .towardLaterFrames:
                    needsDirectionalRefill = previousWindow.upperBound < total
                        && previousWindow.upperBound - vis.upperBound < safetySpan
                case .towardEarlierFrames:
                    needsDirectionalRefill = previousWindow.lowerBound > 0
                        && vis.lowerBound - previousWindow.lowerBound < safetySpan
                case .stationary:
                    needsDirectionalRefill = false
                }
                guard needsDirectionalRefill else {
                    return Resolution(
                        range: previousWindow,
                        reusedPreviousWindow: true,
                        evictedRange: nil,
                        refilledRange: nil
                    )
                }

                // Drop and refill exactly one logical viewport. Limiting each
                // replacement keeps the callback O(1) and avoids a multi-page
                // churn when a fast input sample lands near the safety boundary.
                switch direction {
                case .towardLaterFrames:
                    let trailingSlack = max(0, vis.lowerBound - previousWindow.lowerBound)
                    let shift = min(
                        visibleSpan,
                        trailingSlack,
                        total - previousWindow.upperBound
                    )
                    if shift > 0 {
                        return Resolution(
                            range: (previousWindow.lowerBound + shift)...(previousWindow.upperBound + shift),
                            reusedPreviousWindow: false,
                            evictedRange: previousWindow.lowerBound...(previousWindow.lowerBound + shift - 1),
                            refilledRange: (previousWindow.upperBound + 1)...(previousWindow.upperBound + shift)
                        )
                    }
                case .towardEarlierFrames:
                    let trailingSlack = max(0, previousWindow.upperBound - vis.upperBound)
                    let shift = min(
                        visibleSpan,
                        trailingSlack,
                        previousWindow.lowerBound
                    )
                    if shift > 0 {
                        return Resolution(
                            range: (previousWindow.lowerBound - shift)...(previousWindow.upperBound - shift),
                            reusedPreviousWindow: false,
                            evictedRange: (previousWindow.upperBound - shift + 1)...previousWindow.upperBound,
                            refilledRange: (previousWindow.lowerBound - shift)...(previousWindow.lowerBound - 1)
                        )
                    }
                case .stationary:
                    break
                }
            }
        }

        let trail = Int(
            (Double(visibleSpan) * trailingRetainedViewportFraction).rounded(.up)
        )
        let residentLead = max(1, maxSpan - visibleSpan - trail)
        let velocityLead = Int(
            (Double(abs(recentCenterFrameDelta)) * velocityLookaheadTicks).rounded(.up)
        )
        // The lead itself never exceeds what the cap can hold.
        let lead = min(
            max(residentLead, velocityLead),
            max(1, maxSpan - visibleSpan)
        )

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
        if let previousWindow = boundedPreviousWindow {
            lower = min(lower, previousWindow.lowerBound)
            upper = max(upper, previousWindow.upperBound)
        }
        // …until the cap trims the side opposite the drag direction.
        if upper - lower + 1 > maxSpan {
            switch direction {
            case .towardLaterFrames:
                lower = upper - maxSpan + 1
                if lower > vis.lowerBound {
                    lower = vis.lowerBound
                    upper = lower + maxSpan - 1
                }
            case .towardEarlierFrames:
                upper = lower + maxSpan - 1
                if upper < vis.upperBound {
                    upper = vis.upperBound
                    lower = upper - maxSpan + 1
                }
            case .stationary:
                let center = (vis.lowerBound + vis.upperBound) / 2
                lower = center - maxSpan / 2
                upper = lower + maxSpan - 1
            }
        }

        // Preserve the full logical runway at the head/tail by moving the
        // clipped capacity to the opposite side. Merely clamping `lower` used
        // to leave the first screen with only ~2.5 warm pages even when the
        // timeline and memory budget could retain all eight.
        if lower < 0 {
            upper = min(total, upper - lower)
            lower = 0
        }
        if upper > total {
            lower = max(0, lower - (upper - total))
            upper = total
        }

        // Visible containment and timeline bounds always win.
        lower = min(lower, vis.lowerBound)
        upper = max(upper, vis.upperBound)
        lower = max(0, lower)
        upper = min(total, max(lower, upper))
        return Resolution(
            range: lower...upper,
            reusedPreviousWindow: false,
            evictedRange: nil,
            refilledRange: nil
        )
    }
}
