import CoreGraphics
import Testing
@testable import Taption

struct TimelineRulerCutBoundaryHandlePolicyTests {
    // MARK: - 1. Handle x-positions match the ruler / snapping math

    @Test func handleXPositionsEnumerateCandidatesUsingContentXContract() {
        let store = TimelineCutBoundaryCandidateStore(
            candidates: [
                TimelineCutBoundaryCandidate(frame: 0, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 60, kind: .detected),
                TimelineCutBoundaryCandidate(frame: 120, kind: .exact)
            ],
            totalFrames: 120
        )

        let handles = TimelineRulerCutBoundaryHandlePolicy.handles(
            for: store,
            contentWidth: 1200,
            contentOffsetX: 0,
            totalFrames: 120
        )

        // pointsPerFrame = 1200 / 120 = 10
        #expect(handles.map(\.frame) == [0, 60, 120])
        #expect(handles.map(\.kind) == [.exact, .detected, .exact])
        #expect(handles.map(\.x) == [0, 600, 1200])
        #expect(TimelineRulerCutBoundaryHandlePolicy.pointsPerFrame(contentWidth: 1200, totalFrames: 120) == 10)
    }

    @Test func handleXPositionsMatchSubtitleSnappingContentXWithScrollOffset() {
        let store = TimelineCutBoundaryCandidateStore.exact(frames: [30, 90], totalFrames: 120)
        let contentWidth: CGFloat = 1200
        let contentOffsetX: CGFloat = -300

        let handles = TimelineRulerCutBoundaryHandlePolicy.handles(
            for: store,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            totalFrames: 120
        )

        // Each handle x must equal the exact frame->content-x mapping the ruler
        // and boundary snapping already use, plus the scroll offset.
        for handle in handles {
            let expectedContentX = SubtitleSegmentDragPreviewPolicy.contentX(
                frame: handle.frame,
                totalFrames: 120,
                contentWidth: contentWidth
            )
            #expect(handle.x == expectedContentX + contentOffsetX)
        }
        #expect(handles.map(\.frame) == [30, 90])
    }

    // MARK: - 2. Hit-testing radius in / out

    @Test func nearestHandleReturnsClosestWithinRadiusAndNilBeyondIt() {
        let store = TimelineCutBoundaryCandidateStore(
            candidates: [
                TimelineCutBoundaryCandidate(frame: 0, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 60, kind: .detected),
                TimelineCutBoundaryCandidate(frame: 120, kind: .exact)
            ],
            totalFrames: 120
        )
        let handles = TimelineRulerCutBoundaryHandlePolicy.handles(
            for: store,
            contentWidth: 1200,
            contentOffsetX: 0,
            totalFrames: 120
        )

        // x = 610 is 10pt from the frame-60 handle (x = 600): inside radius 20.
        let hit = TimelineRulerCutBoundaryHandlePolicy.nearestHandle(toX: 610, in: handles, radius: 20)
        #expect(hit?.frame == 60)

        // x = 650 is 50pt from the nearest handle: outside radius 20.
        let miss = TimelineRulerCutBoundaryHandlePolicy.nearestHandle(toX: 650, in: handles, radius: 20)
        #expect(miss == nil)
    }

    @Test func nearestHandleBreaksDistanceTiesInFavorOfExactBoundary() {
        let handles = [
            TimelineRulerCutBoundaryHandle(frame: 10, x: 100, kind: .detected),
            TimelineRulerCutBoundaryHandle(frame: 30, x: 140, kind: .exact)
        ]

        // x = 120 is equidistant (20pt) from both handles; the protected exact
        // handle must win the tie.
        let hit = TimelineRulerCutBoundaryHandlePolicy.nearestHandle(toX: 120, in: handles, radius: 30)
        #expect(hit?.frame == 30)
        #expect(hit?.kind == .exact)
    }

    @Test func scrubOverlayYieldsOnlyAroundVisibleRulerHandlesIncludingEdgePins() {
        let handles = [
            TimelineRulerCutBoundaryHandle(frame: 0, x: -40, kind: .exact),
            TimelineRulerCutBoundaryHandle(frame: 60, x: 600, kind: .detected),
            TimelineRulerCutBoundaryHandle(frame: 120, x: 1_366, kind: .exact),
            TimelineRulerCutBoundaryHandle(frame: 180, x: 1_420, kind: .exact)
        ]
        let rects = TimelineRulerCutBoundaryHandlePolicy.scrubExclusionRects(
            handles: handles,
            rulerHeight: 44,
            viewportSize: CGSize(width: 1_366, height: 300)
        )

        #expect(rects.count == 2)
        #expect(rects[0].contains(CGPoint(x: 600, y: 20)))
        #expect(rects[1].contains(CGPoint(x: 1_363, y: 20)))
        #expect(!rects[0].contains(CGPoint(x: 600, y: 60)))
    }

    @Test func boundaryEditingYieldsTheWholeRulerToDragAndLongPressGestures() {
        let rect = TimelineRulerCutBoundaryHandlePolicy.rulerScrubExclusionRect(
            rulerHeight: 45,
            viewportSize: CGSize(width: 1_366, height: 300)
        )

        #expect(rect == CGRect(x: 0, y: 0, width: 1_366, height: 45))
        #expect(rect?.contains(CGPoint(x: 683, y: 23)) == true)
        #expect(rect?.contains(CGPoint(x: 683, y: 60)) == false)
    }

