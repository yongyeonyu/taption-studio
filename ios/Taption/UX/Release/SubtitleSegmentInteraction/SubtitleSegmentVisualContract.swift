import CoreGraphics
import Foundation

/// Single source of truth for subtitle-segment interaction chrome.
///
/// Do not duplicate these values in SwiftUI or retained-layer owners. The
/// architecture tests intentionally fail when the UX constants escape this
/// folder because drift between the two surfaces caused the 2026-08-01
/// diamond/preview regressions.
nonisolated enum SubtitleSegmentVisualContract {
    static let sourceGhostOpacity: Float = 0.30
    static let sourceGhostStrokeOpacity: CGFloat = 0.92
    static let dimmedSegmentOpacity: Float = 0.30
    static let sharpSegmentOpacity: Float = 1
    /// Owner directive 2026-08-05 ("다이아몬드 버튼 디밍하지 말고"): a visible
    /// boundary diamond is never dimmed.
    ///
    /// The selected diamond used to render at `0.70` in both lanes, which is
    /// the state a drag is always in — the handle the finger is on was the one
    /// faded. Selected and idle diamonds stay distinguishable without it: they
    /// already differ by fill colour (`diamondSelected` vs `diamondIdle`),
    /// outline width (`1.8` vs `1.2`) and the selected/merge shadow below.
    /// There is no disabled diamond state; an unavailable boundary handle is
    /// not mounted at all.
    static let selectedDiamondOpacity: Float = 1
    static let selectedDiamondShadowOpacity: Double = 0.28
    static let mergeDiamondShadowOpacity: Double = 0.76
    static let segmentMoveShadowOpacity: Float = 0.58
    static let diamondGuideOpacity: CGFloat = 0.34
    static let normalSegmentZ: CGFloat = 0
    static let sourceGhostZ: CGFloat = 10
    static let selectedSegmentZ: CGFloat = 20
    static let movingSegmentZ: CGFloat = 40
    static let overwriteBoundaryZ: CGFloat = 50
    static let inactiveHandleZ: CGFloat = 55
    static let activeHandleZ: CGFloat = 60

    /// Owner directive 2026-08-04 ("다이아몬드는 항상 앞"): boundary diamonds are
    /// ALWAYS in front of every segment body, including the lifted body of a
    /// live whole-segment move.
    ///
    /// A move participant's own diamond chrome is lifted to `activeHandleZ` so
    /// it clears not only its `movingSegmentZ` body but the overwrite-boundary
    /// preview drawn over the same span; every other node keeps
    /// `inactiveHandleZ`, which already sits above every body band. Bodies must
    /// never be assigned a z at or above `inactiveHandleZ`.
    static func diamondChromeZ(isLiveMoveParticipant: Bool) -> CGFloat {
        isLiveMoveParticipant ? activeHandleZ : inactiveHandleZ
    }

    /// Owner directive 2026-08-05 ("드래그할 때 하이라이트 테두리보다 앞에 나오게"):
    /// which surface paints a segment's diamond pixels.
    ///
    /// `diamondChromeZ` above only orders nodes INSIDE the retained vector
    /// scene, and that scene is hosted BELOW the whole SwiftUI subtitle page.
    /// So every stroke the page draws for a segment — the dashed
    /// boundary-drag border, the overlap border, the merge-preview border, the
    /// edit-session selection border — lands on top of the retained diamonds,
    /// and no z inside either surface can undo it. Whenever the page owns a
    /// stroke it must therefore also own that segment's diamond pixels: its
    /// handle mounts already sit at `inactiveHandleZ`/`activeHandleZ`, above
    /// every stroke the page draws.
    ///
    /// The inverse obligation is what build 39 exposed: a page surface that
    /// strokes a body OUTSIDE this decision breaks the contract silently. The
    /// localized playback/scrub highlight layer
    /// (`SubtitleFrameTrackLocalizedHighlightHostView`) gated only its FILL on
    /// lane ownership and always painted its stroke, so a selected segment with
    /// a live playhead transaction had its emphasized border drawn by the page
    /// while the retained lane still owned the diamonds — the owner's
    /// pale/hollow diamonds crossed by the yellow border. Every page stroke of
    /// a segment body must therefore route through
    /// `SubtitleLaneBasePresentationOwnerPolicy.swiftUIPageDrawsSegmentOutline`,
    /// which is the same predicate this decision consumes.
    static func swiftUIPageOwnsDiamondPixels(
        swiftUIPageBuildsBaseArtwork: Bool,
        ownsInlineEditingOverlay: Bool,
        swiftUIPageDrawsSegmentOutline: Bool
    ) -> Bool {
        swiftUIPageBuildsBaseArtwork
            || ownsInlineEditingOverlay
            || swiftUIPageDrawsSegmentOutline
    }

    /// Highest z any segment BODY may occupy. Kept next to the diamond band so
    /// a future body layer cannot silently cross it.
    static let maximumSegmentBodyZ: CGFloat = movingSegmentZ
    /// Segment body-outline stroke width, in points.
    ///
    /// Four owners stroke the same subtitle-segment body: the retained vector
    /// node (`TimelineTrackHostView`), the SwiftUI chrome overlay
    /// (`SegmentTimelineChromeStyleResolver`), the localized playback
    /// highlight layer (`SubtitleFrameTrackView`) and the interactive block's
    /// canvas chrome. They each carried their own `2 : 1` literal, so nothing
    /// stopped one path from drifting away from the others.
    ///
    /// The stroke is always drawn INSIDE the block, centred at
    /// `outlineStrokeInset(lineWidth:)` from the edge. A fixed half-point inset
    /// is only correct for the 1 pt width: applied to the 2 pt emphasized
    /// width it puts half a point outside the block and leaves 1.5 pt on it,
    /// so the same segment state reads as a different thickness depending on
    /// which owner painted it.
    static let segmentOutlineWidth: CGFloat = 1
    static let emphasizedSegmentOutlineWidth: CGFloat = 2
    static let alertSegmentOutlineWidth: CGFloat = 2.3

    static func segmentOutlineWidth(isEmphasized: Bool) -> CGFloat {
        isEmphasized ? emphasizedSegmentOutlineWidth : segmentOutlineWidth
    }

    /// Distance from the block edge to the stroke centre line, so the whole
    /// stroke lands inside the block for every owner and every display scale.
    static func outlineStrokeInset(lineWidth: CGFloat) -> CGFloat {
        max(0, lineWidth) / 2
    }

    // MARK: - Boundary handles (SEGPRO1205, owner 2026-12-05 "시안 B")

    /// A boundary handle is painted only on the highlighted segment, the way
    /// touch editors show trim handles on the selected clip. This decides
    /// paint only: handle visibility, placement and hit targets stay owned by
    /// `SubtitleSegmentArrowVisibilityPolicy`, so an idle segment's edge is
    /// still trimmable and still starts Reorder after the 0.4 s hold.
    static func paintsBoundaryHandle(
        isHighlighted: Bool,
        isLiveMove: Bool
    ) -> Bool {
        isHighlighted || isLiveMove
    }

    /// End-cap geometry inside the fixed `SubtitleBoundaryArrowMetrics` box.
    static let boundaryHandleBarWidthRatio: CGFloat = 0.5
    static let boundaryHandleChevronReachRatio: CGFloat = 0.42
    static let boundaryHandleCornerRadius: CGFloat = 3
    static let boundaryHandleStrokeWidth: CGFloat = 1.5

    /// End-cap handle path: a rounded bar on one side of `rect` with a
    /// chevron that points away from the segment (`.start` points left).
    /// The chevron is an open sub-path, so its implicit fill disappears into
    /// the bar's own fill and only its two strokes read.
    ///
    /// `hugsMinX` picks the side of `rect` the bar sits on, so the bar can
    /// touch its boundary for interior, exterior and boundary-centred boxes.
    static func boundaryHandlePath(
        edge: SubtitleBoundaryEdge,
        hugsMinX: Bool,
        in rect: CGRect
    ) -> CGPath {
        let box = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: max(1, rect.width),
            height: max(1, rect.height)
        )
        let barWidth = box.width * boundaryHandleBarWidthRatio
        let bar = CGRect(
            x: hugsMinX ? box.minX : box.maxX - barWidth,
            y: box.minY,
            width: barWidth,
            height: box.height
        )
        let path = CGMutablePath()
        let radius = min(boundaryHandleCornerRadius, barWidth / 2)
        path.addRoundedRect(in: bar, cornerWidth: radius, cornerHeight: radius)
        let reach = barWidth * boundaryHandleChevronReachRatio
        let direction: CGFloat = edge == .start ? -1 : 1
        let tipX = bar.midX + direction * reach / 2
        let tailX = bar.midX - direction * reach / 2
        path.move(to: CGPoint(x: tailX, y: bar.midY - reach))
        path.addLine(to: CGPoint(x: tipX, y: bar.midY))
        path.addLine(to: CGPoint(x: tailX, y: bar.midY + reach))
        return path
    }

    /// A handle box centred on its boundary (live trim, origin echo) keeps
    /// the bar on the segment side of that boundary.
    static func boundaryCentredHandlePath(
        edge: SubtitleBoundaryEdge,
        in rect: CGRect
    ) -> CGPath {
        boundaryHandlePath(edge: edge, hugsMinX: edge == .end, in: rect)
    }

    // MARK: - Speaker colour (SEGPRO1205)

    /// Width of the leading speaker stripe on an idle subtitle segment.
    static let speakerStripeWidth: CGFloat = 3
    /// Narrower segments keep their pixels for the body; the stripe would be
    /// most of the block.
    static let speakerStripeMinimumSegmentWidth: CGFloat = 14

    /// The stripe marks who speaks on idle segments only. A highlighted or
    /// moving segment already carries its own state colour on that edge.
    static func showsSpeakerStripe(
        hasSpeakerColor: Bool,
        isGap: Bool,
        isHighlighted: Bool,
        isLiveMove: Bool,
        usesDenseLine: Bool,
        segmentWidth: CGFloat
    ) -> Bool {
        hasSpeakerColor
            && !isGap
            && !isHighlighted
            && !isLiveMove
            && !usesDenseLine
            && segmentWidth >= speakerStripeMinimumSegmentWidth
    }

    /// `#RRGGBB` (the stored speaker colour format) to a display colour.
    static func speakerColor(hex: String?) -> CGColor? {
        guard var raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        if raw.hasPrefix("#") { raw.removeFirst() }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else {
            return nil
        }
        return CGColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    /// SEGPRO1205: an idle silence outline is dashed. The pattern is shorter
    /// than the boundary-adjusted alert dash so the two never read alike.
    static let silenceOutlineDashPattern: [CGFloat] = [2, 2]
    static let silenceOutlineLayerDashPattern: [NSNumber] =
        silenceOutlineDashPattern.map { NSNumber(value: Double($0)) }

    static func usesSilenceDashedOutline(
        isGap: Bool,
        isHighlighted: Bool,
        isLiveMove: Bool
    ) -> Bool {
        isGap && !isHighlighted && !isLiveMove
    }

    static let boundaryDashPattern: [CGFloat] = [4, 3]
    static let diamondGuideDashPattern: [CGFloat] = [2, 4]
    static let boundaryLayerDashPattern: [NSNumber] = boundaryDashPattern.map {
        NSNumber(value: Double($0))
    }
    static let diamondGuideLayerDashPattern: [NSNumber] =
        diamondGuideDashPattern.map {
            NSNumber(value: Double($0))
        }

    /// Diamond glyph geometry shared by both lanes.
    ///
    /// The retained lane strokes ONE `CAShapeLayer` per diamond whose path is
    /// the rhombus plus the centred mark, so the mark inherits the outline
    /// width. The SwiftUI glyph draws the same mark as a rectangle and used to
    /// hard-code `8 x 1 @ 0.82` against the retained `1.8/1.2 @ 0.94`, which is
    /// how the identical handle read thinner in one lane and heavier in the
    /// other. Both lanes now derive the outline width, mark size and outline
    /// alpha from here.
    static let diamondOutlineOpacity: CGFloat = 0.94
    static let diamondMarkWidth: CGFloat = 8
    static let highlightedDiamondOutlineWidth: CGFloat = 1.8
    static let diamondOutlineWidth: CGFloat = 1.2

    static func diamondOutlineWidth(isHighlighted: Bool) -> CGFloat {
        isHighlighted ? highlightedDiamondOutlineWidth : diamondOutlineWidth
    }

    static func diamondPath(center: CGPoint, size: CGFloat) -> CGPath {
        let half = max(1, size) / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y - half))
        path.addLine(to: CGPoint(x: center.x + half, y: center.y))
        path.addLine(to: CGPoint(x: center.x, y: center.y + half))
        path.addLine(to: CGPoint(x: center.x - half, y: center.y))
        path.closeSubpath()
        let markHalfWidth = diamondMarkWidth / 2
        path.move(to: CGPoint(x: center.x - markHalfWidth, y: center.y))
        path.addLine(to: CGPoint(x: center.x + markHalfWidth, y: center.y))
        return path
    }
}

