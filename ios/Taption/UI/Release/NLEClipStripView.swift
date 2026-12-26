import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import TaptionCoreEngine
import UIKit

@MainActor
private final class NLEClipTrimEdgeAutoScrollSession {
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

/// The hidden-clip chip's two sizes, in one place.
///
/// The glyph is 18×16 and the touch target 34 pt wide: a 18 pt chip is not
/// reliably tappable, but 34 stops short of the 44 pt guideline so the chip does
/// not swallow the clip buttons on either side of the join it sits on.
nonisolated enum NLEClipStripHiddenMarkerStyle {
    static let glyphWidth: CGFloat = 18
    static let glyphHeight: CGFloat = 16
    static let touchWidth: CGFloat = 34
}

nonisolated enum NLEClipStripDebugProbePolicy {
    /// Launch-frozen, via `getenv` for the same reason as
    /// `NLEClipEdgeAutoScrollProbePolicy`: `ProcessInfo.environment` materializes
    /// the whole dictionary on every read and this sits in a ViewBuilder.
    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_ENABLE_KEYBOARD_HIDE_DEBUG") else {
            return false
        }
        return String(cString: rawValue) == "1"
    }()
}

/// Publishes the strip's own screen rect, so one run can compare it with the
/// rect the accessibility tree publishes for the same element.
///
/// This is DEX-177's last open question. In the failing run the pixels were at
/// x≈590 (the strip's layout says content origin 590, the residency probe's
/// `convert(bounds, to: nil)` says 590, and the screenshot puts the playhead,
/// the clip edge and the restore chip together there), while
/// `XCUIElement.frame` put the same strip at 284. Two very different fixes
/// follow from where that 306 pt is lost:
///
/// - this probe also reports 284 → SwiftUI's own layout is at 284, and the 590
///   the eye sees is another surface. The interactive chrome would then be
///   drawn somewhere the layout does not describe.
/// - this probe reports 590 → the rect is lost in UIKit's conversion of the
///   hosted SwiftUI elements, and the fix is to place the page at rest with a
///   SwiftUI offset instead of a UIKit transform.
///
/// It publishes through `accessibilityValue` rather than the strip's own value
/// on purpose: that way the number is read from the view that measured it, with
/// no SwiftUI state, no extra body pass and no dependency on the value the
/// stale element is already reporting.
private struct NLEClipStripScreenFrameProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> NLEClipStripScreenFrameProbeView {
        NLEClipStripScreenFrameProbeView()
    }

    func updateUIView(
        _ uiView: NLEClipStripScreenFrameProbeView,
        context: Context
    ) {
        uiView.setNeedsLayout()
    }
}

private final class NLEClipStripScreenFrameProbeView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "probe.nle_strip.screen_frame"
        accessibilityLabel = "clip strip screen frame"
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard window != nil else { return }
        let rect = convert(bounds, to: nil)
        // The layout's own numbers travel with it, so a reader never has to
        // assume which layout the measured rect belongs to.
        accessibilityValue = String(
            format: "minX=%.1f width=%.1f",
            rect.minX,
            rect.width
        )
    }
}

/// Publishes where a hidden-clip chip is *drawn*, so a test can tap the pixel a
/// finger would rather than the rect the accessibility tree believes in.
///
/// This is the instrument DEX-177 was missing. The previous run proved the two
/// disagree: the strip's own `convert(bounds, to: nil)` said content origin 590
/// and the screenshot agreed, while `XCUIElement.frame` put the same element at
/// 284 — 306 pt into empty canvas. Every tap the old tests made started from
/// that stale rect, so a chip that works perfectly for a finger failed all of
/// them. That is a bad test, not a bad chip: the tap has to start where the
/// pixels are, and only the view hierarchy knows that.
///
/// The probe is mounted at the chip's own `position(x:y:)` and reports the same
/// `convert(bounds, to: nil)` the residency probe uses. It is
/// `isUserInteractionEnabled = false` and `allowsHitTesting(false)`, so it
/// measures the hit test without taking part in it — the tap still has to be
/// won by the chip itself, which is the whole point.
private struct NLEClipStripMarkerScreenFrameProbe: UIViewRepresentable {
    let displayFrame: Int

    func makeUIView(context: Context) -> NLEClipStripMarkerScreenFrameProbeView {
        let view = NLEClipStripMarkerScreenFrameProbeView()
        view.accessibilityIdentifier = "probe.nle_strip.marker.\(displayFrame)"
        return view
    }

    func updateUIView(
        _ uiView: NLEClipStripMarkerScreenFrameProbeView,
        context: Context
    ) {
        uiView.setNeedsLayout()
    }
}

private final class NLEClipStripMarkerScreenFrameProbeView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "hidden clip marker screen frame"
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard window != nil else { return }
        let rect = convert(bounds, to: nil)
        // `midX`/`midY` rather than only `minX`: the test taps the centre, and
        // computing it from minX + width/2 in the test would be a second copy of
        // the arithmetic that decides where the tap lands.
        accessibilityValue = String(
            format: "minX=%.1f midX=%.1f midY=%.1f width=%.1f height=%.1f",
            rect.minX,
            rect.midX,
            rect.midY,
            rect.width,
            rect.height
        )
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
    /// Matches the retained clip-node pool. Above this visible density,
    /// individual 22pt interaction surfaces overlap and cost more than one
    /// 240 Hz input frame, so the lane keeps only the selected clip controls
    /// above the retained overview layer.
    static let maximumMaterializedClipCount = 64

    static func showsClipEditing(clipCount: Int) -> Bool {
        clipCount > 0
    }

    static func usesOverviewLOD(visibleClipCount: Int) -> Bool {
        visibleClipCount > maximumMaterializedClipCount
    }
}

nonisolated struct NLEClipTrimHandlePlacement: Equatable, Sendable {
    let touchTargetCenterX: CGFloat
    let arrowVisualOffsetX: CGFloat
    let arrowPlacement: SubtitleSegmentArrowPlacement
}

nonisolated struct NLEClipTrimInteractionSurfaceLayout: Equatable, Sendable {
    let width: CGFloat
    let leadingBoundaryX: CGFloat
    let trailingBoundaryX: CGFloat

    static func resolve(
        visualWidth: CGFloat,
        touchTargetSize: CGFloat
    ) -> Self {
        let resolvedVisualWidth = max(1, visualWidth)
        let inset = max(0, touchTargetSize)
        return Self(
            width: resolvedVisualWidth + inset * 2,
            leadingBoundaryX: inset,
            trailingBoundaryX: inset + resolvedVisualWidth
        )
    }
}

