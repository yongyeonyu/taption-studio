import CoreGraphics
import Foundation

/// Owner item ("Adaptive retained-page capacity and I/O throughput"): the
/// retained timeline page was a fixed four-viewport block in three independent
/// owners — the waveform/ruler/clip pixel window, the retained content layer
/// geometry and the subtitle GPU page. Four viewports is the safe floor, not
/// the right answer on a device that currently has both a high hardware tier
/// and a large live cache byte budget.
///
/// This is the single deterministic source of retained-page capacity:
///
/// 1. **Byte-capped** — capacity only grows with the live
///    `AdaptiveResourceBudget.cacheBudgetBytes` the governor already publishes,
///    never with an independently sampled memory reading.
/// 2. **Contracts immediately** — any shedding level other than `.none`
///    (memory/thermal/low-power pressure, backgrounding) returns the
///    four-viewport floor in the same call, so a page that must shrink shrinks
///    on the next resolve instead of after a recovery window.
/// 3. **Deterministic** — pure function of (tier, bytes, shedding), quantized
///    to whole viewports, so all lanes that read the same live budget resolve
///    the same capacity and no lane can drift a fractional page away from
///    another.
///
/// The policy owns capacity only. Frame→X conversion, page placement and page
/// reuse remain with the existing lane owners.
nonisolated enum AdaptiveRetainedPageCapacityPolicy {
    /// Proven baseline: visible viewport + 1.5 viewports on each side.
    static let minimumResidentViewportCount: CGFloat = 4
    /// Ceiling from the owner item ("adaptive target of 5–10 viewports").
    static let maximumResidentViewportCount: CGFloat = 10
    /// A high tier alone is not enough; below this live cache budget the
    /// retained page stays at the baseline.
    static let baselineCacheBudgetBytes = 128 * 1_024 * 1_024
    /// At or above this live cache budget the active tier's full ceiling is
    /// granted.
    static let fullCapacityCacheBudgetBytes = 384 * 1_024 * 1_024

    /// Hardware ceiling. `medium` deliberately stops short of the maximum: the
    /// physical raster/GPU surface stays independently tiled and byte-capped,
    /// and a mid-tier device has less headroom for the extra uploaded pages.
    static func tierCeilingResidentViewportCount(
        _ tier: DevicePerformanceTier
    ) -> CGFloat {
        switch tier {
        case .low: minimumResidentViewportCount
        case .medium: 7
        case .high: maximumResidentViewportCount
        }
    }

    /// Deterministic capacity in whole viewports, clamped to `4...10`.
    static func residentViewportCount(
        tier: DevicePerformanceTier,
        cacheBudgetBytes: Int,
        sheddingLevel: AdaptiveCacheSheddingLevel
    ) -> CGFloat {
        guard sheddingLevel == .none else { return minimumResidentViewportCount }
        let ceiling = clamped(tierCeilingResidentViewportCount(tier))
        guard ceiling > minimumResidentViewportCount,
              cacheBudgetBytes > baselineCacheBudgetBytes else {
            return minimumResidentViewportCount
        }
        let budgetSpan = Double(
            fullCapacityCacheBudgetBytes - baselineCacheBudgetBytes
        )
        let progress = min(
            1,
            Double(cacheBudgetBytes - baselineCacheBudgetBytes) / budgetSpan
        )
        let scaled = Double(minimumResidentViewportCount)
            + (Double(ceiling) - Double(minimumResidentViewportCount)) * progress
        // Round down: an intermediate budget never buys a page it cannot hold.
        return clamped(CGFloat(scaled.rounded(.down)))
    }

    /// Live current value. Mirrors
    /// `AdaptiveCacheByteAllocationPolicy.currentByteLimit(for:)`: it reads the
    /// same lock-backed governor budget and stays `nonisolated` so the pure
    /// lane policies can use it as a default argument from any isolation.
    static func currentResidentViewportCount() -> CGFloat {
        let budget = AdaptiveResourceGovernor.shared.currentBudget
        return residentViewportCount(
            tier: budget.editorPresentationQuality.effectiveTier,
            cacheBudgetBytes: budget.cacheBudgetBytes,
            sheddingLevel: budget.cacheSheddingLevel
        )
    }

    /// Padding retained BEHIND the visible viewport, in viewports.
    ///
    /// Symmetric by default so raising capacity never silently turns the page
    /// into a forward-biased window: at the four-viewport baseline this is
    /// exactly the shipping `1.5`.
    static func trailingPaddingViewportCount(
        residentViewportCount count: CGFloat
    ) -> CGFloat {
        max(0, (clamped(count) - 1) / 2)
    }

    /// Directional residency: the pad grows in the movement direction while the
    /// side being left behind keeps at least
    /// `minimumTrailingPaddingViewportCount` of safety, so a reversal never
    /// lands outside the resident page.
    ///
    /// `direction == nil` (or `.stationary`) returns the symmetric value, which
    /// is why every existing caller keeps its current geometry.
    ///
    /// Deliberately unit-free: `recentCenterFrameDelta` only contributes its
    /// SIGN when `direction` is absent. Scaling the pad by a frame delta would
    /// require a frame→X conversion, which stays with the lane owners.
    static func trailingPaddingViewportCount(
        residentViewportCount count: CGFloat,
        direction: SubtitleSegmentMaterializationDirection?,
        recentCenterFrameDelta: Int = 0,
        minimumTrailingPaddingViewportCount: CGFloat = 1
    ) -> CGFloat {
        let resolvedCount = clamped(count)
        let symmetric = trailingPaddingViewportCount(
            residentViewportCount: resolvedCount
        )
        let resolvedDirection = direction
            ?? inferredDirection(recentCenterFrameDelta: recentCenterFrameDelta)
        guard resolvedDirection != .stationary else { return symmetric }

        // Total pad available around the one visible viewport.
        let totalPad = max(0, resolvedCount - 1)
        let safety = max(0, min(minimumTrailingPaddingViewportCount, totalPad))
        switch resolvedDirection {
        case .towardLaterFrames:
            // Moving right: keep only the safety page behind, everything else
            // becomes leading runway.
            return min(symmetric, safety)
        case .towardEarlierFrames:
            // Moving left: the pad behind IS the movement direction.
            return max(symmetric, totalPad - safety)
        case .stationary:
            return symmetric
        }
    }

    static func inferredDirection(
        recentCenterFrameDelta: Int
    ) -> SubtitleSegmentMaterializationDirection {
        if recentCenterFrameDelta > 0 { return .towardLaterFrames }
        if recentCenterFrameDelta < 0 { return .towardEarlierFrames }
        return .stationary
    }

    static func clamped(_ count: CGFloat) -> CGFloat {
        guard count.isFinite else { return minimumResidentViewportCount }
        return min(
            maximumResidentViewportCount,
            max(minimumResidentViewportCount, count)
        )
    }
}