/// One whole-subtitle move keeps every changed subtitle on the live geometry
/// path, but only the subtitle under the finger receives move-mode chrome.
/// Crossed subtitles still replace their stale canonical geometry so they can
/// move synchronously, while retaining their normal fill, text and outline.
nonisolated enum SubtitleWholeSegmentMoveVisualPolicy {
    static func replacementSegmentIDs(
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        previewSegmentIDs: Set<UUID>,
        sharpSegmentIDs: Set<UUID>,
        dimmedSegmentIDs: Set<UUID>,
        affectedSegmentIDs: Set<UUID> = []
    ) -> Set<UUID> {
        guard visualKind.isWholeSegmentMove else { return [] }
        return previewSegmentIDs
            .union(sharpSegmentIDs)
            .union(dimmedSegmentIDs)
            .union(affectedSegmentIDs)
    }

    /// A reorder's visible replacement set must outlive an individual preview
    /// sample. A later cursor position can return an earlier crossed segment
    /// to its canonical geometry, but its canonical artwork must not reappear
    /// mid-drag beneath the still-live reorder presentation.
    static func accumulatedReplacementSegmentIDs(
        previousSegmentIDs: Set<UUID>,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        previewSegmentIDs: Set<UUID>,
        sharpSegmentIDs: Set<UUID>,
        dimmedSegmentIDs: Set<UUID>,
        affectedSegmentIDs: Set<UUID> = []
    ) -> Set<UUID> {
        guard visualKind.isWholeSegmentMove else { return [] }
        return previousSegmentIDs.union(
            replacementSegmentIDs(
                visualKind: visualKind,
                previewSegmentIDs: previewSegmentIDs,
                sharpSegmentIDs: sharpSegmentIDs,
                dimmedSegmentIDs: dimmedSegmentIDs,
                affectedSegmentIDs: affectedSegmentIDs
            )
        )
    }

    static func usesDirectMovingStyle(
        segmentID: UUID,
        selectedSegmentID: UUID?,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        replacementSegmentIDs: Set<UUID>
    ) -> Bool {
        visualKind.isWholeSegmentMove
            && selectedSegmentID == segmentID
            && replacementSegmentIDs.contains(segmentID)
    }
}

/// Exactly one subtitle owns the pixels and hit chrome at an attached seam.
/// Selection wins ownership; otherwise the earlier subtitle owns the seam.
nonisolated enum SubtitleSharedSeamOwnershipPolicy {
    static func ownsStartSeam(
        segmentID: UUID,
        previousSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        SubtitleSegmentInteractionEngineAdapter.ownsStartSeam(
            segmentID: segmentID,
            previousSegmentID: previousSegmentID,
            selectedSegmentID: selectedSegmentID
        )
    }

    static func ownsEndSeam(
        segmentID: UUID,
        nextSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        SubtitleSegmentInteractionEngineAdapter.ownsEndSeam(
            segmentID: segmentID,
            nextSegmentID: nextSegmentID,
            selectedSegmentID: selectedSegmentID
        )
    }
}
