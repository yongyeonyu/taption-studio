import Foundation
import Testing
import UIKit
@testable import Taption

/// SILSHR1130 (owner 2026-11-30): shrinking a silence row by one edge trims
/// that row only. The neighbouring subtitle stays put and the freed frames
/// show as a new silence row. The row's own arrows must also be reachable
/// through the lane's gap touch overlay.
@MainActor
@Suite struct SilenceRowShrinkLocalTrimTests {
    typealias Sweep = SubtitleBasicEditInvariantSweepTests

    static func frames(_ row: SubtitleSegment) -> ClosedRange<Int> { Sweep.range(row) }

    @Test func shrinkingTheEndKeepsTheNextSubtitleAndLeavesANewSilenceRow() throws {
        let fixture = Sweep.fixtures()[0]
        let model = Sweep.makeModel(fixture)
        let before = model.subtitles
        let silence = try #require(before.first { $0.isGap && Self.frames($0) == 193...373 })

        model.beginSubtitleBoundaryDrag(segmentID: silence.id, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(segmentID: silence.id, edge: .end, behavior: .singleEdge, targetFrame: 340)

        let trimmed = try #require(model.subtitles.first { $0.id == silence.id })
        #expect(Self.frames(trimmed) == 193...340)
        let next = try #require(model.subtitles.first { $0.text == "C" })
        #expect(Self.frames(next) == 373...442)
        let last = try #require(model.subtitles.first { $0.text == "D" })
        #expect(Self.frames(last) == 505...570)
        // The freed frames are a silence row of their own on the timeline.
        let shown = model.timelineSubtitles
        #expect(shown.contains { $0.isGap && $0.id != silence.id && Self.frames($0) == 340...373 })

        _ = model.undoSubtitleEdit()
        #expect(model.subtitles == before)
    }

    @Test func shrinkingTheStartKeepsThePreviousSubtitleAndLeavesANewSilenceRow() throws {
        let fixture = Sweep.fixtures()[0]
        let model = Sweep.makeModel(fixture)
        let before = model.subtitles
        let silence = try #require(before.first { $0.isGap && Self.frames($0) == 193...373 })

        model.beginSubtitleBoundaryDrag(segmentID: silence.id, edge: .start, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(segmentID: silence.id, edge: .start, behavior: .singleEdge, targetFrame: 230)

        let trimmed = try #require(model.subtitles.first { $0.id == silence.id })
        #expect(Self.frames(trimmed) == 230...373)
        let previous = try #require(model.subtitles.first { $0.text == "B" })
        #expect(Self.frames(previous) == 107...193)
        let first = try #require(model.subtitles.first { $0.text == "A" })
        #expect(Self.frames(first) == 4...107)
        let shown = model.timelineSubtitles
        #expect(shown.contains { $0.isGap && $0.id != silence.id && Self.frames($0) == 193...230 })

        _ = model.undoSubtitleEdit()
        #expect(model.subtitles == before)
    }

    @Test func theGapOverlayLetsTheArrowStripsThroughAndKeepsTheRest() {
        let gap = CGRect(x: 100, y: 0, width: 300, height: 64)
        let rects = TimelineSubtitleSegmentTouchSelectionPolicy.gapArrowPassThroughRects(
            gapRect: gap,
            arrowTouchWidth: 40,
            showsStartArrow: true,
            showsEndArrow: true
        )
        #expect(rects == [
            CGRect(x: 100, y: 0, width: 40, height: 64),
            CGRect(x: 360, y: 0, width: 40, height: 64)
        ])

        let view = TimelineSilenceAddTouchOverlayView(frame: CGRect(x: 0, y: 0, width: 600, height: 64))
        view.targets = [TimelineSilenceAddTarget(
            id: UUID(),
            index: 1,
            gapRect: gap,
            hitTarget: CGRect(x: 228, y: 0, width: 44, height: 64)
        )]
        view.arrowPassThroughRects = rects
        #expect(view.hitTest(CGPoint(x: 110, y: 30), with: nil) == nil)
        #expect(view.hitTest(CGPoint(x: 390, y: 30), with: nil) == nil)
        #expect(view.hitTest(CGPoint(x: 250, y: 30), with: nil) === view)
        #expect(view.hitTest(CGPoint(x: 180, y: 30), with: nil) === view)
    }

    @Test func aNarrowGapKeepsItsWholeTileForTheOverlay() {
        let rects = TimelineSubtitleSegmentTouchSelectionPolicy.gapArrowPassThroughRects(
            gapRect: CGRect(x: 0, y: 0, width: 30, height: 64),
            arrowTouchWidth: 40,
            showsStartArrow: true,
            showsEndArrow: true
        )
        #expect(rects.isEmpty)
    }
}
