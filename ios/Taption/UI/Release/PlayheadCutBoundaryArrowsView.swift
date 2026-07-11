import SwiftUI

/// Owner feature (2026-07-11): left/right arrow handles that appear ON the
/// playhead line whenever the playhead sits within the boundary-magnet
/// proximity of a cut boundary. Tap arms them (clip-selection yellow —
/// `NLEClipStripVisualStyle.selectedClipBoxStroke`); dragging while armed
/// moves the cut boundary through the same model path as the ruler triangle
/// pins (`onCutBoundaryDragEnded` → `ContentViewModel.adjustCutBoundary`).
///
/// This is an ADDITIONAL affordance: the ruler pin drag/add/delete gestures
/// are untouched.
enum PlayheadCutBoundaryArrowMetrics {
    static let arrowVisibleWidth: CGFloat = BoundaryHandleInteractionTuning.arrowVisibleWidth
    static let arrowVisibleHeight: CGFloat = BoundaryHandleInteractionTuning.arrowVisibleHeight
    static let touchTargetSize: CGFloat = 44
    /// Half-gap between the playhead line and each arrow's touch target. The
    /// strip between the arrows stays un-excluded so tap-to-seek and the
    /// playhead long-press on the line itself keep working.
    static let lineClearance: CGFloat = 6

    static var arrowCenterOffsetX: CGFloat {
        lineClearance + touchTargetSize / 2
    }

    /// Touch-exclusion rects (viewport coordinates) that carve the two arrow
    /// touch targets out of the waveform scrub overlay, mirroring
    /// `nleClipTrimHandleScrubExclusionRects`.
    static func scrubExclusionRects(
        playheadViewportX: CGFloat,
        centerY: CGFloat,
        canvasSize: CGSize
    ) -> [CGRect] {
        let size = touchTargetSize
        return [-arrowCenterOffsetX, arrowCenterOffsetX].compactMap { offsetX in
            let rect = CGRect(
                x: playheadViewportX + offsetX - size / 2,
                y: centerY - size / 2,
                width: size,
                height: size
            )
            guard rect.maxX >= 0,
                  rect.minX <= canvasSize.width,
                  rect.maxY >= 0,
                  rect.minY <= canvasSize.height else {
                return nil
            }
            return rect
        }
    }
}

struct PlayheadCutBoundaryArrowsView: View {
    let interactionState: PlayheadCutBoundaryArrowInteractionState
    let onToggleArm: () -> Void
    let onDragPreview: (CGFloat) -> Void
    let onDragCommit: (CGFloat) -> Void

    var body: some View {
        HStack(spacing: PlayheadCutBoundaryArrowMetrics.lineClearance * 2) {
            arrowHandle(edge: .start)
            arrowHandle(edge: .end)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("handle.playhead_cut_boundary.arrows")
    }

    private var fillColor: Color {
        if interactionState.isArmedOrEditing {
            return NLEClipStripVisualStyle.selectedClipBoxStroke
        }
        let idle = SubtitleBoundaryHandleRGB.arrowIdle
        return Color(red: idle.red, green: idle.green, blue: idle.blue)
    }

    private func arrowHandle(edge: SubtitleBoundaryEdge) -> some View {
        ZStack {
            Rectangle()
                .fill(Color.clear)
            SubtitleBoundaryArrowShape(edge: edge)
                .fill(fillColor)
                .overlay(
                    SubtitleBoundaryArrowShape(edge: edge)
                        .stroke(
                            Color.black.opacity(0.94),
                            lineWidth: interactionState.isArmedOrEditing ? 1.4 : 1
                        )
                )
                .frame(
                    width: PlayheadCutBoundaryArrowMetrics.arrowVisibleWidth,
                    height: PlayheadCutBoundaryArrowMetrics.arrowVisibleHeight
                )
        }
        .frame(
            width: PlayheadCutBoundaryArrowMetrics.touchTargetSize,
            height: PlayheadCutBoundaryArrowMetrics.touchTargetSize
        )
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture()
                .onEnded {
                    onToggleArm()
                }
        )
        .gesture(
            DragGesture(minimumDistance: BoundaryHandleInteractionTuning.dragMinimumDistance)
                .onChanged { value in
                    onDragPreview(value.translation.width)
                }
                .onEnded { value in
                    onDragCommit(value.translation.width)
                }
        )
        .accessibilityLabel(edge == .start ? "Move cut boundary left" : "Move cut boundary right")
        .accessibilityValue(interactionState.isArmedOrEditing ? "Armed" : "Inactive")
        .accessibilityIdentifier(
            edge == .start
                ? "handle.playhead_cut_boundary.left"
                : "handle.playhead_cut_boundary.right"
        )
    }
}
