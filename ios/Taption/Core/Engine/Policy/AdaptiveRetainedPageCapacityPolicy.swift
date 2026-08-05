import CoreGraphics
import Foundation
import TaptionCoreEngine
import os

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
/// 4. **Held for the duration of a physical interaction** — the granted count
///    is sampled and held while `BackgroundAnalysisInteractionGate` reports an
///    active interaction, because a capacity change is retained *geometry*:
///    it fails the reuse gate and forces a full re-raster of a 4–10 viewport
///    page (see `resolvedResidentViewportCount`).
///
/// The policy owns capacity only. Frame→X conversion, page placement and page
/// reuse remain with the existing lane owners.
nonisolated enum AdaptiveRetainedPageCapacityPolicy {
    /// Proven baseline: visible viewport + 1.5 viewports on each side.
    /// The band itself belongs to the package's page plan, so capacity and
    /// placement cannot clamp to two different ranges.
    static let minimumResidentViewportCount: CGFloat =
        WaveformRetainedPagePlan.minimumResidentViewportCount
    /// Ceiling from the owner item ("adaptive target of 5–10 viewports").
    static let maximumResidentViewportCount: CGFloat =
        WaveformRetainedPagePlan.maximumResidentViewportCount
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

    /// `(granted, held, interacting, shedding) -> published` capacity.
    ///
    /// ## Why a live grant cannot be published mid-gesture
    ///
    /// Capacity is not an allocation knob for the retained lanes; it is part of
    /// the page's GEOMETRY. `WaveformRetainedRenderWindowCache.resolve` (and
    /// the retained content layer's equivalent) compares the resolved count
    /// against the count the resident page was built with, so ANY change —
    /// up or down, by a single viewport — fails `geometryMatches`, discards a
    /// perfectly valid page and re-rasters a 4–10 viewport surface at the
    /// current position. Build-34 field evidence: one session's live budget
    /// moved between 259 MB and 425 MB and produced 42 capacity changes
    /// (6↔10 viewports), each one an unscheduled full re-raster, some of them
    /// inside a drag, visible as a several-hundred-ms waveform blank.
    ///
    /// So while a physical interaction is active the granted count is HELD:
    /// the lanes keep resolving the count their resident pixels were baked for.
    ///
    /// ## The two exceptions
    ///
    /// 1. **Shedding contracts immediately.** With `isShedding` the memory
    ///    contract outranks the hold, so the page snaps to whatever the grant
    ///    says in the same call — gesture or not. `min` on purpose: shedding
    ///    may only ever contract, so it can never become a back door for a
    ///    mid-gesture increase.
    /// 2. **Increases are deferred, never dropped.** A grown budget is adopted
    ///    by the first resolve after the interaction ends, which is exactly
    ///    when a re-raster is allowed to happen. Nothing is remembered about
    ///    "when" the gate cleared: adoption is an idle RESOLVE, so an
    ///    interaction that resumes before any lane resolves keeps the held
    ///    page instead of paying for a re-raster the user never saw.
    ///
    /// `heldCount == nil` is the pre-first-resolve state: there is no resident
    /// page to protect yet, so the grant passes through even mid-gesture.
    ///
    /// Idle is byte-identical to the shipping accessor: `resolved == granted`.
    static func resolvedResidentViewportCount(
        grantedCount: CGFloat,
        heldCount: CGFloat?,
        isInteractionActive: Bool,
        isShedding: Bool
    ) -> CGFloat {
        let granted = clamped(grantedCount)
        guard isInteractionActive, let heldCount else { return granted }
        let held = clamped(heldCount)
        guard isShedding else { return held }
        return min(granted, held)
    }

    /// Live current value. Mirrors
    /// `AdaptiveCacheByteAllocationPolicy.currentByteLimit(for:)`: it reads the
    /// same lock-backed governor budget and stays `nonisolated` so the pure
    /// lane policies can use it as a default argument from any isolation.
    ///
    /// Both default arguments exist so every retained lane shares one live
    /// interaction gate and one held grant BY CONSTRUCTION — a lane resolves
    /// capacity by calling this function and cannot opt a page out of the hold
    /// without also opting out of the adaptive capacity. Tests inject both.
    ///
    /// The gate is the physical interaction OR
    /// `WaveformRetainedPageSettleHold`: build-36 evidence showed the capacity
    /// hold disarming at touch-up while the scroll was still decelerating, so a
    /// grant adopted mid-fling failed `geometryMatches` and re-rastered the
    /// visible page. Adoption is only deferred, never dropped — the first
    /// resolve after the content offset settles still takes the new grant.
    static func currentResidentViewportCount(
        isInteractionActive: Bool =
            WaveformRetainedPageSettleHold.isRetainedPageHoldActive(),
        hold: AdaptiveRetainedPageCapacityHold = .shared
    ) -> CGFloat {
        let budget = AdaptiveResourceGovernor.shared.currentBudget
        let granted = residentViewportCount(
            tier: budget.editorPresentationQuality.effectiveTier,
            cacheBudgetBytes: budget.cacheBudgetBytes,
            sheddingLevel: budget.cacheSheddingLevel
        )
        return hold.resolvedResidentViewportCount(
            grantedCount: granted,
            isInteractionActive: isInteractionActive,
            isShedding: budget.cacheSheddingLevel != .none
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
        WaveformRetainedPagePlan.symmetricTrailingViewportCount(
            residentViewportCount: count
        )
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
        WaveformRetainedPagePlan.clampedResidentViewportCount(count)
    }
}

/// The one held grant every retained lane resolves against.
///
/// Reference type with a `shared` instance for the same reason
/// `BackgroundAnalysisInteractionGate` is one: the value has to be identical
/// for every lane inside the same gesture, and the lanes resolve from SwiftUI
/// bodies, background diagnostics and the render spine, i.e. from more than one
/// isolation. Tests own a private instance, so nothing about the hold needs a
/// production reset hook.
///
/// ## Race safety
///
/// - The whole read → decide → write is ONE `OSAllocatedUnfairLock` critical
///   section, so two lanes resolving concurrently can never interleave into
///   different published counts; they serialize and the second one sees the
///   first one's held value.
/// - Nothing is called out to under the lock (`SingleSlotMailbox`'s rule): the
///   governor budget and the interaction gate — each guarded by its own lock —
///   are sampled BEFORE this lock is taken, so no lock is ever nested inside
///   another and no lock-order inversion exists.
/// - The critical section is a clamp, a comparison and a store: no allocation,
///   no logging, no `await`, so a 120 Hz resolve cannot be blocked behind it.
/// - Held values are only ever published counts, so they are always inside the
///   `4...10` band; a stale read cannot escape the band the pure policy owns.
nonisolated final class AdaptiveRetainedPageCapacityHold: Sendable {
    static let shared = AdaptiveRetainedPageCapacityHold()

    private let heldGrant = OSAllocatedUnfairLock<CGFloat?>(initialState: nil)

    /// Last count published to the retained lanes, or `nil` before the first
    /// resolve of the process. Read-only on purpose: a bounded diagnostics
    /// field may sample the hold, but may never move a resident page.
    var heldResidentViewportCount: CGFloat? {
        heldGrant.withLock { $0 }
    }

    /// Resolves this lane's capacity against the shared held grant and records
    /// the published value as the new hold.
    ///
    /// Storing the RESOLVED value (not the grant) is what keeps the hold and
    /// the pixels in agreement: the held count is by definition the count the
    /// currently resident page was built with.
    func resolvedResidentViewportCount(
        grantedCount: CGFloat,
        isInteractionActive: Bool,
        isShedding: Bool
    ) -> CGFloat {
        heldGrant.withLock { heldCount in
            let resolved = AdaptiveRetainedPageCapacityPolicy
                .resolvedResidentViewportCount(
                    grantedCount: grantedCount,
                    heldCount: heldCount,
                    isInteractionActive: isInteractionActive,
                    isShedding: isShedding
                )
            heldCount = resolved
            return resolved
        }
    }
}
