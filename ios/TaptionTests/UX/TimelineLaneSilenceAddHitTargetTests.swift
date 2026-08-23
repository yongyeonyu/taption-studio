import Foundation
import Testing
import UIKit
@testable import Taption

/// Owner 2026-08-04, two reports in one lane:
///
/// * 무음 "+" — 자막에디터 ok, 자막세그먼트에서는 NG;
/// * 다이아몬드는 항상 앞 (전체 이동 중 다이아몬드가 사라진다).
///
/// Both are the same defect class: something at handle z decided the lane's
/// topology. The gap's add affordance lived in the gap tile at BODY z while
/// both neighbouring subtitles mount an invisible 52 pt boundary-diamond target
/// at handle z over the gap's two edges, so a short silence had no reachable
/// pixel left; and the retained host suppressed those same attached diamonds
/// for every whole-move participant, so they disappeared behind the lifted body
/// and returned only on release.
///
/// These tests pin the two halves of the repair: the surface that paints the
/// glyph owns exactly that glyph and nothing else (pan included), and the
/// diamond band always sits above every segment body.
@MainActor
struct TimelineLaneSilenceAddHitTargetTests {
    // MARK: - Target geometry

    /// The lane target is centred on the painted "+" and never wider than the
    /// gap, so gap-edge selection, boundary drags and splits keep their pixels.
    @Test func LaneTargetStaysCentredAndInsideTheGap() {
        let policy = TimelineSubtitleSegmentTouchSelectionPolicy.self
        #expect(policy.gapAddHitTargetWidth(blockWidth: 400)
                == policy.gapAddHitTargetPreferredWidth)
        // A gap narrower than the preferred width clamps to the gap itself.
        #expect(policy.gapAddHitTargetWidth(blockWidth: 30) == 30)
        #expect(policy.gapAddHitTargetWidth(blockWidth: 0) == 0)
        #expect(policy.gapAddHitTargetWidth(blockWidth: -12) == 0)

