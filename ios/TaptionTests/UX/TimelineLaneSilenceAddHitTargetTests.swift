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

    // MARK: - The painting surface answers for the glyph, and only for it

    @Test func OverlayClaimsThePaintedGlyphAndNothingElse() {
        let fixture = LaneOverlayFixture()

        #expect(fixture.view.hitTest(fixture.glyphCenter, with: nil)
                === fixture.view)
        #expect(fixture.view.target(at: fixture.glyphCenter)?.id
                == fixture.target.id)

        // The gap's own edges — where the boundary diamonds live — and the
        // neighbouring subtitle body stay with their existing owners.
        #expect(fixture.view.hitTest(fixture.gapLeadingEdge, with: nil) == nil)
        #expect(fixture.view.hitTest(fixture.gapTrailingEdge, with: nil) == nil)
        #expect(fixture.view.hitTest(fixture.neighbourBody, with: nil) == nil)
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

        fixture.view.beginTouch(at: fixture.glyphCenter)
        fixture.view.endTouch(at: fixture.glyphCenter)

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

        let overlaySource = try sourceText(
            "Taption/UI/Release/TimelineSilenceAddTouchOverlay.swift"
        )
        let hitTest = try sourceSlice(
            in: overlaySource,
            from: "override func hitTest(",
            to: "override func point("
        )
        #expect(hitTest.contains("return nil"))
        #expect(hitTest.contains("return self"))
        #expect(overlaySource.contains("silence_add_tap_consumed"))
        #expect(overlaySource.contains("silence_add_tap_missed"))
    }

    /// Attached diamonds travel with the lifted block instead of being
    /// suppressed for every move participant.
    @Test func RetainedHostKeepsAttachedDiamondsDuringAWholeMove() throws {
        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let diamondFlags = try sourceSlice(
            in: hostSource,
            from: "showsBoundaryArrows: !isLiveWholeSegmentMoveReplacement,",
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

    static let gapStartX: CGFloat = 1_000
    static let gapWidth: CGFloat = 400
    static let laneHeight: CGFloat = 44

    let view = TimelineSilenceAddTouchOverlayView()
    let target: TimelineSilenceAddTarget
    private(set) var addedTargets: [TimelineSilenceAddTarget] = []
    private(set) var panEvents: [PanEvent] = []

    init() {
        let targetWidth = TimelineSubtitleSegmentTouchSelectionPolicy
            .gapAddHitTargetWidth(blockWidth: Self.gapWidth)
        target = TimelineSilenceAddTarget(
            id: UUID(),
            index: 7,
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
    }

    var glyphCenter: CGPoint {
        CGPoint(x: target.hitTarget.midX, y: target.hitTarget.midY)
    }

    /// Where the leading neighbour's boundary diamond target sits.
    var gapLeadingEdge: CGPoint {
        CGPoint(x: Self.gapStartX + 2, y: Self.laneHeight / 2)
    }

    var gapTrailingEdge: CGPoint {
        CGPoint(x: Self.gapStartX + Self.gapWidth - 2, y: Self.laneHeight / 2)
    }

    var neighbourBody: CGPoint {
        CGPoint(x: Self.gapStartX - 120, y: Self.laneHeight / 2)
    }
}
