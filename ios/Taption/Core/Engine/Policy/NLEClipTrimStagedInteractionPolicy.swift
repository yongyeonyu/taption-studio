import CoreGraphics
import Foundation

nonisolated enum NLEClipTrimDiagnosticsPolicy {
    static let environmentKey = "TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS"

    static func isEnabled(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        environment[environmentKey] == "1"
    }
}

nonisolated struct NLEClipTrimStagedInteractionState: Equatable, Sendable {
    enum Phase: String, Sendable {
        case inactive
        case armed
        case editingPreview = "editing_preview"
    }

    static let inactive = NLEClipTrimStagedInteractionState(
        phase: .inactive,
        edge: nil,
        previewSignedFrames: 0
    )

    let phase: Phase
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?
    let previewSignedFrames: Int
}

nonisolated struct NLEClipTrimStagedInteractionCommit: Equatable, Sendable {
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection
    let frameDelta: Int
}

nonisolated struct NLEClipTrimStagedInteractionOutput: Equatable, Sendable {
    let state: NLEClipTrimStagedInteractionState
    let previewSignedFrames: Int?
    let commit: NLEClipTrimStagedInteractionCommit?

    var commitsModelMutation: Bool {
        commit != nil
    }
}

nonisolated enum NLEClipTrimTouchIntent: Equatable, Sendable {
    case arm
    case drag
}

/// A stationary touch remains available to the merge hold. The first non-zero
/// horizontal delta belongs to trim immediately, matching subtitle arrows.
nonisolated enum NLEClipTrimTouchRoutingPolicy {
    static func intent(translationX: CGFloat) -> NLEClipTrimTouchIntent {
        translationX == 0 ? .arm : .drag
    }
}

/// A slow trim drag can cross the long-press duration before XCUI or a real
/// finger has travelled far enough to cancel the merge recognizer. Trim owns the
/// interaction whenever it can actually move the boundary, even if the long
/// press fired first:
///
/// - Shortening can never request a clip merge, so it always outranks the press.
/// - Lengthening outranks the press while the dragged edge still has source
///   material and stationary-neighbour gap available.
///   Before this rule the merge long-press swallowed EVERY outward drag, so a
///   lengthen never reached `adjustSelectedNLEClip` and left no log at all —
///   which is also why shortening first and then dragging back out inside one
///   gesture "worked" (the shorten sample released the merge claim).
/// - Once that room is exhausted the outward drag can only mean "cover the
///   neighbour", so the merge proposal keeps the gesture exactly as before.
nonisolated enum NLEClipTrimLongPressArbitrationPolicy {
    static func mergeYieldsToTrim(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        lengthenRoomFrames: Int
    ) -> Bool {
        let signedTranslation = edge == .leading ? -translationX : translationX
        if signedTranslation < 0 {
            return true
        }
        return signedTranslation > 0 && lengthenRoomFrames > 0
    }
}

/// The UIKit scrub overlay sits above the complete ruler + waveform panel.
/// Clip-edge input therefore needs a matching full-panel pass-through column:
/// limiting the column to the waveform band lets a near-boundary finger land
/// one point above the band and silently become a timeline scrub.
nonisolated enum NLEClipTrimScrubExclusionPolicy {
    static func edgeColumn(
        centerX: CGFloat,
        touchTargetWidth: CGFloat,
        canvasSize: CGSize
    ) -> CGRect {
        let width = max(0, touchTargetWidth)
        return CGRect(
            x: centerX - width / 2,
            y: 0,
            width: width,
            height: max(0, canvasSize.height)
        )
    }
}

nonisolated enum NLEClipTrimStagedInteractionPolicy {
    static func arm(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        isAvailable: Bool = true
    ) -> NLEClipTrimStagedInteractionOutput {
        guard isAvailable else {
            return NLEClipTrimStagedInteractionOutput(
                state: .inactive,
                previewSignedFrames: nil,
                commit: nil
            )
        }
        return NLEClipTrimStagedInteractionOutput(
            state: NLEClipTrimStagedInteractionState(
                phase: .armed,
                edge: edge,
                previewSignedFrames: 0
            ),
            previewSignedFrames: nil,
            commit: nil
        )
    }

    static func preview(
        from state: NLEClipTrimStagedInteractionState,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> NLEClipTrimStagedInteractionOutput {
        guard state.edge == edge,
              state.phase == .armed || state.phase == .editingPreview else {
            return cancel()
        }
        let signedFrames = signedFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
        return NLEClipTrimStagedInteractionOutput(
            state: NLEClipTrimStagedInteractionState(
                phase: .editingPreview,
                edge: edge,
                previewSignedFrames: signedFrames
            ),
            previewSignedFrames: signedFrames,
            commit: nil
        )
    }

    static func commit(
        from state: NLEClipTrimStagedInteractionState,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> NLEClipTrimStagedInteractionOutput {
        guard state.edge == edge,
              state.phase == .editingPreview else {
            return cancel()
        }
        let signedFrames = signedFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
        guard signedFrames != 0 else {
            return cancel()
        }
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection =
            signedFrames > 0 ? .lengthen : .shorten
        return NLEClipTrimStagedInteractionOutput(
            state: .inactive,
            previewSignedFrames: nil,
            commit: NLEClipTrimStagedInteractionCommit(
                edge: edge,
                direction: direction,
                frameDelta: abs(signedFrames)
            )
        )
    }

    static func cancel() -> NLEClipTrimStagedInteractionOutput {
        NLEClipTrimStagedInteractionOutput(
            state: .inactive,
            previewSignedFrames: nil,
            commit: nil
        )
    }

    static func signedFrameDelta(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        let resolvedContentWidth = max(contentWidth, 1)
        let framesPerPoint = Double(max(totalFrames, 1)) / Double(resolvedContentWidth)
        let signedPoints: CGFloat
        switch edge {
        case .leading:
            signedPoints = -translationX
        case .trailing:
            signedPoints = translationX
        }
        return Int((Double(signedPoints) * framesPerPoint).rounded(.towardZero))
    }
}
