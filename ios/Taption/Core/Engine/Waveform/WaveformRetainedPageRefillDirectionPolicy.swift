import CoreGraphics
import Foundation
import QuartzCore
import os

/// Resolved refill geometry of one retained timeline page, in viewports.
///
/// `trailing + 1 + leading` is always the granted capacity: the visible
/// viewport is the `1`, and the whole remaining budget is split between the
/// page kept behind the viewport and the runway prefetched ahead of it.
nonisolated struct WaveformRetainedPageRefillWindow: Equatable, Sendable {
    /// Viewports retained BEHIND the visible viewport.
    let trailingViewportCount: CGFloat
    /// Viewports refilled AHEAD of the visible viewport.
    let leadingViewportCount: CGFloat

    /// Always equals the granted capacity.
    var residentViewportCount: CGFloat {
        trailingViewportCount + 1 + leadingViewportCount
    }

    var isSymmetric: Bool {
        trailingViewportCount == leadingViewportCount
    }
}

/// Per-input-frame state of the live scroll/pan direction signal.
///
/// Value type on purpose: the step function below is pure, so the direction
/// table is unit-testable without a view, a gesture or a clock, and sampling it
/// on the hot path costs one struct copy and no allocation.
nonisolated struct WaveformRetainedPageRefillDirectionState: Equatable, Sendable {
    /// Content offset the current travel is measured from. `nil` before the
    /// first sample.
    var anchorContentOffsetX: CGFloat?
    /// Geometry the anchor was taken in. Offsets from a different viewport or
    /// content width are not comparable, so a change re-anchors symmetrically.
    var viewportWidth: CGFloat = 0
    var contentWidth: CGFloat = 0
    var direction = SubtitleSegmentMaterializationDirection.stationary
    var idleSampleCount = 0
}

