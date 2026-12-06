import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Owner directive 2026-07-25: boundary arrows show at every zoom level and
/// hide per segment only when the left/right arrows would overlap.
struct SubtitleSegmentArrowVisibilityPolicyTests {
    private var arrowWidth: CGFloat { SubtitleBoundaryArrowMetrics.visibleWidth }
    private var interiorInset: CGFloat { BoundaryHandleInteractionTuning.arrowInteriorInset }

    @Test func thresholdDerivesFromRealArrowRenderGeometry() {
        // Each arrow occupies inset + arrowWidth from its boundary; the pair
        // needs both spans plus the named clearance.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == (interiorInset + arrowWidth) * 2 + SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap
        )
        // With the shipped metrics (24pt arrow, 6pt inset, 4pt gap) that is 64pt.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
                arrowWidth: 24,
                arrowInteriorInset: 6,
                minimumGap: 4
            ) == 64
        )
    }

    @Test func liveTrimSplitsDraggedAndCanonicalArrowOwnershipByEdge() {
        let segmentID = UUID()

        let retainedStart = SubtitleSegmentTransientArrowOwnershipPolicy
            .retainedVisibility(
                baseline: .visible,
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .boundaryTrim,
                activeBoundaryEdge: .start
            )
        let liveStart = SubtitleSegmentTransientArrowOwnershipPolicy
            .liveVisibility(
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .boundaryTrim,
                activeBoundaryEdge: .start
            )
        #expect(!retainedStart.showsStartArrow)
        #expect(retainedStart.showsEndArrow)
        #expect(liveStart.showsStartArrow)
        #expect(!liveStart.showsEndArrow)

        let retainedEnd = SubtitleSegmentTransientArrowOwnershipPolicy
            .retainedVisibility(
                baseline: .visible,
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .boundaryTrim,
                activeBoundaryEdge: .end
            )
        let liveEnd = SubtitleSegmentTransientArrowOwnershipPolicy
            .liveVisibility(
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .boundaryTrim,
                activeBoundaryEdge: .end
            )
        #expect(retainedEnd.showsStartArrow)
        #expect(!retainedEnd.showsEndArrow)
        #expect(!liveEnd.showsStartArrow)
        #expect(liveEnd.showsEndArrow)
    }

    @Test func liveTrimKeepsOneDimmedOriginEchoPerDraggedEdge() {
        let segmentID = UUID()
        let originStart = SubtitleSegmentTransientArrowOwnershipPolicy
            .originVisibility(
                baseline: .visible,
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .boundaryTrim,
                activeBoundaryEdge: .start
            )
        #expect(originStart.showsStartArrow)
        #expect(!originStart.showsEndArrow)
        #expect(originStart.startOpacity == 0.50)
        #expect(originStart.endOpacity == 1)

        let originEnd = SubtitleSegmentTransientArrowOwnershipPolicy
            .originVisibility(
                baseline: .visible,
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .boundaryTrim,
                activeBoundaryEdge: .end
            )
        #expect(!originEnd.showsStartArrow)
        #expect(originEnd.showsEndArrow)
        #expect(originEnd.endOpacity == 0.50)
    }

    @Test func wholeMoveOwnsOnlyTheLiveArrowPairAndIdleRestoresCanonicalPair() {
        let segmentID = UUID()
        #expect(
            SubtitleSegmentTransientArrowOwnershipPolicy.retainedVisibility(
                baseline: .visible,
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .segmentMove,
                activeBoundaryEdge: nil
            ) == .hidden
        )
        #expect(
            SubtitleSegmentTransientArrowOwnershipPolicy.liveVisibility(
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .segmentMove,
                activeBoundaryEdge: nil
            ) == .visible
        )
        #expect(
            SubtitleSegmentTransientArrowOwnershipPolicy.retainedVisibility(
                baseline: .visible,
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .none,
                activeBoundaryEdge: nil
            ) == .visible
        )
        #expect(
            SubtitleSegmentTransientArrowOwnershipPolicy.liveVisibility(
                segmentID: segmentID,
                activeSegmentID: segmentID,
                visualKind: .none,
                activeBoundaryEdge: nil
            ) == .hidden
        )
    }

    @Test func wideSegmentShowsArrows() {
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: 200,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
    }

    @Test func overlappingWidthHidesArrows() {
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: 40,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: 0,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
    }

    @Test func exactThresholdShowsAndJustBelowHides() {
        let threshold = SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: threshold,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: threshold - 0.5,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
    }

    @Test func facingEdgesKeepExactlyTheMinimumGapAtThreshold() {
        // Render-geometry parity: the start arrow's trailing edge sits at
        // inset + arrowWidth from the left boundary, the end arrow's leading
        // edge at width - inset - arrowWidth. At the threshold width the
        // clearance between them is exactly the named minimum gap.
        let threshold = SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        let startArrowTrailingEdge = interiorInset + arrowWidth
        let endArrowLeadingEdge = threshold - interiorInset - arrowWidth
        #expect(
            endArrowLeadingEdge - startArrowTrailingEdge
                == SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap
        )
    }

    @Test func zeroGapHidesOnlyOncePixelContactBegins() {
        let contactWidth = (interiorInset + arrowWidth) * 2
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: contactWidth,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                minimumGap: 0
            )
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: contactWidth - 0.5,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                minimumGap: 0
            ) == false
        )
    }

    // MARK: - Neighbour gaps (owner 2026-07-29)

    private var roomySegmentWidth: CGFloat { 400 }

    private func neighbor(
        gap: CGFloat,
        width: CGFloat = 400
    ) -> SubtitleSegmentArrowNeighbor {
        SubtitleSegmentArrowNeighbor(
            gap: gap,
            width: width,
            arrowInteriorInset: interiorInset
        )
    }

    private func visibility(
        leadingGap: CGFloat?,
        trailingGap: CGFloat?,
        segmentWidth: CGFloat = 400
    ) -> SubtitleSegmentArrowSideVisibility {
        SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: segmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset,
            leadingNeighbor: leadingGap.map { neighbor(gap: $0) },
            trailingNeighbor: trailingGap.map { neighbor(gap: $0) }
        )
    }

    @Test func facingClearanceDerivesFromRealArrowRenderGeometry() {
        // Both arrows sit `interiorInset` inside their own boundary, so two
        // touching segments leave exactly the two insets between the glyphs.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.facingArrowClearance(
                neighborGap: 0,
                arrowInteriorInset: interiorInset,
                neighborArrowInteriorInset: interiorInset
            ) == interiorInset * 2
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.minimumFacingArrowClearance(
                arrowInteriorInset: interiorInset,
                neighborArrowInteriorInset: interiorInset
            ) == interiorInset * 2 + SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap
        )
        // Overlapping segments never read as a wider gap.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.facingArrowClearance(
                neighborGap: -20,
                arrowInteriorInset: interiorInset,
                neighborArrowInteriorInset: interiorInset
            ) == interiorInset * 2
        )
    }

    @Test func touchingNeighborHidesTheFacingArrowOnly() {
        // Left neighbour touches, right neighbour is far away.
        let asymmetric = visibility(leadingGap: 0, trailingGap: 240)
        #expect(asymmetric.showsStartArrow == false)
        #expect(asymmetric.showsEndArrow)
        #expect(asymmetric.showsAnyArrow)

        // Mirror case.
        let mirrored = visibility(leadingGap: 240, trailingGap: 0)
        #expect(mirrored.showsStartArrow)
        #expect(mirrored.showsEndArrow == false)
    }

    @Test func neighborGapBoundaryValuesPin() {
        // Butted / touching / just below the seam: facing arrow hidden.
        #expect(visibility(leadingGap: -12, trailingGap: 240).showsStartArrow == false)
        #expect(visibility(leadingGap: 0, trailingGap: 240).showsStartArrow == false)
        #expect(visibility(leadingGap: 3, trailingGap: 240).showsStartArrow == false)
        #expect(visibility(leadingGap: 3.5, trailingGap: 240).showsStartArrow == false)
        // At and above the named seam: facing arrow stays.
        #expect(visibility(leadingGap: 4, trailingGap: 240).showsStartArrow)
        #expect(visibility(leadingGap: 40, trailingGap: 240).showsStartArrow)
        // The threshold is the named constant, not a literal.
        #expect(
            visibility(
                leadingGap: SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap,
                trailingGap: 240
            ).showsStartArrow
        )
    }

    @Test func bothSidesTouchingHideBothArrowsButNotTheSegment() {
        let squeezed = visibility(leadingGap: 0, trailingGap: 0)
        #expect(squeezed.showsStartArrow == false)
        #expect(squeezed.showsEndArrow == false)
        #expect(squeezed.showsAnyArrow == false)
    }

    @Test func unresolvedNeighborKeepsPreviousBehaviour() {
        let isolated = visibility(leadingGap: nil, trailingGap: nil)
        #expect(isolated.showsStartArrow)
        #expect(isolated.showsEndArrow)
        // One resolved side must not decide the other.
        let leadingOnly = visibility(leadingGap: 0, trailingGap: nil)
        #expect(leadingOnly.showsStartArrow == false)
        #expect(leadingOnly.showsEndArrow)
    }

    @Test func neighborTooNarrowForItsOwnArrowsCannotHideMine() {
        let narrowNeighborWidth = SubtitleSegmentArrowVisibilityPolicy
            .minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) - 0.5
        let resolved = SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: roomySegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset,
            leadingNeighbor: neighbor(gap: 0, width: narrowNeighborWidth),
            trailingNeighbor: nil
        )
        // The neighbour renders no facing arrow, so nothing can collide.
        #expect(resolved.showsStartArrow)
    }

    @Test func ownWidthRuleStillOverridesRoomyNeighbours() {
        let tooNarrow = SubtitleSegmentArrowVisibilityPolicy
            .minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) - 0.5
        let resolved = visibility(
            leadingGap: 240,
            trailingGap: 240,
            segmentWidth: tooNarrow
        )
        #expect(resolved.showsStartArrow == false)
        #expect(resolved.showsEndArrow == false)
    }

    @Test func orderedScanResolvesNeighboursInOnePass() {
        let blocks = [
            input(id: idA, startX: 0, endX: 400),
            input(id: idB, startX: 400, endX: 800),
            input(id: idC, startX: 1_000, endX: 1_400)
        ]
        let resolved = SubtitleSegmentArrowVisibilityPolicy.arrowVisibilityByID(
            orderedBlocks: blocks,
            arrowWidth: arrowWidth
        )
        // A: no leading neighbour, touching trailing neighbour.
        #expect(resolved[idA]?.showsStartArrow == true)
        #expect(resolved[idA]?.showsEndArrow == false)
        // B: touching on the left, 200pt of silence on the right.
        #expect(resolved[idB]?.showsStartArrow == false)
        #expect(resolved[idB]?.showsEndArrow == true)
        // C: roomy on the left, no trailing neighbour.
        #expect(resolved[idC]?.showsStartArrow == true)
        #expect(resolved[idC]?.showsEndArrow == true)
    }

    @Test func orderedScanMeasuresThroughGapBlocks() {
        // A gap block between two subtitles carries no arrows itself, and the
        // real neighbours are measured across it.
        let tightGapBlocks = [
            input(id: idA, startX: 0, endX: 400),
            input(id: gapID, startX: 400, endX: 402, isGap: true),
            input(id: idB, startX: 402, endX: 800)
        ]
        let tight = SubtitleSegmentArrowVisibilityPolicy.arrowVisibilityByID(
            orderedBlocks: tightGapBlocks,
            arrowWidth: arrowWidth
        )
        #expect(tight[gapID] == nil)
        #expect(tight[idA]?.showsEndArrow == false)
        #expect(tight[idB]?.showsStartArrow == false)

        let wideGapBlocks = [
            input(id: idA, startX: 0, endX: 400),
            input(id: gapID, startX: 400, endX: 480, isGap: true),
            input(id: idB, startX: 480, endX: 900)
        ]
        let wide = SubtitleSegmentArrowVisibilityPolicy.arrowVisibilityByID(
            orderedBlocks: wideGapBlocks,
            arrowWidth: arrowWidth
        )
        #expect(wide[idA]?.showsEndArrow == true)
        #expect(wide[idB]?.showsStartArrow == true)
    }

    @Test func neighbourTermIsLoadBearing() {
        // Mutation guard: if the neighbour term were dropped and the policy
        // fell back to the own-width rule, every one of these would be true.
        let touching = visibility(leadingGap: 0, trailingGap: 0)
        let selfRuleOnly = SubtitleSegmentArrowVisibilityPolicy.showsArrows(
            segmentWidth: roomySegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        #expect(selfRuleOnly)
        #expect(touching.showsStartArrow != selfRuleOnly)
        #expect(touching.showsEndArrow != selfRuleOnly)
    }

    @Test func retainedLaneKeepsBothTouchingSegmentsInteractive() {
        let touching = [
            input(id: idA, startX: 0, endX: 400),
            input(id: idB, startX: 400, endX: 800)
        ]
        let interaction = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: touching,
                arrowWidth: arrowWidth
            )

        #expect(interaction[idA]?.showsStartArrow == true)
        #expect(interaction[idA]?.showsEndArrow == true)
        #expect(interaction[idB]?.showsStartArrow == true)
        #expect(interaction[idB]?.showsEndArrow == true)
        #expect(interaction[idA]?.placement == .interior)
        #expect(interaction[idB]?.placement == .interior)
    }

    @Test func offsetOnlyPanKeepsEveryInteractiveArrowStateStable() {
        let baselineBlocks = [
            input(id: idA, startX: 0, endX: 400),
            input(id: idB, startX: 400, endX: 430),
            input(id: idC, startX: 560, endX: 980)
        ]
        let baseline = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: baselineBlocks,
                arrowWidth: arrowWidth,
                selectedSegmentID: idB
            )

        for offset: CGFloat in [0, -0.37, -1, -240, 1_600] {
            let shifted = baselineBlocks.map { block in
                SubtitleSegmentArrowNeighborInput(
                    id: block.id,
                    startX: block.startX + offset,
                    endX: block.endX + offset,
                    width: block.width,
                    isGap: block.isGap,
                    arrowInteriorInset: block.arrowInteriorInset
                )
            }
            #expect(
                SubtitleSegmentArrowVisibilityPolicy
                    .interactiveArrowVisibilityByID(
                        orderedBlocks: shifted,
                        arrowWidth: arrowWidth,
                        selectedSegmentID: idB
                    ) == baseline
            )
        }
    }

    @Test func retainedLaneSelectedMicroSegmentKeepsExteriorPair() {
        let micro = input(id: idA, startX: 400, endX: 406)
        let idle = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: [micro],
                arrowWidth: arrowWidth
            )
        let selected = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: [micro],
                arrowWidth: arrowWidth,
                selectedSegmentID: idA
            )

        #expect(idle[idA]?.showsAnyArrow == false)
        #expect(selected[idA]?.showsStartArrow == true)
        #expect(selected[idA]?.showsEndArrow == true)
        #expect(selected[idA]?.placement == .exterior)
    }

    /// SILARW1205: a silence row's arrows were drawn but had no touch target.
    @Test func silenceRowGetsTheSameInteractiveArrowsAsASubtitle() {
        let blocks = [
            input(id: idA, startX: 0, endX: 400),
            input(id: gapID, startX: 400, endX: 700, isGap: true),
            input(id: idB, startX: 700, endX: 1_100)
        ]
        let interaction = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: blocks,
                arrowWidth: arrowWidth
            )
        #expect(interaction[gapID] == interaction[idA])
        #expect(interaction[gapID]?.showsStartArrow == true)
        #expect(interaction[gapID]?.showsEndArrow == true)

        // The lane's gap overlay opens its arrow strips from this result.
        let visibility = interaction[gapID] ?? .hidden
        let rects = TimelineSubtitleSegmentTouchSelectionPolicy.gapArrowPassThroughRects(
            gapRect: CGRect(x: 400, y: 0, width: 300, height: 64),
            arrowTouchWidth: arrowWidth + 16,
            showsStartArrow: visibility.showsStartArrow,
            showsEndArrow: visibility.showsEndArrow
        )
        #expect(rects.count == 2)
    }

    @Test func narrowSilenceRowFollowsTheSubtitleWidthRule() {
        let narrow = input(id: gapID, startX: 400, endX: 406, isGap: true)
        let idle = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: [narrow],
                arrowWidth: arrowWidth
            )
        let selected = SubtitleSegmentArrowVisibilityPolicy
            .interactiveArrowVisibilityByID(
                orderedBlocks: [narrow],
                arrowWidth: arrowWidth,
                selectedSegmentID: gapID
            )
        #expect(idle[gapID]?.showsAnyArrow == false)
        #expect(selected[gapID]?.placement == .exterior)
    }

    @Test func diamondHandlesAreNeverGatedByArrowVisibility() throws {
        // The boundary diamond must survive a per-side arrow hide. The
        // renderer now mirrors the retained-lane contract (see
        // `retainedDiamondsShareTheWholePairZoomGateButNotNeighbourHides`):
        // diamonds keep their own ownership/editing condition plus the
        // segment's whole-pair zoom gate (`showsAnyArrow`), while arrows are
        // the only consumers of the per-side neighbour-aware flags. A shared
        // boundary may therefore hide one facing arrow without ever removing
        // the diamond.
        let source = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(source.contains(
            "&& ownsStartDiamond\n                        && resolvedBoundaryArrowVisibility.showsAnyArrow {"
        ))
        #expect(source.contains(
            "&& ownsEndDiamond\n                        && resolvedBoundaryArrowVisibility.showsAnyArrow {"
        ))
        #expect(source.contains("arrowsVisible: showsStartBoundaryArrowForBlock,"))
        #expect(source.contains("arrowsVisible: showsEndBoundaryArrowForBlock,"))
        // No diamond branch may consult the per-side arrow flags.
        #expect(source.contains("ownsStartDiamond && showsStartBoundaryArrowForBlock") == false)
        #expect(source.contains("ownsEndDiamond && showsEndBoundaryArrowForBlock") == false)
        #expect(source.contains("showsStartDiamond && showsStartBoundaryArrowForBlock") == false)
        #expect(source.contains("showsEndDiamond && showsEndBoundaryArrowForBlock") == false)
    }

    @Test func retainedDiamondsShareTheWholePairZoomGateButNotNeighbourHides() throws {
        let minimumWidth = SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: minimumWidth - 0.1,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                isSelected: false
            ) == nil
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: minimumWidth - 0.1,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                isSelected: true
            ) == .exterior
        )

        let source = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")
        #expect(source.contains("let showsBoundaryHandlesAtCurrentZoom ="))
        #expect(source.contains("showsStartDiamond\n                    && !isGap\n                    && showsBoundaryHandlesAtCurrentZoom"))
        #expect(source.contains("showsEndDiamond\n                    && !isGap\n                    && showsBoundaryHandlesAtCurrentZoom"))
        // Neighbour-specific flags still do not gate diamonds: a shared
        // boundary may hide one facing arrow while keeping the diamond.
        #expect(source.contains("showsStartBoundaryArrowForBlock") == false)
        #expect(source.contains("showsEndBoundaryArrowForBlock") == false)
    }

    @Test func subtitleArrowsRegisterNoScrubExclusionRects() throws {
        // The blocking scrub overlay lives on the waveform/clip lane only, so
        // hiding a subtitle arrow cannot leave a dead touch hole. Pin that the
        // subtitle track still registers no exclusion geometry.
        let trackSource = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(trackSource.contains("ScrubExclusionRect") == false)
        #expect(trackSource.contains("scrubTouchExclusionRects") == false)
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(waveformSource.contains("nleClipInteractionScrubExclusionRects("))
        #expect(waveformSource.contains("SubtitleBoundaryArrowHandleView") == false)
    }

    private var idA: UUID { UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")! }
    private var idB: UUID { UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")! }
    private var idC: UUID { UUID(uuidString: "00000000-0000-0000-0000-0000000000C3")! }
    private var gapID: UUID { UUID(uuidString: "00000000-0000-0000-0000-0000000000D4")! }

    private func input(
        id: UUID,
        startX: CGFloat,
        endX: CGFloat,
        isGap: Bool = false,
        inset: CGFloat? = nil
    ) -> SubtitleSegmentArrowNeighborInput {
        SubtitleSegmentArrowNeighborInput(
            id: id,
            startX: startX,
            endX: endX,
            width: max(2, endX - startX),
            isGap: isGap,
            arrowInteriorInset: inset ?? interiorInset
        )
    }

    private func sourceText(_ path: String) throws -> String {
        try EditorSourceContractReader.read(path)
    }

    @Test func verticalStackingDoesNotChangeTheHorizontalOverlapThreshold() {
        // Stacking separates the two controls vertically; it does not consume
        // the horizontal 4pt seam used by the visibility policy. At the exact
        // overlap threshold the arrows therefore remain visible even when the
        // independent narrow-layout rule applies its vertical offset.
        let overlapThreshold = SubtitleSegmentArrowVisibilityPolicy
            .minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        let layout = SubtitleBoundaryArrowLayoutPolicy.resolve(
            width: overlapThreshold,
            arrowWidth: arrowWidth
        )

        #expect(layout.stackOffset == BoundaryHandleInteractionTuning.arrowStackOffset)
        #expect(layout.stackShift == BoundaryHandleInteractionTuning.arrowStackShiftX)
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: overlapThreshold,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
    }

    // MARK: - Exterior placement and selection priority (owner 2026-07-29)

    /// Pixel width of the reported 0.1s cue at a normal editing zoom: far
    /// below the interior threshold, so its interior pair can never fit.
    private var microSegmentWidth: CGFloat { 6 }

    /// The inset the renderer actually resolves for that width. A micro block
    /// has no room for the 6pt interior inset, so the exterior glyph starts
    /// exactly at the boundary.
    private var microSegmentInset: CGFloat {
        SubtitleBoundaryArrowLayoutPolicy.resolve(
            width: microSegmentWidth,
            arrowWidth: arrowWidth
        ).inset
    }

    @Test func selectedMicroSegmentPlacesBothArrowsOutsideTheBlock() {
        #expect(microSegmentInset == 0)
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: microSegmentWidth,
                arrowWidth: arrowWidth,
                arrowInteriorInset: microSegmentInset
            ) == false
        )
        let placement = SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
            segmentWidth: microSegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: microSegmentInset,
            isSelected: true
        )
        #expect(placement == .exterior)

        let resolved = SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: microSegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: microSegmentInset,
            leadingNeighbor: neighbor(gap: 0),
            trailingNeighbor: neighbor(gap: 0),
            isSelected: true
        )
        #expect(resolved.showsStartArrow)
        #expect(resolved.showsEndArrow)
        #expect(resolved.placement == .exterior)
        #expect(resolved.usesExteriorPlacement)
    }

    @Test func unselectedMicroSegmentStillRendersNoArrows() {
        // Owner rule 4: density protection. Only selection restores the
        // affordance; the diamond/tap entry points are unchanged.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: microSegmentWidth,
                arrowWidth: arrowWidth,
                arrowInteriorInset: microSegmentInset,
                isSelected: false
            ) == nil
        )
        let resolved = SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: microSegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: microSegmentInset,
            leadingNeighbor: nil,
            trailingNeighbor: nil,
            isSelected: false
        )
        #expect(resolved.showsAnyArrow == false)
    }

    @Test func selectedRoomySegmentKeepsInteriorPlacement() {
        // Selection never moves a pair that already fits.
        let resolved = SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: roomySegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset,
            leadingNeighbor: neighbor(gap: 0),
            trailingNeighbor: neighbor(gap: 0),
            isSelected: true
        )
        #expect(resolved.placement == .interior)
        // …and it is still exempt from the neighbour hide rule.
        #expect(resolved.showsStartArrow)
        #expect(resolved.showsEndArrow)
    }

    @Test func exteriorPlacementMirrorsTheInteriorRenderOffset() {
        let interiorOffset = SubtitleSegmentArrowVisibilityPolicy.arrowCenterOffsetFromBoundary(
            placement: .interior,
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        let exteriorOffset = SubtitleSegmentArrowVisibilityPolicy.arrowCenterOffsetFromBoundary(
            placement: .exterior,
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        // Same render geometry the interior arrow uses, mirrored: no new
        // constant, and the glyph still touches its own boundary.
        #expect(interiorOffset == interiorInset + arrowWidth / 2)
        #expect(exteriorOffset == -interiorOffset)
        // A micro block resolves inset 0, so the exterior glyph spans exactly
        // the 24pt outside its boundary.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.arrowCenterOffsetFromBoundary(
                placement: .exterior,
                arrowWidth: arrowWidth,
                arrowInteriorInset: microSegmentInset
            ) == -(arrowWidth / 2)
        )
        // Only the exterior placement eats neighbour gap.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.exteriorArrowGapReach(
                placement: .interior,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == 0
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.exteriorArrowGapReach(
                placement: .exterior,
                arrowWidth: arrowWidth,
                arrowInteriorInset: microSegmentInset
            ) == arrowWidth
        )
    }

    @Test func facingSeamReducesToTheBareGapForTwoInteriorArrows() {
        // The generalized seam must reproduce the shipped interior rule
        // exactly: interior chrome is not readable seam, so only the real
        // neighbour gap counts.
        for gap in [CGFloat(-8), 0, 3.5, 4, 40] {
            #expect(
                SubtitleSegmentArrowVisibilityPolicy.facingArrowSeam(
                    neighborGap: gap,
                    placement: .interior,
                    arrowInteriorInset: interiorInset,
                    neighborPlacement: .interior,
                    neighborArrowInteriorInset: interiorInset,
                    arrowWidth: arrowWidth
                ) == max(0, gap)
            )
        }
    }

    @Test func selectedNeighborExteriorArrowHidesTheFacingArrowItOverlaps() {
        // The selected micro neighbour's exterior glyph reaches `arrowWidth`
        // into the gap (inset 0 at that width), so the facing arrow needs the
        // named seam on top of it.
        let selectedMicroNeighbor = { (gap: CGFloat) in
            SubtitleSegmentArrowNeighbor(
                gap: gap,
                width: self.microSegmentWidth,
                arrowInteriorInset: self.microSegmentInset,
                isSelected: true
            )
        }
        let collisionFreeGap = arrowWidth
            + SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrowFacingNeighbor(
                selectedMicroNeighbor(0),
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrowFacingNeighbor(
                selectedMicroNeighbor(collisionFreeGap - 0.5),
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrowFacingNeighbor(
                selectedMicroNeighbor(collisionFreeGap),
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
        // Unselected, the same micro neighbour renders nothing at all, so it
        // can never hide anything.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrowFacingNeighbor(
                SubtitleSegmentArrowNeighbor(
                    gap: 0,
                    width: microSegmentWidth,
                    arrowInteriorInset: microSegmentInset
                ),
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
    }

    @Test func orderedScanGivesTheSelectedMicroSegmentPriorityOverBothNeighbours() {
        let blocks = [
            input(id: idA, startX: 0, endX: 400),
            input(id: idB, startX: 400, endX: 400 + microSegmentWidth, inset: microSegmentInset),
            input(id: idC, startX: 400 + microSegmentWidth, endX: 900)
        ]
        let unselected = SubtitleSegmentArrowVisibilityPolicy.arrowVisibilityByID(
            orderedBlocks: blocks,
            arrowWidth: arrowWidth
        )
        // Baseline: the micro cue has no arrows and both neighbours keep their
        // own facing arrow hidden only by the touching rule.
        #expect(unselected[idB]?.showsAnyArrow == false)

        let selected = SubtitleSegmentArrowVisibilityPolicy.arrowVisibilityByID(
            orderedBlocks: blocks,
            arrowWidth: arrowWidth,
            selectedSegmentID: idB
        )
        #expect(selected[idB]?.showsStartArrow == true)
        #expect(selected[idB]?.showsEndArrow == true)
        #expect(selected[idB]?.placement == .exterior)
        // Selection priority: the touching neighbours yield their facing arrow
        // to the selected segment's exterior glyph, never the other way round.
        #expect(selected[idA]?.showsEndArrow == false)
        #expect(selected[idA]?.showsStartArrow == true)
        #expect(selected[idC]?.showsStartArrow == false)
        #expect(selected[idC]?.showsEndArrow == true)
    }

    @Test func selectionPriorityTermIsLoadBearing() {
        // Mutation guard: drop the selection term and this micro cue falls
        // back to "no arrows", which is exactly the reported bug.
        let withoutSelection = SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: microSegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: microSegmentInset,
            leadingNeighbor: neighbor(gap: 0),
            trailingNeighbor: neighbor(gap: 0),
            isSelected: false
        )
        let withSelection = SubtitleSegmentArrowVisibilityPolicy.arrowVisibility(
            segmentWidth: microSegmentWidth,
            arrowWidth: arrowWidth,
            arrowInteriorInset: microSegmentInset,
            leadingNeighbor: neighbor(gap: 0),
            trailingNeighbor: neighbor(gap: 0),
            isSelected: true
        )
        #expect(withoutSelection.showsAnyArrow == false)
        #expect(withSelection.showsStartArrow != withoutSelection.showsStartArrow)
        #expect(withSelection.showsEndArrow != withoutSelection.showsEndArrow)
        #expect(withSelection.placement != withoutSelection.placement)
        // And the neighbour rule must react to the same term.
        let neighborFacingSelected = SubtitleSegmentArrowVisibilityPolicy.showsArrowFacingNeighbor(
            SubtitleSegmentArrowNeighbor(
                gap: 40,
                width: microSegmentWidth,
                arrowInteriorInset: microSegmentInset,
                isSelected: true
            ),
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        let neighborFacingUnselected = SubtitleSegmentArrowVisibilityPolicy.showsArrowFacingNeighbor(
            SubtitleSegmentArrowNeighbor(
                gap: 40,
                width: microSegmentWidth,
                arrowInteriorInset: microSegmentInset,
                isSelected: true
            ),
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset,
            minimumGap: 40
        )
        // Same selected neighbour, one seam requirement apart: the exterior
        // reach is what the rule measures.
        #expect(neighborFacingSelected)
        #expect(neighborFacingUnselected == false)
    }

    @Test func rendererMountsExteriorArrowsOnTheSameBoundaryDragRoute() throws {
        // The exterior arrow must be the same handle on the same drag route:
        // mirrored geometry only, no second gesture path, diamonds untouched.
        let trackSource = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(trackSource.contains("let usesExteriorBoundaryArrows = liveBlockRange.map"))
        #expect(trackSource.contains("renderedBlockEndX - renderedBlockStartX"))
        #expect(trackSource.contains("isSelected: true"))
        #expect(trackSource.contains("isExteriorPlacement: usesExteriorBoundaryArrows,"))
        #expect(trackSource.contains("gestureManager.livePresentationMovingSegmentID"))
        #expect(trackSource.contains("selectedSegmentID: renderedSelectedSubtitleID"))
        #expect(trackSource.contains("? startSnapBoundaryX + exteriorArrowCenterOffset"))
        #expect(trackSource.contains("? endSnapBoundaryX - exteriorArrowCenterOffset"))

        let handleSource = try sourceText("Taption/UI/Release/TimelineDiamondHandleView.swift")
        #expect(handleSource.contains("var isExteriorPlacement: Bool = false"))
        #expect(handleSource.contains("let placementSign: CGFloat = isExteriorPlacement ? -1 : 1"))
        #expect(handleSource.contains("SubtitleBoundaryArrowShape(edge: glyphEdge)"))
        // Same touch tuning, same drag callbacks.
        #expect(handleSource.contains("SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth"))
        #expect(handleSource.contains("onBeginDrag(.singleEdge)"))
        #expect(!handleSource.contains(".singleEdgeMove"))
    }

    @Test func liveTrimReevaluatesPlacementAndWholeMoveKeepsFallbackChrome() throws {
        let threshold = SubtitleSegmentArrowVisibilityPolicy
            .minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: threshold,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                isSelected: true
            ) == .interior
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: threshold - 1,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                isSelected: true
            ) == .exterior
        )

        let trackSource = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(
            trackSource.contains(
                "let swiftUIOwnsWholeMoveFallbackChrome =\n                        !retainedVectorGeometryIsReady"
            )
        )
        #expect(
            trackSource.components(
                separatedBy: "|| swiftUIOwnsWholeMoveFallbackChrome"
            ).count >= 5
        )
    }

    @Test func editingArrowSelectsItsSegmentBeforeTheFirstPreviewUpdate() throws {
        // Edit-mode arrows begin the drag first so the active text responder is
        // retained, but they must still select an unhighlighted segment in the
        // same input callback before boundary trim receives its first preview
        // sample. Boundary arrows never promote into whole-segment movement.
        let source = try sourceText("Taption/UI/Release/TimelineDiamondHandleView.swift")
        let dragStart = try #require(source.range(of: "private var dragGesture: some Gesture"))
        let dragEnd = try #require(
            source[dragStart.upperBound...].range(
                of: "private func dragSampleContinuity"
            )
        )
        let body = String(source[dragStart.lowerBound..<dragEnd.lowerBound])
        let begin = try #require(
            body.range(
                of: "onBeginDrag(.singleEdge)"
            )
        )
        let deferredSelection = try #require(
            body.range(
                of: "if skipsTouchSelectForKeyboardPreservation && !didSelectByTouch"
            )
        )
        let preview = try #require(body.range(of: "onDragChanged(targetFrame, behavior)"))

        #expect(begin.lowerBound < deferredSelection.lowerBound)
        #expect(deferredSelection.lowerBound < preview.lowerBound)
        #expect(!body.contains("DispatchWorkItem"))
        #expect(!body.contains("singleEdgeMove"))
    }

    @Test func idleDiamondSelectsItsSegmentBeforeTheFirstPreviewUpdate() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        let diamondStart = try #require(
            source.range(of: "struct DiamondHandleView: View")
        )
        let gestureStart = try #require(
            source[diamondStart.lowerBound...].range(
                of: "private var dragGesture: some Gesture"
            )
        )
        let gestureEnd = try #require(
            source[gestureStart.upperBound...].range(
                of: "private func dragSampleContinuity"
            )
        )
        let body = String(
            source[gestureStart.lowerBound..<gestureEnd.lowerBound]
        )
        let begin = try #require(body.range(of: "onBeginDrag()"))
        let select = try #require(body.range(of: "onSelectSegment()"))
        let preview = try #require(body.range(of: "onDragChanged(targetFrame)"))

        #expect(begin.lowerBound < select.lowerBound)
        #expect(select.lowerBound < preview.lowerBound)
    }

    // MARK: - Micro-segment boundary drag (owner 2026-07-29, rule 5)

    /// The reported cue, rebuilt on the frame grid: 0.1s is exactly the
    /// comfort minimum, so the old clamp collapsed one drag direction to the
    /// original frame.
    private func microCueRows() -> (previous: SubtitleSegment, current: SubtitleSegment, next: SubtitleSegment) {
        (
            SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous"),
            SubtitleSegment(index: 2, start: 2.0, end: 2.1, text: "Micro"),
            SubtitleSegment(index: 3, start: 2.1, end: 4.0, text: "Next")
        )
    }

    @Test func microCueIsExactlyTheComfortMinimum() {
        let rows = microCueRows()
        let range = FrameClockSync.segmentFrameRange(for: rows.current, fps: 30)
        #expect(range.lowerBound == 60)
        #expect(range.upperBound == 63)
        #expect(range.count - 1 == max(1, FrameClockSync.frame(for: 0.1, fps: 30, mode: .ceil)))
    }

    @Test func microCueStartBoundaryDragShrinksInsteadOfFreezing() {
        let rows = microCueRows()
        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .start,
            targetFrame: 62,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge
        )
        #expect(adjustment.didAdjust)
        #expect(adjustment.ranges[rows.current.id]?.startFrame == 62)
        #expect(adjustment.ranges[rows.current.id]?.endFrame == 63)
        // One frame is the floor, never zero or negative.
        #expect(adjustment.ranges[rows.previous.id]?.endFrame == 60)
        let overshoot = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .start,
            targetFrame: 200,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge
        )
        #expect(overshoot.ranges[rows.current.id]?.startFrame == 62)
        #expect(overshoot.ranges[rows.current.id]?.endFrame == 63)
    }

    @Test func microCueEndBoundaryDragShrinksInsteadOfFreezing() {
        let rows = microCueRows()
        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .end,
            targetFrame: 61,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge
        )
        #expect(adjustment.didAdjust)
        #expect(adjustment.ranges[rows.current.id]?.startFrame == 60)
        #expect(adjustment.ranges[rows.current.id]?.endFrame == 61)
        #expect(adjustment.ranges[rows.next.id]?.startFrame == 63)
    }

    @Test func microCueGrowingDragStillWorksInBothDirections() {
        let rows = microCueRows()
        let grownStart = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .start,
            targetFrame: 45,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge
        )
        #expect(grownStart.ranges[rows.current.id]?.startFrame == 45)
        #expect(grownStart.ranges[rows.previous.id]?.endFrame == 45)

        let grownEnd = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .end,
            targetFrame: 80,
            fps: 30,
            totalFrames: 120,
            behavior: .singleEdge
        )
        #expect(grownEnd.ranges[rows.current.id]?.endFrame == 80)
        #expect(grownEnd.ranges[rows.next.id]?.startFrame == 80)
    }

    @Test func microCuePairedBoundaryDragIsNotFrozenEither() {
        // The diamond route (paired boundary) had the same clamp.
        let rows = microCueRows()
        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .start,
            targetFrame: 62,
            fps: 30,
            totalFrames: 120,
            behavior: .pairedBoundary
        )
        #expect(adjustment.didAdjust)
        #expect(adjustment.ranges[rows.current.id]?.startFrame == 62)
        #expect(adjustment.ranges[rows.current.id]?.endFrame == 63)
        #expect(adjustment.ranges[rows.previous.id]?.endFrame == 62)
    }

    @Test func sixFrameCueAtSixtyFPSAlsoMoves() {
        // 0.1s is six frames at 60fps — the owner's other supported grid.
        let rows = microCueRows()
        let range = FrameClockSync.segmentFrameRange(for: rows.current, fps: 60)
        #expect(range.lowerBound == 120)
        #expect(range.upperBound == 126)
        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [rows.previous, rows.current, rows.next],
            segmentID: rows.current.id,
            edge: .start,
            targetFrame: 125,
            fps: 60,
            totalFrames: 240,
            behavior: .singleEdge
        )
        #expect(adjustment.didAdjust)
        #expect(adjustment.ranges[rows.current.id]?.startFrame == 125)
        #expect(adjustment.ranges[rows.current.id]?.endFrame == 126)
    }

    @Test func normalCueStillStopsAtTheComfortMinimum() {
        // Fail-closed: nothing above 0.1s may pass through it in one drag.
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 4.0, text: "Normal")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 6.0, text: "Next")
        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: [previous, current, next],
            segmentID: current.id,
            edge: .start,
            targetFrame: 119,
            fps: 30,
            totalFrames: 180,
            behavior: .singleEdge
        )
        #expect(adjustment.ranges[current.id]?.startFrame == 117)
        #expect(adjustment.ranges[current.id]?.endFrame == 120)
    }

    @Test func draggedSegmentMinimumFramesFloorTable() {
        // Above the comfort minimum: unchanged clamp (no behaviour change for
        // normal cues). At or below it: the hard one-frame floor.
        #expect(
            SubtitleBoundaryAdjustment.draggedSegmentMinimumFrames(
                currentDurationFrames: 100,
                comfortMinimumFrames: 3
            ) == 3
        )
        #expect(
            SubtitleBoundaryAdjustment.draggedSegmentMinimumFrames(
                currentDurationFrames: 4,
                comfortMinimumFrames: 3
            ) == 3
        )
        #expect(
            SubtitleBoundaryAdjustment.draggedSegmentMinimumFrames(
                currentDurationFrames: 3,
                comfortMinimumFrames: 3
            ) == 1
        )
        #expect(
            SubtitleBoundaryAdjustment.draggedSegmentMinimumFrames(
                currentDurationFrames: 6,
                comfortMinimumFrames: 6
            ) == 1
        )
        #expect(
            SubtitleBoundaryAdjustment.draggedSegmentMinimumFrames(
                currentDurationFrames: 1,
                comfortMinimumFrames: 3
            ) == 1
        )
        #expect(
            SubtitleBoundaryAdjustment.draggedSegmentMinimumFrames(
                currentDurationFrames: 5,
                comfortMinimumFrames: 0
            ) == 1
        )
    }
}
