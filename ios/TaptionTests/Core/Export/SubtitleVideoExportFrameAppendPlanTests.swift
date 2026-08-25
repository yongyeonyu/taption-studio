import Foundation
import TaptionVideoOutputKit
import Testing
@testable import Taption

struct SubtitleVideoExportFrameAppendPlanTests {
    private typealias Builder = SubtitleVideoExportFrameAppendPlan
    private typealias CueSpan = SubtitleVideoExportFrameAppendPlan.CueSpan
    private typealias AppendPoint = SubtitleVideoExportFrameAppendPlan.AppendPoint

    @Test func singleCueSpanningWholeVideoAppendsOncePlusFinalLock() {
        let plan = Builder.plan(
            totalFrames: 100,
            cues: [CueSpan(startFrame: 0, endFrameExclusive: 100, renderSignature: "a")]
        )
        #expect(plan.appendPoints == [AppendPoint(frame: 0, signature: "a")])
        #expect(plan.finalLockFrame == 99)
        #expect(plan.totalAppends == 2)
    }

    @Test func cueGapCueProducesBoundaryAppends() {
        let plan = Builder.plan(
            totalFrames: 40,
            cues: [
                CueSpan(startFrame: 0, endFrameExclusive: 10, renderSignature: "a"),
                CueSpan(startFrame: 20, endFrameExclusive: 30, renderSignature: "b")
            ]
        )
        #expect(plan.appendPoints == [
            AppendPoint(frame: 0, signature: "a"),
            AppendPoint(frame: 10, signature: ""),
            AppendPoint(frame: 20, signature: "b"),
            AppendPoint(frame: 30, signature: "")
        ])
        #expect(plan.finalLockFrame == 39)
    }

    @Test func noCuesAppendsSingleBlankPlusFinalLock() {
        let plan = Builder.plan(totalFrames: 50, cues: [])
        #expect(plan.appendPoints == [AppendPoint(frame: 0, signature: "")])
        #expect(plan.finalLockFrame == 49)
    }

    @Test func contentChangeAtFinalFrameNeedsNoFinalLock() {
        let plan = Builder.plan(
            totalFrames: 50,
            cues: [
                CueSpan(startFrame: 0, endFrameExclusive: 49, renderSignature: "a"),
                CueSpan(startFrame: 49, endFrameExclusive: 50, renderSignature: "b")
            ]
        )
        #expect(plan.appendPoints.last == AppendPoint(frame: 49, signature: "b"))
        #expect(plan.finalLockFrame == nil)
        #expect(plan.totalAppends == 2)
    }

    @Test func appendCountCollapsesVersusFrameCount() {
        let plan = Builder.plan(
            totalFrames: 30000,
            cues: [
                CueSpan(startFrame: 0, endFrameExclusive: 100, renderSignature: "a"),
                CueSpan(startFrame: 10000, endFrameExclusive: 10100, renderSignature: "b"),
                CueSpan(startFrame: 20000, endFrameExclusive: 20100, renderSignature: "c")
            ]
        )
        // a, gap, b, gap, c, gap = 6 content-change appends, far fewer than 30000.
        #expect(plan.appendPoints.count == 6)
        #expect(plan.totalAppends < 10)
        let frames = plan.appendPoints.map(\.frame)
        #expect(frames == frames.sorted())
        #expect(Set(frames).count == frames.count)
    }

    @Test func adjacentDistinctCuesAppendAtEachBoundary() {
        let plan = Builder.plan(
            totalFrames: 30,
            cues: [
                CueSpan(startFrame: 0, endFrameExclusive: 10, renderSignature: "a"),
                CueSpan(startFrame: 10, endFrameExclusive: 20, renderSignature: "b")
            ]
        )
        #expect(plan.appendPoints == [
            AppendPoint(frame: 0, signature: "a"),
            AppendPoint(frame: 10, signature: "b"),
            AppendPoint(frame: 20, signature: "")
        ])
        #expect(plan.finalLockFrame == 29)
    }

    @Test func zeroFramesProducesEmptyPlan() {
        let plan = Builder.plan(
            totalFrames: 0,
            cues: [CueSpan(startFrame: 0, endFrameExclusive: 10, renderSignature: "a")]
        )
        #expect(plan.appendPoints.isEmpty)
        #expect(plan.finalLockFrame == nil)
        #expect(plan.totalAppends == 0)
    }

    @Test func unsortedCuesAreHandledInFrameOrder() {
        let plan = Builder.plan(
            totalFrames: 40,
            cues: [
                CueSpan(startFrame: 20, endFrameExclusive: 30, renderSignature: "b"),
                CueSpan(startFrame: 0, endFrameExclusive: 10, renderSignature: "a")
            ]
        )
        #expect(plan.appendPoints.first == AppendPoint(frame: 0, signature: "a"))
        #expect(plan.appendPoints.contains(AppendPoint(frame: 20, signature: "b")))
        let frames = plan.appendPoints.map(\.frame)
        #expect(frames == frames.sorted())
    }
}
