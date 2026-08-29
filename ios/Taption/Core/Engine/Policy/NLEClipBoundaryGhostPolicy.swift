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
///   unchanged. For a leading-edge shorten, the ghost still tracks the
///   finger's source cut point; release then ripple-closes that removal, so
///   the selected clip's final timeline start stays anchored instead of
///   landing at the ghost frame.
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
    /// already consumes. `frameDelta` is the dragged edge's net move to the
    /// ghost destination. A leading-edge shorten subsequently ripple-closes
    /// that removal, so its final timeline start remains anchored.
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
        /// Kind of the magnet target `ghostBoundaryFrame` snapped onto
        /// (`"playhead"`, `"subtitle"`, `"cut_exact"`, …), or `nil` when the
        /// sample resolved without snapping.
        var snappedCandidateKind: String? = nil

        var movesBoundary: Bool { commit != nil }
        var didSnap: Bool { snappedCandidateKind != nil }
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
    /// always removes or reveals exactly the number of frames shown. A
    /// leading-edge shorten then ripple-closes that removed range, so its final
    /// timeline boundary is not expected to stay at the pre-ripple ghost.
    ///
    /// A zero net move (quantized delta of 0, or an edge pinned against a
    /// bound) yields `commit == nil` and `ghostBoundaryFrame == edgeFrame`.
    ///
    /// With a non-nil `snap` (owner 2026-07-25 "컷 길이 조정 자석 스냅"), the
    /// quantized-and-clamped frame is additionally magnetized onto the nearest
    /// snap target within ``NLEClipTrimBoundarySnapInput/thresholdFrames`` —
    /// playhead, subtitle-segment edges, cut/clip boundaries — through the
    /// same `SubtitleBoundarySnapping.snapResult` engine the release commit
    /// uses (O(log n) over the sorted candidate index). The snap runs INSIDE
    /// the achievable `[lowerBoundFrame, upperBoundFrame]` range: candidates
    /// outside it are rejected and the snapped frame is clamped, so the magnet
    /// can never produce a frame the trim's minimum-length/source-room clamps
    /// forbid. Escaping the radius releases the magnet (pure radius
    /// hysteresis, the app-wide convention).
    static func resolve(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        edgeFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat,
        lowerBoundFrame: Int,
        upperBoundFrame: Int,
        snap: NLEClipTrimBoundarySnapInput? = nil
    ) -> Output {
        var ghostFrame = ghostBoundaryFrame(
            edgeFrame: edgeFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            lowerBoundFrame: lowerBoundFrame,
            upperBoundFrame: upperBoundFrame
        )
        var snappedCandidateKind: String?
        if let snap, snap.thresholdFrames > 0, !snap.candidates.isEmpty {
            let snapResult = SubtitleBoundarySnapping.snapResult(
                requestedFrame: ghostFrame,
                candidates: snap.candidates,
                fps: snap.fps,
                minimumFrame: min(lowerBoundFrame, upperBoundFrame),
                maximumFrame: max(lowerBoundFrame, upperBoundFrame),
                excludedOriginalFrames: snap.excludedOriginalFrames,
                enableMagnetSnapping: true,
                thresholdFramesOverride: snap.thresholdFrames
            )
            if snapResult.didSnap {
                ghostFrame = snapResult.snappedFrame
                snappedCandidateKind = snapResult.candidate?.kind
            }
        }
        let netFrames = ghostFrame - edgeFrame
        guard netFrames != 0 else {
            return Output(
                ghostBoundaryFrame: ghostFrame,
                commit: nil,
                snappedCandidateKind: snappedCandidateKind
            )
        }
        return Output(
            ghostBoundaryFrame: ghostFrame,
            commit: Commit(
                edge: edge,
                direction: direction(edge: edge, netFrames: netFrames),
                frameDelta: abs(netFrames)
            ),
            snappedCandidateKind: snappedCandidateKind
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

/// Immutable snapshot the clip-trim gesture captures at handle touch-down (KPD
/// rev430 atomic F, owner 2026-07-22 "클립 트림 화살표 실제 제스처 소유·동기
/// 가용성"). Grabbing an *un*selected clip's arrow used to arm the trim from the
/// live `selectedAvailability` SwiftUI input, but `onSelectClip` fires on the
/// same first drag tick and the re-render lands a frame later, so tick 1 saw a
/// stale/nil availability and the trim never armed. The gesture instead resolves
/// leading/trailing availability synchronously for the dragged `clipID` (from
/// the clip list, not the selected-clip cache) and captures it here. The whole
/// drag — ghost preview, edge auto-scroll, and the release commit bounds — reads
/// from this frozen context, so it never waits for the selected-state re-render.
///
/// `sourceStartFrame`/`sourceEndFrame`/`sourceMediaFrameCount` snapshot the
/// dragged clip's source-media bounds at capture; the achievable timeline range
/// the view clamps the ghost to is already folded into `availability`
/// (`leadingLengthenRoomFrames`, `trailingLengthenRoomFrames`,
/// `minimumFrameCount`), so
/// the source fields document the frozen media envelope the release commit lands
/// inside without the view having to re-read the mutable clip model mid-drag.
nonisolated struct NLEClipTrimInteractionContext: Equatable, Sendable {
    let clipID: String
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let timelineStartFrame: Int
    let timelineEndFrame: Int
    let sourceStartFrame: Int
    let sourceEndFrame: Int
    let sourceMediaFrameCount: Int
    let availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability
    /// Timeline fps the availability/commit math ran with — also sizes the
    /// magnet radius floor for the drag's boundary snapping.
    var timelineFPS: Double = 30
    /// Frozen magnet targets for this drag (owner 2026-07-25 "컷 길이 조정 자석
    /// 스냅"): subtitle-segment edges, cut/clip boundaries, VAD edges and
    /// timeline ends, built once at touch-down — the drag is preview-only so
    /// none of these can move until release. The LIVE playhead is merged per
    /// sample by ``NLEClipTrimBoundarySnapPolicy/mergedCandidates``.
    var snapCandidates: [SubtitleBoundarySnapCandidate] = []

    /// The dragged edge's current timeline frame (leading = clip start,
    /// trailing = clip end) — the origin the ghost/commit measures from.
    var edgeFrame: Int {
        edge == .leading ? timelineStartFrame : timelineEndFrame
    }
}