/// Uses the subtitle-arrow placement contract for selected clip trim controls:
/// interior for a readable clip, mirrored exterior fallback for a micro clip,
/// and the same 72x52 interaction target around the fixed-size glyph.
nonisolated enum NLEClipTrimEndcapPlacementPolicy {
    static func placement(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        boundaryX: CGFloat,
        touchTargetSize: CGFloat,
        arrowVisibleWidth: CGFloat,
        visualWidth: CGFloat = .greatestFiniteMagnitude,
        protectsSharedTransitionBoundary: Bool = false
    ) -> NLEClipTrimHandlePlacement {
        let resolvedArrowInset = min(
            BoundaryHandleInteractionTuning.arrowInteriorInset,
            max(0, max(0, visualWidth) / 2 - max(0, arrowVisibleWidth) / 2)
        )
        let arrowPlacement = protectsSharedTransitionBoundary
            ? SubtitleSegmentArrowPlacement.interior
            : SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: max(0, visualWidth),
                arrowWidth: max(0, arrowVisibleWidth),
                arrowInteriorInset: resolvedArrowInset,
                isSelected: true
            ) ?? .interior
        let placementSign: CGFloat = arrowPlacement == .exterior ? -1 : 1
        let boundaryInset = protectsSharedTransitionBoundary
            ? NLEClipTransitionBoundaryHitTestingPolicy.visualSize / 2
                + NLEClipTransitionBoundaryHitTestingPolicy.trimArrowClearance
            : resolvedArrowInset
        let arrowCenterOffset = placementSign * (
            boundaryInset + max(0, arrowVisibleWidth) / 2
        )
        let targetShift = placementSign * max(
            0,
            touchTargetSize - BoundaryHandleInteractionTuning.touchTargetSize
        ) / 2
        switch edge {
        case .leading:
            let arrowCenterX = boundaryX + arrowCenterOffset
            return NLEClipTrimHandlePlacement(
                touchTargetCenterX: arrowCenterX + targetShift,
                arrowVisualOffsetX: -targetShift,
                arrowPlacement: arrowPlacement
            )
        case .trailing:
            let arrowCenterX = boundaryX - arrowCenterOffset
            return NLEClipTrimHandlePlacement(
                touchTargetCenterX: arrowCenterX - targetShift,
                arrowVisualOffsetX: targetShift,
                arrowPlacement: arrowPlacement
            )
        }
    }
}

nonisolated enum NLEClipTransitionBoundaryHitTestingPolicy {
    static let visualSize: CGFloat = 18
    static let trimArrowClearance: CGFloat = 3

    static func hitRect(
        in bounds: CGRect,
        protectingTrimEdge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge? = nil
    ) -> CGRect {
        switch protectingTrimEdge {
        case .leading:
            return CGRect(
                x: bounds.midX,
                y: bounds.minY,
                width: bounds.width / 2,
                height: bounds.height
            )
        case .trailing:
            return CGRect(
                x: bounds.minX,
                y: bounds.minY,
                width: bounds.width / 2,
                height: bounds.height
            )
        case nil:
            return bounds
        }
    }
}

private struct NLEClipTransitionBoundaryHitShape: Shape {
    let protectingTrimEdge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?

    func path(in rect: CGRect) -> Path {
        Path(
            NLEClipTransitionBoundaryHitTestingPolicy.hitRect(
                in: rect,
                protectingTrimEdge: protectingTrimEdge
            )
        )
    }
}

private struct NLEClipTransitionHandleChrome<Glyph: View>: View {
    let size: CGFloat
    let isSelected: Bool
    let isPressed: Bool
    let glyph: Glyph

    init(
        size: CGFloat,
        isSelected: Bool,
        isPressed: Bool,
        @ViewBuilder glyph: () -> Glyph
    ) {
        self.size = size
        self.isSelected = isSelected
        self.isPressed = isPressed
        self.glyph = glyph()
    }

    var body: some View {
        let visualState = SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: isSelected || isPressed
        )
        let fill = Color(
            red: visualState.fill.red,
            green: visualState.fill.green,
            blue: visualState.fill.blue
        )
        let outlineWidth = SubtitleSegmentVisualContract.diamondOutlineWidth(
            isHighlighted: visualState.isHighlighted
        )
        ZStack {
            Rectangle()
                .fill(
                    fill.opacity(
                        Double(
                            visualState.isHighlighted
                                ? SubtitleSegmentVisualContract.selectedDiamondOpacity
                                : SubtitleSegmentVisualContract.sharpSegmentOpacity
                        )
                    )
                )
                .overlay(
                    Rectangle().stroke(
                        Color.black.opacity(
                            Double(SubtitleSegmentVisualContract.diamondOutlineOpacity)
                        ),
                        lineWidth: outlineWidth
                    )
                )
            glyph
        }
        .frame(width: size, height: size)
        .scaleEffect(visualState.scale)
    }
}

private struct NLEClipTransitionBoundaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay {
            NLEClipTransitionHandleChrome(
                size: NLEClipTransitionBoundaryHitTestingPolicy.visualSize,
                isSelected: false,
                isPressed: false
            ) {
                Rectangle()
                    .fill(
                        Color.black.opacity(
                            Double(SubtitleSegmentVisualContract.diamondOutlineOpacity)
                        )
                    )
                    .frame(
                        width: SubtitleSegmentVisualContract.diamondMarkWidth,
                        height: SubtitleSegmentVisualContract.diamondOutlineWidth(
                            isHighlighted: false
                        )
                    )
            }
        }
    }
}

struct NLEClipTransitionBowtieShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

nonisolated enum NLEClipTransitionBowtieContrast {
    static func usesDarkInk(on fill: SubtitleBoundaryHandleRGB) -> Bool {
        relativeLuminance(of: fill) > 0.179
    }

    static func contrastRatio(on fill: SubtitleBoundaryHandleRGB) -> Double {
        let luminance = relativeLuminance(of: fill)
        return usesDarkInk(on: fill)
            ? (luminance + 0.05) / 0.05
            : 1.05 / (luminance + 0.05)
    }

    private static func relativeLuminance(of color: SubtitleBoundaryHandleRGB) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red)
            + 0.7152 * linear(color.green)
            + 0.0722 * linear(color.blue)
    }
}

struct NLEClipTransitionTimelineMaskShape: Shape {
    let kind: NLEClipTransition.Kind

