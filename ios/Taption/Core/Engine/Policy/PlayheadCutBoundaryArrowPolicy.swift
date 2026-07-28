import CoreGraphics
import Foundation

/// Owner feature (2026-07-11): "컷 경계 화살표는 플레이헤드가 경계에 오면
/// 나오게 하고, 플레이헤드 줄에 생기게 한 다음, 화살표 클릭 시 색깔 변경,
/// 그다음 화살표 이동하면 컷 경계 이동되게."
///
/// Pure staged-interaction state for the playhead-line cut-boundary arrows,
/// modeled on ``NLEClipTrimStagedInteractionPolicy`` (armed → editingPreview →
/// commit). No UIKit/SwiftUI and no `ContentViewModel` — every transform is a
/// pure static function so the whole flow is unit-testable off-device.
///
/// Lifecycle contract:
/// 1. The arrows are *visible* only while the playhead sits within the
///    proximity window of a cut boundary (``nearestBoundaryFrame``).
/// 2. A tap on either arrow ARMS the pair for that boundary
///    (``toggleArm`` — color flips to the clip-selection yellow in the view).
/// 3. A horizontal drag on either arrow — armed or NOT — previews a
///    frame-quantized boundary move (``preview``; a drag beginning while
///    `inactive` auto-arms for the resolved nearest boundary, build 137
///    owner feedback: "화살표를 움직이면 그림자처럼 이동할 부분을 미리 보게
///    해준 다음, 손을 떼면 해당 위치로 경계가 옮겨지게 해줘. 지금은 안되네")
///    and drag end commits it (``commit``) through the *same* model mutation
///    the ruler triangle pins use (`ContentViewModel.adjustCutBoundary`,
///    automation event `cut_boundary_handle_drag_committed`).
/// 4. Disarm happens on commit, on re-tap, and whenever the playhead leaves
///    the proximity window / the armed boundary disappears
///    (``resolvedState``).
nonisolated struct PlayheadCutBoundaryArrowInteractionState: Equatable, Sendable {
    enum Phase: String, Sendable {
        case inactive
        case armed
        case editingPreview = "editing_preview"
    }

    static let inactive = PlayheadCutBoundaryArrowInteractionState(
        phase: .inactive,
        boundaryFrame: nil,
        previewFrame: nil
    )

    let phase: Phase
    /// The cut boundary the arrows are armed for (source frame).
    let boundaryFrame: Int?
    /// Frame-quantized drag target while `editingPreview`; equals
    /// `boundaryFrame` right after arming.
    let previewFrame: Int?

    var isArmedOrEditing: Bool {
        phase == .armed || phase == .editingPreview
    }
}

nonisolated struct PlayheadCutBoundaryArrowCommit: Equatable, Sendable {
    let fromFrame: Int
    let toFrame: Int
}

nonisolated struct PlayheadCutBoundaryArrowOutput: Equatable, Sendable {
    let state: PlayheadCutBoundaryArrowInteractionState
    let commit: PlayheadCutBoundaryArrowCommit?

    var commitsModelMutation: Bool {
        commit != nil
    }
}

