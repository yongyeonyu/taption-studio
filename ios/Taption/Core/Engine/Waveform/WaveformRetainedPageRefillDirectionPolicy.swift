import CoreGraphics
import Foundation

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
/// 1. `advanced(_:contentOffsetX:viewportWidth:contentWidth:)` — the live
///    direction signal, derived only from the `contentOffsetX` the retained
///    page already receives on every input frame. No frame→X conversion, no
///    clock, no gesture coupling, no allocation.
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
    static func advanced(
        _ state: WaveformRetainedPageRefillDirectionState,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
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

/// Thin per-lane owner of the pure signal above.
///
/// Reference type for the same reason `WaveformRetainedRenderWindowCache` is
/// one: the retained page is resolved from inside a SwiftUI body, which may not
/// write `@State`, but may sample a `@State`-held object. One stored struct,
/// no publishing, no allocation per sample.
nonisolated final class WaveformRetainedPageRefillDirectionTracker {
    private var state = WaveformRetainedPageRefillDirectionState()

    var currentDirection: SubtitleSegmentMaterializationDirection {
        state.direction
    }

    /// Samples the live content offset for this input frame and returns the
    /// direction the retained page should refill toward.
    @discardableResult
    func direction(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> SubtitleSegmentMaterializationDirection {
        state = WaveformRetainedPageRefillDirectionPolicy.advanced(
            state,
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
        return state.direction
    }
}