    func path(in rect: CGRect) -> Path {
        switch NLEClipTransitionEffectCatalog.renderingDefinition(for: kind).timelineMask {
        case .bowtie:
            return NLEClipTransitionBowtieShape().path(in: rect)
        case .none:
            return kind.isKnown
                ? NLEClipTransitionBowtieShape().path(in: rect)
                : Path()
        }
    }
}

private struct NLEClipSharedTransitionBoundary: Identifiable {
    let pair: NLEClipTransitionPair
    let seamFrame: Int
    let transition: NLEClipTransition?

    var id: String { "\(pair.leftClipID)|\(pair.rightClipID)" }
}

nonisolated enum NLEClipTransitionStripProjection {
    static func blocks(
        _ canonicalBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        projection: NLEClipTransitionProjection?,
        selectedTransitionPair: NLEClipTransitionPair?
    ) -> [NLEMulticlipTimelinePlanner.ClipStripBlock] {
        guard let projection, projection.totalFrames > 0 else {
            return canonicalBlocks.map { block in
                var copy = block
                copy.deletableTrailingBoundary = false
                return copy
            }
        }
        let projectedByID = Dictionary(
            uniqueKeysWithValues: projection.clips.map { ($0.clip.id, $0) }
        )
        let incomingOverlapByClipID = Dictionary(
            uniqueKeysWithValues: projection.overlaps.map {
                ($0.transition.rightClipID, $0)
            }
        )
        let outgoingOverlapByClipID = Dictionary(
            uniqueKeysWithValues: projection.overlaps.map {
                ($0.transition.leftClipID, $0)
            }
        )
        let total = CGFloat(projection.totalFrames)
        return canonicalBlocks.compactMap { block in
            guard let projected = projectedByID[block.id],
                  projected.timelineEndFrame > projected.timelineStartFrame else {
                return nil
            }
            // A transition is a first-class visual segment. Clip blocks stop
            // at its outer edges instead of painting underneath the overlap.
            let visibleStartFrame = incomingOverlapByClipID[block.id]?
                .timelineEndFrame ?? projected.timelineStartFrame
            let visibleEndFrame = outgoingOverlapByClipID[block.id]?
                .timelineStartFrame ?? projected.timelineEndFrame
            guard visibleEndFrame > visibleStartFrame else { return nil }
            return NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: block.id,
                displayName: block.displayName,
                timelineStartFrame: visibleStartFrame,
                timelineEndFrame: visibleEndFrame,
                leadingFraction: CGFloat(visibleStartFrame) / total,
                widthFraction: CGFloat(visibleEndFrame - visibleStartFrame) / total,
                isSelected: selectedTransitionPair == nil && block.isSelected,
                deletableTrailingBoundary: false
            )
        }
    }
}

private struct NLEClipTransitionSegment: Identifiable {
    let overlap: NLEClipTransitionOverlap
    let durationFrames: Int

    var pair: NLEClipTransitionPair { overlap.transition.pair }
    var id: String { "\(pair.leftClipID)|\(pair.rightClipID)" }
}

struct NLEClipStripView: View {
    static let height: CGFloat = 34
    nonisolated static let selectedMinimumWidth: CGFloat = 148

    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    var transitionByPair: [NLEClipTransitionPair: NLEClipTransition] = [:]
    var transitionOverlaps: [NLEClipTransitionOverlap] = []
    var transitionOverlapIndex = TimelineIntervalIndex<Int>.empty
    var cachedSelectedTransitionOverlap: NLEClipTransitionOverlap?
    var cachedSelectedTransitionSeamFrame: Int?
    var protectedLeadingClipIDs: Set<String> = []
    var protectedTrailingClipIDs: Set<String> = []
    var selectedClipID: String?
    var cachedSelectedBlock: NLEMulticlipTimelinePlanner.ClipStripBlock?
    var selectedTransitionPair: NLEClipTransitionPair?
    let selectedAvailability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability?
    let totalFrames: Int
    var timelineFillerState: TaptionTimelineFillerState = .empty
    /// Where hidden clips collapsed to, in drawn frames (FEAT-027). The strip
    /// draws the projected clips, so a hidden clip has no width to be drawn or
    /// tapped — this marker is the only thing on screen that points at one.
    var hiddenMarkers: [NLETimelineHiddenMarker] = []
    var onRestoreHiddenClip: (String) -> Void = { _ in }
    let layout: TimelineViewportLayout
    @Binding var viewportState: TimelineViewportState
    let dragCoordinateSpaceName: String
    let currentFrame: Int
    /// WAVJMP1129: live model frame for the body pan anchor; `currentFrame`
    /// is the value of the last SwiftUI update and can trail a seek.
    var liveAnchorFrame: (() -> Int)? = nil
    let isPlaying: Bool
    var timelineFPS: Double = 30
    /// The retained vector scene owns clip fills and idle filename glyphs.
    /// This SwiftUI view keeps only hit testing and genuinely dynamic chrome.
    var usesRetainedVectorBase = false
    /// The filename rail stays 34pt tall, while trim arrows center within the
    /// full waveform clip surface to match subtitle-segment arrow placement.
    var trimHandleSurfaceHeight: CGFloat = Self.height
    let onEdgeAutoScrollFrameNudge: (Int, Bool) -> Void
    let onSelectClip: (String) -> Void
    var onSelectClipForScrub: ((String) -> Void)? = nil
    var onSelectClipTransition: (NLEClipTransitionPair, Int) -> Void = { _, _ in }
    var onRequestNewClipTransition: (NLEClipTransitionPair) -> Void = { _ in }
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
    /// `LAYDRG1205`: a clip body held for the subtitle-segment long-press
    /// duration lifts and reorders in place. `begin` opens the transient
    /// reorder session for that clip and returns whether it started; `move`
    /// reports the drawn-clip index the lifted clip now stands on; `end`
    /// commits on release (`false`) or restores the entry order (`true`).
    var onBeginClipReorder: (String) -> Bool = { _ in false }
    var onMoveClipReorder: (String, Int) -> Bool = { _, _ in false }
    var onEndClipReorder: (_ cancelled: Bool) -> Void = { _ in }
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var trimEdgeAutoScrollClock = TimelineDragEdgeAutoScrollClock()
    @State private var bodyPanAnchor: SubtitleEditModeSegmentPan.Anchor?
    @State private var bodyPanLastFrame: Int?
    /// WAVJMP1129: uptime of the last body-pan release; the Button action that
    /// follows a moved pan must not seek to the clip start.
    @State private var bodyPanEndedAt: TimeInterval?
    /// WAVJMP1129: this body pan saw the waveform canvas scrub already owning
    /// the touch and publishes nothing until release.
    @State private var bodyPanYieldsToCanvas = false
    @GestureState private var bodyPanIsActive = false
    /// `LAYDRG1205`: the lifted clip, from long-press recognition to release.
    @State var bodyReorder: NLEClipInPlaceReorderDrag?
    @State var bodyReorderScroll = NLEClipInPlaceReorderScrollState()
    @GestureState var bodyReorderGestureIsActive = false
    @State private var trimEdgeAutoScrollSession = NLEClipTrimEdgeAutoScrollSession()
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

