import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit

@MainActor
private final class NLEClipTrimEdgeAutoScrollSession {
    var isActive = false
    var dragScreenX: CGFloat = 0
    var currentFrame = 0
}

@MainActor
private final class NLEClipMoveEdgeAutoScrollSession {
    var isActive = false
    var dragScreenX: CGFloat = 0
    var currentFrame = 0
}

/// Per-drag magnet target index for the clip-trim boundary snap (owner
/// 2026-07-25 "컷 길이 조정 자석 스냅"). The static candidates (subtitle edges,
/// cut/clip boundaries, VAD, timeline ends) are frozen at handle touch-down —
/// the gesture is preview-only so they cannot move until release — and the
/// LIVE playhead is merged in only when its frame actually changes
/// (fixed-center edge auto-scroll), so the 240Hz move path never rebuilds the
/// sorted index and each sample stays an O(log n) lookup.
@MainActor
private final class NLEClipTrimSnapCandidateSession {
    private(set) var isActive = false
    private var staticCandidates: [SubtitleBoundarySnapCandidate] = []
    private var mergedPlayheadFrame: Int?
    private var mergedCandidates: [SubtitleBoundarySnapCandidate] = []

    func begin(staticCandidates: [SubtitleBoundarySnapCandidate]) {
        self.staticCandidates = staticCandidates
        mergedPlayheadFrame = nil
        mergedCandidates = []
        isActive = true
    }

    func end() {
        isActive = false
        staticCandidates = []
        mergedPlayheadFrame = nil
        mergedCandidates = []
    }

    func candidates(playheadFrame: Int) -> [SubtitleBoundarySnapCandidate] {
        let resolvedPlayheadFrame = max(0, playheadFrame)
        if mergedPlayheadFrame != resolvedPlayheadFrame {
            mergedCandidates = NLEClipTrimBoundarySnapPolicy.mergedCandidates(
                staticCandidates: staticCandidates,
                playheadFrame: resolvedPlayheadFrame
            )
            mergedPlayheadFrame = resolvedPlayheadFrame
        }
        return mergedCandidates
    }
}

nonisolated enum NLEClipReorderDropPolicy {
    static func targetIndex(
        sourceIndex: Int,
        draggedCenterX: CGFloat,
        translationX: CGFloat,
        candidateCenterXs: [CGFloat]
    ) -> Int? {
        guard candidateCenterXs.indices.contains(sourceIndex),
              candidateCenterXs.count > 1 else {
            return nil
        }
        let dropCenterX = draggedCenterX + translationX
        return candidateCenterXs.indices.min { lhs, rhs in
            abs(candidateCenterXs[lhs] - dropCenterX)
                < abs(candidateCenterXs[rhs] - dropCenterX)
        }
    }
}

enum NLEClipStripRenderWindow {
    static func indexRange(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) -> ClosedRange<Int>? {
        let frameRange = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: totalFrames
        )
        return SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: blocks.count,
            lowerBoundFrame: frameRange.lowerBound,
            upperBoundFrame: frameRange.upperBound,
            startFrameAt: { blocks[$0].timelineStartFrame },
            endFrameAt: { blocks[$0].timelineEndFrame }
        )
    }

    static func blocks(
        from blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) -> ArraySlice<NLEMulticlipTimelinePlanner.ClipStripBlock> {
        guard let range = indexRange(blocks: blocks, totalFrames: totalFrames, layout: layout) else {
            return blocks[blocks.startIndex..<blocks.startIndex]
        }
        return blocks[range]
    }
}

nonisolated enum NLEClipStripPresentationPolicy {
    static func showsClipEditing(clipCount: Int) -> Bool {
        clipCount > 0
    }
}

nonisolated struct NLEClipTrimHandlePlacement: Equatable, Sendable {
    let touchTargetCenterX: CGFloat
    let arrowVisualOffsetX: CGFloat
}

/// Keeps project-end trim controls wholly inside the retained content bounds.
/// The arrow tip remains on the exact frame boundary while its complete 52pt
/// touch surface moves inward. Interior cut boundaries keep their centered
/// placement.
nonisolated enum NLEClipTrimEndcapPlacementPolicy {
    static func touchesProjectBoundary(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        totalFrames: Int
    ) -> Bool {
        switch edge {
        case .leading:
            timelineStartFrame <= 0
        case .trailing:
            timelineEndFrame >= max(1, totalFrames)
        }
    }

    static func placement(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        boundaryX: CGFloat,
        touchesProjectBoundary: Bool,
        touchTargetSize: CGFloat,
        arrowVisibleWidth: CGFloat
    ) -> NLEClipTrimHandlePlacement {
        guard touchesProjectBoundary else {
            return NLEClipTrimHandlePlacement(
                touchTargetCenterX: boundaryX,
                arrowVisualOffsetX: 0
            )
        }
        let targetInset = max(0, touchTargetSize) / 2
        let arrowInset = max(0, arrowVisibleWidth) / 2
        let visualOffset = max(0, targetInset - arrowInset)
        switch edge {
        case .leading:
            return NLEClipTrimHandlePlacement(
                touchTargetCenterX: boundaryX + targetInset,
                arrowVisualOffsetX: -visualOffset
            )
        case .trailing:
            return NLEClipTrimHandlePlacement(
                touchTargetCenterX: boundaryX - targetInset,
                arrowVisualOffsetX: visualOffset
            )
        }
    }
}

/// The 52pt trim view remains mounted for accessibility and stable layout, but
/// only the painted arrow owns a direct drag. Transparent padding otherwise
/// steals a short/split clip's whole body from the clip-move gesture beneath it.
nonisolated enum NLEClipTrimArrowHitTestingPolicy {
    static func hitRect(
        in bounds: CGRect,
        arrowVisualOffsetX: CGFloat
    ) -> CGRect {
        let width = min(
            max(0, bounds.width),
            BoundaryHandleInteractionTuning.arrowVisibleWidth
        )
        let height = min(
            max(0, bounds.height),
            BoundaryHandleInteractionTuning.arrowVisibleHeight
        )
        let rect = CGRect(
            x: bounds.midX + arrowVisualOffsetX - width / 2,
            y: bounds.midY - height / 2,
            width: width,
            height: height
        )
        return rect.intersection(bounds)
    }
}

private struct NLEClipTrimVisibleArrowHitShape: Shape {
    let arrowVisualOffsetX: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(
            NLEClipTrimArrowHitTestingPolicy.hitRect(
                in: rect,
                arrowVisualOffsetX: arrowVisualOffsetX
            )
        )
    }
}

