import SwiftUI
import UIKit

/// One lifted clip body, from long-press recognition to release
/// (`LAYDRG1205`). The document session lives with the clip reorder owner;
/// this value is only what the strip needs to follow the finger.
struct NLEClipInPlaceReorderDrag: Equatable {
    let clipID: String
    let displayName: String
    let entrySlots: [NLEClipInPlaceReorderPolicy.Slot]
    /// Centre of the clip in content coordinates when it lifted.
    let entryCenterContentX: CGFloat
    let visualWidth: CGFloat
    var translationX: CGFloat = 0
    /// What edge scrolling moved under the finger since the lift.
    var consumedContentOffsetDelta: CGFloat = 0
    /// Finger X inside the timeline viewport.
    var dragScreenX: CGFloat
    var destinationIndex: Int
    var hasHorizontalMovement = false

    var liftedCenterContentX: CGFloat {
        entryCenterContentX + TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
            rawTranslationX: translationX,
            consumedContentOffsetDelta: consumedContentOffsetDelta
        )
    }
}

/// Reference state the edge-scroll clock mutates without invalidating the
/// strip on every tick.
@MainActor
final class NLEClipInPlaceReorderScrollState {
    let clock = TimelineDragEdgeAutoScrollClock()
    var isActive = false
    var didScroll = false
    var currentFrame = 0
    /// `begin` refused this touch: the rest of the gesture does nothing.
    var rejectedGesture = false
}

extension NLEClipStripView {
    func clipBodyReorderGesture(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        visualWidth: CGFloat
    ) -> some Gesture {
        LongPressGesture(
            minimumDuration: NLEClipInPlaceReorderPolicy.activationDuration,
            maximumDistance: NLEClipInPlaceReorderPolicy.maximumTouchTravel
        )
        .sequenced(
            before: DragGesture(
                minimumDistance: 0,
                coordinateSpace: .named(dragCoordinateSpaceName)
            )
        )
        .updating($bodyReorderGestureIsActive) { value, active, _ in
            if case .second(true, _) = value { active = true }
        }
        .onChanged { value in
            guard case .second(true, let drag) = value else { return }
            if bodyReorder == nil, !bodyReorderScroll.rejectedGesture {
                beginClipBodyReorder(
                    block: block,
                    visualWidth: visualWidth,
                    dragScreenX: drag?.startLocation.x
                )
            }
            if let drag {
                updateClipBodyReorder(
                    translationX: drag.translation.width,
                    dragScreenX: drag.location.x
                )
            }
        }
        .onEnded { _ in
            finishClipBodyReorder(cancelled: false)
        }
    }