            ForEach(timelineFillerState.clips) { filler in
                let startX = contentX(forFrame: filler.startFrame)
                let endX = contentX(forFrame: filler.endFrame)
                Rectangle()
                    .fill(Color.black)
                    .overlay(
                        Rectangle()
                            .stroke(Color.white.opacity(0.42), lineWidth: 1)
                    )
                    .frame(
                        width: max(1, endX - startX),
                        height: trimHandleSurfaceHeight
                    )
                    .position(
                        x: startX + max(1, endX - startX) / 2,
                        y: trimHandleSurfaceHeight / 2
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            if usesOverviewLOD {
                if let cachedSelectedBlock {
                    clipButton(cachedSelectedBlock)
                }
                if let cachedSelectedTransitionOverlap {
                    let segment = NLEClipTransitionSegment(
                        overlap: cachedSelectedTransitionOverlap,
                        durationFrames:
                            cachedSelectedTransitionOverlap.transition.durationFrames
                    )
                    transitionControls(for: segment)
                } else if let selectedTransitionPair,
                          let cachedSelectedTransitionSeamFrame,
                          transitionByPair[selectedTransitionPair] == nil {
                    sharedTransitionBoundaryControl(
                        NLEClipSharedTransitionBoundary(
                            pair: selectedTransitionPair,
                            seamFrame: cachedSelectedTransitionSeamFrame,
                            transition: nil
                        )
                    )
                }
            } else {
                ForEach(visibleBlocks) { block in
                    clipButton(block)
                }

                ForEach(sharedTransitionBoundaries) { boundary in
                    sharedTransitionBoundaryControl(boundary)
                }

                ForEach(visibleTransitionSegments) { segment in
                    transitionControls(for: segment)
                }
            }

            // Above the clip buttons on purpose: a marker sits on a join, and the
            // two clips meeting there own that pixel. The marker has to win the
            // hit test or the only way back to a hidden clip is undo.
            ForEach(hiddenMarkers) { marker in
                hiddenClipMarkerButton(marker)
                    .zIndex(30)
            }

            // DEX-177: a probe at each chip's exact position, reporting the rect
            // `convert(bounds, to: nil)` gives for it. It sits above the chip in
            // z-order but takes no touches, so the tap a test aims here is still
            // won or lost by the chip itself.
            if NLEClipStripDebugProbePolicy.isEnabled {
                ForEach(hiddenMarkers) { marker in
                    NLEClipStripMarkerScreenFrameProbe(
                        displayFrame: marker.displayFrame
                    )
                    .frame(
                        width: NLEClipStripHiddenMarkerStyle.touchWidth,
                        height: Self.height
                    )
                    .position(
                        x: hiddenMarkerCenterX(marker),
                        y: Self.height / 2
                    )
                    .allowsHitTesting(false)
                    .zIndex(31)
                }
            }

            if let bodyReorder {
                clipBodyReorderLiftedChip(bodyReorder)
            }

            if NLEClipEdgeAutoScrollProbePolicy.isEnabled,
               let selectedTrimBlock {                Button {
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
        // DEX-177: the strip's own screen rect, next to the one the
        // accessibility tree reports for the same element. Debug-only and
        // launch-frozen; see `NLEClipStripScreenFrameProbe`.
        .background {
            if NLEClipStripDebugProbePolicy.isEnabled {
                NLEClipStripScreenFrameProbe()
                    .allowsHitTesting(false)
            }
        }
        // Selected trim handles intentionally overhang the clip and the time
        // content at project ends. The outer TimelineViewportCanvas remains the
        // viewport clip and supplies the dedicated start/end touch margin.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strip.nle_clips")
        .accessibilityValue(
            ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1"
                ? stripDebugValue
                : ""
        )
        .onDisappear {
            PerformanceInteractionIntervalRecorder.shared.cancel(
                .trim,
                source: "nle_clip_trim"
            )
            endClipTrimLivePreview(committed: false)
        }
    }

    /// What the strip believes it is drawing, for the device UI tests that have
    /// no other way to read it. A screenshot can show that two boxes do not
    /// meet, but not whether the gap is a block's frames, a marker's frame, or
    /// the total they are measured against — so all three are published here.
    ///
    /// `offset` and `content` are the layout this strip was laid out with.
    ///
    /// They are here because DEX-177 needed to know whether the rail and the
    /// scrub overlay's pass-through rects came from the same layout. They do:
    /// the failing run published `offset=590 content=1180`, identical to the
    /// overlay's, while `XCUIElement.frame` put the same rail at 284. So the
    /// layout is not where this class of bug lives — the *accessibility* frame
    /// is, and it is still 306 pt behind the pixels after a playhead jump. A
    /// screenshot can show that two boxes do not meet; only this says whose
    /// numbers they are.
    private var stripDebugValue: String {
        let blockFrames = blocks
            .map { "\($0.timelineStartFrame)-\($0.timelineEndFrame)" }
            .joined(separator: ",")
        let markerFrames = hiddenMarkers
            .map { "\($0.displayFrame)" }
            .joined(separator: ",")
        return "\(blocks.count)|\(totalFrames)|\(blockFrames)|\(markerFrames)"
            + "|offset=\(Int(layout.contentOffsetX))"
            + "|content=\(Int(layout.contentWidth))"
    }

    private var visibleBlocks: ArraySlice<NLEMulticlipTimelinePlanner.ClipStripBlock> {
        NLEClipStripRenderWindow.blocks(
            from: blocks,
            totalFrames: totalFrames,
            layout: layout
        )
    }

    private var usesOverviewLOD: Bool {
        NLEClipStripPresentationPolicy.usesOverviewLOD(
            visibleClipCount: visibleBlocks.count
        )
    }

    private var sharedTransitionBoundaries: [NLEClipSharedTransitionBoundary] {
        guard blocks.count > 1,
              let visibleRange = NLEClipStripRenderWindow.indexRange(
                blocks: blocks,
                totalFrames: totalFrames,
                layout: layout
              ) else {
            return []
        }
        let lower = max(blocks.startIndex + 1, visibleRange.lowerBound)
        let upper = min(blocks.index(before: blocks.endIndex), visibleRange.upperBound + 1)
        guard lower <= upper else { return [] }
        return (lower...upper).compactMap { index in
            let left = blocks[index - 1]
            let right = blocks[index]
            guard left.timelineEndFrame == right.timelineStartFrame else { return nil }
            let pair = NLEClipTransitionPair(
                leftClipID: left.id,
                rightClipID: right.id
            )
            let boundary = NLEClipSharedTransitionBoundary(
                pair: pair,
                seamFrame: right.timelineStartFrame,
                transition: transitionByPair[pair]
            )
            // Applied transitions own their full overlap surface and compact
            // center handle. Only an empty hard-cut boundary gets a separate
            // 44pt add target.
            return boundary.transition == nil ? boundary : nil
        }
    }

    private var visibleTransitionSegments: [NLEClipTransitionSegment] {
        let visibleFrames = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: totalFrames
        )
        guard let candidateRange =
            transitionOverlapIndex.candidateIndexRange(
                overlapping: visibleFrames
            )
        else {
            return []
        }
        return candidateRange.compactMap { sortedIndex in
            guard let overlapIndex =
                transitionOverlapIndex.interval(
                    atSortedIndex: sortedIndex
                )?.id,
                transitionOverlaps.indices.contains(overlapIndex)
            else {
                return nil
            }
            let overlap = transitionOverlaps[overlapIndex]
            guard overlap.timelineEndFrame >= visibleFrames.lowerBound,
                overlap.timelineStartFrame <= visibleFrames.upperBound,
                overlap.timelineEndFrame > overlap.timelineStartFrame
            else {
                return nil
            }
            return NLEClipTransitionSegment(
                overlap: overlap,
                durationFrames: overlap.transition.durationFrames
            )
        }
    }

    @ViewBuilder
    private func transitionControls(for segment: NLEClipTransitionSegment) -> some View {
        transitionSegmentControl(segment)
        transitionAppliedButton(segment)
    }

    private func transitionSegmentControl(
        _ segment: NLEClipTransitionSegment
    ) -> some View {
        let startX = contentX(forFrame: segment.overlap.timelineStartFrame)
        let endX = contentX(forFrame: segment.overlap.timelineEndFrame)
        let width = max(1, endX - startX)
        let isSelected = selectedTransitionPair == segment.pair
        return ZStack {
            NLEClipTransitionTimelineMaskShape(
                kind: segment.overlap.transition.kind
            )
                .fill(Color.green.opacity(0.50))
            if isSelected {
                Rectangle()
                    .stroke(
                        editorInterfaceSettings.palette.accentPrimary,
                        lineWidth: 2
                    )
            }
        }
        .frame(width: width, height: trimHandleSurfaceHeight)
        .contentShape(Rectangle())
        .gesture(
            SpatialTapGesture().onEnded { value in
                let fraction = max(0, min(1, value.location.x / max(width, 1)))
                let tappedFrame = segment.overlap.timelineStartFrame + Int(
                    (CGFloat(segment.durationFrames) * fraction).rounded(.down)
                )
                onSelectClipTransition(
                    segment.pair,
                    min(segment.overlap.timelineEndFrame - 1, tappedFrame)
                )
            }
        )
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.clipTransitionDissolveTitle)
        )
        .accessibilityIdentifier("segment.nle_clip.transition.\(segment.id)")
        .position(
            x: (startX + endX) / 2,
            y: trimHandleSurfaceHeight / 2
        )
        .zIndex(7)
    }

