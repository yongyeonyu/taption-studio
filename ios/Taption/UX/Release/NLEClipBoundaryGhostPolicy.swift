import CoreGraphics
import Foundation

/// Owner queue (2026-07-11, "클립 경계 그림자 프리뷰"):
/// "클립 선택 후 클립 경계면 조정 진행 시 클립 경계면이 그림자 처럼 미리보기
/// 되어야 한(다)" — after selecting a clip, dragging its boundary (the
/// leading/trailing trim handle) must PREVIEW the destination boundary like a
/// shadow while dragging and commit the trim only on release.
///
/// This is the SHADOW-then-release-commit contract KPD-147 gave the playhead
/// cut-boundary arrows (``PlayheadCutBoundaryArrowPolicy``), applied to the
/// DISTINCT selected-clip trim path. The two paths do not share a commit:
/// - Playhead arrows move a cut-boundary marker via
///   `ContentViewModel.adjustCutBoundary` (edits `timelineCutBoundaryCandidates`).
/// - The selected-clip trim re-times the clip (source in/out + downstream
///   ripple) via `ContentViewModel.adjustSelectedNLEClip`, driven from
///   `NLEClipStripView`'s trim drag through the `onAdjustClip(edge,
///   direction, frameDelta)` closure. This policy resolves the ghost for that
///   second path and emits the same `(edge, direction, frameDelta)` tuple the
///   existing trim commit already consumes, so release reuses that path
///   unchanged.
///
/// Pure geometry/decision half so the whole flow is unit-testable off-device
/// (mirrors ``PlayheadCutBoundaryArrowPolicy`` / ``NLEClipTrimStagedInteractionPolicy``):
/// given the dragged edge's current timeline frame, the drag translation, and
/// the achievable frame range for that edge, it resolves the frame-quantized
/// ghost destination and the release commit. The SwiftUI rendering and the
/// drag gesture stay UI-only in `NLEClipStripView`; this type carries no
/// UIKit/SwiftUI and no `ContentViewModel`.
nonisolated enum NLEClipBoundaryGhostPolicy {
    /// The release commit for a selected-clip boundary drag: the exact tuple
    /// the existing trim path (`onAdjustClip` → `adjustSelectedNLEClip`)
    /// already consumes. `frameDelta` is the boundary's net move to the ghost
    /// destination, so release lands the boundary where the shadow showed it.
    nonisolated struct Commit: Equatable, Sendable {
        let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection
        let frameDelta: Int
    }

    nonisolated struct Output: Equatable, Sendable {
        /// Frame-quantized ghost destination for the dragged edge, clamped to
        /// the achievable range. Equals the edge's current frame when the drag
        /// has no net effect (render no shadow offset / nothing to commit).
        let ghostBoundaryFrame: Int
        /// Release commit, or `nil` for a no-effect release (zero quantized
        /// delta, or a drag pinned against a bound) — matches the existing
        /// trim "cancel" path so the `adjustSelectedNLEClip` unavailable
        /// refusal is never entered.
        let commit: Commit?

        var movesBoundary: Bool { commit != nil }
    }

    // MARK: - Translation → frames

    /// Frame-quantized signed drag delta. Position-based, exactly like
    /// ``PlayheadCutBoundaryArrowPolicy/signedFrameDelta`` (no edge inversion):
    /// dragging right always moves the boundary to a LATER frame for both the
    /// leading and trailing edge, so the shadow tracks the finger. The
    /// lengthen/shorten direction is derived afterwards from which edge moved
    /// and which way.
    static func signedFrameDelta(
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        guard translationX.isFinite else { return 0 }
        let resolvedContentWidth = max(contentWidth, 1)
        let framesPerPoint = Double(max(totalFrames, 1)) / Double(resolvedContentWidth)
        return Int((Double(translationX) * framesPerPoint).rounded(.towardZero))
    }

    // MARK: - Ghost destination

    /// The frame-quantized ghost destination for the dragged edge, clamped to
    /// `[lowerBoundFrame, upperBoundFrame]` — the achievable range the caller
    /// derives from the clip's current frames and its
    /// ``NLEMulticlipTimelinePlanner/ClipAdjustmentAvailability`` (leading edge:
    /// `[start − lengthenRoom, end − minimumFrames]`; trailing edge:
    /// `[start + minimumFrames, end + lengthenRoom]`). Bounds are normalized so
    /// a caller passing them reversed still clamps sanely.
    static func ghostBoundaryFrame(
        edgeFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat,
        lowerBoundFrame: Int,
        upperBoundFrame: Int
    ) -> Int {
        let lower = min(lowerBoundFrame, upperBoundFrame)
        let upper = max(lowerBoundFrame, upperBoundFrame)
        let raw = edgeFrame + signedFrameDelta(
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
        return max(lower, min(upper, raw))
    }

    // MARK: - Resolve (preview + commit)

    /// Resolve a drag sample. During drag (`onChanged`) the view renders the
    /// shadow at ``Output/ghostBoundaryFrame``; on release (`onEnded`) it
    /// forwards ``Output/commit`` (when non-nil) straight to the existing
    /// `onAdjustClip(edge, direction, frameDelta)` trim path. Because both the
    /// shadow and the commit derive from the same clamped ghost frame, release
    /// always lands the boundary exactly where the shadow showed it.
    ///
    /// A zero net move (quantized delta of 0, or an edge pinned against a
    /// bound) yields `commit == nil` and `ghostBoundaryFrame == edgeFrame`.
    static func resolve(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        edgeFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat,
        lowerBoundFrame: Int,
        upperBoundFrame: Int
    ) -> Output {
        let ghostFrame = ghostBoundaryFrame(
            edgeFrame: edgeFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            lowerBoundFrame: lowerBoundFrame,
            upperBoundFrame: upperBoundFrame
        )
        let netFrames = ghostFrame - edgeFrame
        guard netFrames != 0 else {
            return Output(ghostBoundaryFrame: ghostFrame, commit: nil)
        }
        return Output(
            ghostBoundaryFrame: ghostFrame,
            commit: Commit(
                edge: edge,
                direction: direction(edge: edge, netFrames: netFrames),
                frameDelta: abs(netFrames)
            )
        )
    }

    /// Which trim the boundary move represents. The leading edge moving to a
    /// LATER frame shortens the clip from the front; the trailing edge moving
    /// to a later frame lengthens it — and vice-versa. Matches the sign
    /// convention `NLEClipTrimStagedInteractionPolicy` commits with.
    static func direction(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        netFrames: Int
    ) -> NLEMulticlipTimelinePlanner.ClipAdjustmentDirection {
        switch edge {
        case .leading:
            return netFrames > 0 ? .shorten : .lengthen
        case .trailing:
            return netFrames > 0 ? .lengthen : .shorten
        }
    }
}
