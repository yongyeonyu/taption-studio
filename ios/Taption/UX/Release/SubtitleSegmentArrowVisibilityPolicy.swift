import CoreGraphics
import Foundation

/// Owner directive (2026-07-25): subtitle-segment boundary arrows are no
/// longer zoom-gated ("visible from the triangle preset onward"); they render
/// at every zoom level and hide per segment exactly when the segment gets too
/// narrow for both arrows — i.e. when the left arrow's trailing edge would
/// reach the right arrow's leading edge (minus a small clearance).
///
/// Pure, device-free policy so the threshold stays unit-testable. Callers
/// pass the same values the renderer uses: the block's pixel width, the
/// arrow's actual render width (`SubtitleBoundaryArrowMetrics.visibleWidth`)
/// and the block's resolved interior inset (the
/// `SubtitleBoundaryArrowLayoutPolicy` inset derived from
/// `BoundaryHandleInteractionTuning.arrowInteriorInset`).
nonisolated enum SubtitleSegmentArrowVisibilityPolicy {
    /// Minimum clear distance between the two facing arrow edges before they
    /// count as "starting to overlap". Keeps a readable seam between the
    /// glyphs instead of hiding only at exact pixel contact.
    static let minimumInterArrowGap: CGFloat = 4

    /// Narrowest segment (in points) that may still show both arrows.
    /// Derived from the real render geometry, not a free-standing magic
    /// number: each arrow occupies `arrowInteriorInset + arrowWidth` measured
    /// from its boundary, so the facing edges collide when
    /// `width < 2 * (arrowInteriorInset + arrowWidth) + minimumGap`.
    static func minimumSegmentWidthForArrows(
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> CGFloat {
        (arrowInteriorInset + arrowWidth) * 2 + minimumGap
    }

    /// Whether a segment of `segmentWidth` points shows its left/right
    /// boundary arrows. Zoom level is deliberately not an input.
    static func showsArrows(
        segmentWidth: CGFloat,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> Bool {
        segmentWidth >= minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: arrowInteriorInset,
            minimumGap: minimumGap
        )
    }

    // MARK: - Placement (owner 2026-07-29: selected segment stays adjustable)

    /// Where a segment renders its two boundary arrows, or `nil` when it
    /// renders none.
    ///
    /// Owner directive (2026-07-29): a 0.1s cue is a few pixels wide at normal
    /// zoom, so the interior pair never fits and the boundary could not be
    /// adjusted at all. The selected segment therefore always keeps both
    /// arrows: they move outside the block (each mirrored across its own
    /// boundary) as soon as the interior pair would collide. The threshold is
    /// the existing `minimumSegmentWidthForArrows`, not a new constant.
    /// Unselected micro segments still render nothing, so a dense timeline
    /// stays readable; selecting one restores the affordance immediately.
    static func resolvedArrowPlacement(
        segmentWidth: CGFloat,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        isSelected: Bool,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> SubtitleSegmentArrowPlacement? {
        if showsArrows(
            segmentWidth: segmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: arrowInteriorInset,
            minimumGap: minimumGap
        ) {
            return .interior
        }
        return isSelected ? .exterior : nil
    }

    /// Signed distance the arrow's own center sits from its boundary, positive
    /// toward the segment interior. The exterior placement is the exact mirror
    /// of the interior one, so both come from the same two render values.
    static func arrowCenterOffsetFromBoundary(
        placement: SubtitleSegmentArrowPlacement,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat
    ) -> CGFloat {
        let interiorOffset = arrowInteriorInset + arrowWidth / 2
        switch placement {
        case .interior:
            return interiorOffset
        case .exterior:
            return -interiorOffset
        }
    }

    /// How much of the neighbour gap an arrow eats.
    ///
    /// An interior arrow eats none: it sits inside its own block, behind the
    /// boundary chrome. An exterior arrow is the mirror image, so it reaches
    /// `arrowInteriorInset + arrowWidth` past its own boundary into the gap.
    static func exteriorArrowGapReach(
        placement: SubtitleSegmentArrowPlacement,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat
    ) -> CGFloat {
        switch placement {
        case .interior:
            return 0
        case .exterior:
            return arrowInteriorInset + arrowWidth
        }
    }

    // MARK: - Neighbour-aware sides

    /// Clear distance (points) between the two arrows that face each other
    /// across a boundary pair: this segment's inner arrow and the
    /// neighbour's inner arrow.
    ///
    /// Each arrow is drawn `arrowInteriorInset` away from its own boundary, so
    /// the two glyph edges are `neighbourGap + thisInset + neighbourInset`
    /// apart. Negative gaps (overlapping segments) are clamped, matching the
    /// renderer, which never draws a boundary behind its predecessor.
    static func facingArrowClearance(
        neighborGap: CGFloat,
        arrowInteriorInset: CGFloat,
        neighborArrowInteriorInset: CGFloat
    ) -> CGFloat {
        max(0, neighborGap) + arrowInteriorInset + neighborArrowInteriorInset
    }

    /// Clearance the facing pair needs before it reads as two controls.
    ///
    /// Same basis as `minimumSegmentWidthForArrows`, not a new constant: both
    /// interior insets are boundary chrome the arrows share with the boundary
    /// itself (diamond handle, dashed guide line, both block strokes), so they
    /// are not readable seam. Removing them from the clearance leaves the
    /// neighbour gap as the only span able to carry the same
    /// `minimumInterArrowGap` seam the intra-segment rule keeps between two
    /// facing arrow edges.
    static func minimumFacingArrowClearance(
        arrowInteriorInset: CGFloat,
        neighborArrowInteriorInset: CGFloat,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> CGFloat {
        arrowInteriorInset + neighborArrowInteriorInset + minimumGap
    }

    /// Readable seam left between two arrows that face each other across one
    /// boundary pair, for any combination of placements.
    ///
    /// Generalizes the interior rule instead of restating it: the glyph-edge
    /// clearance minus the boundary chrome that is not readable seam is the
    /// bare neighbour gap, and each exterior arrow then eats its own mirrored
    /// reach out of that gap.
    static func facingArrowSeam(
        neighborGap: CGFloat,
        placement: SubtitleSegmentArrowPlacement,
        arrowInteriorInset: CGFloat,
        neighborPlacement: SubtitleSegmentArrowPlacement,
        neighborArrowInteriorInset: CGFloat,
        arrowWidth: CGFloat
    ) -> CGFloat {
        facingArrowClearance(
            neighborGap: neighborGap,
            arrowInteriorInset: arrowInteriorInset,
            neighborArrowInteriorInset: neighborArrowInteriorInset
        )
            - minimumFacingArrowClearance(
                arrowInteriorInset: arrowInteriorInset,
                neighborArrowInteriorInset: neighborArrowInteriorInset,
                minimumGap: 0
            )
            - exteriorArrowGapReach(
                placement: placement,
                arrowWidth: arrowWidth,
                arrowInteriorInset: arrowInteriorInset
            )
            - exteriorArrowGapReach(
                placement: neighborPlacement,
                arrowWidth: arrowWidth,
                arrowInteriorInset: neighborArrowInteriorInset
            )
    }

    /// Whether one side's arrow survives the neighbour on that side.
    ///
    /// `nil` means "no neighbour resolved on this side" (window edge, or the
    /// segment is first/last); that case keeps the pre-existing behaviour and
    /// shows the arrow, so an unresolved neighbour can never hide a control.
    ///
    /// Owner directive (2026-07-29), selection priority: a selected neighbour
    /// whose pair no longer fits inside pushes its arrows outside, across this
    /// boundary. That exterior glyph eats the gap, so this segment's facing
    /// arrow yields — the selected segment's arrows are never the ones hidden
    /// (`arrowVisibility` returns early for the selected segment).
    static func showsArrowFacingNeighbor(
        _ neighbor: SubtitleSegmentArrowNeighbor?,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> Bool {
        guard let neighbor else { return true }
        // A neighbour too narrow for its own pair renders no facing arrow, so
        // there is nothing on the other side of the boundary to collide with.
        guard let neighborPlacement = resolvedArrowPlacement(
            segmentWidth: neighbor.width,
            arrowWidth: arrowWidth,
            arrowInteriorInset: neighbor.arrowInteriorInset,
            isSelected: neighbor.isSelected,
            minimumGap: minimumGap
        ) else { return true }
        return facingArrowSeam(
            neighborGap: neighbor.gap,
            placement: .interior,
            arrowInteriorInset: arrowInteriorInset,
            neighborPlacement: neighborPlacement,
            neighborArrowInteriorInset: neighbor.arrowInteriorInset,
            arrowWidth: arrowWidth
        ) >= minimumGap
    }

    /// Per-side arrow visibility for one segment.
    ///
    /// Owner directive (2026-07-29): touching subtitles stacked a trailing
    /// arrow, the boundary diamond and the next segment's leading arrow in one
    /// unreadable cluster. The inner (facing) arrow of a touching pair is
    /// hidden; the diamond/boundary handle is never hidden here.
    ///
    /// Both rules apply: violating the segment's own width rule hides both
    /// sides, and each side additionally yields to its own neighbour, so one
    /// tight side never hides the other, roomier side.
    ///
    /// Owner directive (2026-07-29): the selected segment is exempt from both
    /// hide rules. It always keeps both arrows — outside the block when the
    /// interior pair does not fit — so a 0.1s cue stays adjustable.
    static func arrowVisibility(
        segmentWidth: CGFloat,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        leadingNeighbor: SubtitleSegmentArrowNeighbor?,
        trailingNeighbor: SubtitleSegmentArrowNeighbor?,
        isSelected: Bool = false,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> SubtitleSegmentArrowSideVisibility {
        guard let placement = resolvedArrowPlacement(
            segmentWidth: segmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: arrowInteriorInset,
            isSelected: isSelected,
            minimumGap: minimumGap
        ) else { return .hidden }
        guard !isSelected else {
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: true,
                showsEndArrow: true,
                placement: placement
            )
        }
        return SubtitleSegmentArrowSideVisibility(
            showsStartArrow: showsArrowFacingNeighbor(
                leadingNeighbor,
                arrowWidth: arrowWidth,
                arrowInteriorInset: arrowInteriorInset,
                minimumGap: minimumGap
            ),
            showsEndArrow: showsArrowFacingNeighbor(
                trailingNeighbor,
                arrowWidth: arrowWidth,
                arrowInteriorInset: arrowInteriorInset,
                minimumGap: minimumGap
            ),
            placement: placement
        )
    }

    /// One pass over the already-sorted visible block list.
    ///
    /// Adjacency is resolved with a single "previous real block" cursor, so
    /// each block costs O(1); no block ever rescans the document. Gap blocks
    /// carry no arrows, so they are skipped as owners but still widen the
    /// measured neighbour gap through their own geometry.
    static func arrowVisibilityByID(
        orderedBlocks: [SubtitleSegmentArrowNeighborInput],
        arrowWidth: CGFloat,
        selectedSegmentID: UUID? = nil,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> [UUID: SubtitleSegmentArrowSideVisibility] {
        guard !orderedBlocks.isEmpty else { return [:] }
        var leadingNeighbors = [SubtitleSegmentArrowNeighbor?](
            repeating: nil,
            count: orderedBlocks.count
        )
        var trailingNeighbors = leadingNeighbors
        var previousRealIndex: Int?
        for index in orderedBlocks.indices where !orderedBlocks[index].isGap {
            defer { previousRealIndex = index }
            guard let previousIndex = previousRealIndex else { continue }
            let previous = orderedBlocks[previousIndex]
            let current = orderedBlocks[index]
            let gap = current.startX - previous.endX
            leadingNeighbors[index] = SubtitleSegmentArrowNeighbor(
                gap: gap,
                width: previous.width,
                arrowInteriorInset: previous.arrowInteriorInset,
                isSelected: previous.id == selectedSegmentID
            )
            trailingNeighbors[previousIndex] = SubtitleSegmentArrowNeighbor(
                gap: gap,
                width: current.width,
                arrowInteriorInset: current.arrowInteriorInset,
                isSelected: current.id == selectedSegmentID
            )
        }

        var visibility: [UUID: SubtitleSegmentArrowSideVisibility] = [:]
        visibility.reserveCapacity(orderedBlocks.count)
        for index in orderedBlocks.indices where !orderedBlocks[index].isGap {
            let block = orderedBlocks[index]
            visibility[block.id] = arrowVisibility(
                segmentWidth: block.width,
                arrowWidth: arrowWidth,
                arrowInteriorInset: block.arrowInteriorInset,
                leadingNeighbor: leadingNeighbors[index],
                trailingNeighbor: trailingNeighbors[index],
                isSelected: block.id == selectedSegmentID,
                minimumGap: minimumGap
            )
        }
        return visibility
    }

    /// Hit-target parity for the retained vector lane.
    ///
    /// The retained scene draws both arrows of every width-eligible segment,
    /// including the two arrows on opposite sides of a shared seam. Their
    /// SwiftUI targets expand toward their own segment interiors, so touching
    /// neighbours do not overlap and must not remove each other's interaction
    /// route. The older neighbour-aware result remains available for callers
    /// that intentionally collapse visual chrome; the subtitle track's live
    /// interaction surface uses this build-500-compatible result.
    static func interactiveArrowVisibilityByID(
        orderedBlocks: [SubtitleSegmentArrowNeighborInput],
        arrowWidth: CGFloat,
        selectedSegmentID: UUID? = nil,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> [UUID: SubtitleSegmentArrowSideVisibility] {
        var visibility: [UUID: SubtitleSegmentArrowSideVisibility] = [:]
        visibility.reserveCapacity(orderedBlocks.count)
        // SILARW1205: silence rows are included. The retained scene draws
        // their arrows by the same width rule, and a row left out here had
        // visible arrows with no touch target.
        for block in orderedBlocks {
            guard let placement = resolvedArrowPlacement(
                segmentWidth: block.width,
                arrowWidth: arrowWidth,
                arrowInteriorInset: block.arrowInteriorInset,
                isSelected: block.id == selectedSegmentID,
                minimumGap: minimumGap
            ) else {
                visibility[block.id] = .hidden
                continue
            }
            visibility[block.id] = SubtitleSegmentArrowSideVisibility(
                showsStartArrow: true,
                showsEndArrow: true,
                placement: placement
            )
        }
        return visibility
    }
}

/// Which side of its own boundary a segment's arrow pair is drawn on.
nonisolated enum SubtitleSegmentArrowPlacement: Equatable, Sendable {
    /// Both arrows inside the block, each `arrowInteriorInset` from its
    /// boundary. The shipped placement for every segment wide enough.
    case interior
    /// Both arrows mirrored outside the block — leading arrow left of the
    /// block, trailing arrow right of it — each still pointing at its own
    /// boundary. Only the selected segment uses this.
    case exterior
}

/// Per-side result of `SubtitleSegmentArrowVisibilityPolicy.arrowVisibility`.
/// Boundary diamonds/handles are intentionally absent: they stay mounted
/// regardless of arrow visibility.
nonisolated struct SubtitleSegmentArrowSideVisibility: Equatable, Sendable {
    let showsStartArrow: Bool
    let showsEndArrow: Bool
    let startOpacity: CGFloat
    let endOpacity: CGFloat
    /// Where the visible arrows are drawn. Meaningless when both sides are
    /// hidden; `.interior` then keeps the previous geometry.
    let placement: SubtitleSegmentArrowPlacement

    init(
        showsStartArrow: Bool,
        showsEndArrow: Bool,
        placement: SubtitleSegmentArrowPlacement = .interior,
        startOpacity: CGFloat = 1,
        endOpacity: CGFloat = 1
    ) {
        self.showsStartArrow = showsStartArrow
        self.showsEndArrow = showsEndArrow
        self.placement = placement
        self.startOpacity = startOpacity
        self.endOpacity = endOpacity
    }

    static let hidden = SubtitleSegmentArrowSideVisibility(
        showsStartArrow: false,
        showsEndArrow: false
    )
    static let visible = SubtitleSegmentArrowSideVisibility(
        showsStartArrow: true,
        showsEndArrow: true
    )

    var showsAnyArrow: Bool { showsStartArrow || showsEndArrow }
    var usesExteriorPlacement: Bool { placement == .exterior }
}

/// Splits live arrow pixels between the canonical retained node and the one
/// top-level overlay that follows transient geometry. This prevents a dragged
/// edge from leaving a second arrow at its source position.
nonisolated enum SubtitleSegmentTransientArrowOwnershipPolicy {
    static let originEchoOpacity: CGFloat = 0.50

    static func originVisibility(
        baseline: SubtitleSegmentArrowSideVisibility,
        segmentID: UUID,
        activeSegmentID: UUID?,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge?
    ) -> SubtitleSegmentArrowSideVisibility {
        guard segmentID == activeSegmentID,
              visualKind == .boundaryTrim else {
            return .hidden
        }
        switch activeBoundaryEdge {
        case .start:
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: baseline.showsStartArrow,
                showsEndArrow: false,
                placement: baseline.placement,
                startOpacity: originEchoOpacity
            )
        case .end:
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: false,
                showsEndArrow: baseline.showsEndArrow,
                placement: baseline.placement,
                endOpacity: originEchoOpacity
            )
        case nil:
            return .hidden
        }
    }

    static func retainedVisibility(
        baseline: SubtitleSegmentArrowSideVisibility,
        segmentID: UUID,
        activeSegmentID: UUID?,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge?
    ) -> SubtitleSegmentArrowSideVisibility {
        guard segmentID == activeSegmentID else { return baseline }
        if visualKind.isWholeSegmentMove {
            return .hidden
        }
        guard visualKind == .boundaryTrim else { return baseline }
        switch activeBoundaryEdge {
        case .start:
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: false,
                showsEndArrow: baseline.showsEndArrow,
                placement: baseline.placement
            )
        case .end:
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: baseline.showsStartArrow,
                showsEndArrow: false,
                placement: baseline.placement
            )
        case nil:
            return baseline
        }
    }

    static func liveVisibility(
        segmentID: UUID,
        activeSegmentID: UUID?,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge?
    ) -> SubtitleSegmentArrowSideVisibility {
        guard segmentID == activeSegmentID else { return .hidden }
        if visualKind.isWholeSegmentMove {
            return .visible
        }
        guard visualKind == .boundaryTrim else { return .hidden }
        switch activeBoundaryEdge {
        case .start:
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: true,
                showsEndArrow: false,
                startOpacity: 1
            )
        case .end:
            return SubtitleSegmentArrowSideVisibility(
                showsStartArrow: false,
                showsEndArrow: true,
                endOpacity: 1
            )
        case nil:
            return .hidden
        }
    }
}

/// The neighbouring segment on one side, in the renderer's own units.
nonisolated struct SubtitleSegmentArrowNeighbor: Equatable, Sendable {
    /// Clear distance in points between the two facing boundaries; `0` when
    /// the segments touch.
    let gap: CGFloat
    /// The neighbour's own pixel width, used only to know whether the
    /// neighbour renders the facing arrow at all.
    let width: CGFloat
    /// The neighbour's resolved interior inset (its own
    /// `SubtitleBoundaryArrowLayoutPolicy` inset).
    let arrowInteriorInset: CGFloat
    /// Selection priority: a selected neighbour keeps its arrows even when it
    /// is too narrow for them, placing them outside — across this boundary.
    let isSelected: Bool

    init(
        gap: CGFloat,
        width: CGFloat,
        arrowInteriorInset: CGFloat,
        isSelected: Bool = false
    ) {
        self.gap = gap
        self.width = width
        self.arrowInteriorInset = arrowInteriorInset
        self.isSelected = isSelected
    }
}

/// One already-projected block, as the subtitle track lays it out.
nonisolated struct SubtitleSegmentArrowNeighborInput: Equatable, Sendable {
    let id: UUID
    let startX: CGFloat
    let endX: CGFloat
    let width: CGFloat
    let isGap: Bool
    let arrowInteriorInset: CGFloat
}
