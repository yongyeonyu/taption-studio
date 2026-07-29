import CoreGraphics
import Foundation

/// Owner build 663 live regression: dragging a subtitle's END handle collapsed
/// the segment to the minimum duration. Device log (session
/// `633850C9-…`, 00:10:22):
///
/// - `drag_begin`  : `location_x = 93795.3`, `translation_x = 0`  → frame 47091
/// - `drag_changed`: `location_x =   368.8`, `translation_x = -93426.5` → frame 191
///
/// The finger did not move 93,426 pt in 298 ms. The gesture's named coordinate
/// space (`TimelineBoundaryDragCoordinateSpace`) stopped resolving against the
/// translated timeline CONTENT view and started resolving against the viewport
/// (the delta equals the live `content_offset_x` of ~-93,419), because the
/// editor re-laid out mid-drag when the software keyboard appeared. Every
/// later sample of that drag was already in the wrong space, so the release
/// committed frame 143 and the model clamped the segment to `start + minimum`.
///
/// Invariant used here: a touch that is physically on screen always maps to a
/// content-space X inside the currently visible content window. A sample far
/// outside it proves the coordinate space changed under the gesture, so the
/// sample is rejected and the last good one is kept (fail-closed).
///
/// Pure/nonisolated: no SwiftUI, no view state.
nonisolated enum SubtitleBoundaryDragCoordinateContinuityPolicy {
    /// Slack added on both sides of the visible content window. Absorbs the
    /// one-frame lag between an auto-scroll content offset and the props the
    /// handle view was rendered with, plus the handle's own touch extent.
    static let visibleWindowMarginRatio: CGFloat = 0.5
    static let minimumVisibleWindowMargin: CGFloat = 240

    enum Verdict: Equatable, Sendable {
        case accepted
        /// Sample rejected; `reason` is recorded in diagnostics.
        case rejected(reason: String)

        var isAccepted: Bool {
            self == .accepted
        }

        var rejectionReason: String {
            switch self {
            case .accepted:
                return ""
            case let .rejected(reason):
                return reason
            }
        }
    }

    /// Decides whether a drag sample's content-space X can belong to the
    /// coordinate space this drag started in.
    ///
    /// Fail-open (accepts) whenever the geometry needed to prove a violation is
    /// missing or the content is not scrollable — an unproven precondition must
    /// never block a legitimate drag.
    static func evaluate(
        locationX: CGFloat,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> Verdict {
        guard locationX.isFinite,
              contentOffsetX.isFinite,
              viewportWidth.isFinite,
              contentWidth.isFinite,
              viewportWidth > 0,
              contentWidth > viewportWidth else {
            return .accepted
        }
        let visibleLeft = -contentOffsetX
        let visibleRight = visibleLeft + viewportWidth
        let margin = max(minimumVisibleWindowMargin, viewportWidth * visibleWindowMarginRatio)
        if locationX < visibleLeft - margin {
            return .rejected(reason: "location_left_of_visible_content_window")
        }
        if locationX > visibleRight + margin {
            return .rejected(reason: "location_right_of_visible_content_window")
        }
        return .accepted
    }

    /// Release-time fail-closed check: a single drag may only commit a frame it
    /// actually previewed. `previewRange` is the span of accepted preview
    /// frames of this drag session.
    ///
    /// Returns the frame that may be committed. When the release frame is
    /// outside the previewed span, the last accepted preview frame wins, so a
    /// corrupted final sample can never write a destination the user never saw.
    static func committedFrame(
        releaseFrame: Int,
        lastAcceptedPreviewFrame: Int?,
        previewRange: ClosedRange<Int>?,
        toleranceFrames: Int = 0
    ) -> (frame: Int, didFailClosed: Bool) {
        guard let lastAcceptedPreviewFrame, let previewRange else {
            return (releaseFrame, false)
        }
        let tolerance = max(0, toleranceFrames)
        let lower = previewRange.lowerBound - tolerance
        let upper = previewRange.upperBound + tolerance
        guard releaseFrame < lower || releaseFrame > upper else {
            return (releaseFrame, false)
        }
        return (lastAcceptedPreviewFrame, true)
    }
}