nonisolated enum PlayheadCutBoundaryArrowPolicy {
    /// Mirrors the boundary-magnet threshold used by
    /// `SubtitleBoundarySnapping` / progressive recognition:
    /// `max(6, round(fps * 0.098))` frames.
    static let proximityWindowSeconds: Double = 0.098
    static let minimumProximityThresholdFrames = 6

    static func proximityThresholdFrames(fps: Double) -> Int {
        max(
            minimumProximityThresholdFrames,
            Int((FrameClockSync.normalizeFPS(fps) * proximityWindowSeconds).rounded())
        )
    }

    // MARK: - Visibility resolve

    /// The cut boundary the playhead is currently "at": nearest boundary
    /// within the proximity threshold, or `nil` (arrows hidden). An exact
    /// distance tie resolves to the lower frame for determinism.
    static func nearestBoundaryFrame(
        playheadFrame: Int,
        boundaryFrames: [Int],
        fps: Double
    ) -> Int? {
        let threshold = proximityThresholdFrames(fps: fps)
        var best: Int?
        var bestDistance = Int.max
        for frame in boundaryFrames {
            let distance = abs(frame - playheadFrame)
            guard distance <= threshold else { continue }
            if distance < bestDistance
                || (distance == bestDistance && frame < (best ?? Int.max)) {
                best = frame
                bestDistance = distance
            }
        }
        return best
    }

    // MARK: - Arm / disarm

    /// Tap on an arrow. Arms the pair for `boundaryFrame`; tapping while
    /// already armed for the same boundary disarms (color toggles back).
    static func toggleArm(
        from state: PlayheadCutBoundaryArrowInteractionState,
        boundaryFrame: Int?
    ) -> PlayheadCutBoundaryArrowOutput {
        guard let boundaryFrame else {
            return disarm()
        }
        if state.isArmedOrEditing, state.boundaryFrame == boundaryFrame {
            return disarm()
        }
        return PlayheadCutBoundaryArrowOutput(
            state: PlayheadCutBoundaryArrowInteractionState(
                phase: .armed,
                boundaryFrame: boundaryFrame,
                previewFrame: boundaryFrame
            ),
            commit: nil
        )
    }

    static func disarm() -> PlayheadCutBoundaryArrowOutput {
        PlayheadCutBoundaryArrowOutput(state: .inactive, commit: nil)
    }

    /// Re-resolve a stored state after the playhead or the boundary set
    /// moved: armed/editing survives only while the armed boundary is still
    /// the resolved nearest boundary (disarm on playhead leaving proximity,
    /// on boundary deletion, and on a different boundary becoming nearest).
    static func resolvedState(
        _ state: PlayheadCutBoundaryArrowInteractionState,
        nearestBoundaryFrame: Int?
    ) -> PlayheadCutBoundaryArrowInteractionState {
        guard state.isArmedOrEditing else {
            return .inactive
        }
        guard let nearestBoundaryFrame,
              state.boundaryFrame == nearestBoundaryFrame else {
            return .inactive
        }
        return state
    }

    // MARK: - Drag preview / commit

    /// Frame-quantized signed drag delta. Same points → frames contract as
    /// ``NLEClipTrimStagedInteractionPolicy/signedFrameDelta`` but without
    /// edge inversion: dragging right always moves the boundary later.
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

    /// The boundary's drag target frame, clamped to `[0, totalFrames]`.
    static func previewFrame(
        boundaryFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        FrameClockSync.clampedFrame(
            boundaryFrame + signedFrameDelta(
                translationX: translationX,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            ),
            totalFrames: max(1, totalFrames)
        )
    }

    /// The boundary a drag acts on: the armed boundary when the staged state
    /// carries one, otherwise the resolved nearest boundary the arrows are
    /// currently attached to (drag-from-inactive auto-arm; nil → no boundary,
    /// so the drag is a no-op disarm).
    private static func dragSourceBoundaryFrame(
        state: PlayheadCutBoundaryArrowInteractionState,
        resolvedNearestBoundaryFrame: Int?
    ) -> Int? {
        if state.isArmedOrEditing, let boundaryFrame = state.boundaryFrame {
            return boundaryFrame
        }
        return resolvedNearestBoundaryFrame
    }

    /// Drag moved on an arrow: paint-only preview, never a model mutation.
    ///
    /// Build 137 owner feedback: dragging must NOT require a prior arm tap —
    /// a drag beginning while `inactive` auto-arms for `boundaryFrame` (the
    /// resolved nearest boundary) and enters `editingPreview` directly. The
    /// tap toggle (``toggleArm``) stays as an additional affordance.
    static func preview(
        from state: PlayheadCutBoundaryArrowInteractionState,
        boundaryFrame resolvedNearestBoundaryFrame: Int?,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> PlayheadCutBoundaryArrowOutput {
        guard let boundaryFrame = dragSourceBoundaryFrame(
            state: state,
            resolvedNearestBoundaryFrame: resolvedNearestBoundaryFrame
        ) else {
            return disarm()
        }
        return PlayheadCutBoundaryArrowOutput(
            state: PlayheadCutBoundaryArrowInteractionState(
                phase: .editingPreview,
                boundaryFrame: boundaryFrame,
                previewFrame: previewFrame(
                    boundaryFrame: boundaryFrame,
                    translationX: translationX,
                    totalFrames: totalFrames,
                    contentWidth: contentWidth
                )
            ),
            commit: nil
        )
    }

    /// Drag ended: emits at most one model mutation (from → to) and always
    /// disarms. A zero-delta drag disarms without a commit so the existing
    /// `adjustCutBoundary` "unchanged_frame" refusal path is never entered.
    /// Mirrors ``preview``'s auto-arm: a single-event drag end that never saw
    /// an `onChanged` still commits against the resolved nearest boundary.
    static func commit(
        from state: PlayheadCutBoundaryArrowInteractionState,
        boundaryFrame resolvedNearestBoundaryFrame: Int?,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> PlayheadCutBoundaryArrowOutput {
        guard let boundaryFrame = dragSourceBoundaryFrame(
            state: state,
            resolvedNearestBoundaryFrame: resolvedNearestBoundaryFrame
        ) else {
            return disarm()
        }
        let targetFrame = previewFrame(
            boundaryFrame: boundaryFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
        guard targetFrame != boundaryFrame else {
            return disarm()
        }
        return PlayheadCutBoundaryArrowOutput(
            state: .inactive,
            commit: PlayheadCutBoundaryArrowCommit(
                fromFrame: boundaryFrame,
                toFrame: targetFrame
            )
        )
    }
}

/// Ship-enabled kill switch mirroring `TimelineRulerCutBoundaryEditingPolicy`:
/// the feature is additive (visual affordance + existing mutation path) so it
/// defaults ON; `AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS=0` hides it if a device
/// regression shows up.
nonisolated enum PlayheadCutBoundaryArrowVisualPolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS") else {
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
}
