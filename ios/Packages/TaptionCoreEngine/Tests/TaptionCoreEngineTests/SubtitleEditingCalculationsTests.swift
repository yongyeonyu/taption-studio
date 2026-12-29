import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine subtitle editing calculations")
struct SubtitleEditingCalculationsTests {
    @Test func sortedSnapStopsBeyondNearestTiesOnBothSides() {
        struct Probe: SubtitleSnapFrameCandidateProtocol {
            let frame: Int
            var kind: String {
                if frame < 49 || frame > 51 { Issue.record("Read metadata past the winning distance") }
                return frame == 51 ? "cut_exact" : "subtitle"
            }
        }
        let result = SubtitleFrameSnapping.resolve(
            requestedFrame: 50, candidates: [20, 49, 51, 70].map(Probe.init),
            minimumFrame: 0, maximumFrame: 90, thresholdFrames: 40,
            candidatesAreSorted: true
        )
        #expect(result.candidateOffset == 2)
        #expect(result.snappedFrame == 51)
    }

    @Test func rippleMovePreservesLengthAndUsesTheClampedDelta() {
        let move = SubtitleRippleTimingPolicy.move(
            currentStartFrame: 20,
            currentEndFrame: 50,
            requestedStartFrame: -40
        )

        #expect(move?.movedStartFrame == 0)
        #expect(move?.movedEndFrame == 30)
        #expect(move?.deltaFrames == -20)
        #expect(SubtitleRippleTimingPolicy.move(
            currentStartFrame: 0,
            currentEndFrame: 30,
            requestedStartFrame: -10
        ) == nil)
    }

    @Test func rippleMoveFailsClosedWhenFrameArithmeticOverflows() {
        #expect(SubtitleRippleTimingPolicy.move(
            currentStartFrame: Int.min,
            currentEndFrame: 10,
            requestedStartFrame: Int.max
        ) == nil)
        #expect(SubtitleRippleTimingPolicy.move(
            currentStartFrame: 0,
            currentEndFrame: Int.max,
            requestedStartFrame: 1
        ) == nil)
    }

    @Test func dragSmootherRetainsTheWholeSegmentProfile() {
        var smoother = SubtitleDragFrameSmoother.wholeSegmentMove()
        smoother.reset(anchorFrame: 100)

        #expect(smoother.filteredFrame(101) == 100)
        #expect(smoother.filteredFrame(102) == 102)
        #expect(smoother.filteredFrame(101) == 102)
        #expect(smoother.filteredFrame(100) == 102)
        #expect(smoother.filteredFrame(100) == 102)
        #expect(smoother.filteredFrame(100) == 100)
    }

    @Test func dragSmootherAcceptsAnUnrepresentablyLargeMoveWithoutTrapping() {
        var smoother = SubtitleDragFrameSmoother()
        smoother.reset(anchorFrame: Int.min)

        #expect(smoother.filteredFrame(Int.max) == Int.max)
        #expect(smoother.acceptedFrame == Int.max)
    }

    @Test func rawSnapDTOUsesDistancePriorityAndOriginalFrameExclusion() {
        let candidates = [
            SubtitleSnapFrameCandidate(frame: 45, kind: "subtitle"),
            SubtitleSnapFrameCandidate(frame: 55, kind: "playhead"),
            SubtitleSnapFrameCandidate(frame: 55, kind: "cut_exact"),
            SubtitleSnapFrameCandidate(frame: 60, kind: "vad")
        ]

        let prioritized = SubtitleFrameSnapping.resolve(
            requestedFrame: 50,
            candidates: candidates,
            minimumFrame: 0,
            maximumFrame: 100,
            thresholdFrames: 6
        )
        #expect(prioritized.snappedFrame == 55)
        #expect(prioritized.candidateOffset == 2)

        let excluded = SubtitleFrameSnapping.resolve(
            requestedFrame: 56,
            candidates: candidates,
            minimumFrame: 0,
            maximumFrame: 100,
            thresholdFrames: 6,
            excludedOriginalFrames: [55]
        )
        #expect(excluded.snappedFrame == 60)
        #expect(excluded.candidateOffset == 3)
    }

    @Test func rawSnapKernelPreservesCallerMetadataWithoutCopyingCandidates() {
        struct AppCandidate: SubtitleSnapFrameCandidateProtocol {
            let frame: Int
            let kind: String
            let metadata: String
        }
        let candidates = [
            AppCandidate(frame: 90, kind: "vad", metadata: "speech"),
            AppCandidate(frame: 45, kind: "subtitle", metadata: "row"),
            AppCandidate(frame: 45, kind: "cut_exact", metadata: "cut")
        ]
        let offsets = SubtitleFrameSnapping.deduplicatedCandidateOffsets(candidates)
        #expect(offsets.map { candidates[$0].frame } == [45, 90])
        #expect(candidates[offsets[0]].metadata == "cut")

        let result = SubtitleFrameSnapping.resolve(
            requestedFrame: 44,
            candidates: candidates,
            minimumFrame: 0,
            maximumFrame: 120,
            thresholdFrames: 6
        )
        #expect(result.candidateOffset == 2)
        #expect(result.snappedFrame == 45)
    }

    @Test func rawSnapKernelSkipsAnUnrepresentablyDistantCandidate() {
        let result = SubtitleFrameSnapping.resolve(
            requestedFrame: Int.max,
            candidates: [
                SubtitleSnapFrameCandidate(frame: Int.min, kind: "subtitle")
            ],
            minimumFrame: Int.min,
            maximumFrame: Int.max,
            thresholdFrames: Int.max
        )

        #expect(result.requestedFrame == Int.max)
        #expect(result.snappedFrame == Int.max)
        #expect(result.candidateOffset == nil)
    }
}
