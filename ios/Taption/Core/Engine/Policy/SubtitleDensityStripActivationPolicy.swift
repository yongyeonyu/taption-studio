import CoreGraphics
import Foundation

/// Owner directive (2026-07-29, "밀도 띠로 전환"): below a density threshold the
/// subtitle lane stops projecting one retained node per subtitle and shows a
/// density strip instead — darker where subtitles are dense.
///
/// ## Why a node budget, not a zoom percent
///
/// The retired `SegmentTimelineLowZoomBlockVisibilityPolicy` switched on
/// `zoomPercent > 50`, which is a proxy for the wrong quantity: the cost of one
/// projection pass is proportional to the number of **visible nodes**, and that
/// depends on the subtitle count as much as on the zoom. A 3-subtitle project at
/// 20% zoom costs nothing; a 730-subtitle project at 60% costs everything. The
/// owner rejected the zoom-percent form for exactly that reason.
///
/// ## Threshold derivation (no magic number)
///
/// Device evidence, 658/662 (`timeline_vector_surface_budget`,
/// `subtitle_segment_vector_render` scope): a 730-subtitle document projected
/// **636 visible nodes in 2.59–2.95 ms per pass**. Taking the worst measured
/// pass, one visible node costs
///
///     perVisibleNodeProjectionMilliseconds = 2.95 / 636 ≈ 0.00464 ms
///
/// The interaction budget is `InteractionFrameBudgetPolicy.budgetMilliseconds()`
/// (4.166 ms at the 240 Hz target). The subtitle projection is one of the CPU
/// consumers that must all fit inside one input frame together with the ruler,
/// waveform/clip surfaces and the Core Animation commit, so it is allowed
/// `projectionBudgetShare` of that budget. The largest node count that still
/// fits is therefore
///
///     maxVisibleNodeCount = floor(budget * share / perNodeCost)
///                         = floor(4.1667 * 0.25 / 0.00464) = 224
///
/// The same threshold has a width form, which is what the owner sees: on a
/// viewport of `W` points the mean on-screen pitch at the switch point is
/// `W / maxVisibleNodeCount` (6.1 pt on a 1366 pt iPad viewport). Both forms are
/// the same inequality; there is only one tunable, and it is measured.
///
/// ## Hysteresis
///
/// The release point sits at the **geometric midpoint of one committed zoom
/// step** (`TimelineZoomState.zoomIn(multiplier: 1.5)`):
///
///     releaseRatio = 1 / sqrt(1.5) ≈ 0.8165
///
/// That is the widest band that still lets a single zoom step cross the switch
/// exactly once (0.667 < 0.8165 < 1.5 × 0.8165), and it is ~180× wider than the
/// ±1-visible-block jitter a pan produces at the threshold, so panning across
/// the boundary cannot flicker the lane.
///
/// ## Fail-closed
///
/// Every unproven precondition returns `.individualBlocks`, the exact existing
/// path: kill switch off, non-finite geometry, no viewport, a legible mean block
/// width, or a content width the strip raster cannot represent.
nonisolated enum SubtitleDensityStripActivationPolicy {
    // MARK: Measured inputs

    /// Visible node count of the 658/662 device measurement.
    static let measuredVisibleNodeCount = 636
    /// Worst measured projection pass at that node count, in milliseconds.
    static let measuredProjectionMillisecondsAtMeasuredCount = 2.95
    /// Share of one input-frame budget the subtitle projection may consume.
    /// The remaining three quarters belong to the other synchronized surfaces
    /// and the Core Animation commit.
    static let projectionBudgetShare = 0.25
    /// Committed zoom step multiplier (`TimelineZoomState.zoomIn`).
    static let committedZoomStepMultiplier = 1.5

    static var perVisibleNodeProjectionMilliseconds: Double {
        guard measuredVisibleNodeCount > 0 else { return 0 }
        return measuredProjectionMillisecondsAtMeasuredCount
            / Double(measuredVisibleNodeCount)
    }

    /// Visible-node count at which one projection pass exhausts this surface's
    /// share of the interaction budget.
    static func maxVisibleNodeCount(
        budgetMilliseconds: Double = InteractionFrameBudgetPolicy.budgetMilliseconds()
    ) -> Int {
        let perNode = perVisibleNodeProjectionMilliseconds
        guard perNode > 0, budgetMilliseconds.isFinite, budgetMilliseconds > 0 else {
            return .max
        }
        let allowance = budgetMilliseconds * projectionBudgetShare
        return max(1, Int((allowance / perNode).rounded(.down)))
    }

    /// Geometric midpoint of one committed zoom step.
    static var hysteresisReleaseRatio: Double {
        1 / committedZoomStepMultiplier.squareRoot()
    }

    /// Node count at or below which an active strip returns to individual
    /// blocks.
    static func releaseVisibleNodeCount(
        budgetMilliseconds: Double = InteractionFrameBudgetPolicy.budgetMilliseconds()
    ) -> Int {
        let enter = maxVisibleNodeCount(budgetMilliseconds: budgetMilliseconds)
        guard enter != .max else { return .max }
        return max(1, Int((Double(enter) * hysteresisReleaseRatio).rounded(.down)))
    }

    // MARK: Kill switch

    static let defaultIsEnabled = true

    static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_SUBTITLE_DENSITY_STRIP") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()

    // MARK: Decision

    nonisolated enum Presentation: String, Equatable, Sendable {
        /// Exact existing path: one retained vector node per visible subtitle.
        case individualBlocks = "individual_blocks"
        /// Density strip; only selection/highlight keeps an individual node.
        case densityStrip = "density_strip"

        var usesDensityStrip: Bool { self == .densityStrip }
    }

    nonisolated enum Reason: String, Equatable, Sendable {
        case killSwitchOff = "kill_switch_off"
        case invalidGeometry = "invalid_geometry"
        /// Mean on-screen block pitch is wide enough that the block still shows
        /// its own chrome, so it must never be replaced by a strip.
        case legibleBlockWidth = "legible_block_width"
        /// The strip raster cannot represent this content width.
        case rasterWidthUnsupported = "raster_width_unsupported"
        case underNodeBudget = "under_node_budget"
        case overNodeBudget = "over_node_budget"
        /// Inside the hysteresis band: the previous decision stands.
        case hysteresisHold = "hysteresis_hold"
    }

    nonisolated struct Decision: Equatable, Sendable {
        let presentation: Presentation
        let reason: Reason
        let visibleNodeCount: Int
        let enterVisibleNodeCount: Int
        let releaseVisibleNodeCount: Int

        var usesDensityStrip: Bool { presentation.usesDensityStrip }
    }

    /// One activation decision.
    ///
    /// - Parameters:
    ///   - visibleNodeCount: nodes the exact path would project this pass.
    ///   - viewportWidth: visible width in points.
    ///   - contentWidth: zoomed content width in points.
    ///   - legibleBlockWidth: narrowest mean pitch that still renders per-block
    ///     chrome (pass `SubtitleSegmentArrowVisibilityPolicy
    ///     .minimumSegmentWidthForArrows(...)` from the render config).
    ///   - wasActive: previous decision, for hysteresis.
    static func resolve(
        visibleNodeCount: Int,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        legibleBlockWidth: CGFloat,
        wasActive: Bool,
        isEnabled: Bool = SubtitleDensityStripActivationPolicy.isEnabled,
        budgetMilliseconds: Double = InteractionFrameBudgetPolicy.budgetMilliseconds()
    ) -> Decision {
        let enter = maxVisibleNodeCount(budgetMilliseconds: budgetMilliseconds)
        let release = releaseVisibleNodeCount(budgetMilliseconds: budgetMilliseconds)

        func decide(_ presentation: Presentation, _ reason: Reason) -> Decision {
            Decision(
                presentation: presentation,
                reason: reason,
                visibleNodeCount: max(0, visibleNodeCount),
                enterVisibleNodeCount: enter,
                releaseVisibleNodeCount: release
            )
        }

        guard isEnabled else { return decide(.individualBlocks, .killSwitchOff) }
        guard viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              visibleNodeCount > 0 else {
            return decide(.individualBlocks, .invalidGeometry)
        }
        guard TimelineSegmentSurfaceRasterPlan.supportsSurface(
            currentContentWidth: contentWidth
        ) else {
            return decide(.individualBlocks, .rasterWidthUnsupported)
        }
        // Width guard: a lane whose mean pitch still fits per-block chrome keeps
        // its blocks no matter how many are on screen. Contract 12 (every timed
        // subtitle keeps block and text) can only be traded where no block could
        // draw either one.
        let meanBlockWidth = viewportWidth / CGFloat(visibleNodeCount)
        if legibleBlockWidth.isFinite, meanBlockWidth >= legibleBlockWidth {
            return decide(.individualBlocks, .legibleBlockWidth)
        }
        if visibleNodeCount > enter {
            return decide(.densityStrip, .overNodeBudget)
        }
        if visibleNodeCount <= release {
            return decide(.individualBlocks, .underNodeBudget)
        }
        return decide(
            wasActive ? .densityStrip : .individualBlocks,
            .hysteresisHold
        )
    }
}