    private func beginClipBodyReorder(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        visualWidth: CGFloat,
        dragScreenX: CGFloat?
    ) {
        let slots = blocks
            .filter { $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
            .map {
                NLEClipInPlaceReorderPolicy.Slot(
                    clipID: $0.id,
                    startFrame: $0.timelineStartFrame,
                    endFrame: $0.timelineEndFrame
                )
            }
        guard !isPlaying,
              slots.count > 1,
              let entryIndex = slots.firstIndex(where: { $0.clipID == block.id }),
              onBeginClipReorder(block.id) else {
            bodyReorderScroll.rejectedGesture = true
            return
        }
        yieldClipBodyPanToReorder()
        let startX = clipBodyReorderContentX(forFrame: block.timelineStartFrame)
        let endX = clipBodyReorderContentX(forFrame: block.timelineEndFrame)
        let centerX = (startX + endX) / 2
        bodyReorderScroll.currentFrame = currentFrame
        bodyReorderScroll.didScroll = false
        bodyReorder = NLEClipInPlaceReorderDrag(
            clipID: block.id,
            displayName: block.displayName,
            entrySlots: slots,
            entryCenterContentX: centerX,
            visualWidth: visualWidth,
            dragScreenX: dragScreenX ?? (centerX + layout.contentOffsetX),
            destinationIndex: entryIndex
        )
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func updateClipBodyReorder(translationX: CGFloat, dragScreenX: CGFloat) {
        guard var drag = bodyReorder else { return }
        drag.translationX = translationX
        drag.dragScreenX = dragScreenX
        if abs(translationX)
            >= SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation {
            drag.hasHorizontalMovement = true
        }
        bodyReorder = clipBodyReorderApplyingDestination(drag)
        updateClipBodyReorderEdgeScroll()
    }

    /// Publishes a slot change the moment the entry-layout rule reports one.
    /// The session owner coalesces its document preview to the display frame.
    private func clipBodyReorderApplyingDestination(
        _ drag: NLEClipInPlaceReorderDrag
    ) -> NLEClipInPlaceReorderDrag {
        let frameDelta = NLEClipInPlaceReorderPolicy.frameDelta(
            translationX: drag.translationX,
            consumedContentOffsetDelta: drag.consumedContentOffsetDelta,
            contentWidth: layout.contentWidth,
            totalFrames: totalFrames
        )
        guard let destination = NLEClipInPlaceReorderPolicy.destinationIndex(
            entrySlots: drag.entrySlots,
            draggedClipID: drag.clipID,
            frameDelta: frameDelta
        ), destination != drag.destinationIndex,
              onMoveClipReorder(drag.clipID, destination) else {
            return drag
        }
        var moved = drag
        moved.destinationIndex = destination
        UISelectionFeedbackGenerator().selectionChanged()
        return moved
    }

    private func updateClipBodyReorderEdgeScroll() {
        guard let drag = bodyReorder else { return }
        let velocity = NLEClipInPlaceReorderPolicy.edgeScrollVelocity(
            dragScreenX: drag.dragScreenX,
            viewportWidth: layout.viewportWidth,
            hasHorizontalMovement: drag.hasHorizontalMovement
        )
        guard velocity != 0 else {
            stopClipBodyReorderEdgeScroll()
            return
        }
        guard !bodyReorderScroll.isActive else { return }
        bodyReorderScroll.isActive = true
        bodyReorderScroll.clock.configure { dt in
            tickClipBodyReorderEdgeScroll(dt)
        }
        bodyReorderScroll.clock.start(immediateTickInterval: 1.0 / 60.0)
    }

    private func stopClipBodyReorderEdgeScroll() {
        guard bodyReorderScroll.isActive else { return }
        bodyReorderScroll.clock.stop()
        bodyReorderScroll.isActive = false
    }

    private func tickClipBodyReorderEdgeScroll(_ dt: TimeInterval) {
        guard var drag = bodyReorder else { return }
        let velocity = NLEClipInPlaceReorderPolicy.edgeScrollVelocity(
            dragScreenX: drag.dragScreenX,
            viewportWidth: layout.viewportWidth,
            hasHorizontalMovement: drag.hasHorizontalMovement
        )
        guard velocity != 0 else { return }
        let requestedDelta = velocity * CGFloat(dt)
        var consumedDelta: CGFloat = 0
        if FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        ) {
            guard let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                requestedContentOffsetDelta: requestedDelta,
                contentWidth: layout.contentWidth,
                totalFrames: totalFrames,
                currentFrame: bodyReorderScroll.currentFrame
            ) else { return }
            bodyReorderScroll.currentFrame = nudge.targetFrame
            consumedDelta = nudge.consumedContentOffsetDelta
            onEdgeAutoScrollFrameNudge(nudge.targetFrame, false)
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                consumedDelta = viewportState.nudgeContentOffset(
                    by: requestedDelta,
                    viewportWidth: layout.viewportWidth,
                    contentWidth: layout.contentWidth
                )
            }
        }
        guard consumedDelta != 0 else { return }
        bodyReorderScroll.didScroll = true
        drag.consumedContentOffsetDelta += consumedDelta
        bodyReorder = clipBodyReorderApplyingDestination(drag)
    }

    /// Release commits the displayed order once; a cancel restores the entry
    /// order. Safe to call when nothing is lifted.
    func finishClipBodyReorder(cancelled: Bool) {
        bodyReorderScroll.rejectedGesture = false
        guard bodyReorder != nil else { return }
        stopClipBodyReorderEdgeScroll()
        let didScroll = bodyReorderScroll.didScroll
        bodyReorderScroll.didScroll = false
        bodyReorder = nil
        if didScroll {
            onEdgeAutoScrollFrameNudge(bodyReorderScroll.currentFrame, true)
        }
        markClipBodyReorderEnded()
        onEndClipReorder(cancelled)
    }

    func clipBodyReorderLiftedChip(_ drag: NLEClipInPlaceReorderDrag) -> some View {
        NLEClipInPlaceReorderLiftedChip(
            displayName: drag.displayName,
            width: max(22, drag.visualWidth),
            height: trimHandleSurfaceHeight
        )
        .position(x: drag.liftedCenterContentX, y: trimHandleSurfaceHeight / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .zIndex(40)
    }

    private func clipBodyReorderContentX(forFrame frame: Int) -> CGFloat {
        NLEClipStripTimelineLayout.contentX(
            forFrame: frame,
            totalFrames: totalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        )
    }
}

/// The clip under the finger while it is lifted. The retained clip scene
/// keeps drawing the landing slot; this chip is only the item in the hand.
private struct NLEClipInPlaceReorderLiftedChip: View {
    let displayName: String
    let width: CGFloat
    let height: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let palette = editorInterfaceSettings.palette
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(palette.accentPrimary.opacity(0.30))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(palette.accentPrimary, lineWidth: 2)
            )
            .overlay(alignment: .topLeading) {
                Text(displayName)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 6)
                    .padding(.top, 3)
            }
            .frame(width: width, height: height)
            .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
            .scaleEffect(1.03)
    }
}