        // The mounted rectangle for a wide gap: centred, strictly interior.
        let gapStartX: CGFloat = 1_000
        let gapWidth: CGFloat = 400
        let targetWidth = policy.gapAddHitTargetWidth(blockWidth: gapWidth)
        let target = CGRect(
            x: gapStartX + gapWidth / 2 - targetWidth / 2,
            y: 0,
            width: targetWidth,
            height: 44
        )
        #expect(abs(target.midX - (gapStartX + gapWidth / 2)) < 0.001)
        #expect(target.minX > gapStartX)
        #expect(target.maxX < gapStartX + gapWidth)
    }

    /// The diagnosis, kept honest: a silence shorter than the two neighbouring
    /// diamond targets combined is exactly the case that had nothing left to
    /// press, and the lane target is small enough to live inside one.
    @Test func LaneTargetFitsInsideTheDiamondPairThatCoveredIt() {
        #expect(BoundaryHandleInteractionTuning.touchTargetSize == 52)
        #expect(
            TimelineSubtitleSegmentTouchSelectionPolicy
                .gapAddHitTargetPreferredWidth
                < BoundaryHandleInteractionTuning.touchTargetSize * 2
        )
    }

    // MARK: - The gap answers for itself, and for nothing outside itself

    /// Owner 2026-08-05: a press on the gap's BORDER dragged a neighbour's
    /// selection/boundary chrome, because the neighbour's 52 pt diamond and
    /// 72 pt arrow targets overhang the boundary. The gap now owns its whole
    /// rectangle, which clips those targets at the gap boundary; the
    /// neighbour's own body keeps them untouched.
    @Test func GapOwnsItsWholeRectangleAndNothingBeyondIt() {
        let fixture = LaneOverlayFixture()

        #expect(fixture.view.hitTest(fixture.glyphCenter, with: nil)
                === fixture.view)
        #expect(fixture.view.addTarget(at: fixture.glyphCenter)?.id
                == fixture.target.id)

        // Both borders, and the gap body away from the "+", now belong to the
        // gap — no neighbour handle can reach across them.
        #expect(fixture.view.hitTest(fixture.gapLeadingEdge, with: nil)
                === fixture.view)
        #expect(fixture.view.hitTest(fixture.gapTrailingEdge, with: nil)
                === fixture.view)
        #expect(fixture.view.hitTest(fixture.gapBodyOffGlyph, with: nil)
                === fixture.view)
        // ...and only the centred rectangle is the "+".
        #expect(fixture.view.addTarget(at: fixture.gapLeadingEdge) == nil)
        #expect(fixture.view.addTarget(at: fixture.gapBodyOffGlyph) == nil)

        // The neighbouring subtitle body keeps its existing owner.
        #expect(fixture.view.hitTest(fixture.neighbourBody, with: nil) == nil)
        #expect(fixture.view.point(inside: fixture.neighbourBody, with: nil)
                == false)
    }

    /// A quick body press remains a no-op; movement begins only when the shared
    /// 0.4-second long-press recognizer activates.
    @Test func QuickGapBodyPressDoesNotMoveOrAdd() {
        let fixture = LaneOverlayFixture()

        // Border press, released in place.
        fixture.view.beginTouch(at: fixture.gapLeadingEdge, timestamp: 0)
        fixture.view.endTouch(at: fixture.gapLeadingEdge, timestamp: 0.1)
        // Gap body press, released in place.
        fixture.view.beginTouch(at: fixture.gapBodyOffGlyph, timestamp: 1)
        fixture.view.endTouch(at: fixture.gapBodyOffGlyph, timestamp: 1.1)

        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.isEmpty)
        #expect(fixture.moveEvents.isEmpty)
    }

    /// A border drag is inert for the SEGMENT and a pan for the LANE: the
    /// owner's complaint was the following border, not lane panning.
    @Test func BorderDragPansTheLaneAndMovesNoSegment() {
        let fixture = LaneOverlayFixture()
        let origin = fixture.gapLeadingEdge
        let afterSlop = CGPoint(x: origin.x + 90, y: origin.y)

        fixture.view.beginTouch(at: origin, timestamp: 0)
        fixture.view.moveTouch(to: afterSlop)
        fixture.view.endTouch(at: afterSlop, timestamp: 0.4)

        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.first?.phase == .began)
        #expect(fixture.panEvents.first?.point == origin)
        #expect(fixture.panEvents.last?.phase == .ended)
        #expect(fixture.panEvents.filter { $0.phase == .ended }.count == 1)
    }

    /// The same 0.4-second hold as a real subtitle begins a silence reorder;
    /// the painted "+" remains visible but does not also add a subtitle.
    @Test func LongPressOnTheGlyphMovesTheSilenceWithoutAdding() {
        let fixture = LaneOverlayFixture()
        let hold = TimelineSilenceAddTouchOverlayView.longPressActivationDuration
        let moved = CGPoint(x: fixture.glyphCenter.x + 80, y: fixture.glyphCenter.y)

        fixture.view.beginTouch(at: fixture.glyphCenter, timestamp: 0)
        fixture.view.beginLongPressMove(at: fixture.glyphCenter)
        fixture.view.updateLongPressMove(to: moved)
        fixture.view.endLongPressMove(at: moved)

        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.isEmpty)
        #expect(fixture.moveEvents.map(\.phase) == [.began, .changed, .ended])
        #expect(fixture.moveEvents.last?.translationX == 80)

        // The same press, released inside the tap window, still adds.
        fixture.view.beginTouch(at: fixture.glyphCenter, timestamp: 10)
        fixture.view.endTouch(at: fixture.glyphCenter, timestamp: 10 + hold / 2)
        #expect(fixture.addedTargets.count == 1)
    }

    @Test func LongPressOnTheGapBodyMovesTheSilenceWithoutAdding() {
        let fixture = LaneOverlayFixture()
        let moved = CGPoint(
            x: fixture.gapBodyOffGlyph.x - 80,
            y: fixture.gapBodyOffGlyph.y
        )

        fixture.view.beginTouch(at: fixture.gapBodyOffGlyph, timestamp: 0)
        fixture.view.beginLongPressMove(at: fixture.gapBodyOffGlyph)
        fixture.view.updateLongPressMove(to: moved)
        fixture.view.endLongPressMove(at: moved)

        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.isEmpty)
        #expect(fixture.moveEvents.map(\.phase) == [.began, .changed, .ended])
        #expect(fixture.moveEvents.last?.translationX == -80)
    }

    /// Owner 2026-08-05, measured (`silence-inert-rP2`): the lane's "+" tap
    /// reached `hitTest` and was CLAIMED, then arrived as
    /// `began -> cancelled` — never `ended`.
    ///
    /// Backlog #43 corrected the cause: `gap-probe-plus.jsonl` from the same
    /// session shows the window-level video-stage recognizers REFUSING this
    /// touch at `should_receive_touch` (`claimed:false reason:outside_stage`),
    /// so they are not the canceller — some other recognizer above this view
    /// is. Raw touch phases alone therefore cannot be relied on to complete a
    /// tap here, and the add is also owned by a recognizer ON this view, which
    /// touch cancellation cannot silence.
    @Test func OverlayOwnsACancellationProofTapRecognizer() {
        let fixture = LaneOverlayFixture()
        let taps = (fixture.view.gestureRecognizers ?? [])
            .compactMap { $0 as? UITapGestureRecognizer }
        let longPresses = (fixture.view.gestureRecognizers ?? [])
            .compactMap { $0 as? UILongPressGestureRecognizer }

        #expect(taps.count == 1)
        #expect(longPresses.count == 1)
        #expect(taps.first?.numberOfTapsRequired == 1)
        #expect(taps.first?.numberOfTouchesRequired == 1)
        #expect(
            longPresses.first?.minimumPressDuration
                == TimelineSilenceAddTouchOverlayView.longPressActivationDuration
        )
        #expect(
            TimelineSilenceAddTouchOverlayView.touchSlop
                == SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
        #expect(
            longPresses.first?.allowableMovement
                == SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
        // It must not steal the raw phases the lane pan still needs.
        #expect(taps.first?.cancelsTouchesInView == false)
    }

    /// One physical tap creates exactly one subtitle even though two routes
    /// can survive the arbitration.
    @Test func CancelledTouchStillAddsExactlyOnce() {
        let fixture = LaneOverlayFixture()

        // The measured device/sim sequence: began, then cancelled.
        fixture.view.beginTouch(at: fixture.glyphCenter, timestamp: 0)
        fixture.view.cancelTouch(at: fixture.glyphCenter)
        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.isEmpty)

        // The recognizer route then commits the same tap once.
        fixture.view.commitAddForTesting(at: fixture.glyphCenter, heldFor: 0)
        #expect(fixture.addedTargets.count == 1)

        // A second commit inside the duplicate window is refused.
        fixture.view.commitAddForTesting(at: fixture.glyphCenter, heldFor: 0)
        #expect(fixture.addedTargets.count == 1)
    }

    /// The duplicate guard belongs to one physical target, not the whole lane:
    /// two intentional taps on different gaps must both publish immediately.
    @Test func RapidAddsOnDifferentGapsAreNotDeduplicated() {
        let fixture = LaneOverlayFixture()
        let secondTarget = TimelineSilenceAddTarget(
            id: UUID(),
            index: fixture.target.index + 1,
            gapRect: fixture.target.gapRect.offsetBy(dx: 600, dy: 0),
            hitTarget: fixture.target.hitTarget.offsetBy(dx: 600, dy: 0)
        )
        fixture.view.targets.append(secondTarget)

        fixture.view.commitAddForTesting(at: fixture.glyphCenter, heldFor: 0)
        fixture.view.commitAddForTesting(
            at: CGPoint(
                x: secondTarget.hitTarget.midX,
                y: secondTarget.hitTarget.midY
            ),
            heldFor: 0
        )

        #expect(fixture.addedTargets.map(\.id) == [
            fixture.target.id,
            secondTarget.id,
        ])
    }

    /// A gap has one single-finger interaction; extra fingers must not open a
    /// second arbitration on it.
    @Test func GapOverlayRefusesMultiTouch() {
        let fixture = LaneOverlayFixture()
        #expect(fixture.view.isMultipleTouchEnabled == false)
    }

    /// Zoom or an interaction lock disables the lane's editing: the overlay
    /// then owns nothing at all, exactly like before the fix.
    @Test func DisabledOverlayReturnsEveryTouch() {
        let fixture = LaneOverlayFixture()
        fixture.view.isEnabled = false

        #expect(fixture.view.hitTest(fixture.glyphCenter, with: nil) == nil)
        #expect(fixture.view.point(inside: fixture.glyphCenter, with: nil)
                == false)
    }

    // MARK: - One tap, one placeholder

    @Test func OneTapOnTheGlyphRequestsExactlyOneAdd() {
        let fixture = LaneOverlayFixture()

        fixture.view.beginTouch(at: fixture.glyphCenter, timestamp: 0)
        fixture.view.endTouch(at: fixture.glyphCenter, timestamp: 0.08)

        #expect(fixture.addedTargets.count == 1)
        #expect(fixture.addedTargets.first?.id == fixture.target.id)
        #expect(fixture.addedTargets.first?.index == fixture.target.index)
        #expect(fixture.panEvents.isEmpty)
    }

    /// A touch that leaves the target before release adds nothing. The lane
    /// must never create a subtitle the owner did not press for.
    @Test func ReleaseOutsideTheTargetAddsNothing() {
        let fixture = LaneOverlayFixture()
        let insideEdge = CGPoint(
            x: fixture.target.hitTarget.maxX - 1,
            y: fixture.glyphCenter.y
        )
        let justOutside = CGPoint(
            x: fixture.target.hitTarget.maxX + 4,
            y: fixture.glyphCenter.y
        )

        fixture.view.beginTouch(at: insideEdge)
        fixture.view.moveTouch(to: justOutside)
        fixture.view.endTouch(at: justOutside)

        #expect(fixture.addedTargets.isEmpty)
        // Below the slop, so this was never a pan either.
        #expect(fixture.panEvents.isEmpty)
    }

    // MARK: - The lane keeps its pan

    /// Claiming the glyph must not cost the lane its surface pan: past the slop
    /// the overlay stops being an add target and forwards the drag to the same
    /// owner the gap tile's `segmentSurfacePanGesture` uses, anchored at the
    /// touch-down point and updated on every input frame.
    @Test func DragFromTheGlyphPansTheLaneInsteadOfAdding() {
        let fixture = LaneOverlayFixture()
        let origin = fixture.glyphCenter
        let afterSlop = CGPoint(x: origin.x + 60, y: origin.y)
        let further = CGPoint(x: origin.x + 140, y: origin.y)

        fixture.view.beginTouch(at: origin)
        fixture.view.moveTouch(to: afterSlop)
        fixture.view.moveTouch(to: further)
        fixture.view.endTouch(at: further)

        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.count == 4)
        #expect(fixture.panEvents.first?.phase == .began)
        // The anchor is the touch-down point, not the first point past slop.
        #expect(fixture.panEvents.first?.point == origin)
        #expect(fixture.panEvents.dropFirst().first?.point == afterSlop)
        #expect(fixture.panEvents.last?.phase == .ended)
        #expect(fixture.panEvents.last?.point == further)
        #expect(fixture.panEvents.filter { $0.phase == .ended }.count == 1)
    }

    /// A drag that stays under the slop is still a tap, so a slightly unsteady
    /// finger creates the subtitle instead of silently panning.
    @Test func TinyTravelInsideTheTargetIsStillOneTap() {
        let fixture = LaneOverlayFixture()
        let origin = fixture.glyphCenter
        let nudged = CGPoint(x: origin.x + 4, y: origin.y + 3)

        fixture.view.beginTouch(at: origin)
        fixture.view.moveTouch(to: nudged)
        fixture.view.endTouch(at: nudged)

        #expect(fixture.panEvents.isEmpty)
        #expect(fixture.addedTargets.count == 1)
    }

    /// Silence and subtitle bodies use the same 18-point preactivation budget.
    /// A steady hold inside that budget must still reach move mode, not pan.
    @Test func SharedPreactivationTravelStillAllowsSilenceMove() {
        let fixture = LaneOverlayFixture()
        let insideAllowance = CGPoint(
            x: fixture.glyphCenter.x + 12,
            y: fixture.glyphCenter.y
        )

        fixture.view.beginTouch(at: fixture.glyphCenter)
        fixture.view.moveTouch(to: insideAllowance)
        #expect(fixture.panEvents.isEmpty)

        fixture.view.beginLongPressMove(at: insideAllowance)
        #expect(fixture.moveEvents.map(\.phase) == [.began])
        fixture.view.cancelLongPressMove()
    }

    /// A cancelled pan releases the viewport anchor exactly once; otherwise the
    /// next pan would inherit a stale anchor frame.
    @Test func CancelledDragReleasesThePanExactlyOnce() {
        let fixture = LaneOverlayFixture()
        let origin = fixture.glyphCenter
        let afterSlop = CGPoint(x: origin.x + 44, y: origin.y)

        fixture.view.beginTouch(at: origin)
        fixture.view.moveTouch(to: afterSlop)
        fixture.view.cancelTouch(at: afterSlop)
        fixture.view.cancelTouch(at: afterSlop)

        #expect(fixture.addedTargets.isEmpty)
        #expect(fixture.panEvents.filter { $0.phase == .ended }.count == 1)
    }

    @Test func CancelledActiveSilenceMoveCancelsExactlyOnce() {
        let fixture = LaneOverlayFixture()
        fixture.view.beginTouch(at: fixture.glyphCenter)
        fixture.view.beginLongPressMove(at: fixture.glyphCenter)

        fixture.view.cancelTouch(at: fixture.glyphCenter)
        fixture.view.cancelTouch(at: fixture.glyphCenter)

        #expect(fixture.moveEvents.map(\.phase) == [.began, .cancelled])
    }

    @Test func DisablingOverlayCancelsActiveSilenceMoveExactlyOnce() {
        let fixture = LaneOverlayFixture()
        fixture.view.beginTouch(at: fixture.glyphCenter)
        fixture.view.beginLongPressMove(at: fixture.glyphCenter)

        fixture.view.isEnabled = false
        fixture.view.cancelTouch(at: fixture.glyphCenter)

        #expect(fixture.moveEvents.map(\.phase) == [.began, .cancelled])
        #expect(fixture.view.hitTest(fixture.glyphCenter, with: nil) == nil)
    }

    // MARK: - Diamonds are always in front

    @Test func DiamondBandStaysAboveEverySegmentBody() {
        let contract = SubtitleSegmentVisualContract.self
        #expect(contract.maximumSegmentBodyZ == contract.movingSegmentZ)
        #expect(contract.diamondChromeZ(isLiveMoveParticipant: false)
                == contract.inactiveHandleZ)
        #expect(contract.diamondChromeZ(isLiveMoveParticipant: true)
                == contract.activeHandleZ)
        // Above every body band, and above the overwrite-boundary preview a
        // move participant draws over the same span.
        #expect(contract.diamondChromeZ(isLiveMoveParticipant: false)
                > contract.maximumSegmentBodyZ)
        #expect(contract.diamondChromeZ(isLiveMoveParticipant: true)
                > contract.overwriteBoundaryZ)
        #expect(contract.diamondChromeZ(isLiveMoveParticipant: true)
                > contract.diamondChromeZ(isLiveMoveParticipant: false))
    }

    /// Cross-surface half of "다이아몬드 항상 앞". `diamondChromeZ` only orders
    /// nodes INSIDE the retained vector scene, and that scene is hosted below
    /// the whole SwiftUI page, so a stroke the page draws lands on top of the
    /// retained diamonds no matter what z either surface uses internally. The
    /// page must therefore own the diamond pixels of every segment it strokes.
    @Test func SwiftUIPageOwnsDiamondPixelsWheneverItStrokesTheSegment() {
        let contract = SubtitleSegmentVisualContract.self
        // Resting shipping lane: the retained vector scene keeps the pixels.
        #expect(!contract.swiftUIPageOwnsDiamondPixels(
            swiftUIPageBuildsBaseArtwork: false,
            ownsInlineEditingOverlay: false,
            swiftUIPageDrawsSegmentOutline: false
        ))
        #expect(contract.swiftUIPageOwnsDiamondPixels(
            swiftUIPageBuildsBaseArtwork: false,
            ownsInlineEditingOverlay: false,
            swiftUIPageDrawsSegmentOutline: true
        ))
        #expect(contract.swiftUIPageOwnsDiamondPixels(
            swiftUIPageBuildsBaseArtwork: false,
            ownsInlineEditingOverlay: true,
            swiftUIPageDrawsSegmentOutline: false
        ))
        #expect(contract.swiftUIPageOwnsDiamondPixels(
            swiftUIPageBuildsBaseArtwork: true,
            ownsInlineEditingOverlay: false,
            swiftUIPageDrawsSegmentOutline: false
        ))
        // A live boundary drag is exactly the state the owner reported: the
        // page strokes the dragged segment, so it now also owns its diamonds.
        #expect(
            SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageDrawsSegmentOutline(
                    vectorSceneEnabled: true,
                    isGap: false,
                    isOverlappingSegment: false,
                    isBoundaryDragAdjustedSegment: true,
                    isMergePreviewSegment: false
                )
        )
        // The page's diamond mounts sit at the top of the handle band, above
        // every stroke the same page can draw for a body.
        #expect(contract.activeHandleZ > contract.maximumSegmentBodyZ + 1)
        #expect(contract.inactiveHandleZ > contract.maximumSegmentBodyZ + 1)
    }

    /// Owner 2026-08-05 ("다이아몬드 버튼 디밍하지 말고"): a visible diamond
    /// renders at full strength in both lanes, and neither lane may re-derive
    /// the value as a local literal.
    @Test func VisibleDiamondsAreNeverDimmed() throws {
        #expect(
            SubtitleSegmentVisualContract.selectedDiamondOpacity
                == SubtitleSegmentVisualContract.sharpSegmentOpacity
        )
        #expect(SubtitleSegmentVisualContract.selectedDiamondOpacity == 1)
        let handleSource = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        #expect(
            handleSource.contains(
                "? SubtitleSegmentVisualContract.selectedDiamondOpacity\n"
                    + "                                : SubtitleSegmentVisualContract"
                    + ".sharpSegmentOpacity"
            )
        )
        let diamondGlyph = try sourceSlice(
            in: handleSource,
            from: "struct DesktopLikeDiamondView: View {",
            to: "private extension Color {"
        )
        #expect(!diamondGlyph.contains("0.7"))
        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        #expect(
            hostSource.contains(
                "SubtitleSegmentVisualContract.selectedDiamondOpacity"
            )
        )
    }

    /// Owner 2026-08-05, build 39 ("다이아몬드 - 여전히 안됨"): the SELECTED
    /// segment with a live playhead transaction still showed pale, hollow
    /// diamonds THROUGH its yellow border.
    ///
    /// The page's localized playback/scrub highlight layer gated only its FILL
    /// on lane ownership and always painted its stroke, so it re-drew the
    /// emphasized selected/active border that the retained node already owns —
    /// on top of the retained diamonds hosted below the whole page, which no z
    /// inside either surface can undo. Every page stroke of a segment body must
    /// route through the same predicate the diamond-ownership decision reads.
    @Test func EveryPageBodyStrokeRoutesThroughTheOwnershipPolicy() throws {
        let laneSource = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        let highlightLayer = try sourceSlice(
            in: laneSource,
            from: "private struct SubtitleFrameTrackLocalizedPlaybackVisualLayer",
            to: "private final class SubtitleFrameTrackLocalizedHighlightHostView"
        )
        #expect(
            highlightLayer.contains(
                "SubtitleLaneBasePresentationOwnerPolicy\n"
                    + "                .swiftUIPageDrawsSegmentOutline("
            )
        )
        #expect(
            highlightLayer.contains(
                "vectorSceneEnabled: vectorSceneOwnsBaseArtwork,"
            )
        )
        // Both resolved styles carry the decision, so the neutralizing pass
        // cannot re-add the stroke the active pass just stood down.
        #expect(
            highlightLayer.components(
                separatedBy: "drawsStroke: drawsOutline"
            ).count - 1 == 2
        )
        // Only the pixels stand down: the fill rect is inset from `lineWidth`,
        // so zeroing the width would move the highlight geometry.
        #expect(
            laneSource.contains(
                "highlightLayer.strokeColor = style.drawsStroke\n"
                    + "            ? style.strokeColor\n"
                    + "            : UIColor.clear.cgColor"
            )
        )
        #expect(
            laneSource.contains("highlightLayer.lineWidth = style.lineWidth")
        )
        // The mount declares the shipping owner.
        #expect(
            laneSource.contains(
                "vectorSceneOwnsBaseArtwork:\n"
                    + "                        !swiftUIPageBuildsBaseArtwork,"
            )
        )
    }

    /// A visible diamond looks the same whichever lane painted it. The retained
    /// lane strokes the rhombus AND the centred mark from one path, so the mark
    /// inherits the outline width; the SwiftUI glyph drew a thinner, paler
    /// `8 x 1 @ 0.82` mark against that `1.8/1.2 @ 0.94` outline.
    @Test func BothLanesDeriveOneDiamondGlyphStyle() throws {
        let contract = SubtitleSegmentVisualContract.self
        #expect(contract.diamondOutlineWidth(isHighlighted: true) == 1.8)
        #expect(contract.diamondOutlineWidth(isHighlighted: false) == 1.2)
        #expect(
            contract.diamondOutlineWidth(isHighlighted: true)
                > contract.diamondOutlineWidth(isHighlighted: false)
        )
        #expect(contract.diamondOutlineOpacity == 0.94)
        #expect(contract.diamondMarkWidth == 8)

        let handleSource = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        let diamondGlyph = try sourceSlice(
            in: handleSource,
            from: "struct DesktopLikeDiamondView: View {",
            to: "private extension Color {"
        )
        #expect(
            diamondGlyph.contains(
                "SubtitleSegmentVisualContract.diamondOutlineWidth(\n"
                    + "            isHighlighted: visualState.isHighlighted\n"
                    + "        )"
            )
        )
        #expect(
            diamondGlyph.contains(
                "width: SubtitleSegmentVisualContract.diamondMarkWidth,"
            )
        )
        #expect(!diamondGlyph.contains("0.82"))
        #expect(!diamondGlyph.contains("height: 1)"))

        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        #expect(
            hostSource.contains(
                "SubtitleSegmentVisualContract\n"
                    + "                    .diamondOutlineWidth(\n"
                    + "                        isHighlighted: isSelected || isMergePreview\n"
                    + "                    )"
            )
        )
        #expect(
            hostSource.contains(
                "activeDiamondLayer.lineWidth = SubtitleSegmentVisualContract\n"
                    + "            .diamondOutlineWidth(isHighlighted: true)"
            )
        )
    }

    // MARK: - Source contracts

    /// The lane mounts the target ABOVE the handle band — a mount at body z is
    /// the original defect — routes the tap into the canonical document action,
    /// and hands a drag back to the lane's existing pan owner.
    @Test func LaneMountsTheTargetAboveTheDiamondBand() throws {
        let laneSource = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        // The mounted geometry comes from the shared policy, never from a
        // literal the lane re-derives on its own.
        #expect(
            laneSource.contains(
                ".gapAddHitTargetWidth(blockWidth: blockLayout.width)"
            )
        )
        #expect(laneSource.contains("let silenceAddTouchTargets:"))
        // The gap's own rectangle is what clips the neighbours' handle targets
        // at the border (owner 2026-08-05).
        #expect(laneSource.contains("gapRect: CGRect("))
        #expect(laneSource.contains("let laneOverlayOwnedGapIDs:"))
        let mount = try sourceSlice(
            in: laneSource,
            from: "TimelineSilenceAddTouchOverlay(",
            to: ".coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)"
        )
        #expect(mount.contains("onAddSubtitleFromSilenceSegment(segment)"))
        #expect(
            mount.contains(
                "Double(SubtitleSegmentVisualContract.activeHandleZ + 1)"
            )
        )
        #expect(mount.contains("beginSubtitleEditModeSegmentPan("))
        #expect(mount.contains("updateSubtitleEditModeSegmentPan("))
        #expect(mount.contains("finished: true"))
        #expect(mount.contains("beginSegmentLongPressMerge("))
        #expect(mount.contains("updateSegmentLongPressMerge("))
        #expect(mount.contains("finishSegmentLongPressMerge("))

        let overlaySource = try sourceText(
            "Taption/UI/Release/TimelineSilenceAddTouchOverlay.swift"
        )
        let hitTest = try sourceSlice(
            in: overlaySource,
            from: "override func hitTest(",
            to: "override func point("
        )
        // Claims a gap point, answers nothing outside one.
        #expect(hitTest.contains("target(at: point) != nil"))
        #expect(hitTest.contains("claimed ? self : nil"))
        #expect(overlaySource.contains("silence_add_tap_consumed"))
        #expect(overlaySource.contains("silence_add_tap_missed"))
        #expect(overlaySource.contains("silence_gap_touch_inert"))

        // One owner per gap: the tile below stands down while the overlay
        // answers, so a single finger can never drive two owners.
        let tileSource = try sourceText(
            "Taption/UI/Release/SegmentTimelineBlockView.swift"
        )
        #expect(tileSource.contains("suppressesGapTouchForLaneOverlay"))
    }

    /// Attached diamonds travel with the lifted block instead of being
    /// suppressed for every move participant.
    @Test func RetainedHostKeepsAttachedDiamondsDuringAWholeMove() throws {
        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let diamondFlags = try sourceSlice(
            in: hostSource,
            from: "showsBoundaryArrows:\n                        !usesDirectMovingStyle",
            to: "ownsStartSeam:"
        )
        #expect(diamondFlags.contains("showsStartDiamond:"))
        #expect(diamondFlags.contains("showsEndDiamond:"))
        #expect(diamondFlags.contains("showsAttachedStartDiamond("))
        #expect(diamondFlags.contains("showsAttachedEndDiamond("))
        // The suppression that made both diamonds vanish behind the lifted
        // body is gone from the two flags.
        #expect(!diamondFlags.contains("isLiveWholeSegmentMoveReplacement"))
        // The z the lifted node gives its own diamond chrome comes from the
        // shared contract, never from a local literal.
        #expect(
            hostSource.contains(
                ".diamondChromeZ(isLiveMoveParticipant: isLiveMoveSegment)"
            )
        )
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    /// The slice EXCLUDES `startNeedle`, so an anchor line may mention a term
    /// the sliced body is asserted not to contain.
    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.upperBound..<end.lowerBound]
    }
}