/// Why the subtitle lane was (or was not) painted by this evaluation.
///
/// ## Why this exists
///
/// The 664 device A/B could not be read at all. Both arms produced **zero**
/// `timeline_vector_surface_budget` rows for `subtitle_segment_vector_geometry`
/// and zero strip rows, so "the strip never activated", "the strip activated and
/// cost nothing" and "the surface never ran" were indistinguishable. The cause
/// was the earlier ownership window: outside pinch and the commit settle the
/// subtitle vector scene did not present, so it also never reached the sampled
/// budget row. The shipping scene is now persistent, but the `notOwned` state
/// remains useful for fail-closed diagnostics and A/B coverage.
///
/// A surface that does not run must therefore say so. `ownership` separates
/// "did not own the lane" from "owned it and chose blocks" from "owned it and
/// chose the strip", and `suppressedByOwnershipWindowCount` carries how many
/// evaluations were skipped since the previous row.
nonisolated enum SubtitleDensityStripPresentationOwnership: String, Equatable, Sendable {
    /// The scene was asked to present but the SwiftUI page owns the lane.
    case notOwned = "not_owned"
    /// Live pinch input.
    case pinch
    /// Post-pinch commit, before the SwiftUI page materializes.
    case commitSettle = "commit_settle"
    /// Persistent vector-base presentation outside pinch.
    case settled
}