    private func transitionAppliedButton(
        _ segment: NLEClipTransitionSegment
    ) -> some View {
        let isSelected = selectedTransitionPair == segment.pair
        let bowtieFill = SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: isSelected
        ).fill
        let bowtieInk: Color = NLEClipTransitionBowtieContrast.usesDarkInk(on: bowtieFill)
            ? .black : .white
        return Button {
            AutomationLogger.shared.log(
                "nle_clip_transition_applied_button_tapped",
                fields: [
                    "left_clip_id": .string(segment.pair.leftClipID),
                    "right_clip_id": .string(segment.pair.rightClipID)
                ]
            )
            onSelectClipTransition(segment.pair, segment.overlap.editPointFrame)
            onRequestNewClipTransition(segment.pair)
        } label: {
            Rectangle()
                .fill(Color.clear)
                .frame(
                    width: BoundaryHandleInteractionTuning.touchTargetSize,
                    height: BoundaryHandleInteractionTuning.touchTargetSize
                )
                .overlay {
                    NLEClipTransitionHandleChrome(
                        size: NLEClipTransitionBoundaryHitTestingPolicy.visualSize * 1.3,
                        isSelected: isSelected,
                        isPressed: false
                    ) {
                        NLEClipTransitionBowtieShape()
                            .fill(bowtieInk)
                            .padding(3)
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.clipTransitionBoundaryHandleTitle)
        )
        .accessibilityValue("\(segment.durationFrames)")
        .accessibilityIdentifier("button.nle_clip.transition_applied.\(segment.id)")
        .position(
            x: contentX(forFrame: segment.overlap.editPointFrame),
            y: Self.height
        )
        .zIndex(8)
    }