    // MARK: - 3. Drag x -> frame, clamped, using SOURCE fps semantics

    @Test func dragXResolvesToFrameUsingSourceFpsForNon30FpsClips() {
        // pointsPerSecond = 100 -> dragX 500 == 5.0s.
        let frame24 = TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: 500,
            pointsPerSecond: 100,
            fps: 24,
            totalFrames: 1000
        )
        let frame60 = TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: 500,
            pointsPerSecond: 100,
            fps: 60,
            totalFrames: 1000
        )
        let frame30 = TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: 500,
            pointsPerSecond: 100,
            fps: 30,
            totalFrames: 1000
        )

        // 5.0s at each fps: distinct frames prove fps genuinely drives the math.
        #expect(frame24 == 120)
        #expect(frame60 == 300)
        #expect(frame30 == 150)
    }

    @Test func dragXFrameHonorsContentOffsetAndClampsToBounds() {
        // Scrolled content: contentOffsetX 300 -> contentX 500 -> 5.0s -> 120 @24fps.
        let scrolled = TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: 800,
            contentOffsetX: 300,
            pointsPerSecond: 100,
            fps: 24,
            totalFrames: 1000
        )
        #expect(scrolled == 120)

        // Far past the end clamps to totalFrames.
        let overshoot = TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: 100_000,
            pointsPerSecond: 100,
            fps: 24,
            totalFrames: 1000
        )
        #expect(overshoot == 1000)

        // Negative drag x clamps to 0.
        let underflow = TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: -50,
            pointsPerSecond: 100,
            fps: 24,
            totalFrames: 1000
        )
        #expect(underflow == 0)
    }

    @Test func handleXAndDragFrameRoundTripAtConsistentScales() {
        // Consistent scales: pointsPerSecond == contentWidth * fps / totalFrames.
        let totalFrames = 240
        let fps = 24.0
        let contentWidth: CGFloat = 1000
        let pointsPerSecond = Double(contentWidth) * fps / Double(totalFrames) // = 100
        let store = TimelineCutBoundaryCandidateStore.exact(frames: [0, 120, 240], totalFrames: totalFrames)

        let handles = TimelineRulerCutBoundaryHandlePolicy.handles(
            for: store,
            contentWidth: contentWidth,
            contentOffsetX: 0,
            totalFrames: totalFrames
        )

        for handle in handles {
            let roundTrip = TimelineRulerCutBoundaryHandlePolicy.frame(
                forDragX: handle.x,
                pointsPerSecond: pointsPerSecond,
                fps: fps,
                totalFrames: totalFrames
            )
            #expect(roundTrip == handle.frame)
        }
    }

    // MARK: - 4. Exact-boundary protection (canDelete / canAdd)

    @Test func exactHandlesAreProtectedFromDeletionAndDetectedHandlesAreNot() {
        let exactHandle = TimelineRulerCutBoundaryHandle(frame: 60, x: 600, kind: .exact)
        let detectedHandle = TimelineRulerCutBoundaryHandle(frame: 90, x: 900, kind: .detected)

        #expect(exactHandle.isProtected)
        #expect(TimelineRulerCutBoundaryHandlePolicy.canDelete(exactHandle) == false)
        #expect(TimelineRulerCutBoundaryHandlePolicy.canDelete(detectedHandle) == true)
        #expect(TimelineRulerCutBoundaryHandlePolicy.canDelete(kind: .exact) == false)
        #expect(TimelineRulerCutBoundaryHandlePolicy.canDelete(kind: .detected) == true)
    }

    @Test func canAddRefusesOverwritingExactFrameButAllowsFreeFrames() {
        let store = TimelineCutBoundaryCandidateStore.exact(frames: [60], totalFrames: 120)

        // Duplicate/overwrite of an exact frame is refused.
        #expect(TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(atFrame: 60, in: store, totalFrames: 120) == false)
        // A different, free frame is allowed.
        #expect(TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(atFrame: 61, in: store, totalFrames: 120) == true)

        // Out-of-range frames are refused.
        #expect(TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(atFrame: -1, in: store, totalFrames: 120) == false)
        #expect(TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(atFrame: 200, in: store, totalFrames: 120) == false)
    }

    @Test func canAddEnforcesMinimumSeparationOnlyAroundExactBoundaries() {
        let exactStore = TimelineCutBoundaryCandidateStore.exact(frames: [60], totalFrames: 120)
        // Within the keep-out zone of an exact boundary: refused.
        #expect(
            TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(
                atFrame: 62,
                in: exactStore,
                totalFrames: 120,
                minimumExactSeparation: 5
            ) == false
        )
        // Outside the keep-out zone: allowed.
        #expect(
            TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(
                atFrame: 70,
                in: exactStore,
                totalFrames: 120,
                minimumExactSeparation: 5
            ) == true
        )

        // Detected boundaries never block an add (the store dedups detected on merge).
        let detectedStore = TimelineCutBoundaryCandidateStore.detected(frames: [60], totalFrames: 120)
        #expect(TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(atFrame: 60, in: detectedStore, totalFrames: 120) == true)
    }
}