struct NLEClipStripView: View {
    static let height: CGFloat = 34
    nonisolated static let selectedMinimumWidth: CGFloat = 148
    private static let moveDragMinimumDistance: CGFloat = 10
    private static let moveDragMinimumTranslation: CGFloat = 32

    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    let selectedAvailability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability?
    let totalFrames: Int
    let layout: TimelineViewportLayout
    @Binding var viewportState: TimelineViewportState
    let dragCoordinateSpaceName: String
    let currentFrame: Int
    let isPlaying: Bool
    /// The retained vector scene owns clip fills and idle filename glyphs.
    /// This SwiftUI view keeps only hit testing and genuinely dynamic chrome.
    var usesRetainedVectorBase = false
    /// The filename rail stays 34pt tall, while trim arrows center within the
    /// full waveform clip surface to match subtitle-segment arrow placement.
    var trimHandleSurfaceHeight: CGFloat = Self.height
    let onEdgeAutoScrollFrameNudge: (Int, Bool) -> Void
    let onSelectClip: (String) -> Void
    let onMoveClip: (String, Int) -> Bool
    /// Hides the moving clip's canonical retained node while the SwiftUI
    /// gesture layer owns its transient preview, then restores it on release.
    var onMovePreviewChanged: (String?) -> Void = { _ in }
    let onAdjustClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
    let onClosePreviousGap: (String) -> Bool
    let onRequestClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool
    /// Owner 2026-07-11 ("클립 선택 후 클립 경계면 조정 진행 시 클립 경계면이
    /// 그림자 처럼 미리보기 되어야 한(다)"): reports the frame-quantized ghost
    /// destination of an in-progress selected-clip trim drag as `(edge,
    /// boundaryFrame)`, then `(nil, nil)` on release/cancel. The panel draws a
    /// KPD-147-style shadow there while dragging; the real clip box never moves
    /// mid-drag and the commit still lands on release through the existing
    /// `onAdjustClip` (`adjustSelectedNLEClip`) path.
    var onClipTrimGhostPreview: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?,
        Int?
    ) -> Void = { _, _ in }
    /// Source-frame/video/waveform preview lifecycle for one trim gesture.
    /// The document remains immutable until `onAdjustClip` commits on release.
    var onClipTrimLivePreviewEvent:
        (NLEClipTrimLivePreviewEvent) -> Void = { _ in }
    /// Owner 2026-07-22 (rev430 atomic F): resolve the dragged clip's trim
    /// availability + source-media bounds SYNCHRONOUSLY by `clipID` at handle
    /// touch-down, independent of the SwiftUI `selectedAvailability` input. The
    /// gesture freezes the result into an immutable ``NLEClipTrimInteractionContext``
    /// and drives the whole drag from it, so an unselected clip's first drag tick
    /// arms/ghosts without waiting for the `onSelectClip` re-render to land.
    var resolveClipTrimContext: (
        String,
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> NLEClipTrimInteractionContext? = { _, _ in nil }
    /// Owner 349: tap-to-delete a video-analysis cut boundary. Fires with the
    /// seam frame (a clip's trailing edge) for seams whose two clips are the
    /// same source video + contiguous; routed to the existing clip-join engine.
    var onDeleteCutBoundary: (Int) -> Void = { _ in }

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var trimEdgeAutoScrollClock = TimelineDragEdgeAutoScrollClock()
    @State private var trimEdgeAutoScrollSession = NLEClipTrimEdgeAutoScrollSession()
    @State private var moveEdgeAutoScrollClock = TimelineDragEdgeAutoScrollClock()
    @State private var moveEdgeAutoScrollSession = NLEClipMoveEdgeAutoScrollSession()
    @State private var trimSnapCandidateSession = NLEClipTrimSnapCandidateSession()
    @State private var activeTrimInteractionState = NLEClipTrimStagedInteractionState.inactive
    /// The immutable trim context captured at the current drag's touch-down. It
    /// owns the availability/frames the whole gesture reads, so the drag never
    /// depends on `selectedAvailability` re-rendering after `onSelectClip`.
    @State private var activeTrimContext: NLEClipTrimInteractionContext?
    @State private var activeTrimLongPressEdge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?
    @State private var activeTrimRawTranslationX: CGFloat?
    @State private var activeTrimDragViewportX: CGFloat?
    @State private var activeTrimAutoScrollTargetFrame: Int?
    @State private var activeTrimConsumedContentOffsetDelta: CGFloat = 0
    @State private var activeTrimDiagnosticGestureID: String?
    @State private var activeTrimLivePreviewSequence: UUID?
    @State private var activeTrimDiagnosticPreviewLogged = false
    @State private var activeTrimDragKey: String?
    @State private var activeMoveClipID: String?
    @State private var activeMoveRawTranslationX: CGFloat?
    @State private var activeMoveTranslationX: CGFloat = 0
    @State private var activeMoveTargetIndex: Int?
    @State private var activeMoveConsumedContentOffsetDelta: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.clear)
                .allowsHitTesting(false)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.primaryText.opacity(0.10))
                        .frame(height: 1)
                }

            ForEach(visibleBlocks) { block in
                clipButton(block)
            }

            ForEach(visibleBlocks.filter(\.deletableTrailingBoundary)) { block in
                cutBoundaryDeleteControl(block)
            }

            if NLEClipEdgeAutoScrollProbePolicy.isEnabled,
               let selectedTrimBlock {
                Button {
                    runClipTrimEdgeAutoScrollReplay()
                } label: {
                    Color.clear
                        .frame(width: 44, height: Self.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    appUILocalization.text(
                        "Replay clip trim edge auto-scroll"
                    )
                )
                .accessibilityIdentifier("button.nle_clip.edge_auto_scroll_replay")
                .position(
                    x: contentX(forFrame: selectedTrimBlock.timelineStartFrame),
                    y: trimHandleSurfaceHeight / 2
                )
                .zIndex(20)
            }
        }
        .frame(
            width: max(layout.contentWidth, layout.viewportWidth),
            height: trimHandleSurfaceHeight
        )
        // IMPORTANT!! Project-start/end handles are moved inward by
        // NLEClipTrimEndcapPlacementPolicy before this content-bound clip.
        // Their arrow tips still mark the exact boundary, while the complete
        // visual and 52pt physical touch surfaces remain inside this frame.
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strip.nle_clips")
        .onDisappear {
            PerformanceInteractionIntervalRecorder.shared.cancel(
                .trim,
                source: "nle_clip_trim"
            )
            endClipTrimLivePreview(committed: false)
            resetClipMoveDragPreview()
        }
    }

    private var visibleBlocks: ArraySlice<NLEMulticlipTimelinePlanner.ClipStripBlock> {
        NLEClipStripRenderWindow.blocks(
            from: blocks,
            totalFrames: totalFrames,
            layout: layout
        )
    }

    // Owner 349: tappable "delete cut boundary" control at a same-source seam.
    // Merges the two contiguous clips back into one via the existing join engine.
    private func cutBoundaryDeleteControl(
        _ block: NLEMulticlipTimelinePlanner.ClipStripBlock
    ) -> some View {
        NLEClipCutBoundaryDeleteControl(
            seamFrame: block.timelineEndFrame,
            compensatesParentPinchScale: true,
            isArmed: NLEClipCutBoundaryDeleteArmingStore.shared.isDeleteArmed(
                seamFrame: block.timelineEndFrame
            ),
            action: onDeleteCutBoundary
        )
        // Sit at the TOP of the 34pt rail so the ✕ clears the vertically-centered
        // clip trim handles + tap-to-seek zone; explicit zIndex keeps it painted
        // above the clip buttons.
        .position(x: contentX(forFrame: block.timelineEndFrame), y: 8)
        // Build 664 regression (owner: "클립을 컷 한다음에 멈춤"): as a live
        // `UIControl` this glyph OWNED every touch that started inside its 26pt
        // box. Build 663 stopped it from committing a merge on a drag, but a
        // cancelled activation still never returns the touch to anyone, so 20
        // consecutive grabs over 47 s were logged as
        // `nle_clip_cut_boundary_delete_ignored` and the timeline never moved.
        // The ✕ is now PAINT ONLY: the clip rail underneath owns the touch and
        // routes a clear tap to `onDeleteCutBoundary` (see
        // `cutBoundarySeamDeleteTarget`), while a drag stays a normal clip-rail
        // drag. Tap → merge, drag → timeline, in one gesture owner.
        .allowsHitTesting(false)
        .zIndex(3)
    }

    /// Build 664: the seam whose ✕ a clip-rail tap at `localX`/`localY` (clip
    /// button local space, origin at the rail's top-leading corner) landed on,
    /// or `nil` when the tap belongs to the clip body.
    ///
    /// Both clips touching a seam are checked because the ✕'s 26pt box straddles
    /// the boundary: its left half sits on the left clip's trailing edge and its
    /// right half on the right clip's leading edge.
    ///
    /// Returns `nil` while the seam is inside its post-cut grace window, so the
    /// touch right after a cut still falls through to select/seek instead of
    /// undoing the cut.
    private func cutBoundarySeamDeleteTarget(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        localX: CGFloat,
        localY: CGFloat,
        visualWidth: CGFloat
    ) -> Int? {
        guard let seamFrame = NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
            localX: localX,
            localY: localY,
            visualWidth: visualWidth,
            timelineStartFrame: block.timelineStartFrame,
            timelineEndFrame: block.timelineEndFrame,
            hasLeadingSeamControl: blocks.contains(where: {
                $0.deletableTrailingBoundary
                    && $0.timelineEndFrame == block.timelineStartFrame
            }),
            hasTrailingSeamControl: block.deletableTrailingBoundary
        ) else {
            return nil
        }
        guard NLEClipCutBoundaryDeleteArmingStore.shared.isDeleteArmed(
            seamFrame: seamFrame
        ) else {
            AutomationLogger.shared.log(
                "nle_clip_cut_boundary_delete_ignored",
                fields: [
                    "seam_frame": .int(seamFrame),
                    "activation_gesture": .string(
                        NLEClipCutBoundaryDeleteArmingPolicy
                            .ActivationGesture.disarmedGrace.rawValue
                    ),
                    "activation_travel_points": .double(0),
                    "ignore_reason": .string("post_cut_grace_active"),
                    "status": .string("ignored")
                ]
            )
            return nil
        }
        return seamFrame
    }

    private func clipButton(_ block: NLEMulticlipTimelinePlanner.ClipStripBlock) -> some View {
        let geometry = NLEClipStripTimelineLayout.clipGeometry(
            startFrame: block.timelineStartFrame,
            endFrame: block.timelineEndFrame,
            totalFrames: totalFrames,
            layout: layout
        )
        let visualWidth = geometry.visualWidth
        let hitWidth = Self.interactionWidth(
            visualWidth: visualWidth,
            isSelected: block.isSelected
        )
        let showsTrimHandles = NLEClipTrimArrowPlaybackVisibilityPolicy.shows(
            isFeatureEnabled: NLEClipTrimHandlesVisualPolicy.isEnabled,
            isSelected: block.isSelected,
            isPlaying: isPlaying
        )
        let filenameInset = showsTrimHandles
            ? NLEClipStripVisualStyle.selectedFilenameTrimInset
            : NLEClipStripVisualStyle.filenameHorizontalPadding
        return ZStack(alignment: .top) {
            Button {
                onSelectClip(block.id)
            } label: {
                Text(block.displayName)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(
                        activeMoveClipID == block.id
                            ? NLEClipStripVisualStyle.movingClipFilenameForeground
                            : NLEClipStripVisualStyle.filenameForeground
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, filenameInset)
                    .padding(.top, 3)
                    .frame(width: visualWidth, height: Self.height, alignment: .topLeading)
                    .opacity(
                        usesRetainedVectorBase
                            && activeMoveClipID != block.id
                            ? 0
                            : 1
                    )
                    // The full-height clip Canvas below owns every clip fill.
                    // A second filename-rail fill made the waveform read as two
                    // independently highlighted upper/lower bands.
                    .background(Color.clear)
                    .frame(
                        width: hitWidth,
                        height: trimHandleSurfaceHeight,
                        alignment: .top
                    )
                    .background {
                        if activeMoveClipID == block.id {
                            RoundedRectangle(
                                cornerRadius: NLEClipStripVisualStyle.clipLabelCornerRadius,
                                style: .continuous
                            )
                            .fill(NLEClipStripVisualStyle.movingClipSurface)
                            .overlay {
                                RoundedRectangle(
                                    cornerRadius: NLEClipStripVisualStyle.clipLabelCornerRadius,
                                    style: .continuous
                                )
                                .stroke(
                                    NLEClipStripVisualStyle.movingClipBoxStroke,
                                    lineWidth: NLEClipStripVisualStyle.movingClipBoxStrokeLineWidth
                                )
                            }
                            .frame(width: visualWidth, height: trimHandleSurfaceHeight)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                SpatialTapGesture()
                    .onEnded { value in
                        // Build 664: the seam ✕ is paint only, so its tap has to
                        // be recognized by the gesture owner underneath it. Only
                        // a CLEAR tap reaches here (SpatialTapGesture fails once
                        // the finger travels), which is exactly the tap/drag
                        // split the ✕ could not perform on its own.
                        let visualLocalX = value.location.x
                            - max(0, hitWidth - visualWidth) / 2
                        if let seamFrame = cutBoundarySeamDeleteTarget(
                            block: block,
                            localX: visualLocalX,
                            localY: value.location.y,
                            visualWidth: visualWidth
                        ) {
                            NLEClipCutBoundaryDeleteArmingStore.shared.noteActivation(
                                seamFrame: seamFrame,
                                gesture: .tap,
                                travelPoints: 0
                            )
                            AutomationLogger.shared.log(
                                "nle_clip_cut_boundary_delete_tap_routed",
                                fields: [
                                    "seam_frame": .int(seamFrame),
                                    "route": .string("clip_rail_tap"),
                                    "status": .string("ok")
                                ]
                            )
                            onDeleteCutBoundary(seamFrame)
                            return
                        }
                        onSelectClip(block.id)
                        let targetFrame = NLEClipTapSeekPolicy.targetFrame(
                            localX: visualLocalX,
                            visualWidth: visualWidth,
                            startFrame: block.timelineStartFrame,
                            endFrame: block.timelineEndFrame
                        )
                        onEdgeAutoScrollFrameNudge(targetFrame, true)
                    }
            )
            // The surrounding timeline also owns a zero-distance scrub drag.
            // Reordering must win when the touch starts on a clip body; trim
            // handles remain separate, higher-z hit targets with their own
            // high-priority drag.
            .highPriorityGesture(clipMoveDragGesture(block: block, visualWidth: visualWidth))
            .accessibilityLabel(block.displayName)
            .accessibilityValue(
                block.isSelected
                    ? appUILocalization.text("Selected clip, drag left or right to reorder")
                    : appUILocalization.text("Clip, drag left or right to reorder")
            )
            .accessibilityIdentifier("button.nle_clip.\(block.id)")
            .zIndex(0)

            if showsTrimHandles {
                // Selection owns both trim inputs. With the retained vector
                // base enabled these are clear 52pt touch targets and the
                // project-frame scene paints the matching arrows immediately.
                // Adjacent clips still expose only the selected pair so one
                // shared seam never becomes an ambiguous trim target.
                clipTrimDragHandles(
                    blockID: block.id,
                    totalFrames: max(totalFrames, block.timelineEndFrame),
                    visualWidth: visualWidth,
                    leadingTouchesProjectBoundary:
                        NLEClipTrimEndcapPlacementPolicy.touchesProjectBoundary(
                            edge: .leading,
                            timelineStartFrame: block.timelineStartFrame,
                            timelineEndFrame: block.timelineEndFrame,
                            totalFrames: totalFrames
                        ),
                    trailingTouchesProjectBoundary:
                        NLEClipTrimEndcapPlacementPolicy.touchesProjectBoundary(
                            edge: .trailing,
                            timelineStartFrame: block.timelineStartFrame,
                            timelineEndFrame: block.timelineEndFrame,
                            totalFrames: totalFrames
                        )
                )
                .frame(
                    width: visualWidth,
                    height: trimHandleSurfaceHeight,
                    alignment: .center
                )
                .zIndex(3)
            }
        }
        .frame(width: hitWidth, height: trimHandleSurfaceHeight, alignment: .top)
        .position(x: geometry.centerX, y: trimHandleSurfaceHeight / 2)
        .offset(x: activeMoveClipID == block.id ? activeMoveTranslationX : 0)
        .opacity(activeMoveClipID == block.id ? 0.94 : 1)
        .scaleEffect(activeMoveClipID == block.id ? 1.04 : 1)
        .shadow(
            color: Color.black.opacity(activeMoveClipID == block.id ? 0.44 : 0),
            radius: activeMoveClipID == block.id ? 9 : 0,
            y: activeMoveClipID == block.id ? 4 : 0
        )
        .animation(
            .interactiveSpring(response: 0.20, dampingFraction: 0.76),
            value: activeMoveClipID == block.id
        )
        .zIndex(activeMoveClipID == block.id ? 10 : 0)
    }

    nonisolated static func interactionWidth(
        visualWidth: CGFloat,
        isSelected: Bool
    ) -> CGFloat {
        max(isSelected ? selectedMinimumWidth : 22, visualWidth)
    }

    private func clipTrimDragHandles(
        blockID: String,
        totalFrames: Int,
        visualWidth: CGFloat,
        leadingTouchesProjectBoundary: Bool,
        trailingTouchesProjectBoundary: Bool
    ) -> some View {
        let leadingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: 0,
            touchesProjectBoundary: leadingTouchesProjectBoundary,
            touchTargetSize: BoundaryHandleInteractionTuning.touchTargetSize,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth
        )
        let trailingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .trailing,
            boundaryX: visualWidth,
            touchesProjectBoundary: trailingTouchesProjectBoundary,
            touchTargetSize: BoundaryHandleInteractionTuning.touchTargetSize,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth
        )
        return ZStack(alignment: .topLeading) {
            clipTrimDragHandle(
                blockID: blockID,
                edge: .leading,
                totalFrames: totalFrames,
                arrowVisualOffsetX: leadingPlacement.arrowVisualOffsetX
            )
            .position(
                x: leadingPlacement.touchTargetCenterX,
                y: trimHandleSurfaceHeight / 2
            )
            clipTrimDragHandle(
                blockID: blockID,
                edge: .trailing,
                totalFrames: totalFrames,
                arrowVisualOffsetX: trailingPlacement.arrowVisualOffsetX
            )
            .position(
                x: trailingPlacement.touchTargetCenterX,
                y: trimHandleSurfaceHeight / 2
            )
        }
        .frame(width: visualWidth, height: trimHandleSurfaceHeight, alignment: .center)
    }

    private func clipTrimDragHandle(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int,
        arrowVisualOffsetX: CGFloat
    ) -> some View {
        let trimPhase = trimArrowHandlePhase(edge: edge)
        return NLEClipTrimArrowHandleView(
            edge: edge,
            phase: trimPhase,
            arrowVisualOffsetX: arrowVisualOffsetX,
            // IMPORTANT!! The retained vector scene owns the visible arrow
            // whenever it is enabled, so it can transfer selection on the
            // current project-frame callback. This clear SwiftUI surface keeps
            // the full 52pt trim hit target without painting a stale duplicate.
            showsVisual: !usesRetainedVectorBase
        )
            .contentShape(
                NLEClipTrimVisibleArrowHitShape(
                    arrowVisualOffsetX: arrowVisualOffsetX
                )
            )
            // The UIKit scrub overlay yields this selected edge's complete
            // pass-through column. Own the resulting SwiftUI touch with a
            // high-priority zero-distance drag so physical input and XCUI
            // coordinate input drive the same gesture callbacks.
            .highPriorityGesture(
                clipTrimDragGesture(
                    blockID: blockID,
                    edge: edge,
                    totalFrames: totalFrames
                )
            )
            .simultaneousGesture(clipTrimMergeProposalGesture(edge: edge, totalFrames: totalFrames))
            .simultaneousGesture(clipPreviousGapDoubleTapGesture(edge: edge))
            .accessibilityLabel(
                appUILocalization.text(
                    edge == .leading ? "Trim clip leading edge" : "Trim clip trailing edge"
                )
            )
            .accessibilityValue(trimPhase.accessibilityValue)
            .accessibilityIdentifier(
                edge == .leading
                    ? "handle.nle_clip.\(blockID).leading.trim"
                    : "handle.nle_clip.\(blockID).trailing.trim"
            )
    }

    private func clipTrimDragGesture(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some Gesture {
        let dragKey = "\(blockID)|\(edge)"
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                if activeTrimDragKey != dragKey {
                    activeTrimDragKey = dragKey
                    handleClipTrimDirectTouch(
                        .began(location: value.startLocation),
                        blockID: blockID,
                        edge: edge,
                        totalFrames: totalFrames
                    )
                }
                handleClipTrimDirectTouch(
                    .moved(
                        location: value.location,
                        translationX: value.translation.width
                    ),
                    blockID: blockID,
                    edge: edge,
                    totalFrames: totalFrames
                )
            }
            .onEnded { value in
                if activeTrimDragKey != dragKey {
                    activeTrimDragKey = dragKey
                    handleClipTrimDirectTouch(
                        .began(location: value.startLocation),
                        blockID: blockID,
                        edge: edge,
                        totalFrames: totalFrames
                    )
                }
                handleClipTrimDirectTouch(
                    .ended(
                        location: value.location,
                        translationX: value.translation.width
                    ),
                    blockID: blockID,
                    edge: edge,
                    totalFrames: totalFrames
                )
                activeTrimDragKey = nil
            }
    }

    private func clipMoveDragGesture(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        visualWidth: CGFloat
    ) -> some Gesture {
        DragGesture(
            minimumDistance: Self.moveDragMinimumDistance,
            coordinateSpace: .named(dragCoordinateSpaceName)
        )
            .onChanged { value in
                if activeMoveClipID != block.id {
                    resetClipMoveDragPreview()
                    activeMoveClipID = block.id
                    onMovePreviewChanged(block.id)
                }
                activeMoveRawTranslationX = value.translation.width
                let effectiveTranslationX = effectiveClipMoveTranslation(
                    value.translation.width
                )
                activeMoveTranslationX = effectiveTranslationX
                let targetIndex = clipMoveTargetIndex(
                    blockID: block.id,
                    translationX: effectiveTranslationX
                )
                if targetIndex != activeMoveTargetIndex {
                    activeMoveTargetIndex = targetIndex
                    AutomationLogger.shared.log(
                        "nle_clip_reorder_drag_preview",
                        fields: [
                            "clip_id": .string(block.id),
                            "from_index": .int(blockIndex(block.id) ?? -1),
                            "to_index": .int(targetIndex ?? -1),
                            "translation_x": .double(Double(effectiveTranslationX)),
                            "status": .string(targetIndex == nil ? "unavailable" : "ok")
                        ]
                    )
                }
                updateClipMoveEdgeAutoScrollSession(
                    dragScreenX: value.location.x
                )
            }
            .onEnded { value in
                activeMoveRawTranslationX = value.translation.width
                let effectiveTranslationX = effectiveClipMoveTranslation(
                    value.translation.width
                )
                defer { resetClipMoveDragPreview() }
                let threshold = max(
                    Self.moveDragMinimumTranslation,
                    min(96, max(visualWidth, Self.selectedMinimumWidth) * 0.24)
                )
                guard abs(effectiveTranslationX) >= threshold else { return }
                guard let fromIndex = blockIndex(block.id),
                      let targetIndex = clipMoveTargetIndex(
                        blockID: block.id,
                        translationX: effectiveTranslationX
                      ),
                      targetIndex != fromIndex else {
                    return
                }
                let modelApplied = onMoveClip(block.id, targetIndex)
                AutomationLogger.shared.log(
                    "nle_clip_reorder_drop_committed",
                    fields: [
                        "clip_id": .string(block.id),
                        "from_index": .int(fromIndex),
                        "to_index": .int(targetIndex),
                        "translation_x": .double(Double(effectiveTranslationX)),
                        "model_applied": .bool(modelApplied),
                        "status": .string(modelApplied ? "ok" : "ignored")
                    ]
                )
            }
    }

    private func blockIndex(_ blockID: String) -> Int? {
        blocks.firstIndex(where: { $0.id == blockID })
    }

    private func clipMoveTargetIndex(blockID: String, translationX: CGFloat) -> Int? {
        guard let sourceIndex = blockIndex(blockID) else { return nil }
        let centerXs = blocks.map { block in
            let centerFrame = block.timelineStartFrame
                + max(1, block.timelineEndFrame - block.timelineStartFrame) / 2
            return contentX(forFrame: centerFrame)
        }
        return NLEClipReorderDropPolicy.targetIndex(
            sourceIndex: sourceIndex,
            draggedCenterX: centerXs[sourceIndex],
            translationX: translationX,
            candidateCenterXs: centerXs
        )
    }

    private func effectiveClipMoveTranslation(_ rawTranslationX: CGFloat) -> CGFloat {
        TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
            rawTranslationX: rawTranslationX,
            consumedContentOffsetDelta: activeMoveConsumedContentOffsetDelta
        )
    }

    private func resetClipMoveDragPreview() {
        let hadActiveMove = activeMoveClipID != nil
        let didAutoScroll = activeMoveConsumedContentOffsetDelta != 0
        let finalAutoScrollFrame = moveEdgeAutoScrollSession.currentFrame
        moveEdgeAutoScrollClock.stop()
        moveEdgeAutoScrollSession.isActive = false
        activeMoveRawTranslationX = nil
        activeMoveConsumedContentOffsetDelta = 0
        activeMoveClipID = nil
        activeMoveTranslationX = 0
        activeMoveTargetIndex = nil
        if hadActiveMove {
            onMovePreviewChanged(nil)
        }
        if didAutoScroll {
            onEdgeAutoScrollFrameNudge(finalAutoScrollFrame, true)
        }
    }

    private func updateClipMoveEdgeAutoScrollSession(dragScreenX: CGFloat) {
        moveEdgeAutoScrollSession.dragScreenX = dragScreenX
        guard !moveEdgeAutoScrollSession.isActive else { return }

        moveEdgeAutoScrollSession.isActive = true
        moveEdgeAutoScrollSession.currentFrame = currentFrame
        moveEdgeAutoScrollClock.configure { dt in
            let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: moveEdgeAutoScrollSession.dragScreenX,
                viewportWidth: layout.viewportWidth
            )
            guard velocity != 0 else { return }

            let requestedDelta = velocity * CGFloat(dt)
            let consumedDelta: CGFloat
            if FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ) {
                guard let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                    requestedContentOffsetDelta: requestedDelta,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    currentFrame: moveEdgeAutoScrollSession.currentFrame
                ) else { return }
                moveEdgeAutoScrollSession.currentFrame = nudge.targetFrame
                consumedDelta = nudge.consumedContentOffsetDelta
                onEdgeAutoScrollFrameNudge(nudge.targetFrame, false)
            } else {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                var resolvedConsumedDelta: CGFloat = 0
                withTransaction(transaction) {
                    resolvedConsumedDelta = viewportState.nudgeContentOffset(
                        by: requestedDelta,
                        viewportWidth: layout.viewportWidth,
                        contentWidth: layout.contentWidth
                    )
                }
                consumedDelta = resolvedConsumedDelta
            }
            guard consumedDelta != 0,
                  let rawTranslationX = activeMoveRawTranslationX,
                  let activeMoveClipID else {
                return
            }

            activeMoveConsumedContentOffsetDelta += consumedDelta
            let effectiveTranslationX = effectiveClipMoveTranslation(
                rawTranslationX
            )
            activeMoveTranslationX = effectiveTranslationX
            activeMoveTargetIndex = clipMoveTargetIndex(
                blockID: activeMoveClipID,
                translationX: effectiveTranslationX
            )
        }
        moveEdgeAutoScrollClock.start(immediateTickInterval: 1.0 / 60.0)
    }

    private func handleClipTrimDirectTouch(
        _ phase: NLEClipTrimDirectTouchPhase,
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) {
        switch phase {
        case .began(let location):
            PerformanceInteractionIntervalRecorder.shared.begin(
                .trim,
                source: "nle_clip_trim"
            )
            // Owner 2026-07-25 ("클립 트림 할 때 버벅임이 심함"): measure the main
            // run loop for exactly this trim gesture so the release row names the
            // work that held the main actor instead of leaving a bare gap number.
            MainActorStallProbe.shared.begin()
            beginClipTrimDiagnosticGestureIfNeeded(
                blockID: blockID,
                edge: edge,
                location: location,
                translationX: 0,
                totalFrames: totalFrames
            )
            activeTrimConsumedContentOffsetDelta = 0
            // Freeze the touched clip's source bounds and adjustment
            // availability at touch-down. High-rate move callbacks then read
            // only this immutable interaction context.
            activeTrimContext = resolveClipTrimContext(blockID, edge)
            // Owner 2026-07-25 ("컷 길이 조정 자석 스냅"): freeze this drag's
            // magnet target index alongside the trim context, and zero the
            // per-drag snap lookup counters the drag summary reports.
            trimSnapCandidateSession.begin(
                staticCandidates: activeTrimContext?.snapCandidates ?? []
            )
            NLEClipTrimSnapLookupDiagnostics.shared.beginDrag()
            let previewSequence = UUID()
            activeTrimLivePreviewSequence = previewSequence
            onClipTrimLivePreviewEvent(
                .began(clipID: blockID, sequence: previewSequence)
            )
        case .moved(let location, let translationX):
            updateClipTrimDirectTouch(
                blockID: blockID,
                edge: edge,
                location: location,
                translationX: translationX,
                totalFrames: totalFrames
            )
        case .ended(let location, let translationX):
            defer {
                PerformanceInteractionIntervalRecorder.shared.end(
                    .trim,
                    source: "nle_clip_trim"
                )
            }
            finishClipTrimDirectTouch(
                blockID: blockID,
                edge: edge,
                location: location,
                translationX: translationX,
                totalFrames: totalFrames
            )
        case .cancelled:
            PerformanceInteractionIntervalRecorder.shared.cancel(
                .trim,
                source: "nle_clip_trim"
            )
            logClipTrimMainActorStall(outcome: "cancelled")
            activeTrimInteractionState = .inactive
            onClipTrimGhostPreview(nil, nil)
            endClipTrimLivePreview(committed: false)
            resetClipTrimAutoScrollState()
            resetClipTrimDiagnosticGestureState()
        }
    }

    /// Always-on measurement row for one trim gesture: how long the main run
    /// loop stayed busy in a single pass, and which instrumented scope owned the
    /// worst pass. `unattributed` means the time was outside every scope below
    /// (SwiftUI evaluation, layout, Core Animation commit or another subsystem).
    private func logClipTrimMainActorStall(outcome: String) {
        let snapshot = MainActorStallProbe.shared.end()
        guard snapshot.hasObservation else { return }
        AutomationLogger.shared.log(
            "nle_clip_trim_main_thread_stall",
            fields: [
                "outcome": .string(outcome),
                "interaction_frame_budget_ms": .double(InteractionFrameBudgetPolicy.budgetMilliseconds()),
                "interaction_frame_budget_target_hz": .int(InteractionFrameBudgetPolicy.targetRefreshHz),
                "interaction_frame_budget_source": .string(InteractionFrameBudgetPolicy.budgetSource()),
                "main_thread_busy_max_ms": .double((snapshot.busyMaxMilliseconds * 100).rounded() / 100),
                "main_thread_busy_pass_count": .int(snapshot.passCount),
                "main_thread_busy_over_budget_count": .int(snapshot.overBudgetPassCount),
                "main_thread_stall_count": .int(snapshot.stallPassCount),
                "main_thread_busy_attribution": .string(snapshot.worstAttribution),
                "main_thread_busy_attributed_ms": .double((snapshot.worstScopeMilliseconds * 100).rounded() / 100),
                "main_thread_busy_unattributed_ms": .double(
                    (snapshot.worstUnattributedMilliseconds * 100).rounded() / 100
                ),
                "main_thread_busy_source": .string("main_run_loop_pass_observer"),
                "snap_lookup_count": .int(NLEClipTrimSnapLookupDiagnostics.shared.lookupCount),
                "snap_lookup_snapped_count": .int(
                    NLEClipTrimSnapLookupDiagnostics.shared.snappedLookupCount
                ),
                "snap_candidate_lookup_count": .int(
                    NLEClipTrimSnapLookupDiagnostics.shared.maxCandidateCount
                ),
                "snap_candidate_lookup_ms": .double(
                    NLEClipTrimSnapLookupDiagnostics.shared.roundedTotalMilliseconds
                ),
                "status": .string("ok")
            ]
        )
    }

    private func updateClipTrimDirectTouch(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        location: CGPoint,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        beginClipTrimDiagnosticGestureIfNeeded(
            blockID: blockID,
            edge: edge,
            location: location,
            translationX: translationX,
            totalFrames: totalFrames
        )
        guard NLEClipTrimTouchRoutingPolicy.intent(translationX: translationX) == .drag else {
            return
        }
        if activeTrimLongPressEdge == edge,
           NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
               edge: edge,
               translationX: translationX,
               totalFrames: totalFrames,
               contentWidth: trimTimelineWidth,
               lengthenRoomFrames: clipTrimLengthenRoomFrames(edge)
           ) {
            // A shortening drag, and an outward drag that still has material to
            // reveal, are trims — not merge requests — even when a slow finger
            // or XCUI gesture crossed the long-press timer before moving beyond
            // its tolerance. Merge keeps the gesture only once the edge has no
            // lengthen room left, where covering the neighbour is the only
            // possible outcome.
            activeTrimLongPressEdge = nil
        }
        guard activeTrimLongPressEdge != edge else { return }
        if activeTrimRawTranslationX == nil {
            AutomationLogger.shared.log(
                "nle_clip_trim_gesture_started",
                fields: [
                    "clip_id": .string(blockID),
                    "edge": .string("\(edge)"),
                    "context_available": .bool(activeTrimContext != nil),
                    "diagnostic_gesture_id": .string(activeTrimDiagnosticGestureID ?? ""),
                    "selected_clip_id": .string(selectedAvailability?.clipID ?? ""),
                    "translation_x": .double(Double(translationX)),
                    "touch_x": .double(Double(clipTrimViewportX(edge: edge, translationX: translationX))),
                    "touch_y": .double(Double(location.y)),
                    "status": .string(activeTrimContext == nil ? "unavailable" : "ok")
                ]
            )
        }
        let dragViewportX = clipTrimViewportX(edge: edge, translationX: translationX)
        activeTrimRawTranslationX = translationX
        activeTrimDragViewportX = dragViewportX
        updateClipTrimDragPreview(
            edge: edge,
            translationX: effectiveClipTrimTranslation(translationX),
            totalFrames: totalFrames
        )
        updateClipTrimEdgeAutoScrollSession(dragScreenX: dragViewportX)
    }

    private func finishClipTrimDirectTouch(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        location: CGPoint,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        let touchX = clipTrimViewportX(edge: edge, translationX: translationX)
        if NLEClipTrimTouchRoutingPolicy.intent(translationX: translationX) == .arm {
            armClipTrimHandle(edge: edge)
            logClipTrimDiagnostic(
                "nle_clip_trim_gesture_ended",
                fields: [
                    "clip_id": .string(blockID),
                    "edge": .string("\(edge)"),
                    "raw_translation_x": .double(Double(translationX)),
                    "touch_x": .double(Double(touchX)),
                    "touch_y": .double(Double(location.y)),
                    "outcome": .string("armed"),
                    "status": .string("ok")
                ]
            )
            logClipTrimMainActorStall(outcome: "armed")
            endClipTrimLivePreview(committed: false)
            resetClipTrimAutoScrollState()
            resetClipTrimDiagnosticGestureState()
            return
        }

        // A very fast release is allowed to arrive without an intermediate
        // moved callback. Prime the same preview/context path before committing.
        updateClipTrimDirectTouch(
            blockID: blockID,
            edge: edge,
            location: location,
            translationX: translationX,
            totalFrames: totalFrames
        )
        logClipTrimDiagnostic(
            "nle_clip_trim_release_received",
            fields: [
                "clip_id": .string(blockID),
                "edge": .string("\(edge)"),
                "raw_translation_x": .double(Double(translationX)),
                "touch_x": .double(Double(touchX)),
                "touch_y": .double(Double(location.y)),
                "status": .string("ok")
            ]
        )
        let effectiveTranslationX = effectiveClipTrimTranslation(translationX)
        let modelApplied: Bool
        if activeTrimLongPressEdge != edge {
            logClipTrimGhostCommit(
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames
            )
            modelApplied = commitClipTrimDrag(
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames
            )
        } else {
            modelApplied = false
        }
        logClipTrimDiagnostic(
            "nle_clip_trim_gesture_ended",
            fields: [
                "clip_id": .string(blockID),
                "edge": .string("\(edge)"),
                "raw_translation_x": .double(Double(translationX)),
                "effective_translation_x": .double(Double(effectiveTranslationX)),
                "touch_x": .double(Double(touchX)),
                "touch_y": .double(Double(location.y)),
                "context_available": .bool(activeTrimContext != nil),
                "model_applied": .bool(modelApplied),
                "outcome": .string(
                    activeTrimLongPressEdge == edge
                        ? "merge_gesture_owned"
                        : (modelApplied ? "committed" : "not_committed")
                ),
                "status": .string(modelApplied ? "ok" : "ignored")
            ]
        )
        if !modelApplied {
            // Always-on refusal record (owner 2026-07-25): a dropped lengthen
            // used to leave NO log at all — neither `nle_clip_adjusted` nor
            // `nle_clip_adjustment_ignored` — because the gesture never reached
            // the commit. One row per release names the stage that dropped it.
            logClipTrimRejection(
                blockID: blockID,
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames,
                mergeOwnedGesture: activeTrimLongPressEdge == edge
            )
        }
        logClipTrimMainActorStall(outcome: modelApplied ? "committed" : "not_committed")
        activeTrimInteractionState = .inactive
        onClipTrimGhostPreview(nil, nil)
        endClipTrimLivePreview(committed: modelApplied)
        resetClipTrimAutoScrollState()
        resetClipTrimDiagnosticGestureState()
    }

    private func armClipTrimHandle(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) {
        let isAvailable = clipTrimEdgeIsAvailable(edge)
        let output = NLEClipTrimStagedInteractionPolicy.arm(
            edge: edge,
            isAvailable: isAvailable
        )
        activeTrimInteractionState = output.state
        AutomationLogger.shared.log(
            "nle_clip_trim_handle_armed",
            fields: [
                "edge": .string("\(edge)"),
                "is_available": .bool(isAvailable),
                "status": .string(output.state == .inactive ? "unavailable" : "ok")
            ]
        )
    }

    private func clipPreviousGapDoubleTapGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> some Gesture {
        TapGesture(count: 2)
            .onEnded {
                guard edge == .leading,
                      let selectedAvailability,
                      selectedAvailability.previousGapFrames > 0 else {
                    return
                }
                _ = onClosePreviousGap("nle_clip_leading_double_tap")
            }
    }

    private func clipTrimMergeProposalGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some Gesture {
        LongPressGesture(
            minimumDuration: SubtitleSegmentLongPressMergeGesturePolicy.activationDuration,
            maximumDistance: SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
        .sequenced(before: DragGesture(minimumDistance: 0))
        .onChanged { value in
            switch value {
            case .first(true), .second(true, _):
                activeTrimLongPressEdge = edge
                activeTrimInteractionState = .inactive
                resetClipTrimAutoScrollState()
                // A merge long-press is not a boundary trim: drop any shadow the
                // drag preview may have started so the two gestures don't fight.
                onClipTrimGhostPreview(nil, nil)
                endClipTrimLivePreview(committed: false)
            default:
                break
            }
        }
        .onEnded { value in
            // Only raise the proposal when the merge press still OWNS the edge.
            // A drag the trim arbitration reclaimed already committed a boundary
            // move, so firing the popup here too would stack a merge dialog on
            // top of a finished trim.
            let didOwnMergeGesture: Bool
            if case .second(true, let dragValue?) = value, activeTrimLongPressEdge == edge {
                didOwnMergeGesture = true
                requestClipMergeProposal(
                    edge: edge,
                    translationX: dragValue.translation.width,
                    totalFrames: totalFrames
                )
            } else {
                didOwnMergeGesture = false
            }
            activeTrimLongPressEdge = nil
            activeTrimInteractionState = .inactive
            onClipTrimGhostPreview(nil, nil)
            endClipTrimLivePreview(committed: false)
            if didOwnMergeGesture {
                resetClipTrimDiagnosticGestureState()
            }
        }
    }

    private func requestClipMergeProposal(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        guard abs(translationX) >= SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation else {
            return
        }
        let lengthenFrameDelta = signedTrimFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        )
        guard lengthenFrameDelta > 0 else { return }
        _ = onRequestClipMergeProposal(edge, lengthenFrameDelta)
    }

    private func updateClipTrimDragPreview(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        MainActorStallProbe.shared.beginScope("clip_trim_preview_callback")
        defer { MainActorStallProbe.shared.endScope("clip_trim_preview_callback") }
        let baseState = resolvedClipTrimInteractionState(edge: edge)
        let output = NLEClipTrimStagedInteractionPolicy.preview(
            from: baseState,
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: trimTimelineWidth
        )
        activeTrimInteractionState = output.state

        // Owner 2026-07-11 ("클립 경계 그림자 프리뷰"): report the frame-quantized
        // ghost boundary so the panel renders a shadow at the destination. The
        // real clip box stays put; the commit still lands on release through
        // `commitClipTrimDrag` → `onAdjustClip`.
        if let ghost = resolveClipTrimGhost(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        ) {
            activeTrimAutoScrollTargetFrame = ghost.ghostBoundaryFrame
            onClipTrimGhostPreview(edge, ghost.ghostBoundaryFrame)
            if let sequence = activeTrimLivePreviewSequence,
               let clipID = activeTrimContext?.clipID {
                onClipTrimLivePreviewEvent(
                    .changed(
                        NLEClipTrimLivePreviewRequest(
                            sequence: sequence,
                            clipID: clipID,
                            edge: edge,
                            boundaryFrame: ghost.ghostBoundaryFrame
                        )
                    )
                )
            }
            if NLEClipTrimDiagnosticsPolicy.isEnabled(),
               !activeTrimDiagnosticPreviewLogged {
                activeTrimDiagnosticPreviewLogged = true
                logClipTrimDiagnostic(
                    "nle_clip_trim_preview_updated",
                    fields: [
                        "edge": .string("\(edge)"),
                        "translation_x": .double(Double(translationX)),
                        "signed_frame_delta": .int(output.previewSignedFrames ?? 0),
                        "origin_frame": .int(currentTrimEdgeFrame(edge: edge) ?? -1),
                        "ghost_boundary_frame": .int(ghost.ghostBoundaryFrame),
                        "snapped": .bool(ghost.didSnap),
                        "snap_kind": .string(ghost.snappedCandidateKind ?? ""),
                        "phase": .string(output.state.phase.rawValue),
                        "status": .string("ok")
                    ]
                )
            }
        } else {
            activeTrimAutoScrollTargetFrame = nil
            if NLEClipTrimDiagnosticsPolicy.isEnabled(),
               !activeTrimDiagnosticPreviewLogged {
                activeTrimDiagnosticPreviewLogged = true
                logClipTrimDiagnostic(
                    "nle_clip_trim_preview_updated",
                    fields: [
                        "edge": .string("\(edge)"),
                        "translation_x": .double(Double(translationX)),
                        "signed_frame_delta": .int(output.previewSignedFrames ?? 0),
                        "phase": .string(output.state.phase.rawValue),
                        "status": .string("unavailable")
                    ]
                )
            }
        }
    }

    private func consumeClipTrimAutoScroll(_ consumedContentOffsetDelta: CGFloat) {
        guard consumedContentOffsetDelta.isFinite, consumedContentOffsetDelta != 0,
              let edge = activeTrimInteractionState.edge,
              let rawTranslationX = activeTrimRawTranslationX else {
            return
        }
        activeTrimConsumedContentOffsetDelta += consumedContentOffsetDelta
        updateClipTrimDragPreview(
            edge: edge,
            translationX: effectiveClipTrimTranslation(rawTranslationX),
            totalFrames: totalFrames
        )
    }

    private func effectiveClipTrimTranslation(_ rawTranslationX: CGFloat) -> CGFloat {
        TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
            rawTranslationX: rawTranslationX,
            consumedContentOffsetDelta: activeTrimConsumedContentOffsetDelta
        )
    }

    private func runClipTrimEdgeAutoScrollReplay() {
        let edge = NLEMulticlipTimelinePlanner.ClipAdjustmentEdge.leading
        let rawTranslationX: CGFloat = 24
        activeTrimConsumedContentOffsetDelta = 0
        // Drive the diagnostic replay through the same frozen-context path a real
        // drag uses; falls back to the selected block if no resolver is wired.
        if let block = selectedTrimBlock {
            activeTrimContext = resolveClipTrimContext(block.id, edge)
        }
        trimSnapCandidateSession.begin(
            staticCandidates: activeTrimContext?.snapCandidates ?? []
        )
        NLEClipTrimSnapLookupDiagnostics.shared.beginDrag()
        activeTrimRawTranslationX = rawTranslationX
        activeTrimDragViewportX = max(0, layout.viewportWidth - 4)
        updateClipTrimDragPreview(
            edge: edge,
            translationX: rawTranslationX,
            totalFrames: totalFrames
        )
        updateClipTrimEdgeAutoScrollSession(dragScreenX: max(0, layout.viewportWidth - 4))

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            let effectiveTranslationX = effectiveClipTrimTranslation(rawTranslationX)
            logClipTrimGhostCommit(
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames
            )
            _ = commitClipTrimDrag(
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames
            )
            activeTrimInteractionState = .inactive
            onClipTrimGhostPreview(nil, nil)
            endClipTrimLivePreview(committed: false)
            resetClipTrimAutoScrollState()
        }
    }

    private func endClipTrimLivePreview(committed: Bool) {
        guard let sequence = activeTrimLivePreviewSequence else { return }
        activeTrimLivePreviewSequence = nil
        onClipTrimLivePreviewEvent(
            .ended(sequence: sequence, committed: committed)
        )
    }

    private func updateClipTrimEdgeAutoScrollSession(dragScreenX: CGFloat) {
        trimEdgeAutoScrollSession.dragScreenX = dragScreenX
        guard !trimEdgeAutoScrollSession.isActive else { return }

        trimEdgeAutoScrollSession.isActive = true
        trimEdgeAutoScrollSession.currentFrame = currentFrame
        if NLEClipEdgeAutoScrollProbePolicy.isEnabled {
            AutomationLogger.shared.log(
                "timeline_drag_edge_auto_scroll_probe",
                fields: [
                    "source": .string("nle_clip_trim_direct"),
                    "phase": .string("session_start"),
                    "drag_screen_x": .double(Double(dragScreenX)),
                    "viewport_width": .double(Double(layout.viewportWidth)),
                    "content_width": .double(Double(layout.contentWidth)),
                    "current_frame": .int(currentFrame)
                ]
            )
        }
        trimEdgeAutoScrollClock.configure { dt in
            let resolvedDragScreenX = trimEdgeAutoScrollSession.dragScreenX
            let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: resolvedDragScreenX,
                viewportWidth: layout.viewportWidth
            )
            if NLEClipEdgeAutoScrollProbePolicy.isEnabled {
                AutomationLogger.shared.log(
                    "timeline_drag_edge_auto_scroll_probe",
                    fields: [
                        "source": .string("nle_clip_trim_direct"),
                        "phase": .string("clock_tick"),
                        "drag_screen_x": .double(Double(resolvedDragScreenX)),
                        "viewport_width": .double(Double(layout.viewportWidth)),
                        "velocity_points_per_sec": .double(Double(velocity)),
                        "interval_sec": .double(dt)
                    ]
                )
            }
            guard velocity != 0 else { return }

            let requestedDelta = velocity * CGFloat(dt)
            let beforeOffset = viewportState.contentOffsetX
            let consumedDelta: CGFloat
            let navigationMode: String
            if FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ) {
                guard let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                    requestedContentOffsetDelta: requestedDelta,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    currentFrame: trimEdgeAutoScrollSession.currentFrame
                ) else { return }
                trimEdgeAutoScrollSession.currentFrame = nudge.targetFrame
                consumedDelta = nudge.consumedContentOffsetDelta
                onEdgeAutoScrollFrameNudge(nudge.targetFrame, false)
                navigationMode = "fixed_center_frame"
            } else {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                var resolvedConsumedDelta: CGFloat = 0
                withTransaction(transaction) {
                    resolvedConsumedDelta = viewportState.nudgeContentOffset(
                        by: requestedDelta,
                        viewportWidth: layout.viewportWidth,
                        contentWidth: layout.contentWidth
                    )
                }
                consumedDelta = resolvedConsumedDelta
                navigationMode = "viewport_offset"
            }
            guard consumedDelta != 0 else { return }

            consumeClipTrimAutoScroll(consumedDelta)
            if NLEClipEdgeAutoScrollProbePolicy.isEnabled {
                AutomationLogger.shared.log(
                    "timeline_drag_edge_auto_scroll_tick",
                    fields: [
                        "source": .string("nle_clip_trim"),
                        "target_frame": .int(activeTrimAutoScrollTargetFrame ?? -1),
                        "drag_screen_x": .double(Double(resolvedDragScreenX)),
                        "viewport_width": .double(Double(layout.viewportWidth)),
                        "content_width": .double(Double(layout.contentWidth)),
                        "velocity_points_per_sec": .double(Double(velocity)),
                        "requested_delta_x": .double(Double(requestedDelta)),
                        "consumed_delta_x": .double(Double(consumedDelta)),
                        "content_offset_before_x": .double(Double(beforeOffset)),
                        "content_offset_after_x": .double(Double(beforeOffset + consumedDelta)),
                        "navigation_mode": .string(navigationMode),
                        "status": .string("consumed")
                    ]
                )
            }
        }
        // Apply one frame immediately so edge scrolling never waits for the
        // second CADisplayLink callback (the first callback only seeds dt).
        trimEdgeAutoScrollClock.start(immediateTickInterval: 1.0 / 60.0)
    }

    private func resetClipTrimAutoScrollState() {
        let didAutoScroll = activeTrimConsumedContentOffsetDelta != 0
        let finalAutoScrollFrame = trimEdgeAutoScrollSession.currentFrame
        trimEdgeAutoScrollClock.stop()
        trimEdgeAutoScrollSession.isActive = false
        activeTrimRawTranslationX = nil
        activeTrimDragViewportX = nil
        activeTrimAutoScrollTargetFrame = nil
        activeTrimConsumedContentOffsetDelta = 0
        activeTrimDragKey = nil
        // Drop the frozen drag context so the next touch re-captures fresh
        // availability and an idle probe/fallback doesn't read a stale clip.
        activeTrimContext = nil
        trimSnapCandidateSession.end()
        if didAutoScroll {
            onEdgeAutoScrollFrameNudge(finalAutoScrollFrame, true)
        }
    }

    /// The selected clip's strip block (the one carrying the trim handles).
    private var selectedTrimBlock: NLEMulticlipTimelinePlanner.ClipStripBlock? {
        guard let selectedAvailability else { return nil }
        return blocks.first(where: { $0.id == selectedAvailability.clipID })
    }

    /// The dragged edge's current timeline frame (leading = block start,
    /// trailing = block end).
    private func clipTrimEdgeFrame(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        block: NLEMulticlipTimelinePlanner.ClipStripBlock
    ) -> Int {
        edge == .leading ? block.timelineStartFrame : block.timelineEndFrame
    }

    /// Resolve the pure clip-boundary ghost for a drag sample. The achievable
    /// range is derived from the selected clip's frames and its
    /// `ClipAdjustmentAvailability`, matching exactly what `adjustingClip`
    /// commits on release:
    /// - trailing: `[start + minimumFrames, end + trailingLengthenRoomFrames]`
    /// - leading:  `[start − leadingLengthenRoomFrames, end − minimumFrames]`
    ///   Owner 2026-07-25 ("클립 시작 위치 유지 + 뒤로 밀기"): the leading
    ///   lengthen room is the source head material, symmetric with trailing.
    ///   The ghost travel is the commit's `frameDelta`; on commit the planner
    ///   first closes any preceding gap, then keeps the start pinned and
    ///   ripples everything after the clip by the inserted frames.
    private func resolveClipTrimGhost(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) -> NLEClipBoundaryGhostPolicy.Output? {
        // Prefer the immutable context frozen at touch-down so an unselected
        // clip's drag resolves from the clip it grabbed, not the stale
        // `selectedAvailability`. `selectedTrimBlock`/`selectedAvailability`
        // stay as the fallback for the diagnostic edge-auto-scroll replay probe.
        let startFrame: Int
        let endFrame: Int
        let availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability
        if let context = activeTrimContext, context.edge == edge {
            startFrame = context.timelineStartFrame
            endFrame = context.timelineEndFrame
            availability = context.availability
        } else if let block = selectedTrimBlock, let selected = selectedAvailability {
            startFrame = block.timelineStartFrame
            endFrame = block.timelineEndFrame
            availability = selected
        } else {
            return nil
        }
        let frameCount = max(0, endFrame - startFrame)
        let shortenRoom = max(0, frameCount - availability.minimumFrameCount)
        let edgeFrame = edge == .leading ? startFrame : endFrame
        let lowerBound: Int
        let upperBound: Int
        switch edge {
        case .leading:
            lowerBound = edgeFrame - max(0, availability.leadingLengthenRoomFrames)
            upperBound = edgeFrame + shortenRoom
        case .trailing:
            lowerBound = edgeFrame - shortenRoom
            upperBound = edgeFrame + max(0, availability.trailingLengthenRoomFrames)
        }
        // Owner 2026-07-25 ("컷 길이 조정 자석 스냅"): magnetize the quantized
        // boundary onto the playhead / subtitle-segment edges inside the same
        // achievable range the clamp enforces. Candidates were frozen at
        // touch-down; only the live playhead merges per change, so each sample
        // is an O(log n) lookup inside the 240Hz budget.
        let snapInput: NLEClipTrimBoundarySnapInput?
        if editorInterfaceSettings.enableMagnetSnapping,
           trimSnapCandidateSession.isActive,
           let context = activeTrimContext, context.edge == edge {
            snapInput = NLEClipTrimBoundarySnapInput(
                candidates: trimSnapCandidateSession.candidates(playheadFrame: currentFrame),
                fps: context.timelineFPS,
                thresholdFrames: NLEClipTrimBoundarySnapPolicy.thresholdFrames(
                    fps: context.timelineFPS,
                    totalFrames: totalFrames,
                    contentWidth: trimTimelineWidth,
                    magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                ),
                excludedOriginalFrames: [startFrame, endFrame]
            )
        } else {
            snapInput = nil
        }
        let lookupStartedAt = snapInput == nil ? 0 : CACurrentMediaTime()
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: edge,
            edgeFrame: edgeFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: trimTimelineWidth,
            lowerBoundFrame: lowerBound,
            upperBoundFrame: upperBound,
            snap: snapInput
        )
        if let snapInput {
            NLEClipTrimSnapLookupDiagnostics.shared.recordLookup(
                milliseconds: max(0, (CACurrentMediaTime() - lookupStartedAt) * 1_000),
                candidateCount: snapInput.candidates.count,
                didSnap: output.didSnap
            )
        }
        return output
    }

    /// One diagnostic row per ghost-drag commit at drag end (event
    /// `clip_boundary_ghost_drag_committed`, from → to frame), mirroring the
    /// KPD-147 arrow logging. A zero-effect release (ghost pinned to the
    /// boundary) logs nothing, matching the commit's own no-op path.
    private func logClipTrimGhostCommit(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        guard let ghost = resolveClipTrimGhost(
                edge: edge,
                translationX: translationX,
                totalFrames: totalFrames
              ),
              let commit = ghost.commit,
              let fromFrame = currentTrimEdgeFrame(edge: edge) else {
            return
        }
        let clipID = activeTrimContext?.clipID ?? selectedTrimBlock?.id ?? ""
        AutomationLogger.shared.log(
            "clip_boundary_ghost_drag_committed",
            fields: [
                "clip_id": .string(clipID),
                "edge": .string(edge == .leading ? "leading" : "trailing"),
                "direction": .string(commit.direction == .lengthen ? "lengthen" : "shorten"),
                "from_frame": .int(fromFrame),
                "to_frame": .int(ghost.ghostBoundaryFrame),
                "frame_delta": .int(commit.frameDelta),
                "snapped": .bool(ghost.didSnap),
                "snap_frame": .int(ghost.didSnap ? ghost.ghostBoundaryFrame : -1),
                "snap_kind": .string(ghost.snappedCandidateKind ?? "")
            ]
        )
    }

    /// Owner 2026-07-25 ("늘리기가 바로 안되고 줄였다가 늘리면 늘어남"): a trim
    /// drag that ends without a model mutation must say WHY. The ghost/commit
    /// refusals below are otherwise invisible on device — the diagnostic events
    /// are gated behind `TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS`, so a swallowed
    /// lengthen produced no automation row at all and could not be diagnosed
    /// from a device log. This row is always written, once per release.
    private func logClipTrimRejection(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int,
        mergeOwnedGesture: Bool
    ) {
        let signedFrameDelta = signedTrimFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        )
        let lengthenRoomFrames = clipTrimLengthenRoomFrames(edge)
        let shortenRoomFrames = clipTrimShortenRoomFrames
        let reason: String
        if mergeOwnedGesture {
            reason = "merge_gesture_owned"
        } else if activeTrimContext == nil && selectedAvailability == nil {
            reason = "context_unavailable"
        } else if signedFrameDelta == 0 {
            reason = "sub_frame_drag"
        } else if signedFrameDelta > 0, lengthenRoomFrames == 0 {
            reason = "no_lengthen_room"
        } else if signedFrameDelta < 0, shortenRoomFrames == 0 {
            reason = "no_shorten_room"
        } else {
            reason = "model_refused"
        }
        AutomationLogger.shared.log(
            "nle_clip_trim_rejected",
            fields: [
                "clip_id": .string(activeTrimContext?.clipID ?? blockID),
                "edge": .string("\(edge)"),
                "direction": .string(signedFrameDelta < 0 ? "shorten" : "lengthen"),
                "signed_frame_delta": .int(signedFrameDelta),
                "edge_frame": .int(currentTrimEdgeFrame(edge: edge) ?? -1),
                "lengthen_room_frames": .int(lengthenRoomFrames),
                "shorten_room_frames": .int(shortenRoomFrames),
                "translation_x": .double(Double(translationX)),
                "reason": .string(reason),
                "status": .string("ignored")
            ]
        )
    }

    /// The dragged edge's current timeline frame, preferring the frozen drag
    /// context (so an unselected clip's drag reports the clip it grabbed) and
    /// falling back to the selected block for the diagnostic replay probe.
    private func currentTrimEdgeFrame(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> Int? {
        if let context = activeTrimContext, context.edge == edge {
            return context.edgeFrame
        }
        guard let block = selectedTrimBlock else { return nil }
        return clipTrimEdgeFrame(edge: edge, block: block)
    }

    private func commitClipTrimDrag(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) -> Bool {
        MainActorStallProbe.shared.beginScope("clip_trim_commit")
        defer { MainActorStallProbe.shared.endScope("clip_trim_commit") }
        // Strip-side commit breakdown (owner 2026-07-25, 538: commit 24.8–28.5
        // ms as one scope): ghost resolve / select / model adjust are stamped
        // separately so the release row splits the strip's share from the
        // model's (`nle_clip_adjusted` carries the model-side phases).
        let commitStartedAt = ProcessInfo.processInfo.systemUptime
        activeTrimInteractionState = .inactive
        guard let ghost = resolveClipTrimGhost(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        ),
              let commit = ghost.commit else {
            logClipTrimDiagnostic(
                "nle_clip_trim_commit_result",
                fields: [
                    "edge": .string("\(edge)"),
                    "translation_x": .double(Double(translationX)),
                    "model_applied": .bool(false),
                    "status": .string("no_effect")
                ]
            )
            return false
        }
        // rev430 atomic F: selection was deferred from touch-down to here so the
        // drag mutated nothing mid-flight. Select the dragged clip now (only when
        // it isn't already selected) so the single `adjustSelectedNLEClip` commit
        // re-times the clip the arrow belongs to. Both run synchronously in this
        // release handler, so the model sees one atomic select-then-commit.
        let ghostResolvedAt = ProcessInfo.processInfo.systemUptime
        if let clipID = activeTrimContext?.clipID, selectedAvailability?.clipID != clipID {
            onSelectClip(clipID)
        }
        let clipSelectedAt = ProcessInfo.processInfo.systemUptime
        let clipID = activeTrimContext?.clipID ?? selectedTrimBlock?.id ?? ""
        let fromFrame = currentTrimEdgeFrame(edge: edge) ?? -1
        let modelApplied = onAdjustClip(commit.edge, commit.direction, commit.frameDelta)
        let modelAdjustedAt = ProcessInfo.processInfo.systemUptime
        AutomationLogger.shared.log(
            "nle_clip_trim_commit_breakdown",
            fields: [
                "clip_id": .string(clipID),
                "edge": .string("\(edge)"),
                "model_applied": .bool(modelApplied),
                "ghost_resolve_elapsed_ms": .double(
                    (max(0, ghostResolvedAt - commitStartedAt) * 100_000).rounded() / 100
                ),
                "select_elapsed_ms": .double(
                    (max(0, clipSelectedAt - ghostResolvedAt) * 100_000).rounded() / 100
                ),
                "model_adjust_elapsed_ms": .double(
                    (max(0, modelAdjustedAt - clipSelectedAt) * 100_000).rounded() / 100
                ),
                "commit_total_elapsed_ms": .double(
                    (max(0, modelAdjustedAt - commitStartedAt) * 100_000).rounded() / 100
                ),
                "status": .string("ok")
            ]
        )
        logClipTrimDiagnostic(
            "nle_clip_trim_commit_result",
            fields: [
                "clip_id": .string(clipID),
                "edge": .string("\(edge)"),
                "direction": .string(commit.direction == .lengthen ? "lengthen" : "shorten"),
                "from_frame": .int(fromFrame),
                "to_frame": .int(ghost.ghostBoundaryFrame),
                "frame_delta": .int(commit.frameDelta),
                "translation_x": .double(Double(translationX)),
                "model_applied": .bool(modelApplied),
                "status": .string(modelApplied ? "ok" : "ignored")
            ]
        )
        return modelApplied
    }

    private func beginClipTrimDiagnosticGestureIfNeeded(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        location: CGPoint,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        guard NLEClipTrimDiagnosticsPolicy.isEnabled(),
              activeTrimDiagnosticGestureID == nil else {
            return
        }
        activeTrimDiagnosticGestureID = UUID().uuidString
        activeTrimDiagnosticPreviewLogged = false
        logClipTrimDiagnostic(
            "nle_clip_trim_touch_received",
            fields: [
                "clip_id": .string(blockID),
                "edge": .string("\(edge)"),
                "selected_clip_id": .string(selectedAvailability?.clipID ?? ""),
                "handle_phase": .string(trimArrowHandlePhase(edge: edge).accessibilityValue),
                "touch_x": .double(Double(clipTrimViewportX(edge: edge, translationX: translationX))),
                "touch_y": .double(Double(location.y)),
                "translation_x": .double(Double(translationX)),
                "total_frames": .int(totalFrames),
                "content_width": .double(Double(trimTimelineWidth)),
                "viewport_width": .double(Double(layout.viewportWidth)),
                "content_offset_x": .double(Double(layout.contentOffsetX)),
                "status": .string("ok")
            ]
        )
    }

    private func clipTrimViewportX(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat
    ) -> CGFloat {
        let edgeFrame: Int
        if let context = activeTrimContext, context.edge == edge {
            edgeFrame = context.edgeFrame
        } else if let block = selectedTrimBlock {
            edgeFrame = clipTrimEdgeFrame(edge: edge, block: block)
        } else {
            edgeFrame = 0
        }
        return contentX(forFrame: edgeFrame) + layout.contentOffsetX + translationX
    }

    private func logClipTrimDiagnostic(
        _ event: String,
        fields: [String: AutomationLogValue]
    ) {
        guard NLEClipTrimDiagnosticsPolicy.isEnabled() else { return }
        var diagnosticFields = fields
        diagnosticFields["diagnostic_gesture_id"] = .string(activeTrimDiagnosticGestureID ?? "")
        AutomationLogger.shared.log(event, fields: diagnosticFields)
    }

    private func resetClipTrimDiagnosticGestureState() {
        activeTrimDiagnosticGestureID = nil
        activeTrimDiagnosticPreviewLogged = false
    }

    private func resolvedClipTrimInteractionState(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> NLEClipTrimStagedInteractionState {
        if activeTrimInteractionState.edge == edge,
           activeTrimInteractionState.phase == .armed || activeTrimInteractionState.phase == .editingPreview {
            return activeTrimInteractionState
        }
        let output = NLEClipTrimStagedInteractionPolicy.arm(
            edge: edge,
            isAvailable: clipTrimEdgeIsAvailable(edge)
        )
        activeTrimInteractionState = output.state
        return output.state
    }

    /// Remaining outward room for the dragged edge, in timeline frames — the
    /// same ceiling `resolveClipTrimGhost` clamps the shadow to and the release
    /// commit applies. Both edges room out at their source-media end: trailing
    /// at `sourceMediaFrameCount − sourceEndFrame`, leading at `sourceStartFrame`
    /// (owner 2026-07-25 "클립 시작 위치 유지 + 뒤로 밀기" — a leading lengthen
    /// keeps the start pinned and ripples the tail, so its room is the source
    /// head material, never the preceding gap).
    private func clipTrimLengthenRoomFrames(
        _ edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> Int {
        guard let availability = activeTrimContext?.availability ?? selectedAvailability else {
            return 0
        }
        switch edge {
        case .leading:
            return max(0, availability.leadingLengthenRoomFrames)
        case .trailing:
            return max(0, availability.trailingLengthenRoomFrames)
        }
    }

    /// Remaining inward room for either edge, in timeline frames.
    private var clipTrimShortenRoomFrames: Int {
        guard let availability = activeTrimContext?.availability ?? selectedAvailability else {
            return 0
        }
        return max(0, availability.frameCount - availability.minimumFrameCount)
    }

    private func clipTrimEdgeIsAvailable(
        _ edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> Bool {
        // During a drag the frozen context owns the dragged clip's availability
        // (covers both edges); idle/probe falls back to the selected clip.
        guard let availability = activeTrimContext?.availability ?? selectedAvailability else {
            return false
        }
        switch edge {
        case .leading:
            return availability.canShortenLeading
                || availability.canLengthenLeading
                || availability.previousGapFrames > 0
        case .trailing:
            return availability.canShortenTrailing
                || availability.canLengthenTrailing
        }
    }

    private func trimArrowHandlePhase(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> NLEClipTrimArrowHandlePhase {
        if activeTrimLongPressEdge == edge {
            return .armed
        }
        guard activeTrimInteractionState.edge == edge else {
            return .inactive
        }
        switch activeTrimInteractionState.phase {
        case .inactive:
            return .inactive
        case .armed:
            return .armed
        case .editingPreview:
            return .editing
        }
    }

    private func signedTrimFrameDelta(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) -> Int {
        NLEClipTrimStagedInteractionPolicy.signedFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: trimTimelineWidth
        )
    }

    private var trimTimelineWidth: CGFloat {
        max(layout.contentWidth, layout.viewportWidth, 1)
    }

    private func contentX(forFrame frame: Int) -> CGFloat {
        NLEClipStripTimelineLayout.contentX(
            forFrame: frame,
            totalFrames: totalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        )
    }
}

private enum NLEClipTrimDirectTouchPhase {
    case began(location: CGPoint)
    case moved(location: CGPoint, translationX: CGFloat)
    case ended(location: CGPoint, translationX: CGFloat)
    case cancelled
}

/// Only the highlighted clip exposes trim arrows. This keeps a shared seam from
/// advertising two visually identical targets while only one owns the edit.
nonisolated enum NLEClipTrimArrowPlaybackVisibilityPolicy {
    static func shows(
        isFeatureEnabled: Bool,
        isSelected: Bool,
        isPlaying _: Bool
    ) -> Bool {
        isFeatureEnabled && isSelected
    }
}

private enum NLEClipTrimArrowHandlePhase: Sendable {
    case inactive
    case armed
    case editing

    var accessibilityValue: String {
        switch self {
        case .inactive:
            return "Inactive"
        case .armed:
            return "Armed"
        case .editing:
            return "Editing"
        }
    }
}

/// Shared retained visual/hit target for a heal-join seam. A stable UIButton +
/// CAShapeLayer pair prevents SwiftUI image remnants while the parent timeline
/// page receives its live horizontal pinch transform.
struct NLEClipCutBoundaryDeleteControl: UIViewRepresentable {
    let seamFrame: Int
    var compensatesParentPinchScale = false
    /// Build 663 defense ②: a freshly created seam keeps its ✕ visible but
    /// disarmed for `NLEClipCutBoundaryDeleteArmingPolicy.postCutGraceInterval`
    /// so the gesture right after a cut cannot undo it.
    var isArmed = true
    let action: (Int) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    func makeCoordinator() -> Coordinator {
        Coordinator(seamFrame: seamFrame, action: action)
    }

    func makeUIView(context: Context) -> NLEClipCutBoundaryDeleteUIKitControl {
        let control = NLEClipCutBoundaryDeleteUIKitControl(
            compensatesParentPinchScale: compensatesParentPinchScale
        )
        control.addTarget(
            context.coordinator,
            action: #selector(Coordinator.activate(_:)),
            for: .touchUpInside
        )
        if compensatesParentPinchScale {
            TimelinePinchSurfaceCoordinator.shared.registerOverlay(control)
        }
        return control
    }

    func updateUIView(
        _ control: NLEClipCutBoundaryDeleteUIKitControl,
        context: Context
    ) {
        context.coordinator.seamFrame = seamFrame
        context.coordinator.action = action
        control.update(
            fillColor: UIColor(editorInterfaceSettings.palette.destructiveAccent)
                .resolvedColor(with: control.traitCollection),
            accessibilityIdentifier:
                "button.nle_clip.delete_cut_boundary.\(seamFrame)",
            isArmed: isArmed
        )
    }

    static func dismantleUIView(
        _ control: NLEClipCutBoundaryDeleteUIKitControl,
        coordinator: Coordinator
    ) {
        if control.compensatesParentPinchScale {
            TimelinePinchSurfaceCoordinator.shared.unregisterOverlay(control)
        }
    }

    final class Coordinator: NSObject {
        var seamFrame: Int
        var action: (Int) -> Void

        init(seamFrame: Int, action: @escaping (Int) -> Void) {
            self.seamFrame = seamFrame
            self.action = action
        }

        /// Build 663 defense ①: `.touchUpInside` alone still fires when the
        /// finger starts a drag inside the 26 pt ✕ and lifts without leaving
        /// it, which is exactly how the owner's "grab the timeline" touch
        /// un-cut every clip. The control classifies the touch; a drag never
        /// commits, and the verdict is recorded for the join diagnostics.
        @MainActor
        @objc func activate(_ sender: NLEClipCutBoundaryDeleteUIKitControl) {
            let peakTravel = sender.consumeTrackingTravel()
            let travel = Double(peakTravel)
            let cancelledByDrag = NLEClipCutBoundaryDeleteArmingPolicy
                .cancelsActivation(travel: peakTravel)
            let store = NLEClipCutBoundaryDeleteArmingStore.shared
            guard !cancelledByDrag else {
                store.noteActivation(
                    seamFrame: seamFrame,
                    gesture: .dragCancelled,
                    travelPoints: travel
                )
                AutomationLogger.shared.log(
                    "nle_clip_cut_boundary_delete_ignored",
                    fields: [
                        "seam_frame": .int(seamFrame),
                        "activation_gesture": .string(
                            NLEClipCutBoundaryDeleteArmingPolicy
                                .ActivationGesture.dragCancelled.rawValue
                        ),
                        "activation_travel_points": .double(travel),
                        "ignore_reason": .string("touch_became_drag"),
                        "status": .string("ignored")
                    ]
                )
                return
            }
            guard store.isDeleteArmed(seamFrame: seamFrame) else {
                store.noteActivation(
                    seamFrame: seamFrame,
                    gesture: .disarmedGrace,
                    travelPoints: travel
                )
                AutomationLogger.shared.log(
                    "nle_clip_cut_boundary_delete_ignored",
                    fields: [
                        "seam_frame": .int(seamFrame),
                        "activation_gesture": .string(
                            NLEClipCutBoundaryDeleteArmingPolicy
                                .ActivationGesture.disarmedGrace.rawValue
                        ),
                        "activation_travel_points": .double(travel),
                        "ignore_reason": .string("post_cut_grace_active"),
                        "status": .string("ignored")
                    ]
                )
                return
            }
            store.noteActivation(
                seamFrame: seamFrame,
                gesture: .tap,
                travelPoints: travel
            )
            action(seamFrame)
        }
    }
}

@MainActor
final class NLEClipCutBoundaryDeleteUIKitControl: UIControl,
    TimelinePinchDynamicOverlayParticipant {
    let compensatesParentPinchScale: Bool
    private let circleLayer = CAShapeLayer()
    private let xLayer = CAShapeLayer()
    private var appliedPinchScaleX: CGFloat = 1
    private var trackingStartPoint: CGPoint?
    private var peakTrackingTravel: CGFloat = 0
    private var isArmedForDelete = true

    init(compensatesParentPinchScale: Bool) {
        self.compensatesParentPinchScale = compensatesParentPinchScale
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isAccessibilityElement = true
        layer.actions = [
            "transform": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
        circleLayer.fillColor = UIColor.systemRed.cgColor
        circleLayer.strokeColor = UIColor.white.withAlphaComponent(0.75).cgColor
        circleLayer.lineWidth = 1
        circleLayer.actions = [
            "path": NSNull(),
            "position": NSNull(),
            "bounds": NSNull(),
            "fillColor": NSNull(),
            "strokeColor": NSNull()
        ]
        xLayer.fillColor = nil
        xLayer.strokeColor = UIColor.white.cgColor
        xLayer.lineWidth = 1.8
        xLayer.lineCap = .round
        xLayer.actions = [
            "path": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
        layer.addSublayer(circleLayer)
        layer.addSublayer(xLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        let size = NLEClipCutBoundaryMergeDisplayPolicy.deleteControlHitSize
        return CGSize(width: size, height: size)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let circleSize: CGFloat = 15
        let circleRect = CGRect(
            x: (bounds.width - circleSize) / 2,
            y: (bounds.height - circleSize) / 2,
            width: circleSize,
            height: circleSize
        )
        circleLayer.frame = bounds
        circleLayer.path = UIBezierPath(ovalIn: circleRect).cgPath
        let xInset: CGFloat = 5.25
        let xPath = UIBezierPath()
        xPath.move(to: CGPoint(x: circleRect.minX + xInset, y: circleRect.minY + xInset))
        xPath.addLine(
            to: CGPoint(x: circleRect.maxX - xInset, y: circleRect.maxY - xInset)
        )
        xPath.move(to: CGPoint(x: circleRect.maxX - xInset, y: circleRect.minY + xInset))
        xPath.addLine(
            to: CGPoint(x: circleRect.minX + xInset, y: circleRect.maxY - xInset)
        )
        xLayer.frame = bounds
        xLayer.path = xPath.cgPath
        applyInverseParentScale()
        CATransaction.commit()
    }

    func update(
        fillColor: UIColor,
        accessibilityIdentifier: String,
        isArmed: Bool = true
    ) {
        circleLayer.fillColor = fillColor.cgColor
        self.accessibilityIdentifier = accessibilityIdentifier
        // Disarmed look: the seam's ✕ stays visible (discoverable) but reads as
        // inert. Hit-testing is decided live in `point(inside:with:)` from the
        // arming store, so a missed re-render can never leave a dead control.
        if isArmedForDelete != isArmed {
            isArmedForDelete = isArmed
            alpha = isArmed ? 1 : Self.disarmedAlpha
        }
        setNeedsLayout()
    }

    static let disarmedAlpha: CGFloat = 0.3

    /// Build 664: EVERY touch falls through to the layers below (playhead
    /// handle / clip strip), armed or not.
    ///
    /// A `UIControl` that accepts a touch owns it for the whole gesture. Build
    /// 663 made a dragged touch stop committing the merge, but "not committing"
    /// is not "releasing": the drag still died inside this control and the
    /// timeline under the owner's finger never moved (20 swallowed grabs in
    /// 47 s on device, all logged `touch_became_drag`). The ✕ therefore keeps
    /// its glyph and its accessibility identity but takes no touches at all;
    /// the surface underneath owns the whole gesture and decides tap (merge)
    /// versus drag (timeline) from one arbiter.
    ///
    /// Keeping `super.point(inside:)` in the expression preserves the bounds
    /// answer for layout/debug callers while the hit-test verdict stays `false`.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        _ = super.point(inside: point, with: event)
        return false
    }

    // MARK: - Tap classification

    /// Peak distance the current/last touch travelled inside the control, then
    /// resets. `activate` uses it to reject a touch that became a drag.
    func consumeTrackingTravel() -> CGFloat {
        defer {
            peakTrackingTravel = 0
            trackingStartPoint = nil
        }
        return peakTrackingTravel
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        trackingStartPoint = touch.location(in: self)
        peakTrackingTravel = 0
        return super.beginTracking(touch, with: event)
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        if let trackingStartPoint {
            let point = touch.location(in: self)
            let dx = point.x - trackingStartPoint.x
            let dy = point.y - trackingStartPoint.y
            peakTrackingTravel = max(peakTrackingTravel, (dx * dx + dy * dy).squareRoot())
        }
        return super.continueTracking(touch, with: event)
    }

    override func cancelTracking(with event: UIEvent?) {
        peakTrackingTravel = 0
        trackingStartPoint = nil
        super.cancelTracking(with: event)
    }

    var timelinePinchOverlayRole: String {
        "clip_delete_control"
    }

    func applyTimelinePinchOverlay(scaleX: CGFloat) {
        guard compensatesParentPinchScale else { return }
        appliedPinchScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        applyInverseParentScale()
    }

    func resetTimelinePinchOverlay() {
        appliedPinchScaleX = 1
        applyInverseParentScale()
    }

    private func applyInverseParentScale() {
        let inverseScaleX =
            TimelinePinchLayerTransformPolicy.inverseOverlayScaleX(
                parentScaleX: appliedPinchScaleX
            )
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        layer.setAffineTransform(
            CGAffineTransform(scaleX: inverseScaleX, y: 1)
        )
        if ownsTransaction {
            CATransaction.commit()
        }
    }
}

private struct NLEClipTrimArrowHandleView: View {
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let phase: NLEClipTrimArrowHandlePhase
    let arrowVisualOffsetX: CGFloat
    let showsVisual: Bool

    var body: some View {
        let subtitleEdge: SubtitleBoundaryEdge = edge == .leading ? .start : .end
        let visualState = SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: phase == .armed,
            isMovingMode: phase == .editing
        )
        let fill = Color(
            red: visualState.fill.red,
            green: visualState.fill.green,
            blue: visualState.fill.blue
        )
        return ZStack {
            Rectangle()
                .fill(Color.clear)
            if showsVisual {
                SubtitleBoundaryArrowShape(edge: subtitleEdge)
                    .fill(fill)
                    .overlay(
                        SubtitleBoundaryArrowShape(edge: subtitleEdge)
                            .stroke(
                                Color.black.opacity(0.94),
                                lineWidth: phase == .inactive ? 1 : 1.4
                            )
                    )
                    .frame(
                        width:
                            BoundaryHandleInteractionTuning
                                .arrowVisibleWidth,
                        height:
                            BoundaryHandleInteractionTuning
                                .arrowVisibleHeight
                    )
                    .offset(x: arrowVisualOffsetX)
            }
        }
        .frame(
            width: BoundaryHandleInteractionTuning.touchTargetSize,
            height: BoundaryHandleInteractionTuning.touchTargetSize
        )
        .accessibilityHidden(true)
    }
}