nonisolated enum SubtitleDensityStripDiagnostics {
    /// Log event name. One row per decision change, per first evaluation and
    /// per sampling interval — never per input frame.
    static let event = "subtitle_density_strip_decision"

    /// Sampling interval for an unchanged decision, in evaluations.
    static let unchangedSampleInterval = 240

    static func fields(
        decision: SubtitleDensityStripActivationPolicy.Decision,
        ownership: SubtitleDensityStripPresentationOwnership,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        legibleBlockWidth: CGFloat,
        bandCount: Int,
        bandFrameSpan: Int,
        documentSegmentCount: Int,
        textureRebuildCount: Int,
        suppressedByOwnershipWindowCount: Int,
        evaluationCount: Int
    ) -> [String: AutomationLogValue] {
        let meanBlockWidth = decision.visibleNodeCount > 0
            ? viewportWidth / CGFloat(decision.visibleNodeCount)
            : 0
        return [
            "presentation": .string(decision.presentation.rawValue),
            "reason": .string(decision.reason.rawValue),
            "presentation_ownership": .string(ownership.rawValue),
            "kill_switch_enabled": .bool(
                SubtitleDensityStripActivationPolicy.isEnabled
            ),
            "visible_node_count": .int(decision.visibleNodeCount),
            "enter_visible_node_count": .int(decision.enterVisibleNodeCount),
            "release_visible_node_count": .int(decision.releaseVisibleNodeCount),
            "mean_block_width_pt": .double(round2(Double(meanBlockWidth))),
            "legible_block_width_pt": .double(round2(Double(legibleBlockWidth))),
            "content_width": .double(round2(Double(contentWidth))),
            "viewport_width": .double(round2(Double(viewportWidth))),
            "band_count": .int(max(0, bandCount)),
            "band_frame_span": .int(max(0, bandFrameSpan)),
            "document_segment_count": .int(max(0, documentSegmentCount)),
            "texture_rebuild_count": .int(max(0, textureRebuildCount)),
            "suppressed_by_ownership_window_count": .int(
                max(0, suppressedByOwnershipWindowCount)
            ),
            "evaluation_count": .int(max(0, evaluationCount)),
            "status": .string("ok")
        ]
    }

    private static func round2(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return (value * 100).rounded() / 100
    }
}