/// Owner item ("Adaptive retained-page capacity and I/O throughput" →
/// directional residency): `AdaptiveRetainedPageCapacityPolicy` already accepts
/// a movement `direction`, but no waveform/ruler/clip caller ever supplied one,
/// so the retained page stayed symmetric even during a sustained pan — half of
/// the adaptive 5–10 viewport budget was spent behind a viewport that was
/// moving away from it.
///
/// This policy owns the two pure functions that were missing:
///
/// 1. `advanced(_:contentOffsetX:viewportWidth:contentWidth:isInteractionActive:)`
///    — the live direction signal, derived only from the `contentOffsetX` the
///    retained page already receives on every input frame. No frame→X
///    conversion, no clock, no allocation. The one gesture coupling is
///    deliberate and one-way: while a physical interaction is active the
///    committed direction is HELD, because the page it places is not being
///    re-rasterized then (see `advanced`).
/// 2. `refillWindow(direction:residentViewportCount:)` — the
///    `(direction, capacity) -> refill window` table. Trailing padding is
///    delegated to `AdaptiveRetainedPageCapacityPolicy` so the biased page and
///    the symmetric page keep exactly one source of truth.
///
/// Symmetric is the fail-safe: an unknown, idle, discontinuous (seek/jump) or
/// geometry-changed (zoom/rotation) signal resolves to `.stationary`, which
/// reproduces the shipping centered page exactly.
nonisolated enum WaveformRetainedPageRefillDirectionPolicy {
    /// Sustained travel, as a fraction of one viewport, before the refill
    /// window commits to a direction. Viewport-relative on purpose: iPad and
    /// iPhone commit after the same proportional travel, so public behavior
    /// stays identical while only the point distance differs.
    static let movementViewportFraction: CGFloat = 0.02
    /// At or below this the sample counts as no movement at all.
    static let idleViewportFraction: CGFloat = 0.001
    /// A single sample of a full viewport or more is a jump (frame jump, seek,
    /// programmatic recenter), not a scroll. No real fling reaches one viewport
    /// inside one input frame, so a jump re-anchors symmetrically instead of
    /// biasing a page the user never scrolled toward.
    static let discontinuityViewportFraction: CGFloat = 1
    /// Consecutive no-movement samples before the window returns to symmetric.
    /// Above one on purpose: SwiftUI may evaluate the retained-page body more
    /// than once for the same input frame, and a duplicate evaluation must not
    /// read as "the user stopped".
    static let idleSampleCountBeforeSymmetric = 3

    /// Pure step function: previous state + this frame's live content offset ->
    /// next state. `state.direction` is the signal the refill window consumes.
    ///
    /// ## `isInteractionActive` — sample-and-hold for the whole gesture
    ///
    /// Both consumers of this signal place a page whose PIXELS are already
    /// baked: the waveform/ruler pixel window
    /// (`WaveformRetainedRenderWindowPolicy.centeredResidentPixelWindow`) and
    /// the retained content layer's placement AND clip
    /// (`TimelineRetainedContentLayerGeometry.residentWindow`). A committed
    /// direction moves that placement discontinuously — the trailing pad jumps
    /// from the symmetric `(capacity - 1) / 2` to `1` viewport forward, or to
    /// `capacity - 2` backward, i.e. 0.5 viewports at the four-viewport floor
    /// and 3.5 viewports at the ten-viewport ceiling — while the commit
    /// threshold is only 2% of a viewport of travel.
    ///
    /// During a physical gesture the retained page is deliberately NOT
    /// re-rasterized per input frame (that is the whole point of the retained
    /// path), so a mid-gesture re-placement can only be paid for by a full
    /// re-raster of a 4–10 viewport page. Build 34 field evidence (owner
    /// recording `ScreenRecording_08-04-2026 20-46-46_1.mov`, whole-segment
    /// move drag) shows exactly that cost: the waveform lane rendered nothing
    /// for 567 ms (frames 533–600 at 120 fps) while the ruler, ruler labels and
    /// clip lanes — including the ruler that shares the SAME retained page —
    /// kept rendering unchanged.
    ///
    /// So the direction is sampled and held: while an interaction is active the
    /// committed direction cannot change, and the anchor keeps tracking the
    /// live offset so gesture travel can never commit late after release. Idle,
    /// playback-follow and programmatic navigation are untouched — with
    /// `isInteractionActive == false` this function is byte-identical to the
    /// shipping step function, so the directional-refill benefit survives
    /// everywhere a rebuild is actually allowed to happen.
    static func advanced(
        _ state: WaveformRetainedPageRefillDirectionState,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        isInteractionActive: Bool = false
    ) -> WaveformRetainedPageRefillDirectionState {
        guard contentOffsetX.isFinite,
              viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0 else {
            return WaveformRetainedPageRefillDirectionState()
        }
        guard let anchorContentOffsetX = state.anchorContentOffsetX,
              state.viewportWidth == viewportWidth,
              state.contentWidth == contentWidth else {
            return WaveformRetainedPageRefillDirectionState(
                anchorContentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
        }
        if isInteractionActive {
            // Hold. The anchor still follows the live offset, so the travel a
            // gesture performs is consumed here instead of being handed to the
            // first post-release sample as one late commit.
            var held = state
            held.anchorContentOffsetX = contentOffsetX
            held.idleSampleCount = 0
            return held
        }

        // Every retained-page owner reads the visible left edge as
        // `-contentOffsetX`, so a DECREASING content offset moves the viewport
        // toward later frames. Reused as-is; this is not a new transform.
        let visibleLeftDelta = anchorContentOffsetX - contentOffsetX
        let travel = abs(visibleLeftDelta)
        var next = state

        if travel >= viewportWidth * discontinuityViewportFraction {
            next.direction = .stationary
            next.anchorContentOffsetX = contentOffsetX
            next.idleSampleCount = 0
            return next
        }
        if travel >= viewportWidth * movementViewportFraction {
            next.direction = visibleLeftDelta > 0
                ? .towardLaterFrames
                : .towardEarlierFrames
            next.anchorContentOffsetX = contentOffsetX
            next.idleSampleCount = 0
            return next
        }
        if travel <= viewportWidth * idleViewportFraction {
            next.idleSampleCount = min(
                idleSampleCountBeforeSymmetric,
                state.idleSampleCount + 1
            )
            if next.idleSampleCount >= idleSampleCountBeforeSymmetric {
                next.direction = .stationary
                next.anchorContentOffsetX = contentOffsetX
            }
            return next
        }
        // Moving, but not yet far enough to commit: keep the anchor so slow,
        // steady travel accumulates instead of being discarded frame by frame.
        next.idleSampleCount = 0
        return next
    }

    /// The `(direction, capacity) -> refill window` table.
    ///
    /// Forward keeps exactly the safety page behind and spends everything else
    /// on the leading runway; backward is its mirror; stationary/unknown is the
    /// centered page. Capacity is always fully assigned, so a biased page is
    /// never larger or smaller than the symmetric one.
    static func refillWindow(
        direction: SubtitleSegmentMaterializationDirection?,
        residentViewportCount: CGFloat,
        recentCenterFrameDelta: Int = 0
    ) -> WaveformRetainedPageRefillWindow {
        let count = AdaptiveRetainedPageCapacityPolicy.clamped(
            residentViewportCount
        )
        let trailing = AdaptiveRetainedPageCapacityPolicy
            .trailingPaddingViewportCount(
                residentViewportCount: count,
                direction: direction,
                recentCenterFrameDelta: recentCenterFrameDelta
            )
        return WaveformRetainedPageRefillWindow(
            trailingViewportCount: trailing,
            leadingViewportCount: max(0, count - 1 - trailing)
        )
    }
}

/// Build-36 device evidence ("드래그 중 웨이브폼이 사라짐", session
/// `A028F4BB-…`, 252 `waveform_surface_state` rows): 30 of the 36
/// `page_replaced` rows carry `interaction_active=false`. The physical gate
/// (`BackgroundAnalysisInteractionGate`) releases on TOUCH-UP, but an iOS scroll
/// keeps moving through deceleration, so the direction hold and the capacity
/// hold both disarmed while the content offset was still travelling — and the
/// very next resolve re-placed and re-rastered a 4–10 viewport page in the
/// middle of visible motion.
///
/// This is the missing half of the gate: a SETTLE hold, derived only from the
/// `contentOffsetX` the retained lanes already sample.
///
/// - It holds while the offset is still changing.
/// - It releases `stationarySampleCountBeforeRelease` stationary samples after
///   motion stops — the same idle-run rule the direction step function already
///   uses, so a duplicate SwiftUI body evaluation cannot read as "the user
///   stopped".
/// - It ALSO releases after `maximumHoldSeconds` without a moving sample. The
///   sampling rule alone could latch if the last sample of a fling were the last
///   body evaluation ever; a hold that can outlive the motion it protects would
///   freeze adaptive capacity for the rest of the session.
nonisolated enum WaveformRetainedPageSettleHoldPolicy {
    /// Consecutive stationary samples before the settle hold releases. Same
    /// value, and same reason, as
    /// `WaveformRetainedPageRefillDirectionPolicy.idleSampleCountBeforeSymmetric`.
    static let stationarySampleCountBeforeRelease =
        WaveformRetainedPageRefillDirectionPolicy.idleSampleCountBeforeSymmetric
    /// Fail-safe ceiling. iOS scroll deceleration is well under this, so a real
    /// fling always releases through the sample rule; this only bounds the case
    /// where sampling stops.
    static let maximumHoldSeconds: TimeInterval = 1.5

    /// Pure decision: `(last motion, stationary run, now) -> still settling?`.
    static func isHolding(
        lastMotionAt: TimeInterval?,
        stationarySampleCount: Int,
        now: TimeInterval
    ) -> Bool {
        guard let lastMotionAt else { return false }
        guard stationarySampleCount < stationarySampleCountBeforeRelease else {
            return false
        }
        guard now.isFinite, lastMotionAt.isFinite else { return false }
        return now - lastMotionAt < maximumHoldSeconds
    }
}

/// The one settle hold every retained lane resolves against.
///
/// Shared for the same reason `AdaptiveRetainedPageCapacityHold` is shared: the
/// waveform/ruler page, the retained content layer and the capacity policy must
/// all agree that the same deceleration is still in flight, or one of them
/// re-places its page while the others hold theirs.
nonisolated final class WaveformRetainedPageSettleHold: Sendable {
    static let shared = WaveformRetainedPageSettleHold()

    private struct State {
        var lastMotionAt: TimeInterval?
        var stationarySampleCount = 0
    }

    private let state = OSAllocatedUnfairLock<State>(initialState: State())

    /// Feeds one sampled input frame in. `isMoving` is the direction tracker's
    /// own measurement, so no lane needs a second motion definition.
    func recordSample(
        isMoving: Bool,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        state.withLock { current in
            if isMoving {
                current.lastMotionAt = now
                current.stationarySampleCount = 0
            } else if current.lastMotionAt != nil {
                current.stationarySampleCount = min(
                    WaveformRetainedPageSettleHoldPolicy
                        .stationarySampleCountBeforeRelease,
                    current.stationarySampleCount + 1
                )
            }
        }
    }

    func isHolding(now: TimeInterval = CACurrentMediaTime()) -> Bool {
        state.withLock { current in
            WaveformRetainedPageSettleHoldPolicy.isHolding(
                lastMotionAt: current.lastMotionAt,
                stationarySampleCount: current.stationarySampleCount,
                now: now
            )
        }
    }

    /// Physical gate OR settling. This is the value the retained-page CAPACITY
    /// hold consumes, so touch-up no longer disarms it in the middle of visible
    /// motion. The direction signal deliberately keeps the physical gate — see
    /// `WaveformRetainedPageRefillDirectionTracker.direction`.
    static func isRetainedPageHoldActive(
        now: TimeInterval = CACurrentMediaTime()
    ) -> Bool {
        BackgroundAnalysisInteractionGate.shared.isInteractionActive
            || shared.isHolding(now: now)
    }

    /// Test-only reset; production never needs it because the hold is bounded
    /// by both the stationary run and the wall-clock ceiling.
    func reset() {
        state.withLock { $0 = State() }
    }
}

/// Thin per-lane owner of the pure signal above.
///
/// Reference type for the same reason `WaveformRetainedRenderWindowCache` is
/// one: the retained page is resolved from inside a SwiftUI body, which may not
/// write `@State`, but may sample a `@State`-held object. One stored struct,
/// no publishing, no allocation per sample.
nonisolated final class WaveformRetainedPageRefillDirectionTracker {
    private var state = WaveformRetainedPageRefillDirectionState()
    /// Last offset this tracker saw, kept independently of the policy anchor:
    /// the anchor is consumed by the interaction hold, and the settle hold must
    /// keep measuring motion during that hold too, otherwise touch-up would
    /// start the release countdown while the fling is still travelling.
    private var lastSampledContentOffsetX: CGFloat?

    var currentDirection: SubtitleSegmentMaterializationDirection {
        state.direction
    }

    /// Samples the live content offset for this input frame and returns the
    /// direction the retained page should refill toward.
    ///
    /// `isInteractionActive` stays the PHYSICAL gate. The settle hold is fed
    /// from here but deliberately does not gate the direction: a committed
    /// direction requires 2% of a viewport of sustained travel, and holding it
    /// through deceleration as well would mean a sustained pan could never
    /// commit a direction at all — the directional-refill feature would only
    /// ever act after the motion it was meant to run ahead of. The build-36
    /// mid-momentum re-placements are capacity changes, not direction commits:
    /// their `content_offset_x` moved 5 pt between rows (well under the 27 pt
    /// commit threshold at a 1366 pt viewport) while the governor's live budget
    /// moved 343 MB -> 380 MB in the same window.
    ///
    /// Tests inject every value explicitly.
    @discardableResult
    func direction(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        isInteractionActive: Bool =
            BackgroundAnalysisInteractionGate.shared.isInteractionActive,
        settleHold: WaveformRetainedPageSettleHold? = .shared,
        now: TimeInterval = CACurrentMediaTime()
    ) -> SubtitleSegmentMaterializationDirection {
        settleHold?.recordSample(
            isMoving: isMovingSample(
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth
            ),
            now: now
        )
        state = WaveformRetainedPageRefillDirectionPolicy.advanced(
            state,
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            isInteractionActive: isInteractionActive
        )
        return state.direction
    }

    /// Same "is this sample movement at all" threshold the step function uses,
    /// measured against this tracker's own previous sample.
    private func isMovingSample(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat
    ) -> Bool {
        defer {
            if contentOffsetX.isFinite {
                lastSampledContentOffsetX = contentOffsetX
            }
        }
        guard contentOffsetX.isFinite,
              viewportWidth.isFinite, viewportWidth > 0,
              let previous = lastSampledContentOffsetX else {
            return false
        }
        return abs(previous - contentOffsetX)
            > viewportWidth
            * WaveformRetainedPageRefillDirectionPolicy.idleViewportFraction
    }
}