/// One silence gap between two subtitles, in the lane's content space.
@MainActor
private final class LaneOverlayFixture {
    enum PanPhase {
        case began
        case changed
        case ended
    }

    struct PanEvent {
        let phase: PanPhase
        let point: CGPoint
    }

    enum MovePhase {
        case began
        case changed
        case ended
        case cancelled
    }

    struct MoveEvent {
        let phase: MovePhase
        let target: TimelineSilenceAddTarget
        let translationX: CGFloat
    }

    static let gapStartX: CGFloat = 1_000
    static let gapWidth: CGFloat = 400
    static let laneHeight: CGFloat = 44

    let view = TimelineSilenceAddTouchOverlayView()
    let target: TimelineSilenceAddTarget
    private(set) var addedTargets: [TimelineSilenceAddTarget] = []
    private(set) var panEvents: [PanEvent] = []
    private(set) var moveEvents: [MoveEvent] = []

    init() {
        let targetWidth = TimelineSubtitleSegmentTouchSelectionPolicy
            .gapAddHitTargetWidth(blockWidth: Self.gapWidth)
        target = TimelineSilenceAddTarget(
            id: UUID(),
            index: 7,
            gapRect: CGRect(
                x: Self.gapStartX,
                y: 0,
                width: Self.gapWidth,
                height: Self.laneHeight
            ),
            hitTarget: CGRect(
                x: Self.gapStartX + Self.gapWidth / 2 - targetWidth / 2,
                y: 0,
                width: targetWidth,
                height: Self.laneHeight
            )
        )
        view.frame = CGRect(x: 0, y: 0, width: 4_000, height: Self.laneHeight)
        view.targets = [target]
        view.isEnabled = true
        view.onAdd = { [weak self] target in
            self?.addedTargets.append(target)
        }
        view.onPanBegan = { [weak self] point in
            self?.panEvents.append(PanEvent(phase: .began, point: point))
        }
        view.onPanChanged = { [weak self] point in
            self?.panEvents.append(PanEvent(phase: .changed, point: point))
        }
        view.onPanEnded = { [weak self] point in
            self?.panEvents.append(PanEvent(phase: .ended, point: point))
        }
        view.onMoveBegan = { [weak self] target, _ in
            self?.moveEvents.append(
                MoveEvent(phase: .began, target: target, translationX: 0)
            )
        }
        view.onMoveChanged = { [weak self] target, translationX, _ in
            self?.moveEvents.append(
                MoveEvent(
                    phase: .changed,
                    target: target,
                    translationX: translationX
                )
            )
        }
        view.onMoveEnded = { [weak self] target, translationX, _ in
            self?.moveEvents.append(
                MoveEvent(
                    phase: .ended,
                    target: target,
                    translationX: translationX
                )
            )
        }
        view.onMoveCancelled = { [weak self] target in
            self?.moveEvents.append(
                MoveEvent(phase: .cancelled, target: target, translationX: 0)
            )
        }
    }

    var glyphCenter: CGPoint {
        CGPoint(x: target.hitTarget.midX, y: target.hitTarget.midY)
    }

    /// Where the leading neighbour's boundary diamond target used to reach.
    var gapLeadingEdge: CGPoint {
        CGPoint(x: Self.gapStartX + 2, y: Self.laneHeight / 2)
    }

    /// Inside the gap, clear of the centred "+".
    var gapBodyOffGlyph: CGPoint {
        CGPoint(x: Self.gapStartX + 60, y: Self.laneHeight / 2)
    }

    var gapTrailingEdge: CGPoint {
        CGPoint(x: Self.gapStartX + Self.gapWidth - 2, y: Self.laneHeight / 2)
    }

    var neighbourBody: CGPoint {
        CGPoint(x: Self.gapStartX - 120, y: Self.laneHeight / 2)
    }
}