    private func sharedTransitionBoundaryControl(
        _ boundary: NLEClipSharedTransitionBoundary
    ) -> some View {
        Button {
            onSelectClipTransition(boundary.pair, boundary.seamFrame)
            onRequestNewClipTransition(boundary.pair)
        } label: {
            Rectangle()
                .fill(Color.clear)
            .frame(
                width: NLEClipTransitionBoundaryHitTestingPolicy.visualSize,
                height: NLEClipTransitionBoundaryHitTestingPolicy.visualSize
            )
            .frame(width: 44, height: 44)
            // The glyph stays 18pt while the boundary remains a full 44pt
            // tap-only target.
            .contentShape(
                NLEClipTransitionBoundaryHitShape(
                    protectingTrimEdge: protectedTrimEdge(for: boundary)
                )
            )
        }
        .buttonStyle(NLEClipTransitionBoundaryButtonStyle())
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.clipTransitionBoundaryHandleTitle)
        )
        .accessibilityValue(
            appUILocalization.text(
                AppUIStrings.clipTransitionNoneTitle
            )
        )
        .accessibilityIdentifier("button.nle_clip.transition.\(boundary.id)")
        .position(
            x: contentX(forFrame: boundary.seamFrame),
            // The clip bottom border crosses the 18pt square's center. The
            // surrounding target remains 44pt and trim arrows stay above it.
            y: Self.height
        )
        .zIndex(8)
    }

    private func protectedTrimEdge(
        for boundary: NLEClipSharedTransitionBoundary
    ) -> NLEMulticlipTimelinePlanner.ClipAdjustmentEdge? {
        guard !isPlaying, NLEClipTrimHandlesVisualPolicy.isEnabled else { return nil }
        if selectedClipID == boundary.pair.leftClipID {
            return .trailing
        }
        if selectedClipID == boundary.pair.rightClipID {
            return .leading
        }
        return nil
    }

    /// The only thing on the strip that points at a hidden clip.
    ///
    /// A hide removes the clip's width, so there is no block to draw and nothing
    /// to tap. What survives is the join the hide collapsed to, and this chip sits
    /// on it: one tap restores the earliest clip hidden there, so a run of hidden
    /// clips comes back one at a time and each tap is one undo entry.
    ///
    /// The touch target is deliberately wider than the chip (34pt against an 18pt
    /// glyph) because a 18pt chip is not reliably tappable, but it stops short of
    /// the 44pt guideline so it does not swallow the clip buttons on either side
    /// of the join it sits on.
    private func hiddenClipMarkerButton(_ marker: NLETimelineHiddenMarker) -> some View {
        let markerWidth = NLEClipStripHiddenMarkerStyle.glyphWidth
        let markerHeight = NLEClipStripHiddenMarkerStyle.glyphHeight
        let touchWidth = NLEClipStripHiddenMarkerStyle.touchWidth
        return Button {
            guard let clipID = marker.clipIDs.first else { return }
            onRestoreHiddenClip(clipID)
        } label: {
            ZStack {
                Color.clear
                ZStack {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(editorInterfaceSettings.palette.primaryText.opacity(0.22))
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(
                            editorInterfaceSettings.palette.primaryText.opacity(0.60),
                            lineWidth: 1
                        )
                    HStack(spacing: 1) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 8, weight: .bold))
                        if marker.clipCount > 1 {
                            Text("\(marker.clipCount)")
                                .font(.system(size: 8, weight: .semibold))
                        }
                    }
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                }
                .frame(width: markerWidth, height: markerHeight)
            }
            .frame(width: touchWidth, height: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appUILocalization.text("Restore hidden clip"))
        .accessibilityValue("\(marker.clipCount)")
        .accessibilityIdentifier("button.nle_clip.hidden_restore.\(marker.displayFrame)")
        .position(x: hiddenMarkerCenterX(marker), y: Self.height / 2)
    }

    /// Where a hidden-clip chip is centred on the content.
    ///
    /// One function rather than two, because the DEX-177 probe has to sit
    /// exactly where the chip sits: if the probe and the chip ever compute this
    /// separately and drift, the probe starts measuring a rect the chip is not
    /// in, and the evidence it produces is wrong in the quiet direction — a
    /// passing tap on a chip-shaped hole.
    ///
    /// The clamp is the head/tail case: a hide at either end of the timeline
    /// collapses onto an edge, and half a chip hanging off the content is a chip
    /// the owner cannot see.
    private func hiddenMarkerCenterX(_ marker: NLETimelineHiddenMarker) -> CGFloat {
        let halfChip = NLEClipStripHiddenMarkerStyle.glyphWidth / 2
        let joinX = contentX(forFrame: marker.displayFrame)
        return min(
            max(joinX, halfChip),
            max(halfChip, trimTimelineWidth - halfChip)
        )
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
        let trimInteractionLayout = NLEClipTrimInteractionSurfaceLayout.resolve(
            visualWidth: visualWidth,
            touchTargetSize: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth
        )
        let rootInteractionWidth = showsTrimHandles
            ? trimInteractionLayout.width
            : hitWidth
        let filenameInset = showsTrimHandles
            ? NLEClipStripVisualStyle.selectedFilenameTrimInset
            : NLEClipStripVisualStyle.filenameHorizontalPadding
        return ZStack(alignment: .top) {
            Button {
                guard NLEClipBodyButtonActionPolicy.runsClipStartSeek(
                    isBodyPanActive: bodyPanAnchor != nil || bodyPanYieldsToCanvas,
                    lastBodyPanEndedAt: bodyPanEndedAt,
                    now: ProcessInfo.processInfo.systemUptime
                ) else { return }
                onSelectClip(block.id)
            } label: {
                Text(block.displayName)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(NLEClipStripVisualStyle.filenameForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, filenameInset)
                    .padding(.top, 3)
                    .frame(width: visualWidth, height: Self.height, alignment: .topLeading)
                    .opacity(
                        usesRetainedVectorBase ? 0 : 1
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
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .highPriorityGesture(
                clipBodyGesture(
                    block: block,
                    hitWidth: hitWidth,
                    visualWidth: visualWidth
                ),
                including: .all
            )
            .accessibilityLabel(block.displayName)
            .simultaneousGesture(clipBodyPanGesture)
            .simultaneousGesture(
                clipBodyReorderGesture(block: block, visualWidth: visualWidth)
            )
            .onChange(of: bodyPanIsActive) { _, active in
                if !active { finishClipBodyPan() }
            }
            .onChange(of: bodyReorderGestureIsActive) { _, active in
                // A gesture the system takes away never reports an end.
                if !active { finishClipBodyReorder(cancelled: true) }
            }
            .onDisappear {
                finishClipBodyPan()
                finishClipBodyReorder(cancelled: true)
            }
            .accessibilityIdentifier("button.nle_clip.\(block.id)")
            .zIndex(0)

            if showsTrimHandles {
                // Selection owns both trim inputs. With the retained vector
                // base enabled these are clear 72x52 touch targets and the
                // project-frame scene paints the matching arrows immediately.
                // Adjacent clips still expose only the selected pair so one
                // shared seam never becomes an ambiguous trim target.
                clipTrimDragHandles(
                    blockID: block.id,
                    totalFrames: max(totalFrames, block.timelineEndFrame),
                    surfaceWidth: rootInteractionWidth,
                    leadingBoundaryX: trimInteractionLayout.leadingBoundaryX,
                    trailingBoundaryX: trimInteractionLayout.trailingBoundaryX,
                    protectsLeadingSharedTransitionBoundary:
                        protectedLeadingClipIDs.contains(block.id),
                    protectsTrailingSharedTransitionBoundary:
                        protectedTrailingClipIDs.contains(block.id)
                )
                .frame(
                    width: rootInteractionWidth,
                    height: trimHandleSurfaceHeight,
                    alignment: .center
                )
                .zIndex(3)
            }
        }
        .frame(width: rootInteractionWidth, height: trimHandleSurfaceHeight, alignment: .top)
        .position(x: geometry.centerX, y: trimHandleSurfaceHeight / 2)
        .zIndex(block.isSelected ? 3 : 0)
    }

    private func clipBodyGesture(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        hitWidth: CGFloat,
        visualWidth: CGFloat
    ) -> some Gesture {
        SpatialTapGesture()
            .onEnded { tapValue in
                handleClipBodyTap(
                    block: block,
                    location: tapValue.location,
                    hitWidth: hitWidth,
                    visualWidth: visualWidth
                )
            }
    }

    private var clipBodyPanGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($bodyPanIsActive) { _, active, _ in active = true }
            .onChanged { value in
                if bodyReorder != nil { return }
                if bodyPanYieldsToCanvas { return }
                if bodyPanAnchor == nil {
                    guard NLEClipBodyDragOwnershipPolicy.clipBodyPanPublishes(
                        canvasScrubOwnsTouch:
                            NLEClipBodyDragOwnership.shared.canvasScrubOwnsTouch
                    ) else {
                        bodyPanYieldsToCanvas = true
                        return
                    }
                    let liveFrame = liveAnchorFrame?()
                    let anchorFrame = NLEClipBodyDragOwnershipPolicy.waveformScrubAnchorFrame(
                        liveFrame: liveFrame,
                        layoutFrame: currentFrame,
                        totalFrames: totalFrames
                    )
                    AutomationLogger.shared.log(
                        "nle_clip_body_pan_anchor",
                        fields: [
                            "anchor_frame": .int(anchorFrame),
                            "live_frame": .int(liveFrame ?? -1),
                            "view_frame": .int(currentFrame)
                        ]
                    )
                    bodyPanAnchor = .init(frame: anchorFrame, x: value.startLocation.x)
                    viewportState.releasePlaybackFollow()
                }
                updateClipBodyPan(locationX: value.location.x, finished: false)
            }
            .onEnded { value in
                if bodyReorder == nil {
                    updateClipBodyPan(locationX: value.location.x, finished: true)
                }
                if bodyPanAnchor != nil || bodyPanYieldsToCanvas {
                    bodyPanEndedAt = ProcessInfo.processInfo.systemUptime
                }
                bodyPanAnchor = nil
                bodyPanLastFrame = nil
                bodyPanYieldsToCanvas = false
            }
    }

    private func updateClipBodyPan(locationX: CGFloat, finished: Bool) {
        guard let bodyPanAnchor else { return }
        let targetFrame = SubtitleEditModeSegmentPan.targetFrame(
            anchor: bodyPanAnchor,
            locationX: locationX,
            viewportWidth: layout.viewportWidth,
            zoomScale: Double(layout.contentWidth / max(1, layout.viewportWidth)),
            totalFrames: max(1, totalFrames),
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity,
            horizontalMultiplier: SubtitleEditModeSegmentPan.fixedHorizontalMultiplier
        )
        viewportState.centerOnFrame(
            targetFrame,
            totalFrames: max(1, totalFrames),
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth
        )
        bodyPanLastFrame = targetFrame
        onEdgeAutoScrollFrameNudge(targetFrame, finished)
    }

    /// `LAYDRG1205`: a lift takes the touch from a body pan that had already
    /// anchored inside the long-press travel allowance. The pan settles where
    /// it stands and publishes nothing further.
    func yieldClipBodyPanToReorder() {
        if let bodyPanLastFrame { onEdgeAutoScrollFrameNudge(bodyPanLastFrame, true) }
        bodyPanAnchor = nil
        bodyPanLastFrame = nil
        bodyPanYieldsToCanvas = false
    }

    /// The Button action that follows a lifted clip's release must not run
    /// its select-and-seek-to-clip-start route (`WAVJMP1129`).
    func markClipBodyReorderEnded() {
        bodyPanEndedAt = ProcessInfo.processInfo.systemUptime
    }

    private func finishClipBodyPan() {
        if bodyPanYieldsToCanvas {
            bodyPanYieldsToCanvas = false
            bodyPanEndedAt = ProcessInfo.processInfo.systemUptime
        }
        guard bodyPanAnchor != nil else { return }
        if let bodyPanLastFrame { onEdgeAutoScrollFrameNudge(bodyPanLastFrame, true) }
        bodyPanEndedAt = ProcessInfo.processInfo.systemUptime
        bodyPanAnchor = nil
        bodyPanLastFrame = nil
    }

    private func handleClipBodyTap(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        location: CGPoint,
        hitWidth: CGFloat,
        visualWidth: CGFloat
    ) {
        let visualLocalX = location.x - max(0, hitWidth - visualWidth) / 2
        // Body taps select without a clip-start seek; the shared scrub below
        // publishes the touched frame once. Trim controls retain onSelectClip.
        (onSelectClipForScrub ?? onSelectClip)(block.id)
        let targetFrame = NLEClipTapSeekPolicy.targetFrame(
            localX: visualLocalX,
            visualWidth: visualWidth,
            startFrame: block.timelineStartFrame,
            endFrame: block.timelineEndFrame
        )
        onEdgeAutoScrollFrameNudge(targetFrame, true)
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
        surfaceWidth: CGFloat,
        leadingBoundaryX: CGFloat,
        trailingBoundaryX: CGFloat,
        protectsLeadingSharedTransitionBoundary: Bool,
        protectsTrailingSharedTransitionBoundary: Bool
    ) -> some View {
        let leadingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: leadingBoundaryX,
            touchTargetSize: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth,
            visualWidth: max(0, trailingBoundaryX - leadingBoundaryX),
            protectsSharedTransitionBoundary:
                protectsLeadingSharedTransitionBoundary
        )
        let trailingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .trailing,
            boundaryX: trailingBoundaryX,
            touchTargetSize: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth,
            visualWidth: max(0, trailingBoundaryX - leadingBoundaryX),
            protectsSharedTransitionBoundary:
                protectsTrailingSharedTransitionBoundary
        )
        return ZStack(alignment: .topLeading) {
            clipTrimDragHandle(
                blockID: blockID,
                edge: .leading,
                totalFrames: totalFrames,
                arrowVisualOffsetX: leadingPlacement.arrowVisualOffsetX,
                arrowPlacement: leadingPlacement.arrowPlacement
            )
            .position(
                x: leadingPlacement.touchTargetCenterX,
                y: trimHandleSurfaceHeight / 2
            )
            clipTrimDragHandle(
                blockID: blockID,
                edge: .trailing,
                totalFrames: totalFrames,
                arrowVisualOffsetX: trailingPlacement.arrowVisualOffsetX,
                arrowPlacement: trailingPlacement.arrowPlacement
            )
            .position(
                x: trailingPlacement.touchTargetCenterX,
                y: trimHandleSurfaceHeight / 2
            )
        }
        .frame(width: surfaceWidth, height: trimHandleSurfaceHeight, alignment: .center)
    }

    private func clipTrimDragHandle(
        blockID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int,
        arrowVisualOffsetX: CGFloat,
        arrowPlacement: SubtitleSegmentArrowPlacement
    ) -> some View {
        let trimPhase = trimArrowHandlePhase(edge: edge)
        return NLEClipTrimArrowHandleView(
            edge: edge,
            phase: trimPhase,
            arrowVisualOffsetX: arrowVisualOffsetX,
            arrowPlacement: arrowPlacement,
            // IMPORTANT!! The retained vector scene owns the visible arrow
            // whenever it is enabled, so it can transfer selection on the
            // current project-frame callback. This clear SwiftUI surface keeps
            // the full 72x52 trim hit target without painting a stale duplicate.
            showsVisual:
                !usesRetainedVectorBase
                && activeTrimInteractionState.phase != .editingPreview
        )
            .contentShape(Rectangle())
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
        if activeTrimLivePreviewSequence == nil {
            let previewSequence = UUID()
            activeTrimLivePreviewSequence = previewSequence
            onClipTrimLivePreviewEvent(
                .began(clipID: blockID, sequence: previewSequence)
            )
        }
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
            case .first(true):
                if activeTrimInteractionState.phase == .editingPreview,
                   let rawX = activeTrimRawTranslationX,
                   NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                       edge: edge,
                       translationX: rawX,
                       lengthenRoomFrames: clipTrimLengthenRoomFrames(edge)
                   ) {
                    return
                }
                guard activeTrimLongPressEdge != edge else { return }
                activeTrimLongPressEdge = edge
                activeTrimInteractionState = .inactive
                stopClipTrimAutoScrollForMergeClaim()
                onClipTrimGhostPreview(nil, nil)
                endClipTrimLivePreview(committed: false)
            case .second(true, let dragValue):
                let translationX = dragValue?.translation.width ?? (activeTrimRawTranslationX ?? 0)
                if NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                    edge: edge,
                    translationX: translationX,
                    lengthenRoomFrames: clipTrimLengthenRoomFrames(edge)
                ) {
                    if activeTrimLongPressEdge == edge {
                        activeTrimLongPressEdge = nil
                    }
                    return
                }
                guard activeTrimLongPressEdge != edge else { return }
                activeTrimLongPressEdge = edge
                activeTrimInteractionState = .inactive
                stopClipTrimAutoScrollForMergeClaim()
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
                if let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                    requestedContentOffsetDelta: requestedDelta,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    currentFrame: trimEdgeAutoScrollSession.currentFrame
                ) {
                    trimEdgeAutoScrollSession.currentFrame = nudge.targetFrame
                    consumedDelta = nudge.consumedContentOffsetDelta
                    onEdgeAutoScrollFrameNudge(nudge.targetFrame, false)
                    navigationMode = "fixed_center_frame"
                } else if let edge = activeTrimInteractionState.edge ?? activeTrimContext?.edge,
                          let edgeFrame = currentTrimEdgeFrame(edge: edge) {
                    let overflowDelta = TimelineDragEdgeAutoScrollPolicy
                        .boundaryLengthenOverflowContentOffsetDelta(
                            requestedContentOffsetDelta: requestedDelta,
                            edge: edge,
                            currentGhostFrame: activeTrimAutoScrollTargetFrame ?? edgeFrame,
                            edgeFrame: edgeFrame,
                            lengthenRoomFrames: clipTrimLengthenRoomFrames(edge),
                            contentWidth: layout.contentWidth,
                            totalFrames: totalFrames
                        )
                    guard overflowDelta != 0 else { return }
                    consumedDelta = overflowDelta
                    navigationMode = "boundary_lengthen_overflow"
                } else {
                    return
                }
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
                if resolvedConsumedDelta != 0 {
                    consumedDelta = resolvedConsumedDelta
                    navigationMode = "viewport_offset"
                } else if let edge = activeTrimInteractionState.edge ?? activeTrimContext?.edge,
                          let edgeFrame = currentTrimEdgeFrame(edge: edge) {
                    let overflowDelta = TimelineDragEdgeAutoScrollPolicy
                        .boundaryLengthenOverflowContentOffsetDelta(
                            requestedContentOffsetDelta: requestedDelta,
                            edge: edge,
                            currentGhostFrame: activeTrimAutoScrollTargetFrame ?? edgeFrame,
                            edgeFrame: edgeFrame,
                            lengthenRoomFrames: clipTrimLengthenRoomFrames(edge),
                            contentWidth: layout.contentWidth,
                            totalFrames: totalFrames
                        )
                    guard overflowDelta != 0 else { return }
                    consumedDelta = overflowDelta
                    navigationMode = "boundary_lengthen_overflow"
                } else {
                    return
                }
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

    private func stopClipTrimAutoScrollForMergeClaim() {
        trimEdgeAutoScrollClock.stop()
        trimEdgeAutoScrollSession.isActive = false
        activeTrimAutoScrollTargetFrame = nil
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
        guard cachedSelectedBlock?.id == selectedAvailability.clipID else {
            return nil
        }
        return cachedSelectedBlock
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
    ///   Both lengthen rooms are bounded by source material and the stationary
    ///   neighbour, so the ghost and release commit stop at the same seam.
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

    /// Remaining outward room for the dragged edge, bounded by source material
    /// and the stationary neighbour. The ghost and release commit share it.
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


private struct NLEClipTrimArrowHandleView: View {
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let phase: NLEClipTrimArrowHandlePhase
    let arrowVisualOffsetX: CGFloat
    let arrowPlacement: SubtitleSegmentArrowPlacement
    let showsVisual: Bool

    var body: some View {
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
                SubtitleBoundaryArrowShape(edge: glyphEdge)
                    .fill(fill)
                    .overlay(
                        SubtitleBoundaryArrowShape(edge: glyphEdge)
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
            width: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth,
            height: BoundaryHandleInteractionTuning.touchTargetSize
        )
        .accessibilityHidden(true)
    }

    private var glyphEdge: SubtitleBoundaryEdge {
        switch (edge, arrowPlacement) {
        case (.leading, .interior), (.trailing, .exterior):
            return .start
        case (.trailing, .interior), (.leading, .exterior):
            return .end
        }
    }
}
